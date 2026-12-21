# Performance do Emoji Picker ao digitar — análise e correção

**Data:** 2026-10-19
**Escopo:** `src/quickshell/emoji/` (picker via `EmojiController`), sintoma
"trava ao digitar por um tempo" (task `serpantinum` #5).
**Estado:** corrigido em `Emoji.qml` + `EmojiSearch.js`; verificação por
equivalência exaustiva e *bench* reprodutível. Sem alteração de comportamento.

## Sintoma e causa raiz

Cada tecla digitada dispara, após 80 ms de debounce, `rebuildResults()`, que
recomputa o filtro/ordenação sobre **todo** o dataset da aba ativa. O dataset
grande é a aba Nerd Font: **10 995 itens** (`data/nerdfont.json`, 684 KB),
carregada de forma lazy.

O commit **`d5a61da` "fix: improve emoji search normalization" (2026-09-30)**
tornou o custo por item muito maior: `scoreItem()` passou a chamar
`normalizeText()` (com `String.normalize('NFD')` + regex `replace` + `trim`)
em **todos os campos de todos os itens, a cada busca**, além de re-normalizar a
query por item. Antes, o laço só fazia `toLowerCase` e uma checagem de tier em
passada única. Resultado: ~5 `normalizeText()` por item × 10 995 itens ≈ **55 mil
normalizações por tecla**, medindo ~12,6 ms só nessa etapa (V8 puro) — várias
vezes isso no motor V4 do QML, somado a GC, produz a travada progressiva ao
digitar. A data da task (2026-10-18) logo após o commit corrobora a regressão.

## Medições (V8 / node v26, este host, média por consulta)

`filterAndSort` completo, antes → depois:

| Aba | Itens | antes | depois | ganho |
|---|---|---|---|---|
| nerd | 10 995 | 14,6–21,4 ms | 1,9–3,4 ms | **6,2–7,6×** |
| emoji | 1 870 | 3,3–4,7 ms | 0,46–0,95 ms | **4,9–7,1×** |
| kao | 186 | 0,33–0,48 ms | 0,05–0,07 ms | ~7× |

Custo do índice (uma vez por aba, no primeiro uso): emoji 1,45 ms · nerd
5,96 ms · kao 0,14 ms.

Alocação por tecla também caiu: foram eliminados os objetos `{text, weight}`
criados por campo de cada item (≈ 44 mil objetos/tecla na aba nerd) e a
re-normalização da query por item — a principal fonte de pressão de GC que
explica o "trava **por um tempo**" (pausas acumulando durante a digitação), não
só a latência constante.

## Correção

`src/quickshell/emoji/EmojiSearch.js`
- Novo `buildFieldIndex(dataset, fields)`: pré-normaliza, uma vez, o *haystack*
  de cada campo em uma matriz alinhada por índice (`{items, weights, hay}`).
  Os datasets são imutáveis entre teclas, então a normalização sai do caminho
  quente.
- Novo `scoreIndexedRow(row, weights, q, terms)`: mesma pontuação/prioridade,
  sem alocar `{text, weight}` por campo e sem re-normalizar a query por item.
- Novo `filterAndSortIndexed(index, query, keyOf, historyStore, halfLifeDays)`:
  varredura sobre os haystacks prontos; mesma ordenação
  (qualidade ↓, frecência ↓, ordem original). Retorna `null` para query vazia.
- `scoreText()`: o tier "algum token começa com a query" deixou de materializar
  `hay.split(" ")` por chamada (alocação dominante na aba nerd). Como
  `normalizeText` colapsa espaços/`-`/`_` em um único espaço sem espaços nas
  pontas, o teste equivalente é `hay.includes(" " + query)` — restrito a queries
  sem espaço, pois queries com espaço nunca prefixam um único token (recaem no
  tier de frase, como antes).
- Removidos `scoreItem()` e `filterAndSort()` (substituídos; nenhum outro
  consumidor — confirmado por `grep`).

`src/quickshell/emoji/Emoji.qml`
- Propriedades `emojiFieldIndex`/`nerdFieldIndex`/`kaoFieldIndex` (índices
  lazy por aba) e `activeFieldIndex()`, que constrói uma vez por aba. Buscas com
  query rodam sempre sobre o dataset completo (a filtragem por categoria só
  vale com a query vazia — comportamento preservado), então um único índice
  cobre todas as buscas. Índice é invalidado nos `on*DataLoaded`.
- `fieldsForActiveTab()` → `fieldsForTab(tab)` (o índice precisa dos campos de
  uma aba específica, não só da ativa).
- `assignResults(next)`: evita reatribuir `resultsModel` quando o resultado é
  idêntico elemento a elemento, poupando um reset completo do `GridView`/
  `ListView` (abrir, `refreshRecent`, recarregar histórico).

## Verificação

- **Equivalência `scoreText`:** 34 706 624 / 34 706 624 pares
  (15 296 haystacks × 2 269 queries, incluindo queries com espaço, `-`, `_`,
  maiúsculas e acentos) com pontuação idêntica.
- **Equivalência de ordenação (fim a fim):** 351 / 351 queries geradas a partir
  dos dados retornam a mesma sequência (tamanho + ordem) que a implementação
  anterior, com store de frecência sintético.
- `qmllint src/quickshell/emoji/Emoji.qml src/quickshell/emoji/EmojiSearch.js`
  → exit 0.
- Harness reprodutível: `/tmp/opencode/emojibench/` (`bench4.js`, `fuzz.js`,
  `search_old.js` = HEAD, `search_new.js` = versão corrigida).

## Não alterado (levers ainda disponíveis)

1. **Reset do modelo a cada tecla.** Quando os resultados realmente mudam,
   `resultsModel` recebe um novo array e o `GridView`/`ListView` destrói e
   recria os delegates. `cacheBuffer: emojiWindow.s(400)` mantém ~300 delegates
   vivos (cada um com `Item` + `Rectangle` + 2 `Behavior`s + `Text` + `Rectangle`
   + `MouseArea`). Reduzir o `cacheBuffer` ou migrar para `ListModel` com
   atualização in-place (`set/append/remove`, como já faz `Launcher.qml`
   `applyEmojiModelItems`) reduziria esse custo — mudança de UI não testada
   aqui, deixada como follow-up.
2. **Launcher (fora do picker).** `src/quickshell/launcher/EmojiData.js`
   `search()` varre as 1 870 entradas e ordena **todas** as correspondências com
   `localeCompare` antes de cortar em 150 — hotspot separado, com debounce e
   dataset próprios.
3. **Prioridade por frecência com query vazia.** `topUsed` + `prioritizeUsed`
   montam `Set(dataset.map(keyOf))` a cada reconstrução sem query (abrir, limpar,
   mudar histórico) — barato, mas evitável se virar gargalo.

## Arquivos

- `src/quickshell/emoji/EmojiSearch.js` (+88/−37)
- `src/quickshell/emoji/Emoji.qml` (+59/−…)

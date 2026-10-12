# Integração seletiva da fork `serpantinum-plus`

**Estado (2026-10-12, integração de QA):** seis PRs **draft** estão abertas: [#1 yt-dlp](https://github.com/Khorea1/serpantinum/pull/1), [#2 Snake](https://github.com/Khorea1/serpantinum/pull/2), [#3 Exposé](https://github.com/Khorea1/serpantinum/pull/3), [#4 System Info](https://github.com/Khorea1/serpantinum/pull/4), [#5 Music](https://github.com/Khorea1/serpantinum/pull/5) e [#6 IPC](https://github.com/Khorea1/serpantinum/pull/6). Drop Shelf permanece em branch local. A worktree isolada `/home/khorea/Projetos/khorea-serpantinum-integration-qa` (`feat/integration-qa`, `5446c9c`) reúne yt-dlp, Snake, Drop Shelf, Exposé, System Info, Music e IPC para testes conjuntos. O conflito textual anterior em `README.md` foi resolvido preservando as duas seções. Passaram `git diff master..HEAD --check`, `qmllint`, testes Node/Qt 6 e as regressões isoladas de Drop Shelf, Exposé, System Info e Music. A worktree QA está limpa. Ainda faltam testes interativos por compositor, borda e monitor; **nada foi mesclado em `master`**. **Não executar** `custom/install-addons.sh` na instalação pessoal nem aplicar o overlay integral.

## Referências e objetivo

- Destino: `Khorea1/serpantinum`, `master` em `6302858b9f3d10a3b90bebbd91b2b1b3b35c4cad` no momento da comparação.
- Origem: `Mustafa2624/serpantinum-plus`, `master` em `1a4d80b9025fb6423008fb77ea8a41a9feeb2292` (2026-10-11); código relevante sobretudo em `custom/overlay/src/quickshell/`.
- Ancestral comum: `8c3ea64566e0a277bdf44065a6c489a850572875`. Divergência observada: **35 commits** exclusivos no destino e **32** na origem. Os números são um retrato dessa comparação, não uma garantia para revisões futuras.
- Objetivo: absorver funcionalidades úteis sem regredir a personalização da interface, os fluxos existentes, as configurações dos usuários e o suporte a **Hyprland, Niri e Sway**.
- Fora de escopo: merge completo entre `master`s, execução do instalador externo, reinicialização do desktop do usuário e substituição de arquivos do destino por atacado.

## Inventário completo e estado de execução

A origem foi conferida contra `master` remoto em `1a4d80b` em 2026-10-12. É essencial distinguir a estrutura dos repositórios: a fork de origem **distribui um overlay**, enquanto a fork de destino contém a árvore de execução completa. Por isso o diff entre os dois `master`s mostra centenas de arquivos removidos na origem; essas remoções **não são funcionalidades a importar**. O inventário de `custom/overlay/` contém seis famílias reais de add-ons (as abaixo) e o instalador acrescenta atalhos e patches para conectá-las. Não há uma sétima implementação independente escondida nesse overlay.

| Grupo | Origem relevante | Destino previsto | Situação | Dependência real / decisão |
| --- | --- | --- | --- | --- |
| Downloader yt-dlp | `bar/faces/ytdl/` | face de barra opt-in | **PR #1 draft** | pode ser integrado isoladamente, após testes manuais |
| Snake | `quickactions/actions/Game.qml` | aba opcional | **PR #2 draft** | estabelece descritores `{id,file,label,icon,lazy}` em `Floating.qml` |
| Drop Shelf | `quickactions/actions/{DropShelf.qml,Model.js}` | aba opt-in | **branch local `feat/quickactions-dropshelf` (`cf607dd`)** | baseada na PR #2; UI e persistência isoladas verificadas; aguardando QA interativa e integração da dependência |
| Exposé | `bar/ExposeState.qml`, `bar/faces/expose/` e patch em `NumbersFace.qml` | overview integrado sem substituir workspaces | **PR #3 draft** | QA real de Hyprland/Niri/Sway pendente |
| Player local mpv | `quickactions/actions/Music.qml` e `actions/music/` | aba opt-in com mpv privado | **commit `98757f7`, PR draft #5**, integrado na QA (`865cf21`) | ownership isolado e testes offscreen aprovados; pendente QA interativa por compositor |
| System Info | `bar/faces/sysinfo/` | variante do `sysmon` | **PR #4 draft** | reutiliza `SysData`, sem polling duplicado; QA real pendente |
| Atalhos/IPC | `custom/install-addons.sh` | comandos IPC e exemplos por compositor | **PR #6 draft**, `feat/quickactions-ipc` (`3a95e50`) | baseada na PR #2; seletor de monitor obrigatório, sem edição de dotfiles; QA real pendente |

O plano cobre todas essas partes, mas **não prevê importar** o overlay de `NumbersFace.qml`, o instalador, atalhos predefinidos nem substituição do player/MPRIS atual. As imagens e vídeos da origem servem como referências visuais, não como mudanças funcionais prioritárias.

**Acompanhamento Beads:** épico `serp-r81`; PR #1 `serp-r81.1`; PR #2 `serp-r81.2`; Drop Shelf `serp-r81.3`; checkpoint de QA/integração `serp-r81.4`; Exposé `serp-r81.5`; player local `serp-r81.6`; System Info `serp-r81.7`; IPC/atalhos `serp-r81.8`. Dependências bloqueantes registradas: `.3`, `.6` e `.8` aguardam o contrato da `.2`. Os demais itens são independentes para análise e prototipagem isolada.

### Próximas ações nas PRs já abertas

1. **#1 yt-dlp:** testar vídeo, áudio, playlist, legendas e interrupção; validar falta de `yt-dlp`/`ffmpeg`, caracteres especiais no caminho, retorno de erro, barras vertical/horizontal e fechamento do painel em Hyprland/Niri/Sway. Revisar `README.md` e traduções. A alteração em código é localizada (`BarModuleRegistry.qml` e face nova).
2. **#2 Snake:** testar teclado e foco, persistência de pontuação, desativação do loader/timers, configuração `quickactions.snakeEnabled`, quatro bordas, pin/expansão e multimonitor. Confirmar que `DrawAction`, `SystemUsage` e `Timer` continuam funcionando; estas são as três abas existentes no `master` (o Dock é uma função separada, não uma aba base).
3. **Checkpoint de integração:** merge conjunto **concluído em worktree isolada**, com conflito de `README.md` resolvido e verificações estáticas aprovadas. Restam os testes interativos em runtime para confirmar regressões e liberar o aceite. Fazer merge das PRs em `master` **uma de cada vez**, rebaseando/testando a segunda contra o `master` atualizado. Não confundir o merge de QA ou o status `MERGEABLE` com CI verde.
4. **Drop Shelf:** implementação local na worktree `/home/khorea/Projetos/khorea-serpantinum-dropshelf`, branch `feat/quickactions-dropshelf` (`cf607dd`) derivada de `feat/quickactions-snake`. A persistência foi verificada com processo Quickshell offscreen, XDG isolados em `/tmp`, arquivo inicialmente inexistente, duas gravações na mesma instância e leitura em nova instância; falta validar o componente UI completo em runtime, incluindo arrastar/soltar, importação de imagens e monitores. Depois, publicar PR draft encadeada na #2. Nenhuma worktree adicional deve editar `Floating.qml` simultaneamente sem coordenar as bases.
5. **#6 IPC:** confirmar os comandos `quickactions` por nome de monitor e `cursor`, foco, pin, expansão e navegação com duas telas e quatro posições de barra em Hyprland/Niri/Sway. A PR depende da #2 e permanece draft até o QA real.

## Evidência e estratégia de integração

A origem organiza as novidades como add-ons instalados por `custom/install-addons.sh`: usa `cp -a` para sincronizar o overlay, faz alterações textuais em `src/quickshell/bar/BarModuleRegistry.qml` e `src/quickshell/quickactions/Floating.qml`, acrescenta atalhos a um `keybinds.lua` do Hyprland e reinicia `serpantinumd`. O `--dry-run` apenas confere diretórios e dependências; **não** testa conflitos de comportamento nem garante preservação de customizações. O script atualmente não implementa o backup prometido na documentação. Nunca tratá-lo como passo de migração.

As superfícies com maior conflito são:

| Ponto | Conflito previsível | Regra de incorporação |
| --- | --- | --- |
| `src/quickshell/bar/BarModuleRegistry.qml` | registro de novos módulos/variantes e metadados traduzíveis | edições pequenas e explícitas; preservar registros e contratos atuais |
| `src/quickshell/bar/qmldir` | singleton `ExposeState` | registrar apenas quando usado; checar colisão de nomes |
| `src/quickshell/quickactions/Floating.qml` | `tabModules`, nomes de abas, `Loader`, navegação, IPC e posição do painel | integrar contrato comum antes de adicionar abas; preservar ciclo de vida e multimonitor |
| `src/quickshell/bar/faces/workspaces/NumbersFace.qml` | overlay da origem substitui arquivo já customizado | **não sobrescrever**; introduzir entrada independente para Exposé |
| `compositors/hyprland/` e configurações existentes | atalhos apenas de Hyprland e possíveis combinações ocupadas | bindings opt-in/documentados; nunca editar configuração pessoal automaticamente |
| `src/assets/languages/en.json` | textos da origem literais em inglês | adicionar chaves de fallback e atualizar demais idiomas quando aplicável |
| `src/quickshell/bar/faces/sysmon/` e coleta `SysData` | monitor de sistema já existente | reutilizar dados e oferecer aparência alternativa; evitar segundo coletor permanente |

Preservar regressões conhecidas como sensíveis nesta fork: seletor de janelas, picker de emoji/glyph/kaomoji, filtros de notificações, popup switcher, posicionamento da barra e comportamento multimonitor. O código atual é autoridade, inclusive quando o mapa `.dev/architecture/` não contém a funcionalidade.

## Sequência de entregas

### 0. Linha de base e integração segura (pré-requisito)

**Objetivo:** registrar o SHA de ambas as forks, preparar uma worktree efêmera de **validação conjunta** das PRs existentes e estabelecer cenários de regressão antes de integrar novas mudanças QML. Não sobrepor alterações às worktrees de features existentes.

**Aceite:** diff inicial vazio; mapa dos componentes compartilhados e dos testes manuais registrado no PR; arquivos existentes dos usuários não são alterados. Confirmar o conteúdo atual das branches se houver novos commits. Comparar recursos/patches individualmente, evitando merge de históricos inteiros.

**Verificação:** `git status --short`, `git diff --check`, inspeção de `README.md`, `.dev/architecture/index.yaml`, `BarModuleRegistry.qml`, `Floating.qml` e `compositors/`. Não executar `install/install.sh` para validar.

### 1. Downloader via yt-dlp (prioridade alta, impacto relativamente isolado)

**Origem:** `custom/overlay/src/quickshell/bar/faces/ytdl/YtdlFace.qml`.

**Objetivo:** integrar download de vídeo, áudio, playlists e legendas em um módulo de barra opcional, com `yt-dlp` e `ffmpeg` como dependências facultativas. Tornar destino de download configurável ou respeitar um padrão XDG; o módulo original usa `~/Downloads/YT`.

**Aceite:** modo vídeo/áudio/legendas, andamento, erro, interrupção e ausência das dependências funcionam; nenhum download começa sem ação do usuário; módulo funciona ou se oculta adequadamente em Hyprland, Niri e Sway; os rótulos têm fallback em `en.json`.

**Verificação:** `qmllint` direcionado, inspeção do comando `yt-dlp` construído (parâmetros/URL/destino), teste manual com URL pública permitida, interrupção e ferramenta ausente. Não incorporar atalhos globais nesta etapa.

### 2. Contrato de abas Quickactions + Snake (prioridade alta)

**Origem:** `custom/overlay/src/quickshell/quickactions/actions/Game.qml` e as modificações propostas no `Floating.qml`.

**Objetivo:** definir registro claro de abas (arquivo, nome, ícone, tradução e comportamento do `Loader`) sem reescrever o painel. Registrar Snake como primeiro consumidor do contrato; oferecer ativação opt-in do recurso.

**Aceite:** abas existentes `Timer`, `DrawAction` e `SystemUsage` preservadas; alternância, expansão/recolhimento, reposicionamento, rotação e múltiplos monitores funcionam; recursos do jogo não executam quando a aba está descarregada. O Dock existente fora das abas não é modificado. Conservar avisos MIT de `custom/THIRD_PARTY_NOTICES.md` da origem para o código derivado de Snake.

**Verificação:** `qmllint` nos arquivos alterados e matriz manual Quickactions em bordas superior/inferior/esquerda/direita, pinned/unpinned e telas múltiplas. **Dependência:** etapa 0.

### 3. Drop Shelf (prioridade alta, após contrato de abas)

**Origem:** `custom/overlay/src/quickshell/quickactions/actions/DropShelf.qml` e `Model.js`.

**Objetivo:** oferecer bandeja de itens soltos, com persistência e ciclo de vida isolados; a origem grava estado em `XDG_STATE_HOME/serpantinum/dropshelf` e dados em `XDG_DATA_HOME/serpantinum/dropshelf`.

**Aceite:** adicionar/recuperar/remover itens com persistência após reiniciar; arrastar/soltar ou alternativa acessível funciona; paths são resolvidos com fallback XDG; exclusões não apagam arquivos de origem nem dados alheios; painel pré-existente continua estável.

**Verificação:** `qmllint`, cenários de reinicialização, permissões, arquivo inexistente, paths com espaços e múltiplos monitores. **Dependência:** etapa 2.

**Análise inicial (2026-10-12):** os arquivos de origem `DropShelf.qml` (659 linhas) e `Model.js` (470 linhas) usam comandos externos `bash`, `curl`, `base64` e `file` para capturar imagens e gravam listas em JSON via `FileView`/`Process`. Antes da importação, revisar o tratamento de falhas e os limites de tamanho, substituir textos fixos por chaves de i18n, garantir que o arrasto cancelado não remova itens e impedir operações destrutivas sobre os arquivos referenciados. A PR deve depender da #2 apenas onde o contrato de abas for necessário; manter o código de modelo testável separadamente.

**Defeito confirmado na origem:** `Drag.onDragFinished(dropAction)` ignora `dropAction` e remove o item sempre que o destino não é a própria prateleira, inclusive se o arrasto for cancelado. A origem anuncia `Qt.CopyAction` como ação suportada. Decisão proposta para esta fork: arrastar **copia/referencia** sem retirar o item da prateleira; excluir apenas por comando explícito do usuário, com undo. Testar cancelamento (`IgnoreAction`), drop externo, drop interno, arquivo original ausente e várias telas antes de liberar. Para imagens baixadas, limitar entrada, checar sucesso de rede, MIME e permissões, registrar arquivos gerados para limpeza restrita ao diretório da prateleira e nunca fazer limpeza recursiva de caminhos externos.

**Implementação local (2026-10-12):** commit `d6763a7` em `feat/quickactions-dropshelf`, partindo de `c070165` (Snake). Aba lazy ativada por `quickactions.dropShelfEnabled`, estado XDG com `FileView` e gravação atômica, limite de 256 entradas, imagens até 12 MiB e cópia explícita em drops externos (`Qt.CopyAction`), sem remoção de arquivos originais; exclusão manual reversível com Undo. Corrigidos carregamento após preparação do diretório, falha de gravação e preservação de URLs codificadas. Passaram `node tests/dropshelf-model.test.cjs`, cinco testes QML com **`/usr/lib/qt6/bin/qmltestrunner`** (`/usr/bin/qmltestrunner` aponta para Qt 5 e falha sem detalhes), `qmllint` dos QML alterados, `jq` no fallback inglês e `git diff --check`. **Não foi possível executar o teste QML do `Process` isoladamente:** o runner Qt 6 não carrega o plugin `Quickshell.Io` fora do processo Quickshell; teste experimental removido. Restam QA em Niri/Hyprland/Sway, quatro bordas, cancelamento/cópia de drag, importação repetida de imagens via stdin, permissões e edição concorrente entre monitores. Não há merge em `master`.

### 4. Exposé/overview de janelas (prioridade média, risco alto)

**Origem:** `custom/overlay/src/quickshell/bar/ExposeState.qml`, `bar/faces/expose/{ExposeFace.qml,ScreenLayout.js,activate-window.sh}`.

**Objetivo:** introduzir overview de janelas como módulo/ação independente, com backend Hyprland, sem substituir `NumbersFace.qml` nem duplicar o seletor já existente. Decidir se vale reutilizar o seletor atual para estados e ativação.

**Aceite:** no Hyprland, mostra janelas de todos os workspaces e ativa a correta; abertura/fechamento não capturam foco permanentemente, inclusive com dois monitores; em Niri/Sway, módulo é desabilitado de forma previsível até existir backend próprio. Não expor botão visualmente inerte em outros compositores.

**Verificação:** `qmllint`, `shellcheck` do script, testes manuais de foco, janelas flutuantes/especiais, workspaces vazios e multimonitor; validar que a indicação de workspaces permanece inalterada. **Dependência:** etapas 0 e registro opcional de módulos.

**Decisão arquitetural a validar antes de codificar:** o destino já tem `src/quickshell/pickwindow/PickWindow.qml` e seletor com busca. Avaliar aproveitar sua lista e seu backend de ativação no Exposé; isolar `Quickshell.Hyprland` atrás de um adaptador. O `ExposeFace.qml` original tem botão interno com `visible: false` porque espera que `NumbersFace.qml` abra o overview; se o fork não copiar esse patch, a nova face pode ficar sem mecanismo de abertura. Criar acionador dedicado e testável. A presença de imports Hyprland da origem demanda impedir que o módulo seja carregado em Niri/Sway até existir backend suportado.

### 5. Player de música local (prioridade média, risco alto)

**Origem:** `custom/overlay/src/quickshell/quickactions/actions/Music.qml` e `actions/music/{MusicEngine.qml,MusicPopup.qml,bridge.py,scan.sh,start-mpv.sh,...}`.

**Objetivo:** tornar `mpv` um backend local opcional, sem remover nem substituir a integração de mídia/MPRIS existente. Compartilhar lifecycle entre abas/telas sem criar múltiplos players involuntariamente.

**Aceite:** reproduzir, pausar, avançar e parar; scan de biblioteca e permissões tratados; saída do painel não mata processos `mpv` de outros usuários/instâncias; não há disputa de socket fixo `serpantinum-music.sock` em `XDG_RUNTIME_DIR`; encerramento/erro não deixa processos órfãos; players MPRIS continuam funcionando.

**Verificação:** `qmllint`, `shellcheck`, `python3 -m py_compile` no bridge, casos sem `mpv`, instâncias simultâneas e troca rápida entre abas/monitores. **Dependência:** etapa 2; verificação específica antes de habilitar por padrão.

**Bloqueio técnico na origem:** `MusicEngine.qml` usa `XDG_RUNTIME_DIR/serpantinum-music.sock` e `.m3u` fixos e chama `pkill -f` ao ativar/destruir; `start-mpv.sh` também usa `pkill -f` e `rm -f` nesse socket. Duas instâncias Quickshell ou dois monitores podem derrubar players uma da outra. Escolher e implementar primeiro um serviço local único com ownership explícito ou recursos identificados por instância + encerramento por PID pertencente ao processo; remover kills por padrão global antes de construir a UI. Provar que fechar uma aba/tela não mata uma reprodução externa.

**Implementação e QA (2026-10-12):** `feat/quickactions-music` commit `98757f7`, [PR draft #5](https://github.com/Khorea1/serpantinum/pull/5) empilhada sobre a branch Snake (#2). Música opt-in (`quickactions.musicEnabled`) e lazy; mpv executado por supervisor Python que cria diretório/socket privado e encerra apenas seu subprocesso; o scanner agora entrega JSON para preservar caminhos com caracteres especiais. Quatro testes Python passaram, incluindo carregamento da UI real por Quickshell offscreen, ausência de mpv e duas instâncias independentes. `qmllint`, JSON e diff foram verificados. O merge de QA `865cf21` preservou Drop Shelf e Music ao reconciliar os conflitos em `Floating.qml` e `en.json`; os testes Node, Qt 6 e offscreen de Drop Shelf, Exposé e System Info continuaram aprovados. **Pendente:** reprodução de áudio real, troca rápida de abas, foco e multimonitor em Hyprland/Niri/Sway; não promover PR nem mesclar em `master` antes desses testes.

### 6. System Info (prioridade baixa, após avaliar valor diferencial)

**Origem:** `custom/overlay/src/quickshell/bar/faces/sysinfo/{SysInfoFace.qml,SideSysInfoFace.qml,sysinfo.sh}` e bloco de atalhos do `custom/install-addons.sh`.

**Objetivo:** oferecer a aparência de System Info como variante de `sysmon`, se agregadora de valor; aproveitar `SysData` em vez de executar polling duplicado. A origem cria um `Process` e `Timer` com intervalo de 2 segundos por face; não transportar esse coletor.

**Aceite:** dados coerentes com o SysMon existente e mesmas configurações de escala/orientação; sem polling adicional quando a variante está visível; clique para `btop` é opcional/configurável e não exige `kitty`; `en.json` cobre as novas opções.

**Verificação:** `qmllint`, testes de dados/uso de CPU e revisão das configurações Hyprland/Niri/Sway. **Dependência:** etapa 0.

### 7. Navegação IPC e atalhos opcionais (prioridade média/baixa)

**Origem:** seção Quickactions de `custom/install-addons.sh` (`toggle`, `previousSection`, `nextSection`, `collapse`, `expand`, `moveForward`, `moveBackward`).

**Objetivo:** definir interface IPC estável que enderece corretamente a tela/painel e publique exemplos de bindings por compositor. A origem injeta bindings Hyprland e lógica do painel com substituições textuais; usar implementação nativa pequena, sem patch do instalador.

**Aceite:** IPC identifica painel/tela de maneira previsível com dois monitores; esconder/expandir/navegar preserva foco e abas; ação indisponível retorna sem efeito destrutivo; atalhos são **opt-in** e não alteram `~/.config` automaticamente.

**Verificação:** testes manuais via `qs ... ipc call` no runtime local, casos sem painel ativo e revisão de exemplos Hyprland/Niri/Sway. **Dependência:** contrato de abas da etapa 2 e conclusão do checkpoint de integração das PRs.

## Critérios de integração para cada PR

1. Especificar arquivos copiados, adaptados e mantidos, e a referência de commit da origem; separar mudanças funcionais de ajustes de aparência.
2. Executar `git diff --check`, `qmllint` nos QML alterados quando o ambiente resolver imports, `shellcheck` nos scripts e validações direcionadas; registrar limitações de tooling explicitamente. Não interpretar erros de import do ambiente como falha comprovada da feature.
3. Validar interativamente pelo menos horizontal/vertical, tela única/múltipla, a ausência de dependências opcionais, reinício do shell e os recursos locais preexistentes. Verificar Hyprland, Niri e Sway quando a feature tocar o compositor.
4. Adicionar/ajustar traduções com fallback em `src/assets/languages/en.json` e documentar dependências/opções de ativação no README ou fluxo de configuração adequado.
5. Preservar licença AGPL-3.0-or-later do projeto e atribuições dos terceiros, particularmente a licença MIT do jogo Snake e créditos de ideias/código derivado.
6. Manter PR revertível e isolado; evitar scripts que façam `cp -a` sobre toda a instalação, patches por regex sem assertions de contexto, escrita em dotfiles pessoais ou reinício automático durante a importação.

## Decisões ainda abertas antes da implementação

- Determinar se Exposé deve ser um overview novo ou uma vista adicional sobre o seletor de janelas existente; reutilização reduz duplicação.
- Definir UX/configuração para habilitar módulos experimentais e dependências externas (`yt-dlp`, `ffmpeg`, `mpv`).
- Confirmar o contrato de compartilhamento do player (`mpv` e IPC) entre instâncias do Quickshell; implementar isolamento por instância ou serviço único controlado.
- Delimitar o comportamento em Niri/Sway para cada widget da origem que hoje importa `Quickshell.Hyprland`.
- Definir explicitamente a UX de cópia versus remoção para Drop Shelf (proposta: cópia sem remoção; remoção manual com undo).
- O contrato IPC da etapa 7 usa um único alvo `quickactions` no `FloatingController`, recebendo o nome exato da tela ou `cursor`; seletor ausente/desconhecido é recusado sem fallback. Confirmar o comportamento no runtime real multimonitor.

**Checkpoint:** etapas 1 e 2 implementadas em branches separadas e PRs draft. O merge real de integração foi concluído em `feat/integration-qa` (`b913d84`, `fb991e2`), e o conflito de `README.md` resolvido. Verificações estáticas de QML, JSON e whitespace passaram após o merge; também passaram anteriormente `shellcheck` dos scripts Exposé/SysInfo/mpv e `python3 -m py_compile` no bridge da origem. **Pendente:** QA funcional de yt-dlp e Snake, incluindo Hyprland/Niri/Sway, posições de barra e múltiplos monitores. Nenhuma PR foi integrada em `master` ou promovida a pronta para revisão automaticamente.

**Checkpoint Drop Shelf:** `d6763a7` na branch local `feat/quickactions-dropshelf`, dependente da branch Snake. Testes de modelo Node + Qt 6 e análise estática aprovados. A aceitação e a eventual PR continuam condicionadas ao QA funcional e ao plano de integração incremental; o `master` segue intocado.

**Checkpoint de QA conjunto (2026-10-12):** merge adicional da branch Drop Shelf em `feat/integration-qa` (`6d13c05`), sobre os merges de yt-dlp (`b913d84`) e Snake (`fb991e2`). O Git conciliou `README.md` e `src/assets/languages/en.json` automaticamente, **sem conflitos**. Worktree limpa após merge; `qmllint` em todos os QML alterados contra `master`, `jq` no JSON, testes Node/Qt 6 do Drop Shelf (cinco testes QML) e `git diff master..HEAD --check` passaram. Ainda falta verificar no runtime real os três recursos, inclusive rodar Drop Shelf em múltiplos monitores e confirmar o ciclo de vida das imagens. Esse checkpoint não substitui os merges sequenciais das PRs na branch principal.

**Checkpoint de persistência (2026-10-12):** `ddb2a95` corrige o carregamento inicial com `FileView.preload: false` (leitura explicitamente acionada após criar o diretório) e elimina a dependência de `onSaved` para permitir gravações subsequentes. O teste `tests/dropshelf-fileview.test.py` usou três instâncias temporárias Quickshell em modo `offscreen`, com diretórios XDG temporários: ausência inicial do arquivo, primeira gravação, duas atualizações consecutivas no mesmo processo e recuperação do último estado após reiniciar. Permissões do diretório 0700 comprovadas. `bf5729a` mesclou essa correção em `feat/integration-qa` sem conflitos; na QA passaram teste isolado, Node, Qt 6 (5/5), `qmllint` nos QML alterados, `jq` em `en.json` e `git diff master..HEAD --check`. O teste de persistência exerce a API FileView num harness isolado, não a UI real do Drop Shelf; concorrência entre instâncias/monitores, drag e importação de imagens ainda requerem QA interativa. `master` não foi alterada.

**Checkpoint de UI isolada (2026-10-12):** `tests/dropshelf-runtime.test.py` carrega uma cópia temporária do **próprio `DropShelf.qml`** em um Quickshell `offscreen`, substituindo somente as referências aos singletons de tema e tradução por mocks locais. Encontrou regressão reproduzível: remover, desfazer e remover rapidamente deixava a interface com dois itens, mas o arquivo persistido ainda continha três. `cf607dd` corrigiu o problema agrupando alterações no `FileView` com um timer de 100 ms e forçando `flushSave()` na destruição da aba. A suíte agora confirma inclusão de URL local, dois PNGs importados via processo/`stdin` com nomes distintos, remoção e desfazer, preservação dos arquivos importados ao remover, persistência após reinicialização e fechamento imediato da aba após editar. Merge de QA `fec0f56` aplicado sem conflitos. Na branch conjunta passaram o teste real de UI isolada, o teste anterior de FileView, Node, Qt 6 (5/5), `qmllint` de todos os QML alterados, `jq` e `git diff master..HEAD --check`; a worktree QA está limpa. **Pendente:** interação real de drag/drop, foco, quatro bordas, Niri/Hyprland/Sway, várias telas e corrida entre instâncias. Nem o desktop pessoal nem `master` foram alterados.

**Checkpoint Exposé (2026-10-12):** recuperada a origem exata `Mustafa2624/serpantinum-plus@1a4d80b` em clone efêmero sob `/tmp`. A implementação em `feat/expose-overview` (`93fbf10`) oferece módulo independente `expose`, botão próprio horizontal/vertical, miniaturas sob demanda, navegação por teclado e foco via `hyprctl dispatch focuswindow` com endereço validado. O estado de abertura é por face/tela, sem singleton que abriria overlays em monitores diferentes; `NumbersFace` e `PickWindow` permaneceram intactos. O módulo é oculto quando `SystemInfo.desktopEnv` não identifica Hyprland; não injeta atalhos nem edita dotfiles. Acrescentados fallback inglês, documentação de ativação opcional, teste Node para layout e dispatch seguro e teste de carregamento QML isolado que verifica visibilidade no Hyprland simulado e ocultação no Niri/Sway. O teste QML usa mocks para os singletons e substitui *somente no harness* o invólucro `PanelWindow`, indisponível no modo offscreen. `qmllint`, `shellcheck`, `jq`, Node e teste Quickshell isolado passaram. O merge na `feat/integration-qa` (`7bda533`) não apresentou conflitos; testes Node/Qt 6 (5/5), `dropshelf-runtime.test.py`, `dropshelf-fileview.test.py`, `expose-runtime.test.py`, lint de todos os QML alterados e `git diff master..HEAD --check` passaram, árvore QA limpa. **Pendente:** sessão Hyprland real para screenshots/foco, janelas especiais, fullscreen, múltiplos monitores e foco após fechamento; Niri/Sway foram verificados apenas por simulação offscreen. Nada foi integrado em `master` nem aplicado ao desktop pessoal.


## Checkpoint: System Info (2026-10-12)

- Adaptado o módulo `sysinfo` da fork Mustafa2624/serpantinum-plus como módulo opcional independente em `feat/sysinfo-face` (`0aa7348`), com estatísticas CPU/RAM/temperatura na barra horizontal e botão na vertical, sem substituir `sysmon`. Usa `SysData` existente, sem script/polling adicional. `bar.sysinfoCommand` aceita apenas arrays de argumentos e é opcional; não exige `kitty`.
- A branch foi enviada ao `origin` e o PR draft [#4](https://github.com/Khorea1/serpantinum/pull/4) está aberto, com `mergeable=true` confirmado pelo GitHub.
- `feat/integration-qa` integrou `feat/sysinfo-face` sem conflitos (`51aa607`); `master` permanece intacta. Passaram testes QML offscreen de ciclo de assinaturas e comandos, testes Node, regressões offscreen de Exposé e Drop Shelf, 5 testes Qt de Drop Shelf, `qmllint`, `shellcheck`, i18n JSON e `git diff --check`.
- QA restante: verificar composição real em Hyprland/Niri/Sway, posicionamento horizontal/vertical, atualização de métricas e clique com terminal configurado. Nenhuma sessão desktop real foi reiniciada.
- Registro no Beads (`serp-r81.7`) e `br sync --flush-only` pendentes: consulta agrupada ao Beads foi bloqueada pela revisão de segurança da ferramenta; retomar após confirmação/autorização da ação. Preservar o estado preexistente de `dev-notes`.

## Checkpoint: Quickactions IPC (2026-10-12)

- Branch isolada `feat/quickactions-ipc` sobre `feat/quickactions-snake`, commit `3a95e50`; merge de integração QA `5446c9c`. A origem `Mustafa2624/serpantinum-plus@1a4d80b` implementava um `IpcHandler` com alvo repetido por monitor; a adaptação usa um único handler no `FloatingController`, com roteamento para a tela nomeada ou a tela sob o cursor. Não há fallback silencioso para outra tela e nenhum arquivo pessoal foi alterado.
- Branch publicada em `origin`; [PR #6 draft](https://github.com/Khorea1/serpantinum/pull/6) aberta contra `feat/quickactions-snake` (PR #2). O GitHub confirmou um commit, seis arquivos e estado `MERGEABLE`; isso não substitui QA manual ou CI.
- API `quickactions` documentada no README: `toggle`, `show`, `hide`, `nextSection`, `previousSection`, `expand`, `collapse`, `moveForward`, `moveBackward`; todos exigem o argumento monitor (`cursor` ou nome exato). A navegação respeita a orientação, mantém a aba ativa e a movimentação ignora a borda ocupada pela barra. Exemplos de bindings Hyprland, Niri e Sway são apenas opt-in.
- Testes: 3 casos Node, 5 verificações Qt 6 isoladas da feature, `qmllint` e `git diff --check` aprovados. Na worktree `feat/integration-qa`: 6 testes Node e 10 verificações Qt 6 passaram; regressão Quickshell offscreen de Drop Shelf (FileView e UI), Exposé (3 compositores simulados), SysInfo e 4 testes Music também passaram. Merge sem conflitos; master intacta.
- **Pendente:** executar os comandos `serpantinum ipc call quickactions ... <monitor>` em duas telas reais, com as quatro posições da barra, foco, painel fixado e alternância rápida de abas, testando Hyprland/Niri/Sway. Manter PR draft e não mesclar em `master` antes desse QA manual.

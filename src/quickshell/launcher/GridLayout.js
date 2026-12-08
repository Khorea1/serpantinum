// Keep grid dimensions and selection policy independent of the QML views.
function boundedInt(value, fallback, min, max) {
    const n = Number(value);
    return Number.isFinite(n) && n > 0 ? Math.max(min, Math.min(max, Math.floor(n))) : fallback;
}

function columnsFor(width, requested, minimumWidth) {
    return Math.max(1, Math.min(boundedInt(requested, 5, 2, 10), Math.floor(Math.max(0, width) / Math.max(1, minimumWidth))));
}

function visibleRows(count, columns, requested, availableHeight, cellHeight) {
    if (count <= 0) return 0;
    return Math.min(Math.ceil(count / Math.max(1, columns)), boundedInt(requested, 3, 1, 8), Math.max(1, Math.floor(Math.max(0, availableHeight) / Math.max(1, cellHeight))));
}

function move(index, count, columns, direction) {
    if (count <= 0) return -1;
    if (index < 0 || index >= count) return 0;
    const cols = Math.max(1, columns);
    if (direction === 'down') return index + cols < count ? index + cols : (Math.floor(index / cols) < Math.floor((count - 1) / cols) ? count - 1 : index);
    if (direction === 'up') return index >= cols ? index - cols : index;
    if (direction === 'left') return Math.max(0, index - 1);
    if (direction === 'right') return Math.min(count - 1, index + 1);
    return index;
}

function active(layout, tab, specialQuery) {
    return layout === 'grid' && tab === 0 && !specialQuery;
}

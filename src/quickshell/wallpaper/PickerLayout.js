function style(value) {
    return value === "grid" || value === "gallery" ? value : "classic";
}

function columns(width, minimumWidth) {
    if (!Number.isFinite(width) || !Number.isFinite(minimumWidth) || minimumWidth <= 0) return 1;
    return Math.max(1, Math.floor(width / minimumWidth));
}

function moveVertical(index, count, cols, direction) {
    if (count <= 0) return -1;
    if (index < 0 || index >= count) return 0;
    cols = Math.max(1, Math.floor(cols) || 1);
    if (direction < 0) return index >= cols ? index - cols : index;
    if (direction > 0 && Math.floor(index / cols) < Math.floor((count - 1) / cols))
        return Math.min(index + cols, count - 1);
    return index;
}

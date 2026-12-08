// Geometry uses visible slots, while activation keeps the original workspace index.
function shownIndices(count, isShown) {
    const result = [];
    for (let i = 0; i < count; ++i)
        if (isShown(i)) result.push(i);
    return result;
}

function length(count, size, gap) {
    return count > 0 ? count * size + (count - 1) * gap : 0;
}

function center(indices, activeIndex, size, gap) {
    const slot = indices.indexOf(activeIndex);
    return slot < 0 ? -1 : slot * (size + gap) + size / 2;
}

function beam(first, second, maxLength) {
    const clamp = value => Math.max(0, Math.min(maxLength, value));
    const start = clamp(Math.min(first, second));
    const end = clamp(Math.max(first, second));
    return { start: start, length: end - start };
}

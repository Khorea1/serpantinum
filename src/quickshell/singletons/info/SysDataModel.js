.pragma library

function decode(line) {
    const fields = String(line || "").trim().split("|");
    if (fields.length !== 9 || fields.some(field => !field.trim())) return null;
    const values = fields.map(Number);
    if (values.some(value => !Number.isFinite(value))) return null;
    const [cpu, ramPercent, ramGb, temp, netRx, netTx, diskPercent, diskGb, diskTotalGb] = values;
    if ([cpu, ramPercent, diskPercent].some(value => value < 0 || value > 100 || !Number.isInteger(value))) return null;
    if ([ramGb, netRx, netTx, diskGb, diskTotalGb].some(value => value < 0)) return null;
    if (!Number.isInteger(temp)) return null;
    return { cpu, ramPercent, ramGb, temp, netRx, netTx, diskPercent, diskGb, diskTotalGb };
}

function formatGb(gb) {
    const units = "GTPEZY";
    let value = Number(gb), i = 0;
    while (value >= 1023.95 && i < units.length - 1) {
        value /= 1024;
        i++;
    }
    return value.toFixed(1) + units[i];
}

function formatBytes(bytes) {
    if (!Number.isFinite(bytes) || bytes < 1) return "0 B/s";
    const k = 1024, sizes = ["B/s", "KB/s", "MB/s", "GB/s"];
    const i = Math.min(sizes.length - 1, Math.floor(Math.log(bytes) / Math.log(k)));
    return parseFloat((bytes / Math.pow(k, i)).toFixed(1)) + " " + sizes[i];
}

.pragma library

// The answers of the launcher that come from programs (LauncherSearch.qml): files and qalc.

// The files of every source, each once: names, documents, then text.
function files(sources) {
    const seen = {};
    return ["names", "documents", "text"].reduce((list, name) => list.concat(sources[name] ?? []), []).filter(file => {
        if (seen[file.path])
            return false;
        seen[file.path] = true;
        return true;
    });
}

// What qalc is asked: a decimal comma between digits becomes a dot (qalc reads one or the other, never both,
// and in Italian it took "3.5" for 35); after "to" or "->" a minus keeps the answer in one unit instead of
// "3 mi + 188 yd + …"; a leading minus would read as an option.
function expression(text) {
    const plain = text.replace(/(\d),(\d)/g, "$1.$2").replace(/(\s(?:to|->|→)\s+)(?=[^\s+-])/g, "$1-");
    return plain.startsWith("-") ? "0" + plain : plain;
}

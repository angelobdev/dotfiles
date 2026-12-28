.pragma library

// Whether an item is in a window of the shell with a solid background (Settings): an item around it says so with
// solidPanel. The cards take the colours of such a window there, and those of a clear surface in a side panel.
function solid(item) {
    for (let around = item?.parent; around; around = around.parent)
        if (around.solidPanel === true)
            return true;
    return false;
}

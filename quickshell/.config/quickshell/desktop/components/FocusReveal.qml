import QtQuick

// Keeps the focused item in sight: when the focus moves to an item outside what a scrolling view around it shows, the
// view scrolls just enough. Only then, so it never works against the user's own scrolling; and not for a click, whose
// item is under the pointer already and would move away from it.
QtObject {
    id: root
    // The item with the focus (Window.activeFocusItem).
    property Item item: null
    // Kept between the item and the edge of the view.
    property real margin: 8
    // Where a view goes to show an item, along one axis: offset when it shows all of it, or a part of one that
    // does not fit.
    function target(start, size, offset, length, first, last) {
        const end = start + size;
        if (start >= offset && end <= offset + length || size > length && end > offset && start < offset + length)
            return offset;
        const next = start < offset || size > length ? start - margin : end + margin - length;
        return Math.max(first, Math.min(last, next));
    }
    function reveal() {
        const reason = item?.focusReason;
        if (!item || reason === Qt.MouseFocusReason)
            return;
        const byTab = reason === Qt.TabFocusReason || reason === Qt.BacktabFocusReason;
        for (let view = item.parent; view; view = view.parent) {
            // A list scrolls to its current item itself, with its own animation.
            if (!(view instanceof Flickable) || view.dragging || view.currentItem === item && !byTab)
                continue;
            const at = item.mapToItem(view.contentItem, 0, 0);
            const left = view.originX - view.leftMargin;
            const top = view.originY - view.topMargin;
            // What floats over the top of the view, as the header of Settings.
            const cover = view.covered ?? view.parent?.covered ?? 0;
            const x = target(at.x, item.width, view.contentX, view.width, left, Math.max(left, view.originX + view.contentWidth + view.rightMargin - view.width));
            const y = target(at.y, item.height, view.contentY + cover, view.height - cover, top + cover, Math.max(top, view.originY + view.contentHeight + view.bottomMargin - view.height) + cover) - cover;
            if (x === view.contentX && y === view.contentY)
                continue;
            view.cancelFlick();
            view.contentX = x;
            view.contentY = y;
        }
    }
    // Once per event, after what moved the focus is done (a field that opens and takes it).
    onItemChanged: Qt.callLater(reveal)
}

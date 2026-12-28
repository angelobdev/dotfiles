import QtQuick
import QtQuick.Controls
import QtTest
import "../../quickshell/.config/quickshell/desktop/components"

TestCase {
    id: test
    name: "FocusReveal"
    visible: true
    when: windowShown
    width: 400
    height: 300

    FocusReveal {
        item: test.Window.activeFocusItem
    }
    Item {
        id: elsewhere
    }
    // A page: a scroll view taller than its window, with a list of its own at the end.
    ScrollView {
        id: scroll
        width: 200
        height: 200
        contentWidth: availableWidth
        Column {
            Repeater {
                id: buttons
                model: 10
                Button {
                    height: 40
                }
            }
            ListView {
                id: inner
                width: 180
                height: 80
                model: 10
                cacheBuffer: 1000
                delegate: Button {
                    height: 40
                }
            }
            TextArea {
                id: tall
                height: 500
            }
        }
    }
    // The delegates themselves have the focus here and the arrow keys move it, as in the lists of fonts and icons.
    ListView {
        id: list
        x: 220
        width: 150
        height: 100
        model: 20
        cacheBuffer: 1000
        keyNavigationEnabled: true
        highlightMoveDuration: 200
        delegate: Button {
            height: 40
        }
    }
    readonly property Item page: scroll.contentItem

    function init() {
        elsewhere.forceActiveFocus();
        page.contentY = 0;
        inner.contentY = 0;
        list.currentIndex = 0;
        list.positionViewAtBeginning();
        wait(0);
    }
    function test_tab_scrolls_just_enough() {
        buttons.itemAt(0).forceActiveFocus(Qt.TabFocusReason);
        for (let i = 1; i < 5; i++)
            keyClick(Qt.Key_Tab);
        verify(buttons.itemAt(4).activeFocus);
        wait(0);
        compare(page.contentY, 0);
        keyClick(Qt.Key_Tab);
        tryCompare(page, "contentY", 6 * 40 + 8 - 200);
        for (let i = 0; i < 5; i++)
            keyClick(Qt.Key_Tab, Qt.ShiftModifier);
        verify(buttons.itemAt(0).activeFocus);
        tryCompare(page, "contentY", 0);
    }
    function test_every_view_around_the_item_scrolls() {
        inner.itemAtIndex(5).forceActiveFocus(Qt.TabFocusReason);
        tryCompare(inner, "contentY", 6 * 40 + 8 - 80);
        tryCompare(page, "contentY", 400 + 72 + 8 - 200);
    }
    function test_scrolling_by_hand_stays() {
        buttons.itemAt(0).forceActiveFocus(Qt.TabFocusReason);
        wait(0);
        page.contentY = 150;
        wait(20);
        compare(page.contentY, 150);
    }
    function test_a_click_does_not_move_the_page() {
        page.contentY = 20;
        mouseClick(buttons.itemAt(0), 5, 30);
        verify(buttons.itemAt(0).activeFocus);
        wait(20);
        compare(page.contentY, 20);
    }
    function test_an_item_taller_than_the_page_stays_where_it_is() {
        page.contentY = 600;
        tall.forceActiveFocus(Qt.TabFocusReason);
        wait(20);
        compare(page.contentY, 600);
        elsewhere.forceActiveFocus();
        page.contentY = 0;
        wait(0);
        tall.forceActiveFocus(Qt.TabFocusReason);
        tryCompare(page, "contentY", 480 - 8);
    }
    function test_a_list_keeps_its_own_way_to_the_current_item() {
        list.forceActiveFocus();
        list.currentIndex = 6;
        verify(list.currentItem.activeFocus);
        wait(0);
        verify(list.contentY < 7 * 40 - 100, "the list still animates");
        tryCompare(list, "contentY", 7 * 40 - 100);
        // Tab goes back to it wherever the list was scrolled.
        list.itemAtIndex(7).forceActiveFocus(Qt.TabFocusReason);
        list.contentY = 400;
        list.itemAtIndex(6).forceActiveFocus(Qt.BacktabFocusReason);
        tryCompare(list, "contentY", 6 * 40 - 8);
    }
}

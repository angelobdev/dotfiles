import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/services/LauncherGrid.js" as Grid

TestCase {
    name: "LauncherGrid"
    function apps(count) {
        return Array.from({
            length: count
        }, (_, index) => ({
                    id: "app" + index,
                    categories: index % 2 ? ["GNOME", "Office"] : ["Qt", "Settings"]
                }));
    }

    function test_categories() {
        const list = apps(2).concat([{
                id: "bare"
            }]);
        compare(Grid.used(list), ["office", "system"]);
        verify(Grid.belongs(list[1], "office"));
        verify(!Grid.belongs(list[0], "office"));
        verify(!Grid.belongs(list[2], "system"));
        verify(Grid.belongs(list[2], ""));
    }

    function test_rows() {
        const grid = Grid.rows(apps(2), apps(4), 3);
        compare(grid.map(row => row.first), [0, -1, 2, 5]);
        compare(grid.map(row => row.entries.length), [2, 0, 3, 1]);
        compare(Grid.at(grid, 1).id, "app1");
        compare(Grid.at(grid, 5).id, "app3");
        compare(Grid.at(grid, 6), null);
        compare(Grid.rows([], apps(2), 3).length, 1);
        compare(Grid.rows([], [], 3).length, 0);
    }

    function test_moves() {
        const grid = Grid.rows(apps(2), apps(4), 3);
        compare(Grid.move(grid, 1, 1, 0), 2);
        compare(Grid.move(grid, 5, 1, 0), 5);
        compare(Grid.move(grid, 0, -1, 0), 0);
        // Down skips the line and keeps the column; a short row gives its last app.
        compare(Grid.move(grid, 1, 0, 1), 3);
        compare(Grid.move(grid, 4, 0, 1), 5);
        compare(Grid.move(grid, 4, 0, -1), 1);
        compare(Grid.move(grid, 0, 0, -1), 0);
        compare(Grid.move(grid, 5, 0, 1), 5);
        compare(Grid.move([], 3, 0, 1), 0);
    }
}

import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/services/DesktopGrid.js" as Grid

TestCase {
    name: "DesktopGrid"
    function test_down_then_left() {
        compare(Grid.place(["a", "b", "c"], {}, 2, 2), {
            a: [0, 0],
            b: [0, 1],
            c: [1, 0]
        });
        compare(Object.keys(Grid.place(["a", "b", "c"], {}, 1, 2)), ["a", "b"], "no cell past the last");
    }
    function test_own_cells_first() {
        compare(Grid.place(["a", "b", "c"], {
            c: [0, 0],
            b: [9, 9]
        }, 2, 2), {
            c: [0, 0],
            a: [0, 1],
            b: [1, 0]
        }, "a cell of a larger monitor is not on this grid");
        compare(Grid.place(["a", "b"], {
            a: [1, 1],
            b: [1, 1]
        }, 2, 2), {
            a: [1, 1],
            b: [0, 0]
        });
    }
    function test_move() {
        const cells = {
            a: [0, 0],
            b: [0, 1],
            c: [1, 0]
        };
        compare(Grid.move(cells, ["a", "b"], 2, 0, 3, 2), {
            a: [2, 0],
            b: [2, 1],
            c: [1, 0]
        });
        compare(Grid.move(cells, ["a", "b"], 0, 1, 3, 2), cells, "outside");
        compare(Grid.move(cells, ["a"], 1, 0, 3, 2), cells, "on another icon");
        compare(Grid.move(cells, ["a"], 0, 0, 3, 2), cells);
    }
    function test_parse() {
        compare(Grid.parse('{"a": [1, 2], "b": [-1, 0], "c": "x", "d": [1]}'), {
            a: [1, 2]
        });
        compare(Grid.parse("broken"), {});
    }
}

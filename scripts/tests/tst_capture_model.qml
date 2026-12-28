import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/capture/CaptureModel.js" as CaptureModel

TestCase {
    name: "CaptureModel"
    readonly property var bounds: ({
            width: 1728,
            height: 1080
        })
    readonly property real density: 5 / 3
    function rect(x, y, width, height) {
        return {
            x: x,
            y: y,
            width: width,
            height: height
        };
    }
    function line(kind, x1, y1, x2, y2) {
        return {
            id: 1,
            kind: kind,
            size: 1,
            x1: x1,
            y1: y1,
            x2: x2,
            y2: y2
        };
    }
    function whole(value) {
        fuzzyCompare(value * density, Math.round(value * density), 0.0001);
    }

    function test_areasFallOnPixels() {
        const area = CaptureModel.between(Qt.point(500.4, 300.7), Qt.point(100.1, 50.3), bounds, density);
        for (const side of [area.x, area.y, area.width, area.height])
            whole(side);
        fuzzyCompare(area.x, 100.1, 0.31);
        fuzzyCompare(area.width, 400.3, 0.61);
        compare(CaptureModel.between(Qt.point(-50, -5), Qt.point(9000, 9000), bounds, density), rect(0, 0, 1728, 1080));
    }
    function test_moveStaysInside() {
        const area = rect(1500, 900, 200, 100);
        const moved = CaptureModel.shifted(area, 500, 500, bounds, 1);
        compare(moved, rect(1528, 980, 200, 100));
        compare(CaptureModel.shifted(area, -5000, -5000, bounds, 1), rect(0, 0, 200, 100));
    }
    function test_handles() {
        const area = rect(100, 100, 200, 100);
        compare(CaptureModel.handles(area).length, 8);
        compare(CaptureModel.handleAt(area, 103, 98, 10), "nw");
        compare(CaptureModel.handleAt(area, 200, 205, 10), "s");
        compare(CaptureModel.handleAt(area, 200, 150, 10), "");
        compare(CaptureModel.resized(area, "e", 50, 70, bounds, 1), rect(100, 100, 250, 100));
        // Past the opposite side it turns over.
        compare(CaptureModel.resized(area, "e", -250, 0, bounds, 1), rect(50, 100, 50, 100));
    }
    function test_windows() {
        const window = (address, floating, order, area) => Object.assign({
                address: address,
                floating: floating,
                order: order
            }, area);
        const list = CaptureModel.stacked([window("tiled", false, 0, rect(0, 0, 800, 800)), window("old", true, 2, rect(100, 100, 300, 300)), window("new", true, 1, rect(300, 300, 300, 300)), window("aside", false, 3, rect(900, 0, 500, 800))]);
        compare(list.map(w => w.address), ["new", "old", "tiled", "aside"]);
        compare(CaptureModel.windowAt(list, 350, 350).address, "new");
        compare(CaptureModel.windowAt(list, 1700, 1000), null);
        compare(list.map(w => CaptureModel.covered(w, list)), [false, true, true, false]);
    }
    function test_barPlace() {
        const bar = Qt.size(600, 46);
        compare(CaptureModel.place(bar, rect(500, 100, 400, 300), bounds, 12), {
            x: 400,
            y: 412
        });
        compare(CaptureModel.place(bar, rect(0, 700, 100, 380), bounds, 12), {
            x: 12,
            y: 642
        });
        // No room under or over it: inside.
        compare(CaptureModel.place(bar, rect(0, 0, 1728, 1080), bounds, 12).y, 1022);
    }
    function test_history() {
        let state = CaptureModel.pushed(CaptureModel.pushed(CaptureModel.history(), ["a"]), ["a", "b"]);
        state = CaptureModel.undone(state);
        compare(CaptureModel.marks(state), ["a"]);
        compare(CaptureModel.marks(CaptureModel.redone(CaptureModel.redone(state))), ["a", "b"]);
        // Something new after an undo: what was undone is gone.
        state = CaptureModel.redone(CaptureModel.pushed(state, ["a", "c"]));
        compare(CaptureModel.marks(state), ["a", "c"]);
        for (let i = 0; i < 5; ++i)
            state = CaptureModel.undone(state);
        compare(CaptureModel.marks(state), []);
    }
    function test_marks() {
        const square = CaptureModel.drawn(line("rectangle", 100, 100, 100, 100), 160, 80, true);
        compare([square.x2, square.y2], [160, 40]);
        const level = CaptureModel.drawn(line("arrow", 0, 0, 0, 0), 100, 8, true);
        fuzzyCompare(level.y2, 0, 0.001);
        verify(CaptureModel.empty(line("ellipse", 10, 10, 11, 11)));
        verify(!CaptureModel.empty(line("number", 10, 10, 10, 10)));
        compare(CaptureModel.nextNumber([
            {
                kind: "number",
                number: 4
            },
            {
                kind: "text"
            }
        ]), 5);
        const pen = Object.assign(line("pen", 0, 0, 0, 0), {
            points: [
                {
                    x: 5,
                    y: 9
                },
                {
                    x: 25,
                    y: 3
                }
            ]
        });
        compare(CaptureModel.box(CaptureModel.moved(pen, 10, 10)), rect(15, 13, 20, 6));
        compare(CaptureModel.markAt([pen], 28, 6), 1);
        compare(CaptureModel.markAt([pen], 60, 60), 0);
    }
    function test_paths() {
        compare(CaptureModel.arrowPath(line("arrow", 5, 5, 5, 5)), "");
        verify(CaptureModel.arrowPath(line("arrow", 0, 0, 100, 0)).includes("L 100.00 0.00"));
        const dot = CaptureModel.penPath([
            {
                x: 1,
                y: 2
            }
        ]);
        verify(!dot.includes("NaN"));
        compare(CaptureModel.inkOn(Qt.color("#ffcc00")), "#000000");
        compare(CaptureModel.inkOn(Qt.color("#ff3b30")), "#ffffff");
    }
}

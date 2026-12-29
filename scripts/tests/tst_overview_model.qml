import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/overview/OverviewModel.js" as OverviewModel

TestCase {
    name: "OverviewModel"
    readonly property var area: ({
            x: 48,
            y: 200,
            width: 1632,
            height: 800
        })
    function window(key, x, y, width, height) {
        return {
            key: key,
            x: x,
            y: y,
            width: width,
            height: height
        };
    }
    function overlap(a, b) {
        return a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
    }
    function verifyLaidOut(windows) {
        const slots = OverviewModel.arrange(windows, area, 28);
        const keys = Object.keys(slots);
        compare(keys.length, windows.length);
        for (const key of keys) {
            const slot = slots[key];
            verify(slot.x >= area.x - 1 && slot.x + slot.width <= area.x + area.width + 1, key + " fits across");
            verify(slot.y >= area.y - 1 && slot.y + slot.height <= area.y + area.height + 1, key + " fits down");
            for (const other of keys)
                verify(key === other || !overlap(slot, slots[other]), key + " and " + other + " are apart");
            const from = windows.find(w => w.key === key);
            verify(slot.width <= from.width + 1, key + " is not larger than it is");
            verify(Math.abs(slot.width / slot.height - from.width / from.height) < 0.05, key + " keeps its shape");
        }
        return slots;
    }

    function test_nothing() {
        compare(OverviewModel.arrange([], area, 28), {});
        compare(OverviewModel.arrange([window("a", 0, 0, 10, 10)], {
            x: 0,
            y: 0,
            width: 0,
            height: 0
        }, 28), {});
    }
    function test_oneWindowIsCentred() {
        const slot = verifyLaidOut([window("a", 8, 46, 1712, 1026)]).a;
        verify(Math.abs(slot.x + slot.width / 2 - (area.x + area.width / 2)) <= 1);
        verify(Math.abs(slot.y + slot.height / 2 - (area.y + area.height / 2)) <= 1);
    }
    function test_sideBySideStaysSideBySide() {
        const slots = verifyLaidOut([window("right", 872, 46, 848, 1026), window("left", 8, 46, 848, 1026)]);
        verify(slots.left.x < slots.right.x);
        compare(slots.left.y, slots.right.y);
    }
    function test_overlappingAndMany() {
        verifyLaidOut([window("a", 100, 100, 900, 600), window("b", 120, 120, 900, 600), window("c", 140, 140, 300, 200)]);
        const many = [];
        for (let i = 0; i < 14; ++i)
            many.push(window("w" + i, (i * 137) % 900, (i * 91) % 500, 300 + (i * 53) % 900, 200 + (i * 37) % 700));
        verifyLaidOut(many);
    }
    function test_arrows() {
        const slots = {
            a: window("a", 0, 0, 100, 100),
            b: window("b", 120, 0, 100, 100),
            c: window("c", 60, 120, 100, 100)
        };
        compare(OverviewModel.neighbour(slots, "", 1, 0), "a");
        compare(OverviewModel.neighbour(slots, "gone", 1, 0), "a");
        compare(OverviewModel.neighbour(slots, "a", 1, 0), "b");
        compare(OverviewModel.neighbour(slots, "b", 1, 0), "b");
        compare(OverviewModel.neighbour(slots, "b", 0, 1), "c");
        compare(OverviewModel.neighbour(slots, "c", 0, -1), "a");
        compare(OverviewModel.neighbour({}, "", 1, 0), "");
    }
    function test_letGo() {
        // Slowly: the nearer end. A flick: its way, wherever it was.
        compare([[0.4, 0], [0.6, 0], [0.2, 2], [0.8, -2], [0.6, -0.3]].map(at => OverviewModel.letGo(at[0], at[1], 320).open), [false, true, true, false, true]);
        // The animation starts at the speed of the fingers: the slope of its curve.
        for (const at of [[0.5, 1], [0.3, 3], [0.7, -2]]) {
            const way = OverviewModel.letGo(at[0], at[1], 320);
            const left = way.open ? 1 - at[0] : at[0];
            fuzzyCompare(way.curve[1] / way.curve[0] * left / (way.duration / 1000), Math.abs(at[1]), 0.05);
        }
        verify(OverviewModel.letGo(0.5, 20, 320).duration < 150);
        compare(OverviewModel.letGo(1, 1, 320).duration, 0);
        compare(OverviewModel.letGo(0.5, 1, 0).duration, 0);
    }
    function test_desktopKeys() {
        compare(["1", "9", "0", "a", "", "12"].map(OverviewModel.desktopOf), [1, 9, 10, 0, 0, 0]);
    }
}

import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/dock/DockFanModel.js" as FanModel

TestCase {
    name: "DockFanModel"

    function test_capacityLeavesARowForTheFolder() {
        compare(FanModel.capacity(640, 62, 10), 9);
        compare(FanModel.capacity(2000, 62, 10), 10);
        compare(FanModel.capacity(50, 62, 10), 0);
    }

    function test_rowsLeanToTheRight() {
        const low = FanModel.place(0, 62, 500);
        const high = FanModel.place(9, 62, 500);
        compare(low.y, 31);
        verify(low.x < 1);
        verify(high.x > 50 && high.x < 120);
        verify(high.angle > low.angle && high.angle < 20);
    }

    function test_noFurtherThanTheRoom() {
        compare(FanModel.place(9, 62, 20).x, 20);
        compare(FanModel.place(9, 62, -5).x, 0);
        compare(FanModel.place(9, 62, 20).angle, 0);
    }
}

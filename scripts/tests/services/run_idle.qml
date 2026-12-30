import QtQuick
import QtTest
import "../services"

// Keep awake for a set time.
TestCase {
    name: "Idle"
    function cleanup() {
        Idle.setKeepAwake(false);
    }

    function test_aSetTimeEnds() {
        Idle.start(30);
        compare([Idle.keepAwake, Idle.timed, Idle.minutesLeft], [true, true, 30]);
        // As after a sleep longer than that.
        SessionState.keepAwakeUntil = Date.now() - 1000;
        tryCompare(Idle, "keepAwake", false, 3000);
        compare([Idle.timed, SessionState.keepAwakeUntil], [false, 0]);
    }

    function test_theSwitchHasNoLimit() {
        Idle.start(60);
        Idle.setKeepAwake(true);
        compare([Idle.keepAwake, Idle.timed], [true, false]);
        Idle.start(60);
        Idle.setKeepAwake(false);
        compare([Idle.keepAwake, Idle.timed, Idle.minutesLeft], [false, false, 0]);
    }
}

import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/services/BatteryModel.js" as BatteryModel

TestCase {
    name: "BatteryModel"

    function state(changes) {
        return Object.assign({
            present: true,
            onBattery: true,
            discharging: true,
            level: 0,
            announced: 0
        }, changes);
    }
    function device(path, percent) {
        return {
            nativePath: path,
            percentage: percent / 100
        };
    }
    // What a poll warns about, and what it remembers, with a limit of 15.
    function poll(devices, warned) {
        const result = BatteryModel.peripherals(devices, warned, 15);
        return [result.warn.map(d => d.nativePath).join(), result.warned.join()];
    }

    function test_percentIsWhole() {
        compare(BatteryModel.percent(0.295), 30);
        compare(BatteryModel.percent(1), 100);
        // UPower not read yet.
        compare(BatteryModel.percent(undefined), 0);
    }

    function test_theLimitsBelongToTheirLevel() {
        const levels = [21, 20, 11, 10, 0].map(percent => BatteryModel.level(true, percent, 20, 10));
        compare(levels, [0, 1, 1, 2, 2]);
    }

    function test_onTheChargerNoLevelIsLow() {
        compare(BatteryModel.level(false, 5, 20, 10), 0);
    }

    function test_aCriticalLimitOverTheLowOneWins() {
        compare(BatteryModel.level(true, 15, 10, 30), 2);
    }

    function test_eachLevelWarnsOncePerDischarge() {
        compare(BatteryModel.action(state()), "");
        compare(BatteryModel.action(state({
            level: 1
        })), "warn");
        compare(BatteryModel.action(state({
            level: 1,
            announced: 1
        })), "");
        compare(BatteryModel.action(state({
            level: 2,
            announced: 1
        })), "warn");
        // Back over the critical level: still announced.
        compare(BatteryModel.action(state({
            level: 1,
            announced: 2
        })), "");
    }

    function test_theChargerResets() {
        compare(BatteryModel.action(state({
            onBattery: false,
            discharging: false,
            announced: 2
        })), "reset");
    }

    function test_aBatteryNotReadYetIsNotACharger() {
        for (const onBattery of [true, false])
            compare(BatteryModel.action(state({
                present: false,
                onBattery: onBattery,
                discharging: false,
                announced: 1
            })), "");
        // On battery, just read: the level follows.
        compare(BatteryModel.action(state({
            discharging: false,
            announced: 1
        })), "");
    }

    function test_powerSaverComesWithTheFirstWarningOnly() {
        verify(BatteryModel.saves(0, true));
        verify(!BatteryModel.saves(1, true));
        verify(!BatteryModel.saves(0, false));
    }

    function test_aLowDeviceWarnsOnce() {
        compare(poll([device("pen", 16), device("mouse", 15)], []), ["mouse", "mouse"]);
        compare(poll([device("mouse", 12)], ["mouse"]), ["", "mouse"]);
    }

    function test_aDeviceCountsAsChargedWellOverTheLimit() {
        compare(poll([device("mouse", 25)], ["mouse"]), ["", "mouse"]);
        compare(poll([device("mouse", 26)], ["mouse"]), ["", ""]);
    }

    function test_aDeviceThatIsAwayKeepsItsWarning() {
        compare(poll([device("mouse", 80)], ["pen"]), ["", "pen"]);
        compare(poll([], ["pen"]), ["", "pen"]);
    }

    function test_noLevelIsNoWarning() {
        compare(poll([device("pen", 0)], []), ["", "pen"]);
    }
}

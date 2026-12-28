import QtQuick
import QtTest
import StandIns
import Quickshell.Hyprland
import Quickshell.Services.UPower
import "../services"
import ".."

// The rotation, the menu each monitor shows and the battery.
TestCase {
    name: "Screens"

    function test_rotation() {
        Tablet.enabled = true;
        const applied = () => Stand.process("rotation.py apply")?.command[3] ?? "";
        Stand.file("rotation.lua").load("return { transform = 1 }");
        Stand.file("tablet.json").load({
            tablet: false
        });
        // A laptop is upright, whatever was saved.
        compare([Tablet.transform, applied()], [0, "0"]);
        Stand.process("rotation.py apply").answer("");
        Stand.process("rotation.py probe").answer({
            available: true
        });
        Tablet.request("on");
        // The first time from the saved rotation.
        compare([Tablet.transform, applied()], [1, "1"]);
        const sensor = Stand.process("rotation.py watch");
        verify(sensor.running);
        sensor.say({
            orientation: "left-up",
            transform: 3
        });
        // A change while the last one is applied runs after it.
        compare([Tablet.transform, applied()], [3, "1"]);
        Stand.process("rotation.py apply").answer("");
        compare(applied(), "3");
        Stand.process("rotation.py apply").answer("");
        // Lying flat says no transform.
        sensor.say({
            orientation: "flat"
        });
        compare(Tablet.transform, 3);
        SessionState.rotationLock = true;
        verify(!sensor.running);
        compare(Tablet.transform, 3);
        SessionState.rotationLock = false;
        Tablet.request("off");
        compare([Tablet.transform, applied()], [0, "0"]);

        const monitors = Stand.process("hyprctl monitors -j");
        const listed = (a, b) => [
                {
                    name: "A",
                    transform: a
                },
                {
                    name: "B",
                    transform: b
                }
            ];
        monitors.answer(listed(0, 0));
        compare(Tablet.remapping, []);
        monitors.answer(listed(1, 0));
        compare(Tablet.remapping, ["A"]);
        verify(Tablet.remaps("A") && !Tablet.remaps("B"));
        tryVerify(() => Tablet.remapping.length === 0, 1000);
    }

    function test_theMenuOfEachMonitor() {
        const client = (address, workspace, monitor, history, changes) => Object.assign({
                address: address,
                class: "app" + address,
                title: "t",
                pid: 1,
                monitor: monitor,
                focusHistoryID: history,
                workspace: {
                    id: workspace,
                    name: String(workspace)
                }
            }, changes);
        const monitor = (id, workspace, focused, special) => ({
                    id: id,
                    name: "M" + id,
                    focused: focused,
                    activeWorkspace: {
                        id: workspace
                    },
                    specialWorkspace: {
                        name: special ?? ""
                    }
                });
        const console_ = client("9", -98, 0, 0, {
            workspace: {
                id: -98,
                name: "special:ai"
            }
        });
        const read = (clients, monitors, active) => {
            Stand.process("hyprctl -j clients").answer([clients, monitors, active].map(value => JSON.stringify(value)).join("\n@@@\n"));
            return ["M0", "M1"].map(name => GlobalMenu.target(name)?.address ?? "");
        };
        BarLayout.saved = {
            left: ["globalMenu"]
        };
        GlobalMenu.refresh();
        const reader = Stand.process("globalmenu.py watch");
        const clients = [client("1", 1, 0, 3), client("2", 1, 0, 1), client("3", 2, 1, 5), client("4", 2, 1, 4), client("5", 2, 1, 2, {
                mapped: false
            }), console_];
        const monitors = [monitor(0, 1, true), monitor(1, 2, false)];
        compare(read(clients, monitors, clients[0]), ["1", "4"]);
        compare(reader.written.filter(line => line.includes('"menu"')).length, 2);
        // The hidden console keeps the focus: the window last used instead. Shown, it is the one.
        compare(read(clients, monitors, console_), ["2", "4"]);
        compare(read(clients, [monitor(0, 1, true, "special:ai"), monitor(1, 2, false)], console_), ["9", "4"]);
        compare(Object.keys(GlobalMenu.menus).sort(), ["1", "2", "4", "9"]);
        compare(read([clients[1]], monitors, {}), ["2", ""]);
        compare(Object.keys(GlobalMenu.menus), ["2"]);
    }

    function test_battery() {
        const battery = percentage => ({
                    isLaptopBattery: true,
                    percentage: percentage,
                    timeToEmpty: 5400
                });
        Battery.level;
        const settings = Stand.file("battery.json").adapter ?? null;
        UPower.displayDevice = battery(0.5);
        UPower.onBattery = true;
        const notifier = () => Stand.process("battery.alert");
        compare(notifier(), null);
        UPower.displayDevice = battery(0.19);
        verify(notifier().running);
        verify(Array.from(notifier().command).includes("battery.alert.lowTitle(19)"));
        compare([PowerProfiles.profile, settings.announced], [PowerProfile.PowerSaver, 1]);
        notifier().answer("");
        UPower.displayDevice = battery(0.21);
        UPower.displayDevice = battery(0.18);
        verify(!notifier().running);
        UPower.displayDevice = battery(0.1);
        verify(Array.from(notifier().command).includes("--urgency=critical"));
        UPower.onBattery = false;
        compare([PowerProfiles.profile, settings.announced], [PowerProfile.Balanced, 0]);
        compare(Stand.took('desktop_refresh_power("ac")'), 1);
    }
}

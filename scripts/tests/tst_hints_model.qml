import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/panels/HintsModel.js" as HintsModel

TestCase {
    name: "HintsModel"

    function bind(description, key, modmask, more) {
        return Object.assign({ description: description, key: key, modmask: modmask ?? 64, submap: "", dispatcher: "__lua" }, more);
    }

    function test_everySectionHasATab() {
        for (const id in HintsModel.SECTIONS)
            verify(HintsModel.TABS.includes(HintsModel.SECTIONS[id].tab), id);
    }

    function test_theOrderIsTheOneOfTheSections() {
        const rows = HintsModel.rows([bind("Lock screen", "L"), bind("Terminal", "Return"), bind("Close window", "Q"), bind("Applications", "space")]);
        compare(rows.map(row => row.binds[0].description), ["Applications", "Terminal", "Close window", "Lock screen"]);
        compare(rows.map(row => row.tab), ["apps", "apps", "windows", "system"]);
    }

    function test_theNumbersAreOneRow() {
        const rows = HintsModel.rows([bind("Workspace 10", "0"), bind("Workspace 2", "2"), bind("Workspace 1", "1"), bind("Move to workspace 1", "1", 65)]);
        compare(rows.length, 2);
        compare(rows[0].series, "Workspace");
        compare(rows[0].binds.map(b => b.key), ["1", "2", "0"]);
        compare(HintsModel.span(rows[0].binds), "1–10");
        // Alone, by its own name.
        compare([rows[1].series, rows[1].section], ["", "workspaces"]);
    }

    function test_theDirectionsAreOneRow() {
        const rows = HintsModel.rows([bind("Focus right", "right"), bind("Focus left", "left"), bind("Window taller", "down", 68), bind("Window wider", "right", 68)]);
        compare(rows.map(row => [row.series, row.section]), [["Focus", "reach"], ["Window", "arrange"]]);
        compare(rows[0].binds.map(b => b.key), ["left", "right"]);
        compare(rows[1].binds.map(b => b.key), ["down", "right"]);
    }

    function test_twoKeysForTheSameAreOneRow() {
        const rows = HintsModel.rows([bind("Terminal", "Return"), bind("Terminal", "T", 0)]);
        compare(rows.length, 1);
        compare(rows[0].binds.length, 2);
    }

    function test_theUsersOwnStayAndTheKeysOfASubmapDoNot() {
        const rows = HintsModel.rows([bind("My thing", "B"), bind("", "F5", 0), bind("", "Tab", 8, { submap: "switcher" }), bind("", "switch:on:Lid Switch", 0), bind("Louder", "XF86AudioRaiseVolume", 0)]);
        compare(rows.map(row => [row.section, row.binds[0].key]), [["own", "B"], ["own", "F5"], ["media", "XF86AudioRaiseVolume"]]);
    }
}

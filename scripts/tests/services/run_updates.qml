import QtQuick
import QtTest
import StandIns
import "../services"
import ".."

// What updates.json says, when it notifies and what may be applied.
TestCase {
    name: "Updates"
    property var file: Stand.file("updates.json")

    function repository(changes) {
        return Object.assign({
            upstream: "origin/stable",
            head: "abc",
            behind: 2,
            ahead: 0,
            dirty: false,
            commits: [
                {
                    subject: "one"
                },
                null
            ]
        }, changes);
    }
    function init() {
        Updates.loaded;
        file = Stand.file("updates.json");
    }

    function test_1_aMalformedFileIsNoUpdate() {
        for (const text of ["", "null", "[", "7", '{"packages": 3, "flatpaks": null, "firmware": "x", "repository": [1], "restart": 5, "errors": {}}']) {
            file.load(text);
            compare([Updates.count, Updates.behind, Updates.refused, Updates.pullable, Updates.restartNeeded, Updates.errors.length], [0, 0, "", false, false, 0], text);
        }
    }

    function test_2_onlyNewUpdatesNotify() {
        const notifier = Stand.process("notify-send");
        const packages = [
            {
                name: "bash",
                version: "2"
            }
        ];
        file.load({
            packages: packages
        });
        compare(notifier.title, "updates.notice.one(1)");
        verify(notifier.running);
        notifier.answer("");
        // The same list again.
        file.load({
            packages: packages
        });
        verify(!notifier.running);
        file.load({
            packages: packages,
            flatpaks: [
                {
                    id: "org.app",
                    version: "1"
                }
            ],
            firmware: [
                {
                    name: "Dock",
                    version: "3"
                },
                "odd"
            ],
            repository: repository()
        });
        compare(Updates.count, 4);
        compare(notifier.title, "updates.notice.other(4)");
        notifier.answer("default");
        compare(ShellState.panel, "updates");
        // More commits on the same head are not new, another head is.
        file.load({
            packages: packages,
            repository: repository({
                behind: 3
            })
        });
        verify(!notifier.running);
        file.load({
            packages: packages,
            repository: repository({
                head: "def"
            })
        });
        verify(notifier.running);
        notifier.answer("");
    }

    function test_3_whatCanBePulled_data() {
        return [
            {
                tag: "behind",
                change: {},
                behind: 2,
                refused: "",
                pullable: true
            },
            {
                tag: "own commits",
                change: {
                    ahead: 1
                },
                behind: 2,
                refused: "",
                pullable: false
            },
            {
                tag: "local changes",
                change: {
                    dirty: true
                },
                behind: 2,
                refused: "",
                pullable: false
            },
            {
                tag: "not signed",
                change: {
                    refused: "unsigned"
                },
                behind: 2,
                refused: "unsigned",
                pullable: false
            },
            {
                tag: "refused but nothing new",
                change: {
                    behind: 0,
                    refused: "unsigned"
                },
                behind: 0,
                refused: "",
                pullable: false
            },
            {
                tag: "not a count",
                change: {
                    behind: "2"
                },
                behind: 0,
                refused: "",
                pullable: false
            }
        ];
    }
    function test_3_whatCanBePulled(row) {
        file.load({
            repository: repository(row.change)
        });
        compare([Updates.behind, Updates.refused, Updates.pullable, Updates.commits.length], [row.behind, row.refused, row.pullable, 1]);
    }

    function test_4_aRestartCountsOnlyInItsBoot() {
        const restart = {
            boot: "this",
            reasons: ["kernel", 5]
        };
        file.load({
            restart: restart
        });
        verify(!Updates.restartNeeded);
        Stand.process("boot_id").answer("other\n");
        verify(!Updates.restartNeeded);
        Stand.process("boot_id").answer("this\n");
        compare(Updates.restartReasons, ["kernel"]);
        verify(Updates.restartNeeded);
    }

    function test_5_applying() {
        Updates.apply(["system", "repository"]);
        verify(Updates.applying);
        compare(Stand.took("desktop-updates apply system,repository"), 1);
        Updates.apply(["system"]);
        compare(Stand.took("desktop-updates apply"), 1);
        Updates.readApply();
        const now = Date.now() / 1000;
        Stand.process("apply-status").answer({
            running: false,
            started: now + 1,
            finished: now + 2,
            status: 0,
            log: ["done", 3]
        });
        verify(!Updates.applying);
        compare(Updates.applyLog, ["done"]);
    }
}

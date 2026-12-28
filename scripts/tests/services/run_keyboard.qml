import QtQuick
import QtTest
import StandIns
import Quickshell
import "../services"
import ".."

// What the keys of the on-screen keyboard send, and when it opens and closes by itself.
TestCase {
    name: "Keyboard"
    property var helper: null
    readonly property var letter: ({
            label: "a",
            code: 30
        })

    function key(label, changes) {
        return Object.assign({
            label: label,
            code: label.charCodeAt(0)
        }, changes);
    }
    // What osk.py was told since the last call.
    function told() {
        return helper.written.splice(0);
    }
    function initTestCase() {
        Quickshell.screens = [];
        Keyboard.shown;
        Stand.process("devices -j").answer({
            touch: [
                {
                    name: "touch"
                }
            ]
        });
        Stand.file("test.json").load({
            pages: {
                letters: [
                    {
                        keys: ["c", "i", "a", "o"].map(label => key(label)).concat([
                            {
                                action: "backspace",
                                code: 14
                            },
                            {
                                action: "space",
                                code: 57
                            }
                        ])
                    }
                ]
            },
            accents: {
                a: [key("à", {
                        mods: 64
                    })]
            }
        });
        tryVerify(() => Stand.process("osk.py run")?.running ?? false, 1000);
        helper = Stand.process("osk.py run");
        verify(Array.from(helper.command).includes("--input-method"));
        helper.say({
            status: "ready"
        });
        verify(Keyboard.ready);
    }
    function init() {
        Keyboard.setShown(true);
        Keyboard.purpose = "normal";
        Keyboard.setWord("");
        told();
    }

    function test_modifiers() {
        Keyboard.type(letter);
        Keyboard.shiftTapped();
        compare(Keyboard.labelOf(letter), "A");
        Keyboard.type(letter);
        compare(Keyboard.shift, 0);
        // Two quick taps lock it, a third one releases it.
        Keyboard.shiftTapped();
        Keyboard.shiftTapped();
        compare(Keyboard.shift, 2);
        Keyboard.type(letter);
        compare(Keyboard.shift, 2);
        // A digit takes no Shift, a key that says so does, one with modifiers of its own keeps them.
        Keyboard.type(key("1", {
            code: 2
        }));
        Keyboard.type(key("Tab", {
            code: 15,
            shift: true
        }));
        Keyboard.type(key("e", {
            code: 18,
            mods: 64
        }));
        Keyboard.shiftTapped();
        compare(Keyboard.shift, 0);
        // A slow second tap only turns it off.
        Keyboard.shiftTapped();
        wait(450);
        Keyboard.shiftTapped();
        compare(Keyboard.shift, 0);
        Keyboard.ctrl = true;
        Keyboard.alt = true;
        Keyboard.type(letter);
        verify(!Keyboard.ctrl && !Keyboard.alt);
        compare(told().filter(line => line.startsWith("key ")), ["key 30 0", "key 30 1", "key 30 1", "key 2 0", "key 15 1", "key 18 64", "key 30 12"]);
    }

    function test_theWordAndWhatIsLearned() {
        for (const label of ["c", "i", "a", "o", "o"])
            Keyboard.type(key(label));
        compare(Keyboard.word, "ciaoo");
        Keyboard.type({
            action: "backspace",
            code: 14
        });
        compare(Keyboard.word, "ciao");
        Keyboard.type(key(","));
        compare(Keyboard.word, "");
        // A digit or a shortcut ends the word without teaching it.
        Keyboard.type(key("c"));
        Keyboard.type(key("1"));
        Keyboard.type(key("c"));
        Keyboard.ctrl = true;
        Keyboard.type(key("a"));
        compare(Keyboard.word, "");
        // An answer for an older word is dropped.
        Keyboard.type(key("c"));
        helper.say({
            event: "letters",
            word: "x",
            letters: {
                a: 1
            },
            words: ["no"]
        });
        compare(Keyboard.suggestions, []);
        helper.say({
            event: "letters",
            word: "c",
            letters: {
                i: 1
            },
            words: ["cià"]
        });
        compare(Keyboard.suggestions, ["cià"]);
        told();
        Keyboard.complete("cià");
        compare(told().filter(line => !line.startsWith("predict")), ["key " + "i".charCodeAt(0) + " 0", "key " + "à".charCodeAt(0) + " 64", "key 57 0", "learn cià"]);
    }
    function test_onlyFinishedWordsAreLearned() {
        for (const last of [key("."), key("1"),
            {
                action: "enter",
                code: 28
            }
        ]) {
            Keyboard.type(key("o"));
            Keyboard.type(last);
        }
        compare(told().filter(line => line.startsWith("learn")), ["learn o", "learn o"]);
    }

    function test_fieldsNotToLookAt_data() {
        return ["", "normal", "alpha", "name", "password", "terminal", "url", "pin"].map((purpose, index) => ({
                    tag: purpose || "unknown",
                    purpose: purpose,
                    predicts: index < 4,
                    learns: index > 0 && index < 4
                }));
    }
    function test_fieldsNotToLookAt(row) {
        Keyboard.purpose = row.purpose;
        compare([Keyboard.predicting, Keyboard.learning], [row.predicts, row.learns]);
    }

    function test_requests() {
        verify(!Keyboard.request("dance"));
        verify(Keyboard.request("hide"));
        verify(!Keyboard.shown);
        Keyboard.request("toggle");
        verify(Keyboard.shown);
        Keyboard.request("toggle");
        verify(!Keyboard.shown);
        Keyboard.request("float");
        verify(Keyboard.shown && Keyboard.floating);
        Keyboard.request("dock");
        verify(Keyboard.shown && !Keyboard.floating);
    }

    function test_aFieldOpensItInTabletMode() {
        Keyboard.setShown(false);
        const activate = purpose => helper.say({
                event: "activate",
                purpose: purpose
            });
        activate("normal");
        verify(!Keyboard.shown);
        Tablet.enabled = true;
        Tablet.setActive(true);
        activate("pin");
        compare([Keyboard.shown, Keyboard.autoShown, Keyboard.page], [true, true, "symbols"]);
        activate("normal");
        compare(Keyboard.page, "letters");
        helper.say({
            event: "deactivate"
        });
        verify(Keyboard.shown);
        tryVerify(() => !Keyboard.shown, 1000);
        // Opened by hand it stays.
        Keyboard.request("show");
        activate("normal");
        helper.say({
            event: "deactivate"
        });
        wait(400);
        verify(Keyboard.shown);
        Tablet.setActive(false);
    }

    function test_whereTouchesLand() {
        compare(Keyboard.touchSpread().count, 0);
        Keyboard.noteTouch(1, -2);
        Keyboard.noteTouch(3, -2);
        const spread = Keyboard.touchSpread();
        compare([spread.count, spread.meanX, spread.meanY, spread.spreadX, spread.spreadY], [2, 2, -2, 1, 0]);
    }
}

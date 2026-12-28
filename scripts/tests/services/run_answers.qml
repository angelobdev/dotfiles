import QtQuick
import QtTest
import StandIns
import Quickshell.Services.Pipewire
import "../services"
import ".."

// The services that mostly show what a program answers: the calendar, the weather, the privacy indicator and the
// searches of the launcher.
TestCase {
    name: "Answers"
    function event(title, start, end, changes) {
        return Object.assign({
            title: title,
            start: start.getTime(),
            end: end.getTime(),
            allDay: false,
            source: "home"
        }, changes);
    }

    function test_calendar() {
        const day = (number, hour) => new Date(2026, 2, number, hour ?? 0);
        Calendar.load(day(1), day(31));
        const process = Stand.process("calendar.py");
        // The 29th has 23 hours.
        const events = [event("late", day(28, 22), day(29, 1)), event("noon", day(29, 12), day(29, 13)), event("all day", day(29), day(30), {
                allDay: true
            }), event("instant", day(29), day(29)), event("next", day(30), day(30, 1)), event("before", day(28, 20), day(29))];
        process.answer({
            events: events,
            sources: [
                {
                    uid: "home",
                    name: "Home"
                }
            ]
        });
        compare(Calendar.forDay(day(29, 15)).map(e => e.title), ["all day", "late", "instant", "noon"]);
        compare([27, 28, 29, 30, 31].map(number => Calendar.hasEvents(day(number))), [false, true, true, true, false]);
        // An account that cannot be read keeps its events.
        Calendar.refresh();
        process.answer({
            events: [event("work", day(31, 9), day(31, 10), {
                    source: "work"
                })],
            sources: [
                {
                    uid: "home",
                    name: "Home",
                    error: "offline"
                },
                {
                    uid: "work",
                    name: "Work"
                }
            ]
        });
        compare([Calendar.events.length, Calendar.error, Calendar.sources.length], [7, "Home: offline", 2]);
        Calendar.refresh();
        process.answer("{");
        compare([Calendar.events.length, Calendar.error], [7, "calendar.errors.unavailable"]);
    }

    function test_weather() {
        const codes = [0, 1, 2, 3, 45, 48, 51, 57, 61, 67, 71, 77, 80, 82, 85, 86, 95, 99, 60];
        compare(codes.map(code => Weather.condition(code).split(".").pop()), ["clear", "partly", "partly", "cloudy", "fog", "fog", "drizzle", "drizzle", "rain", "rain", "snow", "snow", "showers", "showers", "snow", "snow", "storm", "storm", "cloudy"]);
        compare([Weather.icon(0, true), Weather.icon(0, false), Weather.icon(2, undefined), Weather.icon(2, false), Weather.icon(81, false)], ["sun", "night", "cloud-sun", "cloud", "rain"]);
    }

    function test_privacy() {
        const node = (name, changes) => Object.assign({
                name: name,
                audio: null,
                isStream: true,
                isSink: false
            }, changes);
        const record = {
            audio: {}
        };
        Pipewire.nodes.values = [node("a", Object.assign({
                properties: {
                    "application.name": "Meet"
                }
            }, record)), node("b", Object.assign({
                description: "Meet"
            }, record)), node("", record), node("Cheese"), node("player", {
                audio: {},
                isSink: true
            })];
        compare([Privacy.microphone, Privacy.microphoneApps, Privacy.cameraApps], [true, ["Meet"], []]);
        Stand.process("privacy.py").say(["pipewire", "zoom", "Cheese"]);
        compare([Privacy.camera, Privacy.cameraApps], [true, ["Cheese", "zoom"]]);
        verify(!Privacy.sharing);
        Pipewire.nodes.values = [node("xdph-streaming-1")];
        verify(Privacy.sharing);
    }

    function test_launcher() {
        LauncherSearch.contentQuery = "plan";
        tryVerify(() => Stand.process("file_search.py")?.running ?? false, 1000);
        const search = Stand.process("file_search.py");
        const file = path => ({
                    path: path
                });
        search.say({
            source: "text",
            files: [file("/c"), file("/a")]
        });
        search.say({
            source: "names",
            files: [file("/a")]
        });
        search.say({
            source: "documents",
            files: [file("/b"), file("/a")]
        });
        compare(LauncherSearch.contents.map(entry => entry.path), ["/a", "/b", "/c"]);

        for (const [query, asked] of [["3,5 + 1", "3.5 + 1"], ["5 km to mi", "5 km to -mi"], ["2 h -> min", "2 h -> -min"], ["1 m to -cm", "1 m to -cm"], ["-4 * 2", "0-4 * 2"]]) {
            LauncherSearch.query = query;
            tryVerify(() => Array.from(Stand.process("qalc")?.command ?? []).includes(asked), 1000, query);
        }
    }
}

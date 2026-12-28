import QtQuick
import QtTest
import StandIns
import "../services"

// The state of the radio, from the file and from mpv, and the picture that follows it.
TestCase {
    name: "Radio"
    function state(changes) {
        return Object.assign({
            active: true,
            playing: true,
            kind: "youtube",
            url: "https://youtu.be/a",
            title: "A"
        }, changes);
    }

    // A singleton starts when it is first read.
    function initTestCase() {
        Radio.active;
    }

    function test_1_theState() {
        const file = Stand.file("radio.json");
        file.load(state({
            position: "12"
        }));
        compare([Radio.active, Radio.playing, Radio.paused, Radio.title, Radio.position, Radio.item, Radio.hasVideo], [true, true, false, "A", 12, "https://youtu.be/a", true]);
        for (const text of ["", " \n", "{", "null", "5"]) {
            file.load(state());
            file.load(text);
            compare([Radio.active, Radio.playing, Radio.title, Radio.url, Radio.kind, Radio.item, Radio.position], [false, false, "", "", "", "", 0], text);
        }
    }

    function test_2_thePictureFollows() {
        const video = Stand.process("radio.py video");
        const status = Stand.process("radio.py status");
        status.answer(state());
        Radio.openVideo();
        verify(video.running);
        video.answer({
            stream: "https://stream/a",
            position: 3,
            item: "https://youtu.be/a"
        });
        compare([Radio.videoOpen, Radio.videoStream, Radio.videoStart], [true, "https://stream/a", 3]);
        status.answer(state());
        verify(!video.running);
        // The next item of a playlist: its own picture.
        status.answer(state({
            item: "https://youtu.be/b"
        }));
        verify(video.running);
        video.answer({
            stream: "https://stream/b",
            item: "https://youtu.be/b"
        });
        compare(Radio.videoStream, "https://stream/b");
        status.answer({
            active: false
        });
        compare([Radio.videoOpen, Radio.videoStream], [false, ""]);
    }

    function test_3_whatIsPinned() {
        const list = Stand.process("radio.py list");
        list.answer({
            categories: ["jazz", 5],
            stations: [],
            saved: [
                {
                    id: "one",
                    url: "https://example.com/one/"
                },
                {
                    id: "bare"
                }
            ],
            state: state()
        });
        compare(Radio.categories, ["jazz"]);
        compare(["https://example.com/one/", "https://example.com/one", "one", "bare", "https://example.com/on", "", undefined].map(target => Radio.isSaved(target)), [true, true, true, true, false, false, false]);
    }

    function test_4_pinsRunOneAfterAnother() {
        Radio.saveItem({
            id: "a"
        });
        Radio.removeItem("one");
        const saver = Stand.process("radio.py save");
        compare(saver.command[3], '{"id":"a"}');
        saver.answer("", 1, "no space");
        compare([saver.running, saver.command[2], saver.command[3], Radio.error], [true, "remove", "one", "no space"]);
        saver.answer({
            saved: []
        });
        compare([saver.running, Radio.saved.length], [false, 0]);
    }
}

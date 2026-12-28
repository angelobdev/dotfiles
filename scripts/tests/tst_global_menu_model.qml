import QtQuick
import QtTest
import "../../quickshell/.config/quickshell/desktop/services/GlobalMenuModel.js" as Model

TestCase {
    name: "GlobalMenuModel"

    function win(title, app) {
        return { class: app ?? "firefox", title: title };
    }
    // A window asked about at 0 and answered.
    function known(source, titled) {
        return Object.assign(Model.asked(null, win("One"), 0), { source: source, titled: titled ?? false });
    }

    function test_a_new_window_and_another_app_are_read_at_once() {
        verify(Model.asks(null, win("One"), 0));
        verify(Model.asks(known("atspi"), win("One", "zen"), 10));
        verify(!Model.asks(known("atspi"), win("One"), 1e9));
    }

    function test_a_title_that_keeps_changing_reads_a_known_menu_once_a_minute() {
        for (const source of ["atspi", "dbusmenu", "gtk"]) {
            let kept = known(source);
            let reads = 0;
            for (let now = 100; now <= 180000; now += 100)
                if (Model.asks(kept, win("Title " + now), now)) {
                    kept = Model.asked(kept, win("Title " + now), now);
                    reads++;
                }
            compare(reads, 3);
        }
    }

    function test_a_menu_the_title_did_not_settle_is_read_at_every_title() {
        verify(Model.asks(known("atspi", true), win("Two"), 100));
        verify(Model.asks(known("dbusmenu", true), win("Two"), 100));
        verify(!Model.asks(known("atspi", true), win("One"), 100));
    }

    function test_an_app_without_a_menu_is_read_at_every_title_only_while_it_starts() {
        let kept = Model.asked(known("none"), win("Two"), 50000);
        verify(Model.asks(kept, win("Three"), 59000));
        verify(!Model.asks(kept, win("Three"), 61000));
        verify(Model.asks(kept, win("Three"), 110000));
    }

    function test_a_title_changed_before_the_answer_is_asked_about() {
        verify(Model.asks(Model.asked(null, win("One"), 0), win("Two"), 100));
    }

    function test_the_last_menu_stays_until_the_answer() {
        const kept = Object.assign(known("gtk"), { menu: [{ id: "g:1:0", label: "File" }] });
        compare(Model.asked(kept, win("Two"), 70000).menu.length, 1);
        compare(Model.asked(kept, win("Two"), 70000).since, 0);
        compare(Model.asked(kept, win("Two", "zen"), 70000).since, 70000);
    }
}

// The gestures of the touchscreen (native/desktop-hypr/touch.hpp), without a compositor: check.sh compiles and runs it.
#include <cstdlib>
#include <iostream>
#include <string>

#include "../../native/desktop-hypr/touch.hpp"

using namespace Touch;

#define CHECK(what)                                                                                                                                                                \
    if (!(what)) {                                                                                                                                                                 \
        std::cerr << "test_touch.cpp:" << __LINE__ << ": " #what "\n";                                                                                                             \
        std::exit(1);                                                                                                                                                              \
    }

struct SDesk : IHost {
    std::string             log;
    bool                    wants = true;
    SStart                  last{};
    SPoint                  travel, speed;
    std::optional<uint32_t> wakes;
    CRecognizer             touch{*this};

    void                    deliver() override { log += "deliver "; }
    void                    claim() override { log += "claim "; }
    bool                    begin(const SStart& start) override {
        if (!wants)
            return false;
        last = start;
        log += "begin ";
        return true;
    }
    void move(const SPoint& by, uint32_t) override { travel = by; }
    void end(const SPoint& at, bool cancelled) override {
        speed = at;
        log += cancelled ? "cancel " : "end ";
    }
    void wake(std::optional<uint32_t> at, uint32_t) override { wakes = at; }

    // What the timer of gestures.cpp does.
    void pass(uint32_t until) {
        while (wakes && *wakes <= until) {
            const auto AT = *wakes;
            touch.tick(AT);
            CHECK(!wakes || *wakes > AT);
        }
    }
    void land(int fingers, uint32_t time) {
        for (int i = 0; i < fingers; ++i)
            touch.down(i, {600. + 100 * i, 500}, time, true);
    }
    // All together, by this much every 10 ms.
    uint32_t drag(int fingers, SPoint by, int steps, uint32_t time) {
        for (int step = 1; step <= steps; ++step) {
            time += 10;
            for (int i = 0; i < fingers; ++i)
                CHECK(touch.move(i, {600. + 100 * i + by.x * step, 500 + by.y * step}, time));
        }
        return time;
    }
};

int main() {
    {
        // A tap reaches the window whole, and at once.
        SDesk desk;
        CHECK(desk.touch.down(0, {10, 10}, 0, true));
        CHECK(!desk.touch.up(0, 20) && desk.log == "deliver " && desk.touch.idle() && !desk.wakes);
    }
    {
        // Over the shell nothing waits.
        SDesk desk;
        CHECK(!desk.touch.down(0, {10, 10}, 0, false) && !desk.touch.move(0, {40, 10}, 5) && !desk.touch.up(0, 20) && desk.log.empty());
    }
    {
        // One finger that rests is of the window after a moment; one that scrolls is as soon as it does.
        SDesk desk;
        desk.touch.down(0, {10, 10}, 0, true);
        CHECK(desk.wakes == WAIT);
        desk.pass(WAIT);
        CHECK(desk.log == "deliver ");
        SDesk scroll;
        scroll.touch.down(0, {10, 10}, 0, true);
        CHECK(scroll.touch.move(0, {10, 15}, 5) && !scroll.touch.move(0, {10, 30}, 10) && scroll.log == "deliver ");
        scroll.pass(1000);
        CHECK(scroll.log == "deliver ");
    }
    {
        // Two fingers that move at once are a pinch or a scroll of the window.
        SDesk desk;
        desk.land(2, 0);
        CHECK(!desk.touch.move(0, {580, 500}, 10) && desk.log == "deliver ");
    }
    {
        // Two that rest take the window with them.
        SDesk desk;
        desk.land(2, 0);
        desk.pass(HOLD - 1);
        CHECK(desk.log.empty());
        desk.pass(HOLD);
        CHECK(desk.log == "begin claim " && desk.last.gesture == HELD && desk.last.fingers == 2 && desk.last.center.x == 650);
        desk.drag(2, {5, 5}, 10, HOLD);
        CHECK(desk.travel.x == 50 && desk.travel.y == 50);
        CHECK(desk.touch.up(0, 600) && desk.touch.up(1, 610) && desk.log == "begin claim end ");
    }
    {
        // Nobody wants a finger held away from the borders: it stays with the window.
        SDesk desk;
        desk.wants = false;
        desk.land(1, 0);
        desk.pass(1000);
        CHECK(desk.log == "deliver " && !desk.touch.up(0, 1010));
    }
    {
        // A window never sees three fingers, whatever they do.
        SDesk desk;
        desk.land(3, 0);
        CHECK(desk.log == "claim ");
        CHECK(desk.touch.up(0, 50) && desk.touch.up(1, 51) && desk.touch.up(2, 52) && desk.log == "claim " && desk.touch.idle());
        // One that it has already is taken back.
        SDesk late;
        late.touch.down(0, {600, 500}, 0, true);
        late.pass(100);
        late.touch.down(1, {700, 500}, 100, true);
        CHECK(late.touch.down(2, {800, 500}, 110, true) && late.log == "deliver claim ");
    }
    {
        // Three to the left: followed from where it was recognised, and as fast as the fingers at the end.
        SDesk desk;
        desk.land(3, 0);
        const auto TIME = desk.drag(3, {-10, 1}, 20, 0);
        CHECK(desk.last.gesture == SWIPE_X && desk.last.fingers == 3 && desk.last.travel.x < 0);
        CHECK(std::abs(desk.travel.x + 200 - SWIPE) < 10);
        CHECK(desk.touch.up(1, TIME + 5) && desk.log == "claim begin end " && std::abs(desk.speed.x + 1000) < 60);
        // The fingers still down do nothing more, and a new one neither.
        CHECK(desk.touch.move(0, {0, 0}, TIME + 10) && desk.touch.down(7, {0, 0}, TIME + 12, true) && desk.log == "claim begin end ");
        // Stopped before leaving: no speed.
        SDesk stopped;
        stopped.land(4, 0);
        const auto END = stopped.drag(4, {0, -10}, 20, 0);
        stopped.touch.up(0, END + 200);
        CHECK(stopped.last.gesture == SWIPE_Y && stopped.last.fingers == 4 && stopped.speed.y == 0);
    }
    {
        // A finger that joins a swipe does not move it.
        SDesk desk;
        desk.land(3, 0);
        const auto TIME = desk.drag(3, {0, -10}, 10, 0);
        const auto WAS  = desk.travel;
        CHECK(desk.touch.down(3, {100, 100}, TIME, true) && desk.touch.move(3, {100, 900}, TIME + 5) && desk.travel.y == WAS.y);
        CHECK(desk.touch.up(3, TIME + 6) && desk.log == "claim begin ");
    }
    {
        // A pinch, with its middle that wanders towards the thumb.
        for (const int WAY : {-1, 1}) {
            SDesk        desk;
            const SPoint FROM[] = {{500, 700}, {620, 400}, {700, 390}, {780, 420}};
            const SPoint MIDDLE = {600, 600};
            for (int i = 0; i < 4; ++i)
                desk.touch.down(i, FROM[i], 0, true);
            for (int step = 1; step <= 25 && desk.log == "claim "; ++step)
                for (int i = 0; i < 4; ++i)
                    desk.touch.move(i, FROM[i] + (FROM[i] - MIDDLE) / 50 * WAY * step, step * 10);
            CHECK(desk.log == "claim begin " && desk.last.gesture == (WAY < 0 ? PINCH_IN : PINCH_OUT) && desk.last.fingers == 4);
        }
    }
    {
        // Three that rest; four that rest mean nothing, and can still swipe.
        SDesk desk;
        desk.land(3, 0);
        desk.pass(HOLD);
        CHECK(desk.last.gesture == HELD && desk.last.fingers == 3);
        SDesk four;
        four.wants = false;
        four.land(4, 0);
        four.pass(HOLD);
        four.wants = true;
        four.drag(4, {0, 10}, 5, HOLD);
        CHECK(four.last.gesture == SWIPE_Y && four.last.travel.y > 0);
    }
    {
        // Lost and cancelled touches leave nothing behind.
        SDesk desk;
        desk.land(3, 0);
        desk.drag(3, {10, 0}, 10, 0);
        desk.touch.cancel(1, 200);
        CHECK(desk.log == "claim begin cancel " && desk.touch.up(0, 210) && desk.touch.up(2, 211) && desk.touch.idle() && !desk.wakes);
        desk.touch.down(0, {10, 10}, 300, true);
        CHECK(desk.touch.down(0, {20, 10}, 400, true) && !desk.touch.up(0, 410) && desk.touch.idle());
        CHECK(!desk.touch.up(5, 500) && !desk.touch.move(5, {}, 500));
    }
    {
        // One finger from an edge inwards, over a window or the shell alike, followed to the end.
        for (const bool OVER_WINDOW : {true, false}) {
            SDesk desk;
            CHECK(desk.touch.down(0, {500, 1078}, 0, OVER_WINDOW, BOTTOM));
            CHECK(desk.touch.move(0, {502, 1070}, 10) && desk.log.empty());
            CHECK(desk.touch.move(0, {503, 1060}, 20) && desk.log == "begin claim " && desk.last.gesture == FROM_BOTTOM && desk.last.center.y == 1060);
            CHECK(!desk.wakes && desk.touch.move(0, {503, 960}, 30) && desk.travel.y == -100);
            CHECK(desk.touch.up(0, 40) && desk.log == "begin claim end " && desk.speed.y < 0 && desk.touch.idle());
        }
        SDesk top;
        top.touch.down(0, {500, 3}, 0, false, TOP);
        CHECK(top.touch.move(0, {500, 20}, 10) && top.last.gesture == FROM_TOP);
    }
    {
        // Along the edge, or out of it, is for what is there; so is a tap.
        for (const SPoint TO : {SPoint{530, 5}, SPoint{520, 20}, SPoint{500, -10}}) {
            SDesk desk;
            desk.touch.down(0, {500, 5}, 0, true, TOP);
            CHECK(!desk.touch.move(0, TO, 10) && desk.log == "deliver ");
            CHECK(!desk.touch.move(0, {500, 300}, 20) && desk.log == "deliver ");
        }
        SDesk tap;
        tap.touch.down(0, {500, 5}, 0, false, TOP);
        CHECK(!tap.touch.up(0, 30) && tap.log == "deliver " && tap.touch.idle());
    }
    {
        // Slow: the window has it after a while, and gives it back.
        SDesk desk;
        desk.touch.down(0, {500, 5}, 0, true, TOP);
        CHECK(desk.wakes == EDGE_WAIT);
        desk.pass(EDGE_WAIT);
        CHECK(desk.log == "deliver " && !desk.touch.move(0, {500, 12}, 200));
        CHECK(desk.touch.move(0, {500, 18}, 300) && desk.log == "deliver begin claim ");
        // Not after resting there, when nobody wants it (off, or the lock screen), nor with a second finger.
        SDesk rests;
        rests.wants = false;
        rests.touch.down(0, {500, 5}, 0, true, TOP);
        rests.pass(HOLD);
        rests.wants = true;
        CHECK(!rests.touch.move(0, {500, 60}, 500) && rests.log == "deliver ");
        SDesk refused;
        refused.wants = false;
        refused.touch.down(0, {500, 5}, 0, true, TOP);
        CHECK(!refused.touch.move(0, {500, 60}, 10) && refused.log == "deliver ");
        SDesk two;
        two.touch.down(0, {500, 5}, 0, true, TOP);
        two.touch.down(1, {600, 5}, 5, true, TOP);
        CHECK(!two.touch.move(0, {500, 60}, 10) && two.log == "deliver ");
    }
    CHECK(goesOn(0.6, 0) && !goesOn(0.4, 0) && goesOn(-0.6, 0.1) && goesOn(0.1, 2) && !goesOn(0.9, -2) && goesOn(-0.1, -2));
    std::cout << "test_touch.cpp: OK\n";
}

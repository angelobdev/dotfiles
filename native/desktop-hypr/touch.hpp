#pragma once

#include <algorithm>
#include <cmath>
#include <cstdint>
#include <deque>
#include <optional>
#include <utility>
#include <vector>

// What the fingers on the touchscreen mean, without anything of Hyprland, so that scripts/tests/test_touch.cpp can try
// it: gestures.cpp brings the touches and does what this decides. Positions are logical pixels, times milliseconds.
namespace Touch {
    struct SPoint {
        double x = 0, y = 0;

        SPoint operator+(const SPoint& other) const { return {x + other.x, y + other.y}; }
        SPoint operator-(const SPoint& other) const { return {x - other.x, y - other.y}; }
        SPoint operator/(double by) const { return {x / by, y / by}; }
        SPoint operator*(double by) const { return {x * by, y * by}; }
        double length() const { return std::hypot(x, y); }
    };

    // A finger that moves this far scrolls, or starts a gesture of the application.
    constexpr double SLOP = 12;
    // Three or more fingers that travel this far together swipe.
    constexpr double SWIPE = 24;
    // Fingers this much closer to their middle, or farther from it, pinch.
    constexpr double PINCH = 40;
    // How long a finger waits to see whether others follow, before the window gets it.
    constexpr uint32_t WAIT = 40;
    constexpr uint32_t HOLD = 400;
    // One that landed this close to the top or the bottom of the screen may come in from there. It waits longer, for a
    // finger that slides in slowly.
    constexpr double   EDGE      = 16;
    constexpr uint32_t EDGE_WAIT = 120;
    // The speed of the fingers is that of this last stretch.
    constexpr uint32_t RECENT = 80;
    // A flick decides by its direction, in widths of the screen a second.
    constexpr double FLICK = 0.5;

    enum eGesture : uint8_t {
        SWIPE_X,
        SWIPE_Y,
        PINCH_IN,  // the fingers come together
        PINCH_OUT,
        HELD,      // still for HOLD, then they may drag
        FROM_TOP,  // one finger, from that edge inwards
        FROM_BOTTOM,
    };

    enum eEdge : uint8_t {
        NO_EDGE,
        TOP,
        BOTTOM,
    };

    struct SStart {
        eGesture gesture;
        int      fingers;
        SPoint   center;
        // How far they came to be recognised.
        SPoint   travel;
    };

    // Who does it. Everything is called from within a call to CRecognizer.
    class IHost {
      public:
        virtual ~IHost() = default;
        // The touches that were waiting go to the window.
        virtual void deliver() = 0;
        // They are of a gesture: those waiting are forgotten, those the window has are cancelled.
        virtual void claim() = 0;
        // False when nobody wants it.
        virtual bool begin(const SStart& start) = 0;
        // How far the fingers are from where the gesture was recognised.
        virtual void move(const SPoint& travel, uint32_t time) = 0;
        // Pixels a second.
        virtual void end(const SPoint& speed, bool cancelled) = 0;
        // Calls tick() at that time, or not any more.
        virtual void wake(std::optional<uint32_t> at, uint32_t now) = 0;
    };

    // Where something was in the last moments, and how fast it goes.
    class CSpeed {
      public:
        void clear() { m_samples.clear(); }
        void add(const SPoint& at, uint32_t time) {
            // The fingers of one frame come one by one with the same time.
            if (!m_samples.empty() && m_samples.back().time == time)
                m_samples.back().at = at;
            else
                m_samples.push_back({at, time});
            forget(time);
        }
        // 0 when they stopped before they left.
        SPoint at(uint32_t time) {
            forget(time);
            if (m_samples.size() < 2)
                return {};
            const double SECONDS = (m_samples.back().time - m_samples.front().time) / 1000.;
            return (m_samples.back().at - m_samples.front().at) / SECONDS;
        }

      private:
        struct SSample {
            SPoint   at;
            uint32_t time;
        };
        std::deque<SSample> m_samples;

        void                forget(uint32_t time) {
            while (!m_samples.empty() && time - m_samples.front().time > RECENT)
                m_samples.pop_front();
        }
    };

    // Whether a swipe let go at this part of the way (-1 to 1), this fast (parts a second), goes on to the end.
    inline bool goesOn(double part, double speed) {
        if (std::abs(speed) > FLICK)
            return part * speed > 0;
        return std::abs(part) > 0.5;
    }

    // down, move and up return whether the window must not see the touch.
    class CRecognizer {
      public:
        explicit CRecognizer(IHost& host) : m_host(host) {}

        bool idle() const { return m_fingers.empty(); }

        bool down(int id, const SPoint& at, uint32_t time, bool canWait, eEdge edge = NO_EDGE) {
            // A finger that never left: its up was lost, and with it what the others were doing.
            if (find(id))
                forget();
            if (m_fingers.empty()) {
                m_state = canWait || edge != NO_EDGE ? WAITING : DELIVERED;
                m_edge  = edge;
                m_still = true;
            } else
                m_edge = NO_EDGE;
            m_fingers.push_back({id, at, at});
            if (m_state == ACTIVE || m_state == CLAIMED)
                return true;
            for (auto& finger : m_fingers)
                finger.start = finger.at;
            m_since = time;
            if (m_fingers.size() >= 3) {
                if (m_state != WATCHED) {
                    m_state = WATCHED;
                    m_host.claim();
                }
                m_still = true;
            }
            schedule(time);
            return m_state != DELIVERED;
        }

        bool move(int id, const SPoint& at, uint32_t time) {
            const auto FINGER = find(id);
            if (!FINGER)
                return false;
            FINGER->at = at;
            if (m_state == ACTIVE) {
                // A finger that joined later does not count.
                if (!FINGER->counts)
                    return true;
                const auto TRAVEL = travel();
                m_speed.add(TRAVEL, time);
                m_host.move(TRAVEL, time);
                return true;
            }
            if (m_state == CLAIMED)
                return true;
            const auto MOVED = at - FINGER->start;
            // Also when the window has it already, after a wait: it is taken back.
            if (m_edge != NO_EDGE && MOVED.length() >= SLOP) {
                const auto   FROM   = std::exchange(m_edge, NO_EDGE);
                const double INWARD = FROM == TOP ? MOVED.y : -MOVED.y;
                m_still             = false;
                if (INWARD > std::abs(MOVED.x) && start({FROM == TOP ? FROM_TOP : FROM_BOTTOM, 1, at, MOVED}, time)) {
                    schedule(time);
                    return true;
                }
            }
            if (MOVED.length() > SLOP)
                m_still = false;
            if (m_state == WAITING && !m_still)
                deliver();
            else if (m_state == WATCHED)
                recognise(time);
            schedule(time);
            return m_state != DELIVERED;
        }

        bool up(int id, uint32_t time) {
            const auto FINGER = find(id);
            if (!FINGER)
                return false;
            const bool COUNTS = FINGER->counts;
            // A tap: the window gets it whole.
            if (m_state == WAITING)
                deliver();
            std::erase_if(m_fingers, [id](const auto& finger) { return finger.id == id; });
            m_still = false;
            if (m_state == ACTIVE && COUNTS) {
                // The fingers leave one after the other: the first ends it.
                m_state = CLAIMED;
                m_host.end(m_speed.at(time), false);
            } else if (m_state == WATCHED)
                m_state = CLAIMED;
            schedule(time);
            return m_state != DELIVERED;
        }

        // The touchscreen took the finger back (a palm), or went away.
        void cancel(int id, uint32_t time) {
            if (!find(id))
                return;
            abandon();
            std::erase_if(m_fingers, [id](const auto& finger) { return finger.id == id; });
            schedule(time);
        }

        // The fingers down mean nothing any more, until they leave.
        void abandon() {
            m_still = false;
            if (m_state == ACTIVE) {
                m_state = CLAIMED;
                m_host.end({}, true);
            } else if (m_state == WAITING) {
                m_state = CLAIMED;
                m_host.claim();
            } else if (m_state == WATCHED)
                m_state = CLAIMED;
        }

        void forget() {
            abandon();
            m_fingers.clear();
            m_host.wake(std::nullopt, 0);
        }

        void tick(uint32_t time) {
            if (m_state == WAITING && m_fingers.size() == 1 && time - m_since >= wait())
                deliver();
            if (m_still && time - m_since >= HOLD && !m_fingers.empty()) {
                m_still = false;
                m_edge  = NO_EDGE;
                const bool HAS = start({HELD, count(), center(&SFinger::at), {}}, time);
                if (!HAS && m_state == WAITING)
                    deliver();
            }
            schedule(time);
        }

      private:
        struct SFinger {
            int    id;
            SPoint start, at;
            bool   counts = false;
        };

        enum eState : uint8_t {
            WAITING,   // the window does not know of them yet
            DELIVERED, // they are of the window
            WATCHED,   // three or more, which no window gets: a gesture, once it is clear which
            ACTIVE,    // a gesture has them
            CLAIMED,   // nobody has them until they leave
        };

        IHost&               m_host;
        std::vector<SFinger> m_fingers;
        eState               m_state = DELIVERED;
        bool                 m_still = false;
        // Where its only finger may be coming in from.
        eEdge                m_edge = NO_EDGE;
        // When the last finger landed.
        uint32_t             m_since = 0;
        CSpeed               m_speed;

        uint32_t             wait() const { return m_edge == NO_EDGE ? WAIT : EDGE_WAIT; }
        int                  count() const { return static_cast<int>(m_fingers.size()); }

        SFinger*             find(int id) {
            const auto IT = std::ranges::find(m_fingers, id, &SFinger::id);
            return IT == m_fingers.end() ? nullptr : &*IT;
        }

        SPoint center(SPoint SFinger::* of) const {
            SPoint sum;
            for (const auto& finger : m_fingers)
                sum = sum + finger.*of;
            return sum / m_fingers.size();
        }

        double spread(SPoint SFinger::* of) const {
            const auto MIDDLE = center(of);
            double     sum    = 0;
            for (const auto& finger : m_fingers)
                sum += (finger.*of - MIDDLE).length();
            return sum / m_fingers.size();
        }

        SPoint travel() const {
            SPoint sum;
            int    counted = 0;
            for (const auto& finger : m_fingers) {
                if (finger.counts) {
                    sum = sum + finger.at - finger.start;
                    ++counted;
                }
            }
            return counted ? sum / counted : sum;
        }

        void deliver() {
            m_state = DELIVERED;
            m_host.deliver();
        }

        bool start(const SStart& start, uint32_t time) {
            const auto WAS = m_state;
            // The travel starts from here, so that nothing jumps by what it took to recognise it.
            for (auto& finger : m_fingers) {
                finger.start  = finger.at;
                finger.counts = true;
            }
            m_speed.clear();
            m_speed.add({}, time);
            m_state = ACTIVE;
            if (!m_host.begin(start)) {
                m_state = WAS;
                for (auto& finger : m_fingers)
                    finger.counts = false;
                return false;
            }
            if (WAS != WATCHED)
                m_host.claim();
            return true;
        }

        void recognise(uint32_t time) {
            const auto   TRAVEL = center(&SFinger::at) - center(&SFinger::start);
            const double SPREAD = spread(&SFinger::at) - spread(&SFinger::start);
            // The middle of a pinch wanders, towards the thumb for one, but less than its fingers close.
            const bool PINCHES = std::abs(SPREAD) > TRAVEL.length();
            eGesture   gesture;
            if (PINCHES && std::abs(SPREAD) >= PINCH)
                gesture = SPREAD < 0 ? PINCH_IN : PINCH_OUT;
            else if (!PINCHES && std::max(std::abs(TRAVEL.x), std::abs(TRAVEL.y)) >= SWIPE)
                gesture = std::abs(TRAVEL.x) > std::abs(TRAVEL.y) ? SWIPE_X : SWIPE_Y;
            else
                return;
            if (!start({gesture, count(), center(&SFinger::at), TRAVEL}, time))
                m_state = CLAIMED;
        }

        void schedule(uint32_t time) {
            const bool OPEN = !m_fingers.empty() && m_state != ACTIVE && m_state != CLAIMED;
            if (OPEN && m_state == WAITING && m_fingers.size() == 1)
                m_host.wake(m_since + wait(), time);
            else if (OPEN && m_still)
                m_host.wake(m_since + HOLD, time);
            else
                m_host.wake(std::nullopt, time);
        }
    };
}

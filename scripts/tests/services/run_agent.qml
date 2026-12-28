import QtQuick
import QtTest
import StandIns
import Quickshell
import Quickshell.Hyprland
import "../services"

// The agents of herdr, when they notify, and which screen shows the console.
TestCase {
    name: "Agent"
    function initTestCase() {
        Agent.herdr;
        Stand.process("agents.py list").answer({
            agents: [
                {
                    id: "claude",
                    name: "Claude",
                    herdr: "claude-code",
                    hooks: "claude"
                }
            ],
            primary: "claude"
        });
    }
    function terminal(address, agent, status, changes) {
        return Object.assign({
            address: address,
            state: "live",
            agent: agent,
            status: status
        }, changes);
    }
    function lists(terminals) {
        Stand.process("herdr-core ls").answer({
            terminals: terminals
        });
        return Agent.agents.map(agent => agent.address + " " + agent.state);
    }

    function test_1_withoutHerdr() {
        const file = Stand.file("agent.json");
        const notifier = Stand.process("notify-send");
        file.load({
            state: "working",
            since: 5
        });
        compare(Agent.state, "");
        Hyprland.toplevels.values = [
            {
                wayland: {
                    appId: "desktop-ai"
                }
            }
        ];
        compare([Agent.state, Agent.since, Agent.title], ["working", 5000, "Claude"]);
        file.load({
            state: "permission",
            detail: "Run <b>?"
        });
        compare([notifier.running, notifier.title, notifier.body, Agent.unseen], [true, "assistant.notices.permission", "Run &lt;b&gt;?", true]);
        notifier.answer("");
        file.load({
            state: "working"
        });
        verify(!notifier.running);
        for (const [tier, plan] of [["default_claude_max_20x", "assistant.plans.max(20)"], ["claude_max", "assistant.plans.maxPlain"], ["claude_pro", "assistant.plans.pro"], ["free", ""]]) {
            Stand.file("agent-usage.json").load({
                tier: tier
            });
            compare(Agent.plan, plan);
        }
    }

    function test_2_theAgentsOfHerdr() {
        Stand.process("command -v herdr-core").answer("");
        verify(Agent.herdr);
        const events = Stand.process("herdr-core events");
        const notifier = Stand.process("notify-send");
        events.say({
            terminals: [
                {
                    address: "2",
                    status: {
                        state: "blocked",
                        msg: "May I?",
                        kind: "tool"
                    },
                    labels: {
                        where: "~/code"
                    },
                    status_ms: 20
                },
                {
                    address: "4",
                    status: {
                        app: "homemade",
                        state: "working"
                    },
                    status_ms: 40
                },
                null
            ]
        });
        // A shell is no agent, unless the events know what runs in it; a terminal that ended is none either.
        compare(lists([terminal("1", "codex", "done"), terminal("2", "claude-code", "blocked"), terminal("3", "zsh", "working"), terminal("4", "zsh", undefined), terminal("5", "codex", "working", {
                state: "exited"
            }), terminal("6", "gemini", "what")]), ["2 permission", "4 working", "1 finished", "6 ready"]);
        compare(Agent.agents.map(agent => agent.name), ["Claude", "homemade", "Codex", "Gemini CLI"]);
        compare([Agent.lead.msg, Agent.lead.kind, Agent.lead.where, Agent.lead.since], ["May I?", "tool", "~/code", 20]);
        // The first list only takes the state.
        verify(!notifier.running);

        // Moved to done: the message of the events was about another state.
        lists([terminal("2", "claude-code", "done"), terminal("1", "codex", "done")]);
        compare([notifier.running, notifier.title, notifier.body], [true, "assistant.notices.agentFinished(Claude)", "~/code"]);
        compare(Agent.noticeTerminal, "2");
        notifier.answer("");
        lists([terminal("2", "claude-code", "working"), terminal("1", "codex", "done")]);
        verify(!notifier.running);
        // The one with the latest change first among equals; an unreadable list changes nothing.
        compare(lists([terminal("1", "codex", "error"), terminal("2", "claude-code", "error")]), ["2 error", "1 error"]);
        Stand.process("herdr-core ls").answer("no");
        compare(Agent.agents.length, 2);
    }

    function test_3_whereTheConsoleIs() {
        const window = (workspace, monitor) => ({
                    workspace: {
                        name: workspace
                    },
                    monitor: {
                        name: monitor
                    }
                });
        const sees = (workspace, monitor) => {
            Hyprland.activeToplevel = window(workspace, monitor);
            return Agent.activeWindow !== null;
        };
        compare(Agent.activeWindow, null);
        compare([sees("1", "A"), sees("special:minimized", "A"), sees("special:ai", "A"), sees("special:shelf", "A")], [true, false, false, false]);
        Agent.unseen = true;
        Hyprland.event("activespecial", "special:ai,A");
        compare([Agent.consoleScreen, Agent.shelfScreen, Agent.unseen], ["A", "", false]);
        compare([sees("special:ai", "A"), sees("special:ai", "B")], [true, false]);
        // The other one takes its place, a close on another monitor says nothing about it.
        Hyprland.event("activespecial", ",B");
        compare(Agent.consoleScreen, "A");
        Hyprland.event("activespecial", "special:shelf,A");
        compare([Agent.consoleScreen, Agent.shelfScreen], ["", "A"]);
        Hyprland.event("activespecial", "special:shelf,B");
        Hyprland.event("activespecial", ",B");
        compare(Agent.shelfScreen, "");
        Hyprland.event("activespecial", "special:ai,A");
        Quickshell.screens = [
            {
                name: "B"
            }
        ];
        compare(Agent.consoleScreen, "");
    }
}

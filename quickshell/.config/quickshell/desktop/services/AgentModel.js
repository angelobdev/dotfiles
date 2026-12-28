.pragma library

// What the agents of herdr are doing and where the console is, from what herdr-core and Hyprland report. Agent.qml
// runs them and notifies.

// A few agents herdr knows that have no JSON file here.
var HERDR_NAMES = {
    "claude-code": "Claude Code",
    "codex": "Codex",
    "opencode": "opencode",
    "cursor": "Cursor",
    "gemini": "Gemini CLI",
    "grok": "Grok"
};
var URGENCY = {
    permission: 5,
    error: 4,
    working: 3,
    finished: 2,
    ready: 1
};

// The words of herdr-core for the state, as the rest of the shell names them.
function state(word) {
    return ({
            blocked: "permission",
            done: "finished",
            error: "error",
            working: "working"
        })[word] ?? "ready";
}

// herdr's name for an agent, as its JSON file (agents: agents.py list) names it, else one of HERDR_NAMES.
function agentName(app, agents) {
    return agents.find(agent => agent.herdr === app)?.name ?? HERDR_NAMES[app] ?? app;
}

// herdr names whatever runs in a terminal, a plain shell ("zsh") too: only agents count.
function known(app, agents) {
    return !!app && (agents.some(agent => agent.herdr === app) || app in HERDR_NAMES);
}

// The agents of `hc ls`, most urgent first. It says which run and their state ("agent", "status" as a word); details
// has the rest of each one (status.msg, status.kind, status_ms) from the events, by address.
function list(terminals, details, agents) {
    return terminals.filter(terminal => terminal.state === "live" && (known(terminal.agent, agents) || details[terminal.address]?.status?.app)).map(terminal => {
        const detail = details[terminal.address] ?? {};
        const app = known(terminal.agent, agents) ? terminal.agent : detail.status?.app || terminal.agent;
        const word = typeof terminal.status === "string" ? terminal.status : detail.status?.state;
        return {
            address: terminal.address,
            app: app,
            name: agentName(app, agents),
            state: state(word),
            kind: detail.status?.kind ?? "",
            msg: detail.status?.state === word ? detail.status?.msg ?? "" : "",
            where: terminal.where ?? detail.labels?.where ?? "",
            since: detail.status_ms ?? 0
        };
    }).sort((a, b) => (URGENCY[b.state] - URGENCY[a.state]) || (b.since - a.since));
}

// The states worth a notification.
function calls(state) {
    return ["permission", "finished", "error"].includes(state);
}

// The agents that moved to asking, finished or failed since the list before.
function moved(before, after) {
    const states = {};
    for (const agent of before)
        states[agent.address] = agent.state;
    return after.filter(agent => agent.state !== states[agent.address] && calls(agent.state));
}

// The last full record of each terminal, by address, with the ones of an event over it.
function withEvent(details, event) {
    const next = Object.assign({}, details);
    for (const terminal of event.terminals ?? [])
        if (terminal?.address)
            next[terminal.address] = terminal;
    return next;
}

// The subscription in the tier of Claude Code: { name: "max", "pro" or "", times: "20" for Max 20x, else "" }.
function plan(tier) {
    const times = /max_(\d+)x/.exec(tier);
    return {
        name: /max/.test(tier) ? "max" : /pro/.test(tier) ? "pro" : "",
        times: times ? times[1] : ""
    };
}

// Whether a window is on screen: not minimized, nor on the console or the shelf ("" while hidden) with that hidden or
// on another monitor.
function inSight(workspace, monitor, consoleScreen, shelfScreen) {
    if (workspace === "special:minimized")
        return false;
    const shown = workspace === "special:ai" ? consoleScreen : workspace === "special:shelf" ? shelfScreen : null;
    return shown === null || shown === monitor;
}

// The screen showing a special workspace after activespecial>>WORKSPACE,MONITOR, with an empty workspace when the
// one of that monitor closes.
function specialScreen(current, name, workspace, monitor) {
    return workspace === name ? monitor : current === monitor ? "" : current;
}

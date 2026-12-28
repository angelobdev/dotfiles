.pragma library

// When the global menu reads the menu of a window again (services/GlobalMenu.qml), here so
// scripts/tests/tst_global_menu_model.qml can check it. A read walks the D-Bus objects or the accessibility tree
// of the app, and a browser or a terminal can change its title several times a second.
var SETTLE = 60000;

// known: what is kept of the window ({source, titled, class, title, since, asked}), null for one never asked about;
// since is the first question about this app in it and asked the last one, in milliseconds.
function asks(known, window, now) {
  if (!known || known.class !== window.class) return true;
  if (known.title === window.title) return false;
  // Not answered yet, or a menu picked among the windows of the app by a title that did not tell them apart.
  if (known.source === "" || known.titled) return true;
  // An app that is starting shows its menu a little after its window.
  if (known.source === "none" && now - known.since < SETTLE) return true;
  return now - known.asked >= SETTLE;
}

// What is kept of a window as it is asked about: its last menu stays until the answer.
function asked(known, window, now) {
  const same = known && known.class === window.class;
  return Object.assign({ source: "", titled: false, menu: [] }, known, {
    class: window.class,
    title: window.title,
    since: same ? known.since : now,
    asked: now,
  });
}

// { clients: the windows that count, targets: by monitor name, the window whose menu its bar shows }.
function plan(all, monitors, active) {
  // A window on a special workspace not shown is the hidden console keeping the focus (Agent.activeWindow).
  const special = active.workspace?.name ?? "";
  if (special.startsWith("special:") && !monitors.some((monitor) => monitor.specialWorkspace?.name === special)) active = {};
  const clients = all.filter((client) => client.mapped !== false && ((client.workspace?.id ?? -1) > 0 || client.address === active.address));
  const targets = {};
  for (const monitor of monitors) {
    let window = null;
    if (monitor.focused && active.address) window = clients.find((client) => client.address === active.address) ?? null;
    if (!window) {
      // Elsewhere, the window last used on the workspace it shows.
      const shown = clients.filter((client) => client.workspace?.id === monitor.activeWorkspace?.id && client.monitor === monitor.id);
      shown.sort((a, b) => a.focusHistoryID - b.focusHistoryID);
      window = shown[0] ?? null;
    }
    if (window)
      targets[monitor.name] = {
        address: window.address,
        class: window.class ?? "",
        title: window.title ?? "",
        pid: window.pid ?? 0,
        xwayland: window.xwayland === true,
        floating: window.floating === true,
      };
  }
  return { clients: clients, targets: targets };
}

// The menus of the windows still there; the same object when none goes.
function kept(menus, clients) {
  const next = {};
  for (const address in menus) if (clients.some((client) => client.address === address)) next[address] = menus[address];
  return Object.keys(next).length === Object.keys(menus).length ? menus : next;
}

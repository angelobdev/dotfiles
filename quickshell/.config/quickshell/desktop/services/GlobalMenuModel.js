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

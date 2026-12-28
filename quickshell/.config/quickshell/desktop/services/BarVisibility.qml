pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Hyprland
import ".."

Singleton {
    id: root
    // Hidden by the user (Super + B, the full-screen desktop): every bar, until shown again or the shell restarts.
    property bool userHidden: false
    // hide, show, toggle (desktop-shell bar, and the "desktop-bar" custom events of binds.lua).
    function request(action) {
        if (action === "hide" || action === "show")
            userHidden = action === "hide";
        else if (action === "toggle") {
            userHidden = !userHidden;
            // Super + B: hidden, nothing on screen says it was on purpose.
            Osd.showState("dock", I18n.tr("bindings.toggleBar"), I18n.tr(userHidden ? "common.off" : "common.on"));
        }
        else
            return false;
        return true;
    }
    Connections {
        target: Hyprland
        function onRawEvent(event) {
            if (event.name === "custom" && /^desktop-bar (hide|show|toggle)$/.test(event.data))
                root.request(event.data.split(" ")[1]);
        }
    }
}

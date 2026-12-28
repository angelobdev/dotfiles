//@ pragma UseQApplication
//@ pragma Env QT_QUICK_CONTROLS_STYLE=Basic
// The Appearance app (desktop-appearance): Settings → Appearance in a window of its own, for a desktop without the
// shell (GNOME, Plasma). Theme, wallpaper, fonts, icons and cursors go through theme.py as in the shell, so GTK,
// Qt and KDE applications follow the same theme in every session.
import QtQuick
import QtQuick.Dialogs
import Quickshell
import "."
import "panels/theming"
import "services"

ShellRoot {
    id: root
    FloatingWindow {
        id: window
        title: I18n.tr("settings.sections.appearance")
        implicitWidth: 960
        implicitHeight: 720
        minimumSize: Qt.size(560, 480)
        color: Theme.panelBody
        onVisibleChanged: if (!visible)
            Qt.quit()
        contentItem.Keys.onEscapePressed: Qt.quit()
        ThemingView {
            anchors {
                fill: parent
                margins: 22
            }
            title: I18n.tr("settings.sections.appearance")
            standalone: true
            active: true
            Component.onCompleted: activate()
            onImageRequested: imageDialog.open()
        }
    }
    // Custom... of the wallpaper page: any image wallpaper.py reads (common.IMAGES), applied and remembered for the
    // theme like a listed one.
    FileDialog {
        id: imageDialog
        title: I18n.tr("theming.chooseImage")
        nameFilters: [I18n.tr("theming.imageFilter") + " (*.jpg *.jpeg *.png *.webp *.jxl *.avif *.bmp *.tif *.tiff)"]
        onAccepted: Theming.setWallpaper(decodeURIComponent(selectedFile.toString().replace(/^file:\/\//, "")))
    }
}

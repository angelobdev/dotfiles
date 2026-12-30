import QtQuick
import Quickshell
import "FileUrl.js" as FileUrl

// The picture of a file as desktop_files.py describes it: its thumbnail, or the first of its icons that the theme has.
Image {
    id: root
    // { image, icons }; image can be left out.
    property var file: null
    asynchronous: true
    fillMode: Image.PreserveAspectFit
    sourceSize: Qt.size(width * 2, height * 2)
    source: {
        if (!file)
            return "";
        if (file.image)
            return FileUrl.of(file.image);
        for (const name of file.icons) {
            const found = name.startsWith("/") ? FileUrl.of(name) : Quickshell.iconPath(name, true);
            if (found !== "")
                return found;
        }
        return Quickshell.iconPath("text-x-generic", "application-x-executable");
    }
}

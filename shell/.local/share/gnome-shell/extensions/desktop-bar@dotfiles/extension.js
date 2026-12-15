// GNOME's top bar in the bar style of the desktop (Appearance → Theme → Bar): shaded, floating, pills or
// transparent, with the colours, rounding and screen margin of the theme. It reads the file the Quickshell bar reads
// (desktop-theme writes it, Theme.qml), so both sessions follow the same choice, and restyles the bar when it changes.
import Gio from 'gi://Gio';
import GLib from 'gi://GLib';
import St from 'gi://St';
import * as Main from 'resource:///org/gnome/shell/ui/main.js';
import {Extension} from 'resource:///org/gnome/shell/extensions/extension.js';
import {stylesheet} from './style.js';

const FOLDER = GLib.build_filenamev([GLib.get_user_state_dir(), 'desktop-theme']);
const NAME = 'quickshell.json';
const CLASS = 'desktop-bar';

export default class DesktopBarExtension extends Extension {
    enable() {
        this._count = 0;
        this._file = null;
        this._timeout = 0;
        Main.panel.add_style_class_name(CLASS);
        Main.layoutManager.panelBox.add_style_class_name(CLASS);
        // The folder, not the file: desktop-theme replaces the file by renaming a new one over it.
        GLib.mkdir_with_parents(FOLDER, 0o755);
        this._monitor = Gio.File.new_for_path(FOLDER).monitor_directory(Gio.FileMonitorFlags.WATCH_MOVES, null);
        this._monitorId = this._monitor.connect('changed', (_monitor, file, other) => {
            if (file?.get_basename() === NAME || other?.get_basename() === NAME)
                this._schedule();
        });
        this._apply();
    }

    disable() {
        if (this._timeout)
            GLib.source_remove(this._timeout);
        this._timeout = 0;
        this._monitor.disconnect(this._monitorId);
        this._monitor.cancel();
        this._monitor = null;
        this._unload();
        Main.panel.remove_style_class_name(CLASS);
        Main.layoutManager.panelBox.remove_style_class_name(CLASS);
    }

    // A burst of events (write, rename) restyles once.
    _schedule() {
        if (this._timeout)
            GLib.source_remove(this._timeout);
        this._timeout = GLib.timeout_add(GLib.PRIORITY_DEFAULT, 150, () => {
            this._timeout = 0;
            this._apply();
            return GLib.SOURCE_REMOVE;
        });
    }

    _apply() {
        let theme = {};
        try {
            const [, bytes] = GLib.file_get_contents(GLib.build_filenamev([FOLDER, NAME]));
            theme = JSON.parse(new TextDecoder().decode(bytes));
        } catch (error) {
            // No theme yet, or a file being written: the defaults, until the next change.
        }
        // A new file name each time: St keeps a parsed stylesheet by file.
        const folder = GLib.build_filenamev([GLib.get_user_runtime_dir(), CLASS]);
        GLib.mkdir_with_parents(folder, 0o700);
        const file = Gio.File.new_for_path(GLib.build_filenamev([folder, `bar-${this._count++}.css`]));
        try {
            file.replace_contents(new TextEncoder().encode(stylesheet(theme)), null, false,
                Gio.FileCreateFlags.REPLACE_DESTINATION, null);
        } catch (error) {
            console.warn(`${CLASS}: ${error.message}`);
            return;
        }
        this._unload();
        St.ThemeContext.get_for_stage(global.stage).get_theme().load_stylesheet(file);
        this._file = file;
    }

    _unload() {
        if (!this._file)
            return;
        St.ThemeContext.get_for_stage(global.stage).get_theme().unload_stylesheet(this._file);
        try {
            this._file.delete(null);
        } catch (error) {
            // Already gone.
        }
        this._file = null;
    }
}

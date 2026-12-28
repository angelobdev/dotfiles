pragma Singleton
import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "WeatherCodes.js" as WeatherCodes

// Weather for the calendar panel (weather.py: Open-Meteo, the place from GeoClue or Config.weatherCity),
// asked when the panel opens; weather.py keeps it 30 minutes, so opening it often costs nothing.
Singleton {
    id: root
    property var data: ({})
    readonly property bool ready: !!data.current
    readonly property bool enabled: Config.weatherEnabled

    function refresh() {
        if (enabled && !reader.running)
            reader.running = true;
    }
    function icon(code, day) {
        return WeatherCodes.icon(code, day);
    }
    function condition(code) {
        return ({
                clear: I18n.tr("weather.conditions.clear"),
                partly: I18n.tr("weather.conditions.partly"),
                cloudy: I18n.tr("weather.conditions.cloudy"),
                fog: I18n.tr("weather.conditions.fog"),
                drizzle: I18n.tr("weather.conditions.drizzle"),
                rain: I18n.tr("weather.conditions.rain"),
                showers: I18n.tr("weather.conditions.showers"),
                snow: I18n.tr("weather.conditions.snow"),
                storm: I18n.tr("weather.conditions.storm")
            })[WeatherCodes.kind(code)];
    }
    Process {
        id: reader
        command: ["python3", Quickshell.env("HOME") + "/.local/libexec/desktop/weather.py", "now"].concat(Config.weatherCity !== "" ? [Config.weatherCity] : [])
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const value = JSON.parse(text);
                    if (value && typeof value === "object")
                        root.data = value;
                } catch (failure) {}
            }
        }
    }
}

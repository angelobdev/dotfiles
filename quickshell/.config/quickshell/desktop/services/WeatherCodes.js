.pragma library

// The WMO weather codes, as Open-Meteo reports them (Weather.qml).

function kind(code) {
    if (code === 0)
        return "clear";
    if (code <= 2)
        return "partly";
    if (code === 3)
        return "cloudy";
    if (code === 45 || code === 48)
        return "fog";
    if (code >= 51 && code <= 57)
        return "drizzle";
    if (code >= 61 && code <= 67)
        return "rain";
    if (code >= 80 && code <= 82)
        return "showers";
    if (code >= 71 && code <= 77 || code === 85 || code === 86)
        return "snow";
    return code >= 95 ? "storm" : "cloudy";
}

function icon(code, day) {
    return ({
            clear: day === false ? "night" : "sun",
            partly: day === false ? "cloud" : "cloud-sun",
            cloudy: "cloud",
            fog: "fog",
            drizzle: "rain",
            rain: "rain",
            showers: "rain",
            snow: "snow",
            storm: "storm"
        })[kind(code)];
}

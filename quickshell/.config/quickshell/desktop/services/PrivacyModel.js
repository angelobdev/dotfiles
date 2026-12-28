.pragma library

// The names of the apps using the microphone or a camera (Privacy.qml).

function appName(node) {
    const properties = node?.properties ?? {};
    return properties["application.name"] || node?.description || node?.name || "";
}

function unique(names) {
    return names.filter((name, index) => name !== "" && names.indexOf(name) === index);
}

// holders: the processes with a camera open. PipeWire itself stands for the apps reading it through its streams.
function cameraApps(holders, streams) {
    return unique(holders.reduce((names, name) => names.concat(name === "pipewire" || name === "wireplumber" ? streams.map(node => appName(node)) : [name]), []));
}

.pragma library

// A file:// URL for a local path, each part escaped, so names with spaces, # or % load as written.
function of(path) {
    return "file://" + path.split("/").map(encodeURIComponent).join("/");
}

// The local path of a file:// URL, "" for any other.
function path(url) {
    const match = String(url).match(/^file:\/\/(?:localhost)?(\/.*)$/);
    return match ? decodeURIComponent(match[1]) : "";
}

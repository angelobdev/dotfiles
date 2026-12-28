.pragma library

// The geometry and the history of the screenshot editor (capture/CaptureWindow.qml), without QML. Coordinates are
// logical, from the top-left corner of the monitor; what is cut out of the picture falls on whole pixels of the screen.

function snap(value, scale) {
  return Math.round(value * scale) / scale;
}

function clamp(value, low, high) {
  return Math.max(low, Math.min(high, value));
}

// The area between two points, inside the monitor ({ width, height }).
function between(a, b, bounds, scale) {
  const x1 = snap(clamp(Math.min(a.x, b.x), 0, bounds.width), scale);
  const y1 = snap(clamp(Math.min(a.y, b.y), 0, bounds.height), scale);
  const x2 = snap(clamp(Math.max(a.x, b.x), 0, bounds.width), scale);
  const y2 = snap(clamp(Math.max(a.y, b.y), 0, bounds.height), scale);
  return { x: x1, y: y1, width: x2 - x1, height: y2 - y1 };
}

function contains(rect, x, y) {
  return x >= rect.x && y >= rect.y && x < rect.x + rect.width && y < rect.y + rect.height;
}

function intersects(a, b) {
  return a.x < b.x + b.width && b.x < a.x + a.width && a.y < b.y + b.height && b.y < a.y + a.height;
}

function shifted(rect, dx, dy, bounds, scale) {
  return {
    x: snap(clamp(rect.x + dx, 0, bounds.width - rect.width), scale),
    y: snap(clamp(rect.y + dy, 0, bounds.height - rect.height), scale),
    width: rect.width,
    height: rect.height,
  };
}

// The eight handles of an area, by the sides they move: "nw", "n", …
function handles(rect) {
  const xs = { w: rect.x, "": rect.x + rect.width / 2, e: rect.x + rect.width };
  const ys = { n: rect.y, "": rect.y + rect.height / 2, s: rect.y + rect.height };
  return ["nw", "n", "ne", "e", "se", "s", "sw", "w"].map((name) => ({
    name: name,
    x: xs[name.replace(/[ns]/, "")],
    y: ys[name.replace(/[ew]/, "")],
  }));
}

function handleAt(rect, x, y, reach) {
  let best = "";
  let distance = reach;
  for (const handle of handles(rect)) {
    const away = Math.max(Math.abs(handle.x - x), Math.abs(handle.y - y));
    if (away <= distance) {
      best = handle.name;
      distance = away;
    }
  }
  return best;
}

// An area with some of its sides moved; past the opposite one, it turns over.
function resized(rect, handle, dx, dy, bounds, scale) {
  let x1 = rect.x, y1 = rect.y, x2 = rect.x + rect.width, y2 = rect.y + rect.height;
  if (handle.includes("w")) x1 += dx;
  if (handle.includes("e")) x2 += dx;
  if (handle.includes("n")) y1 += dy;
  if (handle.includes("s")) y2 += dy;
  return between({ x: x1, y: y1 }, { x: x2, y: y2 }, bounds, scale);
}

// Windows as { address, x, y, width, height, floating, order (0 the last focused), special, fullscreen }, the
// topmost first.
function stacked(windows) {
  const level = (w) => (w.special ? 4 : 0) + (w.fullscreen ? 2 : 0) + (w.floating ? 1 : 0);
  return windows.slice().sort((a, b) => level(b) - level(a) || a.order - b.order);
}

function windowAt(windows, x, y) {
  return windows.find((w) => contains(w, x, y)) ?? null;
}

// Whether another window is over this one (windows topmost first): the screen does not show all of it.
function covered(window, windows) {
  const index = windows.findIndex((w) => w.address === window.address);
  return windows.slice(0, Math.max(0, index)).some((w) => intersects(w, window));
}

// Where a bar goes by an area: under it, over it, or inside at the bottom when there is no room for either.
function place(size, rect, bounds, gap) {
  const x = clamp(rect.x + rect.width / 2 - size.width / 2, gap, Math.max(gap, bounds.width - size.width - gap));
  let y = rect.y + rect.height + gap;
  if (y + size.height + gap > bounds.height) y = rect.y - size.height - gap;
  if (y < gap) y = Math.min(rect.y + rect.height, bounds.height) - size.height - gap;
  return { x: Math.round(x), y: Math.round(Math.max(gap, y)) };
}

// What was drawn: { list, index }, each step the whole list of marks.
function history() {
  return { steps: [[]], index: 0 };
}

function marks(state) {
  return state.steps[state.index];
}

function pushed(state, list) {
  const steps = state.steps.slice(0, state.index + 1).concat([list]);
  return { steps: steps, index: steps.length - 1 };
}

function undone(state) {
  return { steps: state.steps, index: Math.max(0, state.index - 1) };
}

function redone(state) {
  return { steps: state.steps, index: Math.min(state.steps.length - 1, state.index + 1) };
}

function nextNumber(list) {
  return list.reduce((most, mark) => (mark.kind === "number" ? Math.max(most, mark.number) : most), 0) + 1;
}

// The sizes of the three steps.
var STROKES = [3, 5, 9];
var TEXTS = [18, 28, 44];
var BADGES = [28, 38, 52];

// A mark dragged from a point to another; square (Shift): equal sides, or a line at a multiple of 45 degrees.
function drawn(mark, x, y, square) {
  if (mark.kind === "pen" || mark.kind === "highlighter") {
    const last = mark.points[mark.points.length - 1];
    if (Math.abs(last.x - x) + Math.abs(last.y - y) < 2) return mark;
    return Object.assign({}, mark, { points: square ? [mark.points[0], { x: x, y: y }] : mark.points.concat([{ x: x, y: y }]) });
  }
  let dx = x - mark.x1, dy = y - mark.y1;
  if (square && mark.kind === "arrow") {
    const step = Math.PI / 4;
    const angle = Math.round(Math.atan2(dy, dx) / step) * step;
    const length = Math.hypot(dx, dy);
    dx = Math.cos(angle) * length;
    dy = Math.sin(angle) * length;
  } else if (square) {
    const side = Math.max(Math.abs(dx), Math.abs(dy));
    dx = dx < 0 ? -side : side;
    dy = dy < 0 ? -side : side;
  }
  return Object.assign({}, mark, { x2: mark.x1 + dx, y2: mark.y1 + dy });
}

function box(mark) {
  if (mark.points) {
    const xs = mark.points.map((p) => p.x), ys = mark.points.map((p) => p.y);
    const x = Math.min(...xs), y = Math.min(...ys);
    return { x: x, y: y, width: Math.max(...xs) - x, height: Math.max(...ys) - y };
  }
  if (mark.kind === "number") {
    const size = BADGES[mark.size];
    return { x: mark.x1 - size / 2, y: mark.y1 - size / 2, width: size, height: size };
  }
  return {
    x: Math.min(mark.x1, mark.x2),
    y: Math.min(mark.y1, mark.y2),
    width: Math.abs(mark.x2 - mark.x1),
    height: Math.abs(mark.y2 - mark.y1),
  };
}

// A click that was not a drag draws nothing.
function empty(mark) {
  if (mark.kind === "number") return false;
  if (mark.kind === "text") return mark.text.trim() === "";
  const size = box(mark);
  return size.width < 3 && size.height < 3;
}

function moved(mark, dx, dy) {
  const copy = Object.assign({}, mark);
  if (mark.points) copy.points = mark.points.map((p) => ({ x: p.x + dx, y: p.y + dy }));
  else {
    copy.x1 += dx;
    copy.x2 += dx;
    copy.y1 += dy;
    copy.y2 += dy;
  }
  return copy;
}

// The mark under a point, the last drawn first: its id, 0 for none.
function markAt(list, x, y) {
  for (let i = list.length - 1; i >= 0; --i) {
    const area = box(list[i]);
    const reach = 8;
    if (contains({ x: area.x - reach, y: area.y - reach, width: area.width + 2 * reach, height: area.height + 2 * reach }, x, y))
      return list[i].id;
  }
  return 0;
}

// An arrow as the outline of a filled shape: a shaft that widens towards the head, as on macOS.
function arrowPath(mark) {
  const width = STROKES[mark.size];
  const length = Math.hypot(mark.x2 - mark.x1, mark.y2 - mark.y1);
  if (length < 1) return "";
  const ux = (mark.x2 - mark.x1) / length, uy = (mark.y2 - mark.y1) / length;
  const head = Math.min(length * 0.6, width * 5);
  const at = (along, across) => (mark.x1 + ux * along - uy * across).toFixed(2) + " " + (mark.y1 + uy * along + ux * across).toFixed(2);
  const neck = length - head * 0.85;
  return "M " + [
    at(0, -width * 0.25), at(neck, -width * 0.6), at(length - head, -head * 0.5), at(length, 0),
    at(length - head, head * 0.5), at(neck, width * 0.6), at(0, width * 0.25),
  ].join(" L ") + " Z";
}

// A line through the points of a pen, rounded at each.
function penPath(points) {
  const at = (p) => p.x.toFixed(2) + " " + p.y.toFixed(2);
  const middle = (a, b) => ({ x: (a.x + b.x) / 2, y: (a.y + b.y) / 2 });
  if (points.length < 2) return "M " + at(points[0]) + " L " + at({ x: points[0].x + 0.1, y: points[0].y });
  let path = "M " + at(points[0]);
  for (let i = 1; i < points.length - 1; ++i) path += " Q " + at(points[i]) + " " + at(middle(points[i], points[i + 1]));
  return path + " L " + at(points[points.length - 1]);
}

// Black or white, whichever reads on a colour ({ r, g, b } from 0 to 1).
function inkOn(color) {
  return 0.299 * color.r + 0.587 * color.g + 0.114 * color.b > 0.6 ? "#000000" : "#ffffff";
}

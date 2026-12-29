.pragma library

// Where the windows of a desktop go in the overview: rows of windows at one scale, never overlapping, near where
// they are on the screen (windows higher up in the rows above, and from left to right in a row).
// windows: [{ key, x, y, width, height }] in screen coordinates; area: { x, y, width, height }. Returns
// key -> { x, y, width, height }.
function arrange(windows, area, gap) {
  const result = {};
  if (!windows.length || area.width <= 0 || area.height <= 0) return result;
  // A small window (a dialog) would be unreadable at the scale of a full one: it counts as up to half as large again.
  const sized = windows.map((w) => {
    const boost = 1.5 - 0.5 * Math.min(1, w.height / area.height);
    return {
      key: w.key,
      cx: w.x + w.width / 2,
      cy: w.y + w.height / 2,
      width: Math.max(1, w.width) * boost,
      height: Math.max(1, w.height) * boost,
      boost: boost,
    };
  });
  let best = null;
  for (let count = 1; count <= sized.length; ++count) {
    const rows = split(sized, count);
    const scale = fit(rows, area, gap);
    // As many rows as it takes for larger windows; at the same size, the fewer the better.
    if (!best || scale > best.scale * 1.01) best = { rows: rows, scale: scale };
  }
  const heights = best.rows.map((row) => Math.max(...row.map((w) => size(w, best.scale).height)));
  let y = area.y + (area.height - heights.reduce((a, b) => a + b, 0) - gap * (heights.length - 1)) / 2;
  best.rows.forEach((row, index) => {
    const sizes = row.map((w) => size(w, best.scale));
    let x = area.x + (area.width - sizes.reduce((a, s) => a + s.width, 0) - gap * (row.length - 1)) / 2;
    row.forEach((w, column) => {
      const s = sizes[column];
      result[w.key] = {
        x: Math.round(x),
        y: Math.round(y + (heights[index] - s.height) / 2),
        width: Math.round(s.width),
        height: Math.round(s.height),
      };
      x += s.width + gap;
    });
    y += heights[index] + gap;
  });
  return result;
}

// Never larger than the window is on the screen.
function size(w, scale) {
  const used = Math.min(scale, 1 / w.boost);
  return { width: w.width * used, height: w.height * used };
}

// The windows in rows of about the same width, from the highest on the screen.
function split(sized, count) {
  const sorted = sized.slice().sort((a, b) => a.cy - b.cy || a.cx - b.cx);
  const total = sorted.reduce((sum, w) => sum + w.width, 0);
  const rows = [];
  let row = [];
  let used = 0;
  sorted.forEach((w, index) => {
    const left = sorted.length - index;
    const rowsLeft = count - rows.length;
    // The next row starts once this one has its share, or when each row left needs one of the windows left.
    if (row.length && rowsLeft > 1 && (used + w.width / 2 > (total * (rows.length + 1)) / count || left < rowsLeft)) {
      rows.push(row);
      row = [];
    }
    row.push(w);
    used += w.width;
  });
  rows.push(row);
  return rows.map((r) => r.sort((a, b) => a.cx - b.cx || a.cy - b.cy));
}

function fit(rows, area, gap) {
  const heights = rows.reduce((sum, row) => sum + Math.max(...row.map((w) => w.height)), 0);
  let scale = Math.max(0.01, area.height - gap * (rows.length - 1)) / heights;
  for (const row of rows) {
    const width = row.reduce((sum, w) => sum + w.width, 0);
    scale = Math.min(scale, Math.max(0.01, area.width - gap * (row.length - 1)) / width);
  }
  return scale;
}

// The window an arrow key moves to from `key`: the nearest one on that side, what is off its line counting double.
// Without one selected, the first of the top row. "" when there is none.
function neighbour(slots, key, dx, dy) {
  const keys = Object.keys(slots);
  const from = slots[key];
  if (!from) return keys.sort((a, b) => slots[a].y - slots[b].y || slots[a].x - slots[b].x)[0] ?? "";
  const middle = (s) => ({ x: s.x + s.width / 2, y: s.y + s.height / 2 });
  const start = middle(from);
  let best = "";
  let distance = Infinity;
  for (const other of keys) {
    if (other === key) continue;
    const at = middle(slots[other]);
    const along = (at.x - start.x) * dx + (at.y - start.y) * dy;
    const across = Math.abs((at.x - start.x) * dy) + Math.abs((at.y - start.y) * dx);
    // Up and down change row: a window of the same row, a little higher, is not above.
    const beside = dy !== 0 && other !== key && at.y < from.y + from.height && at.y > from.y;
    if (along <= 1 || beside) continue;
    if (along + 2 * across < distance) {
      distance = along + 2 * across;
      best = other;
    }
  }
  return best || key;
}

// The number of a desktop key: 1-9 the desktops with that number, 0 the tenth, as with Super (binds.lua).
function desktopOf(text) {
  return /^[0-9]$/.test(text) ? Number(text) || 10 : 0;
}

// Let go by the fingers at this progress, this fast (in progress a second): where it goes, and an animation that starts
// as fast as they were. A flick decides by its direction, the rest by the nearer end.
function letGo(progress, speed, longest) {
  const open = Math.abs(speed) > 0.6 ? speed > 0 : progress > 0.5;
  const left = open ? 1 - progress : progress;
  const towards = Math.max(0, open ? speed : -speed);
  if (left <= 0 || longest <= 0) return { open: open, duration: 0, curve: [] };
  // Short of the end by a third at the speed of the fingers: the rest is slowing down.
  let duration = longest * Math.max(0.35, left);
  if (towards > 0) duration = Math.max(90, Math.min(duration, 3000 * left / towards));
  const start = Math.min(1, towards * duration / 1000 * 0.3 / left);
  return { open: open, duration: Math.round(duration), curve: [0.3, start, 0.3, 1, 1, 1] };
}

function between(from, to, progress) {
  return from + (to - from) * progress;
}

.pragma library

// Where the icons of the desktop are: cells counted from the top right corner, down and then to the left, as on macOS.
// A position is [column, row]; positions maps a file name to the cell it was dragged to.

function free(taken, columns, rows) {
  for (let column = 0; column < columns; column++)
    for (let row = 0; row < rows; row++)
      if (!taken[column + "," + row]) return [column, row];
  return null;
}

// The cell of every file: its own if it has one on this grid, else the first free one. Files past the last cell get none.
function place(files, positions, columns, rows) {
  const cells = {};
  const taken = {};
  for (const file of files) {
    const cell = positions[file];
    if (!valid(cell) || cell[0] >= columns || cell[1] >= rows || taken[cell.join()]) continue;
    cells[file] = [cell[0], cell[1]];
    taken[cell.join()] = true;
  }
  for (const file of files) {
    if (cells[file]) continue;
    const cell = free(taken, columns, rows);
    if (!cell) break;
    cells[file] = cell;
    taken[cell.join()] = true;
  }
  return cells;
}

function valid(cell) {
  return Array.isArray(cell) && cell.length === 2 && cell.every((n) => Number.isInteger(n) && n >= 0);
}

// The positions after dragging some files by a number of cells. The others stay where they are (their cells are
// kept too, so nothing flows into the gap); one that would land outside or on another stays as well.
function move(cells, dragged, columnStep, rowStep, columns, rows) {
  const result = Object.assign({}, cells);
  const taken = {};
  for (const file in cells) if (!dragged.includes(file)) taken[cells[file].join()] = true;
  const targets = {};
  for (const file of dragged) {
    if (!cells[file]) continue;
    const target = [cells[file][0] + columnStep, cells[file][1] + rowStep];
    if (target[0] < 0 || target[0] >= columns || target[1] < 0 || target[1] >= rows || taken[target.join()]) return result;
    targets[file] = target;
  }
  return Object.assign(result, targets);
}

function parse(text) {
  const result = {};
  try {
    const data = JSON.parse(text);
    for (const file in data) if (valid(data[file])) result[file] = data[file];
  } catch (error) {}
  return result;
}

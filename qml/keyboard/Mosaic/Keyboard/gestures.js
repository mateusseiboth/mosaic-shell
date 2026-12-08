.pragma library

// Rules behind the space bar's gestures, kept apart from the key so they
// can be tested on their own.

// Two spaces within this time make the second one a period.
const doubleSpaceMs = 1000
// How far the finger travels along the bar before it moves the cursor.
const dragSlop = 24

// Characters after which a second space is just a space.
const stoppers = " \t\n.,;:!?"

// `before`: the text up to the cursor, the first space included;
// `elapsedMs`: time since that space (negative: there was none).
function isDoubleSpacePeriod(before, elapsedMs) {
    if (elapsedMs < 0 || elapsedMs > doubleSpaceMs) return false
    if (before.length < 2 || before[before.length - 1] !== " ") return false
    return stoppers.indexOf(before[before.length - 2]) < 0
}

function isCursorDrag(dx) {
    return Math.abs(dx) >= dragSlop
}

// Whole characters the cursor moves for `dx` pixels, `step` pixels each.
function cursorSteps(dx, step) {
    return Math.trunc(dx / step)
}

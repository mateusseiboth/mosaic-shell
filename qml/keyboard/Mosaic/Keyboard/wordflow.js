.pragma library

// Word Flow: the word a finger's trace across the letter keys spells.
//
// Each dictionary word that starts and ends on the keys under the trace's
// ends gets an ideal trace through its key centres; the closest ones win,
// with frequent words breaking near ties. Distances are in key widths.

// Points both traces are resampled to before comparing them.
const samples = 48
// Farther than this from where the finger went, a letter can't be meant.
const reach = 1.0
// How much farther than its closest point the finger may go before it has
// left a key.
const leaveMargin = 0.25
// Keys nearly as close as the nearest one to an end of the trace count too.
const endSlack = 0.35
// Weight of a word's rarity (log of its rank) against the trace distance.
const rarityWeight = 0.06
// A finger that travels less than this is tapping, not tracing.
const swipeDistance = 0.9

// Lower case without accents: the key a letter sits on ("ç" is on "c").
function fold(word) {
    return word.toLowerCase().normalize("NFD").replace(/[̀-ͯ]/g, "")
}

// Doubled letters are one stop on the trace ("carro" is traced c-a-r-o).
function collapse(letters) {
    return letters.replace(/(.)\1+/g, "$1")
}

function isSwipe(trace, keyWidth) {
    const start = trace[0]
    return trace.some(p => Math.hypot(p.x - start.x, p.y - start.y) >= swipeDistance * keyWidth)
}

// Words by their first and last key ("cs" for "casa"), most frequent first.
function buildIndex(words) {
    const index = {}
    words.forEach((word, rank) => {
        const base = collapse(fold(word))
        if (base.length < 2 || !/^[a-z]+$/.test(base)) return
        const edge = base[0] + base[base.length - 1]
        if (!index[edge]) index[edge] = []
        index[edge].push({ word: word, base: base, rank: rank })
    })
    return index
}

function pathLength(points) {
    let total = 0
    for (let i = 1; i < points.length; i++)
        total += Math.hypot(points[i].x - points[i - 1].x, points[i].y - points[i - 1].y)
    return total
}

// `count` points evenly spaced along the polyline.
function resample(points, count) {
    const total = pathLength(points)
    if (total === 0) return Array.from({ length: count }, () => points[0])
    const step = total / (count - 1)
    const out = [points[0]]
    let carried = 0
    for (let i = 1; i < points.length && out.length < count; i++) {
        let a = points[i - 1]
        const b = points[i]
        let segment = Math.hypot(b.x - a.x, b.y - a.y)
        while (carried + segment >= step && out.length < count) {
            const t = (step - carried) / segment
            a = { x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t }
            out.push(a)
            segment = Math.hypot(b.x - a.x, b.y - a.y)
            carried = 0
        }
        carried += segment
    }
    while (out.length < count) out.push(points[points.length - 1])
    return out
}

// The letters whose keys are (nearly) the nearest to `point`.
function lettersNear(point, keys) {
    const ranked = Object.keys(keys)
        .map(letter => ({ letter: letter, d: Math.hypot(keys[letter].x - point.x, keys[letter].y - point.y) }))
        .sort((a, b) => a.d - b.d)
    return ranked.filter(k => k.d <= ranked[0].d + endSlack * keyWidthOf(keys)).map(k => k.letter)
}

// Key width, from the distance between two neighbouring keys of a row.
function keyWidthOf(keys) {
    return keys.s && keys.a ? Math.abs(keys.s.x - keys.a.x) : 40
}

function distance(a, b) {
    return Math.hypot(a.x - b.x, a.y - b.y)
}

// How far (key widths) each letter's key is from the trace, walking along
// it in the word's order; null when a letter is out of reach.
function letterDistances(base, user, keys, keyWidth) {
    const out = []
    let from = 0
    for (const letter of base) {
        const centre = keys[letter]
        if (!centre) return null
        let hit = -1
        for (let j = from; j < user.length && hit < 0; j++)
            if (distance(user[j], centre) <= reach * keyWidth) hit = j
        if (hit < 0) return null
        // The closest point while the finger is still at this key: once it
        // heads off (as far as a quarter key past its closest), stop, or a
        // later visit to the same key ("e-r-e") would be taken for this one.
        let closest = hit
        for (let j = hit + 1; j < user.length; j++) {
            const d = distance(user[j], centre)
            if (d > reach * keyWidth || d > distance(user[closest], centre) + leaveMargin * keyWidth) break
            if (d < distance(user[closest], centre)) closest = j
        }
        out.push(distance(user[closest], centre) / keyWidth)
        from = closest
    }
    return out
}

function score(candidate, user, keys, keyWidth) {
    const near = letterDistances(candidate.base, user, keys, keyWidth)
    if (!near) return null
    const ideal = resample(candidate.base.split("").map(letter => keys[letter]), samples)
    let shape = 0
    for (let i = 0; i < samples; i++) shape += distance(user[i], ideal[i])
    shape /= samples * keyWidth
    const location = near.reduce((sum, d) => sum + d, 0) / near.length
    return shape + location + rarityWeight * Math.log(candidate.rank + 1)
}

// Up to `limit` words for `trace` ([{x, y}]), best first. `keys` maps each
// letter to its key centre, in the trace's coordinates.
function recognize(trace, keys, keyWidth, index, limit) {
    if (trace.length < 2) return []
    const user = resample(trace, samples)
    const starts = lettersNear(trace[0], keys)
    const ends = lettersNear(trace[trace.length - 1], keys)
    const scored = []
    for (const s of starts) {
        for (const e of ends) {
            for (const candidate of index[s + e] || []) {
                const value = score(candidate, user, keys, keyWidth)
                if (value !== null) scored.push({ word: candidate.word, value: value })
            }
        }
    }
    scored.sort((a, b) => a.value - b.value)
    const words = []
    for (const s of scored) {
        if (words.indexOf(s.word) < 0) words.push(s.word)
        if (words.length === limit) break
    }
    return words
}

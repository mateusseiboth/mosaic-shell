import QtQuick
import QtTest
import Mosaic.Keyboard

// Word Flow: the finger's trace across the letters becomes a word.
TestCase {
    name: "WordFlow"

    // The phone's letter rows: ten keys, then nine half a key in, then
    // seven after the shift key (one and a half keys).
    readonly property real kw: 43.2
    readonly property real kh: 64
    readonly property var keys: {
        const rows = [["qwertyuiop", 0], ["asdfghjkl", 0.5], ["zxcvbnm", 1.5]]
        const out = {}
        rows.forEach(([letters, offset], row) => {
            for (let i = 0; i < letters.length; i++)
                out[letters[i]] = { x: (offset + i + 0.5) * kw, y: (row + 0.5) * kh }
        })
        return out
    }

    property var ptIndex: null
    property var enIndex: null

    function readWords(file) {
        const x = new XMLHttpRequest()
        x.open("GET", Qt.resolvedUrl("../../qml/keyboard/Mosaic/Keyboard/words/" + file), false)
        x.send()
        return x.responseText.split("\n").filter(w => w.length > 0)
    }

    function initTestCase() {
        ptIndex = WordFlow.buildIndex(readWords("pt_BR.txt"))
        enIndex = WordFlow.buildIndex(readWords("en_US.txt"))
    }

    // A wobbly finger through the keys of `word`, a point every 6 px.
    function traceOf(word, wobble) {
        const centres = WordFlow.fold(word).split("").map(c => keys[c])
        const out = []
        let n = 0
        for (let i = 0; i < centres.length; i++) {
            const a = centres[i], b = centres[Math.min(i + 1, centres.length - 1)]
            const steps = Math.max(1, Math.round(Math.hypot(b.x - a.x, b.y - a.y) / 6))
            for (let s = 0; s < steps; s++, n++) {
                const t = s / steps
                const jitter = wobble * kw * Math.sin(n * 0.7)
                out.push({ x: a.x + (b.x - a.x) * t + jitter, y: a.y + (b.y - a.y) * t + jitter * 0.6 })
            }
        }
        const last = centres[centres.length - 1]
        out.push({ x: last.x, y: last.y })
        return out
    }

    function best(word, index, wobble) {
        return WordFlow.recognize(traceOf(word, wobble === undefined ? 0.2 : wobble), keys, kw, index, 5)
    }

    function test_fold_drops_accents() {
        compare(WordFlow.fold("Ação"), "acao")
        compare(WordFlow.fold("você"), "voce")
        compare(WordFlow.fold("pão"), "pao")
    }

    function test_a_short_move_is_a_tap() {
        verify(!WordFlow.isSwipe([{ x: 10, y: 10 }, { x: 20, y: 14 }], kw))
        verify(WordFlow.isSwipe([{ x: 10, y: 10 }, { x: 70, y: 14 }], kw))
    }

    function test_common_portuguese_words_come_first_data() {
        return ["casa", "você", "obrigado", "hoje", "amanhã", "trabalho", "quero", "coração",
                "não", "tudo", "bem", "onde", "porque", "agora", "depois", "gente", "dinheiro"]
            .map(w => ({ tag: w, word: w }))
    }
    function test_common_portuguese_words_come_first(data) {
        compare(best(data.word, ptIndex)[0], data.word)
    }

    function test_english_words_data() {
        return ["hello", "thanks", "world", "people", "where", "tomorrow", "because"].map(w => ({ tag: w, word: w }))
    }
    function test_english_words(data) {
        compare(best(data.word, enIndex)[0], data.word)
    }

    // "e-r-e": the trace comes back to a key it just left.
    function test_long_words_that_come_back_to_a_key_data() {
        return ["interessante", "assassinato", "conseguir", "verdade", "acredite"].map(w => ({ tag: w, word: w }))
    }
    function test_long_words_that_come_back_to_a_key(data) {
        compare(best(data.word, ptIndex)[0], data.word)
    }

    function test_rude_words_only_come_last() {
        const words = readWords("pt_BR.txt")
        verify(words.indexOf("porra") > 29000, words.indexOf("porra"))
        compare(best("pra", ptIndex)[0], "pra")
    }

    function test_doubled_letters_share_the_trace() {
        const words = best("carro", ptIndex)
        verify(words.slice(0, 3).indexOf("carro") >= 0, JSON.stringify(words))
    }

    function test_alternatives_follow_the_best() {
        const words = best("casa", ptIndex)
        verify(words.length > 1)
        verify(words.length <= 5)
        compare(new Set(words).size, words.length)
    }

    function test_a_clean_trace_still_works_without_wobble() {
        compare(best("obrigado", ptIndex, 0)[0], "obrigado")
    }

    function test_nothing_when_no_word_fits() {
        const scribble = [{ x: 5, y: 5 }, { x: 400, y: 5 }, { x: 5, y: 180 }, { x: 400, y: 180 }]
        compare(WordFlow.recognize(scribble, keys, kw, WordFlow.buildIndex(["casa"]), 5), [])
    }
}

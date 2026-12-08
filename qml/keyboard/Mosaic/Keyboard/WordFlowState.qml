pragma Singleton
import QtQuick
import QtQuick.VirtualKeyboard
import "wordflow.js" as WordFlow

// Word Flow's state, shared by every letter key: the word list of the
// keyboard language, the last traced word and its alternatives.
QtObject {
    id: flow

    // Off in Configurações > Teclado ("Deslizar para digitar").
    property bool enabled: true
    // Words offered besides the one typed, best first.
    property var alternatives: []
    // The word the last trace typed, as typed (case included).
    property string lastWord: ""

    // Locale -> word index; a locale without a list gets null.
    property var indexes: ({})
    readonly property string locale: InputContext.locale
    readonly property bool available: enabled && !!indexes[locale]

    // Typing our own keys must not dismiss the alternatives.
    property bool typing: false

    function wordsUrl(locale) {
        return Qt.resolvedUrl("words/" + locale + ".txt")
    }

    // Reads the list of `locale` once (synchronously, a few hundred kB).
    function prepare(locale) {
        if (locale in indexes) return
        const x = new XMLHttpRequest()
        let words = []
        try {
            x.open("GET", wordsUrl(locale), false)
            x.send()
            words = (x.responseText || "").split("\n").filter(w => w.length > 0)
        } catch (e) {
            words = []
        }
        const next = Object.assign({}, indexes)
        next[locale] = words.length > 0 ? WordFlow.buildIndex(words) : null
        indexes = next
    }

    function keyCodeOf(letter) {
        const base = WordFlow.fold(letter)
        return /^[a-z]$/.test(base) ? Qt.Key_A + base.charCodeAt(0) - 97 : 0
    }

    function click(qtKey, text) {
        typing = true
        InputContext.inputEngine.virtualKeyClick(qtKey, text, 0)
        typing = false
    }

    // Types `word` a letter at a time, so word suggestions see it as typed;
    // the first letter follows the shift key (or caps lock, all of them).
    function typeWord(word) {
        const caps = InputContext.capsLockActive
        const first = InputContext.uppercase
        let typed = ""
        for (let i = 0; i < word.length; i++) {
            const upper = caps || (i === 0 && first)
            const text = upper ? word[i].toUpperCase() : word[i]
            click(keyCodeOf(word[i]), text)
            typed += text
        }
        return typed
    }

    // A space before a traced word that follows other text, as on the phone.
    function needsSpace() {
        if (InputContext.preeditText.length > 0) return true
        const before = InputContext.surroundingText.slice(0, InputContext.cursorPosition)
        return before.length > 0 && " \n\t(\"'".indexOf(before[before.length - 1]) < 0
    }

    // `trace` and `keys` (letter -> key centre) in the same coordinates.
    function finish(trace, keys, keyWidth) {
        const index = indexes[locale]
        if (!index) return
        const words = WordFlow.recognize(trace, keys, keyWidth, index, 5)
        if (words.length === 0) return
        if (needsSpace()) click(Qt.Key_Space, " ")
        lastWord = typeWord(words[0])
        alternatives = words.slice(1)
    }

    // Swaps the last traced word for `word`, keeping its capital letter.
    function choose(word) {
        for (let i = 0; i < lastWord.length; i++) click(Qt.Key_Backspace, "")
        const capital = lastWord.length > 0 && lastWord[0] !== lastWord[0].toLowerCase()
        const all = lastWord.length > 1 && lastWord === lastWord.toUpperCase()
        const text = all ? word.toUpperCase() : capital ? word[0].toUpperCase() + word.slice(1) : word
        const others = [lastWord.toLowerCase()].concat(alternatives.filter(w => w !== word))
        typing = true
        for (const letter of text) InputContext.inputEngine.virtualKeyClick(keyCodeOf(letter), letter, 0)
        typing = false
        lastWord = text
        alternatives = others
    }

    // The strip and the trail, made once per keyboard by its first letter key.
    property Item bar: null
    property Item trail: null
    property Component barComponent: Component { WordFlowBar {} }
    property Component trailComponent: Component { WordFlowTrail {} }

    function attach(keyboard, area) {
        if (!keyboard || !area) return
        if (!bar || bar.parent !== keyboard)
            bar = barComponent.createObject(keyboard, { keyboard: keyboard })
        // Over the keys (the touch area lies under them), on the touch
        // area's rectangle so the trace's points need no mapping.
        if (!trail || trail.parent !== keyboard)
            trail = trailComponent.createObject(keyboard)
        touchArea = area
    }
    property Item touchArea: null

    function drawTrail(points) {
        if (!trail || !touchArea) return
        const origin = touchArea.mapToItem(trail.parent, 0, 0)
        trail.x = origin.x
        trail.y = origin.y
        trail.width = touchArea.width
        trail.height = touchArea.height
        if (bar && bar.style) trail.color = bar.style.accentColor
        trail.show(points.slice())
    }

    function endTrail() {
        if (trail) trail.hide()
    }

    function dismiss() {
        alternatives = []
        lastWord = ""
    }

    // Any key the user types ends the chance to swap the word.
    property Connections keys: Connections {
        target: InputContext.inputEngine
        function onVirtualKeyClicked() { if (!flow.typing) flow.dismiss() }
    }
}

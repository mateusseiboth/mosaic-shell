import QtQuick
import QtMultimedia
import QtQuick.VirtualKeyboard

// The key click (Configurações > Teclado > Sons das teclas). Played here for
// every key the keyboard sends, not through the style: Qt Virtual Keyboard
// only has key sounds when it was built with Qt Multimedia.
Item {
    // Clicks played so far (tests).
    property int played: 0

    SoundEffect {
        id: click
        source: Qt.resolvedUrl("key.wav")
        volume: 0.5
    }
    Connections {
        target: InputContext.inputEngine
        enabled: KeyboardPrefs.sound
        function onVirtualKeyClicked() {
            click.play()
            played++
        }
    }
}

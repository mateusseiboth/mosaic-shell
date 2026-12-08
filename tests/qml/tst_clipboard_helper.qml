import QtQuick
import QtTest
import "../../qml"

// wl-copy / wl-paste windows are never shown as apps.
TestCase {
    name: "ClipboardHelper"

    ClipboardHelper { id: helper }

    function test_recognises_wl_clipboard() {
        verify(helper.isHelper("io.github.bugaevc.wl-clipboard", ""))
        verify(helper.isHelper("", "wl-clipboard"))
    }

    function test_apps_are_not_helpers() {
        verify(!helper.isHelper("org.mosaic.Notes", "Notas"))
        verify(!helper.isHelper("", ""))
        verify(!helper.isHelper("waydroid.com.whatsapp", "WhatsApp"))
    }
}

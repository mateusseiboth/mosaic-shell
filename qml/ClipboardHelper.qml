import QtQuick
import QtWayland.Compositor

// wl-copy and wl-paste (used by Waydroid's clipboard sync and scripts) need
// keyboard focus for an instant to reach the clipboard when the compositor
// has no data-control protocol: they open a 1x1 transparent window. Such a
// window never becomes an app here; it gets the focus out of sight and the
// app on screen gets it back as soon as the helper is done.
Item {
    id: helpers
    width: 1
    height: 1
    opacity: 0

    // Called to give the keyboard back to the app on screen.
    property var refocus: function() {}

    function isHelper(appId, title) {
        return appId === "io.github.bugaevc.wl-clipboard" || title === "wl-clipboard"
    }

    property Component itemComponent: Component {
        ShellSurfaceItem {
            width: 1
            height: 1
            autoCreatePopupItems: false
        }
    }

    function take(xdgSurface) {
        const item = itemComponent.createObject(helpers, { shellSurface: xdgSurface })
        item.takeFocus()
        xdgSurface.surface.surfaceDestroyed.connect(() => {
            item.destroy()
            helpers.refocus()
        })
    }
}

#!/bin/sh
# QML tests (keyboard gestures and the space bar). The keyboard only types
# on a platform with an input context, so they run under Xvfb (xcb); the
# offscreen platform has none.
cd "$(dirname "$0")/.." || exit 1
export QT_IM_MODULE=qtvirtualkeyboard
# Wins over QT_IM_MODULE since Qt 6.7; a desktop session sets it to ibus.
export QT_IM_MODULES=qtvirtualkeyboard
export QT_VIRTUALKEYBOARD_STYLE=mosaic
export QT_VIRTUALKEYBOARD_LAYOUT_PATH="$PWD/qml/keyboard/layouts"
export QT_QPA_PLATFORM=xcb
# The Word Flow tests read the word lists from disk.
export QML_XHR_ALLOW_FILE_READ=1
exec xvfb-run -a -s "-screen 0 1080x1920x24" \
    qmltestrunner -import qml/keyboard -import ../mosaic-controls/qml -input tests/qml "$@"

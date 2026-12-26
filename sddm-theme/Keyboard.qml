// SPDX-License-Identifier: MIT
// Optional integration. On Wayland KWin supplies the on-screen keyboard.
// On X11 a single inline InputPanel prevents Qt from opening a floating
// desktop keyboard every time the password field gains focus.
import QtQuick
import org.kde.plasma.workspace.keyboardlayout as Layout
import org.kde.plasma.private.keyboardindicator as Indicator

Item {
    id: helper
    readonly property bool wayland: Qt.platform.pluginName.includes("wayland")
    readonly property bool available: wayland ? Layout.KWinVirtualKeyboard.available : touch.status === Loader.Ready
    readonly property bool capsLocked: caps.locked
    Indicator.KeyState { id: caps; key: Qt.Key_CapsLock }

    property bool requested: false
    implicitHeight: touch.height
    Loader {
        id: touch
        anchors.horizontalCenter: parent.horizontalCenter
        width: Math.min(helper.width, helper.Window.height * 1.6)
        visible: helper.requested && Qt.inputMethod.visible
        sourceComponent: {
            if (helper.wayland) return null
            return Qt.createComponent("QtQuick.VirtualKeyboard", "InputPanel", Component.PreferSynchronous, helper)
        }
        onLoaded: item.active = Qt.binding(() => touch.visible)
    }
    Connections {
        target: Qt.inputMethod
        function onVisibleChanged() {
            if (!Qt.inputMethod.visible) helper.requested = false
        }
    }

    function toggle() {
        if (wayland) {
            if (Layout.KWinVirtualKeyboard.visible)
                Layout.KWinVirtualKeyboard.active = false
            else
                Layout.KWinVirtualKeyboard.forceActivate()
        } else {
            requested = !requested
            if (requested) Qt.inputMethod.show()
            else Qt.inputMethod.hide()
        }
    }
}

// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Effects

// Sample only the wallpaper under the control. The input and text are siblings,
// so neither the password nor another widget is ever routed into a texture.
Item {
    id: plate
    property Item backdrop
    property real radius: height / 2
    property bool focused: false
    property bool dark: false
    // Never bind a detached source: Qt could associate it with the wrong window.
    // Popups may also have their own window. Keep the translucent fill in that case.
    readonly property bool useBlur: visible && !!plate.Window.window
                                    && GraphicsInfo.api !== GraphicsInfo.Software
                                    && GraphicsInfo.api !== GraphicsInfo.Unknown
                                    && !!backdrop && backdrop.Window.window === plate.Window.window
                                    && backdrop.visible && backdrop.width > 0 && backdrop.height > 0
    Loader {
        active: plate.useBlur
        anchors.fill: parent
        sourceComponent: Component {
            Item {
                ShaderEffectSource {
                    id: sample
                    sourceItem: plate.useBlur ? plate.backdrop : null
                    visible: false
                    anchors.fill: parent
                    sourceRect: {
                        if (!sourceItem) return Qt.rect(0, 0, 0, 0)
                        const pos = plate.mapToItem(sourceItem, 0, 0)
                        return Qt.rect(pos.x, pos.y, plate.width, plate.height)
                    }
                    live: true
                }
                Rectangle {
                    id: mask
                    anchors.fill: parent
                    radius: plate.radius
                    visible: false
                    layer.enabled: true
                }
                MultiEffect {
                    anchors.fill: parent
                    source: sample
                    autoPaddingEnabled: false
                    blurEnabled: true; blurMax: 32; blur: 1
                    saturation: 0.22
                    maskEnabled: true; maskSource: mask
                }
            }
        }
    }
    Rectangle {
        anchors.fill: parent; radius: plate.radius
        color: plate.dark ? "#a315171a" : "#50222629"
    }
    Rectangle {
        anchors.fill: parent; radius: plate.radius
        gradient: Gradient {
            GradientStop { position: 0; color: plate.dark ? "#22ffffff" : "#5cffffff" }
            GradientStop { position: 1; color: plate.dark ? "#0cffffff" : "#44ffffff" }
        }
        border.color: plate.focused ? "#71ffffff" : "#41ffffff"
        border.width: 1
    }
}

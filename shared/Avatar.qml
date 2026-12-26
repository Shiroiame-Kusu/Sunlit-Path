// SPDX-License-Identifier: MIT
import QtQuick

Item {
    id: avatar
    property url source
    property string account
    property string family
    // A circular crop is needed even on the Qt software renderer (no shaders).
    Rectangle {
        anchors.fill: parent
        radius: width / 2
        gradient: Gradient {
            GradientStop { position: 0; color: "#9cbaca" }
            GradientStop { position: 1; color: "#45586f" }
        }
        Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            color: "#ffffff"
            font.family: avatar.family
            font.weight: Font.Medium
            font.pixelSize: Math.round(parent.width * 0.45)
            text: {
                const parts = avatar.account.trim().split(/\s+/)
                const first = Array.from(parts[0])[0] || ""
                const last = parts.length > 1 ? Array.from(parts[parts.length - 1])[0] : ""
                return (first + last).toUpperCase()
            }
        }
        Glyph {
            visible: !avatar.account
            anchors.centerIn: parent
            width: parent.width * 0.5; height: width; name: "switch"
        }
    }
    Canvas {
        id: face
        anchors.fill: parent
        property url current
        function reload() {
            if (current.toString()) unloadImage(current)
            current = avatar.source
            if (current.toString()) loadImage(current)
            requestPaint()
        }
        Component.onCompleted: reload()
        Connections {
            target: avatar
            function onSourceChanged() { face.reload() }
        }
        onImageLoaded: requestPaint()
        onPaint: {
            const c = getContext("2d")
            c.reset()
            c.clearRect(0, 0, width, height)
            if (!current.toString() || !isImageLoaded(current)) return
            c.save()
            c.beginPath()
            c.arc(width/2, height/2, width/2, 0, Math.PI*2)
            c.clip()
            c.drawImage(current, 0, 0, width, height)
            c.restore()
        }
    }
    Rectangle {
        anchors.fill: parent; radius: width / 2
        color: "transparent"; border.color: "#66ffffff"; border.width: 1
    }
}

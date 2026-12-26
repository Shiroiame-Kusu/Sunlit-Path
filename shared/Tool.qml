// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.AbstractButton {
    id: control
    property string glyph
    property string hint
    property bool highlighted: false
    property bool emphasize: false
    property real symbolSize: 17
    Accessible.name: hint || text
    hoverEnabled: true
    focusPolicy: Qt.TabFocus
    implicitHeight: 29
    implicitWidth: Math.max(30, body.implicitWidth + 16)
    padding: 0
    background: Rectangle {
        radius: 8
        color: control.down || control.highlighted ? "#46ffffff"
             : control.hovered || control.visualFocus ? "#28ffffff" : "transparent"
        border.color: control.visualFocus ? "#d0ffffff" : "transparent"
        Behavior on color { ColorAnimation { duration: 100 } }
    }
    contentItem: Item {
        Row {
            id: body
            spacing: 5
            anchors.centerIn: parent
            Glyph {
                visible: !!control.glyph
                name: control.glyph
                width: control.symbolSize; height: width
                color: "#faffffff"
                weight: control.emphasize ? 2.25 : 1.9
                anchors.verticalCenter: parent.verticalCenter
            }
            Text {
                visible: !!control.text
                text: control.text
                textFormat: Text.PlainText
                font: control.font
                color: "white"
                style: Text.Raised; styleColor: "#44000000"
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }
    Basic.ToolTip.visible: hovered && hint !== "" && !text && !down
    Basic.ToolTip.delay: 700
    Basic.ToolTip.text: hint
}

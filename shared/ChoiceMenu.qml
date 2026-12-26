// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Controls.Basic as Basic

Basic.Popup {
    id: menu
    property var choices: []
    property int selected: -1
    property string family
    property Item backdrop
    signal picked(int index)
    property real unit: 1
    function pt(points) { return Math.round(points * unit) }
    padding: pt(6)
    focus: true
    modal: true
    dim: false
    width: Math.min(pt(260), Math.max(pt(184), parent.width - 32))
    height: Math.min(list.contentHeight + padding * 2, Math.max(pt(60), parent.height - pt(80)))
    closePolicy: Basic.Popup.CloseOnEscape | Basic.Popup.CloseOnPressOutside
    background: Glass {
        radius: menu.pt(14)
        dark: true
        backdrop: menu.backdrop
    }
    contentItem: ListView {
        id: list
        clip: true
        boundsBehavior: Flickable.StopAtBounds
        model: menu.choices
        implicitHeight: contentHeight
        focus: true
        keyNavigationWraps: true
        Basic.ScrollBar.vertical: Basic.ScrollBar {}
        Keys.onReturnPressed: menu.take(currentIndex)
        Keys.onEnterPressed: menu.take(currentIndex)
        Keys.onSpacePressed: menu.take(currentIndex)
        delegate: Basic.ItemDelegate {
            id: row
            required property var modelData
            required property int index
            width: list.width; height: menu.pt(34)
            padding: menu.pt(6)
            hoverEnabled: true
            Accessible.name: modelData.label
            onHoveredChanged: if (hovered) list.currentIndex = index
            onClicked: menu.take(index)
            background: Rectangle {
                radius: menu.pt(8)
                color: row.ListView.isCurrentItem ? "#397ede" : "transparent"
            }
            contentItem: Item {
                Glyph {
                    anchors.left: parent.left; anchors.leftMargin: 1
                    anchors.verticalCenter: parent.verticalCenter
                    name: row.modelData.index === menu.selected ? "check" : (row.modelData.symbol || "")
                    width: menu.pt(16); height: width
                }
                Text {
                    anchors.fill: parent; anchors.leftMargin: menu.pt(25); anchors.rightMargin: menu.pt(6)
                    text: row.modelData.label
                    textFormat: Text.PlainText
                    font.family: menu.family; font.pixelSize: menu.pt(13); font.weight: Font.Medium
                    color: "white"; elide: Text.ElideRight
                    verticalAlignment: Text.AlignVCenter
                }
            }
        }
    }
    onOpened: {
        list.currentIndex = Math.max(0, choices.findIndex(c => c.index === selected))
        list.forceActiveFocus()
    }
    function take(index) {
        const item = choices[index]
        if (!item) return
        close()
        picked(item.index)
    }
}

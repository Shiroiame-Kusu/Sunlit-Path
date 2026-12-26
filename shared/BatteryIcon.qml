// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Shapes

// Keep the symbol inside the cell, independent of the system font and its baseline.
Item {
    id: cell
    required property int level
    required property bool plugged
    required property bool charging
    implicitWidth: 27
    implicitHeight: 13

    Rectangle {
        width: 24; height: 13; radius: 3.5
        color: "#20000000"
        border.width: 1; border.color: "#ceffffff"
        Rectangle {
            x: 2; y: 2; height: 9; radius: 1.6
            width: Math.max(0, Math.min(100, cell.level)) / 5
            color: cell.level < 15 && !cell.plugged && !cell.charging ? "#ff6359" : "white"
        }
    }
    Rectangle {
        x: 25; y: 4; width: 2; height: 5; radius: 1
        color: "#dcffffff"
    }
    Shape {
        id: mark
        preferredRendererType: Shape.CurveRenderer
        x: 2; y: 1; width: 20; height: 11
        visible: cell.plugged || cell.charging
        readonly property string outline: cell.charging
            ? "M11.8 1.1 L6.2 6.15 H9.55 L8.2 9.9 L13.8 4.85 H10.45 Z"
            : "M7.7 1.5 H9.2 V4 H10.8 V1.5 H12.3 V4 H13.4 V5.1 Q13.4 7.7 10.8 8 V9.6 H9.2 V8 Q6.6 7.7 6.6 5.1 V4 H7.7 Z"
        // Draw the outline behind the mark so narrow strokes keep their weight.
        ShapePath {
            fillColor: "transparent"
            strokeColor: cell.level < 70 ? "white" : "transparent"
            strokeWidth: 1.45
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: mark.outline }
        }
        ShapePath {
            fillColor: "#18191b"
            strokeColor: "transparent"
            PathSvg { path: mark.outline }
        }
    }
}

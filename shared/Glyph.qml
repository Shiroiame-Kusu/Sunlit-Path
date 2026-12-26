// SPDX-License-Identifier: MIT
import QtQuick
import QtQuick.Shapes

Item {
    id: glyph
    property string name
    property color color: "white"
    property real weight: 1.8
    implicitWidth: 20
    implicitHeight: 20
    // Optical 24 x 24 coordinates. No dependency on the greeter's icon theme.
    readonly property string path: {
        switch (name) {
        case "power": return "M12 2V11 M6.5 5.8A9 9 0 1 0 17.5 5.8"
        case "sleep": return "M20.9 14.5A9.3 9.3 0 0 1 9.5 3.1 A9.2 9.2 0 1 0 20.9 14.5Z"
        case "hibernate": return "M4 8H12L4 18H12 M14 4H20L14 11H20"
        case "restart": return "M4 9A8.5 8.5 0 1 1 4 15 M4 3V9H10"
        case "switch": return "M3 12A3.6 3.6 0 1 1 10.2 12A3.6 3.6 0 1 1 3 12 M1.5 21C1.5 15 11.8 15 11.8 21 M14 21C14 15 23 15 23 21 M14.5 12A3.5 3.5 0 1 1 21.5 12A3.5 3.5 0 1 1 14.5 12 M8 5H16L13 2"
        case "session": return "M4 4H20Q22 4 22 6V16Q22 18 20 18H4Q2 18 2 16V6Q2 4 4 4Z M12 18V21M8 21H16"
        case "wifi": return "M2 8Q12 -0.4 22 8 M5.4 11.8Q12 6.1 18.6 11.8 M8.7 15.5Q12 12.5 15.3 15.5 M11.8 19H12.2"
        case "offline": return "M2 8Q12 0 22 8 M6 12Q12 7 17 11 M11.8 19H12.2 M16 15L21 20 M16 20L21 15"
        case "ethernet": return "M5 3H19Q21 3 21 5V15H16V19H8V15H3V5Q3 3 5 3Z M7 7V10 M10.3 7V10 M13.7 7V10 M17 7V10"
        case "arrow": return "M5 12H18.6 M13 6L19 12L13 18"
        case "check": return "M4 12L10 18L20 6"
        case "down": return "M5 9L12 16L19 9"
        case "caps": return "M3 13L12 3L21 13H16V16H8V13Z M8 20H16"
        case "keyboard": return "M3 5H21Q23 5 23 7V17Q23 19 21 19H3Q1 19 1 17V7Q1 5 3 5Z M5 9H5.1M9.6 9H9.7M14.4 9H14.5M19 9H19.1M5 12H5.1M9.6 12H9.7M14.4 12H14.5M19 12H19.1M8 15.5H16"
        case "smartcard": return "M4 5H20Q22 5 22 7V17Q22 19 20 19H4Q2 19 2 17V7Q2 5 4 5Z M2 9H22M6 14H10"
        case "face": return "M3 8V5Q3 3 5 3H8 M16 3H19Q21 3 21 5V8 M3 16V19Q3 21 5 21H8 M16 21H19Q21 21 21 19V16 M8 8V10M16 8V10M8 15Q12 19 16 15"
        case "fingerprint": return "M3 10Q4 2 12 2T21 11 M5 18C8 14 3 6 12 6C19 6 18 11 19 17M8 21C12 16 8 10 12 10C16 10 13 16 16 20M12 21L12.4 19"
        case "key": return "M11 14.5A6.5 6.5 0 1 0 9.5 13L3 19V22H7L9 20V18H11V14.5Z M16 7H16.5"
        case "password": return "M5 10H19V21H5Z M8 10V7A4 4 0 0 1 16 7V10M12 14V17"
        default: return ""
        }
    }
    Shape {
        preferredRendererType: Shape.CurveRenderer
        width: 24; height: 24
        transformOrigin: Item.TopLeft
        scale: Math.min(glyph.width, glyph.height) / 24
        ShapePath {
            strokeWidth: glyph.weight
            strokeColor: glyph.color
            fillColor: "transparent"
            capStyle: ShapePath.RoundCap
            joinStyle: ShapePath.RoundJoin
            PathSvg { path: glyph.path }
        }
    }
}

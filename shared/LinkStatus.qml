// SPDX-License-Identifier: MIT
import QtQuick
import QtNetwork

Item {
    readonly property string symbol: {
        if (NetworkInformation.reachability === NetworkInformation.Reachability.Disconnected) return "offline"
        if (NetworkInformation.transportMedium === NetworkInformation.TransportMedium.WiFi) return "wifi"
        if (NetworkInformation.transportMedium === NetworkInformation.TransportMedium.Ethernet) return "ethernet"
        return ""
    }
}

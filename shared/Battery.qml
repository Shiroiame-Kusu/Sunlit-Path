// SPDX-License-Identifier: MIT
import QtQuick
import org.kde.plasma.private.battery as Power

Item {
    readonly property int level: battery.hasInternalBatteries && battery.hasCumulative ? battery.percent : -1
    readonly property bool ac: battery.pluggedIn
    readonly property bool charging: battery.state === Power.BatteryControlModel.Charging
    Power.BatteryControlModel { id: battery }
}

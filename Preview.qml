// SPDX-License-Identifier: MIT
// Offline preview. No real login, unlock, power or session calls.
import QtQuick
import QtQuick.Window
import "shared" as Sunlit

Window {
    id: host
    visible: true
    width: 1440
    height: 900
    color: "#14181b"
    title: "Sunlit Path — Preview (demo)"
    function option(name, fallback) {
        const i = Qt.application.arguments.indexOf("--" + name)
        return i >= 0 ? Qt.application.arguments[i + 1] : fallback
    }
    readonly property bool login: Qt.application.arguments.includes("--login")
    property bool waiting: false
    property string notice: ""
    property int selection: 0
    property int session: 0
    property string keyboard: "ABC"
    property int method: 0
    property var people: [{index:0, label:"Mia Chen"}, {index:1, label:"Alex Rivera"}, {index:-1, label:"Other…"}]
    Timer {
        id: delay
        interval: 950
        onTriggered: { host.waiting = false; host.notice = ""; scene.focusPassword() }
    }
    function simulate(label) { notice = label; delay.restart() }
    Sunlit.Screen {
        id: scene
        anchors.fill: parent
        // Use the normal background loader for an offline preview of either host.
        lockMode: !host.login
        wallpaperSource: host.option("wallpaper", Qt.resolvedUrl("shared/Redwoods.png"))
        userName: host.selection === -1 ? "" : host.people[host.selection].label
        avatarSource: host.option("avatar", "")
        batteryPercent: 86
        charging: false
        layoutName: host.keyboard
        users: host.login ? host.people : []
        sessions: host.login ? [{index:0,label:"Plasma (Wayland)"},{index:1,label:"Plasma (X11)"}] : []
        methods: Qt.application.arguments.includes("--methods") ? [{index:0,label:"Password",icon:"password"},{index:1,label:"Security Key",icon:"key"}] : []
        methodIndex: host.method
        userIndex: host.selection
        manualUser: userIndex === -1
        sessionIndex: host.session
        canSleep: true; canShutdown: host.login; canRestart: host.login; canSwitchUser: !host.login
        busy: host.waiting
        message: host.notice
        capsLocked: Qt.application.arguments.includes("--caps")
        onLayoutRequested: host.keyboard = host.keyboard === "ABC" ? "拼音" : "ABC"
        onSessionSelected: index => host.session = index
        onUserSelected: index => { clearPassword(); usernameField.clear(); host.selection = index }
        onMethodSelected: index => {
            clearPassword()
            host.method = index
            host.notice = index ? "Preview · Press your security key" : ""
        }
        passwordVisible: host.method === 0
        onEscapeRequested: { clearPassword(); host.notice = "" }
        onSleepRequested: host.simulate("Preview · Sleep")
        onRestartRequested: host.simulate("Preview · Restart")
        onShutdownRequested: host.simulate("Preview · Shut Down")
        onSwitchUserRequested: host.simulate("Preview · Switch User")
        onSubmitted: value => {
            if (value === "demo") { clearPassword(); host.close(); return }
            clearPassword()
            shake()
            host.waiting = true
            host.simulate("Preview · Try “demo”")
        }
    }
}

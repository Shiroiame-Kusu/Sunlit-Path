// SPDX-License-Identifier: MIT
pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import "Sunlit" as Sunlit

// SDDM 0.21 gives each output a separate view, sized and positioned by the
// greeter. Keep inputs in their owning view, never in a shared user model.
Item {
    id: root
    width: 1600
    height: 900

    readonly property bool chinese: Qt.locale().name.startsWith("zh")
    readonly property bool activeView: Window.window?.active ?? false
    property bool pending: false
    property bool keyPending: false
    property string notice: ""
    property int selectedUser: -1
    property int selectedSession: -1
    property var accounts: []
    property var desktops: []

    readonly property var account: selectedUser >= 0 ? accounts[selectedUser] : null
    readonly property string loginName: panel.manualUser ? panel.usernameField.text.trim() : account?.login ?? ""
    readonly property bool keyEnabled: panel.allowEmpty && loginName.length > 0
                                       && loginName === String(config.securityKeyUser ?? "")
    readonly property string touchCue: "Press the button on your security key."

    function flag(value, fallback) {
        if (value === undefined || value === null || value === "") return fallback
        return ["true", "yes", "1", "on"].includes(String(value).trim().toLowerCase())
    }

    // The login screen must never request remote content. KDE's background
    // chooser writes either a path or a filename relative to this directory.
    function localImage(value) {
        const path = String(value || "")
        if (!path || path.startsWith("//")) return ""
        if (path.startsWith("file:///")) return path
        if (/^[a-z]+:/i.test(path)) return ""
        const encoded = path.split("/").map(encodeURIComponent).join("/")
        return path.startsWith("/") ? "file://" + encoded : Qt.resolvedUrl(encoded)
    }

    Instantiator {
        id: accountRows
        model: userModel
        delegate: QtObject {
            required property string name
            required property string realName
            required property string icon
        }
        onObjectAdded: Qt.callLater(root.loadAccounts)
        onObjectRemoved: Qt.callLater(root.loadAccounts)
    }

    Instantiator {
        id: sessionRows
        model: sessionModel
        delegate: QtObject {
            required property string name
            required property string file
        }
        onObjectAdded: Qt.callLater(root.loadSessions)
        onObjectRemoved: Qt.callLater(root.loadSessions)
    }

    function loadAccounts() {
        const rows = []
        const preferred = account?.login || userModel.lastUser
        let current = -1
        // Respect SDDM's incomplete model on systems with many users.
        if (userModel.containsAllUsers !== false) {
            for (let i = 0; i < accountRows.count; ++i) {
                const user = accountRows.objectAt(i)
                if (!user || !user.name) continue
                const index = rows.length
                if (user.name === preferred) current = index
                const fallback = user.icon.endsWith("/faces/.face.icon")
                rows.push({
                    index, login: user.name, label: user.realName || user.name,
                    icon: fallback ? "" : localImage(user.icon)
                })
            }
        }
        if (current < 0 && rows.length > 0)
            current = userModel.lastIndex >= 0 && userModel.lastIndex < rows.length ? userModel.lastIndex : 0
        if (rows.length > 0)
            rows.push({index: -1, label: chinese ? "其他用户…" : "Other…", icon: ""})
        if (account?.login !== rows[current]?.login) panel.clearPassword()
        accounts = rows
        selectedUser = current
        if (current < 0 && !panel.usernameField.text)
            panel.usernameField.text = userModel.lastUser || ""
    }

    function loadSessions() {
        const previous = desktops[selectedSession]?.file
        const rows = []
        let current = -1
        for (let i = 0; i < sessionRows.count; ++i) {
            const session = sessionRows.objectAt(i)
            if (!session) return
            rows.push({index: i, label: session.name, file: session.file})
            if (session.file === previous) current = i
        }
        desktops = rows
        if (current < 0 && rows.length > 0)
            current = sessionModel.lastIndex >= 0 && sessionModel.lastIndex < rows.length ? sessionModel.lastIndex : 0
        selectedSession = current
    }

    function error(message) {
        keyPending = false
        pending = false
        panel.clearPassword()
        notice = message
        panel.shake()
        panel.focusPassword()
    }

    function login(password) {
        if (pending) return
        const username = loginName
        if (!username) {
            error(chinese ? "请输入用户名" : "Enter your username")
            return
        }
        const session = selectedSession < 0 ? null : sessionRows.objectAt(selectedSession)
        if (!session || session.file !== desktops[selectedSession]?.file) {
            loadSessions()
            error(chinese ? "请检查可用的桌面会话" : "Check the available desktop sessions")
            return
        }

        // An explicit empty submission can initiate a PAM conversation. Only
        // SDDM can authorize it. We never interpret it as successful locally.
        if (!password && !panel.allowEmpty) return
        pending = true
        keyPending = !password && keyEnabled
        notice = keyPending ? (chinese ? "正在检测安全密钥…" : "Checking for your security key…")
                            : password ? "" : (chinese ? "正在等待系统验证…" : "Waiting for authentication…")
        panel.clearPassword()
        sddm.login(username, password, selectedSession)
    }

    Connections {
        target: sddm
        function onLoginFailed() {
            if (root.keyPending)
                root.error(root.chinese ? "请检查安全密钥后重试，或使用密码。" : "Check your key and try again, or use your password.")
            else if (root.pending)
                root.error(root.chinese ? "登录失败，请重试" : "Login failed. Try again.")
        }
        function onInformationMessage(message) {
            if (!root.pending) return
            root.notice = root.keyPending && root.chinese && message.trim() === root.touchCue
                          ? "请按一下安全密钥上的按钮。" : message
        }
        function onLoginSucceeded() {
            panel.clearPassword()
            root.pending = true
            root.notice = ""
        }
        function onSocketDisconnected() {
            if (root.pending)
                root.error(root.chinese ? "登录服务已断开" : "Login service disconnected")
        }
    }

    // SDDM handles one authentication per display. Drop unfinished input on
    // the old output when the user changes screens. Windows never share text.
    onActiveViewChanged: {
        if (!activeView) panel.clearPassword()
    }

    Connections {
        target: panel.passwordField
        function onTextEdited() {
            if (!root.pending) root.notice = ""
        }
    }
    Connections {
        target: panel.usernameField
        function onTextEdited() {
            if (!root.pending) root.notice = ""
        }
    }

    Loader {
        id: keyHelper
        active: Qt.platform.pluginName.includes("wayland") || (Qt.platform.pluginName === "xcb" && primaryScreen)
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        z: 20
        source: "Keyboard.qml"
    }

    Sunlit.Screen {
        id: panel
        anchors.fill: parent
        userName: root.account?.label ?? ""
        avatarSource: root.account?.icon ?? ""
        users: root.accounts
        userIndex: root.selectedUser
        sessions: root.desktops
        sessionIndex: root.selectedSession
        manualUser: root.selectedUser < 0
        wallpaperSource: root.localImage(config.background)
        showClock: root.flag(config.showClock, true)
        allowEmpty: root.flag(config.allowEmptySubmission, true)
        methods: root.keyEnabled ? [
            { index: 0, label: root.chinese ? "密码" : "Password", icon: "password" },
            { index: 1, label: root.chinese ? "安全密钥" : "Security Key", icon: "key" }
        ] : []
        methodIndex: root.keyPending ? 1 : 0
        methodsEnabled: !root.pending
        passwordVisible: !root.keyPending
        busy: root.pending
        message: root.notice
        placeholder: root.chinese ? "输入密码" : "Enter Password"
        capsLocked: keyboard.capsLock || (keyHelper.item?.capsLocked ?? false)
        layoutName: keyboard.layouts.length > 1 ?
            (keyboard.layouts[keyboard.currentLayout]?.shortName || "").toUpperCase() : ""
        canSleep: sddm.canSuspend
        canHibernate: sddm.canHibernate
        canShutdown: sddm.canPowerOff
        canRestart: sddm.canReboot
        canVirtualKeyboard: keyHelper.item?.available ?? false

        onSubmitted: password => root.login(password)
        onMethodSelected: index => {
            if (root.pending || !root.keyEnabled) return
            // Never forward text from the password box on a key request.
            if (index === 1) root.login("")
            else if (index === 0) focusPassword()
        }
        onEscapeRequested: {
            if (root.pending) return
            root.notice = ""
            clearPassword()
            focusPassword()
        }
        onUserSelected: index => {
            if (root.pending || index < -1 || (index >= 0 && !root.accounts[index]?.login)
                    || index === root.selectedUser) return
            clearPassword()
            usernameField.clear()
            root.notice = ""
            root.selectedUser = index
            Qt.callLater(panel.focusPassword)
        }
        onSessionSelected: index => {
            if (root.pending || index < 0 || index >= root.desktops.length) return
            root.selectedSession = index
            root.notice = ""
            focusPassword()
        }
        onLayoutRequested: {
            if (!root.pending && keyboard.layouts.length > 1) {
                keyboard.currentLayout = (keyboard.currentLayout + 1) % keyboard.layouts.length
                focusPassword()
            }
        }
        onVirtualKeyboardRequested: {
            if (root.pending || !canVirtualKeyboard) return
            focusPassword()
            keyHelper.item.toggle()
        }
        onSleepRequested: {
            if (!root.pending && sddm.canSuspend) { clearPassword(); sddm.suspend() }
        }
        onHibernateRequested: {
            if (!root.pending && sddm.canHibernate) { clearPassword(); sddm.hibernate() }
        }
        onRestartRequested: {
            if (!root.pending && sddm.canReboot) { clearPassword(); sddm.reboot() }
        }
        onShutdownRequested: {
            if (!root.pending && sddm.canPowerOff) { clearPassword(); sddm.powerOff() }
        }
    }

    Component.onCompleted: {
        loadAccounts()
        loadSessions()
        Qt.callLater(panel.focusPassword)
    }
}

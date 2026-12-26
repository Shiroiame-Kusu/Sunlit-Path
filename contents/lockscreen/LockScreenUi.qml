// SPDX-License-Identifier: MIT
// Plasma 6.8 shell adapter. Authentication and account selection stay in KScreenLocker.
pragma ComponentBehavior: Bound

import QtQuick
import QtQml.Models
import org.kde.kscreenlocker as Locker
import org.kde.plasma.private.battery as Power
import org.kde.plasma.private.keyboardindicator as Keyboard
import org.kde.plasma.private.sessions as Sessions
import org.kde.plasma.workspace.keyboardlayout as Layouts
import "Sunlit" as Sunlit

Item {
    id: bridge

    // KScreenLocker uses one engine for all screens. Its "wallpaper" context
    // property changes on every output, but each root owns its own background.
    // Wait for the first frame: KDE attaches the wallpaper after setSource().
    readonly property Item localWallpaper: {
        const window = bridge.Window.window
        const shell = bridge.parent
        if (!window || !shell?.viewVisible) return null
        for (const item of shell.children) {
            if (item.z === -1000 && item.Window.window === window) return item
        }
        return null
    }

    // All monitor views share KScreenLocker's authenticator and PasswordSync.
    // Keep a single prompt response in flight; never infer success from UI state.
    readonly property var pam: authenticator
    readonly property bool activeView: Window.window && Window.window.active
    readonly property bool chinese: Qt.locale().name.startsWith("zh")
    readonly property var flow: Sunlit.LockConversation
    readonly property bool paused: flow.paused
    readonly property bool waitingForInput: flow.stage === Sunlit.LockConversation.Input
    readonly property bool submitted: flow.stage === Sunlit.LockConversation.Verifying
    readonly property bool keySelected: current?.icon === "key"
    readonly property bool canStart: activeView && !paused && !pam.unlocked && !pam.busy && !delaySeconds
                                     && flow.stage === Sunlit.LockConversation.Ready
    property bool confirmUnlock: false
    property double delayUntil: 0
    property int delaySeconds: 0

    function trLabel(english, zh) {
        return chinese ? zh : english
    }

    // The native model includes only the methods enabled in kscreenlockerrc.
    // Do not offer a key, fingerprint reader or smartcard merely because the
    // device is connected. Each method must have its own working PAM service.
    Instantiator {
        id: descriptors
        model: Locker.AuthenticatorModel
        delegate: QtObject {
            required property int type
            required property bool passwordField
            required property bool expectingPrompt
            required property bool showPrompt
            required property string tooltip
            required property bool functional

            onFunctionalChanged: {
                if (!functional && bridge.pam.authenticator === type)
                    Qt.callLater(bridge.usePasswordIfUnavailable, type)
            }
        }
    }

    readonly property var choices: {
        const result = []
        for (let i = 0; i < descriptors.count; ++i) {
            const item = descriptors.objectAt(i)
            if (!item || !item.functional) continue
            const icon = ["password", "fingerprint", "smartcard", "face", "key"][item.type]
            const label = icon === "key" ? trLabel("Security Key", "安全密钥") : item.tooltip
            result.push({ index: result.length, label: label, icon: icon, symbol: icon,
                          password: item.passwordField, descriptor: item })
        }
        return result
    }
    readonly property int selected: choices.findIndex(m => m.descriptor.type === pam.authenticator)
    readonly property var current: selected >= 0 ? choices[selected] : null

    function selectPassword() {
        const primary = choices.find(m => m.icon === "password")
        if (!primary || pam.unlocked) return
        pam.authenticator = primary.descriptor.type
    }

    function usePasswordIfUnavailable(previous) {
        if (pam.authenticator !== previous || pam.unlocked) return
        selectPassword()
        flow.notify(trLabel("This method is unavailable. Use your password.", "此方式暂不可用，请使用密码。"))
    }

    function clearCredential() {
        PasswordSync.password = ""
        screen.passwordField.clear()
    }

    function focusInput() {
        if (activeView && !paused && screen.passwordVisible && !screen.busy)
            screen.focusPassword()
    }

    function start() {
        if (canStart) pam.startAuthenticating()
    }

    function retryKey() {
        if (!keySelected || flow.stage !== Sunlit.LockConversation.Retry ||
            paused || pam.unlocked || delaySeconds) return false
        flow.reset()
        start()
        return true
    }

    function pause() {
        flow.paused = true
        flow.reset()
        clearCredential()
        if (activeView && !pam.unlocked) pam.stopAuthenticating()
        if (Layouts.KWinVirtualKeyboard.visible) Layouts.KWinVirtualKeyboard.active = false
    }

    function resume() {
        if (!paused) return
        flow.paused = false
        start()
        Qt.callLater(focusInput)
    }

    function updateDelay() {
        delaySeconds = Math.max(0, Math.ceil((delayUntil - Date.now()) / 1000))
        if (!delaySeconds) {
            Qt.callLater(start)
            Qt.callLater(focusInput)
        }
    }

    // Even a nominally touch-only method can ask PAM for a PIN. Show a
    // fresh masked field for that explicit prompt; never reuse prior input.
    function acceptPrompt(text) {
        if (!pam.hadPrompt || pam.unlocked || paused) return
        // Each monitor receives this signal. Preserve text typed ahead of
        // the first password prompt, even when a second view handles it.
        if (submitted || !current?.password) clearCredential()
        flow.stage = Sunlit.LockConversation.Input
        flow.promptText = (current?.descriptor.showPrompt || /\bpin\b/i.test(text)) ? text.trim() : ""
        if (flow.promptText) flow.notification = ""
        Qt.callLater(focusInput)
    }

    function showInfo(text) {
        // pam-u2f sends its cue only after detecting the enrolled key and
        // collecting any PIN. Keep it visible until PAM finishes or cancels.
        if (keySelected && !waitingForInput && !paused &&
            (text.trim() === "Press the button on your security key." ||
             text.trim() === "Please touch the FIDO authenticator.")) {
            flow.notification = ""
            flow.stage = Sunlit.LockConversation.Touch
            return
        }
        flow.notify(text)
    }

    function submit(value) {
        if (confirmUnlock && pam.unlocked) {
            Qt.quit()
            return
        }
        if (paused || pam.unlocked || delaySeconds || submitted || !current || !value.length) return
        if (!waitingForInput) {
            start()
            if (current.password)
                flow.notify(trLabel("Please wait for the authentication prompt.", "请等待认证提示。"))
            return
        }
        flow.reset()
        flow.stage = Sunlit.LockConversation.Verifying
        pam.respond(value)
        clearCredential()
    }

    Connections {
        target: bridge.pam
        function onAuthenticatorChanged() {
            bridge.clearCredential()
            bridge.flow.paused = false
            bridge.flow.reset()
            Qt.callLater(bridge.focusInput)
        }
        function onPromptChanged() { bridge.acceptPrompt(bridge.pam.prompt) }
        function onPromptForSecretChanged() { bridge.acceptPrompt(bridge.pam.promptForSecret) }
        function onInfoMessageChanged() { bridge.showInfo(bridge.pam.infoMessage) }
        function onErrorMessageChanged() { bridge.flow.notify(bridge.pam.errorMessage) }
        function onNoninteractiveError(what, source) { bridge.flow.notify(source.errorMessage) }
        function onNoninteractiveInfo(what, source) { bridge.flow.notify(source.infoMessage) }
        function onLoginFailedDelayStarted(what, source, uSecDelay) {
            if (what !== 0 || !uSecDelay) return
            bridge.delayUntil = Date.now() + uSecDelay / 1000
            bridge.updateDelay()
        }
        function onFailed(what) {
            if (what !== 0 || bridge.paused) return
            bridge.flow.reset()
            bridge.clearCredential()
            if (bridge.keySelected) {
                // Repeated no-token failures make KScreenLocker disable the key
                // for this lock. Retry only on an explicit button or Return.
                bridge.flow.stage = Sunlit.LockConversation.Retry
                bridge.flow.notify(bridge.pam.errorMessage)
                return
            }
            bridge.flow.notify(bridge.pam.errorMessage || bridge.trLabel("Unlock failed. Try again.", "解锁失败，请重试。"))
            screen.shake()
            Qt.callLater(bridge.start)
            Qt.callLater(bridge.focusInput)
        }
        function onSucceeded() {
            if (!bridge.pam.unlocked) return
            bridge.pam.stopAuthenticating()
            bridge.clearCredential()
            bridge.flow.reset()
            if (bridge.current?.descriptor.expectingPrompt && !bridge.pam.hadPrompt) {
                // Keep Plasma's explicit confirmation when no password was required.
                bridge.confirmUnlock = true
            } else {
                Qt.quit()
            }
        }
    }

    // PAM workers become ready asynchronously. Starting an already pending
    // conversation is idempotent. This never resubmits a credential.
    Timer {
        interval: 1000
        repeat: true
        running: bridge.canStart
        onTriggered: bridge.start()
    }
    Timer {
        interval: 200
        repeat: true
        running: bridge.delaySeconds > 0
        onTriggered: bridge.updateDelay()
    }

    Connections {
        target: bridge.parent
        function onClearPassword() { bridge.clearCredential() }
    }
    Connections {
        target: screen.passwordField
        function onTextEdited() { PasswordSync.password = screen.passwordField.text }
    }
    Connections {
        target: PasswordSync
        function onPasswordChanged() {
            if (screen.passwordField.text !== PasswordSync.password)
                screen.passwordField.text = PasswordSync.password
        }
    }
    Locker.ActiveScreenMonitor {
        lockscreenState: Locker.LockscreenState
        window: bridge.Window.window
        onActiveChanged: {
            if (active && window) window.requestActivate()
        }
    }
    onActiveViewChanged: {
        if (activeView) {
            Qt.callLater(start)
            Qt.callLater(focusInput)
        }
    }

    Keyboard.KeyState { id: caps; key: Qt.Key_CapsLock }
    Power.BatteryControlModel { id: battery }
    Layouts.KeyboardLayout { id: layouts }
    Sessions.SessionManagement {
        id: session
        onAboutToSuspend: bridge.pause()
        onResumingFromSuspend: bridge.resume()
    }

    Sunlit.Screen {
        id: screen
        anchors.fill: parent
        lockMode: true
        wallpaperItem: bridge.localWallpaper
        wallpaperSource: bridge.parent?.viewVisible && !bridge.localWallpaper
                         ? Qt.resolvedUrl("Sunlit/Redwoods.png") : ""
        userName: kscreenlocker_userName
        avatarSource: kscreenlocker_userImage
            ? "file://" + kscreenlocker_userImage.split("/").map(encodeURIComponent).join("/") : ""
        capsLocked: caps.locked
        batteryPercent: battery.hasInternalBatteries && battery.hasCumulative ? battery.percent : -1
        externalPower: battery.pluggedIn
        charging: battery.state === Power.BatteryControlModel.Charging
        layoutName: {
            if (layouts.layoutsList.length < 2) return ""
            const item = layouts.layoutsList[layouts.layout]
            return item ? item.displayName || item.shortName || item.longName : ""
        }
        onLayoutRequested: {
            if (layouts.layoutsList.length > 1) layouts.switchToNextLayout()
            bridge.focusInput()
        }
        methods: bridge.choices.length > 1 ? bridge.choices : []
        methodIndex: bridge.selected
        onMethodSelected: index => {
            const method = bridge.choices[index]
            if (!method || bridge.pam.unlocked) return
            if (index === bridge.selected) {
                bridge.retryKey()
                return
            }
            bridge.pam.authenticator = method.descriptor.type
            bridge.start()
        }
        busy: bridge.submitted || bridge.delaySeconds > 0
        confirmVisible: bridge.confirmUnlock
        passwordVisible: !confirmVisible && (bridge.waitingForInput || (bridge.current?.password ?? true))
        placeholder: /\bpin\b/i.test(bridge.flow.promptText)
                     ? bridge.trLabel("Enter PIN", "输入 PIN")
                     : bridge.trLabel("Enter Password", "输入密码")
        message: {
            if (bridge.delaySeconds > 0)
                return bridge.trLabel("Try again in %1 s", "请在 %1 秒后重试").arg(bridge.delaySeconds)
            if (bridge.flow.notification) return bridge.flow.notification
            if (bridge.keySelected && bridge.flow.promptText === "Please enter the PIN:")
                return bridge.trLabel("Enter your security key PIN.", "请输入安全密钥的 PIN。")
            if (bridge.flow.promptText) return bridge.flow.promptText
            if (!confirmVisible && !passwordVisible && bridge.keySelected && !bridge.paused) {
                if (bridge.flow.stage === Sunlit.LockConversation.Retry)
                    return bridge.trLabel("Check your security key and press Return to retry.", "请检查安全密钥，按回车键重试。")
                if (bridge.flow.stage === Sunlit.LockConversation.Touch)
                    return bridge.trLabel("Press the button on your security key.", "请按一下安全密钥上的按钮。")
                if (bridge.submitted) return bridge.trLabel("Verifying…", "正在验证…")
                return bridge.trLabel("Insert your security key.", "请插入安全密钥。")
            }
            return ""
        }
        onSubmitted: password => bridge.submit(password)
        Keys.onReturnPressed: event => { event.accepted = !event.isAutoRepeat && bridge.retryKey() }
        Keys.onEnterPressed: event => { event.accepted = !event.isAutoRepeat && bridge.retryKey() }
        onEscapeRequested: bridge.keySelected ? bridge.selectPassword() : bridge.pause()
        onActivity: bridge.resume()
        canVirtualKeyboard: passwordVisible && Layouts.KWinVirtualKeyboard.available
        onVirtualKeyboardRequested: {
            if (Layouts.KWinVirtualKeyboard.visible) Layouts.KWinVirtualKeyboard.active = false
            else {
                screen.focusPassword()
                Layouts.KWinVirtualKeyboard.forceActivate()
            }
        }
        canSleep: session.canSuspend
        canHibernate: session.canHibernate
        canSwitchUser: session.canSwitchUser
        onSleepRequested: {
            if (session.canSuspend) { bridge.clearCredential(); session.suspend() }
        }
        onHibernateRequested: {
            if (session.canHibernate) { bridge.clearCredential(); session.hibernate() }
        }
        onSwitchUserRequested: {
            if (session.canSwitchUser) { bridge.clearCredential(); session.switchUser() }
        }
        canRestart: false
        canShutdown: false
    }

    Loader {
        active: bridge.parent?.viewVisible ?? false
        source: "LockOsd.qml"
        anchors.horizontalCenter: parent.horizontalCenter
        anchors.bottom: parent.bottom
        anchors.bottomMargin: 12
    }

    Component.onCompleted: {
        screen.passwordField.text = PasswordSync.password
        Qt.callLater(start)
        Qt.callLater(focusInput)
    }
}

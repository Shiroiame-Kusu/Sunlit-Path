// SPDX-License-Identifier: MIT
import QtQuick
import QtTest
import org.kde.kscreenlocker as Locker

Window {
    id: test
    width: 1024
    height: 700
    visible: true
    property bool viewVisible: false
    property string kscreenlocker_userName: "Demo"
    property string kscreenlocker_userImage: ""
    signal clearPassword()
    TestEvent { id: keyboard }
    readonly property string pressCue: "Press the button on your security key."
    readonly property string localizedCue: bridge.chinese ? "请按一下安全密钥上的按钮。" : pressCue

    property QtObject authenticator: QtObject {
        id: mock
        property int authenticator: 0
        property bool unlocked: false
        property bool busy: false
        property bool hadPrompt: false
        property string prompt: ""
        property string promptForSecret: ""
        property string infoMessage: ""
        property string errorMessage: ""
        property int starts: 0
        property int submits: 0
        onAuthenticatorChanged: {
            hadPrompt = false
            prompt = ""
            promptForSecret = ""
            infoMessage = ""
            errorMessage = ""
        }
        signal loginFailedDelayStarted(int what, QtObject source, int uSecDelay)
        signal failed(int what)
        signal noninteractiveInfo(int what, QtObject source)
        signal noninteractiveError(int what, QtObject source)
        signal succeeded()
        function startAuthenticating() { ++starts }
        function stopAuthenticating() {}
        // Record only the number of replies. Never store or log the input.
        function respond(response) { ++submits }
    }

    // As in KScreenLocker, both views see the same global context value.
    // Each must instead use the native wallpaper attached to its own shell.
    property Item wallpaper: otherWall
    Item {
        id: shell
        anchors.fill: parent
        property bool viewVisible: false
        signal clearPassword()
        Connections {
            target: test
            function onClearPassword() { bridge.parent.clearPassword() }
        }
        LockScreenUi { id: bridge; anchors.fill: parent }
        Rectangle { id: localWall; anchors.fill: parent; z: -1000 }
    }
    Window {
        width: 640; height: 480
        Item {
            id: otherShell
            anchors.fill: parent
            property bool viewVisible: true
            signal clearPassword()
            LockScreenUi { id: second; anchors.fill: parent }
            Rectangle { id: otherWall; anchors.fill: parent; z: -1000 }
        }
    }
    readonly property var ui: bridge.children.find(item => item.lockMode === true)
    readonly property var mirror: second.children.find(item => item.lockMode === true)

    function check(ok, description) {
        if (!ok) {
            console.error("FAIL", description)
            Qt.exit(1)
            throw Error(description)
        }
        console.log("PASS", description)
    }

    Timer {
        interval: 300
        running: true
        onTriggered: {
            if (Qt.application.arguments.includes("--key-success")) {
                test.ui.methodSelected(1)
                mock.infoMessage = test.pressCue
                test.check(!test.ui.confirmVisible && !mock.submits && !mock.unlocked, "cue alone never unlocks")
                mock.unlocked = true
                mock.succeeded()
                test.check(!test.ui.confirmVisible && !test.mirror.confirmVisible && !mock.submits,
                           "no extra confirmation after a successful button press")
                // Only LockScreenUi may quit this run. A missing quit will time out.
                return
            }
            test.check(test.ui.wallpaperItem === null, "wait for the first frame")
            shell.viewVisible = true
            test.check(test.ui.wallpaperItem === localWall && test.mirror.wallpaperItem === otherWall,
                       "two windows keep distinct local wallpapers")
            test.wallpaper = localWall
            test.check(test.mirror.wallpaperItem === otherWall, "ignore shared wallpaper context changes")
            localWall.parent = null
            test.check(test.ui.wallpaperItem === null && test.ui.wallpaperSource.toString().endsWith("Redwoods.png"),
                       "fallback for missing wallpaper")
            localWall.parent = shell
            test.check(test.ui.wallpaperItem === localWall && !test.ui.wallpaperSource.toString(),
                       "recover when wallpaper returns")
            test.check(bridge.selected === 0 && bridge.choices.length === 2, "method model")
            test.check(test.ui.passwordVisible && test.ui.methods[1].icon === "key", "initial method")
            mock.hadPrompt = true
            mock.promptForSecret = "Password:"
            test.ui.passwordField.text = "unsent"
            test.ui.passwordField.textEdited()
            test.check(test.mirror.passwordField.text.length === 6, "multi-view sync")
            test.ui.methodSelected(1)
            test.check(mock.authenticator === 4 && bridge.selected === 1 && !test.ui.passwordVisible, "select security key")
            test.check(!PasswordSync.password && !test.ui.passwordField.text, "clear on method switch")

            test.check(bridge.activeView && test.ui.message.includes(bridge.chinese ? "插入" : "Insert"),
                       "wait for PAM before asking for a button press")
            mock.failed(0)
            noKey.starts = mock.starts
            noKey.start()
        }
    }

    Timer {
        id: noKey
        property int starts
        interval: 1350 // Allow a full readiness timer tick after the failed attempt.
        onTriggered: {
            test.check(mock.starts === starts && test.ui.message.includes(bridge.chinese ? "回车" : "Return"),
                       "missing key waits for an explicit retry")
            keyboard.keyClick(Qt.Key_Return, Qt.NoModifier, 0)
            test.check(mock.starts === starts + 1, "Return retries the key once")
            mock.infoMessage = test.pressCue
            test.check(test.ui.message === test.localizedCue && test.mirror.message === test.localizedCue &&
                       !test.ui.passwordVisible && !test.ui.busy, "touch-only cue on both screens")
            test.ui.methodSelected(1)
            test.check(mock.starts === starts + 1 && mock.submits === 0, "no re-entry during touch")
            mock.failed(0)
            test.ui.methodSelected(1)
            test.check(mock.starts === starts + 2 && test.mirror.message === test.ui.message,
                       "key button retries on both screens")
            mock.hadPrompt = true
            mock.promptForSecret = "Please enter the PIN: "
            test.check(test.ui.passwordVisible && test.ui.placeholder.includes("PIN") &&
                       test.ui.message.includes(bridge.chinese ? "安全密钥" : "security key"), "real pam-u2f PIN prompt")
            test.ui.passwordField.text = "dummy"
            test.ui.passwordField.textEdited()
            test.ui.submit()
            test.mirror.submitted("dummy")
            test.ui.submitted("dummy")
            test.check(mock.submits === 1 && test.ui.busy && test.mirror.busy &&
                       !test.mirror.passwordVisible, "one reply per challenge across screens")
            test.check(!test.mirror.passwordField.text && !test.ui.passwordField.text, "clear on submit")
            mock.infoMessage = "Please touch the FIDO authenticator."
            test.check(test.ui.message === test.localizedCue && !test.mirror.passwordVisible,
                       "default pam-u2f cue after PIN")
            mock.loginFailedDelayStarted(0, mock, 500000)
            mock.failed(0)
            test.ui.methodSelected(1)
            test.check(mock.starts === starts + 2, "retry respects PAM delay")
            test.check(test.ui.busy && test.ui.message.includes("1"), "PAM delay")
            afterDelay.start()
        }
    }

    Timer {
        id: afterDelay
        interval: 900
        onTriggered: {
            test.check(!test.ui.busy && !test.ui.passwordVisible, "delay released")
            test.ui.methodSelected(1)
            mock.promptForSecret = "Next challenge"
            test.check(test.ui.passwordVisible, "next challenge")
            mock.infoMessage = "Touch now"
            test.check(test.ui.message === "Touch now", "info forwarded")
            mock.errorMessage = "No token"
            test.check(test.ui.message === "No token", "error forwarded")
            test.ui.passwordField.text = "unsent"
            test.ui.passwordField.textEdited()
            test.clearPassword()
            test.check(!test.mirror.passwordField.text && !test.ui.passwordField.text, "multi-view clear")
            test.ui.passwordField.text = "dummy"
            test.ui.passwordField.textEdited()
            test.ui.escapeRequested()
            test.check(bridge.selected === 0 && test.ui.passwordVisible && !test.ui.passwordField.text &&
                       !test.mirror.passwordField.text && !test.ui.message, "Escape leaves key mode and clears PIN")
            test.ui.passwordField.text = "dummy"
            test.ui.passwordField.textEdited()
            mock.hadPrompt = true
            mock.promptForSecret = "Password:"
            test.check(test.ui.passwordField.text.length === 5, "preserve password typed ahead of initial prompt")
            test.ui.submit()
            test.check(mock.submits === 2 && test.mirror.busy, "password fallback can submit")
            mock.failed(0)
            test.check(!test.ui.busy && test.ui.passwordVisible, "password remains available after a failed attempt")
            test.ui.methodSelected(1)
            Locker.AuthenticatorModel.setProperty(1, "functional", false)
            afterUnavailable.start()
        }
    }

    Timer {
        id: afterUnavailable
        interval: 150
        onTriggered: {
            test.check(test.ui.passwordVisible && bridge.selected === 0 && mock.authenticator === 0 &&
                test.ui.methods.length === 0, "password available if key backend fails")
            test.ui.escapeRequested()
            test.check(bridge.paused, "paused on escape")
            test.ui.activity()
            test.check(!bridge.paused, "resumed on activity")
            mock.hadPrompt = false
            mock.succeeded()
            test.check(!test.ui.confirmVisible, "no confirmation without authentication")
            mock.unlocked = true
            mock.succeeded()
            test.check(test.ui.confirmVisible && !test.ui.passwordVisible, "confirm prompt-less success")
            console.log("KDE bridge checks passed")
            Qt.quit()
        }
    }
}

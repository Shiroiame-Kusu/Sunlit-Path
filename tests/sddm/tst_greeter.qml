// SPDX-License-Identifier: MIT
// The greeter is instantiated against only the mock objects in this file.
import QtQuick
import QtTest
import "../../sddm-theme" as Theme

Item {
    id: harness
    width: 1024
    height: 720
    readonly property bool primaryScreen: false
    property var config: QtObject {
        property string background: "Sunlit/Redwoods.png"
        property bool showClock: false
        property bool allowEmptySubmission: true
        property string securityKeyUser: ""
    }
    property var userModel: ListModel {
        property int lastIndex: 1
        property string lastUser: "ben"
        property bool containsAllUsers: true
        ListElement { name: "alice"; realName: "Alice"; icon: "" }
        ListElement { name: "ben"; realName: "Ben"; icon: "" }
    }
    property var sessionModel: ListModel {
        property int lastIndex: 1
        ListElement { name: "Wayland"; file: "one.desktop" }
        ListElement { name: "X11"; file: "two.desktop" }
    }
    property var keyboard: QtObject {
        property int currentLayout: 0
        property bool capsLock: false
        property var layouts: [{shortName: "us"}, {shortName: "de"}]
    }
    property var sddm: QtObject {
        property bool canSuspend: false
        property bool canHibernate: false
        property bool canReboot: false
        property bool canPowerOff: false
        property int calls: 0
        property string lastUsername: ""
        property int lastSession: -1
        property bool empty: false
        signal loginFailed()
        signal loginSucceeded()
        signal socketDisconnected()
        signal informationMessage(string message)
        function login(user, password, index) {
            lastUsername = user
            lastSession = index
            empty = !password
            ++calls
        }
    }
    Theme.Main { id: greeter; anchors.fill: parent }
    TestCase {
        name: "SunlitSDDM"
        when: windowShown
        readonly property var panel: greeter.children.find(child => child.passwordField !== undefined)

        function initTestCase() {
            verify(panel)
            tryCompare(panel, "userName", "Ben")
            compare(panel.sessionIndex, 1)
            verify(!panel.showClock)
            verify(panel.wallpaperSource.toString().endsWith("/Sunlit/Redwoods.png"))
            compare(greeter.localImage("https://example.org/wallpaper"), "")
            compare(greeter.localImage("//example.org/wallpaper"), "")
        }
        function init() {
            config.allowEmptySubmission = true
            config.securityKeyUser = ""
            sddm.loginFailed()
            sddm.calls = 0
            panel.userSelected(1)
            panel.sessionSelected(1)
            panel.clearPassword()
            panel.focusPassword()
        }
        function test_securityKey() {
            compare(panel.methods.length, 0)
            panel.methodSelected(1)
            compare(sddm.calls, 0)
            config.securityKeyUser = "ben"
            compare(panel.methods[1].icon, "key")
            panel.sessionSelected(0)
            panel.passwordField.text = "never-forward"
            panel.methodSelected(1)
            compare(panel.passwordField.length, 0)
            verify(panel.busy && !panel.passwordVisible && !panel.methodsEnabled)
            verify(sddm.empty)
            compare(sddm.lastSession, 0)
            compare(sddm.lastUsername, "ben")
            compare(panel.methodIndex, 1)
            panel.methodSelected(1)
            panel.submitted("duplicate")
            compare(sddm.calls, 1)
            sddm.informationMessage("Press the button on your security key.")
            verify(panel.message.includes("button") || panel.message.includes("按钮"))
            sddm.loginFailed()
            verify(panel.passwordVisible && !panel.busy && panel.methodsEnabled)
            compare(panel.methodIndex, 0)
            verify(!!panel.message)
            panel.submitted("sample")
            verify(!sddm.empty && panel.passwordVisible)
            sddm.loginFailed()
            panel.submit()
            verify(sddm.empty && !panel.passwordVisible)
            sddm.socketDisconnected()
            verify(panel.passwordVisible && !panel.busy)
            config.allowEmptySubmission = false
            compare(panel.methods.length, 0)
            config.allowEmptySubmission = true
            panel.userSelected(0)
            compare(panel.methods.length, 0)
            panel.methodSelected(1)
            compare(sddm.calls, 3)
            panel.userSelected(-1)
            panel.usernameField.text = " ben "
            compare(panel.methods.length, 2)
        }

        function test_routingAndRetry() {
            panel.passwordField.text = "sample"
            panel.userSelected(0)
            compare(panel.userName, "Alice")
            compare(panel.passwordField.length, 0)
            panel.sessionSelected(0)
            tryVerify(() => panel.passwordField.activeFocus)
            panel.passwordField.text = "sample"
            keyClick(Qt.Key_Return)
            compare(sddm.calls, 1)
            compare(sddm.lastUsername, "alice")
            compare(sddm.lastSession, 0)
            verify(!sddm.empty)
            verify(panel.busy)
            compare(panel.passwordField.length, 0)
            panel.submitted("second")
            panel.userSelected(1)
            compare(sddm.calls, 1)
            compare(panel.userName, "Alice")
            sddm.informationMessage("Waiting")
            compare(panel.message, "Waiting")
            sddm.loginFailed()
            verify(!panel.busy && !!panel.message)
            panel.submitted("sample")
            compare(sddm.calls, 2)
            sddm.socketDisconnected()
            verify(!panel.busy && !!panel.message)
            panel.passwordField.text = "sample"
            sddm.loginSucceeded()
            verify(panel.busy)
            compare(panel.passwordField.length, 0)
        }
        function test_manualNameAndEmptyPassword() {
            panel.userSelected(-1)
            verify(panel.manualUser)
            panel.submit()
            compare(sddm.calls, 0)
            panel.usernameField.text = "example"
            panel.usernameField.forceActiveFocus()
            keyClick(Qt.Key_Return)
            tryVerify(() => panel.passwordField.activeFocus)
            config.allowEmptySubmission = false
            keyClick(Qt.Key_Return)
            compare(sddm.calls, 0)
            config.allowEmptySubmission = true
            keyClick(Qt.Key_Return)
            compare(sddm.calls, 1)
            compare(sddm.lastUsername, "example")
            verify(sddm.empty)
            verify(panel.busy)
            sddm.loginFailed()
            verify(!panel.busy)
        }
        function test_layoutAndEscape() {
            compare(panel.layoutName, "US")
            panel.layoutRequested()
            compare(panel.layoutName, "DE")
            panel.layoutRequested()
            compare(panel.layoutName, "US")
            keyboard.capsLock = true
            verify(panel.capsLocked)
            keyboard.capsLock = false
            panel.passwordField.text = "sample"
            keyClick(Qt.Key_Escape)
            compare(panel.passwordField.length, 0)
            compare(sddm.calls, 0)
        }
        function test_noSessionsOrAccounts() {
            panel.passwordField.text = "sample"
            userModel.containsAllUsers = false
            greeter.loadAccounts()
            verify(panel.manualUser)
            compare(panel.passwordField.length, 0)
            compare(panel.usernameField.text, "ben")
            const count = sessionModel.count
            sessionModel.clear()
            tryCompare(panel, "sessionIndex", -1)
            panel.submitted("sample")
            compare(sddm.calls, 0)
            verify(!panel.busy && !!panel.message)
            sessionModel.append({name: "Wayland", file: "one.desktop"})
            sessionModel.append({name: "X11", file: "two.desktop"})
            tryCompare(panel, "sessionIndex", 1)
            compare(panel.sessions.length, count)
            userModel.containsAllUsers = true
            greeter.loadAccounts()
            verify(!panel.manualUser)
        }
    }
}

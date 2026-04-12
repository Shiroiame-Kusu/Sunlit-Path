import QtQuick 2.15
import QtQuick.Window 2.15

import "contents/lockscreen"

Window {
    id: previewWindow

    width: 1600
    height: 1000
    visible: true
    color: "#000000"
    title: "Sunlit Path Preview"

    QtObject {
        id: mockAuthenticator

        property string errorMessage: ""
        property string infoMessage: ""
        property string prompt: "Enter password to continue"
        property bool promptForSecret: false
        property bool hadPrompt: true
        property bool graceLocked: false

        signal failed(int kind)
        signal succeeded()

        function startAuthenticating() {
            infoMessage = "Preview mode"
            prompt = "Enter password to continue"
            promptForSecret = true
        }

        function respond(password) {
            errorMessage = ""
            infoMessage = ""

            if (password === "demo") {
                succeeded()
                return;
            }

            errorMessage = "Preview password is demo"
            failed(0)
        }
    }

    // Mimics the shell's LockScreen.qml structure
    Item {
        id: root
        anchors.fill: parent

        property bool debug: true
        property string notification: ""
        property bool viewVisible: true
        property bool suspendToRamSupported: false
        property bool suspendToDiskSupported: false

        signal clearPassword()
        signal notificationRepeated()
        signal suspendToDisk()
        signal suspendToRam()

        // These simulate kscreenlocker context properties
        // (passed as LockScreenUi properties instead of context props)

        LockScreenUi {
            anchors.fill: parent
            authTarget: mockAuthenticator
            userName: "qianyue"
            userImage: ""
            customWallpaper: ""  // set a path like "/home/hakuu/wallpaper.jpg" to use custom background
        }
    }
}
// SPDX-License-Identifier: MIT
// All KScreenLocker windows use a single PAM conversation. Share its UI state
// across outputs, including ones added mid-prompt. Never store a reply here.
pragma Singleton
import QtQuick

QtObject {
    id: conversation
    enum Stage { Ready, Input, Verifying, Touch, Retry }
    property int stage: LockConversation.Ready
    property bool paused: false
    property string promptText: ""
    property string notification: ""
    readonly property Timer noticeTimer: Timer {
        interval: 4000
        onTriggered: conversation.notification = ""
    }

    function notify(text) {
        if (!text) return
        notification = text
        noticeTimer.restart()
    }

    function reset() {
        stage = LockConversation.Ready
        promptText = ""
        notification = ""
    }
}

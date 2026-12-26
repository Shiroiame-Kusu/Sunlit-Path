#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
# Exercise the shared controls and Plasma adapter without a greeter, PAM, user
# session, physical display or key. qml6 only sees this synthetic model.
set -euo pipefail
project=$(cd -- "$(dirname -- "$0")/../.." && pwd -P)
testdir=$(mktemp -d)
trap 'rm -r -- "$testdir"' EXIT
cd -- "$testdir"
export HOME="$PWD/home" XDG_RUNTIME_DIR="$PWD/runtime" XDG_CONFIG_HOME="$PWD/config"
export XDG_DATA_HOME="$PWD/data" XDG_CACHE_HOME="$PWD/cache" XDG_STATE_HOME="$PWD/state"
mkdir -m 700 home runtime config data cache state
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
export DBUS_SESSION_BUS_ADDRESS="unix:path=$PWD/no-bus"
export DBUS_SYSTEM_BUS_ADDRESS="$DBUS_SESSION_BUS_ADDRESS"
unset WAYLAND_DISPLAY DISPLAY SESSION_MANAGER
cp -R "$project/shared" Sunlit
cp "$project/tests/kde/LockTest.qml" .
cp "$project/contents/lockscreen/LockScreenUi.qml" .
# Replace the greeter-only model and screen monitor with a local QML module.
mkdir -p org/kde/kscreenlocker
cat > org/kde/kscreenlocker/qmldir <<'QML'
module org.kde.kscreenlocker
singleton AuthenticatorModel 1.0 AuthenticatorModel.qml
singleton LockscreenState 1.0 LockscreenState.qml
ActiveScreenMonitor 1.0 ActiveScreenMonitor.qml
QML
cat > org/kde/kscreenlocker/AuthenticatorModel.qml <<'QML'
pragma Singleton
import QtQuick
ListModel {
    ListElement { type: 0; passwordField: true; expectingPrompt: true; showPrompt: false; tooltip: "Password"; functional: true }
    ListElement { type: 4; passwordField: false; expectingPrompt: false; showPrompt: true; tooltip: "U2F"; functional: true }
}
QML
cat > org/kde/kscreenlocker/ActiveScreenMonitor.qml <<'QML'
import QtQuick
QtObject {
    property var lockscreenState
    property var window
    property bool active: false
}
QML
printf 'pragma Singleton\nimport QtQuick\nQtObject {}\n' > org/kde/kscreenlocker/LockscreenState.qml
printf 'singleton PasswordSync 1.0 PasswordSync.qml\n' > qmldir
printf 'pragma Singleton\nimport QtQuick\nQtObject { property string password }\n' > PasswordSync.qml
printf 'import QtQuick\nItem {}\n' > LockOsd.qml
timeout 15s qml6 -I "$PWD" LockTest.qml 2>&1 | tee results.log
grep -q 'KDE bridge checks passed' results.log
timeout 5s qml6 -I "$PWD" LockTest.qml -- --key-success 2>&1 | tee -a results.log
grep -q 'PASS no extra confirmation after a successful button press' results.log
if grep -E 'TypeError:|ReferenceError:|SyntaxError:|Binding loop detected|Cannot assign|Unable to assign|Detected function .* in Connections|ShaderEffectSource:|Cannot use same item on different windows' results.log; then
    exit 1
fi

#!/bin/bash
# Run the QML adapter with fake models and a mock login signal receiver.
set -euo pipefail
cd "$(dirname "$0")"
test_home="$(mktemp -d)"
trap 'rm -r -- "$test_home"' EXIT
export HOME="$test_home" XDG_CONFIG_HOME="$test_home/config" XDG_DATA_HOME="$test_home/data"
export XDG_CACHE_HOME="$test_home/cache" XDG_RUNTIME_DIR="$test_home/run"
mkdir -m 700 "$XDG_RUNTIME_DIR"
unset DISPLAY WAYLAND_DISPLAY SESSION_MANAGER QT_IM_MODULE
export DBUS_SESSION_BUS_ADDRESS="unix:path=$test_home/no-session-bus"
export QT_QPA_PLATFORM=offscreen QT_QUICK_BACKEND=software QT_FORCE_STDERR_LOGGING=1
/usr/lib/qt6/bin/qmltestrunner -input sddm

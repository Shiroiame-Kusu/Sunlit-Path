#!/bin/bash
# Install Sunlit Path lock screen theme into the Plasma/Shell lockscreen directory.
# Requires sudo. Backs up originals on first run.

set -euo pipefail

DEST="/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
SRC="$(cd "$(dirname "$0")/contents/lockscreen" && pwd)"
BACKUP="${DEST}.orig"

if [ ! -d "$BACKUP" ]; then
    echo "Backing up original lockscreen files to ${BACKUP} ..."
    sudo cp -a "$DEST" "$BACKUP"
fi

echo "Installing Sunlit Path LockScreenUi.qml ..."
sudo cp "$SRC/LockScreenUi.qml" "$DEST/LockScreenUi.qml"
sudo cp -r /home/hakuu/screenlock-theme/sddm-theme /usr/share/sddm/themes/sunlit-path

echo "Done. Lock your screen with Super+L to test."
echo "To restore originals: sudo cp -a ${BACKUP}/. ${DEST}/"

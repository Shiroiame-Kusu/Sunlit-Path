#!/usr/bin/env bash
# No root or desktop session required.
set -euo pipefail
project=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/.." && pwd -P)
work=$(mktemp -d)
trap 'rm -r -- "$work"' EXIT
root="$work/root"
kde="$root/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
sddm="$root/usr/share/sddm/themes/sunlit-path"
src="$work/theme with spaces"
mkdir -p "$kde" "$sddm" "$src"/{contents/lockscreen,sddm-theme,shared}
cp "$project/install-lockscreen.sh" "$src/"
run() { "$src/install-lockscreen.sh" --root "$root" "$@" > "$work/log" 2>&1 || { cat "$work/log"; return 1; }; }
fail() { echo "Failed: $*" >&2; exit 1; }

echo stock > "$kde/LockScreen.qml"
echo original > "$kde/LockScreenUi.qml"
echo previous > "$sddm/Main.qml"
echo wallpaper > "$sddm/wallpaper.png"
echo custom > "$sddm/theme.conf.user"
echo previous > "$sddm/preview.png"
echo new > "$src/contents/lockscreen/LockScreenUi.qml"
echo shared > "$src/shared/Scene.qml"
echo font > "$src/shared/Inter.ttf"
echo license > "$src/shared/OFL.txt"
echo forbidden > "$src/shared/Preview.qml"
for f in Main.qml Keyboard.qml metadata.desktop theme.conf theme.conf.user preview.png; do
    echo new > "$src/sddm-theme/$f"
done
ln -s ../shared "$src/sddm-theme/Sunlit"

run --dry-run
[[ ! -e $root/var && $(cat "$sddm/Main.qml") == previous ]]
run --kde
[[ $(cat "$kde/LockScreen.qml") == stock && $(cat "$kde/LockScreenUi.qml") == new ]]
[[ -f $kde/Sunlit/Scene.qml && ! -e $kde/Sunlit/Preview.qml && ! -e $sddm/Sunlit ]]
[[ $(cat "$kde/Sunlit/OFL.txt") == license && $(cat "$kde/Sunlit/Inter.ttf") == font ]]
run --sddm
[[ ! -e $sddm/sddm-theme && ! -L $sddm/Sunlit && -f $sddm/Keyboard.qml ]]
[[ $(cat "$sddm/Sunlit/OFL.txt") == license && $(cat "$sddm/Sunlit/Inter.ttf") == font ]]
[[ $(cat "$sddm/preview.png") == previous && $(cat "$sddm/theme.conf.user") == custom ]]
[[ $(cat "$sddm/wallpaper.png") == wallpaper && $(cat "$sddm/Sunlit/Scene.qml") == shared ]]

echo updated > "$src/shared/Scene.qml"
run
run --restore --sddm
[[ $(cat "$sddm/Main.qml") == previous && ! -e $sddm/Keyboard.qml && ! -e $sddm/Sunlit ]]
[[ $(cat "$sddm/theme.conf.user") == custom && $(cat "$kde/Sunlit/Scene.qml") == updated ]]
run --restore --kde
[[ $(cat "$kde/LockScreenUi.qml") == original && ! -e $kde/Sunlit ]]
run --restore

run --kde
echo distro-upgrade > "$kde/LockScreenUi.qml"
if run --restore --kde > /dev/null; then fail 'would overwrite externally changed file'; fi
[[ $(cat "$kde/LockScreenUi.qml") == distro-upgrade ]]
run --kde
run --restore --kde
[[ $(cat "$kde/LockScreenUi.qml") == distro-upgrade ]]

ln -s "$work" "$sddm/Sunlit"
if run > /dev/null; then fail 'accepted symlinked destination'; fi
[[ ! -e $work/Scene.qml && ! -e $kde/Sunlit ]]
unlink "$sddm/Sunlit"

# Simulate a failure after the first component is already in place.
mkdir "$work/bin"
cat > "$work/bin/mv" <<'BROKEN'
#!/usr/bin/env bash
if [[ ${!#} == "$FAULT" && ! -e $MARK ]]; then touch "$MARK"; exit 93; fi
exec /usr/bin/mv "$@"
BROKEN
chmod +x "$work/bin/mv"
if PATH="$work/bin:$PATH" MARK="$work/failed" FAULT="$sddm/Main.qml" run > /dev/null; then
    fail 'transaction unexpectedly succeeded'
fi
[[ -e $work/failed && $(cat "$kde/LockScreenUi.qml") == distro-upgrade && $(cat "$sddm/Main.qml") == previous ]]
[[ ! -e $kde/Sunlit/Scene.qml && ! -e $sddm/Sunlit/Scene.qml && ! -e $sddm/Keyboard.qml ]]
echo 'PASS: dry run, scoped install, update, restore, package drift, symlink safety and transaction failure'

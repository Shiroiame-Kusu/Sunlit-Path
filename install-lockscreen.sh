#!/usr/bin/env bash
# Sunlit Path installer. Only the listed theme files are managed.
set -euo pipefail
umask 022
src=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
args=("$@")
scope=both
action=install
dry=0
prefix=
die() { printf 'Sunlit Path: %s\n' "$*" >&2; exit 1; }
while (($#)); do
    case "$1" in
        --kde|--sddm|--both) scope=${1#--} ;;
        --restore) action=restore ;;
        --dry-run) dry=1 ;;
        --root)
            shift
            [[ -d ${1:-} ]] || die '--root requires an existing staging directory'
            prefix=$(realpath -e -- "$1")
            [[ $prefix != / ]] || die 'Omit --root for a real installation'
            ;;
        -h|--help)
            echo 'Usage: ./install-lockscreen.sh [--kde|--sddm|--both] [--restore] [--dry-run] [--root STAGING_DIRECTORY]'
            exit 0 ;;
        *) die "Unknown argument: $1" ;;
    esac
    shift
done

if [[ -z $prefix && $EUID != 0 && $dry == 0 ]]; then
    exec sudo -- "$src/install-lockscreen.sh" "${args[@]}"
fi

kde="$prefix/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen"
sddm="$prefix/usr/share/sddm/themes/sunlit-path"
state="$prefix/var/lib/sunlit-path"
declare -a targets=() files=()
declare -A sources=() destinations=([kde]="$kde" [sddm]="$sddm")
[[ $scope == sddm ]] || targets+=(kde)
[[ $scope == kde ]] || targets+=(sddm)
shopt -s nullglob

# Refuse redirects through symlinks, including a Sunlit directory from a source checkout.
check_path() {
    [[ ! -L $1 && $(realpath -m -- "$1") == "$1" ]] || die "Unexpected symlink: $1"
}
check_path "$state"
if (( ! dry )); then
    mkdir -p -m 0700 "$state"
    exec 9<"$state"
    flock -n 9 || die 'Another installation is running'
fi

if [[ $action == install && $scope != sddm ]]; then
    [[ -f $kde/LockScreen.qml && -f $kde/LockScreenUi.qml ]] || die "Plasma shell not found at $kde"
    if [[ -z $prefix ]] && command -v pacman >/dev/null; then
        version=$(pacman -Q kscreenlocker 2>/dev/null) || die 'Install kscreenlocker first'
        echo "Detected $version"
        [[ $version =~ [[:space:]]([0-9]+:)?6\.([0-9]+)\. && ${BASH_REMATCH[2]} -ge 8 ]] ||
            die 'This lock screen requires Plasma 6.8 or later in the 6.x series'
    fi
fi

# Stage shared dependencies before switching entrypoints. On restore use the
# installed manifest so a later checkout need not have the same source files.
add_file() {
    local key=$1 name=${1#*/} to=${destinations[${1%%/*}]}/${1#*/}
    [[ $name =~ ^Sunlit/[A-Za-z0-9_][A-Za-z0-9_.-]*$ ||
       $key == kde/LockScreenUi.qml || $key == sddm/Main.qml ||
       $key == sddm/Keyboard.qml || $key == sddm/theme.conf || $key == sddm/metadata.desktop ]] || die "Invalid path: $key"
    check_path "$to"
    [[ ! -e $to || -f $to ]] || die "Expected a file: $to"
    if [[ $action == install ]]; then
        [[ -f $2 && ! -L $2 && -s $2 ]] || die "Missing or invalid source: $2"
        sources[$key]=$2
    elif [[ -e $to ]] && ! cmp -s "$to" "$state/last/$key"; then
        die "$to changed since installation. No files restored. Check the change before restoring."
    fi
    files+=("$key")
    echo "$action $to"
}

for target in "${targets[@]}"; do
    dest=${destinations[$target]}
    check_path "$dest/Sunlit"
    if [[ $action == restore ]]; then
        for old in "$state/last/$target"/* "$state/last/$target/Sunlit"/*; do
            [[ -f $old ]] && add_file "${old#"$state/last/"}"
        done
        continue
    fi
    [[ -d ${dest%/*} ]] || die "Missing theme directory: ${dest%/*}"
    [[ -d $src/shared && ! -L $src/shared ]] || die 'Missing shared/'
    components=("$src"/shared/*.{qml,js,svg,jpg,jpeg,png,webp,ttf,otf,qsb})
    [[ -f $src/shared/qmldir ]] && components+=("$src/shared/qmldir")
    [[ -f $src/shared/OFL.txt ]] && components+=("$src/shared/OFL.txt")
    (( ${#components[@]} )) || die 'No shared components found'
    for item in "${components[@]}"; do
        case ${item##*/} in Preview.qml|preview.png) continue ;; esac
        add_file "$target/Sunlit/${item##*/}" "$item"
    done
    if [[ $target == kde ]]; then
        add_file kde/LockScreenUi.qml "$src/contents/lockscreen/LockScreenUi.qml"
    else
        if [[ -f $src/sddm-theme/Keyboard.qml ]]; then add_file sddm/Keyboard.qml "$src/sddm-theme/Keyboard.qml"; fi
        for item in theme.conf metadata.desktop Main.qml; do
            add_file "sddm/$item" "$src/sddm-theme/$item"
        done
    fi
done
if (( ${#files[@]} == 0 )); then
    if (( dry && EUID != 0 )) && [[ ! -r $state && -d $state ]]; then die 'Run the restore preview with sudo to read private backups'; fi
    echo 'No managed files to restore.'
    exit 0
fi
(( ! dry )) || exit 0

# Copy snapshots into a private staging directory and replace files atomically.
# A second installation keeps the original backup. A package update that
# replaced a file becomes the new baseline for that file on reinstallation.
work=$(mktemp -d "$state/.transaction.XXXXXXXX")
declare -a changed=()
pending=
replace() {
    local from=$1 to=$2
    if [[ ! -f $from ]]; then
        [[ ! -f $to ]] || unlink "$to"
        return
    fi
    mkdir -p -- "${to%/*}"
    pending=$(mktemp "${to%/*}/.sunlit.XXXXXXXX")
    cp -p -- "$from" "$pending"
    mv -fT -- "$pending" "$to"
    pending=
}
finish() {
    local rc=$? key
    trap - EXIT INT TERM
    if (( rc )); then
        echo "Installation interrupted. Restoring previous files. Snapshot: $work" >&2
        [[ -z $pending || ! -f $pending ]] || unlink "$pending"
        for key in "${changed[@]}"; do
            replace "$work/old/$key" "${destinations[${key%%/*}]}/${key#*/}"
            replace "$work/last/$key" "$state/last/$key"
            replace "$work/before/$key" "$state/before/$key"
        done
    else
        rm -r -- "$work"
    fi
    exit "$rc"
}
trap finish EXIT
trap 'exit 130' INT
trap 'exit 143' TERM

for key in "${files[@]}"; do
    to=${destinations[${key%%/*}]}/${key#*/}
    replace "$to" "$work/old/$key"
    replace "$state/last/$key" "$work/last/$key"
    replace "$state/before/$key" "$work/before/$key"
    if [[ $action == install ]]; then
        install -Dm644 -- "${sources[$key]}" "$work/new/$key"
    fi
done
for key in "${files[@]}"; do
    to=${destinations[${key%%/*}]}/${key#*/}
    changed=("$key" "${changed[@]}")
    if [[ $action == install ]]; then
        if ! cmp -s "$work/old/$key" "$state/last/$key"; then
            replace "$work/old/$key" "$state/before/$key"
        fi
        replace "$work/new/$key" "$state/last/$key"
        replace "$work/new/$key" "$to"
    else
        replace "$work/before/$key" "$to"
        unlink "$state/last/$key"
        [[ ! -f $state/before/$key ]] || unlink "$state/before/$key"
    fi
done
if [[ $action == restore ]]; then
    for target in "${targets[@]}"; do
        rmdir -- "${destinations[$target]}/Sunlit" 2>/dev/null || :
    done
fi
echo "Sunlit Path: $action complete ($scope). No services restarted or authentication settings changed."

#!/usr/bin/python3 -I
# SPDX-License-Identifier: MIT
"""Opt-in, single-account touch unlock for Plasma 6.8 and SDDM 0.21 on Arch."""
import base64
import os
from pathlib import Path
import pwd
import re
import secrets
import shutil
import subprocess
import sys
import tempfile

HERE = Path(__file__).resolve().parent
PAM = Path("/etc/pam.d")
STATE = Path("/var/lib/sunlit-path/security-key")
CONF = Path("/etc/security/sunlit-path-u2f.conf")
KEYS = Path("/etc/security/sunlit-path-u2f.keys")
MODULE = Path("/usr/local/lib/pam_sunlit_choice.so")
THEME = Path("/usr/share/sddm/themes/sunlit-path/theme.conf.user")
CUE = "Press the button on your security key."
KCONFIG = ["--file", "kscreenlockerrc", "--group", "Authenticators", "--key", "Universal2Factor"]
EXPECTED = {
    "sddm": """auth include system-login
-auth optional pam_gnome_keyring.so
-auth optional pam_kwallet5.so""",
    "system-login": """auth required pam_shells.so
auth requisite pam_nologin.so
auth include system-auth""",
    "system-auth": """auth required pam_faillock.so preauth
-auth [success=2 default=ignore] pam_systemd_home.so
auth [success=1 default=bad] pam_unix.so try_first_pass nullok
auth [default=die] pam_faillock.so authfail
auth optional pam_permit.so
auth required pam_env.so
auth required pam_faillock.so authsucc""",
}


def require(ok, message):
    if not ok:
        raise ValueError(message)


def compile_c(name, target):
    options = ["-shared", "-fPIC"] if name == "pam_sunlit_choice" else []
    subprocess.run(["/usr/bin/cc", "-O2", "-Wall", "-Wextra", "-Werror", "-fstack-protector-strong",
                    "-D_FORTIFY_SOURCE=3", "-Wl,-z,defs,-z,now,-z,relro", *options,
                    HERE / (name + ".c"), "-o", target, "-lpam"], check=True,
                   env={"PATH": "/usr/bin", "LC_ALL": "C"})


def registration(user, origin, mapping):
    require(re.fullmatch(r"[a-z_][a-z0-9_-]{0,31}", user), "Unsupported account name")
    require(re.fullmatch(r"pam://sunlit-[0-9a-f]{32}", origin), "Unexpected FIDO origin")
    require(mapping.startswith(user + ":"), "This registration is for another user")
    parts = mapping[len(user) + 1:].split(",")
    require(len(parts) == 4 and parts[2].lower() == "es256" and parts[3] == "+presence",
            "Expected a nonresident ES256 touch-only credential")
    for encoded in parts[:2]:
        require(0 < len(encoded) <= 2048 and base64.b64decode(encoded, validate=True),
                "Invalid device registration")


def key_rule(origin, keys, conf):
    # Use a dedicated defaults file. Never inherit global pam-u2f overrides.
    if conf is None:
        # pam-u2f requires root-owned config files. The unprivileged enrollment
        # check can use built-in defaults only if no global defaults exist.
        require(not os.path.lexists("/etc/security/pam_u2f.conf"), "Review global pam-u2f defaults first")
    options = f"conf={conf} " if conf else ""
    return (f"auth [success=ok default=die] pam_u2f.so {options}authfile={keys} "
            f"origin={origin} userpresence=1 userverification=0 pinverification=0 "
            f"authpending_file= cue [cue_prompt={CUE}]")


def key_stack(rule):
    return ["auth requisite pam_shells.so", "auth requisite pam_nologin.so",
            "auth requisite pam_faillock.so preauth", rule, "auth required pam_env.so"]


def sddm_rules(user, module, branch):
    # Only the selector's explicit PAM_IGNORE chooses the key branch. Errors,
    # missing modules and nonempty passwords go to the untouched password stack.
    lines = [*branch, "auth [success=done default=die] pam_faillock.so authsucc"]
    # A numeric jump is also evaluated by pam_setcred. Never jump on a missing
    # custom module, which would then poison a successful password login.
    return "\n".join(["# Sunlit Path: explicit empty response selects touch authentication.",
                      f"auth [ignore=1 default=ignore] {module} {user}",
                      f"auth [success={len(lines)} default=die] pam_succeed_if.so quiet service = sddm",
                      *lines, ""])


def check_stack():
    for name, expected in EXPECTED.items():
        path = PAM / name
        require(path.is_file() and not path.is_symlink(), f"Unexpected file at {path}")
        actual = [" ".join(line.split()) for line in path.read_text().splitlines()
                  if re.match(r"^\s*(?:-?auth|@include)\s", line, re.I)]
        require(actual == expected.splitlines(), f"Custom {path} policy. Refusing to change it.")
    for path in (PAM / "kde-u2f", Path("/usr/lib/pam.d/kde-u2f"), MODULE, KEYS, CONF):
        require(not os.path.lexists(path), f"Already present: {path}")
    require(Path("/usr/lib/security/pam_u2f.so").is_file(), "Install pam-u2f first")
    require(b"kde-u2f\0" in Path("/usr/lib/kscreenlocker_greet").read_bytes(),
            "This KDE build does not provide kde-u2f")
    require(not THEME.is_symlink() and THEME.resolve() == THEME, "Unexpected theme path")
    original = THEME.read_text() if THEME.exists() else "[General]\n"
    require(original.count("[General]") == 1 and not re.search(
        r"(?im)^\s*(securityKeyUser\s*=|allowEmptySubmission\s*=\s*(false|no|0|off))", original),
        "Review theme.conf.user before enabling key login")
    return original


def atomic(path, data, mode=0o644, group=None):
    with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as file:
        try:
            file.write(data)
            file.flush()
            if group is not None:
                os.fchown(file.fileno(), -1, group)
            os.fchmod(file.fileno(), mode)
            os.fsync(file.fileno())
            os.replace(file.name, path)
        finally:
            Path(file.name).unlink(missing_ok=True)


def install(user, origin, mapping):
    registration(user, origin, mapping)
    account = pwd.getpwnam(user)
    require(account.pw_uid >= 1000 and account.pw_uid != 65534, "Expected a regular user")
    if "PKEXEC_UID" in os.environ:
        require(str(account.pw_uid) == os.environ["PKEXEC_UID"], "Account mismatch")
    original = check_stack()
    require(not os.path.lexists(STATE), "Backup already exists. Inspect it before continuing.")
    require(all(p.resolve() == p for p in (STATE, PAM, CONF, MODULE)), "Unsafe installation path")
    old_sddm = (PAM / "sddm").read_bytes()
    branch = key_stack(key_rule(origin, KEYS, CONF))
    sddm = re.sub(rb"(?m)^[ \t]*auth[ \t]+include[ \t]+system-login[ \t]*$",
                  lambda m: sddm_rules(user, MODULE, branch).encode() + m[0], old_sddm, count=1)
    require(sddm != old_sddm, "Could not find the SDDM password stack")
    kde = "\n".join(["#%PAM-1.0", "# Sunlit Path security key", *branch,
                     "account include system-local-login", "password required pam_deny.so",
                     "session include system-local-login", ""]).encode()
    updated = original.replace("[General]", f"[General]\nsecurityKeyUser={user}").encode()
    STATE.mkdir(mode=0o700, parents=True)
    changed = []
    try:
        compile_c("pam_sunlit_choice", STATE / "selector.so")
        (STATE / "sddm.before").write_bytes(old_sddm)
        (STATE / "account").write_text(user)
        if THEME.exists():
            (STATE / "theme.before").write_bytes(THEME.read_bytes())
        files = [(KEYS, (mapping + "\n").encode(), 0o640, account.pw_gid),
                 (CONF, b"# Private pam-u2f defaults. Options are set on the service lines.\n", 0o644, None),
                 (MODULE, (STATE / "selector.so").read_bytes(), 0o644, None),
                 (PAM / "kde-u2f", kde, 0o644, None),
                 (THEME, updated, 0o644, None), (PAM / "sddm", sddm, 0o644, None)]
        for path, data, mode, group in files:
            (STATE / path.name).write_bytes(data)
            before = path.read_bytes() if path.exists() else None
            changed.append((path, before))
            atomic(path, data, mode, group)
    except BaseException:
        for path, before in reversed(changed):
            if before is None:
                path.unlink(missing_ok=True)
            else:
                atomic(path, before)
        shutil.rmtree(STATE)
        raise


def restore():
    require(STATE.is_dir() and STATE.resolve() == STATE, "No security key backup found")
    paths = [PAM / "sddm", PAM / "kde-u2f", MODULE, KEYS, CONF]
    for path in paths:
        if path != paths[0] and not os.path.lexists(path):
            continue
        require(not path.is_symlink() and path.read_bytes() == (STATE / path.name).read_bytes(),
                f"{path} changed. Review the backup at {STATE} before restoring.")
    require(THEME.resolve() == THEME, "Unexpected theme path")
    atomic(paths[0], (STATE / "sddm.before").read_bytes())
    for path in paths[1:]:
        path.unlink(missing_ok=True)
    if THEME.exists():
        if THEME.read_bytes() == (STATE / THEME.name).read_bytes():
            if (STATE / "theme.before").exists():
                atomic(THEME, (STATE / "theme.before").read_bytes())
            else:
                THEME.unlink()
        else:
            # Keep wallpaper edits made after enrollment.
            line = "securityKeyUser=" + (STATE / "account").read_text() + "\n"
            atomic(THEME, THEME.read_text().replace(line, "", 1).encode())
    shutil.rmtree(STATE)


def verify(user, origin, mapping):
    # Exercise the SDDM response and a real assertion without entering either
    # system PAM service. No password fallback, shared counters or user session.
    with tempfile.TemporaryDirectory(prefix="sunlit-key-", dir="/tmp") as directory:
        root = Path(directory)
        keys = root / "keys"
        keys.write_text(mapping + "\n")
        compile_c("pam_sunlit_choice", root / "choice.so")
        compile_c("check", root / "check")
        branch = key_stack(key_rule(origin, keys, None))
        lines = sddm_rules(user, root / "choice.so", branch)
        (root / "faillock").mkdir()
        lines = lines.replace("pam_faillock.so ", f"pam_faillock.so dir={root}/faillock ")
        (root / "sddm").write_text(lines + "auth required pam_deny.so\n")
        subprocess.run([root / "check", root, "sddm", user], check=True, timeout=90)


def privileged(*args, data=None):
    command = [HERE / "setup.py", *args]
    if os.environ.get("DBUS_SESSION_BUS_ADDRESS") and (os.getenv("DISPLAY") or os.getenv("WAYLAND_DISPLAY")):
        command = ["/usr/bin/pkexec", "--disable-internal-agent", *command]
    else:
        command = ["/usr/bin/sudo", "--", *command]
    subprocess.run(command, input=data, text=True, check=True)


def main(args):
    os.umask(0o077)
    if os.geteuid() == 0:
        if args == ["--restore"]:
            restore()
        elif len(args) == 2 and args[0] == "--apply":
            origin, mapping = sys.stdin.read(5000).splitlines()
            registration(args[1], origin, mapping)
            check_stack()
            subprocess.run([HERE.parent / "install-lockscreen.sh", "--both"], check=True)
            install(args[1], origin, mapping)
        else:
            raise ValueError("Start the setup as the desktop user")
        return

    if args == ["disable"]:
        privileged("--restore")
        subprocess.run(["kwriteconfig6", *KCONFIG, "--delete"], check=True)
        print("Restored password login. The key itself was not changed.")
        return
    if args not in (["enable-touch"], ["check"]):
        raise ValueError("Usage: ./security-key/setup.py check | enable-touch | disable")

    previous = subprocess.check_output(["kreadconfig6", *KCONFIG], text=True).strip()
    user = pwd.getpwuid(os.getuid()).pw_name
    if args == ["check"] and KEYS.exists():
        origin = re.search(r"\borigin=(\S+)", (PAM / "kde-u2f").read_text())
        require(origin, "Missing KDE key origin")
        registration(user, origin[1], KEYS.read_text().strip())
        branch = key_stack(key_rule(origin[1], KEYS, CONF))
        require("\n".join(branch) in (PAM / "kde-u2f").read_text() and previous == "true",
                "KDE key login configuration has changed")
        require(sddm_rules(user, MODULE, branch) in (PAM / "sddm").read_text()
                and f"securityKeyUser={user}" in THEME.read_text().splitlines(),
                "SDDM key login configuration has changed")
        for path in (MODULE, KEYS, CONF, PAM / "sddm", PAM / "kde-u2f", Path("/usr/lib/security/pam_u2f.so")):
            require(not path.is_symlink() and path.is_file() and path.stat().st_uid == 0
                    and not path.stat().st_mode & 0o022, f"Review {path}")
        print("KDE and SDDM touch login configured. No authentication attempted.")
        return
    check_stack()
    require(not previous, "A KDE security-key setting already exists. Review it first.")
    devices = subprocess.check_output(["fido2-token", "-L"], text=True).splitlines()
    require(len(devices) == 1, "Please connect only the key you want to enroll.")
    print(devices[0], flush=True)
    subprocess.run([HERE.parent / "tests/security-key.py"], check=True)
    if args == ["check"]:
        print("Preflight passed. No changes made.")
        return
    origin = "pam://sunlit-" + secrets.token_hex(16)
    print("\nSunlit Path · KDE unlock and SDDM sign-in")
    print("Anyone with this key can sign in to your account. Your password will still work.")
    print("\n1 / 2   Press the button once to register your security key.", flush=True)
    mapping = subprocess.check_output(["pamu2fcfg", "-u", user, "-o", origin], text=True).strip()
    registration(user, origin, mapping)
    print("\n2 / 2   Verify the registration in an isolated PAM service.", flush=True)
    verify(user, origin, mapping)
    print("\nKey verified. Authorize installation in the system dialog.", flush=True)
    privileged("--apply", user, data=f"{origin}\n{mapping}\n")
    subprocess.run(["kwriteconfig6", *KCONFIG, "--type", "bool", "true"], check=True)
    require(subprocess.check_output(["kreadconfig6", *KCONFIG], text=True).strip() == "true",
            "KDE did not save the key setting")
    print("Done. Select the key and press its button once when prompted.", flush=True)


if __name__ == "__main__":
    try:
        main(sys.argv[1:])
    except (ValueError, OSError, subprocess.SubprocessError) as exc:
        print("Sunlit Path setup failed.", exc, file=sys.stderr)
        sys.exit(1)

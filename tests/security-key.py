#!/usr/bin/python3 -IB
# SPDX-License-Identifier: MIT
"""Run Linux-PAM with a private service directory and synthetic credentials."""
import os
import sys
import subprocess
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "security-key"))
import setup

if not os.geteuid():
    raise SystemExit("Run the tests as a normal user.")
user = "demo"
with tempfile.TemporaryDirectory() as work:
    root = Path(work)
    module = root / "choice.so"
    check = root / "check"
    setup.compile_c("pam_sunlit_choice", module)
    setup.compile_c("check", check)
    # Mock only the password verifier, requiring a nonempty synthetic reply.
    (root / "mock.c").write_text("""
#include <security/pam_ext.h>
#include <security/pam_modules.h>
#include <string.h>
PAM_EXTERN int pam_sm_authenticate(pam_handle_t *h, int f, int n, const char **args) {
    const char *t = NULL;
    if (n && !strcmp(args[0], "ignore")) return PAM_IGNORE;
    return pam_get_authtok(h, PAM_AUTHTOK, &t, NULL) == PAM_SUCCESS &&
           t && !strcmp(t, "dummy") ? PAM_SUCCESS : PAM_AUTH_ERR;
}
PAM_EXTERN int pam_sm_setcred(pam_handle_t *h, int f, int n, const char **args) {
    return PAM_SUCCESS;
}
""")
    mock = root / "mock.so"
    subprocess.run(["cc", "-shared", "-fPIC", root / "mock.c", "-o", mock, "-lpam"], check=True)
    permit, deny = "pam_permit.so", "pam_deny.so"

    def case(label, expected, key, typed=False, account=user, selector=module, blocked=False,
             password=mock, service="sddm"):
        rule = f"auth [success=ok default=die] {key}"
        branch = setup.key_stack(rule)
        # Never consult real user policies, lockout counters or system passwords.
        branch = [line if line == rule else f"auth requisite {permit}" for line in branch]
        if blocked:
            branch[2] = f"auth requisite {deny}"
        if service == "sddm":
            (root / "system-login").write_text(f"auth required {password}\n")
            rules = setup.sddm_rules(user, selector, branch).replace("pam_faillock.so authsucc", permit)
            rules += "auth include system-login\n"
        else:
            rules = "\n".join(branch) + "\n"
        (root / service).write_text(rules)
        cmd = [check, root, service, account] + (["typed"] if typed else [])
        result = subprocess.run(cmd, timeout=5).returncode
        if result != expected:
            raise AssertionError(f"{label}: wanted {expected}, got {result}")
        print("PASS", label, flush=True)

    case("SDDM touch verified", 0, permit)
    case("empty input alone denied", 1, deny)
    case("ignored key result denied", 1, str(mock) + " ignore")
    case("unavailable key module denied", 2, root / "absent.so")
    case("key failure cannot fall through", 1, deny, password=permit)
    case("wrong account cannot use the key", 1, permit, account="other")
    case("locked account denied", 1, permit, blocked=True)
    case("password when key absent", 0, deny, typed=True)
    case("typo cannot select key", 1, permit, typed=True, password=deny)
    case("another user's password", 0, deny, typed=True, account="other")
    case("password without selector", 0, deny, typed=True, selector=root / "missing.so")
    case("password without pam-u2f", 0, root / "missing.so", typed=True)
    case("empty input without selector", 1, permit, selector=root / "missing.so")
    case("KDE verified", 0, permit, service="kde-u2f")
    case("KDE missing key", 1, deny, service="kde-u2f")
    case("KDE ignored key result", 1, str(mock) + " ignore", service="kde-u2f")
    if Path("/usr/lib/security/pam_u2f.so").is_file():
        # With no mapping for this account pam-u2f must fail before touching USB.
        (root / "keys").write_text("")
        import pwd
        local = pwd.getpwuid(os.getuid()).pw_name
        real = setup.key_rule("pam://test", root / "keys", None)
        case("native pam-u2f with no mappings", 1, real.split("] ", 1)[1], service="kde-u2f", account=local)

    # Stage the administrative transaction as this user in a private directory.
    from unittest.mock import patch
    import pwd
    account = pwd.getpwuid(os.getuid())
    login = account.pw_name
    setup.PAM = root / "pam.d"
    setup.PAM.mkdir()
    setup.KEYS = root / "mapping"
    setup.CONF = root / "config"
    setup.MODULE = root / "module.so"
    setup.THEME = root / "theme.conf.user"
    setup.STATE = root / "backup"
    for name, content in setup.EXPECTED.items():
        (setup.PAM / name).write_text("#%PAM-1.0\n" + content + "\n")
    setup.THEME.write_text("[General]\nbackground=local.png\n")
    sddm = setup.PAM / "sddm"
    before = sddm.read_bytes()
    src = setup.THEME.read_bytes()
    origin = "pam://sunlit-" + 32 * "a"
    sample = login + ":dGVzdA==,dGVzdA==,es256,+presence"
    for invalid in (sample + "+pin", sample.replace("+presence", ""), sample + "\n" + sample):
        try:
            setup.registration(login, origin, invalid)
            raise AssertionError("Accepted unexpected registration")
        except ValueError:
            pass
    print("PASS reject wrong registration policy")
    if not Path("/usr/lib/security/pam_u2f.so").is_file():
        sys.exit(0)
    atomic = setup.atomic

    def fail_once(path, data, *args):
        if path == sddm and data != before:
            raise OSError("Simulated write failure")
        atomic(path, data, *args)

    with patch.object(setup, "atomic", fail_once):
        try:
            setup.install(login, origin, sample)
            raise AssertionError("Did not fail")
        except OSError as e:
            assert str(e) == "Simulated write failure"
    assert before == sddm.read_bytes() and src == setup.THEME.read_bytes()
    assert not any(p.exists() for p in (setup.STATE, setup.KEYS, setup.MODULE, setup.CONF, setup.PAM / "kde-u2f"))
    print("PASS rollback after SDDM write failure")
    sddm.write_bytes(before + b"AUTH required pam_deny.so\n")
    try:
        setup.check_stack()
        raise AssertionError("Accepted customized login policy")
    except ValueError:
        pass
    sddm.write_bytes(before)
    setup.install(login, origin, sample)
    assert setup.KEYS.stat().st_mode & 0o777 == 0o640
    assert b"auth include system-login" in sddm.read_bytes()
    assert "securityKeyUser=" + login in setup.THEME.read_text()
    assert "pinverification=0" in (setup.PAM / "kde-u2f").read_text()
    setup.restore()
    assert before == sddm.read_bytes() and src == setup.THEME.read_bytes()
    setup.install(login, origin, sample)
    setup.THEME.write_text(setup.THEME.read_text().replace("local.png", "new.png"))
    setup.MODULE.unlink()
    setup.restore()
    assert "securityKeyUser" not in setup.THEME.read_text() and "new.png" in setup.THEME.read_text()
    assert before == sddm.read_bytes() and not setup.KEYS.exists()
    print("PASS policy checks, scoped install, restoration and wallpaper preservation")

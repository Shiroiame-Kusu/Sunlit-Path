# 用安全密钥解锁 KDE 和登录 SDDM

适用于本项目测试的 CachyOS、Plasma 6.8.4、SDDM 0.21 和标准 Arch PAM 验证栈。配置面向一个普通本地账号和一把支持 FIDO2 ES256 的密钥。已用 ACS PocketKey+ II 完成登记和独立 PAM 验证。

**按一下按钮即可登录，任何拿到已登记密钥的人都能使用这个账号。** 系统密码仍可独立登录。离开时带走密钥。如果希望必须同时验证密码或 PIN，请勿执行下面的启用命令。

## 日常使用

- **KDE 锁屏** 在密码框下选择钥匙图标。出现按键提示后按一下实体按钮，不用等指示灯。KDE 会记住上次成功使用的方式。没有插入密钥时，插入后按回车重试，或按 Esc 切回密码。取消后部分设备要等上一笔请求超时才能再次响应。
- **SDDM 登录** 选择账号和桌面会话，点钥匙图标，或在空密码框按回车。看到提示后按一下实体按钮。输入非空密码会走系统原来的验证流程。SDDM 0.21 没有取消验证的主题接口，正在等待按键时可以拔出密钥或等请求结束，再输入密码。
- 安全密钥不能解密需要登录密码的 KWallet，进入桌面后钱包可能另行提示输入密码。开机时的磁盘解密也不受此设置影响。

## 启用

先确认系统密码可以从备用终端登录。使用当前桌面账号运行脚本，保留一个已登录的会话。安装依赖需要管理员权限。请先审阅安装脚本和 PAM 规则，尤其是使用自定义验证策略的机器。

```sh
sudo pacman -S --needed pam-u2f gcc python
./security-key/setup.py check
./security-key/setup.py enable-touch
```

只连接要登记的密钥。首次设置有两个独立的按键提示。第一次由 [pamu2fcfg](https://developers.yubico.com/pam-u2f/Manuals/pamu2fcfg.1.html) 创建本机专用的非驻留凭据，第二次在临时 PAM 服务里验证该凭据。部分硬件在登记时会要求 PIN，只在本机的工具提示中输入。验证通过后再授权安装。脚本更新两套主题、保留个人壁纸，不重启 SDDM，不自动锁屏。

再次运行 `./security-key/setup.py check` 会检查本机配置和文件权限，不执行登录。不要把映射文件、个人截图或备份提交到仓库。

## 验证流程

- KDE 通过 [Universal2Factor](https://github.com/KDE/kscreenlocker/blob/v6.8.4/greeter/pamauthenticatormodel.cpp) 调用单独的 `/etc/pam.d/kde-u2f`。原来的密码服务保持独立。
- [SDDM 0.21](https://github.com/sddm/sddm/blob/v0.21.0/src/daemon/Display.cpp#L492-L501) 只传递一份口令。安装器在 `/etc/pam.d/sddm` 的原有验证栈前添加选择规则。[选择模块](../security-key/pam_sunlit_choice.c) 仅检查指定账号是否提交了空字符串，不记录或复制口令，也不能授予登录权限。其余请求沿用 `system-login`，输错密码不会触发按键验证。
- 两条密钥路径保留 shell、禁止登录和账号锁定检查，必须通过 [pam-u2f](https://developers.yubico.com/pam-u2f/Manuals/pam_u2f.8.html) 的签名和用户在场验证。不能只靠空输入登录。注册映射保存在 `/etc/security/sunlit-path-u2f.keys`，由 root 管理，允许用户主组读取。安装器使用独立的 `/etc/security/sunlit-path-u2f.conf` 和 `/usr/local/lib/pam_sunlit_choice.so`。
- 安装器不更改 `system-auth`、`system-login`、sudo、SSH 或磁盘加密。它会拒绝已有的安全密钥服务或不匹配的 PAM 验证栈。升级 SDDM、PAM 或 Plasma 后请复查配置。主题里的按钮只负责请求验证，隐藏按钮不会撤销密钥。

## 撤销和恢复

密钥丢失时，用密码登录并立即撤销。以登记时的账号运行下面的命令，必要时可以先用 Ctrl+Alt+F3 切到备用终端。

```sh
./security-key/setup.py disable
```

此操作恢复 SDDM 原始配置，删除专用密钥服务、映射和选择模块，关闭 KDE 的密钥选项。它保留主题及密钥上的其他凭据。若还要移除主题，请先撤销密钥，再执行主题还原命令。

备份路径为 `/var/lib/sunlit-path/security-key/`。如果脚本检测到系统设置在安装后被改写，会停止自动恢复。此时请在已登录的终端中对照 `sddm.before` 与当前的 `/etc/pam.d/sddm`，保留发行版的后续安全更新。

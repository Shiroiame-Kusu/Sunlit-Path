# Sunlit Path 2

KDE Plasma 锁屏与 SDDM 登录主题。两个界面共用接近 macOS Sequoia 的布局，显示居中的日期、大号时钟、圆形头像、用户名和半透明密码框。

![在红杉林背景上运行的 Sunlit Path 登录预览](sddm-theme/preview.png)

## 先看效果

要求 Qt 6.8 或更新版本、Qt Quick Controls 和 Qt Quick Effects。请保留仓库里的两个 `Sunlit` 符号链接。预览程序独立运行，不会锁屏，也不向系统认证服务发送输入。

```sh
qml6 Preview.qml
qml6 Preview.qml -- --login
qml6 Preview.qml -- --methods --caps
qml6 Preview.qml -- --login --wallpaper file:///path/to/background.jpg
```

预览用虚拟用户和模拟电量，输入 `demo` 可退出，其他输入会显示失败动画。不要在预览程序输入真实密码。实际登录与解锁依赖 SDDM 和 KScreenLocker。

## 安装与更新

在 CachyOS 上针对 Plasma 6.8.4、SDDM 0.21 和 Qt 6.12 测试。安装会更改系统的登录或锁屏界面。已提供文件级备份和还原。请先检查安装计划，确保自己能通过备用终端登录。

```sh
./install-lockscreen.sh --dry-run
./install-lockscreen.sh --both
```

- 只更新锁屏用 `--kde`，只更新登录页用 `--sddm`。默认安装两者。安装脚本在需要时调用 sudo。
- KDE 6.8 的默认桌面外壳从 `/usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/` 加载锁屏。脚本替换该目录中的 `LockScreenUi.qml` 并安装 `Sunlit/`，保留系统的 `LockScreen.qml`、`PasswordSync.qml` 等。使用其他 ShellPackage 时请勿直接套用。Plasma 软件包升级后可能需要重新安装。
- SDDM 文件位于 `/usr/share/sddm/themes/sunlit-path/`。如果之前没有使用本主题，需在系统设置的登录屏幕中选中 Sunlit Path。安装保留已有 `theme.conf.user` 和壁纸，不切换登录管理器或认证策略，不会注销用户、重启服务或自动锁屏。
- 锁屏在下一次载入时生效。SDDM 在下次正常注销或重启时载入。切勿为了看效果在工作会话中重启 SDDM。

## 使用

日期和时间在上方，账户位于底部中央。支持中文和英文文案、24 小时时钟、Caps Lock 提示、输入时出现的提交按钮及验证失败反馈。按钮按当前系统能力显示。网络和电池信息来自本机，数据不可用时隐藏。软件渲染保留可读的半透明输入框。

**SDDM** 可通过头像、用户名或右下角切换账户，也可选择其他用户手动输入名称。有多个可用桌面时左下角显示会话菜单。右上角提供可用的键盘布局、虚拟键盘和电源操作，关机或重启需再次确认。

**KDE** 使用系统锁屏壁纸和账号。可切换的方法来自 KScreenLocker，包含系统已启用且可用的安全密钥等认证方式。密码或 PIN 仅提交给当前原生认证流程。错误延时由 PAM 的反馈决定。切换方法、暂停和认证结束时会清除相应输入。

安装主题不会注册通行密钥或启用 PAM 模块。SDDM 的 `allowEmptySubmission=true` 允许在空输入框按回车发起原生认证，由 PAM 决定结果。可在 `theme.conf.user` 的 `[General]` 中设为 `false` 禁止这种提交。SDDM 0.21 不支持独立的多轮 PIN 输入界面。不要把钥匙 PIN 当作系统密码输入。

### 可选的安全密钥登录

在 CachyOS 上可以单独[启用或撤销 KDE 和 SDDM 的按键认证](docs/security-key.md)。启用后，在密码框下面点钥匙图标，看到提示后按一下实体按钮。SDDM 也可以在空密码框按回车。KDE 按 Esc 可切回密码。

**持有这把密钥的人就能登录此账号。** 此方式不要求密钥 PIN，也不要求同时提供系统密码。建议随身带走密钥。普通安装和还原主题都不会更改这项认证策略。

## 多屏尺寸

SDDM 和 KDE 锁屏分别使用各自窗口所在屏幕的 [Qt 逻辑像素密度](https://doc.qt.io/qt-6/qscreen.html#physicalDotsPerInch-prop)，不会改动桌面设置。参照 [macOS 的点和像素分离](https://developer.apple.com/library/archive/documentation/GraphicsAnimation/Conceptual/HighResolutionOSX/Explained/Explained.html)，以 [27 英寸 Studio Display](https://support.apple.com/en-ke/111890) 在 2 倍缩放时每英寸约 109 个逻辑单位为设计基准。这是 Sunlit Path 的近似规则，具体尺寸由主题定义。

在 1 倍基准下，时钟字号为 120，头像直径为 50，密码框为 168 × 28，输入字号为 13。高密度显示器按比例放大，已由系统放大的部分不会被重复计算。缩放限制在 1 至 2 倍之间，小屏幕另有限制。缺少有效的物理尺寸时回到 1 倍基准。显示器上报尺寸不准时，实际大小也会有偏差。

## 壁纸与资源

- SDDM 优先采用 `theme.conf.user` 中的 `background`。支持主题目录下的相对路径或登录服务可读取的本地文件。未设置或加载失败时使用 `shared/Redwoods.png`。设 `showClock=false` 可隐藏 SDDM 的日期和时钟。
- 锁屏壁纸由 KDE 系统设置管理。仓库示例没有打包个人壁纸、头像或认证数据。
- [Inter](https://github.com/google/fonts/tree/main/ofl/inter) 随附 [SIL Open Font License](shared/OFL.txt)。[备用红杉林壁纸](shared/Redwoods.png) 使用内置图片生成工具制作，[生成提示词](docs/wallpaper.md) 随项目保存。

## 还原

```sh
./install-lockscreen.sh --restore --both
```

也可单独还原 `--kde` 或 `--sddm`。需要时可在 Ctrl+Alt+F3 切到的终端登录，进入项目目录再执行上面的还原命令。备份保存在 `/var/lib/sunlit-path/before/`。重复安装未被外部修改的文件会保留首次备份。如果系统升级改写了目标，脚本会拒绝盲目还原。请检查变更，确认新版兼容后再重新安装，以当前系统文件为新基线。不要直接拿旧版 `lockscreen.orig` 覆盖整个系统目录。

## 离线测试

```sh
./tests/kde/run.sh
./tests/sddm.sh
./tests/install.sh
./tests/security-key.py
```

前两项使用模拟认证对象，覆盖凭据清空、切换输入方式、登录重试和会话选择。安装测试仅写临时目录，覆盖独立安装、更新、还原、系统文件变化、符号链接和写入失败回滚。手动验证可使用 `sddm-greeter-qt6 --test-mode --theme "$PWD/sddm-theme"` 和安装后的 `/usr/lib/kscreenlocker_greet --testing`。测试窗口中不要输入真实密码。

安全密钥测试以普通用户运行，在临时目录中用 Linux-PAM 和模拟凭据验证两种登录方式、缺少模块、认证失败和还原流程。无需插入密钥。

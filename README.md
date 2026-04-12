# Sunlit Path

macOS Sequoia 风格的 KDE Plasma 6 锁屏 & SDDM 登录主题。

## 特性

- macOS Sequoia 风格布局：顶部时钟、底部登录
- 毛玻璃密码输入框，Glow 文字特效
- 右上角电池 & WiFi 状态图标
- 入场动画（时钟下滑、登录上滑）
- 认证失败抖动 + 3 秒冷却
- Caps Lock 提示（带推挤动画）
- 多显示器支持（SDDM）

## 项目结构

```
contents/lockscreen/LockScreenUi.qml  # 锁屏 UI (Super+L)
sddm-theme/                           # SDDM 登录屏主题
├── Main.qml
├── metadata.desktop
└── theme.conf
Preview.qml                           # 预览 (qml6 Preview.qml, 密码: demo)
install-lockscreen.sh                  # 安装/更新锁屏
```

## 安装

### 锁屏 (Super+L)

```bash
./install-lockscreen.sh
```

首次运行会自动备份原始文件。更新后重新运行即可。

恢复默认：
```bash
sudo cp -a /usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen.orig/. \
           /usr/share/plasma/shells/org.kde.plasma.desktop/contents/lockscreen/
```

### SDDM 登录屏

```bash
sudo cp -r sddm-theme /usr/share/sddm/themes/sunlit-path
```

然后在系统设置 → 登录屏幕 (SDDM) 中选择 Sunlit Path。

## 预览

```bash
qml6 Preview.qml
```

输入 `demo` 模拟解锁成功，其他内容触发失败动画。

## 说明

- 左下角天气信息目前是按截图做的装饰性静态文案，方便后续替换成你自己的数据源。
- 电量显示使用 Plasma 的 `powermanagement` 数据源，位置在右上角，语义更接近 macOS 的状态区。
- 密码输入已经接到 `kscreenlocker` 的认证对象，回车或点击右侧圆形按钮即可解锁。
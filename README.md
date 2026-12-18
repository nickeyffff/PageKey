# PageKey

**只在指定 App 前台时，把 macOS 右侧的 Command / Option 临时变成 Page Up / Page Down。切走立刻恢复原样。**

零权限、零内核扩展、零第三方依赖。原本只是为了让「用 Mac 远程连 Windows 看股票」这件事顺手一点。

![platform](https://img.shields.io/badge/macOS-12%2B-blue)
![license](https://img.shields.io/badge/license-MIT-green)
![deps](https://img.shields.io/badge/dependencies-none-brightgreen)
![release](https://img.shields.io/github/v/release/nickeyffff/PageKey)

---

## 起因

我每天用 **Windows App**（原 Microsoft Remote Desktop）从 Mac 远程连一台 Windows 机器看股票。

行情页面需要不停地上下翻页，但这台 MacBook 没有独立的 Page Up / Page Down 键 —— 每次都得按 `Fn + ↑/↓`，两只手一起上，一天下来又累又慢。

低头一看键盘右下角：**右边的 Command 和 Option 在远程桌面里几乎从来用不到**，位置又刚好在方向键上方，手指不用移动。

于是有了这个工具：**只在 Windows App 位于前台时**，把这两个闲置的修饰键换成翻页键；一旦切走，立刻恢复成正常的 Command / Option，不影响任何系统快捷键。

它不是通用改键软件，只解决这一个小麻烦 —— 顺便，任何「某个 App 里需要另外一套键位」的场景也能用。

## 效果

| 场景 | 右 Command | 右 Option |
| --- | --- | --- |
| 目标 App 在前台（默认：Windows App） | `Page Up` | `Page Down` |
| 其他任何 App / 桌面 | 原样，正常的修饰键 | 原样 |

以上为默认绑定，可在设置中修改。

## 为什么不用现成方案

| 方案 | 问题 |
| --- | --- |
| 系统设置 → 修饰键 | 只能「修饰键 ↔ 修饰键」，映射不到 Page Up / Page Down |
| Karabiner-Elements | 功能最全、也能按 App 生效，但要装内核扩展 / 虚拟 HID 驱动，为两个翻页键来说太重 |
| CGEventTap 自研拦截 | 需要「辅助功能」授权；自签名程序的授权记录与二进制哈希绑定，每次重新编译都可能失效 |
| **PageKey（本项目）** | 用系统自带的 `hidutil` 在 App 切换瞬间改写 HID 映射，**完全不需要任何权限** |

## 原理

```
目标 App 激活  ──►  hidutil property --set '{"UserKeyMapping":[右⌘→PgUp, 右⌥→PgDn]}'
目标 App 失活  ──►  hidutil property --set '{"UserKeyMapping":[]}'          （恢复）
程序退出       ──►  同上，清空映射
```

`hidutil` 是 macOS 自带命令（`/usr/bin/hidutil`），直接在 HID 层重映射按键，所以不需要输入监控 / 辅助功能授权。它只有系统级粒度 —— PageKey 的价值就是**替你在正确的时机开关它**。

用到的 HID usage code：

| 键 | usage |
| --- | --- |
| Right Command | `0x7000000E7` |
| Right Option | `0x7000000E6` |
| Page Up | `0x70000004B` |
| Page Down | `0x70000004E` |

## 系统要求

- macOS 12 或更高（在 macOS 27 上验证通过）
- Xcode Command Line Tools（只要 `swiftc`，不需要完整 Xcode）

```bash
xcode-select --install   # 若尚未安装
```

## 安装

### 方式一：一键脚本（推荐）

```bash
curl -fsSL https://github.com/nickeyffff/PageKey/releases/latest/download/install.sh | bash
```

下载最新发布包 → 解压 → 装到 `~/Applications` → **移除 quarantine 隔离属性** → 本地重新签名。
全程不改系统设置、不装后台服务，装完双击即可用。

### 方式二：手动下载安装包

从 [Releases](https://github.com/nickeyffff/PageKey/releases) 下载 `PageKey.dmg`（或 `PageKey.app.zip`），
把 `PageKey.app` 拖进「应用程序」。

### 方式三：源码编译

```bash
git clone https://github.com/nickeyffff/PageKey.git
cd PageKey
make install
```

本机编译出的产物不带 quarantine 标记，**永远不会被 Gatekeeper 拦**，只是需要装 Xcode Command Line Tools。

### 关于「自己打包的应用下载后打不开」

这是 macOS 的 Gatekeeper 机制，不是程序坏了。诚实地列清楚：

| 现象 | 真正原因 | 解决 |
| --- | --- | --- |
| 「已损坏，无法打开，应移到废纸篓」 | 从网络下载的 app 带 `com.apple.quarantine` 扩展属性，且没有 Apple 公证签名 | 用**方式一**；或终端 `xattr -dr com.apple.quarantine /Applications/PageKey.app` |
| 「无法验证开发者」 | 同上（未公证） | 右键点 app → 打开 → 再点「打开」；或到「系统设置 → 隐私与安全性」底部点「仍要打开」 |
| 双击毫无反应 | 可执行文件签名失效 | 用方式一（会本地重签）；或 `codesign --force --sign - /Applications/PageKey.app` |

**为什么不做公证**：走 Apple 公证需要 Developer ID 证书（Developer Program，99 美元/年）并把产物送 Apple 服务器扫描。对一个几百行的键位小工具来说不值当，所以选择：**下载版首次打开手动放行一次，或用一键脚本自动处理**。

## 使用

### 界面

- **每次手动打开 PageKey** 都会显示设置窗口，并载入上次保存的配置。点击 **OK** 保存并收起窗口，PageKey 继续在后台运行。取消或关闭窗口会放弃本次修改。
- **菜单栏图标**默认隐藏。PageKey 运行时，再次双击 PageKey.app 就能修改设置或退出。开启图标后也可以从菜单栏选择「设置…」。
- **目标程序**支持一次选取多个 .app，默认是 Windows App。只有列表中的程序位于前台时才启用绑定。
- **按键绑定**由所有目标程序共用。每行从左到右选择一个原按键和一个目标键，支持修饰键、方向键、翻页键和 F1–F12 等单键。清空任一列表可暂停改键。
- **提示条**可以预览，也可以分别控制是否显示、切走时是否提示。恢复默认后需点 OK 保存。

### 命令行

```bash
.build/pagekey com.microsoft.rdc.macos        # 指定目标 App
.build/pagekey com.apple.Terminal com.foo.bar  # 多个 App 共用同一套映射
.build/pagekey --quiet                        # 使用保存的配置，静默启动
.build/pagekey com.microsoft.rdc.macos --no-hud # 不弹切换提示条
.build/pagekey --list                          # 查当前前台 App 的 bundle id
.build/pagekey --reset                         # 清空全局映射，恢复正常
.build/pagekey --version
```

| 参数 | 说明 |
| --- | --- |
| `bundle-id ...` | 目标 App，可多个；省略时使用保存的列表，初始值为 `com.microsoft.rdc.macos`（Windows App） |
| `--quiet` | 启动时不显示设置窗口。命令行指定目标程序时也会静默启动 |
| `--no-hud` | 不显示切换提示条（等价于关掉菜单里的「显示切换提示条」） |
| `--reset` | 清除全局键位映射 |
| `--list` | 打印当前前台 App 及其 bundle id |
| `--version` / `-h` | 版本 / 帮助 |

### 换目标 App

```bash
cd /Applications   # 或切到你想要的 App
~/Applications/PageKey.app/Contents/MacOS/pagekey --list
# 前台 App: Notion  bundle id: notion.id
```

然后用固定参数重新启动：

```bash
~/Applications/PageKey.app/Contents/MacOS/pagekey --quiet notion.id
```

### 开机自启

系统设置 → 通用 → 登录项与扩展 → 添加 `PageKey.app`。

作为登录项自动启动时，PageKey 在后台运行。需要修改设置时，双击 PageKey.app。

## 已知局限

- **全局 HID 层**：映射是系统级的，切换 App 那一瞬间有毫秒级窗口，理论上可能漏到前后台之间的一次按键。
- **异常退出**：被 `kill -9` 时来不及清理，映射会残留。下次启动会自动清空，也可随时 `--reset` 或 `make reset` 手动恢复。正常退出（⌘Q、菜单退出、SIGTERM）都会清理。
- **右 Command 不再是修饰键**：生效期间无法用它组合快捷键（左 Command 正常可用）。
- **翻页语义随 App 而异**：浏览器 / 预览里是滚动一页，部分编辑器里是移动光标，这与 `Page Up` 键本身的系统行为一致，不是 PageKey 的取舍。
- **与其他改键工具冲突**：`hidutil` 的 `UserKeyMapping` 是单一属性，与 Karabiner 等工具同时使用会互相覆盖。

## 卸载

```bash
cd PageKey
make uninstall    # 删除 App 并清空映射
```

## 开发

```bash
make build    # 只编译 .build/pagekey
make app      # 打包 .build/PageKey.app（ad-hoc 签名）
make install  # 装到 ~/Applications
make reset    # 清空映射
make clean
```

```
PageKey/
├── Sources/PageKey/main.swift    # 生命周期、菜单、提示条与改键
├── Sources/PageKey/Settings.swift # 设置窗口、配置存储与按键映射
├── Resources/
│   ├── Info.plist                # app bundle 元信息
│   └── AppIcon.icns              # 图标（由 Scripts/make_icon.swift 生成）
├── Scripts/make_icon.swift       # 用 Core Graphics 画图标，改配色后重新生成即可
├── Makefile
└── .github/workflows/build.yml   # CI：编译 + 产物上传
```

重新生成图标：

```bash
swiftc -O Scripts/make_icon.swift -o /tmp/mkicon && /tmp/mkicon /tmp/icon.png
# 再按 16/32/64/128/256/512(+@2x) 导出 iconset，iconutil -c icns 打包
```

代码结构：`HUD`（浮动提示条）→ `AppDelegate`（前台监听、hidutil 调用、菜单栏、弹窗）→ 入口（参数解析、单实例保护）。

## License

[MIT](LICENSE)

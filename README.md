# PageKey

[![最新版本](https://img.shields.io/github/v/release/nickeyffff/PageKey?label=Release)](https://github.com/nickeyffff/PageKey/releases/latest)
![macOS 12+](https://img.shields.io/badge/macOS-12%2B-555)
[![MIT License](https://img.shields.io/badge/License-MIT-blue)](LICENSE)

PageKey 是一款 macOS 键盘映射工具。切换到指定应用时，PageKey 自动启用自定义按键绑定。切换到其他应用时，按键恢复原有功能。

默认配置适用于 Windows App 远程桌面。在没有独立翻页键的 Mac 键盘上，按右侧 `⌘ Command` 可以向上翻页，按右侧 `⌥ Option` 可以向下翻页。

**[下载 DMG](https://github.com/nickeyffff/PageKey/releases/latest/download/PageKey.dmg)** · [下载 ZIP](https://github.com/nickeyffff/PageKey/releases/latest/download/PageKey.app.zip) · [版本说明](https://github.com/nickeyffff/PageKey/releases/latest)

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/images/settings-dark.png">
    <img src="docs/images/settings-light.png" width="544" alt="PageKey 设置窗口，展示菜单栏和提示条开关、Windows App 以及两条默认翻页绑定">
  </picture>
</p>

## 安装

预编译安装包适用于搭载 **Apple 芯片** 的 Mac，要求 **macOS 12 或更高版本**。安装时无需开发工具。Intel Mac 用户可参考[从源码构建](#从源码构建)。

1. 下载并打开 `PageKey.dmg`，或解压 `PageKey.app.zip`。
2. 将 `PageKey.app` 拖入「应用程序」文件夹。升级前请先退出正在运行的 PageKey。
3. 双击 PageKey 打开设置窗口。

发布包使用临时签名（ad hoc），未经 Apple 公证。首次打开时，macOS 可能提示无法验证开发者。可使用同一版本发布页提供的 `SHA256SUMS` 核对文件完整性，或从源码构建。

<details>
<summary>使用安装脚本</summary>

[安装脚本](install.sh) 会下载最新的 ZIP 包，替换 `~/Applications/PageKey.app`，移除该应用的隔离属性并在本机重新签名。请先检查脚本内容，确认后再执行。

```bash
curl -fL https://github.com/nickeyffff/PageKey/releases/latest/download/install.sh -o pagekey-install.sh
less pagekey-install.sh
bash pagekey-install.sh
```

</details>

## 配置按键

1. 在 **目标程序** 中点击「添加程序」，选择一个或多个应用。使用 Windows App 默认配置时可跳过此步。
2. 在 **按键绑定** 中，左侧选择原按键，右侧选择映射后的按键。所有目标程序共用同一套绑定。
3. 点击 **OK** 保存设置并收起窗口。PageKey 会继续在后台运行。切换到目标程序即可使用新键位。

| 默认按键 | Windows App 位于前台时 | 其他应用位于前台时 |
| --- | --- | --- |
| 右侧 `⌘ Command` | `Page Up`（向上翻页） | `Command` |
| 右侧 `⌥ Option` | `Page Down`（向下翻页） | `Option` |

支持修饰键、方向键、翻页键、F1–F12 等单键映射。每个原按键只能绑定一次，且不能映射到自身。绑定生效后，原按键会失去原有功能。例如，使用默认配置时，可以用左侧 Command 键执行快捷键。

## 后台运行

- **重新打开设置**　双击 PageKey 即可查看或修改已保存的配置。菜单栏图标默认隐藏，可在设置中开启。
- **切换提示**　可预览提示条，也可选择在进入或离开目标程序时显示提示。
- **暂停映射**　清空目标程序或按键绑定列表，点击「OK」保存。点击「恢复默认」后也需保存才会生效。
- **登录时启动**　在 macOS 的「登录项」中添加 `PageKey.app`。作为登录项启动时，PageKey 在后台运行。
- **退出与卸载**　在设置窗口点击「退出 PageKey」。如需卸载，请将应用移到废纸篓，并移除已添加的登录项。

## 映射范围与故障排查

PageKey 监听前台应用的变化，通过 macOS 自带的 `hidutil` 设置系统级 `UserKeyMapping`，无需安装键盘驱动。切换应用与更新映射之间可能存在短暂延迟。

> [!IMPORTANT]
> PageKey 启动、离开目标程序和正常退出时会清空系统的 `UserKeyMapping`。这会影响其他工具设置的同类映射，建议避免同时使用多个修改此属性的工具。

如果 PageKey 异常退出后按键未恢复，重新打开 PageKey 即可清除残留映射。也可以在 PageKey 已退出的情况下使用 `--reset`。

## 命令行

以下示例假设 PageKey 安装在 `~/Applications`。若使用系统的「应用程序」文件夹，请将路径改为 `/Applications/PageKey.app/Contents/MacOS/pagekey`。

```bash
PAGEKEY="$HOME/Applications/PageKey.app/Contents/MacOS/pagekey"
"$PAGEKEY" --version
"$PAGEKEY" --list
"$PAGEKEY" com.apple.Terminal com.microsoft.rdc.macos --no-hud
```

| 参数 | 说明 |
| --- | --- |
| `bundle-id ...` | 指定一个或多个目标应用的 Bundle ID 并静默启动。省略时使用已保存的列表 |
| `--quiet` | 使用已保存的配置在后台启动 |
| `--no-hud` | 本次启动关闭切换提示条 |
| `--list` | 输出当前前台应用的名称和 Bundle ID |
| `--reset` | 清空系统级按键映射后退出 |
| `--version`、`--help` | 显示版本号或帮助信息 |

## 从源码构建

需要安装 Xcode 命令行工具或 Xcode。默认按本机处理器架构编译。

```bash
git clone https://github.com/nickeyffff/PageKey.git
cd PageKey
make test     # 运行配置和映射测试
make app      # 生成 .build/PageKey.app
make install  # 安装到 ~/Applications
```

## 许可证

PageKey 采用 [MIT 许可证](LICENSE)。

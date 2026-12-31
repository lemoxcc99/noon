<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/noon-dark.png">
    <img src="docs/assets/readme/noon-light.png" width="376" alt="Noon">
  </picture>
</h1>

<p align="center">
  <strong>原生 macOS 菜单栏工具箱</strong><br>
  从菜单栏切换耳机聆听模式、保持 Mac 唤醒，随时查看系统负载。
</p>

<p align="center">
  <a href="https://github.com/lemoxcc99/noon/releases/latest"><strong>下载 Mac 版</strong></a> ·
  <a href="#安装">安装</a> ·
  <a href="#聆听模式">聆听模式</a> ·
  <a href="#保持唤醒">保持唤醒</a> ·
  <a href="#系统监控">系统监控</a> ·
  <a href="#隐私">隐私</a> ·
  <a href="README.md">English</a>
</p>

<p align="center">
  <img src="docs/assets/readme/zh-Hans/noise-cancellation.png" width="338" alt="深色外观下的 Noon 菜单栏面板，已选中降噪">
  &nbsp;
  <img src="docs/assets/readme/zh-Hans/transparency.png" width="338" alt="浅色外观下的 Noon 菜单栏面板，已选中通透">
</p>

<p align="center">
  <kbd>⌃ Control</kbd> + <kbd>⇧ Shift</kbd> + <kbd>N</kbd>
</p>

## 安装

需要一台搭载 **Apple 芯片**的 Mac，系统版本为 **macOS 15 或更高版本**。使用「聆听模式」还需要兼容的蓝牙耳机。

1. 在[最新版本](https://github.com/lemoxcc99/noon/releases/latest)中下载文件名以 `-arm64.dmg` 结尾的安装包。
2. 打开磁盘映像，把 **Noon** 拖到「应用程序」。推出磁盘映像后，从「应用程序」打开 **Noon**。屏幕顶部的菜单栏会出现 Noon 图标。
3. 使用「聆听模式」时，将耳机选为 Mac 的声音输出，按 **⌃⇧N** 切换模式。

**首次打开时若提示「Apple 无法验证」**，先点「完成」。当前版本使用临时签名，尚未经过 Apple 公证。仅在确认下载来源可信后，前往「系统设置 → 隐私与安全性」，在「安全性」下找到 Noon，点「仍要打开」并确认。该选项在尝试打开后约一小时内可用。详见 [Apple 的操作说明](https://support.apple.com/zh-cn/guide/mac-help/mh40616/mac)，也可以[从源码构建](#从源码构建)。

## 聆听模式

开着降噪时，如果有人走到桌边跟你说话，按 **⌃⇧N** 就能切到通透。聊完再按一次，回到降噪。Noon 会短暂显示切换后的模式，你可以留在原来的应用里继续打字。

- **直接选模式**。点按菜单栏的 Noon 图标，选择「降噪」或「通透」。macOS 确认切换后，选项旁会出现对勾。也可以右键点按图标，直接从菜单中选择。
- **从关闭或自适应模式开始**。第一次按快捷键会打开降噪，之后每按一次就在降噪与通透之间切换。
- **更改快捷键**。点按面板上的键帽，或打开「设置 → 快捷键」，录制一组包含 Control 或 Command 的组合键。按 Esc 取消，按 Delete 清除。点「恢复默认」即可改回 ⌃⇧N。

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/zh-Hans/settings-dark.png">
    <img src="docs/assets/readme/zh-Hans/settings-light.png" width="696" alt="聆听模式设置，工具已启用，全局快捷键为 Control Shift N">
  </picture>
</p>

在「设置 → 工具管理」中停用「聆听模式」后，Noon 会释放快捷键，停止监听音频输出变化。下次启用时，原来的快捷键仍然保留。要完全退出 Noon，点按面板底部的「退出」。

## 保持唤醒

在[从源码构建](#从源码构建)的版本中，按 **⌃⇧K** 可以让 Mac 保持唤醒 1 小时，再按一次即可结束。在「设置 → 保持唤醒」中可以修改默认时长和快捷键。

从面板顶部切到「保持唤醒」，点选时长立即开始。选择 **∞** 可持续到手动关闭，选择「直到…」可指定结束时间。收起面板或按 **Control + Tab** 切换工具后，计时仍会继续，标签上的绿点表示正在运行。

屏幕默认可以熄灭，需要时可打开「唤醒期间保持屏幕常亮」。计时结束、停用工具或退出 Noon，系统就会恢复原有的闲置睡眠策略。合盖和手动睡眠仍由 macOS 控制。

## 系统监控

在[从源码构建](#从源码构建)的版本中，点按面板顶部的芯片图标，或在面板中按 **⌘K** 搜索「系统监控」。这里显示 CPU 和 GPU 的占用率与温度、内存用量与压力，以及 Mac 的运行时长。将指针移到任意曲线上，即可对比近一分钟内同一时刻的三项占用率。

仅在监控页打开时采样。暂停或缺测的时段会留空。温度和 GPU 读数取决于机型和驱动支持，记录只保存在本机内存中。

## 通用设置

打开「设置 → 通用」即可调整以下选项。

- **登录时启动**默认关闭。开启后，每次登录 Mac，Noon 会自动在菜单栏运行，不打开窗口。如果 macOS 要求批准，点按「打开登录项…」并允许 Noon 启动。
- **界面语言**可选「跟随系统」「简体中文」或「English」。
- **外观**可选「跟随系统」「浅色」或「深色」。语言和外观只对 Noon 生效，更改后立即应用，重启后保留。

在普通桌面上打开设置时，Noon 会出现在程序坞，屏幕左上角会显示应用菜单。按 **⌘M** 最小化窗口，按 **⌘W** 关闭当前窗口。关掉最后一个窗口后，Noon 继续在菜单栏运行。

## 我的耳机能用吗？

Noon 通过 Core Audio 控制当前选作声音输出的蓝牙耳机。要用快捷键来回切换，macOS 需要能读取当前模式，并允许切换到降噪和通透。有些耳机只能通过机身按键或配套应用切换模式。兼容性还取决于 macOS 版本、驱动和耳机固件。

| 遇到的情况 | 可以怎么做 |
| --- | --- |
| 提示连接耳机 | 连接耳机，再到控制中心把它选为声音输出。 |
| 提示模式只读或不支持切换 | 先试试能否在 macOS 中切换。如果驱动没有向 Noon 开放控制，请使用耳机上的按键。 |
| 快捷键被占用或不可用 | 到「设置 → 快捷键」换一组组合键。 |

[反馈兼容性问题](https://github.com/lemoxcc99/noon/issues)时，请附上耳机型号、macOS 版本和 Noon 显示的提示。请勿公开序列号或带有个人信息的设备名称。

## 隐私

Noon 在本机读取声音输出设备的名称、支持的功能和当前聆听模式。它不会录制麦克风音频、自动连接耳机或更改声音输出。全局快捷键由 macOS 注册，只有在设置窗口中录制新快捷键时，Noon 才会读取你要绑定的按键。

偏好设置保存在你的 Mac 上。使用 Noon 无需账号，应用不会发送网络请求或收集使用统计。

## 从源码构建

需要 Swift 6 工具链及 macOS 15 或更高版本的 SDK。工程使用 Swift Package Manager 和 Apple 系统框架，无需安装第三方包。

```sh
git clone https://github.com/lemoxcc99/noon.git
cd noon
swift test
./Scripts/bundle-app.sh
open "build/Noon Dev.app"
```

也可以直接[下载源码 ZIP](https://github.com/lemoxcc99/noon/archive/refs/heads/main.zip)，解压后进入项目目录，执行上面的最后三条命令。

运行 `./Scripts/bundle-app.sh --release` 可以生成 `build/Noon.app`。开发版和正式版分别保存偏好，运行其中一个前请先退出另一个，以免争用快捷键。工程结构和桌面测试步骤见[贡献指南](CONTRIBUTING.md)。

## 致谢与许可

温度测点映射参考了 [Stats](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift) 和 Vorssaint。工具注册与菜单栏交互参考了 [Vorssaint](https://github.com/vorssaint/vorssaint-utils)。聆听模式的实现参考了 [pods-control 的 Core Audio 记录](https://github.com/raulgg/pods-control/blob/7c413b6436b6359a4d8156271905338a949545b3/docs/adr/0001-route-aware-listening-mode-control.md)。

Noon 源代码采用 [GNU 通用公共许可证第 3 版或任何后续版本](LICENSE)（`GPL-3.0-or-later`）。该许可不授予 Noon 名称和标志的商标使用权。

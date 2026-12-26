# Noon

Noon 是一款原生 macOS 菜单栏工具箱。第一个工具「聆听模式」让你在当前应用中按 **⌃⇧N**（Control + Shift + N），在蓝牙耳机的降噪和通透之间切换。

## 使用

1. 连接耳机并将它设为 Mac 的声音输出。
2. 点按 Noon 菜单栏图标，选择「降噪」或「通透」。高亮立即跟随点击，系统确认后出现对勾。
3. 按 **⌃⇧N** 切换模式。从关闭或自适应模式开始时，第一次切到降噪。
4. 要更改、移除或恢复快捷键，点面板上的键帽，或打开「设置 → 快捷键」。如果默认组合已被占用，请改录其他按键。

未连接时，面板和快捷键都会提示先连接耳机。可在「设置 → 工具管理」中停用工具，释放按键并保留偏好。要完全退出 Noon，点面板底部的「退出」。

## 兼容性

- Apple Silicon Mac，macOS 15 或更高版本。界面支持简体中文和英语。
- 快捷键切换需要当前蓝牙音频输出向 macOS 提供降噪与通透两种模式，并允许写入。仅靠耳机自身的降噪功能无法确定兼容性。
- Noon 通过 Core Audio 读取驱动属性。此接口的聆听模式属性可能随系统、驱动或固件变化。遇到不支持或只读的设备，Noon 会提示原因。

## 从源码运行

需要 Swift 6 工具链和 macOS 15 或更高版本的 SDK。项目使用 Swift Package Manager 和系统框架，无需安装第三方包。在项目根目录运行以下命令。

```sh
swift test
./Scripts/bundle-app.sh
open "build/Noon Dev.app"
```

开发包默认使用本机临时签名。运行 `./Scripts/bundle-app.sh --release` 会生成独立使用偏好设置的 `build/Noon.app`。构建脚本不会上传或公证应用。两份应用同时运行时可能争用同一快捷键。

## 隐私

Noon 在本机读取音频输出名称、设备能力和当前模式。它不会采集麦克风音频、自动连接耳机或替你切换系统输出。工具开关与快捷键保存在本机。全局快捷键通过系统注册，录制新组合时只处理设置窗口内的按键。当前版本没有联网服务或使用统计。

## 开发与参考

[开发说明](CONTRIBUTING.md) 包含工程结构、桌面回归检查和真机测试的注意事项。

工具注册与菜单栏交互参考了 [Vorssaint](https://github.com/vorssaint/vorssaint-utils)。聆听模式属性的处理参考了 [pods-control 的 Core Audio 记录](https://github.com/raulgg/pods-control/blob/7c413b6436b6359a4d8156271905338a949545b3/docs/adr/0001-route-aware-listening-mode-control.md)。

## 许可

Noon 的源代码采用 [GNU 通用公共许可证第 3 版或任何后续版本](LICENSE)（`GPL-3.0-or-later`）。你可以选择遵循第 3 版或自由软件基金会发布的任何后续版本。

上述代码许可不授予 Noon 名称和标志的商标使用权。

# 开发 Noon

除另有说明外，提交的代码适用与项目相同的 [GPL-3.0-or-later](LICENSE) 许可证。新增源码文件请保留 `SPDX-License-Identifier: GPL-3.0-or-later` 标识，以及适用的版权声明。

## 工程结构

- [NoonCore](Sources/NoonCore/Audio) 负责读取音频输出、解析设备能力、切换并确认模式。测试可用替身替换硬件。
- [NoonApp](Sources/NoonApp) 用 AppKit 管理菜单栏、浮动面板和独立设置窗口，SwiftUI 渲染界面。
- [工具目录](Sources/NoonApp/Tools/ToolRuntime.swift) 统一管理内置工具的启停、当前选择和可见状态。新增工具时实现 `NoonTool`，在 [CompositionRoot](Sources/NoonApp/App/CompositionRoot.swift) 中注册工厂。可参考[聆听模式](Sources/NoonApp/Tools/ListeningModes/ListeningModesRegistration.swift)。
- [菜单栏图标](Sources/NoonApp/Resources/MenuBar) 由 SwiftPM 和打包脚本共用。应用图标来自 [noon.png](assets/brand/noon/noon.png)，界面标志的矢量原稿是 [noon.svg](assets/brand/noon/noon.svg)。

面板只放快捷操作，管理选项放入设置。为新工具选择唯一的稳定标识，保持偏好相互隔离。停用时释放热键和监听器。不要依赖设备名称判断硬件能力。

## 验证

提交前运行 `swift test` 和 `./Scripts/bundle-app.sh`。默认测试使用模拟设备。修改窗口、菜单或热键时，在已登录的 macOS 桌面会话中补充检查。

```sh
NOON_DESKTOP_TESTS=1 swift test --filter DesktopTests
NOON_TEST_LANGUAGE=zh-Hans ./Scripts/check-panel.sh
NOON_TEST_LANGUAGE=en ./Scripts/check-panel.sh
```

桌面测试会打开窗口、短暂注册热键并读取当前音频输出。面板检查使用隔离的偏好与模拟耳机，采集测试应用自己的窗口。需要保留截图时，将 `NOON_PREVIEW_DIR` 指向工作区外的临时目录。

**真机写入测试默认关闭。** 只在允许短暂切换已连接耳机时单独运行。先将支持两种模式的耳机设为系统输出，并切到降噪或通透。

```sh
NOON_LISTENING_MODES_ROUND_TRIP=1 swift test --filter ListeningModesHardwareTests
```

测试会尝试恢复初始状态。中断、断连或更换输出后，请核对实际模式。避免在 shell 配置中导出此变量，否则全量测试也会操作真实设备。

## 提交检查

- 说明用户可见的变化、验证过的 macOS 版本和未覆盖的设备或场景。
- 改动交互时，检查中英文、深浅外观、断开连接和快捷键冲突。展示截图时先去掉个人设备名、账户信息和桌面内容。
- 使用 `git diff --cached --stat` 和 `git diff --cached --check` 检查暂存内容。不要加入本机构建产物、证书、签名密钥、偏好、诊断日志或未获授权的素材。

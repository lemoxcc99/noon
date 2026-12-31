# 开发 Noon

除另有说明外，提交的代码适用与项目相同的 [GPL-3.0-or-later](LICENSE) 许可证。新增源码文件请保留 `SPDX-License-Identifier: GPL-3.0-or-later` 标识，以及适用的版权声明。

## 工程结构

- [NoonCore](Sources/NoonCore) 封装[音频输出与模式切换](Sources/NoonCore/Audio)及[电源断言](Sources/NoonCore/Power)。单元测试使用替身。
- [NoonApp](Sources/NoonApp) 用 AppKit 管理菜单栏、浮动面板和独立设置窗口，SwiftUI 渲染界面。
- [工具目录](Sources/NoonApp/Tools/ToolRuntime.swift) 统一管理内置工具的启停、当前选择和可见状态。新增工具时实现 `NoonTool`，在 [CompositionRoot](Sources/NoonApp/App/CompositionRoot.swift) 中注册工厂。可参考[聆听模式](Sources/NoonApp/Tools/ListeningModes/ListeningModesRegistration.swift)。
- [菜单栏图标](Sources/NoonApp/Resources/MenuBar) 由 SwiftPM 和打包脚本共用。应用图标来自 [noon.png](assets/brand/noon/noon.png)，界面标志的矢量原稿是 [noon.svg](assets/brand/noon/noon.svg)。

面板只放快捷操作，管理选项放入设置。为新工具选择唯一的稳定标识，保持偏好相互隔离。停用时释放热键和监听器。不要依赖设备名称判断硬件能力。

## 应用菜单与窗口

Noon 以菜单栏应用启动。设置和「关于 Noon」共用 [WindowActivationPolicy](Sources/NoonApp/App/WindowActivationPolicy.swift)。普通桌面上打开独立窗口时，Noon 会显示 Dock 图标并提供应用菜单。最小化仍保留窗口，关闭最后一个窗口后恢复菜单栏常驻。快捷面板和提示浮层不参与这个切换。

在其他应用的全屏空间中，设置优先留在当前空间。[FullScreenSpace](Sources/NoonApp/App/FullScreenSpace.swift) 参考 [Vorssaint 的实现](https://github.com/vorssaint/vorssaint-utils/blob/v3.4.7/Sources/Vorssaint/Services/Switcher/SpaceWindowBridge.swift#L121-L206)，通过两个非公开的 WindowServer 接口只读判断目标显示器的当前空间类型。接口或数据不可用时回退到 AppKit，此时可能无法识别其他应用的全屏状态。

## 界面语言与外观

应用级选项放在[通用设置](Sources/NoonApp/Settings/GeneralSettingsView.swift)，由 [AppPreferences](Sources/NoonApp/App/AppPreferences.swift) 管理。每个应用实例使用自己的偏好域。只有用户明确指定的语言才写入 `app.language`，跟随系统时清除该键。

外观单独保存在 `app.theme`。选择跟随系统时移除该键，清空 `NSApp.appearance` 让系统接管。新增窗口和面板默认继承应用外观，颜色使用 [NoonPalette](Sources/NoonApp/UI/NoonTheme.swift) 中的动态色。

- SwiftUI 视图使用 `@Environment(\.noonLanguage) private var localized` 和 `Text(localized("Settings"))`。英文原文是查找键和回退值，中文译文放在 [Localizable.strings](Sources/NoonApp/Resources/zh-Hans.lproj/Localizable.strings)。设备名和用户输入按原文显示。
- 工具注册只保存标题、摘要和快捷键名称的键。AppKit 菜单及浮层在显示时读取当前语言。避免在工具初始化时缓存译文，也不要用翻译后的名称作为工具或偏好的标识。
- 新增语言时更新 `AppLanguage` 的匹配规则、语言显示名称和资源目录，并同步 `Package.swift`、打包与面板检查脚本里的语言声明。补充 [LocalizationTests](Tests/NoonAppTests/LocalizationTests.swift) 和界面回归，核对语言切换、快捷键以及长文本布局。

## 验证

提交前运行 `swift test` 和 `./Scripts/bundle-app.sh`。默认测试使用模拟设备。修改窗口、菜单或热键时，在已登录的 macOS 桌面会话中补充检查。

```sh
NOON_DESKTOP_TESTS=1 swift test --filter DesktopTests
NOON_TEST_LANGUAGE=zh-Hans ./Scripts/check-panel.sh
NOON_TEST_LANGUAGE=en ./Scripts/check-panel.sh
```

桌面测试会打开窗口、短暂注册热键并读取当前音频输出。保持唤醒测试会短暂阻止自动睡眠，用 `pmset -g assertions` 核对本进程的断言，并在结束时释放。面板检查使用隔离的偏好与模拟耳机，采集测试应用自己的窗口。自动化测试通过模拟服务切换登录项，不会注册真实的登录项。验证系统集成时请运行打包后的开发版，先记录原开关状态，核对系统「登录项」后再恢复原状。需要保留截图时，将 `NOON_PREVIEW_DIR` 指向工作区外的临时目录。

**真机写入测试默认关闭。** 只在允许短暂切换已连接耳机时单独运行。先将支持两种模式的耳机设为系统输出，并切到降噪或通透。

```sh
NOON_LISTENING_MODES_ROUND_TRIP=1 swift test --filter ListeningModesHardwareTests
```

测试会尝试恢复初始状态。中断、断连或更换输出后，请核对实际模式。避免在 shell 配置中导出此变量，否则全量测试也会操作真实设备。

## 提交检查

- 说明用户可见的变化、验证过的 macOS 版本和未覆盖的设备或场景。
- 改动交互时，检查中英文、深浅外观、断开连接和快捷键冲突。展示截图时先去掉个人设备名、账户信息和桌面内容。
- 使用 `git diff --cached --stat` 和 `git diff --cached --check` 检查暂存内容。不要加入本机构建产物、证书、签名密钥、偏好、诊断日志或未获授权的素材。

## 发布 Noon

将要发布的提交先推到 `main`。仓库所有者推送一个新的版本标签，GitHub Actions 就会在 Apple Silicon 上测试、打包并发布。以下命令以当前提交为例，运行前请换成要发布的版本。

```sh
git tag -a v0.1.1 -m "Noon 0.1.1"
git push origin refs/tags/v0.1.1
```

- `v1.2.3` 创建正式版。`v1.2.3-alpha.1`、`v1.2.3-beta.1` 和 `v1.2.3-rc.1` 创建预发行版。每次只推一个新标签。分支推送、删除或移动标签都不会发布。
- 标签决定 DMG 文件名和应用版本，应用的版本字段只取三段数字。构建号使用工作流运行编号加一，第一版手工发布用过构建号 1。
- 发布说明包含安装链接、系统要求、临时签名提示和 GitHub 自动生成的更新记录。当前构建没有 Apple 公证，不需要配置开发者凭据。
- 工作流在草稿中上传一个 DMG，核对标签指向和文件摘要后才发布。已发布的同名版本不会被覆盖。若上传失败并留下草稿，先检查该草稿与运行日志，清理失败的草稿后在 Actions 重跑原任务，不必移动标签。

### 只验证打包

在 GitHub 的 **Actions → Release Noon → Run workflow** 输入版本标签即可演练。手动运行只生成保留 3 天的构建产物，不会创建 Git 标签或 Release。

在本机也可以从仓库根目录运行以下命令。需要 Python 3.9 或更高版本和 macOS 开发工具。打包依赖装在独立虚拟环境中，产物位于 `dist/`。

```sh
python3 -B -m unittest discover -s Tests/Release
python3 -m venv .build/noon-dmg
.build/noon-dmg/bin/python -m pip install --require-hashes --only-binary=:all: -r Scripts/dmg-requirements.txt
.build/noon-dmg/bin/python Scripts/release.py build v0.1.1-beta.1
```

安装窗口由 `dmgbuild` 直接写入磁盘映像，CI 无需控制 Finder。调整布局时，同时检查 [背景生成脚本](Scripts/InstallerBackground.swift) 绘制的普通和 Retina 背景，以及 [image_settings](Scripts/release.py) 中以点为单位的窗口尺寸和图标位置。挂载成品后应只看到左侧的 Noon 和右侧的「应用程序」快捷方式，许可证位于 `Noon.app/Contents/Resources/LICENSE.txt`。

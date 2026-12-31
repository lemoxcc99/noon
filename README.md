<h1 align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/noon-dark.png">
    <img src="docs/assets/readme/noon-light.png" width="376" alt="Noon">
  </picture>
</h1>

<p align="center">
  <strong>A native menu bar toolkit for macOS.</strong><br>
  Switch listening modes, keep your Mac awake and check system load from the menu bar.
</p>

<p align="center">
  <a href="https://github.com/lemoxcc99/noon/releases/latest"><strong>Download for Mac</strong></a> ·
  <a href="#install">Install</a> ·
  <a href="#listening-modes">Listening Modes</a> ·
  <a href="#keep-awake">Keep Awake</a> ·
  <a href="#system-monitor">System Monitor</a> ·
  <a href="#privacy">Privacy</a> ·
  <a href="README.zh-CN.md">简体中文</a>
</p>

<p align="center">
  <img src="docs/assets/readme/en/noise-cancellation.png" width="338" alt="Noon in dark mode with Noise Cancellation selected">
  &nbsp;
  <img src="docs/assets/readme/en/transparency.png" width="338" alt="Noon in light mode with Transparency selected">
</p>

<p align="center">
  <kbd>⌃ Control</kbd> + <kbd>⇧ Shift</kbd> + <kbd>N</kbd>
</p>

## Install

You’ll need an **Apple silicon Mac running macOS 15 or later**. Listening Modes also requires compatible Bluetooth headphones.

1. Download the `-arm64.dmg` file from the [latest release](https://github.com/lemoxcc99/noon/releases/latest).
2. Open the disk image and drag **Noon** into **Applications**. Eject the disk image, then open **Noon** from **Applications**. Look for its icon in the menu bar.
3. For Listening Modes, select your headphones as your Mac’s sound output. Press **⌃⇧N** to switch modes.

**If Apple can’t verify Noon on first launch**, click **Done**. Noon uses an ad hoc signature and hasn’t been notarized by Apple. Only if you trust the download, open **System Settings → Privacy & Security**, find Noon under **Security** and choose **Open Anyway**. This option is available for about an hour after the launch attempt. See [Apple’s instructions](https://support.apple.com/en-us/guide/mac-help/mh40616/mac) or [build from source](#build-from-source).

## Listening Modes

If you have noise cancellation on when someone stops by your desk, press **⌃⇧N** to hear them. Press it again to go back to noise cancellation. Noon briefly shows the new mode while your current app keeps keyboard focus.

- **Choose a specific mode.** Click the Noon icon and select a mode. A checkmark appears once macOS confirms the change. You can also right-click the icon to choose a mode directly.
- **From Off or Adaptive**, the first press turns on Noise Cancellation. After that, the shortcut alternates between Noise Cancellation and Transparency.
- **Change the shortcut.** Click the keycaps in the panel or open **Settings → Shortcuts**. Record a combination that includes Control or Command. Press Esc to cancel or Delete to clear it. **Restore Default** brings back ⌃⇧N.

<p align="center">
  <picture>
    <source media="(prefers-color-scheme: dark)" srcset="docs/assets/readme/en/settings-dark.png">
    <img src="docs/assets/readme/en/settings-light.png" width="696" alt="Listening Modes settings with the tool enabled and Control Shift N assigned">
  </picture>
</p>

In **Settings → Manage Tools**, turning off Listening Modes releases the shortcut and stops monitoring the audio output. Noon remembers your shortcut for next time. To quit the app entirely, click **Quit** in the panel.

## Keep Awake

In the [source build](#build-from-source), press **⌃⇧K** to keep your Mac awake for an hour. Press it again to stop. Change the default duration and shortcut in **Settings → Keep Awake**.

Click **Keep Awake** in the panel and pick a duration to start immediately. Choose **∞** to keep going until you stop, or **Until…** to set an end time. The timer keeps running when you close the panel or switch tools with **Control + Tab**. A green dot marks the active session.

The display can turn off unless you enable **Keep display on while awake**. Noon releases its temporary sleep request when the timer ends, you disable the tool, or you quit. Closing the lid or manually putting the Mac to sleep still works as usual.

## System Monitor

In the [source build](#build-from-source), click the chip icon or press **⌘K** in the panel and search for **System Monitor**. Check CPU and GPU usage and temperatures, memory usage and pressure, and system uptime. Hover over a graph to compare all three usage readings at the same point in the last minute.

Noon samples only while this view is open. A gap marks a pause or a missing reading. Temperature and GPU readings depend on the Mac and its drivers. The graphs stay in memory on your Mac.

## General settings

Open **Settings → General** to customize Noon.

- **Launch at Login** is off by default. Turn it on to start Noon in the menu bar when you sign in to your Mac. If macOS asks for approval, click **Open Login Items…** and allow Noon.
- **App Language** lets you choose **Follow System**, **Simplified Chinese**, or **English**.
- **Appearance** lets you choose **Follow System**, **Light**, or **Dark**. Language and appearance changes take effect immediately in Noon and persist after restart.

On the desktop, opening Settings puts Noon in the Dock and adds its menus to the menu bar. Press **⌘M** to minimize the window or **⌘W** to close it. Noon stays in the menu bar after the last window closes.

## Will my headphones work?

Noon uses Core Audio to control the current Bluetooth output. The shortcut works when macOS can read the active mode and switch to both Noise Cancellation and Transparency. Some headphones only let you change modes on the device or in a companion app. Support can vary with macOS, the driver, and the headphone firmware.

| What you see | What to check |
| --- | --- |
| A prompt to connect headphones | Connect your headphones, then select them as the sound output in Control Center. |
| A read-only or unsupported mode | Try changing modes in macOS. If the driver doesn’t expose the controls to Noon, use the headphone controls. |
| An unavailable shortcut | Pick a different combination in **Settings → Shortcuts**. |

If you [report a compatibility issue](https://github.com/lemoxcc99/noon/issues), include the headphone model, macOS version, and the message Noon displayed. Omit serial numbers and personal device names.

## Privacy

Noon runs locally. It reads the output device’s name, capabilities, and listening mode. It doesn’t record microphone audio, connect devices, or change your sound output. Noon registers your shortcut with macOS. The shortcut recorder only listens for keys while you’re recording a new combination in Settings.

Your preferences stay on your Mac. Noon works without an account, makes no network requests, and collects no usage data.

## Build from source

Use a Swift 6 toolchain and the macOS 15 SDK or later. Noon uses Swift Package Manager and Apple frameworks, with no third-party packages.

```sh
git clone https://github.com/lemoxcc99/noon.git
cd noon
swift test
./Scripts/bundle-app.sh
open "build/Noon Dev.app"
```

You can also [download the source ZIP](https://github.com/lemoxcc99/noon/archive/refs/heads/main.zip), extract it, and run the last three commands from the extracted folder.

Run `./Scripts/bundle-app.sh --release` to build `build/Noon.app`. The two apps keep separate preferences. Quit one before running the other so they don’t compete for the same shortcut. See the [contributing guide (in Chinese)](CONTRIBUTING.md) for the project layout and desktop tests.

## Credits and license

[Vorssaint](https://github.com/vorssaint/vorssaint-utils) inspired Noon’s tool registration and menu bar interactions. The [pods-control Core Audio notes](https://github.com/raulgg/pods-control/blob/7c413b6436b6359a4d8156271905338a949545b3/docs/adr/0001-route-aware-listening-mode-control.md) informed the listening mode implementation. The sensor mappings draw on [Stats](https://github.com/exelban/stats/blob/master/Modules/Sensors/values.swift) and Vorssaint.

Noon’s source code is licensed under the [GNU General Public License, version 3 or later](LICENSE) (`GPL-3.0-or-later`). This license grants no trademark rights to the Noon name or logo.

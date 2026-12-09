# Window Defaults for macOS

[한국어](README.md) · [日本語](README.ja.md)

Window Defaults is a menu bar utility that gives selected apps a default window size and position. It places new standard windows once and leaves them free to move and resize afterward. Requires macOS 13 or later and supports Apple silicon and Intel Macs.

## Install and set up

1. Open `WindowDefaults-0.1.0.pkg`, then launch **창 배치** from Applications. To build the installer from source, install Xcode or Command Line Tools and run `./package.sh`. The installer is written to `build/dist/`.
2. Open settings from the window icon in the menu bar. Enable **창 배치** under **System Settings → Privacy & Security → Accessibility**.
3. Use **앱 추가** (Add App) to choose target apps. Edit the shared layout in **기본 설정** (Defaults), or pick a custom layout for each app.
4. Turn on **로그인 시 실행** (Launch at Login) to start at your next login. If prompted by macOS, approve the app in Login Items.

## Place windows

The initial layout uses about 75% of the display width and 82% of its height, centered in the work area. You can enter a width and height in pixels using the target display’s macOS rendering scale, and choose one of nine anchors inside the area available beside the menu bar and Dock. You can also capture the size, position and monitor of an existing window.

Press **Control–Option–Command–R** to apply the layout to the active window of a configured app, even when automatic placement is off. The settings window also has an Apply Now button. Automatic placement skips full-screen windows, minimized windows and dialogs. New browser tabs do not trigger placement. An app’s minimum window size and Accessibility support can limit the result.

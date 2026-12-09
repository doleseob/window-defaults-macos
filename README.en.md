# Window Defaults for macOS

[한국어](README.md) · [日本語](README.ja.md)

Window Defaults is a menu bar utility that gives selected apps a default window size and position. It places new standard windows once and leaves them free to move and resize afterward. Requires macOS 13 or later and supports Apple silicon and Intel Macs.

## Install and set up

1. Open `WindowDefaults-0.2.0.pkg`, then launch **Window Defaults** from Applications. Quit version 0.1.0 before upgrading. To build the installer from source, install Xcode or Command Line Tools and run `./package.sh`. The installer is written to `build/dist/`.
2. Open settings from the window icon in the menu bar. Enable **Window Defaults** under **System Settings → Privacy & Security → Accessibility**.
3. Use **Add App** to choose target apps. Edit the shared layout in **Defaults**, or pick a custom layout for each app.
4. Settings open at launch by default. Turn this off under **Show Settings at Launch**. Choose English, Korean or Japanese under **Language**. English is the default.
5. Turn on **Launch at Login** to start at your next login. If prompted by macOS, approve the app in Login Items.

## Place windows

The initial layout uses about 75% of the display width and 82% of its height, centered in the work area. Edit width and height independently from 1% to 100% of the full display, or enter a size in points (pt) or rendered pixels (px). At 2× scale, 800 pt corresponds to 1,600 px. Scaled display modes can make rendered pixels differ from physical panel pixels. After Apply Now, the app reports the measured size in both units. Choose one of nine anchors in the area beside the menu bar and Dock, or capture the size, position and monitor of an existing window.

Press **Control–Option–Command–R** to apply the layout to the active window of a configured app, even when automatic placement is off. The settings window also has an Apply Now button. Automatic placement skips full-screen windows, minimized windows and dialogs. New browser tabs do not trigger placement. An app’s minimum window size and Accessibility support can limit the result.

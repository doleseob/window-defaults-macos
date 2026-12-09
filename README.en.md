# Window Defaults for macOS

[한국어](README.md) · [日本語](README.ja.md)

Window Defaults is a menu bar utility that gives selected apps a default window size and position. It places new standard windows once and leaves them free to move and resize afterward. Requires macOS 13 or later and supports Apple silicon and Intel Macs.

## Install and set up

1. Open `WindowDefaults-0.3.0.pkg`, and finish installation. **Window Defaults** opens automatically in the signed-in desktop. To build the installer from source, install Xcode or Command Line Tools and run `./package.sh`. The installer is written to `build/dist/`.
2. Open settings from the window icon in the menu bar. Enable **Window Defaults** under **System Settings → Privacy & Security → Accessibility**.
3. Use **Add App** to choose target apps. Edit the shared layout in **Defaults**, or pick a custom layout for each app.
4. Settings open at launch by default. Turn this off under **Show Settings at Launch**. Choose English, Korean or Japanese under **Language**. English is the default.
5. Turn on **Launch at Login** to start at your next login. If prompted by macOS, approve the app in Login Items.

## Place windows

The initial layout uses about 75% of the display width and 82% of its height, centered in the work area. Edit each percentage from 1% to 100%, or enter the size in points (pt). Measurements are shown in points. Existing pixel rules are converted once using the main display’s rendering scale. Choose a screen anchor or capture the size, position and monitor of an existing window.

Press **Control–Option–Command–R** to apply the layout to the active window of a configured app, even when automatic placement is off. Use **Apply Now** for the selected app’s current window, or **Apply Layouts** to arrange all open standard windows of all or selected configured apps. **Change Shortcut** lets you choose a different combination and warns if macOS rejects the registration. **Command–W** closes settings. Automatic placement skips full-screen windows, minimized windows and dialogs. New browser tabs do not trigger placement. An app’s minimum window size and Accessibility support can limit the result.

## Updates

Install GitHub CLI and run `gh auth login` with an account that has access to this private repository. Use **Check for Updates**, or leave **Check for Updates at Launch** enabled. The download is verified against GitHub’s SHA-256 digest before macOS Installer opens. Once installation begins, the installer closes the existing installed app and launches the new version after a successful install. Complete any macOS administrator approval prompts.

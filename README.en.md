# Window Defaults for macOS

[한국어](README.md) · [日本語](README.ja.md)

Window Defaults is a menu bar utility that gives selected apps a default window size and position. It places new standard windows once and leaves them free to move and resize afterward. Requires macOS 13 or later and supports Apple silicon and Intel Macs.

## Install and set up

1. Open `WindowDefaults-0.8.0-Clean.pkg`, and finish installation. **Window Defaults** opens automatically in the signed-in desktop. To build the installer from source, install Xcode or Command Line Tools and run `./package.sh`. The installer is written to `build/dist/`.
2. Open settings from the window icon in the menu bar. Enable **Window Defaults** under **System Settings → Privacy & Security → Accessibility**.
3. Use **Add App** to choose target apps. Edit the shared layout in **Defaults**, or pick a custom layout for each app.
4. Settings open at launch by default. Turn this off under **Show Settings at Launch**. Choose English, Korean or Japanese under **Language**. English is the default.
5. Turn on **Launch at Login** to start at your next login. If prompted by macOS, approve the app in Login Items.

## Place windows

The initial layout uses about 75% of the display width and 82% of its height, centered in the work area. Edit each percentage from 1% to 100%, or enter the size in points (pt). Measurements are shown in points. Existing pixel rules are converted once using the main display’s rendering scale. Choose a screen anchor or capture the size, position and monitor of an existing window.

Press **Control–Option–Command–R** to apply the layout to the active window. Configured apps use their saved layout and unregistered apps use Defaults, even when automatic placement is off. Use **Apply Now** for the selected app’s current window, or apply layouts to all or selected apps. Use Command-click for individual selection and Shift-click for ranges. **Change Shortcut** lets you choose a different combination and warns if macOS rejects the registration. **Command–W** closes Settings and **Command–Q** quits the app. Quit confirmation can be turned off in General. Settings remembers its size and position. Automatic placement skips full-screen windows, minimized windows and dialogs. New browser tabs do not trigger placement. An app’s minimum window size and Accessibility support can limit the result.

## Updates

Install GitHub CLI and run `gh auth login` with an account that has access to this private repository. Use **Check for Updates**, or leave **Check for Updates at Launch** enabled. The download is verified against GitHub’s SHA-256 digest before macOS Installer opens. Once installation begins, the installer closes the existing installed app and launches the new version after a successful install. Complete any macOS administrator approval prompts.

The `-Clean.pkg` resets Window Defaults’ Accessibility approval before replacing an existing installation and requests removal of its login item. The in-app or standard-package update does not reset permissions. The private 0.4.0 build uses Apple Development signing for the first time. macOS may ask you to re-approve Accessibility once when upgrading from an ad hoc build. The in-app updater verifies the incoming app against the installed app’s signing requirement.

## Settings window, display previews, and themes

- The Settings window has its own default layout, centered at 60% of the display width and height. Focus it and press your existing layout shortcut, or use **Apply Now**. The app can arrange its own Settings window directly. Disable **Apply Settings Window Layout at Launch** to restore the last saved frame.
- **Preview on Display** shows a shaded, click-through preview with the chosen unit. Switching between percentages and points converts the current size on the target display. Use the width and height fields and screen anchors to change the layout. Press Return to commit typed values and Esc to close the preview.
- Under **General → Appearance**, choose macOS Default, Lavender, Porcelain White, Latte, Snow Storm, Gruvbox Light, Solarized Light, Rosé Pine Dawn, Graphite, Mocha, Polar Night, or Rosé Pine Moon. [Catppuccin](https://catppuccin.com/palette/) · [Nord](https://www.nordtheme.com/docs/colors-and-palettes/) · [Gruvbox](https://github.com/morhetz/gruvbox-contrib/blob/master/color.table) · [Solarized](https://ethanschoonover.com/solarized/) · [Rosé Pine](https://rosepinetheme.com/palette/)

Use **General → Accessibility → Recheck** to query macOS for the running app’s current approval. Settings displays the path of the running copy if access is unconfirmed.

The standard 0.6.0 package updates files in the existing app bundle in place. Use the clean package for first-time installation. If access remains unconfirmed, **Reveal Running App** identifies the copy to add in System Settings.

Use **General → View Diagnostics** to inspect errors and Accessibility status changes. The app log holds up to 120 recent events within 64 KiB. Up to five recent macOS crash reports are listed and can be opened in Console.

The first launch after a fresh installation shows a short, skippable tutorial. The first launch after an update shows the changes for that version. Reopen them with **General → What’s New**.

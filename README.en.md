# Window Defaults for macOS

**by.Nerka with ChatGPT**

[한국어](README.md) · [日本語](README.ja.md)

Window Defaults is a menu bar utility that gives selected apps a default window size and position. It places new standard windows once and leaves them free to move and resize afterward. Requires macOS 13 or later and supports Apple silicon and Intel Macs.

For example, open every new Safari window in the center at 80% of the display width and 75% of its height.

## Install and set up

Choose the package for your Mac.

- [First-time install · WindowDefaults-0.8.1-Clean.pkg](https://github.com/doleseob/window-defaults-macos/releases/download/v0.8.1/WindowDefaults-0.8.1-Clean.pkg)
- [Update an existing installation · WindowDefaults-0.8.1.pkg](https://github.com/doleseob/window-defaults-macos/releases/download/v0.8.1/WindowDefaults-0.8.1.pkg)
- [0.8.1 release and SHA-256 files](https://github.com/doleseob/window-defaults-macos/releases/tag/v0.8.1)

Running `-Clean.pkg` over an existing installation resets Accessibility approval for Window Defaults.

1. Open the downloaded `.pkg` and follow macOS Installer. Approve with an administrator account if prompted. The app opens after installation. If it does not open automatically, find **Window Defaults** in **Applications**.
2. macOS may warn that it cannot verify the developer. The 0.8.1 installer is distributed without Apple notarization. Confirm you downloaded it from this repository’s release page and follow Apple’s guidance. [Apple’s guidance on macOS security alerts](https://support.apple.com/en-us/102445)
3. Open **Settings** from the window icon in the menu bar. Go to **System Settings → Privacy & Security → Accessibility** and allow **Window Defaults**. This permission lets the app position and resize windows.
4. Select an app such as Safari with **Add App**, then choose a size and position. Open a new window in that app to try your layout.

Settings open at launch by default. Turn this off under **Show Settings at Launch**. Choose English, Korean or Japanese under **Language**. English is the default.

Turn on **Launch at Login** to start at your next login. If prompted by macOS, approve the app in Login Items.

## Place windows

The initial layout uses about 75% of the display width and 82% of its height, centered in the work area. Edit each percentage from 1% to 100%, or enter the size in points (pt). Measurements are shown in points. Existing pixel rules are converted once using the main display’s rendering scale. Choose a screen anchor or capture the size, position and monitor of an existing window.

Press **Control–Option–Command–R** to apply the layout to the active window. Configured apps use their saved layout and unregistered apps use Defaults, even when automatic placement is off. Use **Apply Now** for the selected app’s current window, or apply layouts to all or selected apps. Use Command-click for individual selection and Shift-click for ranges. **Change Shortcut** lets you choose a different combination and warns if macOS rejects the registration. **Command–W** closes Settings and **Command–Q** quits the app. Quit confirmation can be turned off in General. Settings remembers its size and position. Automatic placement skips full-screen windows, minimized windows and dialogs. New browser tabs do not trigger placement. An app’s minimum window size and Accessibility support can limit the result.

## Updates

Download the standard `.pkg` from GitHub Releases and run it to update. The standard package keeps the existing Accessibility approval for Window Defaults. The in-app update checker in 0.8.1 uses GitHub CLI. Direct downloads from the release page work in a browser. [0.8.1 release and SHA-256 files](https://github.com/doleseob/window-defaults-macos/releases/tag/v0.8.1)

## Settings window, display previews, and themes

![Window Defaults settings showing Safari configured at 80% width and 75% height](docs/images/window-defaults-settings.png)

- The Settings window has its own default layout, centered at 60% of the display width and height. Focus it and press your existing layout shortcut, or use **Apply Now**. The app can arrange its own Settings window directly. Disable **Apply Settings Window Layout at Launch** to restore the last saved frame.
- **Preview on Display** shows a shaded, click-through preview with the chosen unit. Switching between percentages and points converts the current size on the target display. Use the width and height fields and screen anchors to change the layout. Press Return to commit typed values and Esc to close the preview.
- Under **General → Appearance**, choose macOS Default, Lavender, Porcelain White, Latte, Snow Storm, Gruvbox Light, Solarized Light, Rosé Pine Dawn, Graphite, Mocha, Polar Night, or Rosé Pine Moon. [Catppuccin](https://catppuccin.com/palette/) · [Nord](https://www.nordtheme.com/docs/colors-and-palettes/) · [Gruvbox](https://github.com/morhetz/gruvbox-contrib/blob/master/color.table) · [Solarized](https://ethanschoonover.com/solarized/) · [Rosé Pine](https://rosepinetheme.com/palette/)

Use **General → Accessibility → Recheck** to query macOS for the running app’s current approval. Settings displays the path of the running copy if access is unconfirmed.

If access remains unconfirmed, use **Reveal Running App** to find the copy to add in System Settings.

Use **General → View Diagnostics** to inspect errors and Accessibility status changes. The app log holds up to 120 recent events within 64 KiB. Up to five recent macOS crash reports are listed and can be opened in Console.

The first launch after a fresh installation shows a short, skippable tutorial. The first launch after an update shows the changes for that version. Reopen them with **General → What’s New**.

## Build from source

Install Xcode or Command Line Tools and run `./package.sh`. Packages are written to `build/dist/`.

<p align="center">
  <img src="Resources/AppIcon-Light.png" alt="SwiftDeck's icon: a deck of cards behind a game controller" width="128" height="128">
</p>

<h1 align="center">SwiftDeck</h1>

<p align="center">
  <strong>Your Mac, played like a console.</strong><br>
  A controller-first front end for macOS. Launch your games and drive <em>any</em> Mac app from the couch:<br>
  no mouse, no keyboard, no getting up.
</p>

<p align="center">
  <a href="https://github.com/FeReuss/SwiftDeck/releases/latest"><img src="https://img.shields.io/github/v/release/FeReuss/SwiftDeck?style=flat&label=release&color=4C7DFF" alt="Latest release"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/macOS-26%2B-3D4754?style=flat" alt="macOS 26 or later"></a>
  <a href="#requirements"><img src="https://img.shields.io/badge/Apple-silicon-3D4754?style=flat" alt="Apple silicon"></a>
  <a href="LICENSE"><img src="https://img.shields.io/badge/license-MIT-64816C?style=flat" alt="MIT license"></a>
  <a href="https://github.com/Bium23/NxLibrary"><img src="https://img.shields.io/badge/fork%20of-NX%20Library-8A63D2?style=flat" alt="Fork of NX Library"></a>
</p>

<p align="center">
  <a href="https://github.com/FeReuss/SwiftDeck/releases/latest"><strong>Download</strong></a> ·
  <a href="#a-tour">Tour</a> ·
  <a href="#controls">Controls</a> ·
  <a href="#install">Install</a> ·
  <a href="#build-from-source">Build from source</a> ·
  <a href="#credits">Credits</a>
</p>

<p align="center">
  <img src="docs/media/demo-home.webp" alt="Moving through SwiftDeck's TV home with a controller: Recents, Games and Apps rows" width="100%">
</p>

> **SwiftDeck is a fork of [NX Library](https://github.com/Bium23/NxLibrary)** (later renamed Arcane) by **bium**. It keeps NX Library's game library and porting tools and builds a complete console-style front end for macOS on top of them. All credit for the original app goes to bium and NX Library's contributors.

## Why SwiftDeck exists

When I found NX Library I fell for it straight away. It was beautiful: the Selene-inspired look, the soft moonlight drifting behind the tiles, Steam games and nxnative ports of Switch 1 and Switch 2 games side by side in one library. It felt like a console.

Until I closed the game. Then I was back on a desktop built for a mouse, reaching across the couch for a trackpad. A library is only half of a console. I wanted the other half: a Mac I could use end to end with a controller in my hands, games **and** apps. That meant the browser, the music player, the file picker that pops up when an app asks for a folder.

I looked for a project that gave macOS that kind of front end, something like a TV launcher for the whole Mac, and I couldn't find one. So I built it on top of the app I loved. **SwiftDeck turns the Mac itself into the console.** NX Library stays the heart of it, and everything around it now works from the couch too.

## What makes it different

- 🎮 **Drive any app, not just games.** SwiftDeck reads each app's interface through macOS Accessibility, so the left stick jumps between real buttons, links and text fields: in Safari, Finder, System Settings, Chrome and nearly everything else.
- 🖥️ **A home screen for the whole Mac.** Recents, Games and Apps rows, a grid of every app, and pages for each app with its App Store description, screenshots and an Uninstall button.
- 🕹️ **A quick menu that works over games too.** Press Home anywhere to switch apps, change the volume, close what's in front, go home or put the Mac to sleep. While it's open, the game behind it stops receiving your buttons.
- ⌨️ **Type without a keyboard.** An on-screen keyboard pops up by itself when a text field gets the focus, in any app and in SwiftDeck's own screens.
- 🌗 **Text that reads on anything.** With adaptive text contrast (on by default, Settings → Look), every label turns white, black or a gray between, whichever reads best on what is behind it.
- 🖱️ **A pointer you make yours. Cursor mode draws a big, clean arrow over everything, and you choose its size, its colors at rest and while clicking, its outline and its glow.
- 🪟 **Two apps at once.** Split the screen side by side or stacked, and pick the second app from a grid in the free half.
- 🔎 **Search any app's menus.** Hold View, type a few letters and run the command, the way Spotlight finds files.
- 📂 **Dialogs that make sense on a controller.** Open, Save and choose-folder panels answer to Options (the default button) and △ (Cancel).
- 📚 **Everything NX Library does.** One library for Steam games and nxnative ports, achievements, mods, cheats, save backups, themes and live backgrounds.

## A tour

### A console home for your Mac

SwiftDeck opens full screen over macOS. The Dock hides itself and the menu bar goes away. The home has **Recents** (games and apps together), **Games** (nxnative ports, Steam games for Mac and the Mac's own games) and **Apps** (the ones you pin). View opens **All apps**, a grid with L1/R1 jumping between initial letters. Choosing an app opens its page first: developer, version, size, when you last opened it and, for Mac App Store apps, the store's description and screenshots.

<p align="center"><img src="docs/media/tv-home.webp" alt="SwiftDeck's TV home with Recents, Games and Apps rows" width="100%"></p>

### Every app, with a controller

Open an app and it fills the screen, with square corners, under a slim status bar showing the app, the control mode, the controller's and the Mac's batteries and the time. The button hints show for a moment and then step aside. Pin them in Tools → *Button hints* if you like them there.

- **Focus mode.** The left stick moves a focus ring between the app's controls. ✕ presses, □ opens the context menu, the right stick scrolls, L1/R1 switch tabs. At the last link in view, the page scrolls and the focus carries on.
- **Cursor mode.** Press L3 or touch the DualSense touchpad and a large pointer takes over. ✕ or L1 clicks, R1 right-clicks, hold ✕ to drag, and the arrow takes the click's color while the button is down. It's drawn above every window, menu and alert, and macOS's own pointer hides while you use it (move a real mouse and macOS's comes back). Apps with nothing to focus (a canvas, a game launcher) switch to the pointer by themselves, and every app remembers the mode you chose for it.

<table>
  <tr>
    <td width="50%"><img src="docs/media/focus-mode.webp" alt="Focus mode: a white focus ring around a card in an app, with the button hints below"></td>
    <td width="50%"><img src="docs/media/cursor-mode.webp" alt="Cursor mode: SwiftDeck's large pointer over an app"></td>
  </tr>
  <tr>
    <td align="center"><sub>Focus mode: the stick jumps between real controls.</sub></td>
    <td align="center"><sub>Cursor mode: a big pointer, and L1/R1 click.</sub></td>
  </tr>
</table>

### Make the pointer yours

Pick a theme and a background in **Menu → Theme**, and the last step is the pointer: **size** (small to extra large), **color**, the colors for a **left click** and a **right click**, the **outline** and its color, and the **glow** and its color. The preview shows it at its real size, at rest and mid-click. □ puts it back as it ships. It's also in Settings → TV mode → *Cursor*.

<p align="center"><img src="docs/media/demo-cursor.webp" alt="Customizing the pointer on the Theme screen, then clicking with it over an app" width="100%"></p>
<p align="center"><sub><a href="docs/media/demo-cursor.mp4">Watch in HD (MP4)</a></sub></p>

<p align="center"><img src="docs/media/cursor-style.webp" alt="The Theme screen's cursor step: size, colors, outline and glow beside a live preview" width="100%"></p>

### A quick menu over everything

**Home** (the PS / Xbox / Home button) opens the quick menu over any app *or* full-screen game: the open apps (switch with ✕), SwiftDeck's home, **Close** and **Sleep** (each asks for a second ✕), and up/down for the Mac's volume. While it's open SwiftDeck takes the controller, so the game behind it doesn't move. Close the menu and the game has the controller back. Hold Home to go straight home. If macOS keeps your controller's Home button for itself, hold **View + Menu** together. Over a full-screen game, which has no status bar, the time and the batteries show in the top corner while the menu is open.

<p align="center"><img src="docs/media/demo-quick-menu.webp" alt="The quick menu sliding over a full-screen game, moving from the game to Safari, Music, Home and Close" width="100%"></p>
<p align="center"><sub><a href="docs/media/demo-quick-menu.mp4">Watch in HD (MP4)</a></sub></p>

**Menu** opens the **Tools** strip: keyboard, search, edit, switch app, split screen, focus/cursor, button hints, home and close. **R2** opens the **Edit** strip: copy, cut, paste, select all, undo and redo, so editing text never needs a keyboard.

<p align="center"><img src="docs/media/tools-strip.webp" alt="The Tools strip over an app, with Split screen selected" width="100%"></p>

### Type without a keyboard

Focus a text field and the on-screen keyboard rises by itself (you can turn that off). It's a full QWERTY with numbers, symbols, accents and ñ. R2 is Enter, □ is space and L1/R1 move the caret. Hold **View** instead to search the app's own menus: type "exp" and *Export as PDF…* is one press away.

The same keyboard works in **SwiftDeck's own screens**: a region search, a wallpaper search, an API key, a game's name. It opens when a field takes the focus (or press View on the field), types straight into it, and △ closes it.

<p align="center"><img src="docs/media/demo-keyboard.webp" alt="The on-screen keyboard typing harbor into an app's search field" width="100%"></p>
<p align="center"><sub><a href="docs/media/demo-keyboard.mp4">Watch in HD (MP4)</a></sub></p>

<table>
  <tr>
    <td width="50%"><img src="docs/media/swiftdeck-keyboard.webp" alt="The on-screen keyboard typing a region search in SwiftDeck's Settings"></td>
    <td width="50%"><img src="docs/media/menu-search.webp" alt="Searching an app's menus: results for exp with their menus and shortcuts"></td>
  </tr>
  <tr>
    <td align="center"><sub>The keyboard in SwiftDeck's own Settings.</sub></td>
    <td align="center"><sub>Hold View to search any app's menus.</sub></td>
  </tr>
</table>

### Two apps at once

Tools → **Split screen** moves the app to one half and shows a grid of your apps in the other. Pick one and it opens beside the first. Switch which pane the controller drives, swap sides, rotate to a stacked layout, or go back to one app, all from the Tools strip.

<p align="center"><img src="docs/media/demo-split.webp" alt="Split screen: the Tools strip, the app grid in the free half, then two apps side by side" width="100%"></p>
<p align="center"><sub><a href="docs/media/demo-split.mp4">Watch in HD (MP4)</a></sub></p>

### Back, close and dialogs

△ is always **Back**: the app's Back command (⌘[) or, without one, the Back button in its window. **Hold △ for 3 seconds** to close the app; a ring fills while you hold. When an app opens a dialog (an Open panel, a Save sheet, "choose a folder", an alert), **Options** presses its default button and **△** cancels it, and the hints show the dialog's own button names.

### Your games, wherever they live

The last tile of the Games row, **Add games**, lists the folders and apps SwiftDeck searches for games. Add a folder (searched automatically for `.app` games) or a single game app with the Finder, and remove one with □. nxnative builds found there join the library. Any other app there shows in Games as a game for your Mac.

<p align="center"><img src="docs/media/game-locations.webp" alt="Game locations: the library folder, two game folders and a single game app, each with its number of games" width="100%"></p>

### Made for the couch

- **Vibration** as you move between items, firmer when you choose (Settings → Controllers → Vibration).
- **Interface sounds** on every strip and screen.
- **Batteries and clock** on the home, over every app and over games' quick menu: the Mac's battery with a bolt on a green fill while it charges, the percentage beside it, red below 20 %, and the controller's battery beside a controller glyph. The clock can be 12-hour or 24-hour and show the date too (Settings → Look). The colors follow your theme, and a Mac without a battery simply shows no battery. Notices tell you when a controller connects or disconnects.
- **Pick the screen**: with a TV beside the Mac, Settings → TV mode → *Screen* chooses where SwiftDeck lives.
- **DualSense touchpad** with five sensitivity levels; two fingers scroll.
- **More wallpapers**: Wallhaven, Danbooru and **Konachan** (HD to 8K) for stills; MotionBGs, Steam and **Danbooru Live** for live backgrounds. An **NSFW filter** (Settings → Look) keeps adult content out until you turn it off.
- **Seven languages**: English, Italiano, Français, Deutsch, Español, Português (Brasil) and 简体中文.

<p align="center"><img src="docs/media/battery-status.webp" alt="The Mac's battery charging with a bolt on green, on battery with its percentage, and red below 20 percent" width="80%"></p>

### Still a great game library

Everything NX Library does is still here, now with the controller everywhere around it:

| Area | What you can do |
|---|---|
| **Library** | Browse Spotlight and Collection, search, favourite, hide and reorder games. |
| **Steam** | Launch installed Steam games for Mac, with playtime, achievements and related games. |
| **Porting** | Build your own Switch 1 and Switch 2 games into Mac apps with [nxnative](https://github.com/seedds/nxnative), with updates and DLC, and follow the build's progress. |
| **Ported games** | Mods (with a built-in mod store), cheats, save backups and save imports. |
| **Personalisation** | Palettes, wallpapers, live backgrounds, interface sounds and controller prompts. |

The full library and porting guide is in [docs/library-guide.md](docs/library-guide.md).

## Controls

The same in every app. "Back" is always the top face button: △ on PlayStation, Y on Xbox, X on Nintendo.

| Button | What it does over an app |
|---|---|
| ✕ / A | Select the focused control · in cursor mode, click (hold to drag) |
| ○ / B | Esc |
| □ / X | Options: context menu · in cursor mode, right click |
| △ / Y | **Back** · hold 3 s to **close the app** · in a dialog, **Cancel** |
| Options / Menu | **Tools** strip · in a dialog, the **default button** (Open, Choose, Save, OK) |
| Create / View | On-screen **keyboard** · hold to **search the app's menus** |
| PS / Home | **Quick menu**, over apps and games · hold for SwiftDeck's home · View + Menu held together do the same |
| Left stick | Focus mode: jump between controls · cursor mode: move the pointer |
| D-pad | Arrow keys |
| Right stick | Scroll |
| L1 / R1 | Previous / next tab · in cursor mode, left / right click |
| L2 / LT | Hold for Shift, to select |
| R2 / RT | **Edit** strip: copy, cut, paste, select all, undo, redo |
| L3 | Switch between focus and cursor mode |
| R3 | Middle click |
| DualSense touchpad | Slide: switch to cursor mode and move · press: click · two fingers: scroll |

On SwiftDeck's own screens the controller works as in NX Library: View opens the keyboard on any focused text field (in Find a game and Settings → Search too), and L1/R1 jump between letters in All apps. Works with PlayStation (DualSense, DualShock 4), Xbox, Nintendo (Switch Pro, Joy-Con) and other controllers macOS supports. The prompts follow the controller you connect.

## Install

### Requirements

| | |
|---|---|
| **Mac** | Apple silicon (M1 or later). |
| **macOS** | 26 Tahoe or later. |
| **Controller** | Any controller macOS supports, over Bluetooth or USB. |
| **Permission** | Accessibility, so SwiftDeck can place windows and click, scroll and type in other apps. |
| **For porting only** | Xcode 27.2 or later, your own game files and keys. Browsing, Steam games and TV mode don't need Xcode. |

Everything else ships inside the app: the release bundles its own Python 3.14 runtime and the tools the porting engine uses (`zstd`, `glslangValidator`), relinked into the app. Nothing needs to be installed with Homebrew or pip.

### Download and open

1. Download **SwiftDeck-x.y.z.dmg** from the [latest release](https://github.com/FeReuss/SwiftDeck/releases/latest).
2. Open it and drag **SwiftDeck** to Applications.
3. Open SwiftDeck. This build is signed ad hoc and not notarized, so the first time macOS says it can't verify the developer. Go to **System Settings → Privacy & Security** and choose **Open Anyway**. If you prefer the Terminal, `xattr -dr com.apple.quarantine /Applications/SwiftDeck.app` does the same.
4. Allow **Accessibility**: the home's **Get started** row takes you to System Settings → Privacy & Security → Accessibility; switch SwiftDeck on.
5. Connect a controller and press ✕.

**Coming from NX Library or Arcane?** SwiftDeck reads the same library folder, so your games, artwork and settings are there from the first launch. Don't run both apps at the same time.

SwiftDeck doesn't update itself: new versions appear on the [releases page](https://github.com/FeReuss/SwiftDeck/releases).

## Build from source

### Dependencies

| Tool | Version | Used for |
|---|---|---|
| macOS on Apple silicon | 26 or later | Building and running. |
| [Xcode](https://developer.apple.com/xcode/) | 27.2 or later (Swift 6.4) | The Swift package (`swift build`, `swift test`). Select it with `DEVELOPER_DIR` or `xcode-select`. |
| Git | any recent | Cloning. |
| Python 3 | 3.10 or later | Build and publication checks (standard library only). |
| [Homebrew](https://brew.sh) `zstd` | 1.5.7 | Only for `scripts/bundle_runtime.sh`. |
| Homebrew `glslang` | 16.6.0 | Only for `scripts/bundle_runtime.sh`. |

The Swift package has **no third-party Swift dependencies**. [`requirements.txt`](requirements.txt) lists the Python packages of the porting engine's runtime, pinned to the versions in [`runtime.lock`](runtime.lock). `bundle_runtime.sh` installs exactly those (by hash) into the app's bundled runtime. Install them yourself only if you want a plain Python environment for nxnative instead of the bundled one.

### Steps

```bash
git clone https://github.com/FeReuss/SwiftDeck.git
cd SwiftDeck
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer

bash scripts/bundle_runtime.sh   # once: Python 3.14, the pinned wheels, zstd and glslang (about 110 MB)
bash scripts/build_app.sh        # builds, signs ad hoc and installs ~/Applications/SwiftDeck Dev.app
open "$HOME/Applications/SwiftDeck Dev.app"
```

Without `bundle_runtime.sh` the build still works for TV mode and the library; porting then uses the engine's own virtual environment and the tools on your `PATH`.

Every ad-hoc build is a new app to macOS, so Accessibility has to be allowed again after each one. To keep it, create a code-signing certificate in Keychain Access (Certificate Assistant → Create a Certificate → *Code Signing*) and build with `ARCANE_SIGN_IDENTITY="Your certificate" bash scripts/build_app.sh`.

```bash
swift test                                                   # 1,100+ unit tests
python3 -m unittest discover -s Tests/PublicationChecks       # publication and packaging checks
for check in Tests/CatalogAppChecks/run_*.py; do python3 "$check"; done   # app regressions without UI
bash scripts/release.sh 0.3.1                                # release build: work/release/*.zip and *.dmg
```

More in the [development guide](docs/working-on-it/development.md).

## How it works

SwiftDeck can't replace the macOS interface, so it draws **over** it:

- **The home** is a full-screen SwiftUI window. The Dock is set to hide while SwiftDeck runs and goes back to how it was when it quits (or at the next launch, after a crash).
- **Over apps**, transparent panels that ignore the mouse draw the status bar, the square corners, the focus ring, the strips, the keyboard and the hints. The pointer has a small panel of its own at the assistive-technology window level, above menus and alerts, and macOS's pointer is hidden while it shows.
- **The controller** is read in the background through Apple's GameController framework, so it keeps working while another app is in front.
- **Apps** are driven through the Accessibility API: finding the controls to focus, pressing them, spotting text fields and dialogs, reading menus and placing windows. Clicks, scrolling and keys are posted as ordinary input events.
- **Over a game**, the quick menu makes SwiftDeck the active app through an invisible panel on the game's own Space, because games only read the controller while they're in front.
- **The button philosophy** (one button, one meaning, in every layer) lives in a single pure table, `DesktopControls`, covered by unit tests.

The code is three Swift modules: `NXLibraryCore` (models and rules, no UI), `ArcanePorting` (the nxnative workflow) and `NXLibrary` (the app). The technical documentation is in [docs/](docs/README.md).

## Status

**Alpha.** TV mode is new and still being tested on real setups, so expect rough edges. Known limits:

- Apps that expose little to Accessibility (some games and canvases) are driven with the pointer instead of the focus ring.
- Open and Save panels of sandboxed apps may not name their buttons; Options and △ then send Return and Esc.
- On some setups, opening the quick menu over a full-screen game can switch to SwiftDeck's Space.
- The release is signed ad hoc, not notarized (see [Install](#download-and-open)).

Found a bug or have an idea? [Open an issue](https://github.com/FeReuss/SwiftDeck/issues). Changes are in the [changelog](CHANGELOG.md).

## Privacy

No accounts, no ads, no analytics. SwiftDeck goes online only to fetch artwork and game details, app details from the App Store, mods, and the porting engine during setup. The Accessibility permission is used only to drive the apps you open with the controller.

## Credits

- **[NX Library](https://github.com/Bium23/NxLibrary) / Arcane** by **bium**, the app SwiftDeck is built on (MIT). If you enjoy the library, consider [supporting bium](https://buymeacoffee.com/bium).
- **[nxnative](https://github.com/seedds/nxnative)** by seedds, the engine that ports games to the Mac (MIT).
- **[Selene](https://github.com/mattxslv/Selene)**, the theme the interface draws from (MIT).
- **[NX2Apple](https://github.com/LNPANDY/NX2Apple)** and **[LumaNX](https://github.com/Xc1Ym/LumaNX)**, for key checks, diagnostics and runtime bundling ideas (MIT).
- Bundled fonts, sounds, palettes and runtime components keep their own licences: see [NOTICE](NOTICE), [Resources/Selene/NOTICE.txt](Resources/Selene/NOTICE.txt) and [Resources/Selene/NOTICE-palettes.txt](Resources/Selene/NOTICE-palettes.txt).

SwiftDeck is released under the [MIT License](LICENSE), keeping bium's original copyright notice.

## Legal

SwiftDeck is an independent project. It is not affiliated with, sponsored by or endorsed by Nintendo, Apple, Sony, Microsoft, Valve or any game publisher. Product names and trademarks belong to their owners.

The project provides **no games, firmware, keys or game packages**, and none are in this repository. To port a game you must supply your own files and keys and have the rights to use them; owning a game doesn't necessarily permit every kind of copying or conversion where you live. Don't share game files, keys or generated packages, and don't attach them to issues.

The README's pictures and clips use demo content: the apps "Atlas" and "Jot", the games and their covers are fictional ([details](docs/media/README.md)).

SwiftDeck is provided "as is", without warranty, as described in the [LICENSE](LICENSE).

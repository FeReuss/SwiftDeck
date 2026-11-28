# README media

The README's pictures and clips show TV mode with demo content. They were rendered offscreen from SwiftDeck's own SwiftUI views (the overlay, the pointer, the strips, the on-screen keyboard, the split picker, the search, the Theme screen's cursor step and the region search) fed with demo state. Text fields are drawn as their text and caret, since AppKit's fields cannot be rendered offscreen. The TV home and Game locations follow their views' layout with demo rows. Nothing was captured from a real screen.

The apps "Atlas" and "Jot", the full-screen game and every game title and cover are fictional and drawn for the demo. The other app icons are macOS's own. No game artwork, logos or other third-party assets appear, and no personal paths, names or notifications do either.

## Files

| File | Where the README shows it |
|---|---|
| [demo-home.webp](demo-home.webp) | Opening clip: moving through the TV home. |
| [tv-home.webp](tv-home.webp) | Console home. |
| [tv-home-games.webp](tv-home-games.webp) | Console home, the Games row. |
| [focus-mode.webp](focus-mode.webp) | Focus mode over an app. |
| [cursor-mode.webp](cursor-mode.webp) | Cursor mode with the large pointer. |
| [demo-cursor.webp](demo-cursor.webp) | Customizing the pointer, then clicking with it over an app (clip). |
| [cursor-style.webp](cursor-style.webp) | The Theme screen's cursor step. |
| [demo-quick-menu.webp](demo-quick-menu.webp) | Quick menu over a full-screen game (clip). |
| [quick-menu.webp](quick-menu.webp) | Quick menu, still. |
| [tools-strip.webp](tools-strip.webp) | The Menu button's tools. |
| [demo-keyboard.webp](demo-keyboard.webp) | On-screen keyboard typing into a field (clip). |
| [on-screen-keyboard.webp](on-screen-keyboard.webp) | On-screen keyboard, still. |
| [swiftdeck-keyboard.webp](swiftdeck-keyboard.webp) | The on-screen keyboard in SwiftDeck's own Settings (region search). |
| [menu-search.webp](menu-search.webp) | Searching an app's menus. |
| [demo-split.webp](demo-split.webp) | Split screen from the tools to the second app (clip). |
| [split-picker.webp](split-picker.webp) | The split picker in the free half. |
| [split-screen.webp](split-screen.webp) | Two apps side by side. |
| [game-locations.webp](game-locations.webp) | Game locations. |
| [battery-status.webp](battery-status.webp) | The Mac's battery: charging, on battery, below 20 %. |

The status bars show demo batteries (controller 58 %, Mac 76 %) and a fixed 9:41 with the date, so no real battery level or time of the rendering Mac appears.

Each clip also has an H.264 MP4 at 1280×720 (`demo-*.mp4`), linked under it for a sharper copy. Stills are 1600×900 WebP; clips are animated WebP, because GitHub does not play videos stored in a repository inline.

## Updating them

Replace a file with one of the same name and look, keep the demo content fictional, and check that no private path, key, name or notification shows. Captures of a real screen work too, as long as they meet the same rules. Update the [file map](../working-on-it/file-map.md) when the inventory changes.

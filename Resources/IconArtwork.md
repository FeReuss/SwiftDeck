# App icon artwork

SwiftDeck's icon replaces Arcane's crystal (24 November 2026). `IconArtwork.png` is a full-bleed 1254 × 1254
square master drawn in code by `scripts/make_icon_artwork.swift`: a deck of three translucent glass cards fanned
behind a white game controller (the SF Symbol `gamecontroller.fill`), on a night-blue, violet and teal gradient
with a soft light behind the deck. It has no pre-rendered icon frame, transparent padding, rounded corners, rim or
external shadow. Draw it again with:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift scripts/make_icon_artwork.swift
```

Regenerate the Finder icon and Dock appearance resources on macOS:

```sh
DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer swift scripts/make_icons.swift
```

The generator applies the macOS silhouette to the full-bleed source: an
824 × 824 rounded tile centered on a transparent 1024 × 1024 canvas, with a
restrained shadow. It downsamples this master into all ten standard iconset
representations (16–1024 pixels), packages `AppIcon.icns`, and writes the
1024-pixel Light, Dark and Monochrome Dock resources. Light and Dark share
the same tile. Monochrome preserves the geometry and alpha with a
grayscale color-space conversion. The committed resources are exactly what
this command produces from the master.

Inspect the installed app in Finder and the Dock after quitting and reopening
it; the running app can retain its previous icon until it restarts.

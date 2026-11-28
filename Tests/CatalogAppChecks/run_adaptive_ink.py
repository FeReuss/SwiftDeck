#!/usr/bin/env python3
"""Adaptive text contrast end to end, with the actual `SeleneInk.swift`.

Two labels in the theme's (white) ink, one over white and one over black, inside a hosting view drawn by Core
Animation as the app draws its window. After a sample, the label over white must have turned dark and the one over
black stay light; with the setting off both keep the theme's ink. The view lives in a window that is never ordered
front (SwiftUI updates a view only inside a window): nothing shows, nothing is clicked, no player data is read.
"""
from pathlib import Path
import subprocess
import tempfile

ROOT = Path(__file__).resolve().parents[2]
BIN = ROOT / '.build/debug'

check = r'''
import AppKit
import SwiftUI
import NXLibraryCore

/// The theme's ink as the app's light themes have it: white.
enum SeleneTheme {
    static var ink: Color { .white }
    static var inkGray: Double { 1 }
}

struct Board: View {
    let enabled: Bool
    let sampler: ContrastSampler
    var body: some View {
        HStack(spacing: 0) {
            ZStack { Color.white; Text("Over white").font(.system(size: 60, weight: .heavy)).seleneInk() }
            ZStack { Color.black; Text("Over black").font(.system(size: 60, weight: .heavy)).seleneInk() }
        }
        .frame(width: 800, height: 200)
        .seleneContrastRoot(sampler, enabled: enabled)
    }
}

@MainActor func darkest(_ host: NSView, columns: Range<Int>) -> (min: Int, max: Int) {
    let width = 800, height = 200
    var pixels = [UInt8](repeating: 0, count: width * height * 4)
    let context = CGContext(data: &pixels, width: width, height: height, bitsPerComponent: 8, bytesPerRow: width * 4,
                            space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
    host.layer!.render(in: context)
    var low = 255, high = 0
    for row in 60..<140 {
        for column in columns {
            let value = Int(pixels[(row * width + column) * 4 + 1])
            low = min(low, value)
            high = max(high, value)
        }
    }
    return (low, high)
}

@MainActor func settle(_ host: NSView, _ seconds: TimeInterval) {
    let end = Date().addingTimeInterval(seconds)
    while Date() < end {
        host.layoutSubtreeIfNeeded()
        RunLoop.main.run(until: Date().addingTimeInterval(0.05))
    }
}

@main struct Check {
    @MainActor static func main() {
        NSApplication.shared.setActivationPolicy(.prohibited)
        var failures = 0
        func require(_ ok: Bool, _ message: String) {
            if !ok { failures += 1; print("FAIL: \(message)") }
        }
        for enabled in [false, true] {
            let sampler = ContrastSampler.shell
            let host = NSHostingView(rootView: Board(enabled: enabled, sampler: sampler))
            host.frame = NSRect(x: 0, y: 0, width: 800, height: 200)
            let window = NSWindow(contentRect: host.frame, styleMask: [.borderless], backing: .buffered, defer: false)
            window.contentView = host
            sampler.view = host
            settle(host, 0.4)
            sampler.sample()
            settle(host, 0.8)
            // A second look, with the labels' new grays in the picture: nothing flips back.
            sampler.sample()
            settle(host, 0.8)
            let white = darkest(host, columns: 40..<360), black = darkest(host, columns: 440..<760)
            if enabled {
                require(white.min < 60, "the label over white turns dark (darkest \(white.min))")
                require(black.max > 200, "the label over black stays light (lightest \(black.max))")
            } else {
                require(white.min > 200, "off, the label over white keeps the theme's white ink (darkest \(white.min))")
            }
        }
        if failures > 0 { exit(1) }
        print("Adaptive text contrast: a white label over white turns dark, over black stays light, off keeps the ink: PASS")
    }
}
'''

with tempfile.TemporaryDirectory(prefix='adaptive-ink-check-') as folder:
    folder = Path(folder)
    swift = folder / 'check.swift'
    swift.write_text(check)
    executable = folder / 'check'
    subprocess.run(['swift', 'build', '--product', 'NXLibrary'], cwd=ROOT, check=True, stdout=subprocess.DEVNULL)
    subprocess.run(['xcrun', 'swiftc', '-parse-as-library', '-I', str(BIN), str(swift),
                    str(ROOT / 'Sources/NXLibrary/Views/Theme/SeleneInk.swift'),
                    str(BIN / 'NXLibraryCore.o'), '-o', str(executable)], cwd=ROOT, check=True)
    subprocess.run([str(executable)], check=True, timeout=60)

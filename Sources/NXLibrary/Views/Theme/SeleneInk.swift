import AppKit
import Combine
import NXLibraryCore
import SwiftUI

/// Adaptive text contrast (Settings → Look): what a window of SwiftDeck's shows, sampled small so each label can
/// take the gray that reads best on it (`AdaptiveInk`). The window draws itself into an eighth-size bitmap
/// (Core Animation, no screen-recording permission: only SwiftDeck's own drawing), after the screen settles from an
/// input, a label moving or appearing, never on a timer. Metal and video layers (the moonlight, a live
/// wallpaper) are not in the picture: the theme's base colours under them stand in.
@MainActor
final class ContrastSampler {
    /// SwiftDeck's own window, and the panel TV mode draws over apps (over another app, only SwiftDeck's plates
    /// count: what shows through is not SwiftDeck's to read).
    static let shell = ContrastSampler(opaque: true)
    static let overlay = ContrastSampler(opaque: false)

    /// Points of the window per pixel of the picture.
    static let pointsPerPixel: CGFloat = 8
    /// How long the screen must hold still before it is sampled.
    static let settle: TimeInterval = 0.3

    private(set) var map: LuminanceMap?
    let maps = PassthroughSubject<LuminanceMap, Never>()
    weak var view: NSView?
    /// SwiftDeck's window is opaque (black under everything); the overlay is not.
    private let opaque: Bool
    /// When the screen will have held still long enough; a check is scheduled while it is set.
    private var deadline: TimeInterval?

    private init(opaque: Bool) {
        self.opaque = opaque
    }

    /// Samples once the screen has held still for `settle`; every new request pushes it back. Cheap enough for every
    /// moving label to call on every frame: it only moves a time.
    func request() {
        let scheduled = deadline != nil
        deadline = ProcessInfo.processInfo.systemUptime + Self.settle
        if !scheduled { check(after: Self.settle) }
    }

    private func check(after delay: TimeInterval) {
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) { [weak self] in
            MainActor.assumeIsolated {
                guard let self, let deadline = self.deadline else { return }
                let left = deadline - ProcessInfo.processInfo.systemUptime
                if left > 0.01 { return self.check(after: left) }
                self.deadline = nil
                self.capture()
            }
        }
    }

    private func capture() {
        guard let window = view?.window, window.isVisible, window.occlusionState.contains(.visible) else { return }
        sample()
    }

    /// Draws the view small and hands the picture to the labels (`capture` checks first that it is on screen).
    func sample() {
        guard let view, let layer = view.layer else { return }
        let scale = Self.pointsPerPixel
        let width = max(1, Int((view.bounds.width / scale).rounded(.up)))
        let height = max(1, Int((view.bounds.height / scale).rounded(.up)))
        var pixels = [UInt8](repeating: 0, count: width * height * 4)
        let drawn: Bool = pixels.withUnsafeMutableBytes { buffer in
            guard let context = CGContext(data: buffer.baseAddress, width: width, height: height, bitsPerComponent: 8,
                                          bytesPerRow: width * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return false }
            if opaque {
                context.setFillColor(CGColor(gray: 0, alpha: 1))
                context.fill(CGRect(x: 0, y: 0, width: width, height: height))
            }
            context.scaleBy(x: 1 / scale, y: 1 / scale)
            layer.render(in: context)
            return true
        }
        guard drawn else { return }
        let map = LuminanceMap(rgba: pixels, width: width, height: height, scale: scale,
                               bottomUp: layer.isGeometryFlipped || view.isFlipped)
        self.map = map
        maps.send(map)
    }
}

/// Puts the sampler on the window of the view it sits in (the hosting view of the shell or of the overlay).
struct ContrastSamplerHost: NSViewRepresentable {
    let sampler: ContrastSampler

    func makeNSView(context: Context) -> HostView { HostView(sampler: sampler) }
    func updateNSView(_ view: HostView, context: Context) {}

    final class HostView: NSView {
        let sampler: ContrastSampler
        init(sampler: ContrastSampler) {
            self.sampler = sampler
            super.init(frame: .zero)
        }
        required init?(coder: NSCoder) { fatalError("init(coder:) is not used") }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            guard let content = window?.contentView else { return }
            MainActor.assumeIsolated {
                sampler.view = content
                sampler.request()
            }
        }
    }
}

private struct ContrastSamplerKey: EnvironmentKey {
    static let defaultValue: ContrastSampler? = nil
}

private struct AdaptiveInkKey: EnvironmentKey {
    static let defaultValue = false
}

extension EnvironmentValues {
    /// The sampler of the window the view is in; nil (previews, offscreen renders) keeps the theme's ink.
    var seleneContrastSampler: ContrastSampler? {
        get { self[ContrastSamplerKey.self] }
        set { self[ContrastSamplerKey.self] = newValue }
    }

    /// Settings → Look → Adaptive text contrast.
    var seleneAdaptiveInk: Bool {
        get { self[AdaptiveInkKey.self] }
        set { self[AdaptiveInkKey.self] = newValue }
    }
}

extension View {
    /// Text (or a glyph) in the theme's ink at `emphasis` (1 for primary text, 0.75 for secondary…). With adaptive
    /// text contrast on, the whole label takes the gray that reads best on what is behind it instead.
    func seleneInk(_ emphasis: Double = 1) -> some View {
        modifier(SeleneInkModifier(emphasis: emphasis))
    }

    /// The root of a window whose labels adapt: its sampler and the setting.
    func seleneContrastRoot(_ sampler: ContrastSampler, enabled: Bool) -> some View {
        background(ContrastSamplerHost(sampler: sampler))
            .environment(\.seleneContrastSampler, sampler)
            .environment(\.seleneAdaptiveInk, enabled)
    }
}

private struct SeleneInkModifier: ViewModifier {
    let emphasis: Double
    @Environment(\.seleneContrastSampler) private var sampler
    @Environment(\.seleneAdaptiveInk) private var adaptive
    @State private var gray: Double?
    /// The label's frame in its window, kept outside SwiftUI's state: it changes on every frame of a move.
    @State private var place = Place()

    private final class Place {
        var frame: CGRect = .zero
    }

    func body(content: Content) -> some View {
        if adaptive, let sampler {
            content
                .foregroundColor(gray.map { Color(white: $0) } ?? SeleneTheme.ink.opacity(emphasis))
                .animation(.easeOut(duration: 0.25), value: gray)
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { next in
                    place.frame = next
                    sampler.request()
                }
                .onReceive(sampler.maps) { update($0) }
                .onAppear {
                    if let map = sampler.map { update(map) }
                    sampler.request()
                }
        } else {
            content.foregroundColor(SeleneTheme.ink.opacity(emphasis))
        }
    }

    private func update(_ map: LuminanceMap) {
        guard let measured = map.average(in: place.frame) else { return }
        // The label's own glyphs are in the picture: they are taken out with the gray they have now.
        let text = AdaptiveInk.luminance(gray: gray ?? SeleneTheme.inkGray)
        let background = AdaptiveInk.background(measured: measured, text: text)
        let next = AdaptiveInk.gray(on: background, emphasis: emphasis, current: gray)
        if next != gray { gray = next }
    }
}

import AppKit
import NXLibraryCore
import SwiftUI

/// The split's second app, chosen in the free half of the screen while the first app already sits in the other:
/// the Mac's apps in a grid (the session's `DesktopGrid`), the selected one ringed. Drawn by the overlay, driven by
/// the controller; the rows scroll so the selection stays in view.
struct SplitPickerView: View {
    let grid: DesktopGrid<String>
    let catalog: MacAppCatalogModel
    let cell: CGFloat

    private static let header: CGFloat = 110

    var body: some View {
        GeometryReader { proxy in
            let columns = grid.columns
            let width = CGFloat(columns) * cell
            let visibleRows = max(Int((proxy.size.height - Self.header - 40) / cell), 1)
            let row = grid.index / columns
            let rows = (grid.items.count + columns - 1) / columns
            // The selected row stays in view, with one row above it when there is room, and the last rows fill the
            // view at the end.
            let first = min(max(0, row - (visibleRows > 1 ? 1 : 0)), max(0, rows - visibleRows))
            ZStack(alignment: .top) {
                RoundedRectangle(cornerRadius: DesktopLayout.cornerCover, style: .continuous)
                    .fill(Color.black.opacity(0.88))
                RoundedRectangle(cornerRadius: DesktopLayout.cornerCover, style: .continuous)
                    .strokeBorder(SeleneTheme.focus.opacity(0.6), lineWidth: 2)
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(L10n.text("Choose the second app")).font(.system(size: 30, weight: .bold))
                            .foregroundColor(SeleneTheme.ink)
                        Text(L10n.text("It opens in this half of the screen.")).font(.system(size: 16))
                            .foregroundColor(SeleneTheme.ink60)
                    }
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(grid.items.enumerated()), id: \.element) { position, id in
                            if (first..<(first + visibleRows)).contains(position / columns), let app = catalog.byID[id] {
                                tile(app, selected: position == grid.index)
                                    .offset(x: CGFloat(position % columns) * cell,
                                            y: CGFloat(position / columns - first) * cell)
                            }
                        }
                    }
                    .frame(width: width, height: CGFloat(visibleRows) * cell, alignment: .topLeading)
                }
                .padding(.top, 34)
                .frame(width: width)
            }
        }
        .animation(SeleneTheme.quick, value: grid.index)
    }

    private func tile(_ app: MacApp, selected: Bool) -> some View {
        let side = cell * 0.56
        return VStack(spacing: 8) {
            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous).fill(SeleneTheme.glass)
                Image(nsImage: catalog.icon(for: app)).resizable().interpolation(.high)
                    .frame(width: side * 0.72, height: side * 0.72)
                SeleneTileRing(cornerRadius: 18, active: selected)
                    .frame(width: side + 10, height: side + 10)
            }
            .frame(width: side, height: side)
            Text(app.name).font(.system(size: 15, weight: selected ? .semibold : .regular))
                .foregroundColor(selected ? SeleneTheme.ink : SeleneTheme.ink75)
                .lineLimit(1)
                .frame(width: cell - 16)
        }
        .frame(width: cell, height: cell)
        .scaleEffect(selected ? 1.06 : 1)
    }
}

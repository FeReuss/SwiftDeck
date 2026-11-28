import NXLibraryCore
import SwiftUI

/// Search in the app in front (`AppSearchState`): the query, the results above the keyboard (Find in page first,
/// then the app's menu commands), and the keyboard that types it.
struct DesktopSearchView: View {
    let search: AppSearchState

    var body: some View {
        VStack(spacing: 14) {
            HStack(spacing: 12) {
                Image(systemName: "magnifyingglass").font(.system(size: 22, weight: .semibold))
                Text(search.query.isEmpty ? L10n.text("Search commands or the page") : search.query)
                    .font(.system(size: 24, weight: .medium))
                    .foregroundColor(search.query.isEmpty ? SeleneTheme.ink60 : SeleneTheme.ink)
                Rectangle().fill(SeleneTheme.focus).frame(width: 2, height: 26)
                Spacer()
            }
            .padding(.horizontal, 20).frame(height: 60)
            .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(SeleneTheme.glassSolid))

            if !search.results.isEmpty {
                VStack(spacing: 4) {
                    ForEach(Array(search.results.enumerated()), id: \.offset) { index, result in
                        row(result, focused: index == search.resultIndex)
                    }
                }
                .padding(8)
                .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(SeleneTheme.glassSolid))
            }
            OnScreenKeyboardView(keyboard: search.keyboard, keyHeight: 46, hasFocus: search.resultIndex == nil)
        }
        .shadow(color: .black.opacity(0.45), radius: 24, y: 8)
    }

    private func row(_ result: AppSearchResult, focused: Bool) -> some View {
        HStack(spacing: 12) {
            switch result {
            case .findInPage(let query):
                Image(systemName: "doc.text.magnifyingglass").font(.system(size: 18))
                Text(L10n.format("Find “%@” in the page", [query])).font(.system(size: 19, weight: .medium))
                Spacer()
                Text("⌘F").font(.system(size: 16)).foregroundColor(focused ? SeleneTheme.onFocus : SeleneTheme.ink60)
            case .command(let command):
                Image(systemName: "filemenu.and.selection").font(.system(size: 18))
                Text(command.title).font(.system(size: 19, weight: .medium))
                Text(command.path.joined(separator: " › ")).font(.system(size: 15))
                    .foregroundColor(focused ? SeleneTheme.onFocus.opacity(0.75) : SeleneTheme.ink60)
                Spacer()
                if let shortcut = command.shortcut {
                    Text(shortcut).font(.system(size: 16))
                        .foregroundColor(focused ? SeleneTheme.onFocus : SeleneTheme.ink60)
                }
            }
        }
        .foregroundColor(focused ? SeleneTheme.onFocus : SeleneTheme.ink)
        .padding(.horizontal, 14).frame(height: 44)
        .background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(focused ? SeleneTheme.focus : .clear))
        .lineLimit(1)
    }
}

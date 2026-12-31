import AppKit
import MurmurCore
import SwiftUI

/// The window for everything that doesn't fit the menu bar panel.
@MainActor
final class MainWindow {
    @MainActor @Observable
    final class Navigation { var page = MainView.Page.style }

    private let navigation = Navigation()
    private let window: NSWindow

    init(settings: Settings, dictation: DictationController, openSetup: @escaping () -> Void, openTour: @escaping () -> Void) {
        window = NSWindow(contentRect: CGRect(x: 0, y: 0, width: 860, height: 600),
                          styleMask: [.titled, .closable, .miniaturizable, .resizable, .fullSizeContentView],
                          backing: .buffered, defer: true)
        window.title = "Murmur"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        window.isReleasedWhenClosed = false
        window.contentMinSize = CGSize(width: 760, height: 520)
        window.contentViewController = NSHostingController(
            rootView: MainView(settings: settings, dictation: dictation, navigation: navigation, openSetup: openSetup,
                               openTour: openTour))
        window.setContentSize(CGSize(width: 860, height: 600))
        window.center()
        followTheme(of: settings)
    }

    private func followTheme(of settings: Settings) {
        withObservationTracking {
            window.appearance = settings.theme.appearance
            window.isOpaque = settings.theme != .glass
            window.backgroundColor = settings.theme == .glass ? .clear : .windowBackgroundColor
        } onChange: { [weak self] in
            Task { @MainActor in self?.followTheme(of: settings) }
        }
    }

    func open(_ page: MainView.Page) {
        navigation.page = page
        NSApp.activate(ignoringOtherApps: true)
        window.makeKeyAndOrderFront(nil)
    }
}

struct MainView: View {
    enum Page: CaseIterable {
        case style, dictionary, transforms, languages, changes, usage, keys, settings

        var title: String {
            switch self {
            case .style: "Style"
            case .dictionary: "Dictionary"
            case .transforms: "Transforms"
            case .changes: "Changes"
            case .languages: "Languages"
            case .usage: "Usage"
            case .keys: "API Keys"
            case .settings: "Settings"
            }
        }

        var symbol: String {
            switch self {
            case .style: "textformat"
            case .dictionary: "character.book.closed"
            case .transforms: "wand.and.sparkles"
            case .changes: "arrow.left.arrow.right"
            case .languages: "globe"
            case .usage: "chart.bar"
            case .keys: "key"
            case .settings: "gearshape"
            }
        }
    }

    let settings: Settings
    let dictation: DictationController
    @Bindable var navigation: MainWindow.Navigation
    let openSetup: () -> Void
    let openTour: () -> Void
    @State private var pageHeight: CGFloat = 0

    var body: some View {
        HStack(spacing: 0) {
            sidebar
            ScrollView {
                VStack(spacing: 0) {
                    Group {
                        switch navigation.page {
                        case .style: StylePage(settings: settings)
                        case .dictionary: DictionaryPage(settings: settings, dictation: dictation)
                        case .transforms: TransformsPage(settings: settings)
                        case .changes: ChangesPage(change: dictation.lastChange)
                        case .languages: LanguagesPage(settings: settings, dictation: dictation)
                        case .usage: UsagePage(settings: settings)
                        case .keys: KeysPage(changed: dictation.forgetProblems)
                        case .settings:
                            SettingsPage(settings: settings, forgetProblems: dictation.forgetProblems,
                                         openKeys: { navigation.page = .keys }, openSetup: openSetup, openTour: openTour)
                        }
                    }
                    .frame(maxWidth: 760, alignment: .leading)
                    .padding(32)
                    if navigation.page == .dictionary {
                        // In the corner of the window, or below a list that fills it.
                        Spacer(minLength: 0)
                        ReadingDinosaur()
                            .frame(height: 140)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                            .padding([.trailing, .bottom], 18)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: pageHeight, alignment: .top)
            }
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { pageHeight = $0 }
            .background { ThemeBackground(theme: settings.theme) }
        }
        .ignoresSafeArea()
    }

    private var sidebar: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 10) {
                MarkView(height: 22)
                Text("Murmur").font(.system(size: 15, weight: .semibold, design: .rounded))
            }
            .padding(.horizontal, 10)
            .padding(.bottom, 18)
            ForEach(Page.allCases, id: \.self) { page in
                Button { navigation.page = page } label: {
                    Label(page.title, systemImage: page.symbol)
                        .font(.system(size: 13, weight: .medium))
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(Color.primary.opacity(navigation.page == page ? 0.1 : 0), in: .rect(cornerRadius: 8))
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(navigation.page == page ? .isSelected : [])
            }
            Spacer()
        }
        .padding(.horizontal, 12)
        .padding(.top, 52)
        .frame(width: 184)
        .background { ThemeBackground(theme: settings.theme, solid: .sidebar) }
    }
}

/// Title and one line of explanation at the top of a page.
struct PageHeader<Accessory: View>: View {
    let title: String
    let detail: String
    @ViewBuilder var accessory: Accessory

    var body: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.system(size: 26, weight: .semibold, design: .rounded))
                Text(detail).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
            Spacer()
            accessory
        }
    }
}

/// The surface used for cards, with a coral outline when selected.
struct Card: ViewModifier {
    var isSelected = false
    var isHovered = false

    func body(content: Content) -> some View {
        content
            .background(.primary.opacity(isHovered ? 0.075 : 0.045), in: .rect(cornerRadius: 14))
            .overlay {
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(isSelected ? AnyShapeStyle(Color.brandCoral) : AnyShapeStyle(.primary.opacity(0.09)),
                                  lineWidth: isSelected ? 2 : 1)
            }
            .contentShape(.rect(cornerRadius: 14))
    }
}

import SwiftUI

extension Color {
    /// Color that switches between two hex values with the system appearance.
    init(light: UInt32, dark: UInt32) {
        func color(_ hex: UInt32) -> Color {
            Color(
                red: Double((hex >> 16) & 0xFF) / 255,
                green: Double((hex >> 8) & 0xFF) / 255,
                blue: Double(hex & 0xFF) / 255
            )
        }
        #if os(macOS)
        self.init(nsColor: NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua
            return NSColor(isDark ? color(dark) : color(light))
        })
        #else
        self.init(uiColor: UIColor { traits in
            UIColor(traits.userInterfaceStyle == .dark ? color(dark) : color(light))
        })
        #endif
    }

    // These follow the chosen theme; reading them inside a view body re-draws it when the theme changes.
    static var screenTop: Color { AppTheme.shared.shownAppearance == .black ? .black : AppTheme.shared.shownColor.top }
    static var screenBottom: Color { AppTheme.shared.shownAppearance == .black ? .black : AppTheme.shared.shownColor.bottom }
    static var cardBackground: Color { AppTheme.shared.shownAppearance == .black ? AppTheme.shared.shownColor.blackCard : AppTheme.shared.shownColor.card }
    static var cardStroke: Color { AppTheme.shared.shownAppearance == .black ? AppTheme.shared.shownColor.blackStroke : AppTheme.shared.shownColor.stroke }
}

/// Muted sage, sand, clay and slate tones. Each color has a darker variant for light mode text.
enum Palette {
    static var accent: Color { AppTheme.shared.shownColor.accent }
    static let income = Color(light: 0x4C8561, dark: 0x8FC5A0)
    static let loan = Color(light: 0xA9833F, dark: 0xD6B170)
    static let expense = Color(light: 0xBA6657, dark: 0xE0897A)
    static let saving = Color(light: 0x5F8794, dark: 0x9CC0CC)
    /// The savings entry button: a clearer blue than the muted savings tint.
    static let savingsButton = Color(light: 0x2F6FB0, dark: 0x7DB4E8)
    static let balance = Color(light: 0x5B7488, dark: 0x9DB3C2)
    /// The balance chart is always this blue, whatever theme colour is chosen.
    static let chart = Color(light: 0x2F6FB0, dark: 0x6FA8E8)
}

/// Soft gradient with two faint color glows, shared by every screen.
struct AppBackground: View {
    var body: some View {
        // On the black theme the glows are fainter, so the background stays black.
        let glow = AppTheme.shared.shownAppearance == .black ? 0.15 : 1.0
        ZStack {
            LinearGradient(colors: [.screenTop, .screenBottom], startPoint: .top, endPoint: .bottom)
            RadialGradient(
                colors: [Palette.accent.opacity(0.22 * glow), .clear],
                center: .topLeading,
                startRadius: 0,
                endRadius: 460
            )
            RadialGradient(
                colors: [Palette.balance.opacity(0.14 * glow), .clear],
                center: .bottomTrailing,
                startRadius: 0,
                endRadius: 520
            )
        }
        .ignoresSafeArea()
    }
}

extension View {
    func card(padding: CGFloat = 16) -> some View {
        self
            .padding(padding)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.cardStroke)
            }
            .shadow(color: .black.opacity(0.04), radius: 10, y: 3)
    }

    /// Lists sit on the shared background; wrap each Section's rows with `cardRows()`.
    func appListStyle() -> some View {
        #if os(macOS)
        // On the Mac the rows are rounded cards with a margin from the window's edges, as on the iPhone.
        self
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .listStyle(.plain)
            .safeAreaPadding(.horizontal, 20)
            .safeAreaInset(edge: .top, spacing: 0) { Color.clear.frame(height: 10) }
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: 10) }
        #else
        self
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
        #endif
    }

    func cardRows() -> some View {
        #if os(macOS)
        self
            .listRowBackground(RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.cardBackground).padding(.vertical, 3))
            .listRowSeparator(.hidden)
            .listRowInsets(EdgeInsets(top: 10, leading: 16, bottom: 10, trailing: 16))
        #else
        listRowBackground(Color.cardBackground)
        #endif
    }

    /// Draws the row separator itself. The Mac list drops some system separators after returning from
    /// a pushed screen, so rows with a trailing button use this one instead.
    @ViewBuilder func ownSeparator() -> some View {
        self
    }
}

/// A list of sections. On the iPhone a plain list (grouped into rounded cards); on the Mac a scrolling
/// column of `AppSection` cards that fill the window's width (the system grouped form stops at about 700 points).
struct AppList<Content: View>: View {
    @ViewBuilder let content: Content

    var body: some View {
        #if os(macOS)
        ScrollView {
            VStack(alignment: .leading, spacing: 18) { content }
                .padding(.horizontal, 20)
                .padding(.vertical, 14)
        }
        #else
        List { content }
        #endif
    }
}

/// A section of an `AppList`: a plain `Section` on the iPhone, a rounded card with lines between its rows on the Mac.
struct AppSection<Header: View, Footer: View, Content: View>: View {
    let header: Header
    let footer: Footer
    let content: Content

    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header, @ViewBuilder footer: () -> Footer) {
        self.header = header()
        self.footer = footer()
        self.content = content()
    }

    var body: some View {
        #if os(macOS)
        VStack(alignment: .leading, spacing: 8) {
            header
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
            VStack(spacing: 0) {
                Group(subviews: content) { rows in
                    ForEach(rows) { row in
                        row
                            .padding(.horizontal, 18)
                            .padding(.vertical, 9)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        if row.id != rows.last?.id {
                            Divider().padding(.horizontal, 18)
                        }
                    }
                }
            }
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 20, style: .continuous).strokeBorder(Color.cardStroke) }
            footer
                .font(.footnote)
                .foregroundStyle(.secondary)
                .padding(.horizontal, 6)
        }
        #else
        Section {
            content
        } header: {
            header
        } footer: {
            footer
        }
        #endif
    }
}

extension AppSection where Header == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.init(content: content, header: { EmptyView() }, footer: footer)
    }
}

extension AppSection where Footer == EmptyView {
    init(@ViewBuilder content: () -> Content, @ViewBuilder header: () -> Header) {
        self.init(content: content, header: header, footer: { EmptyView() })
    }
}

extension AppSection where Header == EmptyView, Footer == EmptyView {
    init(@ViewBuilder content: () -> Content) {
        self.init(content: content, header: { EmptyView() }, footer: { EmptyView() })
    }
}

struct AmountText: View {
    let amount: Double
    var tint: Color = .primary

    var body: some View {
        if Privacy.shared.hidden {
            Text("•••").foregroundStyle(tint).fontWeight(.semibold).accessibilityLabel("сумма скрыта")
        } else if amount == 0 {
            Text("–").foregroundStyle(.tertiary).accessibilityLabel("ноль")
        } else {
            Text(amount, format: .number.precision(.fractionLength(AppSettings.shared.showDecimals ? 0...2 : 0...0)))
                .foregroundStyle(tint)
                .monospacedDigit()
                .fontWeight(.semibold)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
    }
}

extension View {
    /// The one size for tile titles and list headings, so they match everywhere.
    func headingFont() -> some View {
        #if os(macOS)
        font(.system(size: 19, weight: .semibold))
        #else
        font(.body.weight(.semibold))
        #endif
    }
}

extension View {
    /// Month rows of the lists on the Mac: title 17, second line 14.
    func rowTitle() -> some View {
        #if os(macOS)
        font(.system(size: 17))
        #else
        self
        #endif
    }

    /// The name of a line (an income, a living cost, an extra expense): two points larger than before.
    func nameFont() -> some View {
        #if os(macOS)
        font(.system(size: 24))
        #else
        font(.system(size: 19))
        #endif
    }

    func rowSubtitle() -> some View {
        #if os(macOS)
        font(.system(size: 14))
        #else
        font(.callout)
        #endif
    }
}

struct StatTile: View {
    let title: String
    let value: Double
    let icon: String
    let tint: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.callout.weight(.bold))
                    .foregroundStyle(tint)
                    .frame(width: 28, height: 28)
                    .background(tint.opacity(0.16), in: Circle())
                Text(title)
                    .headingFont()
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8) // "Накопления" must not wrap and make its tile taller
            }
            Text(value, format: .number.precision(.fractionLength(0)))
                .font(.title.weight(.bold).monospacedDigit())
                .lineLimit(1)
                .minimumScaleFactor(0.6)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
    }
}

extension StatTile {
    /// The tile as a button, for tiles that lead somewhere.
    func button(hint: String, action: @escaping () -> Void) -> some View {
        Button(action: action) { self }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
            .accessibilityHint(hint)
    }
}

struct BalancePill: View {
    let amount: Double

    var body: some View {
        let tint = amount < 0 ? Palette.expense : Palette.income
        Text(amount, format: .number.precision(.fractionLength(AppSettings.shared.showDecimals ? 0...2 : 0...0)))
            .font(.body.weight(.bold).monospacedDigit())
            .foregroundStyle(tint)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(tint.opacity(0.15), in: Capsule())
    }
}

struct AmountLine: View {
    let title: String
    let amount: Double
    var tint: Color = .primary

    var body: some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            AmountText(amount: amount, tint: tint)
        }
        .font(.body)
        .accessibilityElement(children: .combine)
    }
}

/// A trash button in the plain secondary colour that turns red under the pointer, or while pressed.
struct HoverDeleteButton: View {
    let label: String
    var idleColor: Color = .secondary
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            Image(systemName: "trash")
                .padding(10)
                .contentShape(Rectangle())
        }
        .buttonStyle(TrashButtonStyle(hovering: hovering, idleColor: idleColor))
        .onHover { hovering = $0 }
        .animation(.easeOut(duration: 0.12), value: hovering)
        #if os(macOS)
        .help("Удалить")
        #endif
        .accessibilityLabel(label)
    }
}

private struct TrashButtonStyle: ButtonStyle {
    let hovering: Bool
    let idleColor: Color

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(hovering || configuration.isPressed ? Palette.expense : idleColor)
    }
}

/// An amount on a tinted pill.
struct AmountPill: View {
    let amount: Double
    let tint: Color

    var body: some View {
        AmountText(amount: amount, tint: tint)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(minWidth: 80)
            .background(tint.opacity(0.14), in: Capsule())
    }
}

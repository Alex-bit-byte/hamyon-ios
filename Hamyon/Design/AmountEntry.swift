import SwiftUI

/// The big amount cell of the add forms. On the iPhone it is typed on `AmountKeypad`, so there is
/// no tap needed to start; on the Mac it is a text field and Return moves to the next row.
struct AmountField<F: Hashable>: View {
    let placeholder: String
    @Binding var text: String
    let tint: Color
    let id: F
    var focus: FocusState<F?>.Binding
    /// iPhone: whether the keypad is typing into this cell.
    var isActive = true
    var onActivate: () -> Void = {}
    let onSubmit: () -> Void

    var body: some View {
        #if os(iOS)
        let highlighted = isActive && focus.wrappedValue == nil
        Button {
            focus.wrappedValue = nil
            onActivate()
        } label: {
            HStack {
                Text(text.isEmpty ? placeholder : text)
                    .foregroundStyle(text.isEmpty ? tint.opacity(0.5) : tint)
                Spacer(minLength: 0)
            }
            .font(.app(.title2).weight(.bold))
            .frame(minHeight: 36)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .modifier(AmountCellStyle(tint: tint, highlighted: highlighted))
        #else
        TextField(placeholder, text: $text)
            .focused(focus, equals: id)
            .submitLabel(.next)
            .onSubmit(onSubmit)
            .font(.app(.title3).weight(.bold))
            .foregroundStyle(tint)
            .modifier(AmountCellStyle(tint: tint, highlighted: focus.wrappedValue == id))
        #endif
    }
}

private struct AmountCellStyle: ViewModifier {
    let tint: Color
    let highlighted: Bool

    func body(content: Content) -> some View {
        content
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
            .background(tint.opacity(0.16), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .strokeBorder(tint.opacity(highlighted ? 0.9 : 0.4), lineWidth: highlighted ? 2 : 1)
            }
    }
}

/// Number pad that sits under the form while an amount is being typed.
struct AmountKeypad: View {
    @Binding var text: String
    var nextTitle = "Далее"
    let onNext: () -> Void

    private let rows = [["1", "2", "3"], ["4", "5", "6"], ["7", "8", "9"]]

    var body: some View {
        VStack(spacing: 8) {
            Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                ForEach(rows, id: \.self) { row in
                    GridRow {
                        ForEach(row, id: \.self) { key($0) }
                    }
                }
                GridRow {
                    key(",")
                    key("0")
                    Button { if !text.isEmpty { text.removeLast() } } label: {
                        Image(systemName: "delete.left")
                            .font(.app(.title3).weight(.medium))
                            .frame(maxWidth: .infinity, minHeight: 48)
                            .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Стереть")
                }
            }
            Button(action: onNext) {
                Text(nextTitle)
                    .font(.app(.headline))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, minHeight: 48)
                    .glassEffect(.regular.tint(Palette.accentStrong).interactive(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.top, 10)
        .padding(.bottom, 6)
        .background(.bar)
    }

    private func key(_ symbol: String) -> some View {
        Button { press(symbol) } label: {
            Text(symbol)
                .font(.app(.title2).weight(.medium))
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, minHeight: 48)
                .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    /// Digits, one separator, at most two decimals, no leading zero pile-up.
    private func press(_ symbol: String) {
        if symbol == "," {
            guard !text.contains(","), !text.contains(".") else { return }
            text += text.isEmpty ? "0," : ","
            return
        }
        if let separator = text.firstIndex(where: { $0 == "," || $0 == "." }),
           text.distance(from: separator, to: text.endIndex) > 2 { return }
        guard text.count < 12 else { return }
        text = text == "0" ? symbol : text + symbol
    }
}

private struct PanelDismissKey: EnvironmentKey {
    static let defaultValue: (() -> Void)? = nil
}

extension EnvironmentValues {
    /// Set inside the Mac window panel, where the system `dismiss` does not apply.
    var panelDismiss: (() -> Void)? {
        get { self[PanelDismissKey.self] }
        set { self[PanelDismissKey.self] = newValue }
    }
}

/// Closes whichever presentation the form is in: a system sheet or the window panel.
struct SheetCloser: DynamicProperty {
    @Environment(\.dismiss) private var system
    @Environment(\.panelDismiss) private var panel

    var isPanel: Bool { panel != nil }

    func callAsFunction() {
        if let panel { panel() } else { system() }
    }
}

extension View {
    /// The add and edit forms: a sheet on the iPhone, a panel that rises from the bottom of the window on the Mac.
    /// `height` is the panel's height on the Mac; leave it out for a tall panel (forms with a keypad).
    func entryPanel<Panel: View>(
        isPresented: Binding<Bool>,
        height: CGFloat? = nil,
        fillsWindow: Bool = false,
        onDismiss: (() -> Void)? = nil,
        @ViewBuilder content: @escaping () -> Panel
    ) -> some View {
        #if os(macOS)
        modifier(EntryPanel(isPresented: isPresented, height: height, fillsWindow: fillsWindow, onDismiss: onDismiss, panel: content))
        #else
        sheet(isPresented: isPresented, onDismiss: onDismiss, content: content)
        #endif
    }

    func entryPanel<Item: Identifiable, Panel: View>(item: Binding<Item?>, height: CGFloat? = nil, @ViewBuilder content: @escaping (Item) -> Panel) -> some View {
        #if os(macOS)
        modifier(EntryPanel(isPresented: Binding(
            get: { item.wrappedValue != nil },
            set: { if !$0 { item.wrappedValue = nil } }
        ), height: height, fillsWindow: false, onDismiss: nil) {
            // A new request is a new form, never the previous one with its old state.
            if let value = item.wrappedValue { content(value).id(value.id) }
        })
        #else
        sheet(item: item, content: content)
        #endif
    }
}

#if os(macOS)
/// Dims the window and slides the form up from its bottom edge, staying inside the window.
private struct EntryPanel<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let height: CGFloat?
    /// Covers the whole window instead of rising to a set size.
    let fillsWindow: Bool
    let onDismiss: (() -> Void)?
    @ViewBuilder let panel: () -> Panel

    func body(content: Content) -> some View {
        content
            .overlay {
                GeometryReader { geo in
                    ZStack(alignment: .bottom) {
                        if isPresented {
                            Color.black.opacity(0.35)
                                .contentShape(Rectangle())
                                .onTapGesture { isPresented = false }
                                .transition(.opacity)
                            panel()
                                .environment(\.panelDismiss, { isPresented = false })
                                .frame(
                                    width: fillsWindow ? geo.size.width : min(geo.size.width - 48, 640),
                                    height: fillsWindow ? geo.size.height : min(geo.size.height - 16, height ?? 760)
                                )
                                .background(Color.screenBottom)
                                .clipShape(UnevenRoundedRectangle(topLeadingRadius: 20, topTrailingRadius: 20))
                                .shadow(color: .black.opacity(0.3), radius: 18, y: -4)
                                .onExitCommand { isPresented = false }
                                .transition(.move(edge: .bottom))
                        }
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                .allowsHitTesting(isPresented)
            }
            .animation(.easeOut(duration: 0.3), value: isPresented)
            .onChange(of: isPresented) { was, now in
                if was && !now { onDismiss?() }
            }
    }
}
#endif

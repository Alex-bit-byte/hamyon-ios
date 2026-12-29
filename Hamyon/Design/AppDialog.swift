import SwiftUI

/// One button of an `appDialog`. A destructive choice is the muted red, a primary one the app's green.
struct DialogChoice: Identifiable {
    enum Kind { case destructive, primary }

    let id = UUID()
    let title: String
    var icon: String?
    var kind = Kind.destructive
    let action: () -> Void
}

private struct DialogContent {
    let title: String
    let message: String?
    let choices: [DialogChoice]
}

private struct DialogToken: Identifiable {
    let id = 0
}

extension View {
    /// A confirmation with several choices, shown as a sheet in the look of the app.
    func appDialog<Item: Identifiable>(
        item: Binding<Item?>,
        title: @escaping (Item) -> String,
        message: @escaping (Item) -> String? = { _ in nil },
        choices: @escaping (Item) -> [DialogChoice]
    ) -> some View {
        modifier(AppDialogModifier(item: item) { value in
            DialogContent(title: title(value), message: message(value), choices: choices(value))
        })
    }

    func appDialog(
        isPresented: Binding<Bool>,
        title: String,
        message: String? = nil,
        choices: [DialogChoice]
    ) -> some View {
        let token = Binding<DialogToken?>(
            get: { isPresented.wrappedValue ? DialogToken() : nil },
            set: { if $0 == nil { isPresented.wrappedValue = false } }
        )
        return modifier(AppDialogModifier(item: token) { _ in
            DialogContent(title: title, message: message, choices: choices)
        })
    }
}

private struct AppDialogModifier<Item: Identifiable>: ViewModifier {
    @Binding var item: Item?
    let content: (Item) -> DialogContent
    @State private var chosen: DialogChoice?

    func body(content body: Content) -> some View {
        // The choice runs once the dialog is gone. Run at once, it could take away the screen under the dialog
        // (a wipe, a deleted goal), and the dialog hung over the next screen as a white box.
        // So `item` is already nil in the choice's action: it must capture what it needs.
        body.sheet(item: $item) {
            let choice = chosen
            chosen = nil
            choice?.action()
        } content: { value in
            DialogSheet(content: content(value)) { chosen = $0 }.appAppearance()
        }
    }
}

private struct MacDialogSheet: View {
    let content: DialogContent
    let choose: (DialogChoice) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 380

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(content.title).font(.app(.title2).weight(.bold))
            if let message = content.message {
                Text(message)
                    .foregroundStyle(Palette.note)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 10) {
                ForEach(content.choices) { choice in
                    button(choice.title, icon: choice.icon, fill: choice.kind == .destructive ? Palette.expense : Palette.accent, text: .white) {
                        choose(choice)
                    }
                }
                button(tr("Отмена"), icon: nil, fill: Color.cardBackground, text: .primary, stroke: Color.cardStroke) {}
                    .keyboardShortcut(.cancelAction)
            }
            .padding(.top, 6)
        }
        .padding(24)
        .frame(minWidth: 380)
        .background {
            // The sheet is only as tall as its content, so a short dialog does not fill the phone.
            GeometryReader { proxy in
                Color.clear.onAppear { height = proxy.size.height }
            }
        }
        .background { AppBackground() }
        .presentationDetents([.height(height)])
        .presentationDragIndicator(.visible)
    }

    private func button(_ title: String, icon: String?, fill: Color, text: Color, stroke: Color? = nil, action: @escaping () -> Void) -> some View {
        Button {
            action()
            dismiss()
        } label: {
            HStack(spacing: 8) {
                if let icon { Image(systemName: icon) }
                Text(title)
            }
            .font(.app(.body).weight(.semibold))
            .foregroundStyle(text)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 13)
            .background(fill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay {
                if let stroke { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(stroke) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// The content of a small sheet: on the iPhone the sheet is exactly as tall as what is in it,
/// with no empty strip at the top or the bottom. Goes inside the sheet's NavigationStack.
struct FittedSheet<Content: View>: View {
    @ViewBuilder let content: Content
    @State private var inside: CGFloat = 130
    @State private var bar: CGFloat = 70
    #if os(iOS)
    /// The sheet stands still: from here on a change of the content moves it smoothly.
    @State private var risen = false
    /// The height being left while the sheet moves to a new one. The system glides only between two known heights.
    @State private var leaving: CGFloat?
    @State private var selected = PresentationDetent.height(200)
    #endif

    /// The home indicator's strip, taken from the screen: inside a rising sheet it reads zero until the end,
    /// and the sheet would drop by it with a jerk. On the iPad the sheet stands clear of the strip.
    private var home: CGFloat {
        #if os(iOS)
        guard UIDevice.current.userInterfaceIdiom == .phone else { return 0 }
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        return scenes.flatMap(\.windows).first(where: \.isKeyWindow)?.safeAreaInsets.bottom ?? 0
        #else
        return 0
        #endif
    }

    #if os(iOS)
    private var height: CGFloat { bar + inside - home }
    #endif

    var body: some View {
        #if os(macOS)
        ScrollView { content }.background { AppBackground() }
        #else
        ScrollView {
            content.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { inside = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        // While the sheet rises the list still ends above the home indicator's strip: cut there or blurred by
        // the system's edge effect, the last button was covered by a pale box for a quarter of a second.
        .scrollClipDisabled()
        .scrollEdgeEffectHidden(true, for: .bottom)
        // The last button may stand on the home indicator's strip: the content brings its own bottom padding.
        .ignoresSafeArea(.container, edges: .bottom)
        .onGeometryChange(for: CGFloat.self) { $0.safeAreaInsets.top } action: { bar = $0 }
        // The sheet itself is painted: a background of the content reached the bottom strip only once the sheet stood still.
        .presentationBackground { AppBackground() }
        .presentationDetents(Set([height, leaving ?? height].map { PresentationDetent.height($0) }), selection: $selected)
        .presentationDragIndicator(.hidden)
        .onChange(of: height, initial: true) { old, new in
            if risen, old != new { leaving = old }
            selected = .height(new)
        }
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            risen = true
        }
        .task(id: leaving) {
            guard leaving != nil else { return }
            try? await Task.sleep(for: .milliseconds(600))
            if !Task.isCancelled { leaving = nil }
        }
        #endif
    }
}

/// The phone version: "Отмена" and the title in the bar as in the other sheets of the app, right under it
/// the message and the choices. The sheet is exactly as tall as they are.
private struct PhoneDialogSheet: View {
    let content: DialogContent
    let choose: (DialogChoice) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            FittedSheet {
                VStack(spacing: 10) {
                    if let message = content.message {
                        // Plain words with no card behind them: on a card they looked like a field to type in.
                        Text(message)
                            .font(.app(.subheadline))
                            .foregroundStyle(Palette.note)
                            .multilineTextAlignment(.center)
                            .fixedSize(horizontal: false, vertical: true)
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, 8)
                            .padding(.bottom, 6)
                    }
                    ForEach(content.choices) { choice in
                        Button {
                            choose(choice)
                            dismiss()
                        } label: {
                            HStack(spacing: 8) {
                                if let icon = choice.icon { Image(systemName: icon) }
                                Text(choice.title)
                            }
                            .font(.app(.body).weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity, minHeight: 52)
                            .background(choice.kind == .destructive ? Palette.expense : Palette.accentStrong, in: Capsule())
                            .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, 20)
                .padding(.top, 6)
                .padding(.bottom, 20)
            }
            .navigationTitle(content.title)
            #if os(iOS)
            .navigationBarTitleDisplayMode(.inline)
            #endif
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
            }
        }
    }
}

private struct DialogSheet: View {
    let content: DialogContent
    let choose: (DialogChoice) -> Void

    var body: some View {
        #if os(macOS)
        MacDialogSheet(content: content, choose: choose)
        #else
        PhoneDialogSheet(content: content, choose: choose)
        #endif
    }
}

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

    func body(content body: Content) -> some View {
        body.sheet(item: $item) { value in
            DialogSheet(content: content(value)).appAppearance()
        }
    }
}

private struct MacDialogSheet: View {
    let content: DialogContent
    @Environment(\.dismiss) private var dismiss
    @State private var height: CGFloat = 380

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text(content.title).font(.app(.title2).weight(.bold))
            if let message = content.message {
                Text(message)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            VStack(spacing: 10) {
                ForEach(content.choices) { choice in
                    button(choice.title, icon: choice.icon, fill: choice.kind == .destructive ? Palette.expense : Palette.accent, text: .white) {
                        choice.action()
                    }
                }
                button("Отмена", icon: nil, fill: Color.cardBackground, text: .primary, stroke: Color.cardStroke) {}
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

/// The phone version is built like the other sheets of the app: "Отмена" and the title in the bar,
/// the message as plain text and each choice as a coloured row.
private struct PhoneDialogSheet: View {
    let content: DialogContent
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                if let message = content.message {
                    // Plain words with no card behind them: on a card they looked like a field to type in.
                    Section {
                        Text(message)
                            .font(.app(.subheadline))
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .frame(maxWidth: .infinity)
                            .listRowBackground(Color.clear)
                    }
                }
                ForEach(content.choices) { choice in
                    Section {
                        Button {
                            choice.action()
                            dismiss()
                        } label: {
                            HStack(spacing: 8) {
                                if let icon = choice.icon { Image(systemName: icon) }
                                Text(choice.title)
                            }
                            .font(.app(.body).weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                        }
                        .listRowBackground(choice.kind == .destructive ? Palette.expense : Palette.accent)
                    }
                }
            }
            .formStyle(.grouped)
            #if os(iOS)
            .listSectionSpacing(10)
            #endif
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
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
        .presentationDetents([.height(height)])
    }

    /// Bar, the message (about 22 points per line of text) and a row of about 56 points per choice.
    private var height: CGFloat {
        let lines = content.message.map { ceil(Double($0.count) / 34) } ?? 0
        let message = content.message == nil ? 0 : 40 + 22 * CGFloat(lines)
        return 78 + message + CGFloat(content.choices.count) * 62
    }
}

private struct DialogSheet: View {
    let content: DialogContent

    var body: some View {
        #if os(macOS)
        MacDialogSheet(content: content)
        #else
        PhoneDialogSheet(content: content)
        #endif
    }
}

import SwiftUI

/// At the top of Home while the demo data are shown: says so and takes them away.
struct DemoCard: View {
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @State private var removing = false

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "sparkles")
                .font(.app(size: 18, weight: .semibold))
                .foregroundStyle(Palette.accent)
                .accessibilityHidden(true)
            Text("Это демо-данные")
                .font(.app(size: 15, weight: .bold))
                .frame(maxWidth: .infinity, alignment: .leading)
            Button { removing = true } label: {
                Text("Удалить")
                    .font(.app(size: 14, weight: .semibold))
                    .foregroundStyle(Palette.expense)
                    .padding(.horizontal, 14)
                    .frame(minHeight: 34)
                    .background(Palette.expense.opacity(0.12), in: Capsule())
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel("Удалить демо-данные")
        }
        .padding(.leading, 16)
        .padding(.trailing, 10)
        .padding(.vertical, 8)
        .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 18, style: .continuous).strokeBorder(Color.cardStroke) }
        .appDialog(isPresented: $removing,
                   title: tr("Удалить демо-данные?"),
                   message: tr("Вернутся ваши счета и записи. Всё, что вы записали среди демо-данных, тоже удалится."),
                   choices: [DialogChoice(title: tr("Удалить демо-данные"), icon: "trash") {
                       store.removeDemo()
                       router.resetToHome()
                   }])
    }
}

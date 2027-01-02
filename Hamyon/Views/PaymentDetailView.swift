import SwiftUI

/// A planned payment: when and how it is paid, what to do with the nearest date and the records it made.
/// The pencil changes it.
struct PaymentDetailView: View {
    let paymentID: UUID
    @Environment(Store.self) private var store
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var confirmingDelete = false

    var body: some View {
        let book = store.book
        if let payment = book.planned.first(where: { $0.id == paymentID }) {
            List {
                ListSection { description(payment, book: book) }.cardRows()
                if book.nextDate(of: payment) != nil {
                    ListSection {
                        Button { store.confirm(planned: payment.id) } label: { Label("Записать", systemImage: "checkmark.circle") }
                        Button { store.skip(planned: payment.id) } label: { Label("Пропустить", systemImage: "forward.end") }
                    }
                    .cardRows()
                }
                if let last = book.lastHandled(of: payment) { undo(last, of: payment) }
                ListSection(tr("Записи")) {
                    let records = book.records.filter { $0.plannedPaymentID == payment.id }.sorted { $0.date > $1.date }
                    if records.isEmpty { Text("Записей пока нет").foregroundStyle(Palette.note) }
                    ForEach(records) { record in
                        Button { router.edit(record) } label: { RecordRow(record: record, book: book) }.buttonStyle(.plain)
                    }
                }
                .cardRows()
                ListSection {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Удалить платёж", systemImage: "trash").foregroundStyle(Palette.expense)
                    }
                }
                .cardRows()
            }
            .appListStyle()
            .navigationTitle(payment.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .automatic) { Button { editing = true } label: { Label("Изменить", systemImage: "pencil") } }
            }
            .entryPanel(isPresented: $editing, height: 780) { PlannedScreen(payment: payment).appAppearance() }
            .appDialog(isPresented: $confirmingDelete, title: tr("Удалить «\(payment.name)»?"), message: tr("Уже сделанные записи останутся."),
                       choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(planned: payment.id); dismiss() }])
        } else {
            EmptyHint(title: tr("Платёж удалён"), message: "", icon: "trash")
        }
    }

    private func description(_ payment: PlannedPayment, book: Book) -> some View {
        let category = book.category(payment.categoryID)
        let next = book.nextDate(of: payment)
        return VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                HeroAmount(caption: payment.type == .transfer ? payment.type.title : category?.name ?? payment.type.title,
                           amount: payment.amount, currency: book.currency(of: payment.accountID))
                IconBadge(icon: payment.type == .transfer ? "arrow.left.arrow.right" : (category?.icon ?? "calendar.badge.clock"),
                          tint: category.map { AppColors.color($0.color) } ?? Palette.balance, size: 44)
            }
            HStack {
                Text("Ближайший платёж").foregroundStyle(Palette.note)
                Spacer()
                Text(next?.dayTitle ?? tr("Завершён"))
                    .foregroundStyle(next.map { $0 < Date.now.startOfDay } == true ? Palette.expense : .primary)
            }
            AmountLineText(title: tr("Повтор"), value: payment.repeatUnit == .none || payment.repeatEvery <= 1
                           ? payment.repeatUnit.title : tr("Каждые \(payment.repeatEvery) \(payment.repeatUnit.short)"))
            if payment.repeatUnit != .none, let end = payment.endDate {
                AmountLineText(title: tr("Последний платёж не позже"), value: end.shortDate)
            }
            AmountLineText(title: tr("Счёт"), value: book.account(payment.accountID)?.name ?? "")
            if payment.type == .transfer, let to = book.account(payment.toAccountID ?? payment.accountID) {
                AmountLineText(title: tr("На счёт"), value: to.name)
            }
            if !payment.payee.isEmpty { AmountLineText(title: tr("Получатель"), value: payment.payee) }
            AmountLineText(title: tr("Списание"), value: payment.autoConfirm ? tr("Автоматически") : tr("С подтверждением"))
            AmountLineText(title: tr("Напоминать"), value: reminders(payment))
            let labels = payment.labelIDs.compactMap { book.label($0)?.name }
            if !labels.isEmpty { AmountLineText(title: tr("Метки"), value: labels.joined(separator: ", ")) }
            if !payment.note.isEmpty { Text(payment.note).foregroundStyle(Palette.note) }
        }
    }

    private func reminders(_ payment: PlannedPayment) -> String {
        guard payment.remind else { return tr("Нет") }
        let days = [payment.remindsDayBefore ? tr("Накануне") : nil, payment.remindsOnDay ? tr("В день платежа") : nil].compactMap(\.self)
        return days.isEmpty ? tr("Нет") : days.joined(separator: ", ")
    }

    private func undo(_ last: (date: Date, record: Record?), of payment: PlannedPayment) -> some View {
        ListSection {
            Button { store.undoLast(planned: payment.id) } label: {
                let day = last.date.formatted(.dateTime.day().month(.wide).locale(Language.shared.locale))
                Label(last.record == nil ? "Отменить пропуск за \(day)" : "Отменить запись за \(day)", systemImage: "arrow.uturn.backward")
            }
        } footer: {
            if payment.autoConfirm {
                Text("Сначала выключите автозапись, иначе он запишется снова.")
            } else {
                Text(last.record == nil ? "Платёж снова будет ждать подтверждения." : "Запись удалится, платёж снова будет ждать.")
            }
        }
        .cardRows()
    }
}

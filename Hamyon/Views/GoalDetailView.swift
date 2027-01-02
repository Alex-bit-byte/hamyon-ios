import SwiftUI

/// A goal: how much is saved, what to do next and every time money was put in or taken out. The pencil changes it.
struct GoalDetailView: View {
    let goalID: UUID
    @Environment(Store.self) private var store
    @Environment(\.dismiss) private var dismiss
    @State private var editing = false
    @State private var depositing = false
    @State private var confirmingDelete = false
    @State private var paywall: PlusFeature?

    var body: some View {
        let book = store.book
        if let goal = book.goals.first(where: { $0.id == goalID }) {
            let reached = goal.state == .reached
            List {
                ListSection {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(alignment: .top) {
                            // A reached goal holds nothing any more: what it was for says more than a zero.
                            HeroAmount(caption: reached ? tr("Достигнута") : tr("Накоплено"), amount: reached ? goal.target : goal.saved, currency: book.baseCurrency)
                            IconBadge(icon: goal.icon, tint: AppColors.color(goal.color), size: 44)
                        }
                        ProgressBar(value: reached ? 1 : Book.progress(of: goal), warnAt: 2, tint: AppColors.color(goal.color))
                        if !reached {
                            AmountLine(title: tr("Нужно накопить"), amount: Money.double(goal.target))
                            AmountLine(title: tr("Осталось накопить"), amount: Money.double(max(0, goal.target - goal.saved)))
                            if goal.state == .active, let monthly = Book.monthlyNeeded(for: goal) {
                                AmountLine(title: tr("Откладывать в месяц"), amount: Money.double(monthly), tint: Palette.savingsButton)
                            }
                        }
                        if let date = goal.desiredDate { AmountLineText(title: tr("Желаемая дата"), value: date.shortDate) }
                        if goal.state == .paused { AmountLineText(title: tr("Состояние"), value: goal.state.title) }
                        if !goal.note.isEmpty { Text(goal.note).foregroundStyle(Palette.note) }
                    }
                }
                .cardRows()
                actions(goal, book: book)
                ListSection(tr("История")) {
                    let entries = history(of: goal)
                    if entries.isEmpty { Text("Пока ничего не внесено").foregroundStyle(Palette.note) }
                    ForEach(entries) { entry in
                        HStack {
                            Text(entry.date.timeIntervalSince1970 > 0 ? entry.date.shortDate : tr("Раньше"))
                            Spacer()
                            Text(Money.format(entry.amount, book.baseCurrency, sign: true))
                                .fontWeight(.semibold).monospacedDigit()
                                .foregroundStyle(entry.amount < 0 ? Palette.expense : Palette.income)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .cardRows()
                ListSection {
                    Button(role: .destructive) { confirmingDelete = true } label: {
                        Label("Удалить цель", systemImage: "trash").foregroundStyle(Palette.expense)
                    }
                }
                .cardRows()
            }
            .appListStyle()
            .navigationTitle(goal.name)
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .automatic) { Button { editing = true } label: { Label("Изменить", systemImage: "pencil") } }
            }
            .entryPanel(isPresented: $editing, height: 760) { GoalScreen(goal: goal).appAppearance() }
            .entryPanel(isPresented: $depositing, height: 520) { GoalDeposit(goal: goal, withdrawOnly: goal.isFull).appAppearance() }
            .paywall($paywall)
            .appDialog(isPresented: $confirmingDelete, title: tr("Удалить цель «\(goal.name)»?"), message: tr("Это нельзя отменить."),
                       choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { store.delete(goal: goal.id); dismiss() }])
        } else {
            EmptyHint(title: tr("Цель удалена"), message: "", icon: "trash")
        }
    }

    /// Newest first. What was saved before the dates were kept goes last, without a date.
    private func history(of goal: Goal) -> [GoalEntry] {
        var entries = goal.deposits ?? []
        let undated = goal.saved - entries.reduce(Minor(0)) { $0 + $1.amount }
        if undated != 0 { entries.append(GoalEntry(id: goal.id, date: Date(timeIntervalSince1970: 0), amount: undated)) }
        return entries.sorted { $0.date > $1.date }
    }

    private func actions(_ goal: Goal, book: Book) -> some View {
        ListSection {
            if goal.state == .reached {
                Button { Entitlements.shared.attempt(.goals, in: book, paywall: { paywall = $0 }) { store.repeatGoal(goal.id) } } label: {
                    Label("Повторить", systemImage: "arrow.clockwise")
                }
            } else {
                Button { depositing = true } label: {
                    Label(goal.isFull ? "Снять" : "Внести или снять", systemImage: "plus.forwardslash.minus")
                }
                let paused = goal.state == .paused
                Button { var changed = goal; changed.state = paused ? .active : .paused; store.save(changed) } label: {
                    Label(paused ? "Продолжить" : "Пауза", systemImage: paused ? "play" : "pause")
                }
            }
        }
        .cardRows()
    }
}

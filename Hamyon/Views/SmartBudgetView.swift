import SwiftUI

/// The window of suggested budgets: look, choose, change, then they become ordinary budgets.
struct SmartBudgetView: View {
    @Environment(Store.self) private var store
    private let close = SheetCloser()
    @State private var mode = BudgetMode.usual
    /// Rows the user switched off.
    @State private var switched: Set<UUID> = []
    /// Old budgets whose "replace" switch the user changed from its default.
    @State private var kept: Set<UUID> = []
    @State private var confirming = false
    /// Limits typed by hand; the other rows follow the mode.
    @State private var typed: [UUID: String] = [:]
    /// Rows whose "essential" mark the user changed from the default.
    @State private var flipped: Set<UUID> = []

    private var book: Book { store.book }

    var body: some View {
        let advice = book.budgetAdvice()
        FormChrome {
            Form {
                if advice.items.isEmpty {
                    Section {
                        EmptyHint(title: "Пока мало данных",
                                  message: "Нужен хотя бы один полный месяц записей о расходах с категориями. Рекомендация появится после него.",
                                  icon: "calendar.badge.clock")
                    }
                    .cardRows()
                } else {
                    Section {
                        Picker("Режим", selection: $mode) {
                            ForEach(BudgetMode.allCases) { Text($0.title).tag($0) }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()
                    } footer: {
                        Text("\(mode.hint) \(basis(advice.months))")
                    }
                    .cardRows()
                    Section {
                        ForEach(advice.items) { item in row(item) }
                    } footer: {
                        Text(mode == .usual
                             ? "Отметьте, что нужно, и поправьте суммы. Мелкие и редкие траты собраны в «\(BudgetAdvice.restName)»."
                             : "Замок отмечает обязательную категорию: её лимит не уменьшается. Плановые платежи не режутся никогда.")
                    }
                    .cardRows()
                    let overlapping = book.budgetsOverlapping(chosen(advice))
                    if !overlapping.isEmpty {
                        Section {
                            ForEach(overlapping) { old in
                                Toggle(isOn: Binding(get: { replaced(old) },
                                                     set: { _ in if kept.contains(old.id) { kept.remove(old.id) } else { kept.insert(old.id) } })) {
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(old.budget.name)
                                        Text("\(Money.format(old.budget.amount, book.baseCurrency))\(old.whollyReplaced ? "" : " · есть категории вне списка")")
                                            .font(.app(.caption)).foregroundStyle(.secondary)
                                    }
                                }
                                .tint(Palette.accent)
                            }
                        } header: {
                            Text("Заменить старые бюджеты")
                        } footer: {
                            Text("Включённые будут удалены, чтобы траты не считались дважды. Выключенные останутся рядом с новыми.")
                        }
                        .cardRows()
                    }
                    Section { totals(advice) }.cardRows()
                }
            }
            .onChange(of: mode) { typed = [:] }
            .appDialog(isPresented: $confirming, title: "Заменить старые бюджеты?",
                       message: "Будут удалены: \(removals(advice).map(\.name).joined(separator: ", ")). Записи останутся, копия данных сохранится.",
                       choices: [DialogChoice(title: "Заменить", icon: "arrow.triangle.2.circlepath") { apply(advice) }])
            .formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background { AppBackground() }
            .formChrome("Бюджет по тратам") {
                Button("Отмена") { close() }
            } confirm: {
                Button("Создать") { if removals(advice).isEmpty { apply(advice) } else { confirming = true } }
                    .keyboardShortcut(.defaultAction)
                    .disabled(chosen(advice).isEmpty)
            }
        }
    }

    private func basis(_ months: Int) -> String {
        switch months {
        case 3: "Посчитано по трём последним полным месяцам."
        case 2: "Есть только два полных месяца, поэтому рекомендация приблизительная."
        default: "Есть только один полный месяц, поэтому рекомендация приблизительная."
        }
    }

    private func essential(_ item: BudgetSuggestion) -> Bool {
        item.essentialByDefault != flipped.contains(item.id)
    }

    /// The limit of a row: what was typed, else what the mode suggests.
    private func limit(_ item: BudgetSuggestion) -> Minor {
        if let text = typed[item.id] { return Money.parse(text) ?? 0 }
        return item.amount(mode, essential: essential(item))
    }

    private func isOn(_ item: BudgetSuggestion) -> Bool {
        !switched.contains(item.id)
    }

    /// Old budgets to take away: by default those the new ones cover completely.
    private func replaced(_ old: OverlappingBudget) -> Bool {
        old.whollyReplaced != kept.contains(old.id)
    }

    private func removals(_ advice: BudgetAdvice) -> [Budget] {
        book.budgetsOverlapping(chosen(advice)).filter(replaced).map(\.budget)
    }

    private func chosen(_ advice: BudgetAdvice) -> [BudgetSuggestion] {
        advice.items.filter { isOn($0) && limit($0) > 0 }
    }

    private func row(_ item: BudgetSuggestion) -> some View {
        let on = isOn(item)
        let category = book.category(item.id)
        return HStack(spacing: 10) {
            Button {
                if switched.contains(item.id) { switched.remove(item.id) } else { switched.insert(item.id) }
            } label: {
                Image(systemName: on ? "checkmark.circle.fill" : "circle")
                    .font(.app(.title3))
                    .foregroundStyle(on ? Palette.accent : Color.secondary)
            }
            .buttonStyle(.plain)
            .accessibilityLabel("\(item.name): \(on ? "выбрано" : "не выбрано")")
            IconBadge(icon: category?.icon ?? "square.grid.2x2.fill",
                      tint: category.map { AppColors.color($0.color) } ?? .secondary, size: 28)
            VStack(alignment: .leading, spacing: 2) {
                Text(item.name).lineLimit(1)
                Text(subtitle(item)).font(.app(.caption)).foregroundStyle(.secondary).lineLimit(2)
            }
            Spacer(minLength: 4)
            if mode != .usual {
                // Every row has its lock. Where there is nothing to cut (all of it is planned) it stays shut and grey.
                let locked = !item.canBeCut || essential(item)
                Button {
                    if flipped.contains(item.id) { flipped.remove(item.id) } else { flipped.insert(item.id) }
                    // A tap on the lock asks for the limit to be worked out again.
                    typed[item.id] = nil
                } label: {
                    Image(systemName: locked ? "lock.fill" : "lock.open")
                        .foregroundStyle(locked && item.canBeCut ? Palette.accent : Color.secondary.opacity(item.canBeCut ? 1 : 0.5))
                        .frame(width: 24)
                }
                .buttonStyle(.plain)
                .disabled(!item.canBeCut)
                .accessibilityLabel(!item.canBeCut ? "Всё по плановым платежам" : essential(item) ? "Обязательная, не уменьшать" : "Можно уменьшить")
            }
            TextField("0", text: Binding(
                get: { typed[item.id] ?? Money.editable(item.amount(mode, essential: essential(item))) },
                set: { text in
                    // The field writes its own text back just by being focused: only a real change is remembered.
                    let value = Money.sanitize(text)
                    if value != (typed[item.id] ?? Money.editable(item.amount(mode, essential: essential(item)))) {
                        typed[item.id] = value
                    }
                }))
                .multilineTextAlignment(.trailing)
                .font(.app(.body).weight(.semibold).monospacedDigit())
                .textFieldStyle(.plain)
                .frame(width: 78)
                .padding(.vertical, 6)
                .padding(.horizontal, 8)
                .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                .accessibilityLabel("Лимит: \(item.name)")
                #if os(iOS)
                .keyboardType(.decimalPad)
                #endif
        }
        .opacity(on ? 1 : 0.5)
    }

    private func subtitle(_ item: BudgetSuggestion) -> String {
        var parts = ["обычно \(Money.format(max(item.typical, item.planned), book.baseCurrency))"]
        if let current = item.existingAmount { parts.append("сейчас \(Money.format(current, book.baseCurrency))") }
        if item.planned > 0 {
            parts.append(item.canBeCut ? "плановые \(Money.format(item.planned, book.baseCurrency))" : "всё плановое, не уменьшается")
        }
        if let wider = item.coveredBy { parts.append("уже в бюджете «\(wider)»") }
        return parts.joined(separator: " · ")
    }

    private func totals(_ advice: BudgetAdvice) -> some View {
        let sum = chosen(advice).reduce(Minor(0)) { $0 + limit($1) }
        return VStack(spacing: 8) {
            line("Всего по бюджетам", sum, tint: .primary)
            if advice.income > 0 {
                line("Доход в среднем за месяц", advice.income, tint: .secondary)
                line("Остаётся", advice.income - sum, tint: advice.income >= sum ? Palette.income : Palette.expense)
                if sum > advice.income {
                    Text("Бюджеты больше обычного дохода.").font(.app(.footnote)).foregroundStyle(Palette.expense)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
    }

    private func line(_ title: String, _ amount: Minor, tint: Color) -> some View {
        HStack {
            Text(title).foregroundStyle(.secondary)
            Spacer()
            Text(Money.format(amount, book.baseCurrency)).fontWeight(.semibold).monospacedDigit().foregroundStyle(tint)
        }
    }

    private func apply(_ advice: BudgetAdvice) {
        store.applyBudgets(chosen(advice).map {
            (existingID: $0.existingID, name: $0.name, categoryIDs: $0.categoryIDs, amount: limit($0))
        }, removing: Set(removals(advice).map(\.id)))
        close()
    }
}

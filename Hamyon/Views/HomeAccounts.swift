import SwiftUI
import UniformTypeIdentifiers

struct AllAccountsRoute: Hashable {}

/// "1 счёт", "3 счёта", "6 счетов".
nonisolated func accountsCount(_ count: Int) -> String {
    let word = switch (count % 10, count % 100) {
    case (_, 11...14): "счетов"
    case (1, _): "счёт"
    case (2...4, _): "счёта"
    default: "счетов"
    }
    return "\(count) \(word)"
}

/// «Мои счета» on Home: the bar with the money by currency opens and closes a row of tiles turned by pages and the button for a
/// new account; «Все счета» beside the title opens the full list.
/// The height stays the same however many accounts there are.
struct HomeAccounts: View {
    @Environment(Store.self) private var store
    /// Kept on the device. Not `@AppStorage`: its change comes back without the animation, and the height jumped.
    @State private var folded = UserDefaults.standard.bool(forKey: "HamyonAccountsFolded")
    @State private var adding = false
    @State private var paywall: PlusFeature?
    @State private var width: CGFloat = 0
    @State private var page: Int?
    @State private var dragged: UUID?
    /// The tiles and the button at their full height, to open to.
    @State private var fullHeight: CGFloat = 0

    var body: some View {
        let book = store.book
        let accounts = book.sortedAccounts()
        // With a single account there is nothing to sum up or to fold.
        let several = accounts.count > 1
        let open = !folded || !several
        VStack(alignment: .leading, spacing: 0) {
            HStack {
                Text("Мои счета").font(.app(size: 16, weight: .bold)).accessibilityAddTraits(.isHeader)
                Spacer()
                if several {
                    NavigationLink(value: AllAccountsRoute()) {
                        HStack(spacing: 5) {
                            Text("Все счета")
                            Image(systemName: "chevron.right").font(.app(size: 11, weight: .bold))
                        }
                        .font(.app(size: 13, weight: .semibold))
                        .foregroundStyle(Palette.accent)
                        .padding(.vertical, 8)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.horizontal, 4)
            .padding(.bottom, 10)
            if several {
                Button { withAnimation(.spring(duration: 0.42, bounce: 0.12)) { folded.toggle() } } label: {
                    AccountsBar(count: accounts.count, note: currencyNote(book), open: open)
                }
                .buttonStyle(.plain)
                .accessibilityHint(open ? "Свернуть счета" : "Развернуть счета")
            }
            // Always there, only closed to nothing: the tiles can fold back one by one, and the open page is kept.
            VStack(spacing: 10) {
                if !accounts.isEmpty { tiles(accounts, open: open) }
                addButton.guideMark(.account).unfolding(open, order: perPage)
            }
            .padding(.top, several ? 10 : 0)
            .fixedSize(horizontal: false, vertical: true)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { fullHeight = $0 }
            .frame(height: open ? (fullHeight > 0 ? fullHeight : nil) : 0, alignment: .top)
            .clipShape(SideRoom())
            .allowsHitTesting(open)
            .accessibilityHidden(!open)
        }
        .onChange(of: folded) { _, now in UserDefaults.standard.set(now, forKey: "HamyonAccountsFolded") }
        .sensoryFeedback(.selection, trigger: folded)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
        .entryPanel(isPresented: $adding, height: 640) { AccountScreen(account: nil).appAppearance() }
        .paywall($paywall)
    }

    // MARK: Tiles

    /// Three on the iPhone, more where there is room.
    private var perPage: Int { width > 600 ? min(6, Int(width / 170)) : 3 }

    private func tiles(_ accounts: [Account], open: Bool) -> some View {
        let size = perPage
        let pages = stride(from: 0, to: accounts.count, by: size).map { Array(accounts[$0..<min($0 + size, accounts.count)]) }
        let balances = store.cached("home.accounts") { book in
            Dictionary(book.accounts.map { ($0.id, book.balance(of: $0.id)) }, uniquingKeysWith: { first, _ in first })
        }
        return VStack(spacing: 4) {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 0) {
                        ForEach(pages.indices, id: \.self) { index in
                            HStack(spacing: 8) {
                                ForEach(Array(pages[index].enumerated()), id: \.element.id) { column, account in
                                    NavigationLink(value: account.id) {
                                        AccountTile(account: account, balance: balances[account.id] ?? 0)
                                    }
                                    .buttonStyle(.plain)
                                    .background { if index == 0, column == 0 { Color.clear.guideMark(.cash) } }
                                    .unfolding(open, order: column)
                                    .reorderable(account.id, in: accounts, dragged: $dragged, store: store)
                                }
                                // A short last page keeps its tiles as wide as on the others.
                                if pages.count > 1 {
                                    ForEach(0..<(size - pages[index].count), id: \.self) { _ in Color.clear.frame(maxWidth: .infinity) }
                                }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                            .padding(.horizontal, 16)
                            .containerRelativeFrame(.horizontal)
                            .id(index)
                        }
                    }
                    .scrollTargetLayout()
                }
                .scrollTargetBehavior(.viewAligned(limitBehavior: .always))
                .scrollPosition(id: $page)
                .scrollDisabled(pages.count < 2)
                // As in HomeCarousel: a turned screen has pages of another width.
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { _, _ in
                    guard let open = page else { return }
                    Task { @MainActor in proxy.scrollTo(min(open, pages.count - 1), anchor: .leading) }
                }
                .clipped()
                .id(pages.count)
            }
            .padding(.horizontal, -16)
            if pages.count > 1 { dots(pages.count).unfolding(open, order: size) }
        }
        .onChange(of: pages.count) { _, count in if let page, page >= count { self.page = count - 1 } }
    }

    private func dots(_ count: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<count, id: \.self) { index in
                let on = index == (page ?? 0)
                Button { withAnimation { page = index } } label: {
                    Capsule().fill(on ? Palette.accent : Color.primary.opacity(0.18))
                        .frame(width: on ? 18 : 6, height: 6)
                        .padding(.horizontal, 4)
                        .padding(.vertical, 7)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Счета, страница \(index + 1)")
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
        .animation(.snappy, value: page)
    }

    private var addButton: some View {
        Button { Entitlements.shared.attempt(.accounts, in: store.book, paywall: { paywall = $0 }) { adding = true } } label: {
            Label("Счёт", systemImage: "plus")
                .font(.app(.subheadline).weight(.semibold))
                .foregroundStyle(Palette.accent)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Добавить счёт")
    }
}

/// «46 332,86 смн · 2 600 $». Nothing when all the money is in the main currency: that sum is on top of the screen.
private func currencyNote(_ book: Book) -> String? {
    let sums = book.balancesByCurrency()
    guard sums.contains(where: { $0.currency != book.baseCurrency }) else { return nil }
    let shown = sums.prefix(3).map { Money.format($0.amount, $0.currency) }.joined(separator: " · ")
    return sums.count > 3 ? "\(shown) · ещё \(sums.count - 3)" : shown
}

/// How many accounts there are and the money in each currency: coloured over the open tiles, a plain card when they are folded.
private struct AccountsBar: View {
    let count: Int
    let note: String?
    let open: Bool

    var body: some View {
        let theme = AppTheme.shared.shownColor
        let ink = open ? theme.heroInk : Color.primary
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        HStack(spacing: 12) {
            Image(systemName: "square.stack.3d.up.fill")
                .font(.app(size: 18, weight: .semibold))
                .foregroundStyle(open ? ink : Palette.accent)
                .frame(width: 40, height: 40)
                .background(open ? ink.opacity(0.16) : Palette.accent.opacity(0.12), in: Circle())
            VStack(alignment: .leading, spacing: 1) {
                Text(accountsCount(count)).font(.app(size: 15, weight: .semibold))
                if let note {
                    Text(note).font(.app(size: 14, weight: .medium)).monospacedDigit()
                        .foregroundStyle(open ? ink.opacity(0.88) : Palette.note)
                        .minimumScaleFactor(0.75)
                }
            }
            .lineLimit(1)
            Spacer(minLength: 8)
            Image(systemName: "chevron.down").font(.app(size: 13, weight: .bold))
                .foregroundStyle(open ? ink : Palette.note)
                .rotationEffect(.degrees(open ? 180 : 0))
        }
        .foregroundStyle(ink)
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        // Both plates are always there, so one melts into the other.
        .background {
            shape.fill(LinearGradient(colors: [theme.hero[0], theme.hero[1]], startPoint: .leading, endPoint: .trailing)).opacity(open ? 1 : 0)
        }
        .background { shape.fill(Color.cardBackground).shadow(color: .black.opacity(0.05), radius: 10, y: 3) }
        .overlay { shape.strokeBorder(Color.cardStroke).opacity(!open || theme == .white ? 1 : 0) }
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

/// Cuts off what is below the opening edge, but leaves the pages of tiles their way to the edges of the screen.
private struct SideRoom: Shape {
    func path(in rect: CGRect) -> Path { Path(rect.insetBy(dx: -16, dy: 0)) }
}

/// A tile swings out from under the bar, each a moment after the one before it, and folds back faster.
private struct Unfolding: ViewModifier {
    let open: Bool
    let order: Int
    @Environment(\.accessibilityReduceMotion) private var still

    func body(content: Content) -> some View {
        let shut = !open && !still
        content
            .rotation3DEffect(.degrees(shut ? -70 : 0), axis: (x: 1, y: 0, z: 0), anchor: .top, perspective: 0.5)
            .scaleEffect(shut ? 0.86 : 1, anchor: .top)
            .offset(y: shut ? -24 : 0)
            .opacity(open ? 1 : 0)
            .animation(open ? .spring(duration: 0.55, bounce: 0.32).delay(0.03 + 0.06 * Double(order))
                            : .easeIn(duration: 0.2).delay(0.03 * Double(max(0, 3 - order))), value: open)
    }
}

/// A tile in the account's own colour: three of them fit across the iPhone.
private struct AccountTile: View {
    let account: Account
    let balance: Minor

    var body: some View {
        let tint = AppColors.color(account.color)
        let shape = RoundedRectangle(cornerRadius: 18, style: .continuous)
        // The number and the currency on lines of their own, so a long sum stays readable.
        let text = Money.format(balance, account.currency)
        let cut = text.lastIndex(where: { $0.isNumber || $0 == "•" }).map(text.index(after:)) ?? text.endIndex
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Image(systemName: account.kind.icon).font(.app(size: 17, weight: .semibold)).foregroundStyle(tint).frame(height: 22)
                Spacer(minLength: 0)
                if account.excludedFromStats {
                    Image(systemName: "eye.slash").font(.app(.caption)).foregroundStyle(Palette.note)
                        .accessibilityLabel("Не в статистике")
                }
            }
            Text(account.name).font(.app(size: 12)).foregroundStyle(Palette.note).minimumScaleFactor(0.75)
            VStack(alignment: .leading, spacing: 0) {
                Text(String(text[..<cut])).font(.app(size: 16, weight: .bold).monospacedDigit()).minimumScaleFactor(0.6)
                Text(text[cut...].trimmingCharacters(in: .whitespaces)).font(.app(size: 13, weight: .bold))
            }
            .foregroundStyle(balance < 0 ? Palette.expense : .primary)
        }
        .lineLimit(1)
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(tint.opacity(0.14), in: shape)
        .background(Color.cardBackground, in: shape)
        .contentShape(shape)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - All accounts

/// Every account in one list; hold and drag to change the order.
struct AllAccountsView: View {
    @Environment(Store.self) private var store
    @State private var adding = false
    @State private var paywall: PlusFeature?
    @State private var dragged: UUID?

    var body: some View {
        let book = store.book
        let accounts = book.sortedAccounts()
        ScrollView {
            VStack(spacing: 10) {
                totalBar(book)
                ForEach(accounts) { account in
                    NavigationLink(value: account.id) { row(account, balance: book.balance(of: account.id)) }
                        .buttonStyle(.plain)
                        .reorderable(account.id, in: accounts, dragged: $dragged, store: store)
                }
                if accounts.contains(where: \.excludedFromStats) {
                    Label("Эти счета в общий баланс не входят", systemImage: "eye.slash")
                        .font(.app(.footnote)).foregroundStyle(Palette.note)
                        .padding(.top, 4)
                }
            }
            .padding(16)
            .frame(maxWidth: 1100)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle("Все счета")
        .inlineTitle()
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button { Entitlements.shared.attempt(.accounts, in: book, paywall: { paywall = $0 }) { adding = true } } label: { Label("Новый счёт", systemImage: "plus") }
            }
        }
        .entryPanel(isPresented: $adding, height: 640) { AccountScreen(account: nil).appAppearance() }
        .paywall($paywall)
    }

    private func row(_ account: Account, balance: Minor) -> some View {
        HStack(spacing: 12) {
            IconBadge(icon: account.kind.icon, tint: AppColors.color(account.color), size: 38)
            Text(account.name).font(.app(size: 16)).lineLimit(1)
            if account.excludedFromStats {
                Image(systemName: "eye.slash").font(.app(.caption)).foregroundStyle(Palette.note).accessibilityLabel("Не в статистике")
            }
            Spacer(minLength: 8)
            Text(Money.format(balance, account.currency))
                .font(.app(size: 17, weight: .bold).monospacedDigit())
                .foregroundStyle(balance < 0 ? Palette.expense : .primary)
                .lineLimit(1).minimumScaleFactor(0.6).layoutPriority(1)
            Image(systemName: "chevron.right").font(.app(size: 13, weight: .bold)).foregroundStyle(Palette.mute)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background {
            RoundedRectangle(cornerRadius: 18, style: .continuous).fill(Color.cardBackground)
                .shadow(color: .black.opacity(0.05), radius: 10, y: 3)
        }
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }

    private func totalBar(_ book: Book) -> some View {
        HStack(spacing: 12) {
            IconBadge(icon: "square.stack.3d.up.fill", tint: Palette.accent, size: 42)
            VStack(alignment: .leading, spacing: 0) {
                Text("Общий баланс").font(.app(size: 13)).foregroundStyle(Palette.note)
                SplitAmount(amount: book.totalBalance(), currency: book.baseCurrency, size: 25, color: .primary, minor: .primary)
            }
            Spacer(minLength: 0)
        }
        .padding(12)
        .background(Palette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Order and opening

private extension View {
    func unfolding(_ open: Bool, order: Int) -> some View { modifier(Unfolding(open: open, order: order)) }

    /// Hold and drag to reorder, as the Planning tiles.
    func reorderable(_ id: UUID, in accounts: [Account], dragged: Binding<UUID?>, store: Store) -> some View {
        onDrag {
            dragged.wrappedValue = id
            return NSItemProvider(object: id.uuidString as NSString)
        }
        .onDrop(of: [.text], delegate: AccountDropDelegate(target: id, order: accounts.map(\.id), dragged: dragged) { order in
            withAnimation { store.moveAccounts(order) }
        })
    }
}

/// Moves the dragged account to the place of the one it is held over.
private struct AccountDropDelegate: DropDelegate {
    let target: UUID
    let order: [UUID]
    @Binding var dragged: UUID?
    let save: ([UUID]) -> Void

    func dropEntered(info: DropInfo) {
        guard let dragged, dragged != target,
              let from = order.firstIndex(of: dragged), let to = order.firstIndex(of: target) else { return }
        var next = order
        next.move(fromOffsets: IndexSet(integer: from), toOffset: to > from ? to + 1 : to)
        save(next)
    }

    func dropUpdated(info: DropInfo) -> DropProposal? { DropProposal(operation: .move) }

    func performDrop(info: DropInfo) -> Bool {
        dragged = nil
        return true
    }
}

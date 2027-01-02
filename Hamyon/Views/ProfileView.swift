import AuthenticationServices
import SwiftUI

/// The account the data are kept in: the ways to sign in, and after that the person's own page.
struct ProfileView: View {
    var body: some View {
        if CloudSync.shared.isOn { SignedInView() } else { SignInView() }
    }
}

/// The first row of the settings.
struct ProfileRow: View {
    private let cloud = CloudSync.shared

    var body: some View {
        HStack(spacing: 12) {
            ProfilePicture(size: 46)
            VStack(alignment: .leading, spacing: 2) {
                Text(cloud.title ?? tr("Войти")).font(.app(.headline))
                Text(cloud.isOn ? cloud.subtitle : cloud.waysIn)
                    .font(.app(.subheadline))
                    .foregroundStyle(Palette.note)
            }
            Spacer(minLength: 0)
            if cloud.problem != nil {
                Image(systemName: "exclamationmark.circle.fill").foregroundStyle(Palette.expense).accessibilityLabel("Нужно внимание")
            }
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// The first letters of the name; a sign when there is no name.
private struct ProfilePicture: View {
    let size: CGFloat
    private let cloud = CloudSync.shared

    private var letters: String {
        let words = (cloud.person?.name ?? cloud.person?.email ?? "").split(separator: " ").prefix(2)
        return words.compactMap(\.first).map(String.init).joined().uppercased()
    }

    var body: some View {
        ZStack {
            Circle().fill(Palette.accent.opacity(0.16))
            if cloud.isOn, !letters.isEmpty {
                Text(letters).font(.app(size: size * 0.38, weight: .semibold))
            } else {
                Image(systemName: cloud.current == .icloud ? "icloud.fill" : "person.fill").font(.system(size: size * 0.42))
            }
        }
        .foregroundStyle(Palette.accent)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }
}

/// Google or iCloud, one tap.
struct SignInView: View {
    /// Called once the person is in and the data have been looked for.
    var onDone: () -> Void = {}
    private let cloud = CloudSync.shared
    @Environment(\.webAuthenticationSession) private var webSession

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                VStack(spacing: 12) {
                    BrandIcon(size: 84)
                    Text("Войдите в Hamyon").font(.app(size: 26, weight: .bold)).multilineTextAlignment(.center)
                    Text("Данные будут одинаковыми на всех ваших устройствах и не пропадут вместе с телефоном. Они лежат в вашем облаке, мы их не видим.")
                        .font(.app(.subheadline))
                        .foregroundStyle(Palette.note)
                        .multilineTextAlignment(.center)
                }
                VStack(spacing: 12) {
                    if cloud.clouds.contains(.google) { button(.google, tr("Войти через Google")) }
                    if cloud.clouds.contains(.icloud) { button(.icloud, tr("Войти через iCloud")) }
                }
                if let problem = cloud.problem {
                    Label { Text(problem) } icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(Palette.expense) }
                        .font(.app(.subheadline))
                }
                Text("Без входа всё тоже работает, данные останутся только на этом устройстве.")
                    .font(.app(.footnote))
                    .foregroundStyle(Palette.note)
                    .multilineTextAlignment(.center)
            }
            .padding(24)
            .frame(maxWidth: 440)
            .frame(maxWidth: .infinity)
        }
        .background { AppBackground() }
        .navigationTitle(tr("Вход"))
        .inlineTitle()
    }

    private func button(_ place: Cloud, _ title: String) -> some View {
        Button {
            Task {
                await cloud.signIn(place, browser: webSession.page)
                if cloud.isOn { onDone() }
            }
        } label: {
            HStack(spacing: 12) {
                Group {
                    if cloud.signingIn == place {
                        ProgressView()
                    } else if place == .google {
                        Image("GoogleLogo").resizable().scaledToFit()
                    } else {
                        Image(systemName: "icloud.fill").resizable().scaledToFit().foregroundStyle(AppColors.color(2))
                    }
                }
                .frame(width: 24, height: 24)
                .accessibilityHidden(true)
                Text(title).font(.app(.headline))
            }
            .frame(maxWidth: .infinity, minHeight: 54)
            .background(Color.cardBackground, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: 16, style: .continuous).strokeBorder(Color.cardStroke) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(cloud.signingIn != nil)
    }
}

/// Who is signed in, how fresh the data are, and the way out.
private struct SignedInView: View {
    private let cloud = CloudSync.shared
    @Environment(\.webAuthenticationSession) private var webSession
    @State private var confirmingExit = false
    @State private var confirmingDelete = false

    private var place: Cloud { cloud.current ?? .icloud }

    private var state: String {
        if cloud.isWorking { return tr("обновляется…") }
        guard let date = cloud.lastExchange else { return tr("ещё не было") }
        let time = date.formatted(.dateTime.hour().minute().locale(Language.shared.locale))
        if AppCalendar.current.isDateInToday(date) { return tr("сегодня, \(time)") }
        return date.formatted(.dateTime.day().month(.wide).locale(Language.shared.locale)) + ", \(time)"
    }

    var body: some View {
        Form {
            ListSection {
                VStack(spacing: 10) {
                    ProfilePicture(size: 84)
                    VStack(spacing: 2) {
                        Text(cloud.title ?? "").font(.app(size: 22, weight: .bold))
                        Text(cloud.subtitle).font(.app(.subheadline)).foregroundStyle(Palette.note)
                    }
                    .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .accessibilityElement(children: .combine)
            }
            .cardRows()
            if let problem = cloud.problem {
                ListSection {
                    Label { Text(problem) } icon: { Image(systemName: "exclamationmark.circle").foregroundStyle(Palette.expense) }
                    if cloud.needsSignIn {
                        Button { Task { await cloud.signInAgain(browser: webSession.page) } } label: { Label { Text("Войти снова") } icon: { WaitingIcon("person.crop.circle", waiting: cloud.signingIn != nil) } }
                            .disabled(cloud.signingIn != nil)
                    }
                }
                .cardRows()
            }
            ListSection {
                AmountLineText(title: tr("Данные"), value: place.name)
                AmountLineText(title: tr("Обновлено"), value: state)
                Button { Task { await cloud.sync() } } label: { Label { Text("Обновить сейчас") } icon: { WaitingIcon("arrow.clockwise", waiting: cloud.isWorking) } }
                    .disabled(cloud.isWorking)
            } footer: {
                Text("Обновляется само. Чтобы видеть те же данные на другом устройстве, войдите там в тот же аккаунт.")
            }
            .cardRows()
            ListSection {
                Button { confirmingExit = true } label: { Label("Выйти", systemImage: "rectangle.portrait.and.arrow.right") }
                Button(role: .destructive) { confirmingDelete = true } label: {
                    Label("Удалить данные из \(place.from)…", systemImage: "trash").foregroundStyle(Palette.expense)
                }
                .disabled(cloud.isWorking)
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Профиль"))
        .inlineTitle()
        .appDialog(isPresented: $confirmingExit,
                   title: tr("Выйти?"),
                   message: tr("Данные останутся на этом устройстве и \(place.inside), но обновляться здесь перестанут."),
                   choices: [DialogChoice(title: tr("Выйти"), icon: "rectangle.portrait.and.arrow.right") { Task { await cloud.signOut() } }])
        .appDialog(isPresented: $confirmingDelete,
                   title: tr("Удалить данные из \(place.from)?"),
                   message: tr("На устройствах всё останется, но обновляться друг от друга они перестанут."),
                   choices: [DialogChoice(title: tr("Удалить"), icon: "trash") { Task { await cloud.deleteCloudCopy() } }])
    }
}

private extension WebAuthenticationSession {
    /// Google's page over the app; the address it ends on.
    @MainActor func page(_ page: URL, _ scheme: String) async throws -> URL {
        do {
            return try await authenticate(using: page, callback: .customScheme(scheme), additionalHeaderFields: [:])
        } catch let error as ASWebAuthenticationSessionError where error.code == .canceledLogin {
            throw CloudProblem.cancelled
        }
    }
}

extension CloudSync {
    /// Only the clouds this build can sign in to.
    var waysIn: String {
        let names = [clouds.contains(.google) ? "Google" : nil, clouds.contains(.icloud) ? "iCloud" : nil].compactMap { $0 }
        return names.count == 2 ? tr("Через \(names[0]) или \(names[1])") : tr("Через \(names.joined())")
    }

    /// The person's name, or the cloud's when it does not tell one. Nil while nobody is signed in.
    var title: String? { current.map { person?.name ?? person?.email ?? $0.name } }

    var subtitle: String {
        if person?.name != nil, let email = person?.email { return email }
        return current == .icloud ? tr("Аккаунт iCloud этого устройства") : tr("Аккаунт Google")
    }

    /// Where the data lives, in words.
    var place: String { current.map { tr("на устройстве и \($0.inside)") } ?? tr("только на этом устройстве") }

    /// Added to the questions before the whole book is replaced or erased.
    var everywhereNote: String { isOn ? " " + tr("Вы вошли в аккаунт: то же произойдёт на всех ваших устройствах.") : "" }
}

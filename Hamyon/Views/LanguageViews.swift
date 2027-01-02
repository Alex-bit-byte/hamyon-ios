import SwiftUI

extension Store {
    /// Shows the app in `language` and renames the starting categories and the cash account the user has left as they were.
    func speak(_ language: AppLanguage) {
        guard language != Language.shared.current else { return }
        Language.shared.choose(language)
        // The reminders and the widgets hold ready texts; kept results may too.
        dayChanged()
        guard book.isSetUp else { return }
        updateBoth { $0.translateStartingNames() }
        #if DEBUG
        if LaunchArguments.contains("-HamyonInMemory") { return }
        #endif
        let current = ownBook
        Task { await Notifier.shared.reschedule(current) }
    }
}

/// The languages one under another; a tap changes the app at once.
struct LanguageSettings: View {
    @Environment(Store.self) private var store

    var body: some View {
        Form {
            ListSection {
                ForEach(AppLanguage.allCases) { language in
                    let on = language == Language.shared.current
                    Button { store.speak(language) } label: {
                        HStack {
                            Text(verbatim: language.title).foregroundStyle(.primary)
                            Spacer()
                            if on {
                                Image(systemName: "checkmark").font(.app(size: 15, weight: .semibold)).foregroundStyle(Palette.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
            } footer: {
                Text("Названия, которые вы ввели сами, не переводятся. Системные окна сменят язык при следующем запуске.")
            }
            .cardRows()
        }
        .formStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background { AppBackground() }
        .navigationTitle(tr("Язык"))
        .inlineTitle()
    }
}

/// The language on the first welcome page, for those who cannot read the current one.
struct LanguageMenu: View {
    @Environment(Store.self) private var store

    var body: some View {
        Menu {
            ForEach(AppLanguage.allCases) { language in
                Button { store.speak(language) } label: {
                    if language == Language.shared.current {
                        Label { Text(verbatim: language.title) } icon: { Image(systemName: "checkmark") }
                    } else {
                        Text(verbatim: language.title)
                    }
                }
            }
        } label: {
            HStack(spacing: 6) {
                Image(systemName: "globe")
                Text(verbatim: Language.shared.current.title)
            }
            .font(.app(size: 15, weight: .semibold))
            .foregroundStyle(Palette.note)
            .frame(height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .fixedSize()
        .padding(.horizontal, 24)
        .accessibilityLabel(Text("Язык"))
        .accessibilityValue(Text(verbatim: Language.shared.current.title))
    }
}

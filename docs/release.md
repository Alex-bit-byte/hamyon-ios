# Выпуск в App Store

> **Код:** `Hamyon/Model/Entitlements.swift`, `Hamyon/PrivacyInfo.xcprivacy`, `HamyonWidgets/PrivacyInfo.xcprivacy`, `Hamyon-Info.plist`, `Hamyon.xcodeproj`

Проверено по проекту 28 декабря 2026.

## Нужно от пользователя

- [ ] Доступ к платному аккаунту Apple Developer издателя. С ролью App Manager можно [создать приложение](https://developer.apple.com/help/app-store-connect/create-an-app-record/add-a-new-app/) и товары подписки. Если аккаунт личный, приглашённые [не попадают в команду](https://developer.apple.com/help/app-store-connect/manage-your-team/add-and-edit-users/): идентификаторы, сертификат по нашему запросу и профили App Store делает сам владелец.
- [ ] Зарегистрировать у издателя `com.azizov.hamyon`, `com.azizov.hamyon.widgets`, `group.com.azizov.hamyon` и `iCloud.com.azizov.hamyon`. Первые три сейчас подписываются бесплатной командой, поэтому могут оказаться заняты. Если имя приложения придётся сменить, понадобится новый клиент Google.
- [ ] Соглашение для платных приложений, банковские и налоговые данные.
- [ ] Разместить сайт с политикой: страницы готовы, нужны домен, почта поддержки и имя издателя ([server.md](server.md#как-разместить-в-coolify)).
- [ ] Цены подписки (месяц, год).

## Нужно в приложении

- [ ] Подписка: создать в App Store Connect товары из [subscription.md](subscription.md#как-устроено), у каждого добавить [вводное предложение](https://developer.apple.com/help/app-store-connect/manage-subscriptions/set-up-introductory-offers-for-auto-renewable-subscriptions): Free, 1 Month, все страны ([пробный месяц](subscription.md#пробный-месяц)). Подтверждённое предложение не правится, только удаляется и создаётся заново. Проверить в TestFlight покупку, пробный месяц и отмену.
- [ ] Когда сайт заработает: вписать его адрес в `LegalLinks.address` (`PlusOffers.swift`), и появятся ссылки на экране «Плюс» и в «О приложении» и строка «Поддержка» в настройках. В App Store Connect указать `/privacy` (Privacy Policy URL) и `/support` (Support URL). Без политики приложение и подписку не примут.
- [ ] Создать канал в Telegram и вписать его имя в `LegalLinks.channel` (`PlusOffers.swift`): в настройках появится «Мы в Telegram».
- [ ] Включить iCloud, когда появится платный аккаунт: в Xcode у цели `Hamyon` добавить iCloud → CloudKit и контейнер `iCloud.com.azizov.hamyon`, вписать его в `ICloudDrive.containerID` (`CloudDrive.swift`), проверить обмен на двух устройствах, затем в CloudKit Console перенести схему (`Book`, `Photo`) в Production. Без права iCloud приложение с заполненным `containerID` упадёт при запуске. Политика на сайте уже описывает iCloud: если выпуск будет без него, убрать iCloud со страниц `site/`.
- [ ] Google Диск: приложение зарегистрировано (проект Hamyon в [Google Cloud Console](https://console.cloud.google.com), Google Drive API, доступ `.../auth/drive.appdata`, клиент iOS `com.azizov.hamyon`), Client ID вписан в `GoogleAccount.registeredClient`. Это не секрет. Осталось:
  1. Проверить обмен на настоящем iPhone, выход и удаление данных с Диска.
  2. Для выпуска перевести в In production (Audience → Publish app). В режиме Testing входят только аккаунты из списка Test users, и вход [действует 7 дней](https://developers.google.com/identity/protocols/oauth2#expiration). До этого в Branding указать адреса главной и `/privacy` и подтвердить домен в [Search Console](https://search.google.com/search-console). Доступ `drive.appdata` [нечувствительный](https://developers.google.com/workspace/drive/api/guides/api-specific-auth).
  3. Для Android добавить в тот же проект своего клиента.
- [ ] Минимальная macOS: в проекте стоит 26.6.2, решить, нужна ли такая.
- [ ] Полный прогон тестов логики и UI-тестов.
- [ ] Просмотр на iPad и Mac после изменений главной и меню.
- [ ] Вход через Google без iCloud: правило Apple [4.8](https://developer.apple.com/app-store/review/guidelines/#login-services) требует второй способ входа, если Google служит аккаунтом приложения. У нас это только доступ к своему Диску, так и написано в заметках для проверяющего, но включённый iCloud снимет вопрос совсем.
- [ ] Перед каждой версией: добавить её изменения в `NewsItem.releases` ([окно «Что нового»](interface.md#обновление-приложения)). После выхода первой версии проверить, что карточка «Вышла версия» приходит из настоящего каталога App Store.
- [ ] Сборка в TestFlight.
- [ ] Страница в App Store: тексты и снимки готовы ([store-page.md](store-page.md)), внести их в App Store Connect.

## Готово

- [x] Ограничения подписки, её экран, пробный месяц, покупка и восстановление в коде.
- [x] Синхронизация через iCloud и Google Диск в коде: слияние, обмен, вход, настройка.
- [x] `PrivacyInfo.xcprivacy` у приложения и у виджетов: данные не собираются, слежки нет, доступ к `UserDefaults` и датам файлов объяснён. Новому расширению нужен свой файл.
- [x] `ITSAppUsesNonExemptEncryption` = `NO`: приложение шифрует только соединения HTTPS, а в коде лишь считает хеши. Если появится своё шифрование, ответ пересмотреть.
- [x] Иконки, экран запуска, вступление.
- [x] В «О приложении» нет обещания «без подписок».
- [x] Исходный язык проекта русский, аргументы запуска в выпускной сборке не действуют.

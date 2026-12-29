# Выпуск в App Store

> **Код:** `Hamyon/Model/Entitlements.swift`, `Hamyon/PrivacyInfo.xcprivacy`, `Hamyon.xcodeproj`

Проверено по проекту 28 декабря 2026.

## Нужно от пользователя

- [ ] Платный аккаунт разработчика Apple.
- [ ] Соглашение для платных приложений, банковские и налоговые данные.
- [ ] Разместить сайт с политикой: страницы готовы, нужны домен, почта поддержки и имя издателя ([server.md](server.md#как-разместить-в-coolify)).
- [ ] Цены подписки (месяц, год).

## Нужно в приложении

- [ ] Подписка: создать в App Store Connect товары из [subscription.md](subscription.md#как-устроено), проверить покупку в TestFlight.
- [ ] Когда сайт заработает: вписать его адрес в `LegalLinks.site` (`PlusOffers.swift`), и ссылки появятся на экране «Плюс» и в «О приложении». В App Store Connect указать `/privacy` (Privacy Policy URL) и `/support` (Support URL). Без политики приложение и подписку не примут.
- [ ] Русский как язык проекта: сейчас в `Hamyon.xcodeproj` указан английский, поэтому системные надписи и язык на странице App Store будут английскими.
- [ ] Аргумент `-HamyonInMemory` в выпускной сборке отключает замок (`AppLock`), оставить его только в Debug.
- [ ] Включить iCloud, когда появится платный аккаунт: в Xcode у цели `Hamyon` добавить iCloud → CloudKit и контейнер `iCloud.com.azizov.hamyon`, вписать его в `ICloudDrive.containerID` (`CloudDrive.swift`), проверить обмен на двух устройствах, затем в CloudKit Console перенести схему (`Book`, `Photo`) в Production. Без права iCloud приложение с заполненным `containerID` упадёт при запуске. Политика на сайте уже описывает iCloud: если выпуск будет без него, убрать iCloud со страниц `site/`.
- [ ] Google Диск: приложение зарегистрировано (проект Hamyon в [Google Cloud Console](https://console.cloud.google.com), Google Drive API, доступ `.../auth/drive.appdata`, клиент iOS `com.azizov.hamyon`), Client ID вписан в `GoogleAccount.registeredClient`. Это не секрет. Осталось:
  1. Проверить обмен на настоящем iPhone, выход и удаление данных с Диска.
  2. Для выпуска перевести в In production (Audience → Publish app). В режиме Testing входят только аккаунты из списка Test users, и вход [действует 7 дней](https://developers.google.com/identity/protocols/oauth2#expiration). До этого в Branding указать адреса главной и `/privacy` и подтвердить домен в [Search Console](https://search.google.com/search-console). Доступ `drive.appdata` [нечувствительный](https://developers.google.com/workspace/drive/api/guides/api-specific-auth).
  3. Для Android добавить в тот же проект своего клиента.
- [ ] Минимальная macOS: в проекте стоит 26.6.2, решить, нужна ли такая.
- [ ] Полный прогон тестов логики и UI-тестов.
- [ ] На iPad «Новая запись» спрятана за стрелкой верхней панели вкладок (`RootView.swift`), по [interface.md](interface.md#навигация) «+» должен быть в тулбаре. После правки переснять iPad.
- [ ] Просмотр на iPad и Mac после изменений главной и меню.
- [ ] Вход через Google без iCloud: правило Apple [4.8](https://developer.apple.com/app-store/review/guidelines/#login-services) требует второй способ входа, если Google служит аккаунтом приложения. У нас это только доступ к своему Диску, так и написано в заметках для проверяющего, но включённый iCloud снимет вопрос совсем.
- [ ] Сборка в TestFlight.
- [ ] Страница в App Store: тексты и снимки готовы ([store-page.md](store-page.md)), внести их в App Store Connect.

## Готово

- [x] Ограничения подписки, её экран, покупка и восстановление в коде.
- [x] Синхронизация через iCloud и Google Диск в коде: слияние, обмен, вход, настройка.
- [x] `PrivacyInfo.xcprivacy`: данные не собираются, слежки нет.
- [x] Иконки, экран запуска, вступление.
- [x] В «О приложении» нет обещания «без подписок».

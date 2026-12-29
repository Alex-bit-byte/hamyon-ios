# Выпуск в App Store

> **Код:** `Hamyon/Model/Entitlements.swift`, `Hamyon/PrivacyInfo.xcprivacy`, `Hamyon.xcodeproj`

Проверено по проекту 28 декабря 2026.

## Нужно от пользователя

- [ ] Платный аккаунт разработчика Apple.
- [ ] Соглашение для платных приложений, банковские и налоговые данные.
- [ ] Страница с политикой конфиденциальности: первый шаг плана в [server.md](server.md#порядок).
- [ ] Цены подписки (месяц, год).

## Нужно в приложении

- [ ] Подписка: создать в App Store Connect товары из [subscription.md](subscription.md#как-устроено), проверить покупку в TestFlight.
- [ ] Ссылка на политику конфиденциальности: вписать адрес в `LegalLinks.privacy` (`PlusOffers.swift`), без неё подписку не примут.
- [ ] Русский как язык проекта: сейчас в `Hamyon.xcodeproj` указан английский, поэтому системные надписи и язык на странице App Store будут английскими.
- [ ] Аргумент `-HamyonInMemory` в выпускной сборке отключает замок (`AppLock`), оставить его только в Debug.
- [ ] Включить iCloud, когда появится платный аккаунт: в Xcode у цели `Hamyon` добавить iCloud → CloudKit и контейнер `iCloud.com.azizov.hamyon`, вписать его в `ICloudDrive.containerID` (`CloudDrive.swift`), проверить обмен на двух устройствах, затем в CloudKit Console перенести схему (`Book`, `Photo`) в Production. Без права iCloud приложение с заполненным `containerID` упадёт при запуске. Описать хранение в iCloud в политике.
- [ ] Включить Google Диск:
  1. В [Google Cloud Console](https://console.cloud.google.com) создать проект и включить в нём Google Drive API. Для Android потом использовать этот же проект.
  2. Google Auth Platform: название, почта поддержки, тип External, доступ `.../auth/drive.appdata` ([Google относит его к нечувствительным](https://developers.google.com/workspace/drive/api/guides/api-specific-auth)).
  3. Clients → Create client → iOS, bundle ID `com.azizov.hamyon`. Полученный Client ID вписать в `GoogleAccount.registeredClient`. Это не секрет.
  4. Для выпуска перевести в In production: в режиме Testing вход [действует 7 дней](https://developers.google.com/identity/protocols/oauth2#expiration). Понадобятся сайт и политика конфиденциальности.
  5. Проверить вход и обмен на двух устройствах, описать хранение в политике.
- [ ] Минимальная macOS: в проекте стоит 26.6.2, решить, нужна ли такая.
- [ ] Полный прогон тестов логики и UI-тестов.
- [ ] Просмотр на iPad и Mac после изменений главной и меню.
- [ ] Сборка в TestFlight.
- [ ] Страница в App Store: описание, ключевые слова, снимки экрана.

## Готово

- [x] Ограничения подписки, её экран, покупка и восстановление в коде.
- [x] Синхронизация через iCloud и Google Диск в коде: слияние, обмен, вход, настройка.
- [x] `PrivacyInfo.xcprivacy`: данные не собираются, слежки нет.
- [x] Иконки, экран запуска, вступление.
- [x] В «О приложении» нет обещания «без подписок».

# Сборка, тесты, проверка

> **Код:** `Hamyon.xcodeproj`, `HamyonTests/`, `HamyonUITests/`, `TestData/`

iOS 26+, macOS 26.6.2+, Xcode 27.3, схема `Hamyon`, bundle ID `com.azizov.hamyon`.

## Команды

Сборка для Mac без подписи:

```bash
xcodebuild -project Hamyon.xcodeproj -scheme Hamyon -destination 'platform=macOS' CODE_SIGNING_ALLOWED=NO build
```

Тесты логики (Swift Testing, 302):

```bash
xcodebuild test -project Hamyon.xcodeproj -scheme Hamyon -destination 'platform=iOS Simulator,name=iPhone 18 Pro' -only-testing:HamyonTests
```

UI-тесты (XCUITest, 36): тот же вызов с `-only-testing:HamyonUITests`. Быстрее собрать один раз (`build-for-testing`) и запускать частями (`test-without-building`). Тесты сами включают подписку аргументом `-HamyonPro`. `StoreShots` снимает экраны для App Store и без особой переменной пропускается ([store-page.md](store-page.md#снимки-экрана)).

Покупка в симуляторе: при запуске из Xcode цены берутся из `Hamyon.storekit`. При установке через `simctl` этого файла нет, экран покажет «Цены не загрузились». Без Xcode покупку проверяют тесты `PlusShopTests` и `PlusUITests`.

Сборка для телефона, с подписью:

```bash
xcodebuild -project Hamyon.xcodeproj -scheme Hamyon -destination 'generic/platform=iOS' -allowProvisioningUpdates build
```

Установка: `xcrun devicectl list devices` показывает телефон, дальше `xcrun devicectl device install app` и `xcrun devicectl device process launch --terminate-existing`: открытое приложение само не обновится. Подписи нужны app group `group.com.azizov.hamyon` и идентификаторы `com.azizov.hamyon`, `com.azizov.hamyon.widgets`; `-allowProvisioningUpdates` регистрирует их сам. На бесплатном аккаунте подпись действует недолго, приложение приходится ставить заново. Выпускную сборку (`-configuration Release`) он не подпишет: в ней iCloud.

## Аргументы запуска

Работают только в Debug (`LaunchArguments.swift`). Настройки вида `-HamyonAppearance dark` система читает и в выпускной сборке, поэтому то, что нельзя подменять (замок, купленный «Плюс»), читается через `UserDefaults.savedBool`.

| Аргумент | Что делает |
|---|---|
| `-HamyonInMemory` | данные в памяти, без напоминаний, вступления и заставки; файл пользователя не трогается |
| `-HamyonDemo` | демо-книга, если приложение ещё не настроено |
| `-HamyonBig` | вместе с `-HamyonDemo`: демо-книга примерно на десять лет, проверить скорость экранов |
| `-HamyonManyAccounts` | демо-книга с семью счетами |
| `-HamyonPro`, `-HamyonFree` | подписка включена или выключена |
| `-HamyonThemeColor blue`, `-HamyonAppearance dark` | цвет и режим темы |
| `-HamyonHomeChart days`, `-HamyonHomeCharts '(balance,days)'` | страница карусели и набор страниц |
| `-HamyonIntro`, `-HamyonIntroPage 3`, `-HamyonSplash` | вступление, его страница, заставка |
| `-HamyonReminderOffer` | предложение включить уведомления после выбора валюты, даже с `-HamyonInMemory` (без него в памяти напоминания включены и предложения нет) |
| `-HamyonUpdate`, `-HamyonNews` | карточка «Вышла версия 99.0» на главной, окно «Что нового» |
| `-HamyonSite https://example.com` | адрес сайта для «Поддержки» и политики, пока он не вписан в код |
| `-HamyonTelegram durov` | имя канала для «Мы в Telegram», пока оно не вписано в код |
| `-HamyonReview` | окно оценки после каждой новой записи, даже с `-HamyonInMemory` |
| `-HamyonGuide` | гид и все подсказки, даже с `-HamyonInMemory` (без него гид в памяти выключен) |
| `-HamyonCloudFolder <папка>` | папка вместо iCloud и вложенная в неё `google` вместо Google Диска: вход и профиль можно проверить без аккаунтов, Google сразу «впускает» выдуманного человека |
| `-HamyonGoogleClient <Client ID>` | вход в Google с этим идентификатором, не вписывая его в код |

## Тексты и переводы

- Новый текст писать по-русски целым предложением, вне SwiftUI-литералов через `tr("…")`. Не склеивать фразу из кусков и не выбирать окончание по числу: формы задаются в каталоге («Vary by Plural»).
- Знак «%» после числа не должен уезжать на новую строку: в ключе обычный пробел, а в русском столбце каталога неразрывный.
- Не хранить результат `tr` в `static let` и в свойствах, которые живут дольше экрана: они не сменят язык.
- После сборки в Xcode новые ключи сами появляются в `Localizable.xcstrings`, перевести их нужно в той же задаче.
- Новый язык: значение в `AppLanguage`, `knownRegions` проекта, столбец в трёх каталогах приложения и в каталоге виджетов.
- Запустить на другом языке: аргумент `-AppleLanguages "(en)"`. Тесты идут на русском, это задано в схеме.

## Face ID в симуляторе

- Проверка в симуляторе: включить замок в настройках приложения (`defaults write com.azizov.hamyon …` пишет мимо его контейнера, выпускная сборка этого не увидит), запись лица `notifyutil -s com.apple.BiometricKit.enrollmentChanged 1` и `-p` того же имени, совпадение лица `notifyutil -p com.apple.BiometricKit_Sim.pearl.match` (всё через `xcrun simctl spawn`).

## Тестовые данные

`sh TestData/generate.sh` собирает книгу на год (`Hamyon-тестовые-данные-год.json`) для ручной проверки: загрузить через «Настройки → Данные».

## После обновления iOS

Быстрый доступ по удержанию «+» и подсветка в гиде опираются на внутреннее устройство панели вкладок и верхней панели. После каждой новой версии iOS проверить их в первую очередь.

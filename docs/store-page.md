# Страница в App Store

> **Код:** `HamyonUITests/StoreShots.swift`, `docs/store/`

Тексты и снимки для App Store Connect. Ничего ещё не отправлено. Что осталось до выпуска: [release.md](release.md).

Основной язык страницы русский, английский пока не добавлять: в магазинах Таджикистана, Узбекистана, Казахстана и Кыргызстана без английского перевода Apple показывает основной язык.

## Название

```text name
Hamyon: учёт финансов
```

## Подзаголовок

```text subtitle
Расходы, бюджеты, долги и цели
```

## Рекламный текст

Меняется без новой проверки приложения.

```text promo
Записывайте траты за несколько касаний и смотрите, сколько денег останется к концу месяца. Без рекламы и без подключения к банку.
```

## Ключевые слова

До 100 байт, русская буква занимает два. Слова из названия и подзаголовка сюда не входят: по ним приложение находится и так. Названия других приложений запрещены.

```text keywords
доходы,деньги,кошелек,кредит,сомони,баланс,валюта,чек
```

## Описание

Цены не указывать: в каждой стране они свои, Apple показывает их сама.

```text description
Hamyon показывает, сколько у вас денег и куда они уходят. Наличные, карты и сбережения в разных валютах собраны в один баланс, а график подсказывает, с чем вы придёте к концу месяца.

Записи вы вносите сами. Приложение не подключается к банку, не показывает рекламу и работает без регистрации. Интернет нужен только для курсов валют, синхронизации, подписки и проверки новой версии.

ЗАПИСИ
• Расход, доход или перевод: сумма, категория, готово
• Частые траты добавляются в одно касание
• Метки, заметки и фото чеков
• Поиск и календарь

СТАТИСТИКА
• Куда ушли деньги по категориям
• Баланс по дням и прогноз до конца месяца

ПЛАНЫ
• Бюджеты: сколько осталось и хватит ли до конца месяца
• Плановые платежи с напоминанием
• Долги: кто кому должен и сколько уже вернули
• Кредиты: график, переплата и досрочные платежи
• Цели: сколько накоплено и сколько осталось
• Списки покупок

ВИДЖЕТЫ
Баланс, траты за день, ближайшие платежи, бюджеты и быстрая запись на экране «Домой».

ВАШИ ДАННЫЕ
• Записи хранятся на устройстве, своего сервера с ними у нас нет
• По желанию их копия хранится на вашем Google Диске и открывается на других ваших устройствах
• Вход в приложение можно закрыть Face ID, Touch ID или код-паролем
• Резервную копию можно сохранить в файл в любой момент

БЕСПЛАТНО
До трёх счетов, бюджетов, плановых платежей и долгов, одна цель и один кредит. Любые валюты, напоминания, резервные копии и синхронизация.

HAMYON ПЛЮС
Подписка на месяц или на год снимает эти ограничения и добавляет статистику за любой период, подкатегории в записях, все цвета и чёрную тему, больше места для фото, поиск по сумме и выгрузку в CSV. Когда подписка закончится, все ваши записи останутся.

Первый месяц бесплатный для тех, кто оформляет подписку впервые. Потом списывается цена выбранного срока. Если отменить подписку в этот месяц, ничего не спишется, а все возможности останутся до его конца.

Подписка продлевается автоматически, если не отменить её хотя бы за сутки до конца периода. Управлять ей и отменить её можно в настройках аккаунта Apple.

Условия использования: https://www.apple.com/legal/internet-services/itunes/dev/stdeula/
```

Когда заработает сайт, добавить в конец описания адрес политики. Когда включится iCloud, в «Ваши данные» написать «в вашем iCloud или на вашем Google Диске».

## Заметки для проверяющего

Названия кнопок взяты из английского интерфейса. Меняется вступление, меню или перевод: сверить их здесь.

```text review
Hamyon is a personal finance tracker. All records are typed in by the user. The app does not connect to banks, does not move money, and does not offer loans or any other financial service. The "Loans" section only tracks a loan the user already has elsewhere.

No account is needed. On the first launch tap "Skip", "Continue for free", choose a currency, tap "Start", then "Not now" on the offer of reminders. The free features are open at once.

Google sign-in is optional and is not an account in our app. It only gives Hamyon access to its own hidden folder in the user's Google Drive (scope drive.appdata) to keep the user's devices in sync. To see it: Plans tab, gear icon, "Sign in". Signing out and deleting the data from Google Drive are in the same place.

Subscription "Hamyon Plus" (monthly, yearly): Plans tab, gear icon, "Hamyon Plus". It lifts the limits on the number of accounts, budgets, payments, goals, debts and loans, and unlocks statistics for other periods, subcategories, colour themes, more photo space, search by amount and CSV export. Both products start with a one-month free trial (introductory offer) for new subscribers.

The interface is in Russian and English and follows the language of the device; on a device in any other language it is in English. It can be changed in the app: Plans tab, gear icon, "Language".
```

## Поля

| Поле | Значение |
|---|---|
| Основная категория | Финансы |
| Дополнительная категория | Производительность |
| Возраст | 4+: на все вопросы анкеты «нет» |
| Конфиденциальность | «Данные не собираются», как в `PrivacyInfo.xcprivacy`: записи уходят только в облако самого человека |
| Лицензионное соглашение | стандартное Apple |
| Privacy Policy URL, Support URL | `/privacy` и `/support` на сайте ([server.md](server.md)) |

## Снимки экрана

Готовые файлы в `docs/store/iphone` (1320 × 2868) и `docs/store/ipad` (2064 × 2752), загружать по порядку номеров. Остальные размеры Apple делает из них сама. Снято на демо-книге без подписки, поэтому платных функций на снимках нет.

Переснять после изменений интерфейса:

1. `TEST_RUNNER_STORE_SHOTS=1 xcodebuild test … -only-testing:HamyonUITests/StoreShots` на iPhone 18 Pro Max и iPad Pro 13-inch. Без этой переменной тест пропускается. Время 9:41 ставит `xcrun simctl status_bar <UDID> override --time 9:41`.
2. `sh docs/store/make.sh <папка со снимками> iphone` (или `ipad`) добавляет подписи. Нужен Google Chrome.

Если приложение выйдет и для Mac, понадобятся отдельные снимки, например 2880 × 1800.

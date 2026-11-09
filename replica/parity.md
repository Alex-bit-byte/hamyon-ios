# Parity: Hamyon vs Wallet by BudgetBakers

Прогон 2026-11-08. Оригинал: WalletApp 5.7.5 на Mac, аккаунт пользователя, только просмотр. Клон: Hamyon 1.0 (Debug, Mac), копия версии — `версия 1.0/`.

## Вердикт: **shippable** по функциям

- Обязательные функции: **26 из 26**.
- Функции: **94,3 / 100** (после добавления трёх функций Wallet, найденных при съёмке; было 97,8).
- Открытых ошибок S1 и S2 нет (`bugs.md`: 2 найдены, обе исправлены).
- Раскладка: **13,2 / 100** — это не недоделка, а решение: вид взят из Finans по просьбе пользователя. Общая оценка скрипта 78,1 тянется вниз именно раскладкой.
- До «лучше оригинала» не хватает шага `/replica-entrepreneur` (жалобы пользователей Wallet → свои улучшения).

## Раскладка по экранам (Mac, режим layout, цвет не учитывается)

| экран | оценка | почему отличается |
| --- | --- | --- |
| S02 Главная | 15,6 | у Wallet узкая колонка ~480 pt по центру и баннер Premium; у Hamyon контент на всю ширину окна |
| S06 Форма записи | 16,4 | у Wallet своя цифровая панель и на Mac; у Hamyon поле с курсором и панель снизу окна, как в Finans |
| S08 Статистика | 12,5 | у Wallet список карточек-входов (Баланс, Расходы, Поток, Прогноз, Кредит, Доход); у Hamyon сразу раздел с графиком |
| S09 Планы | 11,3 | у Wallet две строки (платежи, бюджеты); у Hamyon четыре плитки и бюджеты сразу на экране |
| S21 Ещё | 10,4 | разный набор плиток (у Wallet премиум, группы, инвестиции, бизнес, ShareCost) |

Снимки: `screens/*-mac.png` (Wallet), `clone-screens/*-mac.png` (Hamyon), карты различий `diffs/*.png`.

## Поведение по сценариям

| сценарий | Wallet | Hamyon | решение |
| --- | --- | --- | --- |
| F01 записать расход | «+», сумма на панели, **счёт обязателен** («Обязательно»), категория, «Сохранить»: 5 нажатий | «+», сумма (курсор уже в поле), категория, «Сохранить»: 4, счёт подставлен | оставить, быстрее оригинала |
| F01 валюта записи | чип валюты в форме: запись в любой валюте | запись в валюте счёта | **сделать** (в списке недостающего) |
| F04 бюджет | вход через «Планирование» | то же + бюджеты видны сразу на экране «Планы» | оставить |
| F05 платёж | бейдж «1» на вкладке «Планирование» | блок «Ждут подтверждения» в «Планах», без бейджа на вкладке | **сделать бейдж** |
| F06/F07 цели, долги | на iOS/Mac нет (только Android, по справке) | есть | оставить, плюс клона |
| F08 счёт | плитка «Добавить счёт» | то же | — |
| Статистика | карточка «Прогноз» до конца периода, периоды 12 недель / 6 месяцев / 1 год | нет прогноза; неделя, месяц, год, всё, свой | **сделать прогноз**, периоды — по желанию |
| Монетизация | баннер Premium на главной, плитка «Купить премиум» | нет | оставить |
| Данные | облако, вход в аккаунт | только устройство, копия JSON | облако — отдельный этап |

## Что строить дальше (топ-5)

1. **Запись в другой валюте**, чем счёт (чип валюты в форме, пересчёт по курсу).
2. **Прогноз баланса** до конца периода в статистике (по плановым платежам и среднему).
3. **Напоминания**: плановые платежи, сроки долгов, перерасход бюджета (локальные уведомления).
4. **Бейдж на вкладке «Планы»** с числом ждущих платежей.
5. **Синхронизация Mac ↔ iPhone** через iCloud.

Затем `/replica-entrepreneur`, чтобы найти, чем Hamyon может быть лучше Wallet.

---

## Вывод `parity.py`

## Parity: 78.1 / 100

features 94.3  (61 counted, must-haves 26 of 26 done)
layout   13.2  (5 screens compared)

## By area, weakest first
- shopping                       0.0  (1 features)
- statistics                    86.7  (6 features)
- budgets                       88.9  (4 features)
- planned                       88.9  (4 features)
- records                       92.3  (17 features)
- onboarding                   100.0  (1 features)
- accounts                     100.0  (6 features)
- dashboard                    100.0  (7 features)
- categories                   100.0  (3 features)
- labels                       100.0  (1 features)
- templates                    100.0  (1 features)
- goals                        100.0  (4 features)
- debts                        100.0  (3 features)
- currencies                   100.0  (1 features)
- data                         100.0  (2 features)

## Missing, in build order
- [should] records: Record in a currency other than the account (currency chip in the form), no  (S06; seen in WalletApp 5.7.5 on Mac)
- [should] statistics: Statistics: balance forecast to the end of the period, no  (S08; Wallet "Прогноз" card)
- [should] budgets: Budget overspend warning, partial  (S10; colours and text only; no push notification)
- [could] planned: Planned payment reminders (local notifications), no  (S14; remind flag stored; notifications not scheduled yet)
- [could] records: Rolling periods: 12 weeks, 6 months, 1 year, no  (S08 period bar in Wallet)
- [could] shopping: Shopping lists, no  (S27 Android only in original; not built (could))

## Left out on purpose (not scored)
- Bank sync: partner contracts with banks
- Apple Pay transaction import: Apple Pay notification access
- Cloud sync and web app: needs backend; later
- Group sharing: needs backend
- Investments with live prices: needs licensed price feed
- Automatic categorization (ML) and rules: only for bank records in original
- Receipt photos warranty location: later

## Yours, not in the original (not scored)
- Theme colors and light dark mode (from Finans)

## Screens
- clone-screens/S21-more-mac.png            10.4
- clone-screens/S09-planning-mac.png        11.3
- clone-screens/S08-statistics-mac.png      12.5
- clone-screens/S02-dashboard-mac.png       15.6
- clone-screens/S06-record-form-mac.png     16.4

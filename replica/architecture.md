# Architecture: Hamyon

Локальное приложение без сервера: у пользователя уже есть стек (Finans), берём его.

## Стек

| слой | выбор | почему |
| --- | --- | --- |
| UI | SwiftUI, один таргет iOS 26 / macOS 26 | как Finans; один код на iPhone, iPad и Mac |
| графики | Swift Charts | встроен, Finans уже на нём |
| состояние | `@Observable` `Store` | как `BudgetStore` в Finans |
| хранение | один JSON-файл `hamyon.json` в Application Support, `Codable` | вся база = резервная копия; логика тестируется на простых структурах; без миграций SwiftData. Записей у человека тысячи, не миллионы: файл в сотни КБ |
| напоминания | `UserNotifications`, локальные | для плановых платежей и сроков долгов |
| экспорт | `fileExporter` / `fileImporter`, CSV и JSON | без зависимостей |
| тесты | Swift Testing, таргет `HamyonTests` | как в Finans |
| зависимости | нет | |

Сервера, авторизации, оплаты и почты нет: это локальный учёт. Облако — отдельный этап (CloudKit), см. «не сделано».

## Модель (Swift, а не SQL)

Деньги: `Int64` в минимальных единицах (дирамы, центы) + код валюты. Время: `Date` (UTC внутри, показ в часовом поясе устройства). Идентификаторы: `UUID`. Удаление: решено явно для каждой связи.

```swift
struct Currency   { code: String; rate: Decimal }          // rate: сколько базовой валюты за 1 единицу; у базовой 1
struct Account    { id; name; kind: AccountKind; currency: String; initialBalance: Int64;
                    color: Int; icon: String; excludedFromStats: Bool; archived: Bool; order: Int }
struct Category   { id; name; parentID: UUID?; kind: CategoryKind(.expense/.income); color; icon; hidden }
struct Record     { id; type: RecordType(.expense/.income/.transfer); amount: Int64 (>0);
                    accountID; toAccountID?; toAmount: Int64?; categoryID?; date; note; payee;
                    labelIDs: [UUID] (≤5); paymentType; status; plannedPaymentID?; debtID? }
struct Label      { id; name; color; archived }
struct Template   { id; name; type; amount; accountID?; categoryID?; payee; labelIDs; paymentType; note }
struct Budget     { id; name; amount; currency; period: BudgetPeriod(.week/.month/.year/.once(start,end));
                    categoryIDs; accountIDs; labelIDs; alertPercent }
struct PlannedPayment { id; name; type; amount; accountID; toAccountID?; categoryID?; startDate;
                    recurrence: Recurrence(.none/.daily/.weekly/.monthly/.yearly, interval);
                    autoConfirm; payee; labelIDs; note; paymentType; nextDate: Date?; remind: Bool }
struct Goal       { id; name; target; saved; currency; desiredDate?; color; icon; note; state }
struct Debt       { id; direction(.lent/.borrowed); person; note; accountID; amount; date; dueDate?; state }
struct Book       { version; baseCurrency; currencies; accounts; categories; records; labels;
                    templates; budgets; planned; goals; debts; widgets }
```

Правила удаления:
- Счёт → удаляются его записи (подтверждение с числом записей); переводы на этот счёт тоже; бюджеты теряют ссылку; плановые платежи и долги на счёт удаляются. Последний счёт удалить нельзя.
- Категория → записи получают родительскую категорию, если удалили подкатегорию, иначе «без категории»; подкатегории удаляются вместе с родителем.
- Метка → снимается со всех записей.
- Плановый платёж → созданные им записи остаются.
- Долг → платёжные записи остаются, ссылка `debtID` очищается.

Инварианты (в тестах):
- Баланс счёта = начальный + доходы − расходы − переводы со счёта + переводы на счёт (`toAmount ?? amount`).
- Переводы не входят в доход/расход и денежный поток.
- Счета `excludedFromStats` не входят в статистику и общий баланс; архивные не входят в списки выбора, но их записи видны.
- Пересчёт в базовую валюту: `amount * rate`, округление до минимальной единицы.

## «API» = методы Store

| метод | что делает | сценарий |
| --- | --- | --- |
| `setup(base:)` | первый запуск: базовая валюта, счёт «Наличные», стандартные категории | F01 |
| `save(account:)`, `delete(account:)`, `reorder` | счета | F08 |
| `save(record:)`, `delete(record:)`, `duplicate(record:)` | записи | F01 F02 |
| `records(matching: RecordFilter)` | период, счета, категории, метки, типы, текст | F09 |
| `balance(of:at:)`, `totalBalance(at:)` | балансы | F08 |
| `Statistics.*` | тренд баланса, структура расходов, поток, отчёт с % | F03 |
| `BudgetMath.status(budget:at:)` | spent, remaining, predicted, expected | F04 |
| `Scheduler.due(at:)`, `confirm`, `skip`, `runAutoConfirm(now:)` | плановые платежи | F05 |
| `GoalMath.monthlyNeeded` | цели | F06 |
| `debtRemaining`, `close`, `forgive` | долги | F07 |
| `exportCSV`, `backup`, `restore` | данные | S26 |

Фоновые задачи: при каждом запуске и выходе на передний план `runAutoConfirm(now:)` создаёт записи по авто-платежам, срок которых прошёл (идемпотентно: `nextDate` сдвигается после каждой записи). Напоминания: пересоздаются при сохранении платежа/долга.

## Где больно

- **Повторы и короткие месяцы:** платёж на 31-е. Wallet пропускает; мы переносим на последний день месяца (лучше оригинала, это одна из жалоб). Расчёт через `Calendar`, от даты начала, а не от прошлой даты, чтобы 31 → 30 → 31 не «съезжал».
- **Идемпотентность авто-подтверждения:** две копии приложения (Mac и iPhone) без синхронизации не мешают друг другу, у каждой своя база.
- **Часовые пояса:** периоды (день, неделя, месяц) считаются по `Calendar.current`; неделя с понедельника.
- **Валюты:** курс задаётся вручную; при смене курса старые записи пересчитываются по новому (как в Wallet: курс один).
- **Целостность файла:** запись атомарная (`.atomic`), при ошибке чтения старый файл не затирается, а переименовывается в `hamyon.corrupt-<дата>.json`.

## Порядок сборки

1. **Срез:** модель + Store + JSON; первый запуск; главная со счетами; форма записи (расход/доход/перевод) с клавиатурой из Finans; список записей. S01 S02 S05 S06. Тесты балансов.
2. **Must:** счета (S03 S04), категории (S07), статистика (S08), бюджеты (S10–S12), плановые (S13 S14), цели (S15–S17), долги (S18–S20).
3. **Should:** фильтры и поиск, метки, шаблоны, валюты, отчёт с %, виджеты главной, экспорт/копия, прогноз бюджета, авто-подтверждение.
4. **Could:** напоминания, статусы записи, скрытие категорий, настройка виджетов, списки покупок.

## Итог

SwiftUI + Swift Charts + JSON-файл, 11 сущностей, ~25 методов Store. Риски: повторы платежей, валюты в итогах, производительность списков на больших объёмах (ленивые списки, кэш балансов).

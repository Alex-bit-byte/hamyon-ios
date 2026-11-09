# Components: Hamyon

Источник стиля: Finans (`Theme.swift`, `AmountEntry.swift`, `Settings.swift`, `AppDialog.swift`). Общие правила:
фон `AppBackground` (градиент + два пятна света), карточки радиус 20 с обводкой `border`, суммы моноширинными цифрами,
иконки SF Symbols, на Mac формы выезжают панелью снизу окна, на iPhone листом. Liquid Glass только на круглых кнопках и клавишах.

```
AccountTile                                   S02 S03
  layout    иконка в круге цвета счёта, имя, баланс крупно (tile-value), валюта мелко
  states    обычный, отрицательный баланс (expense), исключён из статистики (значок eye.slash), архив (не показывается)
  a11y      кнопка «Счёт X, баланс Y»
RecordRow                                     S02 S03 S05 S11 S19
  layout    круг 36 с иконкой категории (тинт цвета категории), название категории / «Перевод», вторая строка: счёт · заметка,
            справа сумма: расход expense с «−», доход income с «+», перевод transfer без знака
  states    обычный, без категории, запланирован (пунктирный круг)
  actions   тап → правка; свайп/контекстное меню → дублировать, удалить
DayHeader                                     S05
  layout    «Сегодня» / «Вчера» / «пн, 3 ноября» слева, итог дня справа (muted)
PeriodBar                                     S05 S08 S11
  layout    стрелки ‹ › по краям, подпись периода по центру, меню режима (неделя, месяц, год, всё время)
  states    нельзя вперёд дальше текущего периода — стрелка disabled
TypeSegment                                   S06 S14
  values    Расход (expense), Доход (income), Перевод (transfer); цвет поля суммы следует за типом
AmountField + AmountKeypad                    S06 S12 S14 S17 S20
  из Finans без изменений: большое цветное поле суммы, на iPhone своя клавиатура, «Далее»/«Сохранить» акцентом
FormRow (пикер)                               S06 и все формы
  layout    иконка в круге 28, заголовок, значение справа (muted), шеврон
CategoryGrid                                  S07
  layout    адаптивная сетка кругов 52 с иконками, подпись; тап по родителю с детьми → второй уровень, «Вся категория»
ProgressBar                                   S10 S11 S15 S16
  states    норма (accent), ≥ alertPercent (loan), > 100 % (expense); подписи «Потрачено X из Y», «Осталось Z»
StatTile                                      S02 S08 S09
  из Finans: иконка в тинт-круге, заголовок, значение
SectionTile                                   S09 S21
  из Finans SettingsTile: фиксированная высота 124
WidgetCard                                    S02
  layout    заголовок heading + ссылка «Все», содержимое; пустое состояние текстом с иконкой
Charts                                        S08 S02 S11
  balance   линия + область, accent
  structure кольцевая диаграмма (SectorMark, innerRadius 0.6), легенда списком с процентами
  cashflow  столбцы доход/расход по месяцам (income/expense)
EmptyState                                    все списки
  ContentUnavailableView с иконкой и кнопкой действия
ConfirmDialog                                 удаления
  из Finans appDialog: красная кнопка сверху, «Отмена»
```

Доступность: каждое значение суммы читается с валютой и знаком; Dynamic Type на iPhone; клавиатура на Mac (Return — далее, Esc — закрыть панель, ⌘N — новая запись).

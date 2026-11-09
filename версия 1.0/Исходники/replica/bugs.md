# Bugs: Hamyon

Прогон 2026-11-08. Git нет, поэтому вместо коммита указан файл исправления.

## Итог

| | |
| --- | --- |
| Случаев в плане | 34 |
| Автоматически | 19 UI-тестов (XCUITest, iPhone 17 Pro) + 29 unit-тестов (Swift Testing) |
| Прошло | 19 / 19 UI, 29 / 29 unit (после исправлений) |
| Ошибок найдено | 2 (S3: 1, S4: 1), обе исправлены |
| Вручную | светлая тема iPhone — без замечаний |
| Не проверено | iPad, Mac только клавиатурой, VoiceOver на живом устройстве |

### BUG-001: VoiceOver читает поле суммы как голую цифру

- Severity: S3
- Flow / case: F01 / F01-E5, X-2
- Screen: S06 и все формы с суммой
- Build: без git  Device: iPhone 17 Pro (симулятор), iOS 26

Steps
1. Открыть новую запись.
2. Набрать на цифровой панели «9».
3. Посмотреть доступность поля суммы.

Expected: элемент «Сумма», значение «9».
Actual: кнопка с подписью «9» — та же, что у клавиши «9»; VoiceOver не говорит, что это сумма, тест не может различить поле и клавишу.
Evidence: `testF01E5_cancelSavesNothing` — «Multiple matching elements found» для кнопки «9».
Suspected cause: `.accessibilityElement(children: .combine)` на контейнере не переименовывает вложенную кнопку.
Status: fixed — подпись, значение и подсказка теперь на самой кнопке (`Design/Components.swift`, `AmountInput`).

### BUG-002: поля «Название» подписаны текстом примера

- Severity: S4
- Flow / case: F06-H1, F08-H1
- Screen: S04, S12, S14, S17
- Build: без git  Device: iPhone 17 Pro (симулятор), iOS 26

Steps
1. Открыть «Новый счёт» (или бюджет, платёж, цель).
2. Найти поле названия по доступности.

Expected: поле «Название».
Actual: поле читается как «Например, «Карта Алиф»».
Evidence: `testF08H1_newAccountTile` — «No matches found» для поля «Название».
Status: fixed — `.accessibilityLabel("Название")` у четырёх полей (`AccountViews`, `PlanningViews` ×2, `GoalsAndDebts`).

## Проверить

- iPad: таблицы и плитки на широком экране.
- Mac: пройти форму записи одной клавиатурой (Tab, Return, Esc).
- Плавающая «+» на iPhone перекрывает сумму последней строки, пока список не прокручен до конца (видно и в тёмной, и в светлой теме) — возможно S4.

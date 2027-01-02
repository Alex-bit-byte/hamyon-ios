# Карта документов

| Вопрос | Документ | Код |
|---|---|---|
| Что это за приложение | [README](../README.md) | |
| Что сейчас в работе и что дальше | [HANDOFF](../HANDOFF.md) | |
| Правила работы для помощника | [AGENTS](../AGENTS.md) | |
| Где что лежит, как хранятся данные | [architecture.md](architecture.md) | `Hamyon/`, `Shared/`, `HamyonWidgets/` |
| Как считаются деньги, планы, долги | [logic.md](logic.md) | `Hamyon/Model/` |
| Экраны, жесты, темы, плавность | [interface.md](interface.md) | `Hamyon/Views/`, `Hamyon/Design/` |
| Что платное | [subscription.md](subscription.md) | `Hamyon/Model/Entitlements.swift` |
| Сборка, тесты, аргументы запуска | [development.md](development.md) | `HamyonTests/`, `HamyonUITests/` |
| Почему сделано так | [decisions.md](decisions.md) | |
| Что осталось до App Store | [release.md](release.md) | |
| Промты для издателя и его агентов | [launch-prompts.md](launch-prompts.md) | |
| Тексты и снимки для страницы App Store | [store-page.md](store-page.md) | `HamyonUITests/StoreShots.swift` |
| Сайт; вход и оплата «Плюса» на Android (план) | [server.md](server.md) | `site/` |

## Архив

[replica/](../replica/README.md): материалы первых дней (8 ноября 2026), когда приложение начиналось как повтор Wallet. Описывают прошлое, не текущее состояние.

## Как вести

- Один факт в одном месте, в остальных ссылка.
- Документ правится вместе с кодом, который он описывает.
- Описываем, как устроено сейчас. Историю правок хранит git.
- Новый документ сразу добавляется в эту таблицу.

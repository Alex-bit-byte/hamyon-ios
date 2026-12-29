import Foundation

enum CSVExport {
    /// One line per record, oldest first, separated by semicolons (what Excel expects with a Russian locale).
    static func records(_ book: Book) -> String {
        let header = [tr("Дата"), tr("Тип"), tr("Сумма"), tr("Валюта"), tr("Счёт"), tr("На счёт"), tr("Категория"), tr("Подкатегория"), tr("Получатель"), tr("Заметка"), tr("Метки"), tr("Способ оплаты"), tr("Зачислено"), tr("Валюта зачисления")]
        var lines = [header.joined(separator: ";")]
        let dateStyle = Date.ISO8601FormatStyle(timeZone: .current).year().month().day().time(includingFractionalSeconds: false)
        for record in book.records.sorted(by: { $0.date < $1.date }) {
            let category = book.category(record.categoryID)
            let parent = category?.parentID.flatMap { book.category($0) }
            let signed = record.type == .expense ? -record.amount : record.amount
            let fields = [
                record.date.formatted(dateStyle),
                record.type.title,
                Money.editable(signed).isEmpty ? "0" : Money.editable(signed),
                book.currency(of: record.accountID),
                text(book.account(record.accountID)?.name ?? ""),
                text(book.account(record.toAccountID)?.name ?? ""),
                text(parent?.name ?? category?.name ?? ""),
                text(parent == nil ? "" : (category?.name ?? "")),
                text(record.payee),
                text(record.note),
                text(record.labelIDs.compactMap { book.label($0)?.name }.joined(separator: ", ")),
                record.paymentType.title,
                // What arrived by a transfer between currencies.
                record.toAmount.map { Money.editable($0) } ?? "",
                record.toAmount == nil ? "" : book.currency(of: record.toAccountID),
            ]
            lines.append(fields.map { escape($0) }.joined(separator: ";"))
        }
        return lines.joined(separator: "\n") + "\n"
    }

    /// A spreadsheet reads text that starts with "=", "+", "-" or "@" as a formula; an apostrophe keeps it text.
    static func text(_ field: String) -> String {
        guard let first = field.first, "=+-@".contains(first) else { return field }
        return "'" + field
    }

    static func escape(_ field: String) -> String {
        guard field.contains(where: { $0 == ";" || $0 == "\"" || $0 == "\n" || $0 == "," }) else { return field }
        return "\"" + field.replacingOccurrences(of: "\"", with: "\"\"") + "\""
    }
}

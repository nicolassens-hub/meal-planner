import Foundation
import GRDB

/// Informations extraites d'un fichier de données tabulaires
public struct ImportResult {
    public let headers: [String]
    public let previewRows: [[String]]
    public let totalRows: Int
}

/// Service d'importation de données tabulaires (CSV)
/// Supporte les fichiers .csv avec séparateurs virgule, point-virgule ou tabulation
public class ImportService {

    /// Lit un fichier CSV et retourne un aperçu des données
    public func inspect(fileURL: URL) throws -> ImportResult {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        let rows = try parseCSV(content)

        guard !rows.isEmpty else {
            throw ImportError.emptyFile("Le fichier est vide ou illisible.")
        }

        let headers = rows[0]
        let dataRows = Array(rows.dropFirst())
        let previewRows = Array(dataRows.prefix(5))

        return ImportResult(
            headers: headers,
            previewRows: previewRows,
            totalRows: dataRows.count
        )
    }

    /// Import les noms de plats depuis une colonne spécifique (index 0-based)
    public func importDishNames(from fileURL: URL, columnIndex: Int) throws -> [String] {
        let content = try String(contentsOf: fileURL, encoding: .utf8)
        let rows = try parseCSV(content)

        guard rows.count > 1 else {
            throw ImportError.emptyFile("Le fichier ne contient pas de données.")
        }

        var dishNames: [String] = []
        for row in rows.dropFirst() {
            guard columnIndex < row.count else { continue }
            let value = row[columnIndex].trimmingCharacters(in: .whitespacesAndNewlines)
            if !value.isEmpty {
                dishNames.append(value)
            }
        }

        return dishNames
    }

    /// Import les noms de plats en base de données avec détection de doublons
    @discardableResult
    public func importIntoDatabase(
        dishNames: [String],
        sourceLabel: String = "CSV"
    ) throws -> (imported: Int, skipped: Int) {
        let db = DatabaseService.shared
        var imported = 0
        var skipped = 0

        try db.write { db in
            for name in dishNames {
                let existing = try Recipe
                    .filter(Column("nom") == name)
                    .fetchOne(db)

                if existing != nil {
                    skipped += 1
                    continue
                }

                var recipe = Recipe(
                    nom: name,
                    categorie: "Plat",
                    sourceImport: sourceLabel,
                    portions: 4,
                    vegetarian: false,
                    repasFun: false,
                    soupe: false
                )
                try recipe.insert(db)
                imported += 1
            }
        }

        return (imported, skipped)
    }

    // MARK: - Parser CSV

    /// Parse un contenu CSV en lignes de cellules
    /// Détecte automatiquement le séparateur (virgule, point-virgule, tabulation)
    private func parseCSV(_ content: String) throws -> [[String]] {
        let lines = content.components(separatedBy: .newlines)
            .filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }

        guard let firstLine = lines.first else {
            return []
        }

        // Détecte le séparateur
        let separators: [Character] = [",", ";", "\t"]
        var detectedSeparator: Character = ","
        var maxCount = 0

        for sep in separators {
            let count = firstLine.components(separatedBy: String(sep)).count
            if count > maxCount {
                maxCount = count
                detectedSeparator = sep
            }
        }

        // Parse chaque ligne
        var rows: [[String]] = []
        for line in lines {
            let cells = parseCSVLine(line, separator: detectedSeparator)
            rows.append(cells)
        }

        return rows
    }

    /// Parse une ligne CSV en gérant les guillemets
    private func parseCSVLine(_ line: String, separator: Character) -> [String] {
        var cells: [String] = []
        var currentCell = ""
        var inQuotes = false
        var i = line.startIndex

        while i < line.endIndex {
            let char = line[i]

            if char == "\"" {
                inQuotes.toggle()
            } else if char == separator && !inQuotes {
                cells.append(currentCell.trimmingCharacters(in: .whitespaces))
                currentCell = ""
            } else {
                currentCell.append(char)
            }

            i = line.index(after: i)
        }

        cells.append(currentCell.trimmingCharacters(in: .whitespaces))
        return cells
    }
}

public enum ImportError: Error, LocalizedError {
    case emptyFile(String)
    case invalidFormat(String)

    public var errorDescription: String? {
        switch self {
        case .emptyFile(let msg), .invalidFormat(let msg):
            return msg
        }
    }
}

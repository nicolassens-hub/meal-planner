import Foundation
import GRDB
import ZIPFoundation

/// Informations extraites d'un fichier Excel
public struct ExcelImportResult {
    public let sheetNames: [String]
    public let previewRows: [[String]]
    public let totalRows: Int
    public let headers: [String]
}

/// Service d'importation de fichiers Excel (.xlsx)
/// Parse le format OpenXML (ZIP + XML) des fichiers XLSX
public class ExcelImportService {

    /// Lit les onglets et un aperçu des données d'un fichier Excel
    public func inspect(fileURL: URL) throws -> ExcelImportResult {
        let data = try Data(contentsOf: fileURL)
        let (headers, rows) = try parseXLSX(data: data)

        guard !rows.isEmpty else {
            throw ExcelImportError.emptyFile("Le fichier Excel est vide ou illisible.")
        }

        let previewRows = Array(rows.prefix(6))

        return ExcelImportResult(
            sheetNames: ["Feuil1"],
            previewRows: previewRows,
            totalRows: rows.count,
            headers: headers
        )
    }

    /// Import les noms de plats depuis une colonne spécifique (index 0-based)
    public func importDishNames(
        from fileURL: URL,
        columnIndex: Int
    ) throws -> [String] {
        let data = try Data(contentsOf: fileURL)
        let (_, rows) = try parseXLSX(data: data)

        guard !rows.isEmpty else {
            throw ExcelImportError.emptyFile("Le fichier Excel est vide.")
        }

        var dishNames: [String] = []
        // Ignore la première ligne (en-têtes)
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
        sourceLabel: String = "Excel"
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

    // MARK: - Parser XLSX

    /// Parse un fichier XLSX et retourne (en-têtes, lignes de données)
    private func parseXLSX(data: Data) throws -> (headers: [String], rows: [[String]]) {
        // Un XLSX est une archive ZIP contenant des XML
        // Structure typical :
        //   xl/sharedStrings.xml — chaînes partagées
        //   xl/worksheets/sheet1.xml — données de la feuille

        let archive = try Archive(data: data, accessMode: .read)

        // 1. Lit les chaînes partagées
        var sharedStrings: [String] = []
        if let sharedStringsFile = archive["xl/sharedStrings.xml"] {
            let xmlData = try sharedStringsFile.data(anchoredTo: nil)
            sharedStrings = try parseSharedStrings(xmlData)
        }

        // 2. Lit la première feuille
        guard let sheetFile = archive["xl/worksheets/sheet1.xml"] else {
            throw ExcelImportError.invalidFormat("Impossible de trouver la feuille de calcul dans le fichier XLSX.")
        }

        let sheetData = try sheetFile.data(anchoredTo: nil)
        let rows = try parseWorksheet(sheetData, sharedStrings: sharedStrings)

        guard !rows.isEmpty else {
            return ([], [])
        }

        let headers = rows[0]
        let dataRows = Array(rows.dropFirst())

        return (headers, dataRows)
    }

    /// Parse le fichier sharedStrings.xml
    private func parseSharedStrings(_ data: Data) throws -> [String] {
        guard let xmlString = String(data: data, encoding: .utf8) else {
            return []
        }

        var strings: [String] = []
        // Extraction basique des balises <si><t>...</t></si>
        // Une implémentation complète utiliserait un parseur XML comme FoundationXML

        let pattern = #"<si>.*?<t[^>]*>([^<]*)</t>.*?</si>"#
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.dotMatchesLineSeparators]) else {
            return []
        }

        let range = NSRange(xmlString.startIndex..., in: xmlString)
        regex.enumerateMatches(in: xmlString, options: [], range: range) { match, _, _ in
            guard let match = match,
                  let textRange = Range(match.range(at: 1), in: xmlString) else { return }
            let text = String(xmlString[textRange])
            // Décode les entités XML de base
            let decoded = text
                .replacingOccurrences(of: "&amp;", with: "&")
                .replacingOccurrences(of: "&lt;", with: "<")
                .replacingOccurrences(of: "&gt;", with: ">")
                .replacingOccurrences(of: "&quot;", with: "\"")
                .replacingOccurrences(of: "&apos;", with: "'")
            strings.append(decoded)
        }

        return strings
    }

    /// Parse le fichier sheet1.xml et extrait les valeurs de cellules
    private func parseWorksheet(_ data: Data, sharedStrings: [String]) throws -> [[String]] {
        guard let xmlString = String(data: data, encoding: .utf8) else {
            return []
        }

        var rows: [[String]] = []

        // Extraction des lignes <row>...</row>
        let rowPattern = #"<row[^>]*>(.*?)</row>"#
        guard let rowRegex = try? NSRegularExpression(pattern: rowPattern, options: [.dotMatchesLineSeparators]) else {
            return []
        }

        let fullRange = NSRange(xmlString.startIndex..., in: xmlString)
        rowRegex.enumerateMatches(in: xmlString, options: [], range: fullRange) { match, _, _ in
            guard let match = match,
                  let rowRange = Range(match.range(at: 1), in: xmlString) else { return }

            let rowContent = String(xmlString[rowRange])
            var cells: [String] = []

            // Extraction des cellules <c>...</c> dans la ligne
            let cellPattern = #"<c[^>]*?(?:\s+t="([^"]*)")?[^>]*>(?:<v>([^<]*)</v>)?.*?</c>|<c[^>]*/>"#
            guard let cellRegex = try? NSRegularExpression(pattern: cellPattern, options: [.dotMatchesLineSeparators]) else {
                return
            }

            let cellRange = NSRange(rowContent.startIndex..., in: rowContent)
            var columnIndex = 0
            cellRegex.enumerateMatches(in: rowContent, options: [], range: cellRange) { cellMatch, _, _ in
                guard let cellMatch = cellMatch else { return }

                var value = ""
                // Groupe 1 : type de cellule (s=shared string, etc.)
                // Groupe 2 : valeur <v>
                if let valueRange = Range(cellMatch.range(at: 2), in: rowContent) {
                    value = String(rowContent[valueRange])

                    // Si c'est une shared string, résout la valeur
                    if let typeRange = Range(cellMatch.range(at: 1), in: rowContent) {
                        let cellType = String(rowContent[typeRange])
                        if cellType == "s", let index = Int(value), index < sharedStrings.count {
                            value = sharedStrings[index]
                        }
                    }
                }

                // Gère les colonnes vides (cellules manquantes)
                while cells.count < columnIndex {
                    cells.append("")
                }
                cells.append(value)
                columnIndex += 1
            }

            if !cells.isEmpty {
                rows.append(cells)
            }
        }

        return rows
    }
}

public enum ExcelImportError: Error, LocalizedError {
    case emptyFile(String)
    case invalidFormat(String)

    public var errorDescription: String? {
        switch self {
        case .emptyFile(let msg), .invalidFormat(let msg):
            return msg
        }
    }
}

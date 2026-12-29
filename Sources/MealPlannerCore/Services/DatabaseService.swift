import Foundation
import GRDB

/// Service de gestion de la base de données SQLite locale
public class DatabaseService {
    public static let shared = DatabaseService()

    private var dbPool: DatabasePool!

    private init() {}

    /// Initialise la base de données et crée les tables si nécessaire
    public func setup() throws {
        let fileManager = FileManager.default
        let documentsURL = fileManager.urls(for: .documentDirectory, in: .userDomainMask).first!
        let dbURL = documentsURL.appendingPathComponent("mealplanner.sqlite")

        dbPool = try DatabasePool(path: dbURL.path)

        // Désactive le mode WAL pour la compatibilité maximale
        try dbPool.write { db in
            try db.execute(sql: "PRAGMA journal_mode = DELETE")
        }

        try createTables()
        try seedDefaultData()
    }

    /// Crée toutes les tables nécessaires
    private func createTables() throws {
        try dbPool.write { db in
            // Table ingredients
            try db.create(table: "ingredients", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("nom", .text).notNull()
                t.column("uniteParDefaut", .text).notNull().defaults(to: "g")
                t.column("categorie", .text).notNull().defaults(to: "Divers")
            }

            // Table recipe_ingredients (jointure)
            try db.create(table: "recipe_ingredients", ifNotExists: true) { t in
                t.column("recipeId", .integer).notNull()
                t.column("ingredientId", .integer).notNull()
                t.column("quantite", .double).notNull()
                t.column("unite", .text).notNull()
                t.primaryKey(["recipeId", "ingredientId"])
            }

            // Table recipes
            try db.create(table: "recipes", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("nom", .text).notNull()
                t.column("categorie", .text).notNull().defaults(to: "Plat")
                t.column("urlSource", .text)
                t.column("sourceImport", .text)
                t.column("portions", .integer).notNull().defaults(to: 4)
                t.column("tempsPreparationActif", .integer).notNull().defaults(to: 0)
                t.column("tempsCuisson", .integer).notNull().defaults(to: 0)
                t.column("instructions", .text)
                t.column("vegetarian", .boolean).notNull().defaults(to: false)
                t.column("repasFun", .boolean).notNull().defaults(to: false)
                t.column("soupe", .boolean).notNull().defaults(to: false)
                t.column("soupeRepasComplet", .boolean).notNull().defaults(to: false)
                t.column("batchCooking", .boolean).notNull().defaults(to: false)
                t.column("lunchBox", .boolean).notNull().defaults(to: false)
                t.column("conservationJours", .integer)
                t.column("saison", .text)
                t.column("noteUtilisateur", .integer).notNull().defaults(to: 0)
                t.column("favorite", .boolean).notNull().defaults(to: false)
                t.column("dateDernierePreparation", .datetime)
                t.column("equipements", .text)
                t.column("ingredientsJSON", .text)
                t.column("nutritionalDataJSON", .text)
                t.column("createdAt", .datetime).notNull()
                t.column("updatedAt", .datetime).notNull()
            }

            // Table family_members
            try db.create(table: "family_members", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("prenom", .text).notNull()
                t.column("age", .integer).notNull()
                t.column("poids", .double)
                t.column("niveauActivite", .text).notNull().defaults(to: "modere")
                t.column("objectifProteinesJournalier", .integer)
                t.column("objectifProteinesParRepas", .integer)
                t.column("restrictions", .text)
                t.column("taillePortion", .text).notNull().defaults(to: "normale")
            }

            // Table weekly_menus
            try db.create(table: "weekly_menus", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("dateDebut", .datetime).notNull()
                t.column("dateGeneration", .datetime).notNull()
                t.column("valide", .boolean).notNull().defaults(to: false)
                t.column("notes", .text)
            }

            // Table menu_items
            try db.create(table: "menu_items", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("menuId", .integer).notNull()
                t.column("recipeId", .integer).notNull()
                t.column("ordre", .integer).notNull()
                t.column("jourAffecte", .integer)
                t.column("typeRepas", .text)
                t.column("portionsSupplementaires", .integer).notNull().defaults(to: 0)
            }

            // Table pantry_stock
            try db.create(table: "pantry_stock", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("ingredientId", .integer).notNull()
                t.column("quantite", .double).notNull()
                t.column("unite", .text).notNull()
                t.column("lieu", .text).notNull().defaults(to: "placard")
                t.column("dateExpiration", .datetime)
            }

            // Table equipment
            try db.create(table: "equipment", ifNotExists: true) { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("nom", .text).notNull()
                t.column("quantite", .integer).notNull().defaults(to: 1)
            }
        }
    }

    /// Insère des données par défaut (équipements de base)
    private func seedDefaultData() throws {
        guard try Equipment.fetchCount(dbPool) == 0 else { return }

        let defaultEquipment = [
            Equipment(nom: "Thermomix", quantite: 1),
            Equipment(nom: "Four", quantite: 1),
            Equipment(nom: "Airfryer", quantite: 1),
            Equipment(nom: "Plaques", quantite: 4),
        ]

        try dbPool.write { db in
            for eq in defaultEquipment {
                try eq.insert(db)
            }
        }
    }

    /// Exécute une opération en lecture
    public func read<T>(_ body: (Database) throws -> T) throws -> T {
        try dbPool.read(body)
    }

    /// Exécute une opération en écriture
    public func write<T>(_ body: (Database) throws -> T) throws -> T {
        try dbPool.write(body)
    }

    /// Chemin du fichier de base de données
    public var databasePath: String {
        dbPool.path
    }
}

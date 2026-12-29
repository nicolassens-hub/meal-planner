import Foundation
import GRDB

/// Une ligne de la liste de courses
public struct ShoppingListItem: Identifiable, Equatable {
    public let id: Int64
    public let ingredientId: Int64
    public let nom: String
    public let quantiteAAcheter: Double
    public let quantiteDisponible: Double
    public let unite: String
    public let categorie: String
    public var checked: Bool

    public var quantiteManquante: Double {
        max(0, quantiteAAcheter - quantiteDisponible)
    }
}

/// Ligne consolidée d'ingrédient nécessaire (avant déduction du stock)
public struct ConsolidatedIngredient {
    public let ingredientId: Int64
    public let nom: String
    public let quantiteTotale: Double
    public let unite: String
    public let categorie: String
}

/// Service de génération et gestion de la liste de courses
public class ShoppingListService {

    /// Génère la liste de courses consolidée pour un menu donné
    public func generateShoppingList(for menuId: Int64) throws -> [ShoppingListItem] {
        let db = DatabaseService.shared

        // 1. Récupère tous les items du menu avec leurs recettes
        let menuItems = try db.read { db -> [(MenuItem, Recipe)] in
            let items = try MenuItem
                .filter(Column("menuId") == menuId)
                .fetchAll(db)

            return try items.compactMap { item in
                guard let recipe = try Recipe.fetchOne(db, key: item.recipeId) else { return nil }
                return (item, recipe)
            }
        }

        // 2. Consolidate les ingrédients de toutes les recettes
        let consolidated = try consolidateIngredients(from: menuItems)

        // 3. Récupère les stocks disponibles
        let stocks = try db.read { db -> [Int64: PantryStock] in
            let allStocks = try PantryStock.fetchAll(db)
            var result: [Int64: PantryStock] = [:]
            for stock in allStocks {
                // Additionne les stocks du même ingrédient
                if let existing = result[stock.ingredientId] {
                    result[stock.ingredientId] = PantryStock(
                        id: existing.id,
                        ingredientId: existing.ingredientId,
                        quantite: existing.quantite + stock.quantite,
                        unite: existing.unite,
                        lieu: existing.lieu
                    )
                } else {
                    result[stock.ingredientId] = stock
                }
            }
            return result
        }

        // 4. Construit la liste de courses avec déduction des stocks
        var shoppingItems: [ShoppingListItem] = []
        var nextId: Int64 = 1

        for ingredient in consolidated {
            let stock = stocks[ingredient.ingredientId]
            let quantiteDisponible = stock?.quantite ?? 0

            // Récupère le nom et la catégorie de l'ingrédient
            let ingredientInfo = try db.read { db -> (String, String) in
                guard let ing = try Ingredient.fetchOne(db, key: ingredient.ingredientId) else {
                    return ("Ingrédient #\(ingredient.ingredientId)", "Divers")
                }
                return (ing.nom, ing.categorie)
            }

            let item = ShoppingListItem(
                id: nextId,
                ingredientId: ingredient.ingredientId,
                nom: ingredientInfo.0,
                quantiteAAcheter: ingredient.quantiteTotale,
                quantiteDisponible: quantiteDisponible,
                unite: ingredient.unite,
                categorie: ingredientInfo.1,
                checked: false
            )
            shoppingItems.append(item)
            nextId += 1
        }

        // Trie par catégorie puis par nom
        return shoppingItems.sorted {
            if $0.categorie != $1.categorie {
                return $0.categorie < $1.categorie
            }
            return $0.nom < $1.nom
        }
    }

    /// Consolide les ingrédients de plusieurs recettes en additionnant les quantités
    private func consolidateIngredients(from menuItems: [(MenuItem, Recipe)]) -> [ConsolidatedIngredient] {
        var consolidated: [Int64: ConsolidatedIngredient] = [:]

        for (menuItem, recipe) in menuItems {
            // Calcule le facteur de portion
            // portions totales = portions de base + portions supplémentaires (lunch boxes)
            let totalPortions = recipe.portions + menuItem.portionsSupplementaires
            let portionFactor = Double(totalPortions) / Double(max(1, recipe.portions))

            // Parse les ingrédients de la recette depuis ingredientsJSON
            guard let ingredientsData = recipe.ingredientsJSON,
                  let ingredients = try? parseRecipeIngredients(ingredientsData) else {
                continue
            }

            for ingredient in ingredients {
                let adjustedQuantity = ingredient.quantite * portionFactor
                let key = ingredient.ingredientId

                if var existing = consolidated[key] {
                    // Additionne si même unité, sinon ignore (unités incompatibles)
                    if existing.unite == ingredient.unite {
                        let newQuantity = existing.quantiteTotale + adjustedQuantity
                        consolidated[key] = ConsolidatedIngredient(
                            ingredientId: existing.ingredientId,
                            nom: existing.nom,
                            quantiteTotale: newQuantity,
                            unite: existing.unite,
                            categorie: existing.categorie
                        )
                    }
                    // Si unités différentes, on ne consolide pas (logique conservatrice)
                } else {
                    consolidated[key] = ConsolidatedIngredient(
                        ingredientId: ingredient.ingredientId,
                        nom: ingredient.nom,
                        quantiteTotale: adjustedQuantity,
                        unite: ingredient.unite,
                        categorie: ingredient.categorie
                    )
                }
            }
        }

        return Array(consolidated.values)
    }

    /// Parse le JSON des ingrédients d'une recette
    private func parseRecipeIngredients(_ json: String) throws -> [RecipeIngredientInfo] {
        struct IngredientDTO: Codable {
            let ingredientId: Int64
            let nom: String
            let quantite: Double
            let unite: String
            let categorie: String
        }

        let dtos = try JSONDecoder().decode([IngredientDTO].self, from: Data(json.utf8))
        return dtos.map {
            RecipeIngredientInfo(
                ingredientId: $0.ingredientId,
                nom: $0.nom,
                quantite: $0.quantite,
                unite: $0.unite,
                categorie: $0.categorie
            )
        }
    }

    /// Met à jour le stock après consommation d'un ingrédient
    public func decrementStock(ingredientId: Int64, quantite: Double, unite: String) throws {
        let db = DatabaseService.shared

        try db.write { db in
            // Trouve le stock existant
            let stocks = try PantryStock
                .filter(Column("ingredientId") == ingredientId)
                .fetchAll(db)

            guard let stock = stocks.first(where: { $0.unite == unite }) else {
                // Crée un stock négatif pour tracer la consommation
                var newStock = PantryStock(
                    ingredientId: ingredientId,
                    quantite: -quantite,
                    unite: unite,
                    lieu: "placard"
                )
                try newStock.insert(db)
                return
            }

            var updated = stock
            updated.quantite = max(0, stock.quantite - quantite)
            try updated.update(db)
        }
    }

    /// Ajoute ou met à jour un stock
    public func updateStock(ingredientId: Int64, quantite: Double, unite: String, lieu: String = "placard") throws {
        let db = DatabaseService.shared

        try db.write { db in
            let existing = try PantryStock
                .filter(Column("ingredientId") == ingredientId)
                .filter(Column("lieu") == lieu)
                .fetchOne(db)

            if var stock = existing {
                stock.quantite = quantite
                stock.unite = unite
                try stock.update(db)
            } else {
                var newStock = PantryStock(
                    ingredientId: ingredientId,
                    quantite: quantite,
                    unite: unite,
                    lieu: lieu
                )
                try newStock.insert(db)
            }
        }
    }
}

/// Informations sur un ingredient dans une recette
public struct RecipeIngredientInfo {
    public let ingredientId: Int64
    public let nom: String
    public let quantite: Double
    public let unite: String
    public let categorie: String
}

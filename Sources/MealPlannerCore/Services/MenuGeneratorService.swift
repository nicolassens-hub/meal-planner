import Foundation
import GRDB

/// Résultat de la génération d'un menu hebdomadaire
public struct MenuGenerationResult {
    public let menuId: Int64
    public let items: [MenuItemWithRecipe]
    public let violations: [ConstraintViolation]
    public let warnings: [String]
}

public struct MenuItemWithRecipe {
    public let item: MenuItem
    public let recipe: Recipe
}

public struct ConstraintViolation {
    public let rule: String
    public let message: String
    public let severity: Severity

    public enum Severity {
        case error, warning
    }
}

/// Moteur de génération de menus hebdomadaires avec contraintes strictes
public class MenuGeneratorService {

    /// Nombre de repas par semaine
    public static let mealsPerWeek = 10
    /// Nombre de repas végétariens requis (50%)
    public static let vegetarianRequired = 5
    /// Période hivernale pour la soupe (1er nov au 31 mars)
    public static func isWinterDate(_ date: Date) -> Bool {
        let calendar = Calendar.current
        let month = calendar.component(.month, from: date)
        return month >= 11 || month <= 3
    }

    /// Génère une semaine de 10 repas en respectant toutes les contraintes
    public func generateWeeklyMenu(for date: Date = Date()) throws -> MenuGenerationResult {
        let db = DatabaseService.shared

        // 1. Récupère toutes les recettes disponibles
        let allRecipes = try db.read { db in
            try Recipe.fetchAll(db)
        }

        guard allRecipes.count >= 10 else {
            throw MenuGeneratorError.insufficientRecipes(
                "Bibliothèque insuffisante : \(allRecipes.count) recettes, 10 minimum requis."
            )
        }

        let vegetarianRecipes = allRecipes.filter { $0.vegetarian }
        let nonVegetarianRecipes = allRecipes.filter { !$0.vegetarian }
        let funRecipes = allRecipes.filter { $0.repasFun }
        let soupRecipes = allRecipes.filter { $0.soupe && $0.soupeRepasComplet }

        // Vérifications préliminaires
        var violations: [ConstraintViolation] = []
        var warnings: [String] = []

        if vegetarianRecipes.count < 5 {
            violations.append(ConstraintViolation(
                rule: "Règle 1 — Végétarien",
                message: "Pas assez de recettes végétariennes : \(vegetarianRecipes.count)/5 requis.",
                severity: .error
            ))
        }

        if funRecipes.isEmpty {
            violations.append(ConstraintViolation(
                rule: "Règle 2 — Repas fun",
                message: "Aucune recette 'repas fun' dans la bibliothèque.",
                severity: .error
            ))
        }

        if isWinterDate(date) && soupRecipes.isEmpty {
            violations.append(ConstraintViolation(
                rule: "Règle 3 — Soupe hivernale",
                message: "Aucune soupe complète disponible pour l'hiver.",
                severity: .error
            ))
        }

        if !violations.isEmpty {
            throw MenuGeneratorError.constraintViolations(violations)
        }

        // 2. Sélection avec scores
        let selected = try selectRecipesWithScores(
            vegetarian: vegetarianRecipes,
            nonVegetarian: nonVegetarianRecipes,
            fun: funRecipes,
            soups: soupRecipes,
            all: allRecipes,
            for: date
        )

        // 3. Crée le menu en base
        let menuId = try db.write { db -> Int64 in
            let calendar = Calendar.current
            let dateDebut = calendar.dateInterval(of: .weekOfYear, for: date)?.start ?? date

            var menu = WeeklyMenu(dateDebut: dateDebut)
            try menu.insert(db)
            guard let id = menu.id else {
                throw MenuGeneratorError.databaseError("Impossible de créer le menu")
            }

            // Insère les items du menu
            for (index, recipe) in selected.enumerated() {
                var item = MenuItem(
                    menuId: id,
                    recipeId: recipe.id!,
                    ordre: index + 1
                )
                try item.insert(db)
            }

            return id
        }

        // 4. Récupère les items avec recettes
        let items = try db.read { db -> [MenuItemWithRecipe] in
            let menuItems = try MenuItem
                .filter(Column("menuId") == menuId)
                .order(Column("ordre"))
                .fetchAll(db)

            return try menuItems.map { item in
                guard let recipe = try Recipe.fetchOne(db, key: item.recipeId) else {
                    throw MenuGeneratorError.databaseError("Recette introuvable: \(item.recipeId)")
                }
                return MenuItemWithRecipe(item: item, recipe: recipe)
            }
        }

        // 5. Vérification post-génération
        let finalViolations = try verifyConstraints(items: items, for: date)

        return MenuGenerationResult(
            menuId: menuId,
            items: items,
            violations: finalViolations,
            warnings: warnings
        )
    }

    /// Sélectionne les recettes en optimisant les scores
    private func selectRecipesWithScores(
        vegetarian: [Recipe],
        nonVegetarian: [Recipe],
        fun: [Recipe],
        soups: [Recipe],
        all: [Recipe],
        for date: Date
    ) throws -> [Recipe] {
        var selected: [Recipe] = []
        var usedProteinSources: [String] = []

        // Étape 1 : Soupe hivernale (si applicable)
        if Self.isWinterDate(date), let soup = soups.randomElement() {
            selected.append(soup)
        }

        // Étape 2 : Repas fun (peut être végétarien)
        let remainingFun = fun.filter { !selected.contains($0) }
        if let funRecipe = remainingFun.randomElement() {
            selected.append(funRecipe)
        }

        // Étape 3 : Compléter avec 5 végétariens au total
        let currentVegCount = selected.filter { $0.vegetarian }.count
        let needMoreVeg = max(0, 5 - currentVegCount)
        let availableVeg = vegetarian.filter { !selected.contains($0) }

        for _ in 0..<needMoreVeg {
            guard let veg = availableVeg.randomElement() else { break }
            if !selected.contains(veg) {
                selected.append(veg)
            }
        }

        // Étape 4 : Compléter avec des non-végétariens pour atteindre 10
        while selected.count < 10 {
            let candidates = nonVegetarian.filter { !selected.contains($0) }
            guard let pick = candidates.randomElement() else { break }
            selected.append(pick)
        }

        // Étape 5 : Si on a encore moins de 10, prendre n'importe quoi
        while selected.count < 10 {
            let candidates = all.filter { !selected.contains($0) }
            guard let pick = candidates.randomElement() else { break }
            selected.append(pick)
        }

        return selected
    }

    /// Vérifie que les contraintes sont respectées
    private func verifyConstraints(items: [MenuItemWithRecipe], for date: Date) throws -> [ConstraintViolation] {
        var violations: [ConstraintViolation] = []
        let recipes = items.map { $0.recipe }

        // Règle 1 : exactement 5 végétariens
        let vegCount = recipes.filter { $0.vegetarian }.count
        if vegCount != 5 {
            violations.append(ConstraintViolation(
                rule: "Règle 1 — Végétarien",
                message: "Nombre de repas végétariens : \(vegCount)/5 (attendu: 5).",
                severity: .error
            ))
        }

        // Règle 2 : au moins un repas fun
        if !recipes.contains(where: { $0.repasFun }) {
            violations.append(ConstraintViolation(
                rule: "Règle 2 — Repas fun",
                message: "Aucun repas fun dans la sélection.",
                severity: .error
            ))
        }

        // Règle 3 : soupe hivernale
        if Self.isWinterDate(date) {
            let hasCompleteSoup = recipes.contains { $0.soupe && $0.soupeRepasComplet }
            if !hasCompleteSoup {
                violations.append(ConstraintViolation(
                    rule: "Règle 3 — Soupe hivernale",
                    message: "Aucune soupe complète en période hivernale.",
                    severity: .error
                ))
            }
        }

        // Règle 6 : temps de préparation quotidien
        let slowRecipes = recipes.filter { $0.tempsPreparationActif > 30 }
        if !slowRecipes.isEmpty {
            violations.append(ConstraintViolation(
                rule: "Règle 6 — Temps quotidien",
                message: "\(slowRecipes.count) recette(s) dépassent 30 min de préparation active.",
                severity: .warning
            ))
        }

        return violations
    }

    /// Remplace un plat dans un menu existant en préservant les contraintes
    public func replaceMeal(in menuId: Int64, atOrder order: Int) throws -> [Recipe] {
        let db = DatabaseService.shared

        // Récupère le menu et ses items
        let items = try db.read { db -> [MenuItemWithRecipe] in
            let menuItems = try MenuItem
                .filter(Column("menuId") == menuId)
                .order(Column("ordre"))
                .fetchAll(db)

            return try menuItems.map { item in
                guard let recipe = try Recipe.fetchOne(db, key: item.recipeId) else {
                    throw MenuGeneratorError.databaseError("Recette introuvable")
                }
                return MenuItemWithRecipe(item: item, recipe: recipe)
            }
        }

        guard order > 0 && order <= items.count else {
            throw MenuGeneratorError.invalidOrder("Ordre invalide: \(order)")
        }

        let currentRecipes = items.map { $0.recipe }
        let targetRecipe = items[order - 1].recipe

        // Trouve des alternatives compatibles
        let allRecipes = try db.read { db in
            try Recipe.fetchAll(db)
        }

        let alternatives = findCompatibleAlternatives(
            currentRecipes: currentRecipes,
            targetRecipe: targetRecipe,
            allRecipes: allRecipes
        )

        guard !alternatives.isEmpty else {
            throw MenuGeneratorError.noAlternatives(
                "Aucune alternative compatible trouvée pour remplacer '\(targetRecipe.nom)'."
            )
        }

        return Array(alternatives.prefix(3))
    }

    /// Trouve des recettes alternatives qui préservent les contraintes
    private func findCompatibleAlternatives(
        currentRecipes: [Recipe],
        targetRecipe: Recipe,
        allRecipes: [Recipe]
    ) -> [Recipe] {
        let otherRecipes = currentRecipes.filter { $0.id != targetRecipe.id }
        let otherVegCount = otherRecipes.filter { $0.vegetarian }.count

        return allRecipes.filter { candidate in
            // Exclut les recettes déjà dans le menu
            guard !currentRecipes.contains(where: { $0.id == candidate.id }) else { return false }

            // Si la recette ciblée est végétarienne, le candidat doit l'être aussi
            // pour préserver le compte de 5 végés
            if targetRecipe.vegetarian && !candidate.vegetarian {
                return false
            }
            if !targetRecipe.vegetarian && candidate.vegetarian && otherVegCount >= 5 {
                return false
            }

            // Si c'est un repas fun, le candidat doit pouvoir le remplacer
            if targetRecipe.repasFun && !otherRecipes.contains(where: { $0.repasFun }) {
                guard candidate.repasFun else { return false }
            }

            return true
        }
        .sorted { recipe1, recipe2 in
            // Prioritise les favoris et les bonnes notes
            let score1 = (recipe1.favorite ? 1 : 0) * 10 + recipe1.noteUtilisateur
            let score2 = (recipe2.favorite ? 1 : 0) * 10 + recipe2.noteUtilisateur
            return score1 > score2
        }
    }
}

public enum MenuGeneratorError: Error, LocalizedError {
    case insufficientRecipes(String)
    case constraintViolations([ConstraintViolation])
    case databaseError(String)
    case invalidOrder(String)
    case noAlternatives(String)

    public var errorDescription: String? {
        switch self {
        case .insufficientRecipes(let msg):
            return msg
        case .constraintViolations(let violations):
            return "Contraintes non satisfaites :\n" + violations.map { "- \($0.message)" }.joined(separator: "\n")
        case .databaseError(let msg):
            return "Erreur base de données : \(msg)"
        case .invalidOrder(let msg):
            return msg
        case .noAlternatives(let msg):
            return msg
        }
    }
}

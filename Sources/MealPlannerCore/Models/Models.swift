import Foundation
import GRDB

/// Une ingrédient de base (ex: "Carotte", "Riz", "Poulet")
public struct Ingredient: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var nom: String
    public var uniteParDefaut: String // "g", "ml", "pièce", etc.
    public var categorie: String // "Légumes", "Protéines", "Céréales", etc.

    public init(id: Int64? = nil, nom: String, uniteParDefaut: String = "g", categorie: String = "Divers") {
        self.id = id
        self.nom = nom
        self.uniteParDefaut = uniteParDefaut
        self.categorie = categorie
    }

    public static let databaseTableName = "ingredients"
}

/// Quantité d'un ingrédient dans une recette
public struct RecipeIngredient: Codable, FetchableRecord, PersistableRecord {
    public var recipeId: Int64
    public var ingredientId: Int64
    public var quantite: Double
    public var unite: String

    public init(recipeId: Int64, ingredientId: Int64, quantite: Double, unite: String) {
        self.recipeId = recipeId
        self.ingredientId = ingredientId
        self.quantite = quantite
        self.unite = unite
    }

    public static let databaseTableName = "recipe_ingredients"
}

/// Une recette complète
public struct Recipe: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var nom: String
    public var categorie: String // "Plat", "Dessert", "Soupe", etc.
    public var urlSource: String?
    public var sourceImport: String? // "Excel", "URL", "Manuel", "IA"
    public var portions: Int // portions de base
    public var tempsPreparationActif: Int // minutes
    public var tempsCuisson: Int // minutes
    public var instructions: String?
    public var vegetarian: Bool // végétarien (œufs/lait OK, pas de viande/poisson)
    public var repasFun: Bool
    public var soupe: Bool
    public var soupeRepasComplet: Bool // la soupe constitue-t-elle un repas complet ?
    public var batchCooking: Bool
    public var lunchBox: Bool // adapté aux lunch boxes
    public var conservationJours: Int?
    public var saison: String? // "hiver", "printemps", "ete", "automne", "toute"
    public var noteUtilisateur: Int // 0-5
    public var favorite: Bool
    public var dateDernierePreparation: Date?
    public var equipements: String? // JSON array: ["Thermomix", "Four"]
    public var ingredientsJSON: String? // JSON des ingredients avec quantités
    public var nutritionalDataJSON: String? // JSON des infos nutritionnelles
    public var createdAt: Date
    public var updatedAt: Date

    public init(
        id: Int64? = nil,
        nom: String,
        categorie: String = "Plat",
        urlSource: String? = nil,
        sourceImport: String? = nil,
        portions: Int = 4,
        tempsPreparationActif: Int = 0,
        tempsCuisson: Int = 0,
        instructions: String? = nil,
        vegetarian: Bool = false,
        repasFun: Bool = false,
        soupe: Bool = false,
        soupeRepasComplet: Bool = false,
        batchCooking: Bool = false,
        lunchBox: Bool = false,
        conservationJours: Int? = nil,
        saison: String? = nil,
        noteUtilisateur: Int = 0,
        favorite: Bool = false,
        dateDernierePreparation: Date? = nil,
        equipements: String? = nil,
        ingredientsJSON: String? = nil,
        nutritionalDataJSON: String? = nil
    ) {
        self.id = id
        self.nom = nom
        self.categorie = categorie
        self.urlSource = urlSource
        self.sourceImport = sourceImport
        self.portions = portions
        self.tempsPreparationActif = tempsPreparationActif
        self.tempsCuisson = tempsCuisson
        self.instructions = instructions
        self.vegetarian = vegetarian
        self.repasFun = repasFun
        self.soupe = soupe
        self.soupeRepasComplet = soupeRepasComplet
        self.batchCooking = batchCooking
        self.lunchBox = lunchBox
        self.conservationJours = conservationJours
        self.saison = saison
        self.noteUtilisateur = noteUtilisateur
        self.favorite = favorite
        self.dateDernierePreparation = dateDernierePreparation
        self.equipements = equipements
        self.ingredientsJSON = ingredientsJSON
        self.nutritionalDataJSON = nutritionalDataJSON
        self.createdAt = Date()
        self.updatedAt = Date()
    }

    public static let databaseTableName = "recipes"

    public var tempsTotal: Int {
        tempsPreparationActif + tempsCuisson
    }
}

/// Un membre de la famille
public struct FamilyMember: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var prenom: String
    public var age: Int
    public var poids: Double? // kg, optionnel
    public var niveauActivite: String // "sedentaire", "modere", "intense"
    public var objectifProteinesJournalier: Int? // grammes
    public var objectifProteinesParRepas: Int? // grammes
    public var restrictions: String? // JSON array de restrictions
    public var taillePortion: String // "petite", "normale", "grande"

    public init(
        id: Int64? = nil,
        prenom: String,
        age: Int,
        poids: Double? = nil,
        niveauActivite: String = "modere",
        objectifProteinesJournalier: Int? = nil,
        objectifProteinesParRepas: Int? = nil,
        restrictions: String? = nil,
        taillePortion: String = "normale"
    ) {
        self.id = id
        self.prenom = prenom
        self.age = age
        self.poids = poids
        self.niveauActivite = niveauActivite
        self.objectifProteinesJournalier = objectifProteinesJournalier
        self.objectifProteinesParRepas = objectifProteinesParRepas
        self.restrictions = restrictions
        self.taillePortion = taillePortion
    }

    public static let databaseTableName = "family_members"
}

/// Une semaine de menu publique
public struct WeeklyMenu: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var dateDebut: Date // lundi de la semaine
    public var dateGeneration: Date
    public var valide: Bool
    public var notes: String?

    public init(id: Int64? = nil, dateDebut: Date, dateGeneration: Date = Date(), valide: Bool = false, notes: String? = nil) {
        self.id = id
        self.dateDebut = dateDebut
        self.dateGeneration = dateGeneration
        self.valide = valide
        self.notes = notes
    }

    public static let databaseTableName = "weekly_menus"
}

/// Un plat dans un menu hebdomadaire
public struct MenuItem: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var menuId: Int64
    public var recipeId: Int64
    public var ordre: Int // 1 à 10
    public var jourAffecte: Int? // 0=lundi ... 6=dimanche, nil si non affecté
    public var typeRepas: String? // "dejeuner" ou "diner", nil si non affecté
    public var portionsSupplementaires: Int // lunch boxes

    public init(
        id: Int64? = nil,
        menuId: Int64,
        recipeId: Int64,
        ordre: Int,
        jourAffecte: Int? = nil,
        typeRepas: String? = nil,
        portionsSupplementaires: Int = 0
    ) {
        self.id = id
        self.menuId = menuId
        self.recipeId = recipeId
        self.ordre = ordre
        self.jourAffecte = jourAffecte
        self.typeRepas = typeRepas
        self.portionsSupplementaires = portionsSupplementaires
    }

    public static let databaseTableName = "menu_items"
}

/// Stock alimentaire (placard, frigo, congélateur)
public struct PantryStock: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var ingredientId: Int64
    public var quantite: Double
    public var unite: String
    public var lieu: String // "placard", "frigo", "congelateur"
    public var dateExpiration: Date?

    public init(
        id: Int64? = nil,
        ingredientId: Int64,
        quantite: Double,
        unite: String,
        lieu: String = "placard",
        dateExpiration: Date? = nil
    ) {
        self.id = id
        self.ingredientId = ingredientId
        self.quantite = quantite
        self.unite = unite
        self.lieu = lieu
        self.dateExpiration = dateExpiration
    }

    public static let databaseTableName = "pantry_stock"
}

/// Équipement de cuisine
public struct Equipment: Codable, FetchableRecord, PersistableRecord, Identifiable {
    public var id: Int64?
    public var nom: String // "Thermomix", "Four", "Airfryer", "Plaques"
    public var quantite: Int // nombre d apparaten identiques

    public init(id: Int64? = nil, nom: String, quantite: Int = 1) {
        self.id = id
        self.nom = nom
        self.quantite = quantite
    }

    public static let databaseTableName = "equipment"
}

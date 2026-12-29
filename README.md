# Meal Planner — Application macOS de planification des repas

Application macOS native (Swift + SwiftUI + SQLite) pour planifier les repas familiaux, générer des menus équilibrés, optimiser le batch cooking et produire les listes de courses.

## Fonctionnalités (MVP)

- **Bibliothèque de recettes** : consultation, ajout manuel, édition
- **Import Excel** : import de noms de plats depuis un fichier `.xlsx` avec détection de doublons
- **Générateur de menus** : génération de 10 repas avec contraintes strictes :
  - Exactement 5 repas végétariens
  - Au moins 1 repas fun
  - Au moins 1 soupe complète en hiver (1er nov – 31 mars)
- **Persistance locale** : base SQLite, aucune dépendance cloud
- **Fonctionnement hors ligne** : aucune connexion réseau requise

## Architecture technique

| Composant | Technologie |
|-----------|-------------|
| UI | SwiftUI (macOS 13+) |
| Logique métier | Swift 5.9 |
| Base de données | SQLite via GRDB |
| Import Excel | ZIPFoundation + parsing XML |
| Extraction web | Kanna (HTML parsing) — module futur |

## Arborescence du projet

```
meal-planner/
├── Package.swift                          # Manifest Swift Package Manager
├── Sources/
│   ├── MealPlannerCore/                   # Logique métier (bibliothèque)
│   │   ├── Models/
│   │   │   └── Models.swift               # Recipe, Ingredient, FamilyMember, etc.
│   │   └── Services/
│   │       ├── DatabaseService.swift      # Gestion SQLite (GRDB)
│   │       ├── MenuGeneratorService.swift # Moteur de génération de menus
│   │       ├── ShoppingListService.swift  # Liste de courses consolidée
│   │       └── ExcelImportService.swift   # Import .xlsx
│   └── MealPlannerApp/                    # Application SwiftUI
│       └── AppView.swift                  # Vues et point d'entrée
├── Tests/
│   └── MealPlannerCoreTests/
│       └── MealPlannerCoreTests.swift     # Tests unitaires
└── README.md
```

## Compilation sur macOS

### Prérequis

- macOS 13 (Ventura) ou supérieur
- Xcode 15+ avec les Command Line Tools
- Swift 5.9+

### Option A : Compilation en ligne de commande

```bash
# Cloner le dépôt
git clone https://github.com/votre-username/meal-planner.git
cd meal-planner

# Builder l'application
swift build -c release

# Exécuter les tests
swift test

# Lancer l'application
swift run MealPlanner
```

### Option B : Projet Xcode (recommandé)

1. Ouvrez Xcode
2. **File > New > Project > macOS > App**
   - Product Name : `MealPlanner`
   - Interface : `SwiftUI`
   - Language : `Swift`
   - Storage : `None` (la persistance est gérée par SQLite/GRDB)
3. Dans le navigateur de projet, supprimez les fichiers générés par Xcode
4. **File > Add Files to "MealPlanner"...** et sélectionnez :
   - Le dossier `Sources/MealPlannerCore`
   - Le dossier `Sources/MealPlannerApp`
5. Ajoutez les packages dependencies :
   - **File > Add Package Dependencies...**
   - Ajoutez :
     - `https://github.com/AtelierScala/GRDB.swift.git`
     - `https://github.com/tid-kijyun/Kanna.git`
     - `https://github.com/zurschneider/ZIPFoundation.git`
6. Dans les settings de la cible, liez les packages à la cible `MealPlanner`
7. **Product > Build** (⌘B) puis **Product > Run** (⌘R)

### Créer un fichier .app installable

1. Dans Xcode : **Product > Archive**
2. Une fois l'archive terminée, cliquez **Distribute App**
3. Choisissez **Development** ou **Direct Distribution**
4. Suivez les étapes pour générer le fichier `.app` ou `.pkg`

> **Note** : Pour distribuer hors du Mac App Store, une signature et une notarisation Apple sont nécessaires. Pour un usage personnel, la compilation en local suffit.

## Base de données

La base SQLite est créée automatiquement au premier lancement dans :

```
~/Documents/mealplanner.sqlite
```

Tables créées :
- `recipes` — recettes avec tous leurs attributs
- `ingredients` — ingrédients de base
- `recipe_ingredients` — jointure recette/ingrédient
- `family_members` — profils familiaux
- `weekly_menus` — menus hebdomadaires
- `menu_items` — plats dans les menus
- `pantry_stock` — stocks alimentaires
- `equipment` — équipements de cuisine

## Règles métier implémentées

### Générateur de menus

1. **Règle végétarienne** : exactement 5 repas végétariens sur 10
2. **Repas fun** : au moins 1 repas plaisir par semaine
3. **Soupe hivernale** : entre le 1er nov et le 31 mars, au moins 1 soupe constituant un repas complet
4. **Temps quotidien** : avertissement si une recette dépasse 30 min de préparation active

### Import Excel

- Lecture des fichiers `.xlsx` (format OpenXML)
- Détection des en-têtes de colonnes
- Prévisualisation des données
- Sélection de la colonne contenant les noms de plats
- Détection des doublons (réimport sans duplication)

## Tests

Les tests unitaires couvrent :
- Détection des périodes hivernales
- Calculs de consolidation des courses
- Recalcul des portions (lunch boxes)
- Déduction des stocks

Pour lancer les tests :

```bash
swift test
```

## Roadmap (phases futures)

- [ ] Phase 3 : Gestion des stocks (placards, frigo, congélateur)
- [ ] Phase 3 : Profils nutritionnels familiaux
- [ ] Phase 3 : Lunch boxes et portions supplémentaires
- [ ] Phase 3 : Historique et préférences
- [ ] Phase 4 : Batch cooking intelligent (mutualisations, planning)
- [ ] Phase 4 : Import par URL (Cookidoo, Marmiton, etc.)
- [ ] Phase 5 : Intégration IA facultative (Mistral API)
- [ ] Phase 6 : Export PDF des listes de courses
- [ ] Phase 6 : Sauvegarde/restauration de la base

## Limitations connues (MVP)

- L'import Excel supporte les fichiers `.xlsx` simples (un onglet)
- L'extraction web par URL n'est pas encore implémentée
- Le batch cooking intelligent n'est pas encore implémenté
- Les vues Menus, Courses et Réglages sont des placeholders
- Les tests unitaires sont partiellement implémentés (nécessitent une base de test dédiée)

## Support

Pour toute question ou problème, ouvrez une issue sur GitHub.

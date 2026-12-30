import SwiftUI

@main
struct MealPlannerApp: App {
    init() {
        // Initialise la base de données au lancement
        try? DatabaseService.shared.setup()
    }

    var body: some Scene {
        WindowGroup {
            ContentView()
        }
        .windowResizability(.contentSize)
        .defaultSize(width: 1200, height: 800)
    }
}

struct ContentView: View {
    @State private var selectedTab = 0

    var body: some View {
        TabView(selection: $selectedTab) {
            HomeView()
                .tabItem {
                    Label("Accueil", systemImage: "house")
                }
                .tag(0)

            RecipesView()
                .tabItem {
                    Label("Recettes", systemImage: "book")
                }
                .tag(1)

            MenuView()
                .tabItem {
                    Label("Menus", systemImage: "calendar")
                }
                .tag(2)

            ShoppingView()
                .tabItem {
                    Label("Courses", systemImage: "cart")
                }
                .tag(3)

            SettingsView()
                .tabItem {
                    Label("Famille & Réglages", systemImage: "gearshape")
                }
                .tag(4)
        }
        .frame(minWidth: 1000, minHeight: 700)
    }
}

// MARK: - Accueil

struct HomeView: View {
    @State private var currentWeekRecipes: [Recipe] = []
    @State private var isGenerating = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 20) {
            Text("Meal Planner")
                .font(.largeTitle.bold())

            Text("Planifiez vos repas en quelques clics")
                .foregroundColor(.secondary)

            Divider()

            VStack(alignment: .leading, spacing: 10) {
                Text("Semaine en cours")
                    .font(.headline)
                Text("0 repas planifiés")
                    .foregroundColor(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding()
            .background(Color(.controlBackgroundColor), in: RoundedRectangle(cornerRadius: 8))

            Button(action: generateWeek) {
                Label("Générer ma semaine", systemImage: "sparkles")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .disabled(isGenerating)

            if isGenerating {
                ProgressView("Génération en cours...")
            }

            if let error = errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
                    .padding()
            }

            Spacer()

            HStack(spacing: 20) {
                QuickActionButton(title: "Courses", icon: "cart", action: {})
                QuickActionButton(title: "Batch Cooking", icon: "oven.kitchen", action: {})
                QuickActionButton(title: "Recettes", icon: "book", action: {})
            }
        }
        .padding(40)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func generateWeek() {
        isGenerating = true
        errorMessage = nil

        DispatchQueue.global().async {
            do {
                let generator = MenuGeneratorService()
                let result = try generator.generateWeeklyMenu()
                DispatchQueue.main.async {
                    isGenerating = false
                    currentWeekRecipes = result.items.map { $0.recipe }
                }
            } catch {
                DispatchQueue.main.async {
                    isGenerating = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

struct QuickActionButton: View {
    let title: String
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 8) {
                Image(systemName: icon)
                    .font(.title2)
                Text(title)
                    .font(.caption)
            }
            .frame(width: 100, height: 80)
        }
        .buttonStyle(.bordered)
    }
}

// MARK: - Recettes

struct RecipesView: View {
    @State private var recipes: [Recipe] = []
    @State private var searchText = ""
    @State private var showingImportCSV = false
    @State private var showingAddManual = false

    var filteredRecipes: [Recipe] {
        if searchText.isEmpty {
            return recipes
        }
        return recipes.filter { $0.nom.localizedCaseInsensitiveContains(searchText) }
    }

    var body: some View {
        VStack(spacing: 0) {
            // Barre d'outils
            HStack {
                TextField("Rechercher une recette...", text: $searchText)
                    .textFieldStyle(.roundedBorder)

                Button("Importer CSV") {
                    showingImportCSV = true
                }

                Button("Ajouter manuellement") {
                    showingAddManual = true
                }
                .buttonStyle(.borderedProminent)
            }
            .padding()

            Divider()

            // Liste des recettes
            List(filteredRecipes) { recipe in
                HStack {
                    VStack(alignment: .leading) {
                        Text(recipe.nom)
                            .font(.headline)
                        HStack {
                            if recipe.vegetarian {
                                Label("Végétarien", systemImage: "leaf")
                                    .font(.caption)
                                    .foregroundColor(.green)
                            }
                            if recipe.repasFun {
                                Label("Fun", systemImage: "party.popper")
                                    .font(.caption)
                                    .foregroundColor(.orange)
                            }
                            if recipe.soupe {
                                Label("Soupe", systemImage: "bowl")
                                    .font(.caption)
                                    .foregroundColor(.blue)
                            }
                        }
                    }
                    Spacer()
                    Text("\(recipe.tempsTotal) min")
                        .foregroundColor(.secondary)
                }
                .padding(.vertical, 4)
            }
        }
        .navigationTitle("Recettes")
        .onAppear {
            loadRecipes()
        }
        .sheet(isPresented: $showingImportCSV) {
            ImportCSVView()
        }
        .sheet(isPresented: $showingAddManual) {
            ManualRecipeView()
        }
    }

    private func loadRecipes() {
        do {
            recipes = try DatabaseService.shared.read { db in
                try Recipe.fetchAll(db)
            }
        } catch {
            print("Erreur chargement recettes: \(error)")
        }
    }
}

// MARK: - Import CSV

struct ImportCSVView: View {
    @Environment(\.dismiss) var dismiss
    @State private var selectedFileURL: URL?
    @State private var importResult: ImportResult?
    @State private var selectedColumn = 0
    @State private var isImporting = false
    @State private var errorMessage: String?

    var body: some View {
        VStack(spacing: 20) {
            Text("Importer depuis CSV")
                .font(.title.bold())

            if selectedFileURL == nil {
                Button("Sélectionner un fichier .csv") {
                    selectFile()
                }
                .buttonStyle(.borderedProminent)
            } else {
                Text("Fichier sélectionné : \(selectedFileURL!.lastPathComponent)")
                    .foregroundColor(.secondary)

                if let result = importResult {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("Aperçu (\(result.totalRows) lignes)")
                            .font(.headline)

                        Picker("Colonne des plats", selection: $selectedColumn) {
                            ForEach(result.headers.indices, id: \.self) { index in
                                Text(result.headers[index]).tag(index)
                            }
                        }
                        .pickerStyle(.menu)
                        .frame(maxWidth: 300)

                        List(Array(result.previewRows.prefix(5)).enumerated(), id: \.offset) { _, row in
                            Text(row.joined(separator: " | "))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .frame(height: 150)

                        Button("Importer") {
                            importData()
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(isImporting)
                    }
                }
            }

            if let error = errorMessage {
                Text(error)
                    .foregroundColor(.red)
                    .multilineTextAlignment(.center)
            }

            Button("Annuler") {
                dismiss()
            }
        }
        .padding(40)
        .frame(width: 600, height: 500)
    }

    private func selectFile() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.commaSeparatedText, .text]
        panel.allowsMultipleSelection = false
        panel.canChooseDirectories = false

        if panel.runModal() == .OK, let url = panel.url {
            selectedFileURL = url
            loadPreview()
        }
    }

    private func loadPreview() {
        guard let url = selectedFileURL else { return }

        do {
            let service = ImportService()
            importResult = try service.inspect(fileURL: url)
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func importData() {
        guard let url = selectedFileURL else { return }
        isImporting = true

        DispatchQueue.global().async {
            do {
                let service = ImportService()
                let dishNames = try service.importDishNames(
                    from: url,
                    columnIndex: selectedColumn
                )
                let result = try service.importIntoDatabase(dishNames: dishNames)

                DispatchQueue.main.async {
                    isImporting = false
                    let message = "Import terminé : \(result.imported) recettes importées, \(result.skipped) doublons ignorés."
                    errorMessage = message
                }
            } catch {
                DispatchQueue.main.async {
                    isImporting = false
                    errorMessage = error.localizedDescription
                }
            }
        }
    }
}

// MARK: - Ajout manuel de recette

struct ManualRecipeView: View {
    @Environment(\.dismiss) var dismiss
    @State private var nom = ""
    @State private var vegetarian = false
    @State private var repasFun = false
    @State private var soupe = false
    @State private var tempsPreparation = ""
    @State private var tempsCuisson = ""
    @State private var portions = "4"

    var body: some View {
        VStack(spacing: 20) {
            Text("Nouvelle recette")
                .font(.title.bold())

            Form {
                TextField("Nom du plat", text: $nom)
                TextField("Temps de préparation (min)", text: $tempsPreparation)
                    .keyboardType(.numberPad)
                TextField("Temps de cuisson (min)", text: $tempsCuisson)
                    .keyboardType(.numberPad)
                TextField("Portions", text: $portions)
                    .keyboardType(.numberPad)

                Toggle("Végétarien", isOn: $vegetarian)
                Toggle("Repas fun", isOn: $repasFun)
                Toggle("Soupe", isOn: $soupe)
            }

            HStack {
                Button("Annuler") { dismiss() }
                Button("Enregistrer") { saveRecipe() }
                    .buttonStyle(.borderedProminent)
                    .disabled(nom.isEmpty)
            }
        }
        .padding(40)
        .frame(width: 500, height: 500)
    }

    private func saveRecipe() {
        var recipe = Recipe(
            nom: nom,
            vegetarian: vegetarian,
            repasFun: repasFun,
            soupe: soupe,
            tempsPreparationActif: Int(tempsPreparation) ?? 0,
            tempsCuisson: Int(tempsCuisson) ?? 0,
            portions: Int(portions) ?? 4,
            sourceImport: "Manuel"
        )

        do {
            try DatabaseService.shared.write { db in
                try recipe.insert(db)
            }
            dismiss()
        } catch {
            print("Erreur sauvegarde: \(error)")
        }
    }
}

// MARK: - Menus

struct MenuView: View {
    var body: some View {
        VStack {
            Text("Menus hebdomadaires")
                .font(.title)
            Text("Fonctionnalité en développement")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Courses

struct ShoppingView: View {
    var body: some View {
        VStack {
            Text("Liste de courses")
                .font(.title)
            Text("Fonctionnalité en développement")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - Réglages

struct SettingsView: View {
    var body: some View {
        VStack {
            Text("Famille & Réglages")
                .font(.title)
            Text("Fonctionnalité en développement")
                .foregroundColor(.secondary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

#Preview {
    ContentView()
}

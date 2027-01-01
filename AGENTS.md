# Instructions pour les agents IA — SurfFile & `super_container_layout`

Ce dépôt est un monorepo Flutter comprenant l'application de bureau **SurfFile** et le package modulaire d'interface **super_container_layout** (moteur d'interfaces dynamiques et d'édition visuelle/IA inspiré de Flutter GenUI).

---

## 1. Documentation de référence à consulter en priorité

Avant toute modification, consultez les guides spécialisés du dépôt :
- [`packages/super_container_layout/ARCHITECTURE.md`](packages/super_container_layout/ARCHITECTURE.md) : Cartographie des couches, flux de données (`Appearance` ↔ `Registry`, `JsonListScope`, `EditorPageGraph`, `applyVibe`) et **index complet des 322 fichiers Dart** de `super_container_layout`.
- [`packages/super_container_layout/SCREEN_JSON_AI_GUIDE.md`](packages/super_container_layout/SCREEN_JSON_AI_GUIDE.md) : Spécification complète du format JSON plat GenUI (`components`, `styles`, `behaviors`, `pageCatalog`) utilisé pour la persistance et l'assistant IA intégré (Vibe Chat).
- [`packages/super_container_layout/REPOSITORY_JSON_AI_GUIDE.md`](packages/super_container_layout/REPOSITORY_JSON_AI_GUIDE.md) : Spécification IA de conception et génération des Repositories JSON (contrats de typage par composant, seed data homogènes, protocole Vibe `"repositories"` avec réécriture d'alias et API Dart `RepositoryImpl` / attributs calculés `@calculs`).
- [`packages/super_container_layout/BEHAVIOR_JSON_AI_GUIDE.md`](packages/super_container_layout/BEHAVIOR_JSON_AI_GUIDE.md) : Spécification IA exhaustive des comportements (`ComponentBehavior`), événements (`BehaviorEvent`), validateurs (`BehaviorValidator`), actions (`BehaviorAction`), transformations de collections (`CollectionViewTransform`) et scripts QuickJS.
- [`packages/super_container_layout/SCREEN_DESIGN_AI_GUIDE.md`](packages/super_container_layout/SCREEN_DESIGN_AI_GUIDE.md) : Design System moderne (tokens `theme:*`, typographie, grille 4/8px, ergonomie Desktop, hiérarchie d'actions et micro-interactions) injecté dans l'assistant Vibe IA.
- [`packages/super_container_layout/README.md`](packages/super_container_layout/README.md) : Documentation fonctionnelle et exemples d'utilisation des widgets, éditeurs et services de `super_container_layout`.
- [`README.md`](README.md) : Intégration de `super_container_layout` dans l'application hôte `SurfFile`.

---

## 2. Structure du dépôt

- **`lib/` (Application `surf_file`)** : Explorateur de fichiers de bureau Windows (vues liste/grille/colonnes/treemap, jauges de disque, aperçus texte/image/vidéo, intégration shell Windows) construit au-dessus de `super_container_layout`.
- **`packages/super_designer/lib/` (Package `super_designer`)** :
  - Application autonome d'édition visuelle et IA (`main.dart` / `SuperDesignerApp`) combinant le moteur `super_container_layout` et les extensions `super_container_extensions`.
- **`packages/super_container_extensions/lib/` (Package `super_container_extensions`)** :
  - Extensions de composants modulaires pour `super_container_layout` (enregistrées via `SuperComponentExtension` / `registry.registerAllExtensions()`).
  - Contient le composant graphique `SuperChart` (`SuperChartConfig`, `SuperChart`, `showSuperChartEditor`, `ChartAddForm`, `chartAddConfigurator`, `SuperChartExtension`).
- **`packages/super_container_layout/lib/` (Package `super_container_layout`)** :
  - `models/` : Modèles immuables de configuration (`ComponentConfig`, `SuperComponentExtension`, `SuperLayoutConfig`, `NativeComponentConfig`, `ScaffoldPageConfig`, `SuperValueConfig`, `SuperActionConfig`, `SuperListViewConfig`, `SuperTabConfig`, `SuperTableConfig`, `SuperTreeViewConfig`), `Registry`, `ComponentBehavior`, `JsonTextBinding`, `JsonSyntax`.
  - `theme/` : modèles purs (aucun widget ni I/O) — `Appearance`, `DefaultAppearance`, `ContainerStyle`, `ContainerFill`, `SurfaceStyleStates`, `DesignSystem`, `NeonStyle`, `StyleExtras`.
  - `widgets/appearance/` : portées réactives (`AppearanceScope`, `TypedAppearanceScope`) et UI de réglage de l'apparence.
  - `services/` : Persistance et codecs (`AppearanceStore`, `AppearanceCodec`, `DefaultAppearanceCodec`, `AppearanceTransfer`), routage et graphe de pages (`EditorPageRouter`, `EditorPageGraph`), repositories JSON (`JsonRepositoryStore`, `JsonRepositoryBinding`, `JsonListScope`), états automatiques (`SurfaceStateBinding`, `ContentHoverScope`).
  - `widgets/surfaces/` : Rendu visuel des conteneurs (`SuperContainer`, `StyledSurface`, `NeonSurface`, `InteractionEffectBox`, `SurfacePainters`) et chargement des images de fond (`ContainerFillImage`, `SurfaceNetworkImage`).
  - `widgets/components/` : Widgets d'exécution (`SuperLayout`, `SuperValue`, `SuperAction`, `SuperListView`, `SuperTab`, `SuperTable`, `SuperTreeView`, et composants Material natifs sous `native/`).
  - `widgets/editing/` : Mode édition visuelle (assistants d'ajout `addition/`, chat IA `ai/vibe_chat_dialog.dart`, éditeurs de composants `components/`, éditeurs de styles `styles/`, slots éditables `slots/`, overlay de sélection/redimensionnement `overlay/`, historique undo/redo `history/`).
  - `ai/` : Client REST Gemini `v1beta` avec cache explicite et streaming SSE (`gemini_rest_client.dart`, `call_gemini.dart`), questionnaires de clarification interactifs (`vibe_ask_user.dart`), analyseur incrémental de flux JSON (`vibe_stream_parser.dart`) et pièces jointes (`vibe_chat_attachment.dart`).

---

## 3. Conventions de code Dart / Flutter impératives

1. **En-tête Dartdoc + directive `library;`** :
   - Tout fichier `.dart` dans `packages/super_container_layout/lib/` commence par un commentaire de documentation `///` en français résumant le rôle architectural du fichier, suivi immédiatement de la directive `library;` (obligatoire en Dart 3 pour respecter la règle de lint `dangling_library_doc_comments`).
   - Toutes les classes, énumérations, mixins, extensions et fonctions publiques doivent posséder un commentaire `///` concis.
2. **Immuabilité et validation des modèles** :
   - Toutes les classes de configuration (`ComponentConfig`, `ContainerStyle`, etc.) sont `@immutable`, protègent leurs collections avec `List.unmodifiable` / `Map.unmodifiable`, et implémentent `copyWith`, `toJson`, `toCompactJson`, `fromJson`, `validate()`, `operator ==` et `hashCode`.
3. **Architecture GenUI plate par identifiant** :
   - Ne jamais imbriquer d'arbres de widgets Flutter arbitraires dans le JSON : toutes les configurations vivent à plat dans `Appearance.components[id]`, `Appearance.styles[id]` et `Appearance.behaviors[id]`.
   - Toute lecture/écriture réactive d'un composant passe par les contrôleurs `ValueNotifier` gérés par `Registry` et synchronisés avec `AppearanceScope` / `TypedAppearanceScope`.
4. **Liaisons JSON (`JsonTextBinding` & `JsonListScope`)** :
   - Les chemins contenant le joker `[?]` sont résolus via `JsonListScope.resolveSelected(binding, scope, store)`, ce qui permet à la fois l'itération par ligne (dans `SuperListView`, `SuperTable`, `SuperTreeView`, `SuperTab`) et la sélection Maître / Détail hors de la liste.

---

## 4. Commandes de validation

- **Analyse statique du package** :
  ```powershell
  cd packages/super_container_layout ; flutter analyze
  ```
- **Exécution d'un test ciblé du package** :
  ```powershell
  cd packages/super_container_layout ; flutter test test/<nom_du_test>.dart
  ```
- **Tests de `super_spec_forge`** (toujours via le script, jamais `flutter test` directement) :
  ```powershell
  cd packages/super_spec_forge ; .\tool\test.ps1 <nom_du_test>,<autre_test>
  ```
  - Pendant le développement, ne lancer que les tests liés à la modification (1 à 5 fichiers), par nom ou par préfixe (`-Zone ux,qa`). `-List` affiche la sélection sans rien lancer.
  - Lancer la suite complète (`.\tool\test.ps1 -All`) **une seule fois**, à la fin du travail, avant le commit.
  - Ne jamais découper la suite en shards ou en lots parallèles : chaque lot relance un compilateur de plus de 1 Go et sature la machine.
  - Le script attend la fin des autres tests Flutter (30 min au plus, `-WaitMinutes` pour changer). Le lancer en arrière-plan si l'outil limite la durée des commandes ; ne pas contourner l'attente.
- **Analyse statique de l'application complète** :
  ```powershell
  flutter analyze
  ```

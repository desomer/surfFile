part of '../build_tech_stack_profile.dart';

/// Profil prédéfini **Front Flutter — Clean Architecture + Riverpod**
/// orienté découpage feature-first, domaine Dart pur, couche Data/API typée,
/// gestion d'état Riverpod (`AsyncNotifier` / `@riverpod`), UI Material 3,
/// navigation GoRouter et services natifs/offline.
const BuildTechStackProfile _frontFlutterCleanRiverpodPreset =
    BuildTechStackProfile(
      id: BuildTechStackProfile.defaultFrontFlutterRiverpodId,
      code: 'flutter-clean-riverpod',
      name: 'Front Flutter — Clean + Riverpod',
      stackType: BuildTechStackType.frontMobile,
      description:
          'Application Flutter 3 / Dart 3 en Clean Architecture feature-first avec Riverpod '
          '(Notifier/AsyncNotifier), GoRouter, Dio + cache local/offline, Freezed/immutable, '
          'erreurs fonctionnelles typées et tests unitaires/widgets/golden.',
      technicalStack:
          '- Langage & SDK : Dart 3.x (sound null-safety, `sealed class`, pattern matching, records) · Flutter 3.x (Material 3)\n'
          '- Architecture : Clean Architecture feature-first (`lib/features/{{domain}}/{domain,data,presentation}/`) + `lib/core/` partagé\n'
          '- State Management & DI : Riverpod (`flutter_riverpod`, `riverpod_annotation` `@riverpod`, `AsyncNotifier` / `Notifier`, `ProviderScope`, overrides en test — aucun `BuildContext` dans les providers)\n'
          '- Modèles & Sérialisation : Immutabilité stricte (`@immutable` / `freezed` + `json_serializable`, `copyWith`, `==`, `hashCode`)\n'
          '- Erreurs fonctionnelles : `sealed class Failure` + `Result<T, Failure>` (ou `fpdart` `Either<Failure, T>`) — aucune exception brute propagée vers l’UI\n'
          '- Réseau & Persistance locale : `dio` (intercepteurs Auth, Refresh Token, `x-correlation-id`, `CancelToken`) · `flutter_secure_storage` (secrets/tokens) · `drift` ou `shared_preferences` (cache offline)\n'
          '- Navigation : `go_router` (routes typées, `ShellRoute` / `StatefulShellRoute`, guards auth réactifs à Riverpod, deep links)\n'
          '- Tests : `flutter_test` + `mocktail` + `ProviderContainer` (tests providers isolés) + Widget tests + Golden tests + `integration_test`',
      aiDocumentation:
          '## Documentation IA du projet Flutter (mise à jour incrémentale & consolidation)\n'
          'Ne pas réécrire les 6 fichiers de documentation à chaque micro-prompt : adapter la mise à jour au `kind` du prompt et appliquer la règle d’écriture cumulative ci-dessous.\n\n'
          '### Périmètre par `kind` :\n'
          '- Si `kind` est `boilerplate-*` ou `dev-tools-*` :\n'
          '  -> Initialiser ou mettre à jour `README.md`, `CLAUDE.md`, `AGENTS.md` et `docs/conventions.md` (sans inventer de règles métier dans `docs/architecture.md` ou `docs/business-rules.md`).\n'
          '- Si `kind` est un micro-prompt d’implémentation ou de test (`domain-*`, `model-*`, `value-object-*`, `front-*`, `usecase-*`) :\n'
          '  -> Ne mettre à jour `docs/architecture.md` ou `docs/business-rules.md` que de façon ciblée et incrémentale sur la feature `{{domain}}` lorsque de nouveaux concepts/règles sont ajoutés (jamais de réécriture globale ni d’obligation sur les prompts `*-unit-test`).\n'
          '- Si `kind` est `check-integration-*` (phase finale de consolidation) :\n'
          '  -> Parcourir l’ensemble du code généré sous `lib/`, puis produire/consolider la version finale, cohérente et exhaustive de `README.md`, `CLAUDE.md`, `AGENTS.md`, `docs/architecture.md`, `docs/conventions.md` et `docs/business-rules.md` (dédoublonnage et alignement sur le code réel).\n\n'
          '### Règle de documentation (mode d’écriture cumulatif) :\n'
          '- La documentation dans `docs/` doit être **cumulative et structurée par sections stables** (ne pas empiler de notes ou journaux à la fin).\n'
          '- Si une section existe déjà (ex. `### Entities`, `### Value Objects`, `### Providers Riverpod`, `### Routes`, `### Règles métier`), enrichir le tableau ou la liste existante sans créer de doublons.\n\n'
          '```text\n'
          '├── README.md\n'
          '├── CLAUDE.md\n'
          '├── AGENTS.md\n'
          '└── docs/\n'
          '    ├── architecture.md\n'
          '    ├── conventions.md\n'
          '    └── business-rules.md\n'
          '```\n'
          '- `README.md` : Vue d’ensemble de l’application Flutter, flavors (`dev`/`staging`/`prod`), prérequis SDK, commandes `build_runner`, `flutter analyze`, `flutter test` et lancement.\n'
          '- `CLAUDE.md` & `AGENTS.md` : Garde-fous pour les agents IA (domaine 100 % Dart pur sans import `flutter`/`dio`/`riverpod`, flux unidirectionnel `UI -> Riverpod Notifier -> UseCase -> Repository -> DataSource`, règles `ref.watch` / `ref.read` / `ref.listen`, commandes de validation).\n'
          '- `docs/architecture.md` : Cartographie par sections stables de la feature `{{domain}}` (Entities, Value Objects, Failures, Repositories, UseCases, DTOs/DataSources, Providers Riverpod, Routes GoRouter, Écrans & Widgets).\n'
          '- `docs/conventions.md` : Conventions Dart 3, Clean Architecture, Riverpod, Material 3 (tokens thème), accessibilité, gestion offline/erreurs et en-têtes Dartdoc `///` + `library;`.\n'
          '- `docs/business-rules.md` : Catalogue des règles métier côté client, invariants des Value Objects, validations de formulaires, états d’écran et transitions (enrichi par section stable, consolidé en phase finale).\n\n'
          '## Archivage automatique de ce prompt IA :\n'
          'Enchaîne sans attendre de validation humaine et déplace automatiquement ce fichier dans le sous-dossier `[dossier de ce fichier]/archive` dès que le build, les tests et la checklist de conformité sont à 100 % au vert.',
      domainImplementationFolderStructure:
          'lib/\n'
          '└── features/\n'
          '    └── {{domain}}/\n'
          '        └── domain/                      # 100 % Dart pur (zéro import Flutter/Riverpod/Dio)\n'
          '            ├── entities/                # Entités métier immuables (@immutable / Freezed)\n'
          '            ├── value_objects/           # Value Objects auto-validés (factory create -> Result)\n'
          '            ├── failures/                # Hiérarchie sealed class {{Domain}}Failure\n'
          '            ├── repositories/            # Contrats abstraits (abstract interface class)\n'
          '            └── usecases/                # UseCases à responsabilité unique (call())',
      domainUnitTestFolderStructure:
          'test/\n'
          '└── features/\n'
          '    └── {{domain}}/\n'
          '        └── domain/                      # Tests unitaires Dart pur (*_test.dart) sans WidgetTester',
      sectionFolderStructures: <String, String>{
        'frontData:implementation':
            'lib/\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── data/\n'
            '            ├── datasources/\n'
            '            │   ├── remote/              # Clients API REST/GraphQL (Dio + CancelToken)\n'
            '            │   └── local/               # Cache local (Drift / SharedPreferences / SecureStorage)\n'
            '            ├── dtos/                    # Modèles de transport JSON (fromJson / toJson)\n'
            '            ├── mappers/                 # Mappers purs DTO <-> Entity Domain\n'
            '            └── repositories/            # Implémentations concrètes des ports Domain Repository',
        'frontData:unitTest':
            'test/\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── data/                        # Tests DTOs, Mappers, DataSources & Repositories (*_test.dart)',
        'frontState:implementation':
            'lib/\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── presentation/\n'
            '            ├── state/                   # États immuables (sealed class / Freezed) si état composite\n'
            '            └── providers/               # Providers & AsyncNotifier/Notifier Riverpod + DI repositories',
        'frontState:unitTest':
            'test/\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── presentation/\n'
            '            └── providers/               # Tests ProviderContainer + overrides (*_test.dart)',
        'frontPresentation:implementation':
            'lib/\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── presentation/\n'
            '            ├── pages/                   # Écrans ConsumerWidget / ConsumerStatefulWidget\n'
            '            ├── widgets/                 # Sous-widgets atomiques const & composants feature\n'
            '            └── forms/                   # Contrôleurs et validations de formulaires UI',
        'frontPresentation:unitTest':
            'test/\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── presentation/\n'
            '            ├── pages/                   # Widget tests d’écrans (loading/error/empty/data) (*_test.dart)\n'
            '            └── widgets/                 # Widget tests & Golden tests de composants (*_test.dart)',
        'frontNavigation:implementation':
            'lib/\n'
            '├── core/\n'
            '│   └── router/\n'
            '│       ├── app_router.dart          # Provider Riverpod GoRouter + ShellRoute + redirect auth\n'
            '│       └── guards/                  # Guards de navigation réactifs à l’état auth/permissions\n'
            '└── features/\n'
            '    └── {{domain}}/\n'
            '        └── presentation/\n'
            '            └── routes/                  # Définition des routes typées de la feature {{domain}}',
        'frontNavigation:unitTest':
            'test/\n'
            '└── core/\n'
            '    └── router/                          # Tests redirections auth, deep links, params & 404 (*_test.dart)',
        'frontPlatform:implementation':
            'lib/\n'
            '└── core/\n'
            '    └── platform/\n'
            '        ├── connectivity/                # Port & service d’état réseau + bandeau/sync offline\n'
            '        ├── secure_storage/              # Stockage chiffré des tokens (flutter_secure_storage)\n'
            '        ├── permissions/                 # Abstraction permissions OS (caméra, notif, localisation…)\n'
            '        ├── notifications/               # Push & notifications locales derrière un port\n'
            '        └── lifecycle/                   # Gestion AppLifecycleListener (pause/resume/background)',
        'frontPlatform:unitTest':
            'test/\n'
            '└── core/\n'
            '    └── platform/                        # Tests unitaires avec fakes/mocks des plugins natifs (*_test.dart)',
      },
      boilerplateImplementationFolderStructure:
          'lib/\n'
          '├── main.dart                            # Point d’entrée (ProviderScope + observers + error handlers)\n'
          '├── app.dart                             # MaterialApp.router (Theme M3, l10n, GoRouter)\n'
          '└── core/\n'
          '    ├── config/                          # Flavors & Env (--dart-define : API_BASE_URL, ENV)\n'
          '    ├── errors/                          # Result<T, Failure> & Failures socle partagées\n'
          '    ├── network/                         # Configuration Dio + intercepteurs (Auth, Retry, Correlation-Id)\n'
          '    ├── theme/                           # Design System Material 3 (ColorScheme, TextTheme, Tokens)\n'
          '    ├── l10n/                            # Fichiers ARB & AppLocalizations\n'
          '    └── logging/                         # Logger structuré + AppProviderObserver',
      boilerplateUnitTestFolderStructure:
          'test/\n'
          '└── core/                                # Tests config flavors, intercepteurs Dio, Result & Observer (*_test.dart)',
      devToolsImplementationFolderStructure:
          '.\n'
          '├── pubspec.yaml                         # Dépendances Riverpod, GoRouter, Dio, Freezed, Mocktail\n'
          '├── analysis_options.yaml                # Lints stricts + custom_lint + riverpod_lint\n'
          '├── build.yaml                           # Configuration build_runner (freezed, riverpod_generator, json)\n'
          '├── l10n.yaml                            # Configuration génération i18n ARB\n'
          '└── .github/workflows/                   # Pipeline CI (format, analyze, test --coverage, build)',
      devToolsUnitTestFolderStructure:
          'test/\n'
          '└── architecture/                        # Tests statiques d’isolation Clean Architecture (*_test.dart)',
      checkIntegrationImplementationFolderStructure:
          'integration_test/\n'
          '└── {{domain}}_flow_test.dart          # Parcours E2E complet sur la feature {{domain}}\n'
          'test/\n'
          '└── features/\n'
          '    └── {{domain}}/\n'
          '        └── integration/                 # Tests de câblage Riverpod + parcours multi-écrans avec Fake API',
      checkIntegrationUnitTestFolderStructure:
          'test/\n'
          '└── features/\n'
          '    └── {{domain}}/\n'
          '        └── integration/                 # Suite complète format + analyze + unit + widget + integration',
      playgroundImplementationFolderStructure:
          'lib/\n'
          '└── playground/\n'
          '    └── {{domain}}_playground.dart       # Galerie locale / Widgetbook avec ProviderScope overrides & fixtures',
      playgroundUnitTestFolderStructure:
          'test/\n'
          '└── playground/                          # Smoke tests de montage des écrans/états du playground (*_test.dart)',
      domainImplementationExtension:
          '# MODE STRICT — COUCHE DOMAIN FLUTTER (CLEAN ARCHITECTURE)\n\n'
          '## 1) Isolation absolue (hard requirement)\n'
          '- Tous les fichiers de la couche Domain DOIVENT vivre sous `lib/features/{{domain}}/domain/`.\n'
          '- **INTERDICTION ABSOLUE** d’importer `package:flutter/*`, `flutter_riverpod`, `riverpod`, `dio`, `go_router`, `json_annotation` ou tout plugin plateforme dans `domain/` (seul `meta` / `freezed_annotation` pur Dart ou `fpdart` est autorisé).\n'
          '- Modèles 100 % **immuables** (`@immutable`, champs `final`, `const` constructors lorsque possible, `copyWith`, `==`, `hashCode`).\n\n'
          '## 2) Composants Domain attendus\n'
          '- `entities/` : Entités métier identifiées par leur ID, portant leurs méthodes métier pures et leurs invariants.\n'
          '- `value_objects/` : Value Objects auto-validés avec constructeur privé + factory `static Result<VO, Failure> create(...)` et égalité par valeur.\n'
          '- `failures/` : Hiérarchie `sealed class {{Domain}}Failure` exhaustive (ex. `ValidationFailure`, `NotFoundFailure`, `UnauthorizedFailure`, `NetworkFailure`, `CacheFailure`, `UnexpectedFailure`) avec code stable et message lisible.\n'
          '- `repositories/` : Contrats `abstract interface class` retournant `Future<Result<T, Failure>>` ou `Stream<Result<T, Failure>>`.\n'
          '- `usecases/` : Classes à responsabilité unique exposant `Future<Result<Out, Failure>> call(Params params)` (pas de logique UI, pas de référence Riverpod).\n\n'
          '## 3) Politique d’exécution (mode autonome / chaîne) & En-têtes Dartdoc IA\n'
          '- Enchaîner directement sans attendre de validation humaine intermédiaire : plan + liste exacte des fichiers → implémentation → `flutter analyze` & `flutter test` → checklist de conformité → archivage automatique si 100 % vert.\n'
          '- Chaque fichier `.dart` commence par un bloc Dartdoc `///` en français résumant couche, rôle, invariants et frontières, suivi immédiatement de `library;`.',
      domainUnitTestExtension:
          '# TESTS UNITAIRES — COUCHE DOMAIN FLUTTER (`*_test.dart`)\n\n'
          '- Tests 100 % Dart pur dans `test/features/{{domain}}/domain/` (aucun `WidgetTester`, exécution instantanée via `flutter test`).\n'
          '- Approche Arrange / Act / Assert, mocks des interfaces `Repository` via `mocktail` (`class _Mock... extends Mock implements ...`).\n'
          '- Couverture obligatoire :\n'
          '  - Chaque Entity & Value Object : création valide (`isOk`), égalité structurelle, normalisation et chaque cas invalide (`isErr` avec vérification précise du sous-type de `Failure` et du message).\n'
          '  - Chaque UseCase : cas nominal, propagation exacte des `Failure` du repository, cas limites et vérification des appels (`verify(...)`).\n'
          '- Exécuter `flutter analyze` et `flutter test test/features/{{domain}}/domain/` et fournir le bilan exact (pass/fail).\n'
          '- Commentaires Dartdoc `///` en français + `library;` en tête de chaque fichier de test.',
      sectionExtensions: <String, String>{
        'frontData:implementation':
            '# MODE STRICT — COUCHE DATA & API (Clean Architecture Flutter)\n\n'
            '## 1) Séparation stricte DTO vs Entity\n'
            '- Les DTOs (`data/dtos/`) représentent le contrat JSON exact du BFF/API (`fromJson`/`toJson`) ; ils ne doivent **JAMAIS** fuiter dans `domain/` ni dans `presentation/`.\n'
            '- Les Mappers (`data/mappers/`) assurent la conversion pure et testable `DTO -> Entity` et `Entity -> DTO` (incluant la reconstitution/validation des Value Objects).\n\n'
            '## 2) DataSources & Repositories\n'
            '- `RemoteDataSource` : utilise `Dio` injecté, supporte `CancelToken`, valide les réponses JSON null-safe et lève des exceptions techniques typées (`RemoteDataSourceException`).\n'
            '- `LocalDataSource` : gère le cache local (Drift / SharedPreferences) avec horodatage TTL ; les tokens/secrets passent exclusivement par `SecureTokenStorage`.\n'
            '- `RepositoryImpl` : implémente l’interface `domain/repositories/`, orchestre `RemoteDataSource` + `LocalDataSource` (cache-first / network-first / stale-while-revalidate selon la spec) et capture **100 %** des `DioException`, `FormatException` et erreurs cache pour les convertir en `Failure` typées du Domain.\n\n'
            '## 3) Qualité & En-têtes Dartdoc\n'
            '- Aucun `try/catch` silencieux ; journaliser les erreurs techniques inattendues sans exposer de secrets.\n'
            '- En-tête Dartdoc `///` en français + `library;` obligatoire sur chaque fichier.',
        'frontData:unitTest':
            '# TESTS UNITAIRES — COUCHE DATA & API (`*_test.dart`)\n\n'
            '- Utiliser `mocktail` sur `Dio` / `RemoteDataSource` / `LocalDataSource` : zéro appel réseau réel.\n'
            '- Scénarios obligatoires :\n'
            '  1. DTOs : `fromJson` / `toJson` aller-retour, champs optionnels/absents, payload malformé.\n'
            '  2. Mappers : fidélité bidirectionnelle `DTO <-> Entity`.\n'
            '  3. `RepositoryImpl` : succès remote + mise en cache locale, fallback cache offline si réseau indisponible, traduction exhaustive des `DioException` (`connectionTimeout`, `receiveTimeout`, `badResponse` 401/403/404/422/500, `cancel`) en `Failure` attendue.\n'
            '- Exécuter `flutter test test/features/{{domain}}/data/` et rapporter le résultat.',
        'frontState:implementation':
            '# MODE STRICT — STATE MANAGEMENT & PROVIDERS RIVERPOD\n\n'
            '## 1) Règles Riverpod impératives\n'
            '- Privilégier `AsyncNotifier` / `Notifier` (ou `@riverpod` avec `riverpod_generator`) exposant un état immuable (`AsyncValue<T>` ou `sealed class` dédiée).\n'
            '- **INTERDICTION** de stocker ou passer un `BuildContext` dans un Provider ou un Notifier.\n'
            '- **INTERDICTION** d’appeler directement `Dio` ou un `DataSource` depuis un Notifier : toujours passer par un UseCase ou un Repository du Domain injecté via un Provider dédiée (facilement overridable en test).\n'
            '- Annulation propre : créer un `CancelToken` lié à `ref.onDispose(cancelToken.cancel)` pour annuler toute requête HTTP si l’écran est quitté.\n'
            '- Utiliser `autoDispose` par défaut pour les écrans/features (et `keepAlive` uniquement pour l’état global persistant comme la session auth).\n'
            '- Mutations : gérer explicitement l’état de soumission, l’invalidation ciblée (`ref.invalidate(...)`) ou la mise à jour optimiste avec rollback garanti en cas de `Failure`.\n\n'
            '## 2) Ergonomie & En-têtes Dartdoc\n'
            '- Fournir des providers dérivés fins (`.select(...)` ou providers calculés) pour minimiser les reconstructions UI.\n'
            '- En-tête Dartdoc `///` en français + `library;` obligatoire sur chaque fichier.',
        'frontState:unitTest':
            '# TESTS UNITAIRES — PROVIDERS & NOTIFIERS RIVERPOD (`*_test.dart`)\n\n'
            '- Tester chaque Provider / Notifier avec `ProviderContainer(overrides: [...])` et `addTearDown(container.dispose)` (sans monter d’arbre de widgets inutile).\n'
            '- Écouter les transitions avec `container.listen(myProvider, listener.call, fireImmediately: true)`.\n'
            '- Scénarios obligatoires :\n'
            '  1. Chargement initial : `AsyncLoading` → `AsyncData(expected)`.\n'
            '  2. Erreur Domain/API : `AsyncLoading` → `AsyncError(expectedFailure, ...)`.\n'
            '  3. Actions/Mutations : mise à jour de l’état, invalidation des providers dépendants, rollback en cas d’échec.\n'
            '  4. Disposition (`container.dispose()`) : vérification de l’annulation (`CancelToken.isCancelled == true`) et absence de fuite.\n'
            '- Exécuter `flutter test test/features/{{domain}}/presentation/providers/`.',
        'frontPresentation:implementation':
            '# MODE STRICT — UI, ÉCRANS & WIDGETS FLUTTER (Material 3 + Riverpod)\n\n'
            '## 1) Bonnes pratiques Riverpod dans l’UI\n'
            '- Utiliser `ConsumerWidget` / `ConsumerStatefulWidget` (ou `Consumer` localisé pour limiter la portée des rebuilds).\n'
            '- `ref.watch(...)` **UNIQUEMENT** dans `build()` (privilégier `.select(...)` sur les états composites).\n'
            '- `ref.read(...)` **UNIQUEMENT** dans les callbacks utilisateur (`onPressed`, `onSubmitted`).\n'
            '- `ref.listen(...)` pour tous les effets de bord ponctuels (SnackBar, Dialog, Navigation) — jamais de `showDialog`/`Navigator` directement dans `build()`.\n\n'
            '## 2) Design System, États & Accessibilité\n'
            '- Gérer systématiquement les **4 états** : `loading` (skeleton/indicateur cohérent), `error` (message utilisateur traduit + bouton « Réessayer »), `empty` (illustration + CTA clair), `data`.\n'
            '- Material 3 strict : utiliser `Theme.of(context).colorScheme` et `Theme.of(context).textTheme` — **aucune couleur hexadécimale ni taille arbitraire hardcodée**.\n'
            '- Découper les écrans en sous-widgets `const` réutilisables (pas de méthodes `_buildHugeSection` monolithiques de 300 lignes).\n'
            '- Accessibilité : `Semantics`, `Tooltip`, zones tactiles >= 48x48 dp, support `MediaQuery.textScalerOf(context)` et responsive (`LayoutBuilder`).\n'
            '- Textes externalisés via `AppLocalizations` (l10n) et `ValueKey` stables sur les contrôles critiques pour les tests.\n'
            '- En-tête Dartdoc `///` en français + `library;` obligatoire sur chaque fichier.',
        'frontPresentation:unitTest':
            '# WIDGET TESTS — UI & ÉCRANS FLUTTER (`*_test.dart`)\n\n'
            '- Monter chaque écran/widget dans `ProviderScope(overrides: [...], child: MaterialApp(...))` avec des fakes/mocks des providers.\n'
            '- Couverture obligatoire :\n'
            '  1. Rendu des 4 états : `loading`, `empty`, `error` (vérifier le clic sur « Réessayer »), `data`.\n'
            '  2. Interactions : saisie formulaire, validation des erreurs de champs, soumission et affichage SnackBar/feedback.\n'
            '  3. Absence d’overflow (`RenderFlex overflow`) en formats mobile étroit (`360x740`) et tablette.\n'
            '  4. Labels sémantiques / accessibilité et Golden tests optionnels sur les composants Design System.\n'
            '- Exécuter `flutter test test/features/{{domain}}/presentation/`.',
        'frontNavigation:implementation':
            '# MODE STRICT — NAVIGATION & ROUTING (GoRouter + Riverpod)\n\n'
            '- Exposer le `GoRouter` via un provider Riverpod (`appRouterProvider`) réagissant aux changements d’état d’authentification sans recréer le routeur à chaque rebuild.\n'
            '- Déclarer des routes typées (constantes nommées ou `TypedGoRoute` avec `go_router_builder`) et éviter les chaînes magiques dispersées dans les widgets.\n'
            '- Utiliser `StatefulShellRoute.indexedStack` pour préserver l’état des onglets de navigation principale (`NavigationBar` / `NavigationRail`).\n'
            '- Implémenter les guards (`redirect`) : utilisateur non authentifié redirigé vers `/login?from=<encodedPath>`, utilisateur authentifié redirigé hors `/login`, contrôle des rôles/permissions.\n'
            '- Gérer les deep links, les paramètres de chemin/requête typés et une `errorBuilder` (page 404 propre avec retour accueil).\n'
            '- En-tête Dartdoc `///` en français + `library;` obligatoire.',
        'frontNavigation:unitTest':
            '# TESTS UNITAIRES & WIDGET — NAVIGATION GOROUTER (`*_test.dart`)\n\n'
            '- Tester avec `ProviderScope(overrides: [authStateProvider...])` :\n'
            '  1. Utilisateur non authentifié accédant à une route protégée → redirigé vers `/login` avec paramètre `from`.\n'
            '  2. Utilisateur authentifié → accès direct à la route cible de la feature `{{domain}}`.\n'
            '  3. Extraction et validation des paramètres d’URL / query params / deep link.\n'
            '  4. Route inconnue → rendu de la page 404 dédiée.',
        'frontPlatform:implementation':
            '# MODE STRICT — SERVICES NATIFS & OFFLINE-FIRST\n\n'
            '- Encapsuler chaque capacité native derrière une interface abstraite pure (`abstract interface class`) et son provider Riverpod :\n'
            '  - `SecureTokenStorage` (`flutter_secure_storage`) : stockage chiffré des tokens/clés (interdiction absolue d’utiliser `SharedPreferences` pour des secrets).\n'
            '  - `ConnectivityService` : exposition d’un `Stream<NetworkStatus>` réactif + bannière hors-ligne discrète.\n'
            '  - `PermissionService` : distinction claire `granted` / `denied` / `permanentlyDenied` (avec ouverture réglages OS).\n'
            '  - `AppLifecycleObserver` : gestion propre de `paused`/`resumed` (rafraîchissement session, pause timers).\n'
            '- Pour les actions hors-ligne : file locale persistée avec idempotency key et reprise automatique au retour réseau.\n'
            '- En-tête Dartdoc `///` en français + `library;` obligatoire.',
        'frontPlatform:unitTest':
            '# TESTS UNITAIRES — SERVICES NATIFS & OFFLINE (`*_test.dart`)\n\n'
            '- Tester chaque service avec des mocks/fakes des plugins natifs (sans dépendance au canal plateforme réel).\n'
            '- Scénarios obligatoires : transitions online ↔ offline, lecture/écriture/suppression token sécurisé, gestion erreur keychain/keystore, permissions accordées/refusées/bloquées définitivement, reprise file offline au retour réseau.',
      },
      boilerplateImplementationExtension:
          '# BOILERPLATE FLUTTER — Clean + Riverpod\n'
          '- `main.dart` minimal : `WidgetsFlutterBinding.ensureInitialized()`, capture des erreurs globales (`FlutterError.onError`, `PlatformDispatcher.instance.onError`), lancement dans `ProviderScope(observers: [AppProviderObserver()])`.\n'
          '- Configuration multi-flavors (`dev`, `staging`, `prod`) via `String.fromEnvironment(...)` validée au démarrage (`AppConfig`).\n'
          '- Client `Dio` centralisé via `dioProvider` : `baseUrl`, `connectTimeout`, `receiveTimeout`, intercepteurs `AuthInterceptor` (injection Bearer + refresh token sérialisé sur 401), `CorrelationIdInterceptor` et `LoggingInterceptor` (masquant `Authorization`).\n'
          '- `AppTheme` Material 3 clair/sombre (`ColorScheme.fromSeed` + tokens d’espacement/rayons/typographie) et configuration `l10n` ARB (`fr`, `en`).\n'
          '- En-tête Dartdoc `///` en français + `library;` obligatoire sur chaque fichier.',
      boilerplateUnitTestExtension:
          '- Tester `AppConfig` (valeurs par défaut & validation URL), `Result<T, Failure>` helpers, `AuthInterceptor` (ajout header Bearer, refresh sur 401, non-boucle infinie), `CorrelationIdInterceptor` et `AppProviderObserver`.',
      devToolsImplementationExtension:
          '- `analysis_options.yaml` strict : `flutter_lints` (ou `very_good_analysis`) + plugins `custom_lint` et `riverpod_lint`, options `strict-casts: true`, `strict-inference: true`, `strict-raw-types: true`.\n'
          '- `build.yaml` configuré pour `freezed`, `json_serializable`, `riverpod_generator`, `go_router_builder`.\n'
          '- Commandes standards documentées : `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `dart run build_runner build --delete-conflicting-outputs`, `flutter test --coverage`.\n'
          '- Pipeline CI `.github/workflows/ci.yml` vérifiant format, analyze, tests et build.',
      devToolsUnitTestExtension:
          '- Créer `test/architecture/clean_architecture_boundaries_test.dart` analysant les imports des fichiers `lib/` pour garantir automatiquement :\n'
          '  - `domain/` n’importe JAMAIS `package:flutter/`, `riverpod`, `dio`, `go_router` ni `data/` ou `presentation/`.\n'
          '  - `presentation/` n’importe JAMAIS `data/datasources/` ni `data/dtos/`.\n'
          '  - Chaque fichier dans `lib/` commence par un bloc Dartdoc `///` suivi de `library;`.',
      checkIntegrationImplementationExtension:
          '# CHECK INTEGRATION — FLUTTER CLEAN + RIVERPOD\n'
          '- Vérifier le câblage complet du graphe Riverpod (sonde de résolution des providers critiques de `{{domain}}` sans dépendance circulaire).\n'
          '- Écrire un test d’intégration (`test/features/{{domain}}/integration/` et/ou `integration_test/{{domain}}_flow_test.dart`) simulant un parcours utilisateur multi-écrans de bout en bout avec un Fake HTTP adapter (`Dio`) : navigation GoRouter → chargement Riverpod → action utilisateur → mise à jour état + retour UI.\n'
          '- Vérifier `flutter analyze` à zéro warning/error.\n'
          '- Consolidation globale de la documentation et audit qualité : parcourir l’ensemble du code généré sous `lib/` et produire/consolider la version finale, dédoublonnée et exhaustive de `README.md`, `CLAUDE.md`, `AGENTS.md`, `docs/architecture.md`, `docs/conventions.md` et `docs/business-rules.md`.',
      checkIntegrationUnitTestExtension:
          '- Exécuter la chaîne complète de validation : `dart format --output=none --set-exit-if-changed .`, `flutter analyze`, `flutter test` (domain, data, providers, widgets, architecture, intégration) et corriger tout problème de câblage ou de régression.',
      playgroundImplementationExtension:
          '- Créer un bac à sable local `lib/playground/{{domain}}_playground.dart` (ou catalogue Widgetbook) permettant d’afficher isolément les écrans et composants clés de `{{domain}}` via `ProviderScope(overrides: [...])` avec sélecteur de scénarios (`nominal`, `loading`, `empty`, `error`, `offline`), bascule thème clair/sombre et tailles d’écran mobile/tablette.',
      playgroundUnitTestExtension:
          '- Écrire des smoke tests vérifiant que chaque scénario du playground (`nominal`, `loading`, `empty`, `error`) se monte sans exception ni overflow.',
    );

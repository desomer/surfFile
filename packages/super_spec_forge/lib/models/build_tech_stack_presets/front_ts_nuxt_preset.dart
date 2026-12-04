part of '../build_tech_stack_profile.dart';

/// Profil prédéfini **Front Web — TypeScript / Nuxt** (Nuxt 3/4, Vue 3
/// `<script setup lang="ts">`, Clean Architecture feature-first, Pinia, Zod,
/// Neverthrow, SSR-safe `$fetch` / `useAsyncData`, Vitest & Playwright).
const BuildTechStackProfile _frontTsNuxtPreset = BuildTechStackProfile(
  id: BuildTechStackProfile.defaultFrontTsNuxtId,
  code: 'front-ts-nuxt',
  name: 'Front Web — TypeScript / Nuxt',
  stackType: BuildTechStackType.frontWeb,
  description:
      'Application Front Web TypeScript 5 / Nuxt 3/4 (Vue 3 Composition API) en Clean Architecture '
      'feature-first avec Pinia, validation Zod, Neverthrow, SSR/SEO, Tailwind/Nuxt UI, Vitest et Playwright.',
  technicalStack:
      '- Langage : TypeScript 5 (`strict: true`, `noUncheckedIndexedAccess: true`, `nuxt typecheck` obligatoire)\n'
      '- Framework Front : Nuxt 3/4 · Vue 3 (`<script setup lang="ts">`, Composition API uniquement, SSR/hydratation sûre)\n'
      '- Architecture : Clean Architecture feature-first (`app/features/{{domain}}/{domain,data,state,presentation}/`) + couches Nuxt (`app/pages/`, `app/layouts/`, `app/middleware/`, `app/plugins/`)\n'
      '- State Management : Pinia (setup stores typés, SSR-safe, aucun état mutable global hors Pinia/`useState`)\n'
      '- Validation & Erreurs : Zod (DTOs API/BFF, formulaires, query params, `runtimeConfig`) · Neverthrow (`Result<T, DomainError>`) côté `domain/` et `data/`\n'
      '- Réseau & Données : `\$fetch` / `useAsyncData` / `useFetch` encapsulés derrière des DataSources & Repositories (zéro appel `\$fetch` brut dans les composants UI)\n'
      '- UI & Accessibilité : Composants atomiques typés (`defineProps<...>`, `defineEmits<...>`), Tailwind CSS / Nuxt UI (tokens Design System), WCAG 2.1 AA / ARIA, `@nuxtjs/i18n`\n'
      '- Tests : Vitest (`*.spec.ts`) + `@nuxt/test-utils` + `@vue/test-utils` + MSW (mocks HTTP) + Playwright (E2E)',
  aiDocumentation:
      '## Documentation IA du projet Nuxt (mise à jour incrémentale & consolidation)\n'
      'Ne pas réécrire les 6 fichiers de documentation à chaque micro-prompt : adapter la mise à jour au `kind` du prompt et appliquer la règle d’écriture cumulative ci-dessous.\n\n'
      '### Périmètre par `kind` :\n'
      '- Si `kind` est `boilerplate-*` ou `dev-tools-*` :\n'
      '  -> Initialiser ou mettre à jour `README.md`, `CLAUDE.md`, `AGENTS.md` et `docs/conventions.md` (sans inventer de règles métier dans `docs/architecture.md` ou `docs/business-rules.md`).\n'
      '- Si `kind` est un micro-prompt d’implémentation ou de test (`domain-*`, `model-*`, `value-object-*`, `front-*`, `usecase-*`) :\n'
      '  -> Ne mettre à jour `docs/architecture.md` ou `docs/business-rules.md` que de façon ciblée et incrémentale sur la feature `{{domain}}` lorsque de nouveaux concepts/règles sont ajoutés (jamais de réécriture globale ni d’obligation sur les prompts `*-unit-test`).\n'
      '- Si `kind` est `check-integration-*` (phase finale de consolidation) :\n'
      '  -> Parcourir l’ensemble du code généré sous `app/`, puis produire/consolider la version finale, cohérente et exhaustive de `README.md`, `CLAUDE.md`, `AGENTS.md`, `docs/architecture.md`, `docs/conventions.md` et `docs/business-rules.md` (dédoublonnage et alignement sur le code réel).\n\n'
      '### Règle de documentation (mode d’écriture cumulatif) :\n'
      '- La documentation dans `docs/` doit être **cumulative et structurée par sections stables** (ne pas empiler de notes ou journaux à la fin).\n'
      '- Si une section existe déjà (ex. `### Entities`, `### Value Objects`, `### Stores Pinia`, `### Routes`, `### Règles métier`), enrichir le tableau ou la liste existante sans créer de doublons.\n\n'
      '```text\n'
      '├── README.md\n'
      '├── CLAUDE.md\n'
      '├── AGENTS.md\n'
      '└── docs/\n'
      '    ├── architecture.md\n'
      '    ├── conventions.md\n'
      '    └── business-rules.md\n'
      '```\n'
      '- `README.md` : Vue d’ensemble de l’application Nuxt, variables `NUXT_PUBLIC_*`, commandes (`dev`, `typecheck`, `lint`, `test`, `test:e2e`, `build`, `preview`).\n'
      '- `CLAUDE.md` & `AGENTS.md` : Garde-fous pour les agents IA (isolation stricte de `domain/` en TypeScript pur sans import Vue/Nuxt/Pinia, zéro `\$fetch` direct dans les composants `.vue`, règles SSR-safe sans fuite d’état entre requêtes, commandes de validation).\n'
      '- `docs/architecture.md` : Cartographie par sections stables de la feature `{{domain}}` (Entities, Value Objects, Repositories, UseCases, DTOs/DataSources, Stores Pinia, Composables, Pages, Middlewares et Routes).\n'
      '- `docs/conventions.md` : Conventions Vue 3 `<script setup lang="ts">`, Pinia, Zod, Neverthrow, SSR/hydratation, accessibilité WCAG et en-têtes JSDoc IA en français.\n'
      '- `docs/business-rules.md` : Catalogue des règles métier côté client, invariants Value Objects, validations de formulaires, guards d’accès et états d’écran (enrichi par section stable, consolidé en phase finale).\n\n'
      '## Archivage automatique de ce prompt IA :\n'
      'Enchaîne sans attendre de validation humaine et déplace automatiquement ce fichier dans le sous-dossier `[dossier de ce fichier]/archive` dès que le build, les tests et la checklist de conformité sont à 100 % au vert.',
  domainImplementationFolderStructure:
      'app/\n'
      '└── features/\n'
      '    └── {{domain}}/\n'
      '        └── domain/                      # 100 % TypeScript pur (zéro import Vue/Nuxt/Pinia)\n'
      '            ├── entities/                # Entités métier immuables (readonly + create/reconstitute)\n'
      '            ├── value-objects/           # Value Objects auto-validés (Neverthrow Result)\n'
      '            ├── errors/                  # Erreurs typées du domaine front\n'
      '            ├── repositories/            # Ports abstraits (interfaces TypeScript pures)\n'
      '            └── use-cases/               # Cas d’usage purs orchestrant repositories & règles',
  domainUnitTestFolderStructure:
      'test/\n'
      '└── features/\n'
      '    └── {{domain}}/\n'
      '        └── domain/                      # Tests unitaires Vitest purs (*.spec.ts) sans DOM ni Nuxt',
  sectionFolderStructures: <String, String>{
    'frontData:implementation':
        'app/\n'
        '└── features/\n'
        '    └── {{domain}}/\n'
        '        └── data/\n'
        '            ├── datasources/             # Clients HTTP (\$fetch) vers le BFF/API + AbortSignal\n'
        '            ├── dtos/                    # Schémas Zod DTO-in / DTO-out strictement séparés du Domain\n'
        '            ├── mappers/                 # Mappers purs DTO <-> Entity Domain\n'
        '            └── repositories/            # Implémentations concrètes des ports Domain Repository',
    'frontData:unitTest':
        'test/\n'
        '└── features/\n'
        '    └── {{domain}}/\n'
        '        └── data/                        # Tests DTOs Zod, Mappers & Repositories avec MSW (*.spec.ts)',
    'frontState:implementation':
        'app/\n'
        '└── features/\n'
        '    └── {{domain}}/\n'
        '        └── state/\n'
        '            ├── stores/                  # Setup stores Pinia typés (SSR-safe)\n'
        '            └── composables/             # Composables métier (use{{Domain}}*, useAsyncData, mutations)',
    'frontState:unitTest':
        'test/\n'
        '└── features/\n'
        '    └── {{domain}}/\n'
        '        └── state/                       # Tests unitaires Pinia (createPinia) & composables (*.spec.ts)',
    'frontPresentation:implementation':
        'app/\n'
        '└── features/\n'
        '    └── {{domain}}/\n'
        '        └── presentation/\n'
        '            ├── components/              # Composants SFC Vue 3 réutilisables (<script setup lang="ts">)\n'
        '            ├── forms/                   # Formulaires typés + schémas de validation Zod\n'
        '            └── views/                   # Vues/containers d’écran assemblés par app/pages/',
    'frontPresentation:unitTest':
        'test/\n'
        '└── features/\n'
        '    └── {{domain}}/\n'
        '        └── presentation/                # Tests composants (@vue/test-utils / @nuxt/test-utils) (*.spec.ts)',
    'frontNavigation:implementation':
        'app/\n'
        '├── pages/\n'
        '│   └── {{domain}}/                      # Routes file-based Nuxt minces (definePageMeta + useSeoMeta)\n'
        '├── layouts/                             # Layouts partagés (default.vue, auth.vue, dashboard.vue)\n'
        '├── middleware/                          # Guards nommés auth / RBAC / feature flags (*.ts)\n'
        '└── error.vue                            # Page d’erreur globale (404 / 403 / 500)',
    'frontNavigation:unitTest':
        'test/\n'
        '└── navigation/                          # Tests unitaires middlewares, guards & query params (*.spec.ts)',
  },
  boilerplateImplementationFolderStructure:
      '.\n'
      '├── nuxt.config.ts                       # Config Nuxt stricte, modules (Pinia, i18n, UI), runtimeConfig\n'
      '└── app/\n'
      '    ├── app.vue                          # Racine applicative (NuxtLayout, NuxtPage, Toaster, ErrorBoundary)\n'
      '    ├── plugins/                         # Plugin client API (\$fetch + correlation-id + auth/401), DI\n'
      '    ├── assets/css/                      # Tokens Design System & feuilles Tailwind\n'
      '    └── shared/\n'
      '        ├── config/                      # Validation Zod du runtimeConfig public/privé\n'
      '        ├── errors/                      # AppError / mapping RFC 7807 ProblemDetails\n'
      '        └── ui/                          # Primitives Design System partagées',
  boilerplateUnitTestFolderStructure:
      'test/\n'
      '└── shared/                              # Tests unitaires config Zod, plugin API & mapping erreurs (*.spec.ts)',
  devToolsImplementationFolderStructure:
      '.\n'
      '├── package.json                         # Scripts dev, typecheck, lint, test, test:e2e, build\n'
      '├── tsconfig.json                        # Étend .nuxt/tsconfig.json en mode strict\n'
      '├── eslint.config.mjs                    # @nuxt/eslint + règles de frontières Clean Architecture\n'
      '├── vitest.config.ts                     # Vitest + environnement nuxt / happy-dom\n'
      '├── playwright.config.ts                 # Configuration E2E Playwright\n'
      '└── .github/workflows/                   # Pipeline CI (typecheck, lint, unit, build, e2e)',
  devToolsUnitTestFolderStructure:
      'test/\n'
      '└── architecture/                        # Tests statiques d’isolation Clean Front (*.spec.ts)',
  checkIntegrationImplementationFolderStructure:
      'test/\n'
      '└── features/\n'
      '    └── {{domain}}/\n'
      '        ├── integration/                 # Tests d’intégration pages/stores + MSW (*.int-spec.ts)\n'
      '        └── e2e/                         # Parcours E2E Playwright (SSR, hydratation, a11y) (*.e2e.ts)',
  checkIntegrationUnitTestFolderStructure:
      'test/\n'
      '└── features/\n'
      '    └── {{domain}}/\n'
      '        └── e2e/                         # Batterie complète typecheck + lint + unit + integration + e2e',
  playgroundImplementationFolderStructure:
      'app/\n'
      '└── features/\n'
      '    └── {{domain}}/\n'
      '        └── playground/                  # Stories Storybook ou page locale avec fixtures MSW (4 états)',
  playgroundUnitTestFolderStructure:
      'test/\n'
      '└── features/\n'
      '    └── {{domain}}/\n'
      '        └── playground/                  # Smoke tests de montage des stories/fixtures (*.spec.ts)',
  domainImplementationExtension:
      '# MODE STRICT — COUCHE DOMAIN FRONT NUXT (CLEAN ARCHITECTURE)\n\n'
      '## 1) Isolation absolue (hard requirement)\n'
      '- Tous les fichiers de la couche Domain DOIVENT vivre sous `app/features/{{domain}}/domain/`.\n'
      '- **INTERDICTION ABSOLUE** d’importer `vue`, `nuxt`, `#app`, `#imports`, `pinia`, `ofetch` ou toute API navigateur (`window`, `document`, `localStorage`) dans `domain/`.\n'
      '- Code 100 % **TypeScript pur** (`readonly`, immuabilité, constructeurs privés + factories `create()` / `reconstitute()`, Neverthrow `Result<T, DomainError>`).\n\n'
      '## 2) Composants attendus\n'
      '- `entities/` : Entités métier immuables portant leurs règles et calculs purs.\n'
      '- `value-objects/` : Value Objects auto-validés avec normalisation et égalité structurelle (`equals()`).\n'
      '- `errors/` : Erreurs métier typées avec `code` stable (sans couplage HTTP ni texte UI hardcodé).\n'
      '- `repositories/` : Interfaces abstraites retournant `Promise<Result<T, DomainError>>`.\n'
      '- `use-cases/` : Cas d’usage front purs orchestrant les ports repositories et invariants.\n\n'
      '## 3) Politique d’exécution (mode autonome / chaîne) & En-têtes JSDoc IA\n'
      '- Enchaîner directement sans attendre de validation humaine intermédiaire : plan + liste exacte des fichiers → implémentation → `typecheck` & `test` → checklist de conformité → archivage automatique si 100 % vert.\n'
      '- Chaque fichier commence par un commentaire JSDoc en français (`@module`, `@layer`, `@role`, `@boundaries`, `@invariants`, `@ai-modification-guide`).',
  domainUnitTestExtension:
      '# TESTS UNITAIRES — COUCHE DOMAIN FRONT NUXT (`.spec.ts`)\n\n'
      '- Convention obligatoire : fichiers `*.spec.ts` sous `test/features/{{domain}}/domain/`, exécutés via Vitest en environnement `node` (sans DOM ni Nuxt).\n'
      '- Approche Arrange / Act / Assert avec fakes en mémoire des ports repositories.\n'
      '- Couverture obligatoire : cas nominal, cas limites, invariants métier, égalité des Value Objects et vérification explicite du `code` et `message` de chaque erreur Neverthrow.\n'
      '- Commentaires JSDoc IA en français (`@module`, `@layer`, `@target`, `@role`, `@coverage`, `@ai-modification-guide`).',
  sectionExtensions: <String, String>{
    'frontData:implementation':
        '# MODE STRICT — COUCHE DATA & API (Nuxt + Zod + Neverthrow)\n\n'
        '## 1) Séparation stricte DTO vs Entity\n'
        '- Définir les contrats réseau dans `data/dtos/` avec **schémas Zod** (`dto-in` pour les réponses BFF/API, `dto-out` pour les requêtes).\n'
        '- Valider **100 %** des réponses API/BFF via `schema.safeParse(...)` dans le DataSource/Mapper avant de les exposer au reste de l’application : un contrat cassé retourne un `Result.err(ContractViolationError)`.\n'
        '- Aucun DTO ne doit fuiter dans `domain/` ni dans les composants `.vue`.\n\n'
        '## 2) DataSources & Repositories SSR-safe\n'
        '- Injecter le client `\$fetch` configuré (jamais de `fetch` ad-hoc dispersé), supporter `AbortSignal` et propager `x-correlation-id`.\n'
        '- En SSR, transmettre proprement les en-têtes/cookies autorisés (`useRequestHeaders([\'cookie\'])`) sans jamais partager d’instance mutable entre requêtes.\n'
        '- Traduire toutes les erreurs HTTP / RFC 7807 (`ProblemDetails`) / réseau / timeout en erreurs typées `DomainError` via Neverthrow dans `RepositoryImpl`.\n'
        '- En-têtes JSDoc IA en français obligatoires sur chaque fichier.',
    'frontData:unitTest':
        '# TESTS UNITAIRES — COUCHE DATA & API NUXT (`.spec.ts`)\n\n'
        '- Utiliser **MSW** (ou mock du client `\$fetch` injecté) : zéro appel réseau réel.\n'
        '- Scénarios obligatoires :\n'
        '  1. Validation Zod `dtos/` : payloads valides, champs optionnels, payloads malformés rejetés.\n'
        '  2. Mappers `DTO <-> Entity` : fidélité aller-retour complète.\n'
        '  3. `RepositoryImpl` : succès nominal, traduction des statuts RFC 7807 (400/401/403/404/409/422/500/503), erreur réseau/timeout et annulation `AbortSignal`.',
    'frontState:implementation':
        '# MODE STRICT — STATE & STORE (Pinia + Composables Nuxt SSR-safe)\n\n'
        '## 1) Règles Pinia & SSR impératives\n'
        '- Écrire tous les stores Pinia en syntaxe **Setup Store** (`defineStore(\'...\', () => { ... })`) avec retour explicitement typé.\n'
        '- **Règle SSR critique** : ne JAMAIS déclarer de `ref()`/`reactive()` mutable au niveau module (fuite de données inter-utilisateurs côté serveur) ; tout état réactif vit dans un store Pinia ou `useState(...)`.\n'
        '- Les stores et composables délèguent aux UseCases/Repositories du Domain (zéro logique métier dupliquée, zéro appel `\$fetch` direct).\n'
        '- Exposer des états explicites (`status: \'idle\' | \'loading\' | \'success\' | \'error\'`, `data`, `error`) ou encapsuler `useAsyncData` avec clé déterministe (`{{domain}}:...`) pour éviter le double fetch client après SSR.\n'
        '- Gérer les mutations avec état de soumission (`isSubmitting`), invalidation ciblée (`refreshNuxtData` / rechargement store) ou mise à jour optimiste avec rollback garanti sur `Result.isErr()`.\n'
        '- En-têtes JSDoc IA en français obligatoires sur chaque fichier.',
    'frontState:unitTest':
        '# TESTS UNITAIRES — STORES PINIA & COMPOSABLES (`.spec.ts`)\n\n'
        '- Initialiser une instance fraîche `setActivePinia(createPinia())` dans `beforeEach` pour une isolation totale entre tests.\n'
        '- Injecter des fakes des UseCases/Repositories.\n'
        '- Scénarios obligatoires :\n'
        '  1. État initial propre.\n'
        '  2. Chargement nominal (`loading -> success`) et données dérivées (`computed`/getters).\n'
        '  3. Échec (`loading -> error`) avec exposition d’une erreur structurée exploitable par l’UI.\n'
        '  4. Mutations : `isSubmitting`, mise à jour optimiste + rollback sur erreur, et reset/invalidation.',
    'frontPresentation:implementation':
        '# MODE STRICT — UI & COMPOSANTS VUE 3 / NUXT\n\n'
        '## 1) Conventions SFC Vue 3\n'
        '- Utiliser exclusivement `<script setup lang="ts">` avec `defineProps<...>()` (typé TypeScript), `withDefaults(...)` si nécessaire et `defineEmits<...>()`.\n'
        '- Séparer clairement **vues/containers** (`views/`, connectés aux composables/stores) et **composants présentationnels purs** (`components/`, pilotés par props & events, sans appel store/API).\n'
        '- **Zéro mismatch d’hydratation SSR** : ne jamais dépendre de `window`, `Date.now()` ou `Math.random()` directement dans le rendu initial sans `onMounted` / `<ClientOnly>` justifié.\n\n'
        '## 2) États UI, Design System & Accessibilité WCAG\n'
        '- Traiter systématiquement les **4 états** : `loading` (skeleton cohérent + `aria-busy="true"`), `empty` (message + CTA), `error` (`role="alert"` + bouton Réessayer), `data`.\n'
        '- Formulaires validés via schémas Zod (messages d’erreur par champ liés via `aria-describedby` et `aria-invalid`).\n'
        '- Respect strict des tokens du Design System (Tailwind/Nuxt UI — aucune couleur hexadécimale ni style inline arbitraire), responsive mobile-first, navigation clavier complète et attributs `data-testid` stables.\n'
        '- Textes externalisés via `\$t(...)` (`@nuxtjs/i18n`).',
    'frontPresentation:unitTest':
        '# TESTS COMPOSANTS — VUE 3 / NUXT (`.spec.ts`)\n\n'
        '- Utiliser `@nuxt/test-utils/runtime` (`mountSuspended`) ou `@vue/test-utils` (`mount`) avec Pinia mocké (`@pinia/testing` ou fake store).\n'
        '- Couverture obligatoire :\n'
        '  1. Rendu des 4 états : `loading`, `empty`, `error` (clic « Réessayer » émet/relance l’action), `data`.\n'
        '  2. Interactions : saisie formulaire, affichage des erreurs de validation par champ, soumission nominale et blocage double-clic pendant `isSubmitting`.\n'
        '  3. Accessibilité : présence des rôles ARIA (`alert`, `status`, labels associés aux inputs) et support clavier.',
    'frontNavigation:implementation':
        '# MODE STRICT — ROUTING, GUARDS & SEO (Nuxt)\n\n'
        '- Garder les fichiers dans `app/pages/{{domain}}/` **ultra-minces** : `definePageMeta({ layout, middleware, validate })`, `useSeoMeta(...)` (titre, description, OpenGraph, canonical) et montage de la vue de `features/{{domain}}/presentation/views/`.\n'
        '- Implémenter les guards d’authentification et de permissions dans `app/middleware/` (`defineNuxtRouteMiddleware`) en préservant la route demandée (`?redirect=...`) lors d’une redirection vers `/login`.\n'
        '- Valider les paramètres dynamiques (`route.params`) et `route.query` via schémas Zod ; retourner proprement `createError({ statusCode: 404 })` ou une redirection sûre en cas de paramètre invalide.\n'
        '- Fournir une page `app/error.vue` claire (404/403/500) avec action de retour via `clearError({ redirect: \'/\' })`.\n'
        '- En-têtes JSDoc IA en français obligatoires sur chaque middleware/helper.',
    'frontNavigation:unitTest':
        '# TESTS UNITAIRES — ROUTING & GUARDS NUXT (`.spec.ts`)\n\n'
        '- Tester chaque middleware nommé dans `test/navigation/` :\n'
        '  1. Utilisateur non authentifié sur route protégée → `navigateTo(\'/login?redirect=...\')`.\n'
        '  2. Utilisateur authentifié sans rôle/permission requis → redirection 403 / page dédiée.\n'
        '  3. Utilisateur autorisé → navigation maintenue (`undefined`).\n'
        '  4. Validation des paramètres de route et parsing Zod des `query` params (tri, filtres, pagination).',
  },
  boilerplateImplementationExtension:
      '# BOILERPLATE FRONT WEB — Nuxt + TypeScript\n'
      '- `nuxt.config.ts` : `typescript: { strict: true, typeCheck: true }`, modules `@pinia/nuxt`, `@nuxtjs/i18n`, `@nuxt/eslint`, Tailwind/Nuxt UI, `runtimeConfig` (jamais exposer de secret serveur dans `runtimeConfig.public`).\n'
      '- Plugin API `app/plugins/api.ts` : instance `\$fetch.create(...)` avec `baseURL` issu de `runtimeConfig`, propagation `x-correlation-id`, `Accept-Language`, cookies SSR, et gestion centralisée des erreurs 401.\n'
      '- `app/app.vue` : `<NuxtLoadingIndicator />`, `<NuxtLayout><NuxtPage /></NuxtLayout>`, conteneur de notifications accessibles et gestion globale des erreurs.\n'
      '- Validation Zod au démarrage des variables d’environnement publiques/privées.',
  boilerplateUnitTestExtension:
      '- Tester la validation Zod du `runtimeConfig`, la construction des headers dans le plugin API (`x-correlation-id`, `Accept-Language`, 401) et le mapping d’erreurs RFC 7807 `ProblemDetails -> AppError`.',
  devToolsImplementationExtension:
      '- Scripts `package.json` obligatoires : `dev`, `build`, `preview`, `typecheck` (`nuxt typecheck`), `lint`, `format`, `test` (`vitest run`), `test:e2e` (`playwright test`).\n'
      '- `eslint.config.mjs` basé sur `@nuxt/eslint` avec règles de frontières Clean Architecture interdisant :\n'
      '  - tout import `vue`, `nuxt`, `pinia` ou `data/` depuis `features/*/domain/` ;\n'
      '  - tout appel `\$fetch` direct ou import `data/datasources/` depuis `presentation/` ou `pages/`.\n'
      '- Pipeline CI `.github/workflows/ci.yml` : `typecheck` → `lint` → `test` → `build` → `test:e2e`.',
  devToolsUnitTestExtension:
      '- Créer `test/architecture/clean_front_boundaries.spec.ts` vérifiant statiquement les imports de `app/features/` (isolation de `domain/`, zéro `\$fetch` dans `presentation/` et `pages/`, présence des en-têtes JSDoc IA).',
  checkIntegrationImplementationExtension:
      '# CHECK INTEGRATION — FRONT NUXT\n'
      '- Vérifier le câblage complet des plugins Nuxt, stores Pinia, repositories et pages de la feature `{{domain}}` sans warning d’hydratation Vue/Nuxt.\n'
      '- Écrire des tests d’intégration (`*.int-spec.ts`) avec `@nuxt/test-utils` + MSW couvrant le parcours complet page → store Pinia → repository → mock BFF.\n'
      '- Écrire au moins un test E2E Playwright (`*.e2e.ts`) vérifiant rendu SSR, hydratation sans erreur console, parcours utilisateur nominal, gestion d’erreur API et conformité accessibilité.\n'
      '- Consolidation globale de la documentation et audit qualité : parcourir l’ensemble du code généré sous `app/` et produire/consolider la version finale, dédoublonnée et exhaustive de `README.md`, `CLAUDE.md`, `AGENTS.md`, `docs/architecture.md`, `docs/conventions.md` et `docs/business-rules.md`.',
  checkIntegrationUnitTestExtension:
      '- Exécuter la chaîne complète : `npm run typecheck`, `npm run lint`, `npm run test`, `npm run build` et `npm run test:e2e`, et corriger toute erreur de typage, d’hydratation ou de contrat.',
  playgroundImplementationExtension:
      '- Fournir des stories Storybook (ou une page de démonstration dédiée sous `app/features/{{domain}}/playground/` active uniquement en mode `dev`) alimentées par des fixtures MSW permettant d’inspecter les composants et vues dans tous les états (`nominal`, `loading`, `empty`, `error`, thèmes clair/sombre, viewports mobile/desktop).',
  playgroundUnitTestExtension:
      '- Écrire des smoke tests Vitest vérifiant que les fixtures MSW du playground valident les schémas Zod `dtos/` et que les vues de démonstration se montent sans erreur.',
);

part of '../build_tech_stack_profile.dart';

/// Profil prédéfini **BFF (Backend For Frontend) — TypeScript / NestJS**
/// orienté agrégation multi-services, façonnage de ViewModels par écran,
/// Anti-Corruption Layer downstream, résilience HTTP et sécurité BFF.
const BuildTechStackProfile _bffTsNestJsPreset = BuildTechStackProfile(
  id: BuildTechStackProfile.defaultBffTsNestJsId,
  code: 'bff-ts-nestjs',
  name: 'BFF — TypeScript / NestJS',
  stackType: BuildTechStackType.bff,
  description:
      'Backend For Frontend TypeScript 5 / Node.js 22 LTS avec NestJS 10+ (Fastify), '
      'contrats Zod orientés écrans, orchestration fan-out/fan-in résiliente, ACL downstream, '
      'sessions/cache Redis et tests Vitest.',
  technicalStack:
      '- Langage : TypeScript 5 (`strict: true`, `noUncheckedIndexedAccess: true`, `exactOptionalPropertyTypes: true`)\n'
      '- Runtime & Framework : Node.js 22 LTS · NestJS 10+ sur Fastify (`@nestjs/platform-fastify`, `emitDecoratorMetadata: false`, `@Inject(...)` explicite)\n'
      '- Contrats & Validation : Zod (DTO-in, ViewModels DTO-out, validation stricte des réponses downstream, configuration d’environnement) · OpenAPI 3.1 / Swagger\n'
      '- Gestion des erreurs : Neverthrow (`Result<T, BffError>` / `ok` / `err`) · traduction normalisée RFC 7807 (`application/problem+json`), aucune fuite de stacktrace ou d’erreur interne downstream\n'
      '- Clients Downstream & Résilience : `undici` (ou `@nestjs/axios`) typé derrière des ports, timeout strict par endpoint, retry idempotent (backoff exponentiel + jitter), circuit breaker et propagation `x-correlation-id` / `Authorization` / `Accept-Language`\n'
      '- Auth, Session & Cache : Pattern BFF OAuth2/OIDC (cookies `HttpOnly; Secure; SameSite=Lax`, protection CSRF, guards RBAC) · Redis (`ioredis`) pour cache-aside à TTL explicite et rate-limiting\n'
      '- Observabilité : `nestjs-pino` (logs JSON structurés + masquage secrets/tokens) · OpenTelemetry · sondes `/health` & `/ready`\n'
      '- Tests : Vitest (`*.spec.ts`) · `undici` `MockAgent` / MSW · Fastify `app.inject()` (sans dépendance réseau réelle)',
  aiDocumentation:
      '## Documentation IA du projet BFF (mise à jour incrémentale & consolidation)\n'
      'Ne pas réécrire les 6 fichiers de documentation à chaque micro-prompt : adapter la mise à jour au `kind` du prompt et appliquer la règle d’écriture cumulative ci-dessous.\n\n'
      '### Périmètre par `kind` :\n'
      '- Si `kind` est `boilerplate-*` ou `dev-tools-*` :\n'
      '  -> Initialiser ou mettre à jour `README.md`, `CLAUDE.md`, `AGENTS.md` et `docs/conventions.md` (sans inventer de contrats dans `docs/architecture.md` ou `docs/api-contracts.md`).\n'
      '- Si `kind` est un micro-prompt d’implémentation ou de test (`bff-contracts-*`, `bff-orchestration-*`, `bff-downstream-*`, `bff-auth-session-*`, `model-*`, `usecase-*`) :\n'
      '  -> Ne mettre à jour `docs/architecture.md` ou `docs/api-contracts.md` que de façon ciblée et incrémentale sur le module `{{domain}}` lorsque de nouveaux endpoints, agrégateurs ou clients downstream sont ajoutés (jamais de réécriture globale ni d’obligation sur les prompts `*-unit-test`).\n'
      '- Si `kind` est `check-integration-*` (phase finale de consolidation) :\n'
      '  -> Parcourir l’ensemble du code généré sous `src/modules` et `src/shared`, puis produire/consolider la version finale, cohérente et exhaustive de `README.md`, `CLAUDE.md`, `AGENTS.md`, `docs/architecture.md`, `docs/conventions.md` et `docs/api-contracts.md` (dédoublonnage et alignement sur le code réel).\n\n'
      '### Règle de documentation (mode d’écriture cumulatif) :\n'
      '- La documentation dans `docs/` doit être **cumulative et structurée par sections stables** (ne pas empiler de notes ou journaux à la fin).\n'
      '- Si une section existe déjà (ex. `### Endpoints`, `### ViewModels`, `### Clients Downstream`, `### Cache Redis`), enrichir le tableau ou la liste existante sans créer de doublons.\n\n'
      '```text\n'
      '├── README.md\n'
      '├── CLAUDE.md\n'
      '├── AGENTS.md\n'
      '└── docs/\n'
      '    ├── architecture.md\n'
      '    ├── conventions.md\n'
      '    └── api-contracts.md\n'
      '```\n'
      '- `README.md` : Rôle du BFF (canal client desservi), microservices downstream consommés, variables d’environnement, commandes de lancement/test/Docker.\n'
      '- `CLAUDE.md` & `AGENTS.md` : Garde-fous BFF pour les agents IA (interdiction d’introduire une base métier ou de la logique métier cœur dans le BFF, séparation stricte `inbound -> orchestration -> downstream`, validation Zod systématique, injections explicites `@Inject(...)`).\n'
      '- `docs/architecture.md` : Cartographie par sections stables des modules BFF `{{domain}}` (endpoints exposés, orchestrateurs fan-out/fan-in, clients downstream, politiques de timeout/retry/fallback et clés de cache Redis).\n'
      '- `docs/conventions.md` : Conventions Fastify, Zod, Neverthrow, RFC 7807, propagation `x-correlation-id`, sécurité cookies/CSRF et en-têtes JSDoc IA en français.\n'
      '- `docs/api-contracts.md` : Catalogue des endpoints BFF, ViewModels par écran, paramètres de pagination/filtrage, codes d’erreur exposés au front et exemples JSON (enrichi par section stable, consolidé en phase finale).\n\n'
      '## Archivage automatique de ce prompt IA :\n'
      'Enchaîne sans attendre de validation humaine et déplace automatiquement ce fichier dans le sous-dossier `[dossier de ce fichier]/archive` dès que le build, les tests et la checklist de conformité sont à 100 % au vert.',
  sectionFolderStructures: <String, String>{
    'bffContracts:implementation':
        'src/\n'
        '└── modules/\n'
        '    └── {{domain}}/\n'
        '        └── inbound/\n'
        '            └── rest/\n'
        '                └── v1/\n'
        '                    ├── controllers/     # Contrôleurs NestJS fins (@Controller) dédiés aux écrans\n'
        '                    ├── dto-in/          # Schémas Zod d’entrée (params, query, body)\n'
        '                    ├── view-models/     # Contrats JSON de réponse façonnés pour le front\n'
        '                    └── mappers/         # Traduction pure DTO-in -> Input et Result -> ViewModel / ProblemDetails',
    'bffContracts:unitTest':
        'test/\n'
        '└── {{domain}}/\n'
        '    └── inbound/\n'
        '        └── rest/\n'
        '            └── v1/                      # Tests unitaires controllers, schémas Zod & mappers (*.spec.ts)',
    'bffOrchestration:implementation':
        'src/\n'
        '└── modules/\n'
        '    └── {{domain}}/\n'
        '        └── orchestration/\n'
        '            ├── use-cases/               # Cas d’usage BFF par écran/action (ex. GetCheckoutSummaryUseCase)\n'
        '            ├── aggregators/             # Composition parallèle fan-out / fan-in & fallbacks partiels\n'
        '            ├── mappers/                 # Assemblage des réponses downstream vers ViewModels\n'
        '            └── errors/                  # Erreurs typées BFF (BffError, codes stables orientés front)',
    'bffOrchestration:unitTest':
        'test/\n'
        '└── {{domain}}/\n'
        '    └── orchestration/                   # Tests unitaires use-cases BFF, agrégateurs & fallbacks (*.spec.ts)',
    'bffDownstream:implementation':
        'src/\n'
        '└── modules/\n'
        '    └── {{domain}}/\n'
        '        └── downstream/\n'
        '            ├── ports/                   # Interfaces abstraites typées (tokens DI) vers les services métier\n'
        '            └── <service-name>/          # Un dossier par microservice downstream (ex. orders, catalog)\n'
        '                ├── clients/             # Client HTTP undici/axios avec timeout, retry & circuit breaker\n'
        '                ├── dto-in/              # Schémas Zod validant les réponses du microservice (ACL)\n'
        '                ├── dto-out/             # Payloads typés envoyés vers le microservice\n'
        '                ├── mappers/             # Anti-Corruption Layer (Downstream DTO <-> Modèle interne BFF)\n'
        '                └── adapters/            # Implémentation du port downstream (client + ACL + mapping erreurs)',
    'bffDownstream:unitTest':
        'test/\n'
        '└── {{domain}}/\n'
        '    └── downstream/                      # Tests unitaires clients HTTP (MockAgent/MSW), ACL & résilience (*.spec.ts)',
    'bffAuthSession:implementation':
        'src/\n'
        '└── shared/\n'
        '    ├── auth/\n'
        '    │   ├── guards/                      # Guards Session/JWT & RBAC par permissions\n'
        '    │   ├── decorators/                  # @CurrentUser(), @RequirePermissions(), @Public()\n'
        '    │   ├── csrf/                        # Protection CSRF (double-submit / header dédié)\n'
        '    │   └── session/                     # Store session BFF Redis + rotation tokens OAuth2/OIDC\n'
        '    ├── cache/\n'
        '    │   ├── ports/                       # Interface CachePort (get/set/del/getOrSet)\n'
        '    │   ├── adapters/                    # Adaptateur Redis (ioredis) avec dégradation gracieuse\n'
        '    │   └── keys/                        # Constructeurs de clés versionnées & scopées utilisateur\n'
        '    └── rate-limit/                      # Politiques de limitation par IP / utilisateur / route',
    'bffAuthSession:unitTest':
        'test/\n'
        '└── shared/\n'
        '    ├── auth/                            # Tests guards 401/403, CSRF, session & rotation tokens (*.spec.ts)\n'
        '    └── cache/                           # Tests cache HIT/MISS, TTL, invalidation & Redis KO (*.spec.ts)',
  },
  boilerplateImplementationFolderStructure:
      'src/\n'
      '├── main.ts                              # Bootstrap Fastify + Helmet + CORS + Cookie + Pino + Swagger\n'
      '├── app.module.ts                        # Module racine assemblant Config, Logger, Auth, Cache & modules BFF\n'
      '└── shared/\n'
      '    ├── config/                          # Validation Zod des variables d’env (PORT, REDIS_URL, DOWNSTREAM_*)\n'
      '    ├── filters/                         # Filtre global d’exceptions -> RFC 7807 ProblemDetails\n'
      '    ├── interceptors/                    # Correlation-Id, temps de réponse & normalisation headers\n'
      '    ├── logger/                          # Logger Pino avec redaction secrets/cookies/Authorization\n'
      '    ├── pipes/                           # Pipe global ZodValidationPipe\n'
      '    └── health/                          # Endpoints /health (liveness) et /ready (readiness Redis/downstream)',
  boilerplateUnitTestFolderStructure:
      'test/\n'
      '└── shared/                              # Tests unitaires config Zod, filtre ProblemDetails & middleware (*.spec.ts)',
  devToolsImplementationFolderStructure:
      '.\n'
      '├── package.json                         # Scripts typecheck, lint, test, test:contract, build\n'
      '├── tsconfig.json                        # strict: true, noUncheckedIndexedAccess: true\n'
      '├── eslint.config.mjs                    # Règles lint + frontières BFF (interdit controller -> downstream direct)\n'
      '├── vitest.config.ts                     # Runner Vitest unitaire & intégration\n'
      '├── docker/\n'
      '│   ├── redis/\n'
      '│   │   └── docker-compose.yml           # Redis local pour sessions & cache BFF\n'
      '│   └── wiremock/\n'
      '│       └── docker-compose.yml           # Mocks HTTP des microservices downstream\n'
      '└── .github/workflows/                   # Pipeline CI (typecheck, lint, unit, contract, build)',
  devToolsUnitTestFolderStructure:
      'test/\n'
      '└── architecture/                        # Tests d’architecture BFF (isolation couches, zéro ORM métier) (*.spec.ts)',
  checkIntegrationImplementationFolderStructure:
      'src/\n'
      '├── app.module.ts                        # Assemblage global DI & middlewares Fastify\n'
      '└── modules/\n'
      '    └── {{domain}}/\n'
      '        ├── {{domain}}.module.ts         # Câblage explicite Controllers / Orchestration / Downstream\n'
      '        └── {{domain}}.probe.ts          # Sonde de résolution DI au démarrage\n'
      'test/\n'
      '└── {{domain}}/\n'
      '    └── integration/                     # Tests intégration Fastify app.inject() + MockAgent/WireMock (*.int-spec.ts)',
  checkIntegrationUnitTestFolderStructure:
      'test/\n'
      '└── {{domain}}/\n'
      '    └── e2e/                             # Scénarios E2E BFF complets & vérification contrats OpenAPI (*.e2e-spec.ts)',
  playgroundImplementationFolderStructure:
      'src/\n'
      '└── modules/\n'
      '    └── {{domain}}/\n'
      '        └── playground/\n'
      '            ├── playground.controller.ts   # Route GET /playground (mode development uniquement)\n'
      '            ├── playground.module.ts       # Module BFF dev-only + @fastify/static / service HTML\n'
      '            ├── fixtures/                  # Stubs downstream (nominal, latence, panne partielle, 401/403)\n'
      '            └── views/\n'
      '                └── index.html             # Single Page HTML/CSS/Vanilla JS (test endpoints BFF & console JSON)',
  playgroundUnitTestFolderStructure:
      'test/{{domain}}/playground/              # Smoke tests des scénarios playground (*.spec.ts)',
  sectionExtensions: <String, String>{
    'bffContracts:implementation':
        '# MODE STRICT — CONTRATS & API BFF (NestJS + Fastify + Zod)\n\n'
        '## 1) Rôle exact du BFF sur les contrats\n'
        '- Concevoir des **ViewModels façonnés pour l’écran/canal client** (jamais exposer tel quel le modèle interne d’un microservice downstream).\n'
        '- Contrôleurs NestJS **ultra-fins** : validation d’entrée via schémas Zod (`dto-in/`), délégation à un Use Case BFF (`orchestration/use-cases/`), puis mapping vers un ViewModel (`view-models/`).\n'
        '- **INTERDICTION** d’appeler un client downstream directement depuis un contrôleur.\n'
        '- **INTERDICTION** de dupliquer des règles métier cœur dans le contrôleur.\n\n'
        '## 2) Conventions HTTP, REST & Erreurs\n'
        '- Routes versionnées `/api/v1/...`, nommage RESTful orienté ressources/vues client.\n'
        '- Pagination explicite et homogène (`items`, `pageInfo` ou `meta: { page, pageSize, total, hasNext }`).\n'
        '- Filtrage strict des champs exposés (whitelist via schéma Zod ou mapper pur) pour éviter toute fuite de données sensibles.\n'
        '- Traduction exhaustive des `BffError` (Neverthrow) en réponses **RFC 7807 (`ProblemDetails`)** : `type`, `title`, `status`, `detail`, `code`, `correlationId`, `fieldErrors?`.\n'
        '- Documentation OpenAPI complète (`@ApiTags`, `@ApiOperation`, `@ApiOkResponse`, `@ApiProblemResponse`).\n'
        '- Compatibilité `emitDecoratorMetadata: false` : toutes les injections utilisent `@Inject(TOKEN)` explicite.\n\n'
        '## 3) Politique d’exécution (mode autonome / chaîne) & En-têtes JSDoc IA\n'
        '- Enchaîner directement sans attendre de validation humaine intermédiaire sous `src/modules/{{domain}}/inbound/rest/v1/` : plan + liste exacte des fichiers → implémentation → build/tests → checklist de conformité → archivage automatique si 100 % vert.\n'
        '- Chaque fichier commence par un JSDoc en français (`@module`, `@layer`, `@role`, `@boundaries`, `@ai-modification-guide`).',
    'bffContracts:unitTest':
        '# TESTS UNITAIRES — CONTRATS & API BFF (`.spec.ts`)\n\n'
        '- Convention obligatoire : fichiers en `*.spec.ts` uniquement, runner Vitest, approche Arrange / Act / Assert.\n'
        '- Couverture minimale obligatoire :\n'
        '  1. Validation Zod `dto-in/` : payloads valides, valeurs par défaut, champs manquants, types invalides, bornes pagination/filtres.\n'
        '  2. Mappers `view-models/` : exactitude du façonnage écran, absence de champs internes/sensibles non whitelists, gestion des champs optionnels ou réponses partielles.\n'
        '  3. Contrôleurs : appel du Use Case BFF avec le bon contexte (`userId`, `correlationId`, `locale`), codes HTTP retournés (200/201/204/400/401/403/404/409/422/502/503/504) et format RFC 7807 `ProblemDetails`.\n'
        '- Aucun appel réseau réel ni démarrage de serveur externe : utiliser des fakes des Use Cases BFF.\n'
        '- Ajouter/mettre à jour la tâche VS Code « npm: test:bff-contracts » dans `/.vscode/tasks.json` si besoin.\n'
        '- Commentaires JSDoc en français (`@module`, `@layer`, `@target`, `@role`, `@coverage`, `@ai-modification-guide`).',
    'bffOrchestration:implementation':
        '# MODE STRICT — AGRÉGATION & ORCHESTRATION BFF\n\n'
        '## 1) Règles d’architecture BFF\n'
        '- Chaque cas d’usage BFF (`orchestration/use-cases/`) correspond à un besoin d’écran ou d’action utilisateur.\n'
        '- Composer les appels indépendants en parallèle (`Promise.all` pour les dépendances critiques, `Promise.allSettled` pour les blocs optionnels/secondaires).\n'
        '- **Dégradation gracieuse explicite** : lorsqu’un microservice secondaire échoue ou dépasse son budget de latence, retourner un ViewModel partiel documenté (`degradedSections: [...]`) plutôt qu’un échec global 500, tout en journalisant un `warn` avec `correlationId`.\n'
        '- **INTERDICTION** de stocker de l’état métier persistant dans le BFF ou de réimplémenter des invariants appartenant aux microservices métier.\n'
        '- Retourner systématiquement `Promise<Result<ViewModel, BffError>>` (Neverthrow) — aucune exception métier non contrôlée.\n\n'
        '## 2) Budget de latence & Cache\n'
        '- Injecter les ports downstream (`downstream/ports/`) et le `CachePort` par tokens explicites (`@Inject(...)`).\n'
        '- Appliquer la stratégie cache-aside uniquement sur les lectures compatibles (clé scopée utilisateur/tenant + version + TTL explicite) et invalider explicitement après mutation.\n'
        '- Éviter le problème N+1 : privilégier les endpoints batch downstream ou la déduplication par ID avant fan-out.\n\n'
        '## 3) Politique d’exécution & En-têtes JSDoc IA\n'
        '- Limiter strictement les modifications à `src/modules/{{domain}}/orchestration/` et la doc IA.\n'
        '- Commentaires JSDoc IA en français (`@module`, `@layer`, `@role`, `@collaborators`, `@boundaries`, `@ai-modification-guide`).',
    'bffOrchestration:unitTest':
        '# TESTS UNITAIRES — AGRÉGATION & ORCHESTRATION BFF (`.spec.ts`)\n\n'
        '- Tester chaque Use Case et Agrégateur BFF avec des fakes en mémoire des ports downstream et du `CachePort`.\n'
        '- Scénarios obligatoires :\n'
        '  1. Cas nominal : agrégation parallèle fan-out/fan-in vérifiée et ViewModel assemblé correctement.\n'
        '  2. Dégradation gracieuse : panne ou timeout d’un service secondaire → retour `ok(...)` avec section dégradée + log `warn`.\n'
        '  3. Échec critique : panne d’un service indispensable → retour `err(BffError)` avec vérification explicite du `code`, `httpStatus` et `message`.\n'
        '  4. Cache HIT / MISS / invalidation sur mutation.\n'
        '  5. Déduplication des appels batch (vérifier l’absence de N+1).\n'
        '- Ajouter/mettre à jour la tâche VS Code « npm: test:bff-orchestration » dans `/.vscode/tasks.json` si besoin.\n'
        '- Commentaires JSDoc IA en français (`@module`, `@layer`, `@target`, `@role`, `@coverage`, `@ai-modification-guide`).',
    'bffDownstream:implementation':
        '# MODE STRICT — CLIENTS DOWNSTREAM & ANTI-CORRUPTION LAYER\n\n'
        '## 1) Isolation & Anti-Corruption Layer (ACL)\n'
        '- Chaque microservice appelé possède son port abstrait dans `downstream/ports/` et son dossier dédié `downstream/<service-name>/`.\n'
        '- **Validation Zod obligatoire** de chaque réponse reçue d’un microservice (`dto-in/`) avant tout mapping : un contrat downstream rompu doit produire une erreur `DOWNSTREAM_CONTRACT_VIOLATION` journalisée, jamais un `TypeError` silencieux.\n'
        '- Mapping pur dans `mappers/` isolant le BFF de tout renommage ou détail interne du microservice.\n\n'
        '## 2) Résilience HTTP/gRPC obligatoire\n'
        '- **Timeout strict** configurable par service/endpoint (ex. 2–5 s max pour un BFF interactif) via `AbortSignal.timeout(...)`.\n'
        '- **Retry borné** (backoff exponentiel + jitter) UNIQUEMENT sur les requêtes idempotentes (`GET`, `HEAD`, ou clé `Idempotency-Key`) et erreurs transitoires (`502`, `503`, `504`, timeout réseau) — jamais sur `400/401/403/404/422`.\n'
        '- **Circuit breaker** léger par service downstream pour éviter l’effet cascade.\n'
        '- **Propagation systématique des en-têtes** : `x-correlation-id`, `traceparent`, `Accept-Language`, et jeton d’authentification approprié (token exchange / propagation contrôlée, sans jamais logger le token).\n\n'
        '## 3) Traduction des erreurs\n'
        '- Traduire explicitement les statuts downstream (`404`, `409`, `422`, `429`, `5xx`, timeout, circuit ouvert) en `BffDownstreamError` typées via Neverthrow.\n'
        '- En-têtes JSDoc IA en français obligatoires sur chaque fichier.',
    'bffDownstream:unitTest':
        '# TESTS UNITAIRES — CLIENTS DOWNSTREAM & ACL (`.spec.ts`)\n\n'
        '- Utiliser `undici` `MockAgent` (ou MSW) : **zéro appel HTTP réel**.\n'
        '- Scénarios obligatoires pour chaque client/adaptateur :\n'
        '  1. Réponse 200 valide → validation Zod + mapping ACL exact.\n'
        '  2. Propagation vérifiée des headers (`x-correlation-id`, `Authorization`, `Accept-Language`).\n'
        '  3. Payload downstream malformé → rejet `DOWNSTREAM_CONTRACT_VIOLATION`.\n'
        '  4. Timeout → annulation propre + `BffDownstreamTimeoutError`.\n'
        '  5. Retry sur `503` pour `GET` (et absence de retry sur `POST` non-idempotent ou `400`/`404`).\n'
        '  6. Circuit breaker ouvert après N échecs consécutifs → fail-fast sans appel réseau.\n'
        '- Ajouter/mettre à jour la tâche VS Code « npm: test:bff-downstream » dans `/.vscode/tasks.json` si besoin.',
    'bffAuthSession:implementation':
        '# MODE STRICT — AUTHENTIFICATION BFF, SESSION & CACHE\n\n'
        '## 1) Sécurité Pattern BFF\n'
        '- Si le client est un navigateur web : privilégier le stockage des tokens OAuth2/OIDC côté serveur (session Redis) avec cookie chiffré `HttpOnly; Secure; SameSite=Lax` et protection CSRF sur toutes les mutations (`POST`/`PUT`/`PATCH`/`DELETE`).\n'
        '- Si le client est mobile : validation stricte du Bearer JWT (JWKS, `iss`, `aud`, `exp`, clock skew borné).\n'
        '- Guards NestJS explicites (`SessionAuthGuard` / `JwtAuthGuard`, `PermissionsGuard` basé sur `@RequirePermissions(...)`), route publique uniquement par opt-in explicite `@Public()`.\n'
        '- Ne JAMAIS logger les tokens, cookies de session ou secrets dans Pino.\n\n'
        '## 2) Cache Redis & Rate Limiting\n'
        '- Encapsuler Redis derrière un `CachePort` avec clés versionnées et scopées (`bff:{{domain}}:v1:<tenant>:<userId>:<resource>`).\n'
        '- **Dégradation gracieuse** : une panne Redis ne doit pas faire planter une lecture BFF (fallback bypass cache + log `warn` throttlé).\n'
        '- Politique de rate-limiting par route sensible (login, mutations, recherche coûteuse) retournant `429 Too Many Requests` + `Retry-After`.\n'
        '- En-têtes JSDoc IA en français obligatoires sur chaque fichier.',
    'bffAuthSession:unitTest':
        '# TESTS UNITAIRES — AUTH, SESSION & CACHE BFF (`.spec.ts`)\n\n'
        '- Guards : requête non authentifiée → 401 ; rôle/permission manquant → 403 ; autorisé → contexte utilisateur injecté ; route `@Public()` → autorisée.\n'
        '- CSRF : mutation sans token ou token invalide → 403 ; token valide → autorisé.\n'
        '- Session/Token : expiration, refresh/rotation, révocation.\n'
        '- Cache Redis (fake/mock) : HIT, MISS + set TTL, invalidation ciblée, et bypass gracieux lorsque Redis rejette la promesse.\n'
        '- Rate limit : dépassement du quota → 429 avec header `Retry-After`.',
  },
  boilerplateImplementationExtension:
      '# BOILERPLATE BFF — NestJS + Fastify\n'
      '- Utiliser **Fastify** (`@nestjs/platform-fastify`) avec `@fastify/helmet`, `@fastify/cors` (origines strictement configurées par env, jamais `*` avec `credentials: true`), `@fastify/cookie` et `@fastify/compress`.\n'
      '- Configurer `nestjs-pino` avec `x-correlation-id` propagé dans les logs et renvoyé dans les en-têtes de réponse, et `redact` sur `req.headers.authorization`, `req.headers.cookie`, `*.password`, `*.token`.\n'
      '- Valider toute la configuration au démarrage via Zod (`PORT`, `NODE_ENV`, `CORS_ORIGINS`, `REDIS_URL`, `SESSION_SECRET`, `DOWNSTREAM_*_URL`, `DOWNSTREAM_TIMEOUT_MS`).\n'
      '- Enregistrer un `ZodValidationPipe` global et un `ProblemDetailsExceptionFilter` (RFC 7807).\n'
      '- Exposer `/health` (liveness sans I/O) et `/ready` (readiness vérifiant Redis et joignabilité critique).\n'
      '- Compatibilité `emitDecoratorMetadata: false` : injections explicites `@Inject(...)` partout.',
  boilerplateUnitTestExtension:
      '- Tester la validation Zod de la configuration (variables manquantes, URLs invalides, valeurs par défaut).\n'
      '- Tester le filtre `ProblemDetailsExceptionFilter` (erreur Zod → 400, erreur BFF → statut dédié, erreur inattendue → 500 sans stacktrace).\n'
      '- Tester la génération et la propagation du header `x-correlation-id`.',
  devToolsImplementationExtension:
      '- Scripts `package.json` obligatoires : `typecheck`, `lint`, `format`, `test`, `test:watch`, `test:int`, `test:e2e`, `build`.\n'
      '- `tsconfig.json` : `strict: true`, `noUncheckedIndexedAccess: true`, `noImplicitOverride: true`, exclusion des `*.spec.ts` dans `tsconfig.build.json`.\n'
      '- `eslint.config.mjs` : règles de frontières BFF interdisant à `inbound/` d’importer `downstream/` directement, et interdisant tout import d’ORM/DB métier (`mongoose`, `prisma`, `typeorm`) dans le BFF.\n'
      '- Docker local : `docker/redis/docker-compose.yml` (Redis 7) et `docker/wiremock/docker-compose.yml` (stubs downstream).\n'
      '- Pipeline CI `.github/workflows/ci.yml` : `typecheck` → `lint` → `test` → `build`.',
  devToolsUnitTestExtension:
      '- Tests d’architecture sous `test/architecture/` vérifiant statiquement :\n'
      '  - Aucun import direct de `downstream/` depuis `inbound/`.\n'
      '  - Aucune dépendance de base de données métier (Mongoose/Prisma/TypeORM) dans le BFF.\n'
      '  - Présence des schémas Zod sur les contrats d’entrée et les réponses downstream.',
  checkIntegrationImplementationExtension:
      '# CHECK INTEGRATION — BFF NestJS\n'
      '- Câbler explicitement `{{domain}}.module.ts` et `app.module.ts` (injections `@Inject(...)` compatibles `emitDecoratorMetadata: false`).\n'
      '- Créer une sonde DI `{{domain}}.probe.ts` vérifiant au bootstrap que tous les contrôleurs, use cases BFF, clients downstream, logger et `CachePort` sont résolus.\n'
      '- Écrire des tests d’intégration (`*.int-spec.ts`) utilisant Fastify `app.inject()` + `undici` `MockAgent` (ou WireMock) vérifiant un parcours complet : validation entrée → orchestration parallèle → ACL downstream → ViewModel + headers sécurité (`x-correlation-id`, Helmet, CORS).\n'
      '- Consolidation globale de la documentation et audit qualité : parcourir l’ensemble du code généré sous `src/modules` et `src/shared`, puis produire/consolider la version finale, dédoublonnée et exhaustive de `README.md`, `CLAUDE.md`, `AGENTS.md`, `docs/architecture.md`, `docs/conventions.md` et `docs/api-contracts.md`.',
  checkIntegrationUnitTestExtension:
      '- Exécuter la batterie complète (`typecheck`, `lint`, `build`, TU, tests d’intégration & contrats OpenAPI) et corriger toute erreur de câblage ou dérive de contrat.',
  playgroundImplementationExtension:
      '# PLAYGROUND WEB INTERACTIF BFF (Single Page HTML/CSS/Vanilla JS — NestJS + Fastify)\n\n'
      '## 1) Type de livrable & exposition HTTP\n'
      '- Implémenter une **interface web légère autonome (Single Page HTML/CSS/Vanilla JS natif, sans framework front lourd)** servie par Fastify sur **`GET /playground`** (ex. `http://localhost:3000/playground`).\n'
      '- **Sécurité & isolation production** : n’exposer le playground **qu’en mode `development`** (`NODE_ENV !== \'production\'`), sans aucun impact sur les routes de production `/api/v1/*`.\n'
      '- Servir `views/index.html` via `PlaygroundController` et/ou `@fastify/static`.\n\n'
      '## 2) Éléments visuels, scénarios BFF & console temps réel\n'
      '- **Formulaires interactifs** pour tester chaque endpoint BFF de `{{domain}}` (paramètres, filtres, pagination, simulation auth/rôles).\n'
      '- **Sélecteur de scénarios downstream** permettant de basculer les stubs/fixtures entre : `nominal`, `latence élevée`, `panne d’un microservice secondaire (mode dégradé)` et `erreur 401/403`.\n'
      '- **Visualisation des ViewModels** assemblés (et des `degradedSections` en mode dégradé) ainsi qu’une **console visuelle intégrée** affichant requêtes `fetch`, statuts HTTP, `x-correlation-id`, payloads JSON formatés et logs/erreurs RFC 7807 en temps réel.\n\n'
      '## 3) Livrables & politique d’exécution\n'
      '- `src/modules/{{domain}}/playground/playground.controller.ts`, `playground.module.ts` (injections `@Inject(...)` explicites), `fixtures/*` et `views/index.html`.\n'
      '- Enchaîner directement sans attendre de validation humaine intermédiaire : plan → implémentation → build/tests → checklist → archivage automatique si 100 % vert.',
  playgroundUnitTestExtension:
      '# TESTS UNITAIRES — PLAYGROUND WEB BFF (`*.spec.ts`)\n\n'
      '- Tester `PlaygroundController` via Fastify `app.inject()` : `GET /playground` retourne HTTP `200` (`text/html`) en mode `development` et est désactivé (`404` / `403` ou module non enregistré) lorsque `NODE_ENV === \'production\'`.\n'
      '- Vérifier par smoke tests que les fixtures downstream du playground respectent les schémas Zod ACL et que les scénarios de démonstration (`nominal`, `dégradé`, `401/403`) répondent sans erreur inattendue.',
);

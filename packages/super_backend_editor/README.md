# SuperBackendEditor (`super_backend_editor`)

Studio Desktop Flutter et bibliothèque d'exécution permettant d'importer une spécification Design de domaine fonctionnel issue de **`super_spec_forge`**, d'implémenter et d'exécuter localement son backend métier au-dessus de **`super_backend`** (SQLite SCRUD + QuickJS + HTTP/OpenAPI 3.1), puis de connecter ses APIs et repositories en un clic à **`super_designer`** / **`super_container_layout`**.

---

## 1. Positionnement dans le monorepo

```text
┌──────────────────────┐    .domain-design.json     ┌────────────────────────┐
│   super_spec_forge   │ ─────────────────────────► │  super_backend_editor  │
│  (Design DDD / CQRS  │   ou domains/catalog.json  │  (Implémentation &     │
│   Architecture Hex.) │                            │   Runtime Backend)     │
└──────────────────────┘                            └───────────┬────────────┘
                                                                │
                            ┌───────────────────────────────────┴───────────────────────────────────┐
                            ▼                                                                       ▼
             ┌─────────────────────────────┐                                         ┌─────────────────────────────┐
             │        super_backend        │                                         │       super_designer        │
             │  (SQLite SCRUD, Pagination, │                                         │  (UI GenUI, Datasources,    │
             │   Filtres, Tri, Transport)  │                                         │   HttpProviders & Repos)    │
             └─────────────────────────────┘                                         └─────────────────────────────┘
```

- **`super_spec_forge`** conçoit la vérité métier et contractuelle du domaine (modèles, contrats YAML DSL, Value Objects, 7 onglets de la couche Domain hexagonale, Use Cases CQRS et scénarios Given/When/Then, Sagas, systèmes et environnements).
- **`super_backend_editor`** consomme cette spécification **strictement en lecture seule**, provisionne automatiquement les collections persistantes et endpoints REST/CQRS, exécute les invariants et handlers JavaScript QuickJS, audite en continu la cohérence Design ↔ Backend et expose un serveur HTTP local réel accompagné d'un contrat OpenAPI 3.1.0 dynamique.
- **`super_backend`** fournit le moteur de persistance documentaire SQLite (`SqliteCollectionStore`) et le protocole de recherche paginée/filtrée SCRUD.
- **`super_designer`** / **`super_container_layout`** consomme directement le bundle exporté (`providers/`, `datasources/`, `repositories/` + `.schema.json`) pour construire les écrans connectés au backend local ou en mémoire.

---

## 2. Architecture en 2 couches et structure de l'espace de travail

`super_backend_editor` sépare strictement la **spécification Design immuable** de la **surcouche d'implémentation Backend éditable**, garantissant qu'aucun ré-import Design n'écrase le travail d'implémentation local :

```text
~/.super_backend_editor/
├── .gitignore                                 # Ignore automatiquement .local/ et *.tmp.*
├── workspace.json                             # Index global (super_backend_editor.workspace v1)
├── .local/
│   └── secrets_<domainCode>.json              # Valeurs locales de test des secrets (jamais exportées)
└── domains/
    └── <domainCode>/
        ├── design_spec.json                   # Couche 1 (lecture seule) : super_spec_forge.domain_design_spec v1
        ├── backend_overlay.json               # Couche 2 (éditable) : collections, endpoints, liaisons scripts, serveur
        ├── import_history.json                # Journal horodaté des imports et ré-imports différentiels
        ├── scripts/                           # Scripts JavaScript QuickJS (invariants, commandes, Use Cases, Sagas)
        │   ├── invariants/*.js
        │   ├── usecases/*.js
        │   └── endpoints/*.js
        ├── data/
        │   └── backend.sqlite                 # Base SQLite locale persistante gérée par super_backend
        └── chats/
            └── assistant.json                 # Historique de conversation de l'assistant IA du domaine
```

### Garanties clés de persistance (`BackendWorkspaceStore`)
- **Écritures atomiques** via fichiers temporaires renommés (`*.tmp.<n>`) et file sérialisée d'opérations disque.
- **Isolation stricte des secrets** : `DomainDesignImporter` purge systématiquement tout `encryptedValue` ou secret brut à l'import ; seules les métadonnées des clés secrètes figurent dans `design_spec.json`, tandis que les valeurs locales de test sont stockées exclusivement sous `.local/secrets_<domainCode>.json`.

---

## 3. Modes d'import et ré-import incrémental non destructif

`DomainDesignImporter` et `DomainDesignDiffEngine` prennent en charge quatre flux complémentaires :

1. **Connexion directe à un workspace `SuperSpecForge`** : lecture de `<workspace>/domains/catalog.json` (`super_spec_forge.domain_catalog`), découverte des domaines actifs et synthèse automatique des **JSON Schemas Draft 2020-12** des modèles, contrats DTO, Value Objects (Domaine prioritaire sur Shared Kernel) et entrées/sorties de Use Cases.
2. **Import de bundle portable `.domain-design.json`** : fichier autonome au format `super_spec_forge.domain_design_spec` v1 (ou collage JSON direct depuis le presse-papiers).
3. **Sélection de jalon (`DomainIterationSnapshot`)** : import d'une itération figée spécifique d'un domaine afin de stabiliser l'implémentation Backend sur une baseline donnée.
4. **Ré-import incrémental non destructif (`DomainReimportPreview`)** :
   - Calcul d'un diff granulaire en français (`added`, `modified`, `removed`, `unchanged`) sur les métadonnées du domaine, environnements, systèmes, configurations, Value Objects, contrats, Use Cases CQRS et Sagas.
   - Amorçage automatique des nouvelles collections et nouveaux endpoints CQRS/SCRUD.
   - Préservation intégrale des collections personnalisées, politiques modifiées (`softDelete`, `optimisticVersion`), routes personnalisées, scripts QuickJS et **données SQLite existantes** (les artefacts dont la source Design a été supprimée sont simplement marqués `isOrphaned: true` et signalés dans l'audit de cohérence).

---

## 4. Capacités d'exécution du studio

### Validation JSON Schema Draft 2020-12 & Value Objects (`JsonSchemaPayloadValidator`)
- Validation complète des payloads d'entités et de requêtes HTTP : types primitifs et unions, `required`, `additionalProperties`, `enum`, `const`, `pattern`, `minLength`/`maxLength`, bornes numériques (`minimum`, `maximum`, `exclusiveMinimum`, `exclusiveMaximum`, `multipleOf`), tableaux (`minItems`, `maxItems`, `uniqueItems`, `prefixItems`), combinateurs logiques (`allOf`, `anyOf`, `oneOf`, `not`), références locales `$ref` (`#/$defs/...`) et formats (`uuid`, `email`, `date`, `date-time`, `uri`).
- Résolution directe des contraintes des `ImportedValueObjectSpec` scalaires et composites avec chemins JSON précis (`$.items[0].amount`) dans les erreurs `400`.

### Politiques de collections `super_backend` (`ProvisionedBackendService`)
- **Modes de suppression (`BackendDeletionMode`)** :
  - `hardDelete` : suppression physique SQLite immédiate.
  - `softDelete` : horodatage UTC automatique du champ `deletedAt` et filtrage transparent lors des lectures/recherches standard (`includeSoftDeleted: true` pour inspecter ou restaurer).
  - `immutableArchive` : interdiction des suppressions métier (`409 immutable_collection_archive`).
- **Contrôle de concurrence (`BackendConcurrencyMode`)** :
  - `none` : dernier écrivain gagne.
  - `optimisticVersion` : initialisation `version = 1` à la création, vérification de `expectedVersion` (`If-Match` ou `X-Expected-Version` en HTTP) et incrémentation atomique à chaque mise à jour (`409 optimistic_concurrency_conflict` en cas de dérive).
- **Générateur déterministe de seeds** : production d'entités réalistes conformes aux JSON Schemas, exemples de Value Objects, expressions régulières simples et états de cycle de vie.

### Logique métier JavaScript QuickJS (`BackendQuickJsEngine`)
Exécution isolée via `flutter_js` (QuickJS) pour les invariants de modèles, commandes d'agrégat, Use Cases CQRS, Sagas et endpoints personnalisés autour du contrat `ctx` :
- `ctx.input`, `ctx.params`, `ctx.query`, `ctx.operation`
- `ctx.env(key)` : lecture fusionnée des variables en clair, surcharges d'overlay et secrets locaux `.local/`
- `ctx.collection(name).search(params) | read(id) | create(data) | update(id, patch) | delete(id)`
- `ctx.assert(condition, message)` : lève une exception métier traduite en `422 Unprocessable Entity`
- `ctx.emit(eventName, payload)` : publie un événement métier inspectable en temps réel dans le bus d'événements du domaine

### Serveur HTTP local & OpenAPI 3.1 (`BackendDomainHttpRouter` & `BackendLocalHttpServer`)
- Écoute TCP locale sur `127.0.0.1:<port>` (supporte `port: 0` éphémère pour les tests d'intégration) avec gestion CORS automatique.
- **Routes REST SCRUD** : `GET /api/<collection>` (filtres `__eq`, `__ne`, `__gt`, `__gte`, `__lt`, `__lte`, `__contains`, `__startsWith`, `__in`, `__isNull`, recherche `q`, tri `sort`/`direction`, pagination offset ou curseur), `POST`, `GET /:id`, `PUT /:id`, `PATCH /:id`, `DELETE /:id`.
- **Routes CQRS & personnalisées** : `POST /api/commands/<kebab>` et `GET /api/queries/<kebab>` exécutant le script QuickJS associé (ou un repli déclaratif intelligent si aucun script n'est encore attaché).
- **Découverte système** : `GET /api/health` et spécification dynamique **OpenAPI 3.1.0** servie sur `GET /api/openapi.json`.

### Assistant IA Gemini & Pont 1-clic `SuperDesigner`
- **`GeminiBackendEditorAiService`** : assistant contextuel en streaming SSE (`super_container_layout`) connaissant l'intégralité du domaine (Value Objects, 7 onglets hexagonaux, scénarios Given/When/Then, collections, endpoints et contrat `ctx`), capable de générer et d'appliquer en un clic des scripts QuickJS, des lots d'entités de seed et des payloads de test HTTP sans jamais exposer les secrets locaux.
- **`SuperDesignerBackendBridge`** : génération atomique et validée des fichiers `datasources/<id>.json`, `providers/<id>_search|create|read|update|delete.json`, providers CQRS et `repositories/<id>.json` + `<id>.schema.json` prêts à être ouverts dans `super_designer`.

---

## 5. Les 6 sections de l'atelier (`BackendEditorSection`)

1. **Vue d’ensemble (`overview`)** : KPIs du domaine, audit de cohérence Design ↔ Backend interactif, sélecteur d'environnement, surcharges de variables, saisie masquée des secrets `.local/` et historique des imports.
2. **Design Explorer (`designExplorer`)** : consultation fidèle en lecture seule des modèles & 7 onglets hexagonaux, contrats DTO/YAML DSL, Value Objects, Use Cases CQRS, Sagas (avec diagrammes Mermaid) et systèmes.
3. **Data Studio (`dataStudio`)** : explorateur SQLite en 3 volets, recherche/filtrage SCRUD, génération de seeds, éditeur d'entité JSON validé en direct par JSON Schema Draft 2020-12 et réglage des politiques de collection.
4. **Logique QuickJS (`businessLogic`)** : gestionnaire des scripts `scripts/*.js`, squelettes pré-remplis depuis les règles DDD, bac à sable d'exécution `ctx` et journal temps réel des Domain Events.
5. **API Playground (`apiPlayground`)** : démarrage/arrêt du serveur HTTP local, client de requêtes pré-rempli depuis les contrats, inspecteur de trafic en direct et aperçu/copie du document OpenAPI 3.1.0.
6. **Pont SuperDesigner (`superDesignerBridge`)** : aperçu et export atomique des datasources SCRUD, providers HTTP/CQRS et repositories JSON typés vers un projet `super_designer`.

---

## 6. Commandes utiles

Depuis `packages/super_backend_editor` :

```powershell
# Récupération des dépendances du package
flutter pub get

# Analyse statique stricte (0 erreur / 0 warning)
flutter analyze

# Exécution de l'ensemble des suites de tests unitaires et d'intégration
flutter test

# Lancement de l'application Desktop Windows
flutter run -d windows
```

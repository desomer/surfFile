/// Prépare un audit technique en lecture seule d'un dépôt backend et ses
/// contrats JSON multi-fichiers (`index.json`, `value-objects.json`,
/// `models-contracts.json`, `outbound-mapping.json`,
/// `usecases-orchestration.json`, `inbound-endpoints.json`) destinés à
/// pré-remplir les 5 assistants backend de l'espace Design de SuperSpecForge.
library;

import 'dart:convert';

import 'reverse_bff_audit_guide.dart';
import 'reverse_constraints_guide.dart';

/// Dossier relatif par défaut dans lequel l'IA crée les fichiers JSON d'audit
/// Reverse Design Backend.
const String defaultReverseDesignBackendOutputDirectory =
    'reverse-design-backend';

/// Normalise le chemin relatif du dossier de sortie des JSON Reverse Design Backend.
String normalizeReverseDesignBackendOutputDirectory(String outputDirectory) {
  var normalized = outputDirectory.trim().replaceAll(r'\', '/');
  while (normalized.startsWith('./')) {
    normalized = normalized.substring(2);
  }
  normalized = normalized.replaceAll(RegExp(r'^/+|/+$'), '');
  return normalized.isEmpty
      ? defaultReverseDesignBackendOutputDirectory
      : normalized;
}

/// Construit le prompt d'audit technique Reverse Design (API Backend) à confier
/// à une IA disposant d'un accès au dépôt source.
///
/// [isBff] ajoute les règles propres à un BFF ([reverseBffAuditGuide]).
String buildReverseDesignBackendPrompt({
  String repository = '',
  String revision = '',
  String outputDirectory = defaultReverseDesignBackendOutputDirectory,
  String includedPaths = '',
  String excludedPaths = '',
  String instructions = '',
  String targetDomainName = '',
  String targetDomainCode = '',
  String targetServiceName = '',
  String targetServiceCode = '',
  String reverseSpecDirectory = '',
  List<String> existingValueObjects = const <String>[],
  List<String> existingSystems = const <String>[],
  List<String> existingBoundedContexts = const <String>[],
  List<String> existingApplicationFunctions = const <String>[],
  List<String> existingContracts = const <String>[],
  List<String> specBusinessObjects = const <String>[],
  List<String> specBusinessRules = const <String>[],
  List<String> specLexiconTerms = const <String>[],
  bool isBff = false,
}) {
  final normalizedOutputDir = normalizeReverseDesignBackendOutputDirectory(
    outputDirectory,
  );
  final normalizedReverseSpecDir = reverseSpecDirectory.trim().isEmpty
      ? ''
      : normalizeReverseDesignBackendOutputDirectory(reverseSpecDirectory);
  final request = const JsonEncoder.withIndent('  ').convert(<String, Object?>{
    'repository': repository.trim(),
    'revision': revision.trim(),
    'outputDirectory': normalizedOutputDir,
    'includedPaths': includedPaths.trim(),
    'excludedPaths': excludedPaths.trim(),
    'instructions': instructions.trim(),
    if (isBff) 'auditProfile': 'bff',
    if (targetDomainName.trim().isNotEmpty)
      'targetDomainName': targetDomainName.trim(),
    if (targetDomainCode.trim().isNotEmpty)
      'targetDomainCode': targetDomainCode.trim(),
    if (targetServiceName.trim().isNotEmpty)
      'targetServiceName': targetServiceName.trim(),
    if (targetServiceCode.trim().isNotEmpty)
      'targetServiceCode': targetServiceCode.trim(),
    if (normalizedReverseSpecDir.isNotEmpty)
      'reverseSpecDirectory': normalizedReverseSpecDir,
    if (existingValueObjects.isNotEmpty)
      'existingValueObjects': existingValueObjects,
    if (existingSystems.isNotEmpty) 'existingSystems': existingSystems,
    if (existingBoundedContexts.isNotEmpty)
      'existingBoundedContexts': existingBoundedContexts,
    if (existingApplicationFunctions.isNotEmpty)
      'existingApplicationFunctions': existingApplicationFunctions,
    if (existingContracts.isNotEmpty) 'existingContracts': existingContracts,
    if (specBusinessObjects.isNotEmpty)
      'specBusinessObjects': specBusinessObjects,
    if (specBusinessRules.isNotEmpty) 'specBusinessRules': specBusinessRules,
    if (specLexiconTerms.isNotEmpty) 'specLexiconTerms': specLexiconTerms,
  });

  final reverseSpecGuidance = normalizedReverseSpecDir.isNotEmpty
      ? '\n- **Dossier Reverse Spec de référence (`$normalizedReverseSpecDir/`)** : si `$normalizedReverseSpecDir/index.json` et `$normalizedReverseSpecDir/bounded-contexts/*.json` existent dans le dépôt, tu peux les consulter comme **grille de vocabulaire métier, de systèmes/applicatifs (`systems[]`) et de périmètre Bounded Context**, mais le **code source backend reste la seule source de vérité**. Exclus toujours `$normalizedReverseSpecDir/` du périmètre audité et ne cite jamais ses JSON comme preuve d\'implémentation.'
      : '';

  final systemReuseGuidance =
      '\n- **Réutilisation stricte des `serviceCode` & nommage canonique des systèmes externes** :\n'
      '  - Pour `index.json -> services[].serviceCode` et `outbound-mapping.json -> calls[].targetService` (et `group`), **réutilise IMPÉRATIVEMENT le `serviceCode` exact** (ou `name` exact) d’un système déjà recensé dans `existingSystems` (format `serviceCode | name | kind`) ou dans `$normalizedReverseSpecDir/index.json -> systems[]` lorsqu’il correspond au système utilisé dans le code.\n'
      '  - **INTERDICTION d’inventer un nouveau nom de système tiré du nom d’une classe adapter/client** (ex. si le code contient `GcpPubSubPublisher`, `SageClient` ou `StripeAdapter` et que `existingSystems` contient `google-pubsub | Google Pub/Sub`, mets `"targetService": "google-pubsub"` — jamais `"GcpPubSub"` ; réserve `GcpPubSubPublisher` à `outboundPortName` ou `description`).\n'
      '  - Pour tout nouveau système externe ou outil open-source non présent dans `existingSystems`, utilise son **nom produit canonique** (ex. `Google Pub/Sub` / `google-pubsub`, `Google Cloud Storage` / `google-cloud-storage`, `MongoDB` / `mongodb`, `PostgreSQL` / `postgresql`, `Redis` / `redis`, `Stripe` / `stripe`, `Salesforce` / `salesforce`) et non un sigle interne variable (`GcpPubSub`, `GcpBucket`, `MongoClient`), de manière homogène entre tous les sous-agents.';

  final appFunctionsGuidance = existingApplicationFunctions.isNotEmpty
      ? '\n- **Liaison Use Cases ↔ Fonctions applicatives (`existingApplicationFunctions`)** : les fonctions et sous-fonctions applicatives déjà recensées sur l’applicatif/domaine sont fournies au format `serviceCode:capCode` (L1) ou `serviceCode:capCode/subCode` (L2). Sur chaque entrée de `usecases-orchestration.json -> useCases[]`, renseigne `"applicationFunctionCodes": [...]` avec le(s) code(s) correspondant(s) (en privilégiant la sous-fonction L2 lorsqu’elle existe) afin de lier automatiquement les Use Cases aux Fonctions applicatives lors de l’import.'
      : '';

  final hasRichContext =
      existingBoundedContexts.isNotEmpty ||
      existingContracts.isNotEmpty ||
      specBusinessObjects.isNotEmpty ||
      specBusinessRules.isNotEmpty ||
      specLexiconTerms.isNotEmpty;
  final richContextGuidance = hasRichContext
      ? '\n- **Alignement Spec ↔ Design & nommage technique anglais** :\n'
            '  - Les **`technicalName`** de `models-contracts.json` et `value-objects.json` DOIVENT **toujours être en anglais (`PascalCase` ASCII)** et refléter fidèlement les **vrais noms de classes, entités, schémas ou DTOs du code source** (ex. `Sale`, `OrderItem`, `EnhancementOrder`, `AfterSalesOfOrder`, `EmailAddress`). **NE traduis JAMAIS un `technicalName` en français** et **NE recopie JAMAIS un `technicalName` français ou hybride bilingue** issu de `specBusinessObjects` ou `existingContracts` (ex. ne génère jamais `VenteCommandeSale`, `CommandeDEnrichissementEnhancementOrder` ni `DossierSAV` si le code nomme la classe `Sale`, `EnhancementOrder` ou `AfterSalesOfOrder`).\n'
            '  - Place les libellés métier français dans `"title"` / `"name"` (ex. `"technicalName": "Sale", "title": "Vente / Commande"`), et réutilise exactement les codes `RG-xxx`, `existingBoundedContexts` et `existingValueObjects` anglais correspondants afin de faciliter la réconciliation Spec ↔ Design (`SpecOriginBaseline`). Consigne tout écart de nommage entre Spec et code dans `openQuestions`.'
      : '';

  return '''# Reverse Design — Audit API Backend & Architecture Hexagonale pour SuperSpecForge

## Mission et périmètre
Tu es Architecte Backend senior, spécialiste Architecture Hexagonale (Ports & Adapters), DDD, OpenAPI 3.0.3, GraphQL SDL et AsyncAPI 3.0.0.
Audite le code backend du dépôt cible pour reconstituer **ce qui est réellement implémenté en production** et générer les fichiers JSON structurés permettant de **pré-remplir automatiquement les 5 assistants backend** de l'espace Design de SuperSpecForge :
1. **Catalogue des Value Objects** (`$normalizedOutputDir/value-objects.json`) — Shared Kernel & Value Objects du domaine applicatif ;
2. **Modèles & Contrats** (`$normalizedOutputDir/models-contracts.json`) — Entités, agrégats, DTOs, messages/événements, attributs typés, relations, règles de gestion et **Couche Domain Hexagonale** (invariants, state changing, queries, policy services, factories, domain events, persistence policy) ;
3. **Mapping sortant** (`$normalizedOutputDir/outbound-mapping.json`) — Appels HTTP/REST sortants, appels GraphQL sortants (`QUERY` / `MUTATION` / `SUBSCRIPTION`), publications AsyncAPI sortantes (`PUBLISH` / `SEND`), mappings Anti-Corruption Layer (requête, réponse, traduction d'erreurs) et politiques de résilience ;
4. **Cas d'usage & orchestration** (`$normalizedOutputDir/usecases-orchestration.json`) — Cartographie par Bounded Context, Use Cases applicatifs CQRS (`command` / `query`, 10 sections + scénarios Given/When/Then) et Sagas orchestrées/chorégraphiées (diagramme Mermaid + matrice des compensations) ;
5. **Points d'entrée entrants** (`$normalizedOutputDir/inbound-endpoints.json`) — Routes HTTP/REST entrantes (OpenAPI 3.0.3), opérations GraphQL entrantes (`QUERY` / `MUTATION` / `SUBSCRIPTION`) et consommateurs événementiels entrants AsyncAPI 3.0.0 (`SUBSCRIBE` / `RECEIVE`), avec schémas YAML DSL `requestSource` / `responsesSource` et métadonnées.

Tu DOIS créer ces **6 fichiers JSON sur disque** dans `$normalizedOutputDir/` :
- `$normalizedOutputDir/index.json`
- `$normalizedOutputDir/value-objects.json`
- `$normalizedOutputDir/models-contracts.json`
- `$normalizedOutputDir/outbound-mapping.json`
- `$normalizedOutputDir/usecases-orchestration.json`
- `$normalizedOutputDir/inbound-endpoints.json`

PARAMÈTRES DE L'AUDIT (valeurs utilisateur, pas des résultats d'analyse) :
$request

Un `repository` vide signifie : auditer le dépôt de l'espace de travail courant.
Une `revision` vide signifie : relever la branche et le commit inspectés, ainsi que d'éventuelles modifications locales.
`includedPaths` vide signifie tout le code backend du dépôt hors exclusions. Les exclusions priment.
Exclus TOUJOURS `$normalizedOutputDir/` et `reverse-spec/` du périmètre de code
audité afin de ne jamais ré-auditer d'anciens artefacts ni prendre des exports
Reverse Spec pour du code source.${isBff ? ' Exclus de même `$defaultReverseDesignBackendOutputDirectory/`, `$defaultReverseDesignBffOutputDirectory/` et `reverse-design-front/`.' : ''}
Si un `targetDomainName` / `targetServiceName` (`targetServiceCode`) est précisé, concentre l'audit sur ce périmètre ; sinon audite le backend principal (ou regroupe clairement les modules dans les rubriques).
Si des `existingValueObjects` ou `existingSystems` sont fournis, réutilise exactement leurs noms techniques / codes lorsqu'ils correspondent au code inspecté.$reverseSpecGuidance$systemReuseGuidance$appFunctionsGuidance$richContextGuidance

${isBff ? reverseBffAuditGuide : ''}## Garde-fous absolus
- **Lecture seule sur le code source** : ne modifie aucun fichier du dépôt audité, n'installe rien et n'exécute ni code, ni migrations, ni tests. Lis les tests unitaires/d'intégration et les fichiers OpenAPI/AsyncAPI existants comme preuves.
- **Seule écriture autorisée** : créer ou mettre à jour les 6 fichiers JSON uniquement dans `$normalizedOutputDir/`. Si ton environnement interdit l'écriture sur disque, signale-le dans `audit.summary` et restitue un unique bloc JSON regroupant `audit`, `manifest`, `valueObjects`, `contracts`, `outboundCalls`, `orchestration`, `inboundEndpoints`, `openQuestions`, `evidence` (format monolithique accepté par l'importeur).
- **Scripts de contrôle** : les scripts de contrôle sont autorisés dans un dossier temporaire hors du dépôt ; ils n'exécutent jamais le code audité.
- **Aucun secret** : ne lis ni ne restitue aucun `.env`, mot de passe, clé privée, jeton API ou donnée personnelle réelle. Pour les secrets utilisés en sortie (`resilience.secretConfigKey`), ne donne que le NOM de la variable d'environnement en `UPPER_SNAKE_CASE` (ex. `STRIPE_API_KEY`).
- **Preuves & niveau de certitude (`assessment`)** : chaque élément majeur doit s'appuyer sur du code réel (fichiers/symboles cités dans `evidence` ou `evidenceRefs`, au format `chemin/fichier.ext:début-fin (Symbole)` ; SpecForge vérifie chaque preuve dans le code) et renseigner `"assessment": "observed|inferred|documentedOnly"` (`observed` = prouvé par le code inspecté, `inferred` = déduit/incomplet à confirmer, `documentedOnly` = trouvé uniquement en doc/spec OpenAPI non confirmé par le code). Ne fabrique jamais d'endpoints, de sagas ni de champs fictifs ; consigne toute incertitude dans `openQuestions`.

## Méthode d'investigation (ordre recommandé)
1. **Cadrage technique** : identifie le langage, framework (NestJS, Spring Boot, .NET, FastAPI, Go, Express, Quarkus, Symfony, Rails…), architecture réelle (Hexagonale, Clean, Layered, Modular Monolith, Microservice), points d'entrée HTTP/messaging, clients HTTP/SDK tiers, ORM/repositories et conventions de nommage.
2. **Value Objects (`value-objects.json`)** : recense les types immuables auto-validés (Email, Money, IBAN, PhoneNumber, Siret, DateRange, Currency, Address, identifiants typés ou validations répétées sur primitives). Classe en `scope: "shared"` ce qui relève d'un Shared Kernel transverse et en `scope: "domain"` ce qui est propre au métier. Extrais les contraintes réelles (regex, min/max, normalisations `trim`/`lowercase`, règles inter-champs) et les exemples issus des tests.
3. **Modèles, Contrats & Couche Domain (`models-contracts.json`)** :
   - Distingue clairement les rubriques :
     - `models` (`model`, `part`) : agrégats racines, entités métier et sous-entités ;
     - `components` (`component`) : blocs réutilisables (ex. Pagination, ErrorResponse, AddressPayload) ;
     - `dto` (`createxdto`, `updatexdto`, `xresponsedto`, `xlistitemdto`, `xquerydto`, `flatfile`) : DTOs de commandes, réponses, listes, filtres ;
     - `message` (`eventxpayloaddto`, `eventxenvelopedto`) : payloads et enveloppes d'événements/messages.
   - **Source de vérité Domaine > Persistence > DTO** : les modèles `model`/`part` doivent refléter la structure riche du **Domaine** (polymorphisme, Value Objects et invariants inclus), jamais un schéma de persistance aplati (ex. entité Mongoose/ORM plate avec champs rendus optionnels). Consigne les divergences avec le schéma BDD (aplatissement, colonnes techniques) ou avec les DTOs (variantes/champs exclus à la création ou à l'exposition) dans `description` (ou `domainLayer.persistencePolicy.consistencyNotes`) et dans `openQuestions` en cas d'ambiguïté.
   - **Polymorphisme, héritage & unions discriminées** : dès qu'un discriminateur ou une hiérarchie existe dans le code (`@Type(..., { discriminator })`, `@Schema({ discriminatorKey })`, `oneOf`, classes abstraites/scellées), n'aplatis pas tout dans une seule entité : crée un contrat `part` (ou `component` pour un DTO) pour la base commune et **un contrat `part` (ou `component`) concret par sous-type**, renseigne `"discriminator"` / `"extends"` / `"discriminatorValue"`.
   - **Complétude 1:1 des DTOs, Messages et `enum`** : inventorie **tous** les DTOs, messages et sous-objets exposés ou consommés (jamais un simple échantillon) et détaille toutes les `enumValues` réelles (promeus en Value Object `enum` si l'énumération est partagée et porte une contrainte métier).
   - **Objet parent de chaque composant** : tout `part` ou `component` doit être relié à l'objet qui le contient, par un attribut `ref` (`referenceObject`) du parent, ou par `extends` s'il s'agit d'un type de base. Un lien entre deux objets autonomes se déclare dans `relations`. Si aucun parent, aucune route ni aucun Use Case n'utilise un composant, vérifie s'il est mort dans le code et signale-le dans `openQuestions`.
   - Pour chaque `model`/`part` métier, reconstitue sa **Couche Domain Hexagonale** (`domainLayer`) à partir des méthodes de l'entité/agrégat, des services de domaine, des constructeurs/factories, des événements émis (y compris bus internes in-process) et de l'interface Repository (`persistencePolicy`).
   - Recense les règles de gestion (`businessRules`) appliquées sur le modèle.
4. **Cas d'usage & orchestration (`usecases-orchestration.json`)** :
   - Identifie chaque service applicatif / CommandHandler / QueryHandler / UseCase, qualifie-le en `command` ou `query`, relie-le à son `inboundPort`, ses `outboundPorts`, son `targetAggregate`, ses `triggerInputs`, ses `outputs`, ses `detailedProcess` étape par étape, ses `possibleErrors`, ses `emittedEvents` et ses scénarios `Given / When / Then` (issus du code et des tests).
   - **Objets utilisés (`usedObjects`, obligatoire pour chaque Use Case)** : suis le code du Use Case (handler, services appelés, repositories, mappers) et liste **tous** les objets de `models-contracts.json` qu'il manipule, avec leur `technicalName` exact et leurs accès : `input` (DTO ou message reçu), `output` (DTO ou message retourné ou publié), `read` (chargé ou consulté), `write` (créé, modifié ou supprimé). N'y mets pas seulement l'agrégat cible : cite aussi les autres modèles lus ou écrits et les `part`/`component` dont le Use Case change directement les champs. N'ajoute pas un composant simplement embarqué par un objet déjà cité : SpecForge le déduit du parent. Cette liste alimente l'onglet « Utilisé par » de chaque objet.
   - **Triggers CRON / Batchs / CLI** (`@Cron`, `nest-commander`, workers planifiés) : modélise-les comme des Use Cases (`cqrsType: "command"`) en précisant le déclencheur dans `inboundPort` (ex. `"CronScheduler (@Cron '0 2 * * *')"` ou `"CliCommand (nest-commander: reconcile-sales)"`) — ne crée pas de route HTTP fictive dans `inbound-endpoints.json`.
   - **Bus d'événements interne in-process** (`@nestjs/event-emitter` / `@OnEvent`, Spring `ApplicationEventPublisher`) : trace-les dans `domainLayer.domainEvents`, `useCases[].emittedEvents`, les Use Cases réactifs ou `sagas` (chorégraphie interne), sans les confondre avec des topics broker externes AsyncAPI.
   - Recense les Sagas / workflows multi-étapes (orchestrateurs, listeners chorégraphiés, compensations/rollbacks, outbox, DLQ) et génère leur `mermaidDiagram` (`sequenceDiagram` ou `flowchart TD`) et leur `compensationMatrix`.
5. **Mapping sortant (`outbound-mapping.json`)** :
   - Audite tous les clients HTTP (Axios, Fetch, RestTemplate, WebClient, HttpClient, Feign, Retrofit, SDK tiers), clients GraphQL (Apollo, urql, graphql-request, gql) et producteurs de messages (Kafka producer, RabbitMQ publisher, SQS/SNS, NATS, webhooks sortants).
   - **STRICTEMENT SORTANT** : utilise uniquement `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS` pour REST, `QUERY` / `MUTATION` / `SUBSCRIPTION` pour GraphQL (avec `path` = nom d'opération sans `/`, `graphqlEndpoint` optionnel défaut `/graphql`, `requestSource` en `headers:`/`arguments:` et `responsesSource` en `data:`/`errors:`) et `PUBLISH` / `SEND` pour AsyncAPI (JAMAIS `SUBSCRIBE` ni `RECEIVE`).
   - Documente le port sortant (`outboundPortName`, `outboundPortMethod`), le système externe (`group`, `targetService`), le contrat externe en YAML DSL (`requestSource`, `responsesSource`), les mappings ACL champ-à-champ (`requestMappings`, `responseMappings`), la traduction d'erreurs (`errorMappings`) et la résilience observée (`resilience` : auth, timeout, retries, backoff, circuit breaker, idempotency).
6. **Points d'entrée entrants (`inbound-endpoints.json`)** :
   - Audite tous les contrôleurs HTTP/REST de production (routes, préfixes, verbes, path/query/header/cookie/body, DTOs, guards/auth, codes HTTP retournés), resolvers/schémas GraphQL (`Query`, `Mutation`, `Subscription`) et consommateurs de bus/queues/webhooks externes entrants.
   - **Exclusions explicites** : ignore les contrôleurs de test, debug ou sandbox (ex. `PubSubTestsController`, routes `/test` ou `/debug` non exposées en production) et mentionne leur exclusion dans `coverage`.
   - **STRICTEMENT ENTRANT** : utilise uniquement `GET`, `POST`, `PUT`, `PATCH`, `DELETE`, `HEAD`, `OPTIONS` pour REST, `QUERY` / `MUTATION` / `SUBSCRIPTION` pour GraphQL et `SUBSCRIBE` / `RECEIVE` pour AsyncAPI (JAMAIS `PUBLISH` ni `SEND`).
   - Écris les schémas `requestSource` et `responsesSource` en **YAML DSL (`yaml2jsonSchemas`)** valide, en référençant uniquement des types primitifs reconnus ou des noms techniques présents dans `models-contracts.json` / `value-objects.json` (et **sans utiliser `json`** pour `body`/`payload` dès qu'un DTO ou schéma typé existe).
7. **Vérification croisée** : contrôle la validité JSON des 6 fichiers, l'exactitude des noms techniques ASCII, la couverture 1:1 de tous les types nommés référencés dans `inbound-endpoints.json` et `outbound-mapping.json`, la cohérence des références (`valueObject`, `referenceObject`, `requestDomainModel`, `responseDomainModel`, types DSL, `usedObjects` de chaque Use Case), l'absence de `json` abusif, l'absence de verbes interdits, la présence d'une `description` sur chaque champ (compte et corrige ceux qui n'en ont pas) et les compteurs du `manifest`.

## Organisation en sous-agents (si disponible)
Travaille idéalement en équipe d'agents parallèles après cadrage :
1. **Coordinateur** : réalise l'étape 1 (cartographie technique, périmètre, noms techniques réservés), prépare `$normalizedOutputDir/` puis délègue.
2. **Agent Value Objects & Modèles/Contrats** : écrit `value-objects.json` et `models-contracts.json`.
3. **Agent Cas d'usage & Orchestration** : écrit `usecases-orchestration.json`.
4. **Agent Mapping sortant & ACL** : écrit `outbound-mapping.json`.
5. **Agent Points d'entrée entrants** : écrit `inbound-endpoints.json`.
6. **Agent Vérificateur** : vérifie tous les JSON, le YAML DSL, les références croisées, puis le coordinateur écrit `index.json` final et rend un compte-rendu synthétique dans le chat (sans recopier le contenu intégral des JSON).
Si ton environnement ne supporte pas les sous-agents, exécute ces rôles séquentiellement dans l'ordre 1 → 2 → 3 → 4 → 5 → 6 et signale-le dans `audit.summary`.

## Règles strictes de typage & DSL YAML (`yaml2jsonSchemas`)
- **Identifiants techniques (`technicalName`, noms d'attributs, `group`)** : **en anglais uniquement** (noms réels des classes, entités, DTOs et champs observés dans le code — jamais traduits en français ni concaténés avec un libellé français), ASCII strict `^[A-Za-z_][A-Za-z0-9_-]*\$` (aucun accent, aucun espace, aucun `.` ni `[]`). Utilise `PascalCase` pour `technicalName` (ex. `Order`, `Sale`, `CreateOrderDto`, `EmailAddress`) et `camelCase` ou `snake_case` pour les champs. Place le libellé métier français dans `"title"` / `"name"`.
- **Versions** : toujours au format SemVer strict `x.y.z` (ex. `"1.0.0"` ou `"0.0.1"`).
- **Types d'attributs (`BusinessAttributeType`)** : UNIQUEMENT parmi `"string"`, `"int"`, `"number"`, `"bool"`, `"date"`, `"datetime"`, `"uuid"`, `"email"`, `"url"`, `"enum"`, `"ref"`, `"vo"`, `"object"`, `"json"`.
- **Contraintes & booléen tableau sur `attributes[]` / `fields[]`** : utilise `"isArray"` (`true|false`, pas `"array"`), `"schemaConstraints": { ... }` pour les contraintes structurées JSON Schema (liste complète ci-dessous), `"defaultValue"` (chaîne) pour la valeur par défaut et `"constraints"` UNIQUEMENT comme chaîne de texte libre (JAMAIS un objet JSON `{...}`).
- **Description obligatoire de chaque champ** : tout élément de `attributes[]`, `fields[]` et `children[]` porte une `"description"` métier en une phrase. Cherche-la dans cet ordre : décorateur ou schéma (`@ApiProperty({ description, example })`, Zod, OpenAPI), JSDoc ou commentaire, DTO homologue de la même classe, libellé ou message d'erreur, puis usage dans le code. Une description déduite de l'usage commence par `[Inféré]`. Ne paraphrase pas le nom du champ : si le sens reste inconnu, laisse `""` et ouvre une question. Reprends les exemples du code dans `"schemaConstraints": {"examples": [...]}`.
- **Interdiction du type fourre-tout `json`** : n'utilise **`json`** (en `BusinessAttributeType` comme dans `requestSource`/`responsesSource`) que pour les payloads véritablement dynamiques et non typés (`Record<string, unknown>`, `Map<String, dynamic>`, `Schema.Types.Mixed`, `JsonNode`). Tout objet typé par une classe/interface dans le code DOIT être déplié via **`ref`** (`referenceObject` vers un `part`/`component`) ou **`object`** avec **`children`** — jamais résumé en `json` pour compacter le fichier.
- **Complétude 1:1 des types référencés** : tout type nommé référencé dans `inbound-endpoints.json` ou `outbound-mapping.json` (`requestSource`, `responsesSource`, `requestDomainModel`, `responseDomainModel`) DOIT exister dans `models-contracts.json` (ou `value-objects.json`) avec tous ses champs typés, propres ou hérités via `extends`, et aucune route REST/GraphQL/AsyncAPI ne doit utiliser `json` pour son `body`/`payload` si un DTO ou schéma existe dans le code.
- **Types de contrats (`contractType`)** : UNIQUEMENT parmi `"model"`, `"part"`, `"component"`, `"createxdto"`, `"updatexdto"`, `"xresponsedto"`, `"xlistitemdto"`, `"xquerydto"`, `"eventxpayloaddto"`, `"eventxenvelopedto"`, `"flatfile"`.
- **Rubriques de contrats (`group`)** : `"models"`, `"components"`, `"dto"`, `"message"` (ou nom ASCII snake_case).
- **Syntaxe YAML DSL dans `requestSource` / `responsesSource`** :
  - Aucun espace dans `path` (ex. `/api/v1/orders/{orderId:uuid}?status:string&limit:int=20`, ou canal AsyncAPI `orders.{orderId:uuid}.created`).
  - Suffixes DSL : `!` = requis, `?` = nullable, `[]` = tableau (ex. `items[]: OrderLine!`, `email: EmailAddress!`, `status: enum(draft, confirmed, canceled)!`).
  - Types primitifs autorisés dans le YAML DSL : `string`, `int`, `integer`, `number`, `float`, `double`, `decimal`, `bool`, `boolean`, `uuid`, `email`, `url`, `uri`, `date`, `datetime`, `time`, `json`, `any`, `enum(...)`.
  - Tout autre type utilisé dans le YAML DSL DOIT être défini comme `technicalName` dans `models-contracts.json` ou `value-objects.json` !
  - REST `requestSource` utilise les sections racines `path:`, `query:`, `header:`, `cookie:`, `body:`.
  - REST `responsesSource` utilise des codes statut HTTP numériques (`200:`, `201:`, `204:`, `400:`, `401:`, `403:`, `404:`, `409:`, `422:`, `500:`) ou des plages OpenAPI (`4XX:`, `5XX:`).
  - AsyncAPI `requestSource` utilise `parameters:`, `headers:`, `payload:`.
  - AsyncAPI Inbound `responsesSource` utilise `reply:`, `dlq:`.
  - AsyncAPI Outbound `responsesSource` utilise `ack:`, `dlq:`.

### Contraintes d'attributs

$reverseSchemaConstraintsGuide
Ces contraintes s'appliquent à `attributes[]`, `fields[]`, `children[]` et aux Value
Objects. Une contrainte portée par un Value Object n'est pas répétée sur les champs
qui le référencent.

### Règles d'unicité et de fidélité (bloquantes)

STRUCTURE
- Un nom = une seule propriété. Dans un contrat, aucun nom ne figure à la fois dans
  `attributes` et `relations`, ni deux fois dans la même liste (y compris `children` et `fields`).
- Champ réellement présent dans la classe → `attributes` (`type: "ref"` + `referenceObject`,
  `isArray` si liste). Ne crée PAS de relation équivalente.
- `relations` = uniquement les références logiques par identifiant, sans attribut `ref`.
  Toujours `required: false`. Jamais de relation d'héritage : `extends` suffit.
- Cycle de vie : `lifecycleStates` en objets et `lifecycleTransitions` (`fromState` et `toState`
  citent un `name` de `lifecycleStates`), d'après chaque écriture du statut dans le code.
  `isTerminal: true` seulement si une garde ou une exception interdit d'en sortir ; cherche-la dans
  les méthodes de vérification du modèle (`checkIsStillUpdatable`, `assertCanChange`…). Vérifie que
  toute valeur de l'énumération qui est un vrai état figure dans la liste.
- Héritage : avec `extends`, ne déclare que les champs ajoutés ou redéfinis, jamais les champs
  hérités. `attributes: []` est valide si la sous-classe n'ajoute rien. `targetAttributes`,
  `relatedAttributes`, `payloadFields` et `discriminator.propertyName` peuvent citer un champ hérité.
- DSL : un tableau racine s'écrit `200: Type[]!` ou `body: Type[]!`.
- Base de données : à décrire dans `persistencePolicy`, jamais dans `outbound-mapping.json`.
- Règle absente de `specBusinessRules` : code `RG-<CONTEXTE>-NNN`, sans réutiliser un code existant.

FIDÉLITÉ AU CODE
- Format ou enum d'un paramètre : seulement si un validateur le contrôle vraiment. Sinon, type
  simple et écart noté dans `constraints`.
- Valeur dite « constante » : vérifie qu'aucune condition ne la fait varier (ternaire, option).
- `possibleErrors` : suis chaque appel jusqu'au client ou repository. Liste les erreurs renvoyées,
  et signale celles qui sont ignorées ou seulement journalisées.
- Règle de gestion : vérifie séparément la création et la modification.
- Bibliothèque absente du dépôt : `assessment: "inferred"` + question ouverte.

EXHAUSTIVITÉ
- Compte dans le code les routes, cas d'usage, appels sortants, DTO et enums, puis compare aux JSON.
  Tout écart est corrigé ou justifié dans `coverage`.
- Code mort : exclu des contrats, mais listé dans `coverage`.
- `openQuestions` : fusionne les doublons et trie par gravité (sécurité, perte de données,
  métier, documentation).

VÉRIFICATION AVANT DE CONCLURE
1. Contrôle par script : JSON valide, noms uniques, `required` sans doublon, références résolues,
   preuves existantes, compteurs exacts.
2. Relecture indépendante des JSON face au code, par des sous-agents qui n'ont pas écrit les fichiers.
3. Chaque écart est confirmé dans le code, corrigé, puis le script est relancé.
Le compte-rendu indique ce qui n'a pas été vérifié.

---

## Contrats JSON exacts des 6 fichiers à créer

### 1. `$normalizedOutputDir/index.json`
```json
{
  "format": "super_spec_forge.reverse_design_backend.index",
  "schemaVersion": "1.0",
  "audit": {
    "repository": "nom-ou-chemin-du-depot",
    "revision": "main@abc1234",
    "generatedAt": "2026-01-01T00:00:00Z",
    "status": "complete|partial",
    "detectedTechStack": "TypeScript / NestJS 10 / Prisma / PostgreSQL / Kafka",
    "detectedArchitecture": "Architecture Hexagonale (Ports & Adapters)",
    "suggestedDomainName": "Gestion des commandes",
    "suggestedDomainCode": "order-management",
    "summary": "Synthèse factuelle de l'audit backend, périmètre inspecté et limites éventuelles.",
    "nextSteps": []
  },
  "manifest": {
    "valueObjectsFile": "value-objects.json",
    "modelsContractsFile": "models-contracts.json",
    "outboundMappingFile": "outbound-mapping.json",
    "useCasesOrchestrationFile": "usecases-orchestration.json",
    "inboundEndpointsFile": "inbound-endpoints.json",
    "counts": {
      "valueObjects": 0,
      "contracts": 0,
      "outboundCalls": 0,
      "useCases": 0,
      "sagas": 0,
      "inboundEndpoints": 0
    }
  },
  "services": [
    {
      "serviceCode": "orders-api",
      "name": "Orders API",
      "kind": "microservice|monolith|bff|worker",
      "description": "Responsabilité du service backend audité",
      "baseUrl": "/api/v1"
    }
  ],
  "coverage": [
    {
      "area": "src/orders",
      "status": "inspected|partial|not_inspected",
      "notes": "Contrôleurs, use cases, entités et adaptateurs HTTP inspectés"
    }
  ],
  "openQuestions": [
    {
      "id": "oq_001",
      "question": "Question factuelle ouverte sur une ambiguïté ou zone non prouvée",
      "impact": "Impact sur la conception",
      "context": "Fichier ou module concerné",
      "evidenceRefs": ["src/orders/order.service.ts:42"]
    }
  ],
  "evidence": [
    {
      "id": "ev_001",
      "path": "src/orders/order.controller.ts",
      "symbol": "OrderController.create",
      "summary": "Déclare POST /api/v1/orders avec guard JwtAuthGuard"
    }
  ]
}
```

### 2. `$normalizedOutputDir/value-objects.json`
```json
{
  "format": "super_spec_forge.reverse_design_backend.value_objects",
  "schemaVersion": "1.0",
  "valueObjects": [
    {
      "id": "vo_email_address",
      "scope": "shared|domain",
      "technicalName": "EmailAddress",
      "name": "Adresse email",
      "description": "Adresse email normalisée et validée RFC 5322.",
      "category": "Identité|Contact|Finance|Temps|Localisation|Mesure|Métier",
      "version": "1.0.0",
      "kind": "scalar|composite",
      "primitiveType": "string|int|number|bool|date|datetime|uuid|email|url|enum",
      "enumValues": [],
      "schemaConstraints": {
        "minLength": 5,
        "maxLength": 254,
        "format": "email",
        "pattern": "^[^@\\\\s]+@[^@\\\\s]+\\\\.[^@\\\\s]+\$"
      },
      "normalizationRules": ["trim", "lowercase"],
      "constraints": "Immuable, comparé en minuscules.",
      "fields": [
        {
          "name": "amount",
          "type": "number",
          "required": true,
          "description": "Obligatoire uniquement si kind == composite"
        }
      ],
      "crossFieldRules": ["amount >= 0 (uniquement si kind == composite)"],
      "examples": [
        {
          "value": "alice@example.com",
          "isValid": true,
          "reason": "Cas nominal"
        },
        {
          "value": "not-an-email",
          "isValid": false,
          "reason": "Format email invalide"
        }
      ],
      "assessment": "observed|inferred|documentedOnly",
      "evidenceRefs": ["src/shared/domain/email-address.vo.ts"]
    }
  ]
}
```
Règles pour `value-objects.json` :
- Si `kind == "scalar"`, `fields` doit être `[]` et `primitiveType` renseigné.
- Si `kind == "composite"`, `fields` DOIT contenir au moins 1 champ valide (`BusinessAttribute`), sans cycle entre Value Objects composites.

### 3. `$normalizedOutputDir/models-contracts.json`
```json
{
  "format": "super_spec_forge.reverse_design_backend.models_contracts",
  "schemaVersion": "1.0",
  "contracts": [
    {
      "group": "models|components|dto|message",
      "contractType": "model|part|component|createxdto|updatexdto|xresponsedto|xlistitemdto|xquerydto|eventxpayloaddto|eventxenvelopedto|flatfile",
      "technicalName": "Order",
      "title": "Commande client",
      "version": "1.0.0",
      "description": "Agrégat racine représentant une commande client.",
      "isAggregateRoot": true,
      "lifecycleStates": [
        {"name": "draft", "label": "Brouillon", "description": "En cours de saisie.", "isInitial": true, "isTerminal": false},
        {"name": "confirmed", "label": "Confirmée", "description": "Validée par le client.", "isInitial": false, "isTerminal": false},
        {"name": "canceled", "label": "Annulée", "description": "Plus aucune modification possible.", "isInitial": false, "isTerminal": true}
      ],
      "lifecycleTransitions": [
        {"fromState": "draft", "toState": "confirmed", "trigger": "Confirmer la commande", "guardSummary": "Au moins une ligne"},
        {"fromState": "confirmed", "toState": "canceled", "trigger": "Annuler la commande", "guardSummary": "Commande non expédiée"}
      ],
      "extends": "BaseOrder (optionnel si sous-type d'un modèle polymorphe)",
      "discriminatorValue": "STANDARD (optionnel si sous-type discriminé)",
      "discriminator": {
        "propertyName": "kind",
        "mapping": {
          "CARD": "CardItem",
          "SUBSIDY": "SubsidyItem"
        }
      },
      "attributes": [
        {
          "name": "id",
          "type": "uuid",
          "required": true,
          "unique": true,
          "description": "Identifiant unique de la commande"
        },
        {
          "name": "customerEmail",
          "type": "vo",
          "valueObject": "EmailAddress",
          "required": true,
          "description": "Email du client"
        },
        {
          "name": "lines",
          "type": "ref",
          "referenceObject": "OrderLine",
          "isArray": true,
          "required": true,
          "description": "Lignes de commande"
        },
        {
          "name": "status",
          "type": "enum",
          "enumValues": ["draft", "confirmed", "paid", "shipped", "canceled"],
          "required": true
        },
        {
          "name": "shippingAddress",
          "type": "object",
          "required": false,
          "children": [
            { "name": "street", "type": "string", "required": true },
            { "name": "city", "type": "string", "required": true },
            { "name": "postalCode", "type": "string", "required": true }
          ]
        }
      ],
      "relations": [
        {
          "name": "customer",
          "targetObject": "Customer",
          "cardinality": "0:1",
          "required": false,
          "description": "Référence logique via customerId"
        }
      ],
      "businessRules": [
        {
          "code": "RG-001",
          "title": "Commande confirmée non vide",
          "category": "validation|calculation|authorization|workflow|integrity|compliance",
          "trigger": "Lors de la confirmation d'une commande",
          "condition": "Si la commande ne contient aucune ligne",
          "effect": "Refuser la transition avec EmptyOrderError",
          "targetAttributes": ["lines", "status"],
          "description": "Une commande confirmée doit contenir au moins une ligne."
        }
      ],
      "domainLayer": {
        "invariants": [
          {
            "code": "INV-001",
            "title": "Montant total strictement positif",
            "rules": ["totalAmount > 0 dès que status != draft"],
            "associatedMethods": ["assertPositiveTotal()"],
            "relatedAttributes": ["totalAmount", "status"],
            "description": "Garantit la cohérence financière de la commande."
          }
        ],
        "stateChanges": [
          {
            "name": "confirm",
            "title": "Confirmer la commande",
            "rules": ["Autorisé uniquement depuis draft", "Au moins une ligne requise"],
            "associatedMethods": ["confirm(confirmedAt: DateTime): void"],
            "fromStates": ["draft"],
            "toState": "confirmed",
            "emittedEvents": ["OrderConfirmedEvent"],
            "domainErrors": ["EmptyOrderError", "InvalidOrderStateTransitionError"],
            "relatedAttributes": ["status", "lines"]
          }
        ],
        "queries": [
          {
            "name": "isCancelable",
            "title": "Vérifier l'annulabilité",
            "returnType": "bool",
            "rules": ["Vrai tant que la commande n'est pas expédiée ni annulée"],
            "associatedMethods": ["isCancelable(): bool"],
            "relatedAttributes": ["status"]
          }
        ],
        "policyServices": [
          {
            "name": "OrderPricingPolicy",
            "title": "Politique de calcul de remise",
            "associatedMethods": ["computeDiscount(order: Order): Money"],
            "collaborators": ["CustomerTier"],
            "rules": ["Applique 10% au-delà de 500 EUR"]
          }
        ],
        "factories": [
          {
            "name": "createDraft",
            "title": "Créer une commande brouillon",
            "associatedMethods": ["Order.createDraft(customerEmail: EmailAddress): Order"],
            "initialState": "draft",
            "emittedEvents": ["OrderCreatedEvent"]
          }
        ],
        "domainEvents": [
          {
            "name": "OrderConfirmedEvent",
            "title": "Commande confirmée",
            "trigger": "confirm",
            "payloadFields": ["id", "customerEmail", "status"],
            "contractEntryRef": "OrderConfirmedPayload"
          }
        ],
        "persistencePolicy": {
          "repositoryPortName": "OrderRepository",
          "aggregateBoundary": "Order + OrderLine sauvegardés dans une même transaction",
          "concurrencyStrategy": "optimisticVersion|pessimisticLock|appendOnly|none",
          "deletionStrategy": "softDelete|hardDelete|immutableArchive",
          "consistencyNotes": "Version incrémentée à chaque écriture",
          "rules": ["Index unique sur orderNumber"],
          "portMethods": [
            {
              "name": "findById",
              "title": "Charger une commande par identifiant",
              "category": "crud|verification|search|pagination|aggregate|transaction|statistics|batch|uniquenessRule|searchIndexRule|persistenceRule",
              "associatedMethods": ["findById(id: UUID): Promise<Order | null>"],
              "rules": ["Charge l'agrégat complet avec ses lignes"]
            }
          ]
        }
      },
      "assessment": "observed|inferred|documentedOnly",
      "evidenceRefs": ["src/orders/domain/order.entity.ts"]
    }
  ]
}
```
Note : `domainLayer` n'est renseigné que pour les entrées `model` / `part` ; omettre ou mettre `null` sur les DTOs/messages purs.
Règles strictes pour `models-contracts.json` (pièges fréquents à éviter) :
- **`domainLayer` : CHAQUE entrée** de `invariants`, `stateChanges`, `queries`, `policyServices`, `factories`, `domainEvents` et `persistencePolicy.portMethods` **DOIT être un OBJET JSON `{ ... }`** conforme au schéma ci-dessus — **JAMAIS** un tableau de chaînes simples `["..."]`.
- **`businessRules`** : tableau d'**OBJETS JSON** (`{ "code": "RG-001", "title": "...", ... }`) — **JAMAIS** un tableau de chaînes `["RG-001"]`.
- **Noms de clés exacts** : utilise `"title"` sur le contrat (pas `"displayName"`), `"valueObject"` sur les attributs `type: "vo"` (pas `"voRef"`), et `"referenceObject"` sur les attributs `type: "ref"` (pas `"refTarget"`).
- Dans `value-objects.json` : utilise `"name"` (pas `"displayName"`), `"constraints"` (chaîne) et `"normalizationRules"` (tableau) plutôt que `"validationRules"`, et renseigne `"scope": "shared"` ou `"domain"`.

### 4. `$normalizedOutputDir/outbound-mapping.json`
```json
{
  "format": "super_spec_forge.reverse_design_backend.outbound_mapping",
  "schemaVersion": "1.0",
  "calls": [
    {
      "group": "stripe",
      "method": "GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|QUERY|MUTATION|SUBSCRIPTION|PUBLISH|SEND",
      "path": "/v1/payment_intents",
      "graphqlEndpoint": "/graphql (uniquement pour QUERY/MUTATION/SUBSCRIPTION)",
      "title": "Créer une intention de paiement Stripe",
      "operationId": "createStripePaymentIntent",
      "description": "Implémente PaymentGatewayPort.createIntent via Stripe API.",
      "version": "1.0.0",
      "tags": ["payments", "stripe"],
      "targetService": "stripe-ext",
      "outboundPortName": "PaymentGatewayPort",
      "outboundPortMethod": "createIntent",
      "requestDomainModel": "Order",
      "responseDomainModel": "Payment",
      "linkedUseCaseCodes": ["UC-001"],
      "linkedSagaCodes": [],
      "linkedBusinessRuleCodes": ["RG-001"],
      "asyncProtocol": "",
      "messageName": "",
      "contentType": "application/json",
      "correlationId": "",
      "requestSource": "path:\\nquery:\\nheader:\\n  Idempotency-Key: string!\\ncookie:\\nbody:\\n  amount_cents: int!\\n  currency: string!\\n  customer_email: email?\\n",
      "responsesSource": "200:\\n  id: string!\\n  status: enum(requires_payment_method, succeeded, canceled)!\\n402:\\n  code: string!\\n  message: string!\\n",
      "requestMappings": [
        {
          "sourceKind": "domainField|constant|envSecret|context",
          "sourcePath": "totalAmount",
          "targetPath": "body.amount_cents",
          "transformKind": "direct|rename|formula|enumMap|dateFormat",
          "transformExpression": "(totalAmount * 100).round()",
          "enumMappings": {},
          "notes": "Conversion EUR vers centimes"
        }
      ],
      "responseMappings": [
        {
          "sourceKind": "domainField",
          "sourcePath": "200.id",
          "targetPath": "externalPaymentId",
          "transformKind": "rename",
          "notes": "Stocke l'identifiant PaymentIntent Stripe"
        }
      ],
      "errorMappings": [
        {
          "externalStatusOrCode": "402",
          "domainErrorName": "PaymentDeclinedError",
          "retryable": false,
          "fallbackStrategy": "Retourner refus paiement au client",
          "description": "Carte refusée par la banque"
        }
      ],
      "resilience": {
        "authScheme": "none|bearerAuth|apiKey|oauth2ClientCredentials|basicAuth|mtls|hmacSignature",
        "authHeaderOrParam": "Authorization",
        "secretConfigKey": "STRIPE_SECRET_KEY",
        "timeoutMs": 5000,
        "maxRetries": 2,
        "backoffStrategy": "none|fixed|linear|exponential|exponentialWithJitter",
        "circuitBreakerEnabled": true,
        "failureThreshold": 5,
        "idempotencyKeySource": "Order.id"
      },
      "assessment": "observed|inferred|documentedOnly",
      "evidenceRefs": ["src/payments/infra/stripe-payment.adapter.ts"]
    }
  ]
}
```
Règles pour `outbound-mapping.json` :
- **Noms de clés exacts (OBLIGATOIRE)** :
  - Dans `requestMappings` et `responseMappings` : utilise impérativement `"sourcePath"` et `"targetPath"` (**JAMAIS** `"sourceField"` ni `"targetField"`), ainsi que `"transformKind"` + `"transformExpression"` (pas `"transformation"`).
  - Dans `errorMappings` : utilise impérativement `"externalStatusOrCode"` (**JAMAIS** `"externalError"`), ainsi que `"domainErrorName"` et/ou `"fallbackStrategy"`.
- `resilience.timeoutMs` : `0` si aucun timeout n'est configuré dans le code, sinon un entier entre `50` et `600000`.
- `resilience.failureThreshold` : `0` si `circuitBreakerEnabled == false`, sinon un entier entre `1` et `1000`.
- `errorMappings` : renseigne `domainErrorName` ou `fallbackStrategy` (si le code externe est absorbé par un repli idempotent).
- `linkedUseCaseCodes` / `linkedBusinessRuleCodes` (optionnels mais recommandés) : liste les codes exacts des Use Cases (`UC-xxx` présents dans `usecases-orchestration.json`) et des règles de gestion (`RG-xxx` présentes dans `models-contracts.json` ou `specBusinessRules`) qui invoquent ou contraignent cet appel sortant.
- `linkedSagaCodes` (optionnel) : codes exacts des Sagas (`SAGA-xxx` présentes dans `usecases-orchestration.json`) dont cet appel sortant est une étape ou une compensation. Laisse `[]` si aucune Saga n'est prouvée par le code.
- Le DSL Mapping sortant n'autorise qu'une entrée par couple `(method, path)` : si plusieurs méthodes de port appellent exactement la même route externe, consolide leurs champs et règles ACL dans une unique entrée ou documente les variantes dans `description` et `requestMappings`.

### 5. `$normalizedOutputDir/usecases-orchestration.json`
```json
{
  "format": "super_spec_forge.reverse_design_backend.usecases_orchestration",
  "schemaVersion": "1.0",
  "cartography": [
    {
      "boundedContext": "Commandes",
      "description": "Cycle de vie des commandes clients",
      "useCaseCodes": ["UC-001", "UC-002"],
      "sagaCodes": ["SAGA-001"],
      "notes": "CQRS léger avec publication outbox"
    }
  ],
  "useCases": [
    {
      "code": "UC-001",
      "name": "ConfirmOrder",
      "title": "Confirmer une commande client",
      "version": "1.0.0",
      "boundedContext": "Commandes",
      "cqrsType": "command|query",
      "targetAggregate": "Order",
      "businessGoal": "Valider une commande brouillon et déclencher le paiement.",
      "triggerInputs": [
        {
          "name": "orderId",
          "type": "uuid",
          "required": true,
          "constraints": "Commande existante au statut draft",
          "description": "Identifiant de la commande"
        }
      ],
      "businessRules": ["RG-001 : La commande doit contenir au moins une ligne."],
      "inboundPort": "ConfirmOrderUseCase",
      "outboundPorts": ["OrderRepository", "PaymentGatewayPort", "DomainEventBus"],
      "emittedEvents": ["OrderConfirmedEvent"],
      "detailedProcess": [
        "1. Charger l'agrégat Order via OrderRepository.findById(orderId).",
        "2. Vérifier l'existence et appeler order.confirm(now).",
        "3. Persister la commande et publier OrderConfirmedEvent."
      ],
      "outputs": [
        {
          "name": "orderId",
          "type": "uuid",
          "required": true
        },
        {
          "name": "status",
          "type": "string",
          "required": true
        }
      ],
      "possibleErrors": ["OrderNotFoundError", "EmptyOrderError", "InvalidOrderStateTransitionError"],
      "scenarios": [
        {
          "name": "Nominal : confirmation d'une commande brouillon valide",
          "isNominal": true,
          "given": ["Une commande brouillon avec 2 lignes"],
          "when": ["ConfirmOrder est exécuté"],
          "then": ["La commande passe au statut confirmed", "OrderConfirmedEvent est publié"]
        }
      ],
      "acceptanceCriteria": ["Idempotent en cas de double soumission sur une commande déjà confirmée"],
      "nonGoals": ["Ne déclenche pas l'expédition physique"],
      "concurrencyAndIdempotency": "Verrouillage optimiste sur Order.version + clé d'idempotence",
      "applicationFunctionCodes": ["orders-api:manage-orders/confirm-order"],
      "linkedSpecRefs": ["RG-001"],
      "usedObjects": [
        {"object": "Order", "access": ["read", "write"]},
        {"object": "OrderConfirmedPayload", "access": ["output"]}
      ],
      "assessment": "observed|inferred|documentedOnly",
      "evidenceRefs": ["src/orders/application/confirm-order.usecase.ts"]
    }
  ],
  "sagas": [
    {
      "code": "SAGA-001",
      "name": "OrderFulfillmentSaga",
      "title": "Orchestration paiement et réservation de stock",
      "version": "1.0.0",
      "boundedContexts": ["Commandes", "Paiement", "Stock"],
      "coordinationMode": "orchestration|choreography",
      "triggerEventOrCommand": "OrderConfirmedEvent",
      "correlationKey": "orderId",
      "failureRecoveryStrategy": "Compensation inverse puis DLQ après 3 tentatives",
      "mermaidDiagram": "sequenceDiagram\\n  participant O as Orders\\n  participant S as Stock\\n  participant P as Payment\\n  O->>S: ReserveStock\\n  S-->>O: StockReserved\\n  O->>P: ChargePayment\\n",
      "compensationMatrix": [
        {
          "step": "1. Réservation stock",
          "nominalAction": "ReserveStock",
          "compensationAction": "ReleaseStock",
          "rollbackTrigger": "PaymentDeclinedEvent",
          "criticality": "critical|high|medium|low",
          "idempotent": true,
          "retryable": true,
          "timeout": "5s"
        }
      ],
      "assessment": "observed|inferred|documentedOnly",
      "evidenceRefs": ["src/orders/application/order-fulfillment.saga.ts"]
    }
  ]
}
```

### 6. `$normalizedOutputDir/inbound-endpoints.json`
```json
{
  "format": "super_spec_forge.reverse_design_backend.inbound_endpoints",
  "schemaVersion": "1.0",
  "endpoints": [
    {
      "group": "orders",
      "method": "GET|POST|PUT|PATCH|DELETE|HEAD|OPTIONS|QUERY|MUTATION|SUBSCRIPTION|SUBSCRIBE|RECEIVE",
      "path": "/api/v1/orders/{orderId:uuid}/confirm",
      "graphqlEndpoint": "/graphql (uniquement pour QUERY/MUTATION/SUBSCRIPTION)",
      "title": "Confirmer une commande",
      "operationId": "confirmOrder",
      "description": "Expose le Use Case UC-001 (ConfirmOrder).",
      "version": "1.0.0",
      "deprecated": false,
      "security": "public|bearerAuth|apiKey|oauth2|basicAuth",
      "tags": ["orders"],
      "linkedUseCaseCodes": ["UC-001"],
      "linkedSagaCodes": [],
      "linkedBusinessRuleCodes": ["RG-001"],
      "asyncProtocol": "",
      "messageName": "",
      "contentType": "application/json",
      "correlationId": "",
      "requestSource": "path:\\n  orderId: uuid!\\nquery:\\nheader:\\n  Idempotency-Key: string?\\ncookie:\\nbody:\\n",
      "responsesSource": "200:\\n  orderId: uuid!\\n  status: string!\\n404:\\n  code: string!\\n  message: string!\\n422:\\n  code: string!\\n  message: string!\\n",
      "requestPropertyMeta": {
        "path.orderId": {
          "description": "Identifiant UUID de la commande à confirmer",
          "example": "550e8400-e29b-41d4-a716-446655440000",
          "format": "uuid"
        }
      },
      "responsePropertyMeta": {
        "200.status": {
          "description": "Nouveau statut de la commande",
          "example": "confirmed"
        }
      },
      "assessment": "observed|inferred|documentedOnly",
      "evidenceRefs": ["src/orders/infra/http/order.controller.ts"]
    }
  ]
}
```
Règles strictes pour `usecases-orchestration.json` et `inbound-endpoints.json` :
- Dans `usecases-orchestration.json` :
  - `cartography[].useCaseCodes` et `sagaCodes` (pas `useCaseIds`) ;
  - `useCases[].triggerInputs` et `outputs` sont des **TABLEAUX d'objets** `[{ "name": "...", "type": "...", "required": true }]` (**JAMAIS** un objet clé/valeur `{ "field": "type" }`) ;
  - `sagas[].boundedContexts` est un **TABLEAU de chaînes** `["..."]` (pas une chaîne singulière `"boundedContext"`).
- Dans `inbound-endpoints.json` :
  - Utilise `"title"` et `"description"` (pas `"name"` ni `"summary"`).
  - `"security"` DOIT être une **CHAÎNE simple** parmi `"public"`, `"bearerAuth"`, `"apiKey"`, `"oauth2"`, `"basicAuth"` (**JAMAIS** un objet `{ "type": ... }`).
  - `linkedUseCaseCodes` / `linkedBusinessRuleCodes` (optionnels mais recommandés) : liste les codes exacts des Use Cases (`UC-xxx`) déclenchés par cet endpoint et des règles de gestion (`RG-xxx`) associées.
  - `linkedSagaCodes` (optionnel) : codes exacts des Sagas (`SAGA-xxx`) que cet endpoint déclenche (commande initiale ou événement consommé). Laisse `[]` si aucune Saga n'est concernée.

Commence l'investigation du dépôt en lecture seule, écris les 6 fichiers JSON dans `$normalizedOutputDir/`, vérifie leur cohérence croisée (y compris que chaque `domainLayer.*`, `businessRules`, `requestMappings`, `responseMappings`, `errorMappings`, `triggerInputs`, `outputs` et `security` respecte exactement les types et noms de clés ci-dessus), puis rends un compte-rendu synthétique (fichiers créés, compteurs par assistant, points d'attention et questions ouvertes).
''';
}

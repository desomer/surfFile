/// Consignes propres à l'audit d'un **BFF** (Backend For Frontend), insérées
/// dans le prompt Reverse Design — API Backend ([reverseBffAuditGuide]).
///
/// Le format des 6 fichiers JSON et l'import restent ceux d'un service
/// classique : seules changent les règles de lecture et de classement.
library;

/// Dossier de sortie par défaut d'un audit BFF, distinct de celui des
/// microservices pour ne pas écraser leur audit dans un monorepo.
const String defaultReverseDesignBffOutputDirectory = 'reverse-design-bff';

/// Règles d'audit d'un BFF, prioritaires sur les règles générales.
const String reverseBffAuditGuide = r'''
## Audit d'un BFF — ces règles priment sur les règles générales
Le code audité est un **BFF** (Backend For Frontend) : il prépare des réponses pour les écrans en appelant des microservices. Il ne possède en principe ni agrégat, ni base de données métier.

**Périmètre**
- `index.json → services[]` contient **une seule entrée** : le BFF, avec `"kind": "bff"`. Les microservices appelés n'y figurent jamais.
- Dans un dépôt partagé avec un front (`server/api/`, `route.ts`, `+server.ts`), n'audite que les routes serveur et le code qu'elles appellent, pas les pages.
- N'audite pas le code des microservices appelés, même s'il se trouve dans le même dépôt.

**ViewModels (`models-contracts.json`)**
- Une réponse préparée pour un écran est un DTO : `group: "dto"`, `contractType: "xresponsedto"` (ou `"xlistitemdto"` pour un élément de liste). Un bloc réutilisé par plusieurs réponses est un `component`.
- N'en fais **jamais** un `model` ni un `part`, et n'ajoute ni `domainLayer`, ni cycle de vie, ni relation métier.
- **Ne recopie pas les objets des microservices** : un type client qui reproduit leur réponse n'est pas un contrat du BFF.
- `contracts: []` (aucun ViewModel) et `valueObjects: []` sont des résultats valides.
- Si un nom figure déjà dans `existingContracts` avec une structure différente, garde le nom réel du code et signale l'homonyme dans `openQuestions` : l'import fusionnerait les deux.

**Points d'entrée (`inbound-endpoints.json`)**
- Écris la route complète telle que le front l'appelle, préfixe global compris (`/bff/home`, `/api/home`) : c'est elle qui relie les écrans au BFF.
- `security` reflète la protection réelle. Décris le cookie de session dans la section `cookie:` de `requestSource`, et la protection CSRF ou la limitation de débit dans `description`.
- Relie chaque endpoint à son cas d'usage par `linkedUseCaseCodes`, et à une Saga par `linkedSagaCodes` seulement si elle existe.

**Appels vers les microservices (`outbound-mapping.json`)**
- Une entrée par route appelée. `targetService` reprend le `serviceCode` exact de `existingSystems`. Si le microservice n'y figure pas, garde son nom réel et ajoute une question ouverte « Microservice à importer : … ».
- `path` est la route du microservice, sans son hôte, et non celle du BFF.
- `requestSource` et `responsesSource` décrivent directement les champs que le BFF envoie et lit. Cite un type seulement s'il existe dans `existingContracts` ou dans tes contrats.
- `responseMappings` relie les champs reçus aux champs du ViewModel (`responseDomainModel` = le ViewModel).
- `resilience` et `errorMappings` : délai, nouvelles tentatives, disjoncteur et valeur de secours, **seulement s'ils sont codés**. Un appel sans délai configuré vaut `timeoutMs: 0`.
- Transmission de l'identité : `resilience.authScheme`, et un `requestMappings` de `sourceKind: "context"` si le jeton de l'utilisateur est transmis. Ne restitue jamais sa valeur.

**Agrégation (`usecases-orchestration.json`)**
- Un cas d'usage par endpoint, même pour un simple relais ; `query` pour une lecture, `command` pour une modification. `targetAggregate` reste vide.
- `outboundPorts` liste les ports appelés ; `linkedUseCaseCodes` relie aussi chaque appel sortant au cas d'usage (et `linkedSagaCodes` à la Saga dont il est une étape).
- `detailedProcess` décrit l'enchaînement prouvé par le code : appels **en parallèle** (`Promise.all`, `forkJoin`, `Future.wait`…), appels **en séquence** avec la donnée dont dépend le suivant, puis assemblage du ViewModel.
- Précise ce qui se passe si un service échoue : erreur globale, réponse partielle ou valeur de secours. `Promise.all` échoue en entier ; `Promise.allSettled` permet une réponse partielle. Ajoute un scénario d'échec si le code le traite.
- Le cache (clé, durée, invalidation) se décrit dans `detailedProcess`. N'invente aucune durée.
- `sagas: []`, sauf si le BFF enchaîne réellement plusieurs écritures avec compensation.
- Une règle métier calculée dans le BFF (prix, éligibilité, statut) se note dans `businessRules` du cas d'usage, avec une question ouverte : « Cette règle devrait-elle être portée par un microservice ? »

''';

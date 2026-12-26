# Architecture et Index des Fichiers — `super_container_layout`

Ce document cartographie l'architecture interne du package `super_container_layout` et dresse l'index exhaustif de ses **334 fichiers Dart** afin de permettre aux agents IA de localiser immédiatement les responsabilités et de modifier le code sans hallucination.

---

## 1. Vue d'ensemble et philosophie

`super_container_layout` est un moteur d'interface graphique modulaire, stylable et éditable à chaud sous Flutter, inspiré de **Flutter GenUI** :
- **Modèle plat par identifiant (`Appearance`)** : Toute l'application est décrite par des dictionnaires immuables indexés par l'ID technique de chaque instance (`components`, `styles`, `behaviors`, `usages`, `pageCatalog`, `repositories`).
- **Séparation Moteur / Application hôte** : Le package fournit le moteur générique (`SuperApp`, `SuperPage`, `SuperLayout`, `SuperContainer`, `Registry`, `DefaultAppearanceCodec`). Une application hôte comme `SurfFile` enregistre ses composants métier dans `Registry.registerComponent` et compose ses préférences métier via son propre `AppearanceCodec` et `TypedAppearanceScope`.
- **Double mode Exécution / Édition visuelle & IA** : Les mêmes composants s'exécutent sans surcoût en mode normal et exposent des poignées de redimensionnement, du glisser-déposer (modes Zones et Grille), des menus contextuels, un historique undo/redo et un assistant IA (`VibeChatDialog` / `AppearanceTransfer.applyVibe`) lorsque le mode édition est actif.

---

## 2. Flux de données et mécanismes clés

### 2.1. Modèle central `Appearance` et synchronisation `Registry`
1. `Appearance` (et son implémentation standard `DefaultAppearance`) détient l'état persisté complet :
   - `styles` : `Map<String, ContainerStyle>` (surfaces `background`, cartes `Card`, lignes `<listId>:item`, `IterableContent`).
   - `components` : `Map<String, ComponentConfig>` décodés polymorphiquement via `ComponentConfigCatalog` selon le discriminateur `"type"` :
     - `"layout"` → `SuperLayoutConfig`
     - `"native"` → `NativeComponentConfig`
     - `"scaffold"` (alias `"superScaffold"`) → `ScaffoldPageConfig` (`SuperScaffoldConfig`, avec `sidebarStart`, `sidebarEnd`, `headerSpan`, `sidebarStartWidth`, `sidebarEndWidth`, `responsiveSidebarToDrawer` et `scaffold:outlet`)
     - `"value"` → `SuperValueConfig`
     - `"action"` → `SuperActionConfig`
     - `"indicator"` → `SuperIndicatorConfig`
     - `"separator"` → `SuperSeparatorConfig`
     - `"list"` → `SuperListViewConfig`
     - `"tab"` → `SuperTabConfig`
     - `"conditional"` → `SuperConditionalConfig`
     - `"treeView"` → `SuperTreeViewConfig`
     - `"table"` → `SuperTableConfig`
     - Extensions externes enregistrées via `SuperComponentExtension` / `ComponentConfigCatalog.register` (ex: `"chart"` → `SuperChartConfig` dans le package `super_container_extensions`)
   - `behaviors` : `Map<String, List<ComponentBehavior>>` (architecture à 3 paramètres + `elseAction` et `debounceMs` : événement déclencheur `BehaviorEvent`, validateur conditionnel optionnel `BehaviorValidator` et action polymorphe `BehaviorAction` parmi 16 actions impératives et 4 actions déclaratives/réactives, orchestrés par `BehaviorDispatcher`, `BehaviorValidatorEvaluator`, `ComponentRuntimeValueRegistry` et `CollectionViewTransform`).
   - `usages` : `Map<String, ComponentUsage>` (usage déclaré d'une instance depuis le dialogue Renommer : explication traduite avec clé ARB, données dynamiques/statiques, saisie, action, mise en page, décoration, retour d'état). Métadonnée d'édition transférée avec le groupe `layouts`, exposée à l'IA (`exportCompactAi` / `exportScopedAi`) qui peut en proposer uniquement pour les composants sans liaison (`ComponentConfig.referencedBindings` vide, garanti par `applyVibe`), copiée par `EditorPageGraph.export`/`duplicate` et nettoyée à la suppression.
   - `pageCatalog` : `EditorPageCatalog` (liste des pages routées `pages` avec `shellId` optionnel, liste des shells partagés `shells` de type `EditorShellConfig`, `homePageId` et `rootShellId` pour le shell de la route hôte `'/'`).
   - `stateMachines` : `AppStateMachineCatalog` (machines à états applicatives au format canonique **XState v5 JSON** avec import/export **W3C SCXML** via `ScxmlCodec`, analyseur statique `StateMachineAnalyzer`, moteur runtime `StateMachineInterpreter` / `AppStateMachineRuntime` / `AppStateMachineScope`, gardes de navigation `RouteGuardCoordinator` (`canActivate`, `canDeactivate`, `resolve`), studio visuel + simulateur `AppStateMachineEditorDialog` (`F4`) et guide IA `STATE_MACHINE_JSON_AI_GUIDE.md`).
   - `repositories` : `List<JsonRepositoryDocument>` (sources de données JSON réactives).
2. `Registry` maintient un `ValueNotifier<T>` par identifiant de composant/style (`superLayoutConfigById`, `containerStyleById`, `valueConfigById`, `actionConfigById`, `listConfigById`, `tabConfigById`, `chartConfigById`, `treeViewConfigById`, `tableConfigById`, `nativeComponentConfigById`, `scaffoldPageConfigById`).
   - Toute écriture sur un `ValueNotifier` de `Registry` met à jour `ValueNotifier<Appearance>`, ce qui déclenche la sauvegarde asynchrone dans `AppearanceStore`.
   - Inversement, un chargement, un import, un undo/redo ou un patch IA (`applyVibe`) sur `ValueNotifier<Appearance>` resynchronise tous les `ValueNotifier` actifs de `Registry` sans boucle infinie (`_syncing`).

### 2.2. Liaisons JSON réactives (`JsonRepositoryStore` & `JsonListScope`)
- `JsonRepositoryStore` gère plusieurs documents JSON identifiés par un ID hexadécimal de 32 caractères (`JsonRepositoryBinding`).
- `JsonTextBinding` associe un `repositoryId` (ou `""` pour hériter du repository englobant) et un `JsonAttributePath` (ex. `clients[?].nom`).
- Chaque ligne d'un composant de collection (`SuperListView`, `SuperTable`, `SuperTreeView`, `SuperTab` dynamique) enveloppe son sous-arbre dans un `JsonListScope` fournissant l'indice ou le chemin concret de la ligne.
- `JsonListScope.resolveSelected(binding, scope, store)` remplace les jokers `[?]` :
  - d'abord par les indices des `JsonListScope` englobants (de l'extérieur vers l'intérieur) ;
  - puis, pour les `[?]` restants (composants placés hors de la liste), par l'indice de la ligne sélectionnée dans le `JsonArrayBinding` correspondant (**pattern Maître / Détail**).

### 2.3. Providers de données et recherche (`DataProviderRegistry`)

- Chaque `JsonRepositoryStore` possède un registre `store.providers`. Les
  providers déclarés par le code hôte sont enregistrés avec
  `register(CallbackDataProvider(...))` ; les providers HTTP configurés dans
  l'éditeur sont persistés sous `<dossier du store>/providers/<id>.json`.
- Une définition identifie le repository de filtre et le repository cible.
  La recherche extrait les paramètres du filtre, appelle la source, puis
  remplace le tableau cible avec les lignes retournées. Les bindings
  `loading` et `error` sont facultatifs.
- Le comportement `searchProvider` ne persiste que `providerId` dans
  `Appearance` et lance `store.providers.search`. Une recherche automatique
  peut aussi être configurée au démarrage ou avec debounce quand le filtre
  change ; les écritures de résultats et d'indicateurs ne relancent pas la
  recherche.
- `HttpProviderConfig` décrit les appels GET/POST/PUT/PATCH/DELETE, le
  chemin du tableau dans la réponse JSON et les gabarits `{{chemin}}` /
  `{{env.PROVIDER_NOM}}` / `{{ds.*}}`. Le repository cible est facultatif :
  un provider sans cible n'est lancé que par une datasource.
  L'éditeur permet de créer, tester et gérer ces providers ainsi que de les
  sélectionner dans le wizard de comportements.

### 2.4. Datasources Search / CRUD (`DatasourceRegistry`)

- `store.datasources` regroupe sous un identifiant de notion les providers
  Search, Create, Read, Update et Delete (`DatasourceConfig`, un provider
  existant par opération, au moins un). Les datasources du code sont
  enregistrées avec `register` ; celles de l'éditeur sont persistées sous
  `<dossier du store>/datasources/<id>.json` via `JsonDefinitionFolder`,
  partagé avec les providers.
- `run(id, command)` exécute le provider de l'opération par
  `DataProviderRegistry.execute` avec un `DataProviderRequest` (contexte
  `ds` : pagination, tri, clé et entité courante) et reçoit le
  `DataProviderResult` brut. La datasource écrit ensuite la page dans la
  cible Search et `DatasourcePageState` dans `search.state`, ou synchronise
  localement la liste, la sélection et le détail après Create/Read/Update/
  Delete (`JsonRepositoryStore.replaceValue` / `updateValue` /
  `updateArray`).
- L'entité courante est la ligne du `JsonListScope` (si `arrayTemplate` est le
  tableau de la recherche), sinon la ligne sélectionnée, sinon le détail
  Read. Les réponses périmées sont ignorées ; l'état observable est
  `stateOf(id)` (`DatasourceStatus`). Après les mutations, le champ
  `needsRefresh` de `DatasourcePageState` signale qu'une recherche explicite
  est nécessaire pour réconcilier filtrage, ordre et pages ; le total n'est
  ajusté que lorsqu'une ligne est effectivement insérée ou retirée.
- Create / Update sans entité retournée tentent une relecture par Read quand
  une clé est connue. En l'absence de réponse exploitable, la mutation distante
  reste réussie et l'état indique « synchronisation locale incomplète ».
  Une seconde mutation concurrente sur la même datasource est refusée plutôt
  que mise en file d'attente.
- Le comportement `datasource` (`DatasourceAction`) persiste seulement
  `datasourceId`, `command` et, pour le tri, `field`/`direction`. Une
  datasource utilisée par l'`Appearance` et un provider utilisé par une
  datasource ne peuvent pas être supprimés.

### 2.5. Surfaces, systèmes de design et états (`ContainerStyle` & `SurfaceStyleStates`)

Les comportements `onTooltip` (`trigger: "hover"`) sont rendus par
`ComponentTooltip`, enveloppe publique commune à tous les types de composants.
`EditorSlot` couvre les composants standard et natifs, pages et collections ;
`SlotImplementation` couvre aussi les slots hôtes et extensions sans code dédié.
La déduplication par ID évite les tooltips multiples des enveloppes imbriquées,
sans masquer ceux des composants enfants distincts. Les slivers utilisent une
ancre box dans l'overlay sans changer leur géométrie.
`JsonStringBinding` partage la lecture réactive de chaînes entre ces info-bulles
et `SurfaceStateBinding` : repository, sélection et contexte de ligne/arbre,
lecture seule, désabonnement et protection contre les réponses obsolètes.
- `SuperContainer` et `StyledSurface` peignent une surface à partir d'un `ContainerStyle` (systèmes `material`, `neumorphism`, `liquidGlass`, remplissage `ContainerFill` uni/dégradé/image/SVG, rayons par coin, bordures par côté, ombres portées et intérieures, halo `NeonStyle`, flou `backdropBlur`, motifs `SurfacePattern` et transformations 2D).
- `SurfaceStyleStates` (ainsi que `SuperValueStates` et `SuperActionStates`) applique dynamiquement des surcharges partielles par groupes de propriétés selon les états actifs :
  - états nommés métier liés au JSON (`states.binding` + `states.named`) ;
  - états d'interaction (`hover`, `selected`) ;
  - états automatiques (`contentHover` via `ContentHoverScope`, `focused`, `disabled`, `readOnly`).

### 2.6. Graphe de pages et opérations d'édition (`EditorPageGraph`)
- `EditorPageGraph` analyse les références entre composants (`placements` de `SuperLayoutConfig`, `NativeComponentConfig`, `ScaffoldPageConfig`, `SuperListViewConfig.template`, `SuperTabConfig`, `SuperTreeViewConfig`, `SuperTableConfig`).
- Il garantit :
  - la **duplication profonde** d'un sous-graphe de composants avec réécriture des IDs selon leur `ComponentDuplicationContract` ;
  - la **suppression propre** d'un slot ou d'une page en nettoyant toutes les configurations et styles orphelins qui ne sont plus référencés ailleurs.

### 2.7. Bus d'evenements de composants

- `SuperEventBus` est injecte dans `SuperApp` et reste possede par l'hote :
  abonnements par ID exact, broadcast asynchrone, sans replay ni singleton.
- `EmitEventAction` est persistee par `BehaviorActionCatalog`. Le contexte
  runtime `BehaviorExecutionData` fournit l'identite de l'instance et un
  instantane JSON ; l'API historique `BehaviorAction.execute(context)` reste
  compatible pour les actions existantes.
- `EditorSlot` delegue les actions d'evenement a `BehaviorEventListener`.
  Celui-ci observe les pointeurs (box/sliver) sans gagner l'arene gestuelle,
  deduplique les slots imbriques equivalents et lit l'apres dans une microtask,
  apres les callbacks natifs synchrones. Les autres actions gardent leur voie
  d'execution historique.
- `SuperValue` fournit explicitement sa valeur runtime locale, y compris dans
  les lignes repetees, sans rechercher un ID dans un sous-arbre. Le payload
  contient `data.previousValue`, `data.value` et `custom` separe ; les collections
  sont copiees et protegees recursivement. Un double-clic conserve les deux clics.

### 2.8. Assistant IA Vibe et catalogue `DESIGN.md` (`VibeChatDialog` & `DesignSystemCatalog`)

- `VibeChatDialog` compose dynamiquement le guide statique transmis à Gemini en assemblant `SCREEN_JSON_AI_GUIDE.md` (grammaire JSON GenUI), `REPOSITORY_JSON_AI_GUIDE.md` (modélisation, typage par composant et protocole `"repositories"`), `BEHAVIOR_JSON_AI_GUIDE.md` (événements, validateurs, actions, `CollectionViewTransform` et scripts QuickJS), `SCREEN_DESIGN_AI_GUIDE.md` (règles générales de Design System) et, lorsqu'un système est actif, la charte `DESIGN.md` issue de `DesignSystemCatalog` (24 préréglages embarqués dans `assets/design_systems/`) ou d'un fichier `.md` importé/collé ou généré depuis les pièces jointes du chat via l'outil `register_design_system` (`CustomDesignSystemStore`, `DesignMdParser`, complété le cas échéant par `customDesignGuide` de l'hôte).
- La sélection et le restylage visuel passent par la barre compacte `VibeDesignSystemBar` et la galerie modale `DesignSystemCatalogDialog` (`DesignSystemPreviewCard` / `DesignSystemMiniPreview`), tandis que les tours de conversation injectent `REPOSITORIES DISPONIBLES` (`VibeRepositoryPromptFormatter`), diffusent le flux SSE Gemini (`streamGemini`, `VibeIncrementalStreamParser`), proposent au besoin un questionnaire `"askUser"` (`VibeAskUserRequest`), créent ou fusionnent transactionnellement les repositories JSON avec réécriture des alias vers leurs IDs 32 hex, `rollback` et Undo/Redo (`VibeRepositoryTurnTransaction`), puis appliquent le patch JSON via `AppearanceTransfer.applyVibe`.

---

## 3. Index complet des 334 fichiers Dart (`packages/super_container_layout/lib/`)

### 3.1. Racine (`lib/` — 4 fichiers)
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `super_container_layout.dart` | Point d'entrée public (barrel file) réexportant les modèles, thèmes, services, composants et éditeurs du package. |
| `super_app.dart` | `SuperApp`, `SuperAppScope` : coquille applicative gérant le routeur `go_router`, `AppearanceStore`, `Registry`, `EditorHistoryController`, `JsonRepositoryStore` et la transparence de fenêtre. |
| `super_page.dart` | `SuperPage` : page standard combinant un `ScaffoldPageLayout` (`root`), un `SuperLayout` principal (`mainLayout`), le fond `background` et la barre flottante d'édition. |
| `main.dart` | Application autonome de démonstration du package `super_container_layout`. |

### 3.2. Intelligence Artificielle (`lib/ai/` — 7 fichiers)
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `ai/call_gemini.dart` | `resolveGeminiApiKey`, `resetGeminiApiKeyCache`, `warmUpGemini`, `streamGemini`, `callGemini` : points d'entrée d'appel Gemini (résolution mise en cache de `GEMINI_API_KEY`, préchauffage réseau/cache, flux SSE incrémental et génération complète rétrocompatible). |
| `ai/design_md_parser.dart` | `DesignMdParser` : analyseur et assembleur de chartes `DESIGN.md` externes (frontmatter YAML `composeDesignMarkdown` / `toMarkdownWithFrontmatter` et inférence heuristique de palette/mode compatible Google Stitch et `getdesign.md`). |
| `ai/design_system_catalog.dart` | `DesignSystemCatalog`, `DesignSystemPreset`, `DesignSystemPalettePreview`, `DesignSystemCategory` : catalogue immuable des 24 systèmes `DESIGN.md` embarqués et chargement mis en cache depuis `assets/design_systems/`. |
| `ai/vibe_app_tools.dart` | `VibeAppToolRegistry`, `VibeToolDeclaration`, `VibeToolCall`, `VibeToolResult`, `VibeToolTrace` : registre et contrats des outils IA exposés à Gemini (introspection runtime, schémas JSON, sélection et génération de `DESIGN.md` via `register_design_system`). |
| `ai/gemini_rest_client.dart` | `GeminiRestClient`, `GeminiHttpTransport`, `DartIoGeminiHttpTransport`, `GeminiStreamEvent`, `VibeAiSpeedMode`, `GeminiApiException`, `VibeCancellationToken`, `VibeCancelledException` : client REST `v1beta` haute performance (Keep-Alive TLS, modes de vitesse et `thinkingBudget`, cache de contexte explicite `cachedContents` avec repli automatique sur `systemInstruction`, streaming SSE et annulation coopérative). |
| `ai/vibe_ask_user.dart` | `VibeAskUserRequest`, `VibeAskUserQuestion`, `VibeAskUserFieldType`, `VibeQuestioningLevel` : modèles immuables du questionnaire de clarification interactif (`"askUser"`), niveaux de questionnement (`0..4` : Aucun, Léger, Équilibré, Approfondi, Exhaustif jusqu'à 10 questions), mode de relance « + de questions » (`followUpMaxQuestions = 4`, `forceFollowUpQuestions`, `formatMoreQuestionsPromptReply`), désérialisation tolérante, plafonnement `truncate` et formatage anti-boucle. |
| `ai/vibe_chat_attachment.dart` | `VibeChatAttachment` : représentation immuable d'une pièce jointe (image binaire, fichier texte/JSON ou document Excel/Word converti en texte) envoyée dans le chat Vibe IA, avec import natif Win32 depuis le sélecteur de fichiers et le presse-papiers (fichiers `CF_HDROP`, images `PNG`/`WEBP`/`JPEG`/`GIF` et bitmaps `CF_DIBV5`/`CF_DIB` convertis en PNG, ou texte). |
| `ai/office_document_text.dart` | `OfficeDocumentText` : extraction texte des documents Office Open XML (classeurs `.xlsx`/`.xlsm` en tableaux Markdown par feuille, documents `.docx` en Markdown simple) pour joindre Excel/Word comme texte aux prompts IA via `VibeChatAttachment.fromBytes`. |
| `ai/vibe_plan.dart` | `VibeExecutionPlan`, `VibePlanLot`, `VibePlanStatus`, `VibeLotStatus` : modèles immuables de planification et d'exécution automatique par lots pour le mode « Plan » (et sa combinaison avec « Reproduire à l'identique »). |
| `ai/vibe_speech_to_text.dart` | `VibeSpeechTranscriber`, `DefaultVibeSpeechTranscriber`, `VibeSpeechSession`, `ControllableVibeSpeechSession`, `VibeSpeechState`, `VibeAudioWavEncoder`, `VibeSpeechTextInsertion` : capture vocale microphone sous Windows (`winmm.dll` via `dart:ffi`) avec détection automatique de silence (VAD), encodage WAV PCM 16 kHz et transcription Speech-to-Text via Gemini Audio (`transcribeSpeechWithGemini`) ou repli local Windows (`System.Speech`). |
| `ai/vibe_stream_parser.dart` | `VibeIncrementalStreamParser`, `VibeStreamSnapshot` : automate d'analyse JSON incrémentale caractère par caractère extrayant en temps réel le champ `"message"`, les entrées complètes de `"repositories"` (`partialRepositoriesPatch`, `repositoriesRevision`, `hasRepositoriesObject`), le patch `"vibe"` (`partialVibePatch`, `patchRevision`, `hasVibeObject`, nombre de composants), `hasPlanObject` et `hasAskUserObject`. |

### 3.3. Modèles de données (`lib/models/` — 60 fichiers)
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `models/automatic_state.dart` | `AutomaticState`, `ComponentStateProperty`, `ComponentConfigOverrideBase`, `ComponentConfigStatesBase`, `ComponentStateHelpers` : états automatiques (`contentHover`, `focused`, `disabled`, `readOnly`) et classes de base génériques des surcharges d'états de composants. |
| `models/component_behavior.dart` | `ComponentBehavior`, `BehaviorEvent` (alias `BehaviorTrigger`), `BehaviorValidator`, `BehaviorAction`, `BehaviorExecutionData`, `BehaviorActionCatalog`, `BehaviorCatalogItem`, `BehaviorCatalog` : socle à 3 paramètres (événement, validateur optionnel, action), catalogue polymorphe et réexport des éléments de `models/behaviours/`. |
| `models/component_usage.dart` | `ComponentUsageKind`, `ComponentUsage` : usage déclaré d'une instance (8 types, saisi dans Renommer ou proposé par l'IA pour les composants sans liaison) avec clé de traduction ARB obligatoire pour `explanation`, validation stricte et suggestion lowerCamelCase depuis le nom. |
| `models/behaviours/behavior_event.dart` | `BehaviorEvent` (alias `BehaviorTrigger`), `BehaviorEventCategory` : événements déclencheurs impératifs (`onTap`, `onDoubleTap`, `onLongPress`, `onHoverEnter`, `onHoverExit`, `onSelected`, `onChanged`, `onSubmitted`, `onFocus`, `onBlur`, `onExpanded`, `onCollapsed`, `onMount`) et déclaratifs (`onHover`, `onBinding`, `onCreate`), avec rétrocompatibilité JSON des noms historiques. |
| `models/behaviours/behavior_validator.dart` | `BehaviorValidator`, `ValueBehaviorValidator`, `BehaviorValueSource`, `BehaviorValidatorOperator`, `AllBehaviorValidator`, `AnyBehaviorValidator`, `NotBehaviorValidator`, `BehaviorValidatorCatalog` : conditions de garde polymorphes évaluées sur le composant courant (`self`), un autre composant (`component`), une liaison repository (`binding`) ou des composites logiques (`all`, `any`, `not`). |
| `models/behaviours/copy_to_clipboard_action.dart` | `CopyToClipboardAction` : copie une chaîne statique, la valeur d'un composant ou d'une liaison JSON dans le presse-papiers système (`copyToClipboard`). |
| `models/behaviours/datasource_action.dart` | `DatasourceAction` : lance une commande de datasource (recherche, pagination, tri, CRUD) sur tout événement impératif (`datasource`). |
| `models/behaviours/emit_event_action.dart` | `EmitEventAction` : publication d'un événement interne sur `SuperEventBus` sur tout événement impératif (`emitEvent`). |
| `models/behaviours/generate_pdf_action.dart` | `GeneratePdfAction`, `PdfOutputMode` : génération d'un document PDF hybride depuis une page A4 sur tout événement impératif (`generatePdf`). |
| `models/behaviours/go_back_action.dart` | `GoBackAction` : ferme la modale courante ou revient à la page précédente avec chemin de repli optionnel (`goBack`). |
| `models/behaviours/go_to_page_action.dart` | `GoToPageAction` : navigation vers une page routée sur tout événement impératif (`goToPage`). |
| `models/behaviours/remove_array_item_action.dart` | `RemoveArrayItemAction` : supprime l'élément courant ou sélectionné d'un tableau JSON (immédiat par défaut, confirmation optionnelle, réajustement de sélection) (`removeArrayItem`). |
| `models/behaviours/search_provider_action.dart` | `SearchProviderAction` : lance la recherche d'un provider depuis un comportement sur tout événement impératif (`searchProvider`). |
| `models/behaviours/show_message_action.dart` | `ShowMessageAction`, `BehaviorMessageSeverity` : affiche un toast / `SnackBar` Material 3 typé (`info`, `success`, `warning`, `error`) fixe ou lié (`showMessage`). |
| `models/behaviours/run_javascript_action.dart` | `RunJavaScriptAction` : exécute un script QuickJS contrôlé (`ctx.get`, `ctx.set`, `ctx.removeAt`, `ctx.select`) sans écriture sur `@calcul`. |
| `models/behaviours/behavior_style_patch.dart` | `BehaviorStylePatch` : modèle immuable et sérialisable des surcharges visuelles runtime (`backgroundColor`, `foregroundColor`, `borderColor`, `borderWidth`, `radius`, `opacity`, `elevation`, `fontSize`, `fontWeight`, `namedState`, `fill`, `shadow`, `neon`). |
| `models/behaviours/set_style_action.dart` | `SetStyleAction`, `BehaviorStyleOperation` : changement impératif de style (`apply`, `toggle`, `reset`) sur soi-même ou un autre composant (`targetComponentId`). |
| `models/behaviours/set_visibility_action.dart` | `SetVisibilityAction`, `BehaviorVisibilityMode` : contrôle impératif de la visibilité (`show`, `hide`, `toggle`, `reset`, `maintainSize`) sur soi-même ou un autre composant. |
| `models/behaviours/set_state_action.dart` | `SetStateAction`, `BehaviorInteractiveState`, `BehaviorStateOperation` : contrôle impératif des états interactifs (`disabled`, `readOnly` — `set`, `toggle`, `reset`) sur soi-même ou un autre composant. |
| `models/behaviours/state_binding_action.dart` | `StateBindingAction`, `BehaviorBoundState` : changement réactif d'état (`invisible`, `readOnly`, `disabled`) en fonction d'un booléen lié à un repository JSON (`onBinding`). |
| `models/behaviours/tooltip_action.dart` | `TooltipAction` : info-bulle déclarative fixe ou liée à un repository JSON (`onTooltip`, `onHover`). |
| `models/behaviours/zone_size_binding_action.dart` | `ZoneSizeBindingAction`, `BehaviorCurve` : liaison réactive et animée de la taille d'une zone de `SuperLayout` (`onBinding`). |
| `models/datasources/datasource_config.dart` | `DatasourceConfig`, `DatasourceSearchConfig`, `DatasourceSort`, `DatasourceSortOrder`, `DatasourceCreateConfig`, `DatasourceEntityConfig`, `DatasourceOperation`, `DatasourceCommand`, `DatasourceSortDirection`, `DatasourceInsert` : définition immuable et validée d'une datasource Search / CRUD. |
| `models/datasources/datasource_pagination.dart` | `DatasourcePagination`, `DatasourcePaginationMode`, `validateDatasourcePath` : pagination par page, position ou curseur et chemins de total / curseur suivant. |
| `models/datasources/datasource_state.dart` | `DatasourcePageState`, `DatasourceStatus` : état de recherche écrit dans `search.state` et état observable d'une datasource. |
| `models/providers/data_provider.dart` | `DataProvider`, `CallbackDataProvider`, `ProviderAutoSearch`, `DataProviderStatus` : contrat des providers, callback de code hôte, déclenchement automatique et états de recherche. |
| `models/providers/data_provider_request.dart` | `DataProviderRequest`, `DataProviderResult` : paramètres, contexte `ds` et résultat brut d'une exécution de provider. |
| `models/providers/http_provider_config.dart` | `HttpProviderConfig`, `HttpRequestTemplate` : configuration HTTP immuable, validée et sérialisable (requête GET/POST/PUT/PATCH/DELETE, filtre, cible facultative, réponse et indicateurs). |
| `models/providers/provider_template.dart` | `ProviderTemplate` : analyse et rendu sûr des références `{{chemin}}` du filtre, `{{env.NOM}}` et `{{ds.*}}`. |
| `services/events/super_event_bus.dart` | `SuperEventBus`, `SuperComponentEvent` : bus applicatif et snapshots JSON immutables. |
| `widgets/components/behavior_event_listener.dart` | Observation non bloquante des clics et doubles-clics d'evenement, box et sliver. |
| `widgets/components/component_state_behavior.dart` | `ComponentStateBehavior`, `ComponentBehaviorStateScope` : évaluation réactive des `StateBindingAction` (`invisible`, `readOnly`, `disabled`) et propagation aux composants enfants et à leurs états automatiques. |
| `widgets/components/component_tooltip.dart` | `ComponentTooltip` : info-bulle fixe ou liée pour tout composant identifié, box/sliver, priorité, déduplication et conservation des configurations explicites. |
| `models/component_config.dart` | `ComponentConfig`, `ComponentConfigCodec`, `ComponentConfigCatalog` : classe de base et catalogue de décodage polymorphique des 10 types de composants. `referencedBindings` liste toutes les liaisons d'une configuration (états compris) ; non vide = composant lié. |
| `models/component_tag_filter.dart` | `ComponentTagFilter` : filtrage par tags (`include`/`exclude`) des composants autorisés dans une zone ou une région native. |
| `models/a4_page_config.dart` | `A4PageConfig`, `A4SheetConfig`, `A4Orientation` : configuration persistée d'une page document A4 multi-feuilles (orientation, marges, en-tête/pied répétés, guides et nom de fichier PDF). |
| `models/editor_page_config.dart` | `EditorPageConfig`, `EditorShellConfig`, `EditorPageType`, `EditorPageCatalog` : configuration d'une page routée (`standard`, `a4Document` ou modales, avec `shellId` optionnel), des shells partagés (`shells`, `rootShellId`) et catalogue complet des pages. |
| `models/spec_bridge/spec_bridge_models.dart` | `SpecBridgeManifest`, `SpecBridgeRepositorySpec`, `SpecBridgePageSpec`, `SpecBridgeBundle` : contrat d'échange immuable et validé (manifeste, repositories/JSON Schemas, sous-dossiers de pages) entre `super_spec_forge` et `super_designer`. |
| `services/fonts/design_md_font_extractor.dart` | `DesignMdFontExtractor` : extraction multi-polices depuis un `DESIGN.md` (frontmatter, `fontHint`, URLs Google Fonts, JSON/CSS, tableaux) en filtrant les noms génériques. |
| `services/fonts/dynamic_font_manager.dart` | `DynamicFontManager` : gestionnaire réactif (`ChangeNotifier`) de téléchargement, cache disque atomique (`~/.super_container_layout/fonts/<slug>/`) et chargement à chaud via `FontLoader`. |
| `services/fonts/dynamic_font_models.dart` | `DynamicFontStatus`, `DynamicFontVariantFile`, `DynamicFontEntry`, `DynamicFontLoadResult` : modèles immuables de statut et de variantes `.ttf`/`.otf`. |
| `services/fonts/google_fonts_downloader.dart` | `GoogleFontsDownloader` : client Google Fonts CSS2 (`dart:io`, sans dépendance externe) avec repli en 3 niveaux et validation des signatures TTF/OTF. |
| `services/pdf/a4_pdf_generator.dart` | `A4PdfGenerator`, `A4PdfResult` : orchestration de la génération PDF multi-feuilles au format A4. |
| `services/pdf/pdf_component_translator.dart` | `PdfComponentTranslator` : traduction vectorielle des composants GenUI (`SuperLayout`, `Card`, `SuperValue`, `SuperTable`, `SuperListView`, etc.) vers `package:pdf`. |
| `services/pdf/pdf_font_resolver.dart` | `PdfFontResolver` : chargement et cache des polices TrueType embarquées et des variantes `.ttf` téléchargées dynamiquement (`DynamicFontManager`) pour le rendu vectoriel PDF. |
| `services/pdf/pdf_raster_fallback.dart` | `PdfRasterFallback` : capture PNG haute résolution des extensions (`SuperChart`, `SuperCode`) et effets visuels complexes. |
| `widgets/components/a4_document_page.dart` | `A4DocumentPage` : éditeur et moteur d'affichage WYSIWYG multi-feuilles A4 sous `EditorZoom`. |
| `models/grid_layout_config.dart` | `GridLayoutConfig`, `GridTrackSize`, `GridPlacement` : configuration du mode Grille CSS-like (pistes `fr`/`px`/`auto`, placement ligne/colonne/span). |
| `models/json_syntax.dart` | `JsonColor`, `JsonComponentType`, `JsonDimension`, `JsonFontWeight`, `JsonSize`, `JsonPlacementEntry` : parseurs et formateurs compacts "AI-friendly". |
| `models/json_numbers.dart` | `JsonNumbers` : arrondi à deux décimales et copie normalisée des documents JSON UI, sans mutation des sources. |
| `models/json_text_binding.dart` | `JsonAttributePath`, `JsonPathSegment`, `JsonTextBinding` : analyse syntaxique des chemins JSON (`a.b[0].c`, jokers `[?]`) et liaisons aux repositories. |
| `models/material_icon_catalog.dart` | `MaterialIconCatalog`, `MaterialIconEntry` : catalogue d'icônes Material 3 indexées par identifiant `snake_case` avec recherche floue. |
| `models/native_component_config.dart` | `NativeComponentConfig` : configuration générique des composants natifs (`ApplicationBar`, `BottomAppBar`, `BottomNavigationBar`, `NavigationRail`, `Card`, `Expansible`, `Menu`). |
| `models/native_property_descriptor.dart` | `NativePropertyDescriptor`, `NativeComponentSchema` : descripteurs déclaratifs des propriétés et régions des composants Material natifs. |
| `models/native_shape_config.dart` | `NativeShapeConfig`, `NativeShapeKind` : configuration sérialisable des formes Material (`RoundedRectangleBorder`, `StadiumBorder`, `BeveledRectangleBorder`, `CircleBorder`). |
| `models/registry.dart` | `Registry` : registre central des composants, synchronisation des `ValueNotifier` avec `Appearance` et point d'entrée historique `bootstrap()`. |
| `models/component_duplication_contract.dart` | `ComponentDuplicationContract`, `EditorConfigKind`, `EditorConfigRef`, `EditorConfigCopier` : contrats de duplication des configurations persistées. |
| `models/component_registration.dart` | `XuiBuildCtx`, `ComponentBuilder`, `RegisteredComponent`, leurs variantes et le scope de composition. |
| `models/component_export_options.dart` | `ComponentExportOptions` : options d'export Dart par instance. |
| `models/registry_builtins.dart` | Catalogue ordonné des constructeurs standards appliqué par `Registry.bootstrap()`. |
| `models/registry_previews.dart` | Aperçus visuels (`build*Preview`, `_previewZoneBox`) consommés par le catalogue standard. |
| `models/scaffold_page_config.dart` | `ScaffoldPageConfig` (`SuperScaffoldConfig`), `ScaffoldPageRegion` (`SuperScaffoldRegion`), `ScaffoldHeaderSpan`, `ScaffoldBodyMode` : configuration de la structure `Scaffold` / `SuperScaffold` d'une page ou d'un shell (`appBar`, `body` / `scaffold:outlet`, `sidebarStart`, `sidebarEnd`, `bottomNavigationBar`, `drawer`, `endDrawer`, `bottomSheet`, `headerSpan`, largeurs de panneaux latéraux, `responsiveSidebarToDrawer` et modes de défilement). |
| `models/scrollbar_style_config.dart` | `ScrollbarStyleConfig` : personnalisation visuelle des barres de défilement (épaisseur, rayon, visibilité, couleurs). |
| `models/super_action_config.dart` | `SuperActionConfig`, `SuperActionKind`, `SuperActionVariant`, `SuperActionIconPosition`, `SuperActionProperty` : configuration des boutons et actions Material 3 ou surfaciques. |
| `models/super_action_states.dart` | `SuperActionStates`, `SuperActionStateOverride` : surcharges conditionnelles de `SuperActionConfig` par état (`hover`, `selected`, `automatic`, `named`). |
| `models/super_indicator_config.dart` | `SuperIndicatorConfig`, `SuperIndicatorIconPosition`, `SuperIndicatorProperty` : configuration d'un composant indicateur / icône d'état avec libellé et badge optionnels. |
| `models/super_indicator_states.dart` | `IndicatorConfigStates`, `IndicatorConfigOverride`, `IndicatorStateProperty` : surcharges conditionnelles de `SuperIndicatorConfig` par état (`hover`, `selected`, `automatic`, `named`). |
| `models/super_separator_config.dart` | `SuperSeparatorConfig`, `SuperSeparatorKind`, `SuperSeparatorLabelPosition`, `SuperSeparatorProperty` : configuration d'un séparateur (`divider`) ou espaceur (`spacer`) horizontal/vertical avec libellé optionnel. |
| `models/super_separator_states.dart` | `SeparatorConfigStates`, `SeparatorConfigOverride`, `SeparatorStateProperty` : surcharges conditionnelles de `SuperSeparatorConfig` par état (`hover`, `selected`, `automatic`, `named`). |
| `models/super_layout_config.dart` | `SuperLayoutConfig`, `SuperLayoutZone`, `CornerMerge` : modèle principal des zones et de la grille, codecs, validation et façade historique des contrats extraits. |
| `models/slot_size_constraints.dart` | `SlotSizeUnit`, `SlotPercentBasis`, `SlotDimension`, `SlotSizeConstraints` et détection des tailles fixes des slots. |
| `models/zone_flow_config.dart` | `ZoneFlowConfig` : défilement, barre de défilement, alignements, espacement et marges des zones. |
| `models/layout_config_tooltips.dart` | Formatage des info-bulles du layout, des dimensions de slot et du flux de zone. |
| `models/super_list_view_config.dart` | `SuperListViewConfig` : configuration d'une liste répétée liée à un tableau JSON avec son `SuperLayoutConfig` de gabarit (`template`). |
| `models/super_conditional_config.dart` | `SuperConditionalConfig` : configuration d'un conteneur conditionnel sélectionnant la zone d'enfants (`'case:<valeur>'` ou `'default'`) selon un `JsonTextBinding`. |
| `models/super_tab_config.dart` | `SuperTabConfig`, `SuperTabMode`, `SuperTabIndicatorType` : configuration d'une barre d'onglets `TabBar` + `TabBarView` en mode statique ou dynamique lié au JSON. |
| `models/super_table_config.dart` | `SuperTableConfig`, `SuperTableColumnConfig` : configuration d'un tableau multi-colonnes avec colonnes figées, en-tête, pied et zones par colonne. |
| `models/super_text_field_config.dart` | `SuperTextFieldConfig` : configuration de compatibilité pour les champs de texte éditables. |
| `models/super_tree_view_config.dart` | `SuperTreeViewConfig` : configuration d'un arbre hiérarchique récursif à 2 zones (`header` et `data`). |
| `models/super_value_config.dart` | `SuperValueConfig`, `SuperValueMode`, `SuperValueKind`, `SuperValueProperty` : configuration d'un composant d'affichage ou de saisie (`text`, `checkbox`, `switchControl`). |
| `models/super_code_style.dart` | `SuperCodeStyle`, `SuperCodeTheme` : options visuelles, typographiques et thèmes de coloration syntaxique pour `CodeEditor` / `SuperCode`. |
| `models/super_value_states.dart` | `SuperValueStates`, `SuperValueStateOverride` : surcharges conditionnelles de `SuperValueConfig` selon les états interactifs ou métier. |

### 3.4. Thème et Styles (`lib/theme/` — 11 fichiers)

`lib/theme/` ne contient que des **modèles purs** de l'apparence : classes immuables, sérialisables et validables (`toJson` / `toCompactJson` / `fromJson` / `validate`), sans aucun widget (`StatelessWidget`, `StatefulWidget`, `InheritedWidget`…), ni I/O (`dart:io`, réseau), ni dépendance vers `services/` ou `widgets/`. Les portées réactives sont dans `widgets/appearance/` et le rendu (dont le chargement d'images) dans `widgets/surfaces/`.

| Fichier | Rôle et classes principales |
| :--- | :--- |
| `theme/appearance.dart` | `Appearance` : contrat de base immuable de l'apparence globale (thème, couleurs, opacités, dictionnaires plats `styles` / `components` / `behaviors` / `usages` / `pageCatalog` / `repositories`). |
| `theme/appearance_slot.dart` | `AppearanceSlot`, `AppearanceSurfaceRole` : descripteur d'un slot de style nommé dans le catalogue d'une application. |
| `theme/container_fill.dart` | `ContainerFill`, `ContainerFillType` : remplissage d'une surface (couleur unie, dégradé `linear`/`radial`/`sweep`, URL/SVG de l'image de fond). Le rendu de l'image est fourni par l'extension `ContainerFillImage` (`widgets/surfaces/surface_image_providers.dart`). |
| `theme/container_style.dart` | `ContainerStyle`, `ContainerStyleProperty` : modèle complet de style d'une surface (fond, coins, bordures, ombres, néon, flou, motifs, marges, états, liaisons JSON). |
| `theme/default_appearance.dart` | `DefaultAppearance` : implémentation standard d'`Appearance` ajoutant typographie, dimensions d'éléments et fondu de défilement. |
| `theme/design_system.dart` | `DesignSystem` : énumération des systèmes visuels (`material`, `neumorphism`, `liquidGlass`). |
| `theme/interaction_effect.dart` | `InteractionEffect`, `HoverTint` : effets visuels au clic (`none`, `pressed`, `scale`, `elevation`, `ripple`) et teintes de survol. |
| `theme/neon_style.dart` | `NeonStyle` : paramètres du halo lumineux néon autour d'une surface. |
| `theme/theme_color.dart` | `ThemeColor`, `ThemeColorRole` : références persistées aux rôles Material 3 et résolution locale au rendu. |
| `theme/style_extras.dart` | `BorderLineStyle`, `ShadowSpec`, `SurfacePattern`, `SurfaceTransform` : primitives avancées d'ombres, traits de bordure, motifs et transformations 2D. |
| `theme/surface_style_states.dart` | `SurfaceStyleStates`, `SurfaceStyleOverride`, `SurfaceStylePropertyGroup` : surcharges conditionnelles d'un `ContainerStyle` par état. |

### 3.5. Services (`lib/services/` — 46 fichiers)
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `services/behaviors/behavior_dispatcher.dart` | `BehaviorDispatcher` : point d'entrée unifié de déclenchement des comportements impératifs (garde hors édition, protection anti-boucle, évaluation du `BehaviorValidator` puis exécution des `BehaviorAction`). |
| `services/behaviors/behavior_runtime_state_controller.dart` | `BehaviorRuntimeStateController`, `BehaviorRuntimeStateScope`, `BehaviorRuntimeOverride` : registre runtime éphémère en mémoire des surcharges de style, visibilité et états (`disabled`/`readOnly`), granulaire par `componentId` et portée de ligne `JsonListScope`. |
| `services/behaviors/behavior_validator_evaluator.dart` | `BehaviorValidatorEvaluator` : évaluation runtime récursive des `BehaviorValidator` (`self`, `component` via `ComponentRuntimeValueRegistry`, `binding` via `JsonListScope`/`JsonRepositoryStore`, et composites `all`/`any`/`not`) avec sémantique `isEmpty`/`isFill`, comparaisons et validité native. |
| `services/behaviors/collection_view_state_registry.dart` | `CollectionViewStateRegistry`, `CollectionRuntimeViewState` : registre runtime en mémoire des tris (`SortCollectionAction`) et filtres (`FilterCollectionAction`) impératifs indexés par `componentId` et `filterKey`. |
| `services/behaviors/collection_view_transform.dart` | `CollectionViewTransform`, `CollectionViewTransformController`, `CollectionViewDependencies` : moteur partagé de tri et de filtrage côté client pour `SuperListView` et `SuperTable` produisant `visibleSourceIndices` tout en préservant `JsonListScope` et la sélection Maître / Détail. |
| `services/behaviors/component_runtime_value_registry.dart` | `ComponentRuntimeValueRegistry` : registre runtime permettant aux composants montés (`SuperValue`, collections, etc.) d'exposer leur valeur courante et leur état de validation aux validateurs de comportements (notamment les règles `other*`). |
| `services/diagnostics/debug_entry.dart` | `DebugEntry`, `DebugEntryType`, `DebugSeverity`, `DebugErrorCategory`, `debugEntries`, `debugEntriesRevision`, `saveLog`, `saveError`, `saveDiagnostic`, `clearDebugEntries` : tampon circulaire en mémoire (plafonné à 1000 entrées) des journaux et erreurs typées par gravité et catégorie (`binding`, `javascript`, `font`, `userInput`, `rendering`, `system`) avec notification réactive hors-build. |
| `services/appearance/appearance_codec.dart` | `AppearanceCodec` : contrat de sérialisation complète, compacte (`toCompactJson`), de transfert, validation, migration et gestion de préférences additionnelles pour un modèle `Appearance`. |
| `services/appearance/appearance_store.dart` | `AppearanceStore`, `PersistentAppearanceController`, `AppearanceServicesScope` : persistance asynchrone sérialisée dans `SharedPreferences` (clé `appearance.v1`), contrôleur persistant avec hydratation à la demande (`ensurePageLoaded`, `ensureAllPagesLoaded`). |
| `services/appearance/file_appearance_store.dart` | `FileAppearanceStore` : persistance atomique sur fichier JSON (`appearance.json`) de l'apparence, avec refus des liens symboliques. |
| `services/appearance/paged_file_appearance_store.dart` | `PagedFileAppearanceStore` : persistance hybride des applications sandboxées (`appearance.json` pour le thème global, `pageCatalog`, `'/'` et éléments partagés + `pages/<pageId>.json` par page chargée à la demande et écrite incrémentalement). |
| `services/appearance/custom_design_system_store.dart` | `CustomDesignSystemStore` : persistance sur disque (`<store>/design_systems/<slug>.md`) des systèmes de design `DESIGN.md` générés par Vibe IA ou importés dans la galerie. |
| `services/applications/sandboxed_application_store.dart` | `SandboxedApplicationStore`, `SandboxedApplicationManifest`, `SandboxedApplicationEntry` : ouverture, création vide ou clonée (y compris `pages/`), persistance optionnelle du dossier lié `specBridgeDirectory`, inspection et historique des dossiers d'applications sandboxées. |
| `services/spec_bridge/spec_bridge_folder_store.dart` | `SpecBridgeFolderStore`, `SpecBridgeDirectoryInspection` : lecture/écriture atomique et sécurisée des dossiers de specs par page (`spec_bridge.manifest.json`, `repositories/`, `pages/<slug>/`). |
| `services/spec_bridge/spec_bridge_diff_analyzer.dart` | `SpecBridgeDiffAnalyzer`, `SpecBridgeSyncPlan`, `SpecBridgeRepoDiffEntry`, `SpecBridgePageDiffEntry` : calcul de diff/conflits entre un dossier de specs et l'application courante (validation des données existantes contre les nouveaux schémas). |
| `services/spec_bridge/spec_bridge_sync_service.dart` | `SpecBridgeSyncService`, `SpecBridgeSyncResult` : application sélective d'un plan de synchronisation sur `JsonRepositoryStore`, `Appearance.pageCatalog` (avec réécriture d'alias et gestion dédiée de `'/'`) et `EditorPageRouter`. |
| `services/spec_bridge/spec_bridge_session_controller.dart` | `SpecBridgeSessionController`, `SpecBridgeScope` : état réactif du dossier de specs lié, détection de mises à jour disque et résolution du contexte de page active pour Vibe IA. |
| `services/appearance/appearance_transfer.dart` | `AppearanceTransfer`, `TransferGroup` : import/export JSON par groupes (Styles, Dispositions), export compact minifié pour l'IA, usages compris (`exportCompactAi`) et application incrémentale des patches (`applyVibe`, qui conserve l'usage existant des composants liés à des données). |
| `services/appearance/default_appearance_codec.dart` | `DefaultAppearanceCodec` : codec JSON standard (versions 1 à 3) pour `DefaultAppearance`. |
| `services/codegen/dart_code_generator.dart` | Fichier baril réexportant le socle (`core/` : `ComponentDartGenerator`, `DartCodegenContext`, `DartCodeExporter`). |
| `services/codegen/component_dart_generators.dart` | Fichier baril réexportant les générateurs dédiés par composant situés sous `services/codegen/generators/`. |
| `services/codegen/core/component_dart_generator.dart` | `ComponentDartGenerator` : contrat abstrait de générateur de code Dart pour un composant. |
| `services/codegen/core/dart_codegen_context.dart` | `DartCodegenContext` : contexte de génération, résolution des slots, formatage d'expressions Dart (couleurs, polices, styles, etc.). |
| `services/codegen/core/dart_code_exporter.dart` | `DartCodeExporter` : moteur d'export d'une apparence ou fragment en code Dart `_registry.registerComponent(...)`. |
| `services/codegen/generators/` | Dossier dédié contenant chaque classe de génération : `SuperLayoutDartGenerator`, `SuperValueDartGenerator`, `SuperActionDartGenerator`, `SuperIndicatorDartGenerator`, `SuperSeparatorDartGenerator`, `SuperListViewDartGenerator`, `SuperTreeViewDartGenerator`, `SuperTabDartGenerator`, `SuperTableDartGenerator`, `SuperCardDartGenerator`, `SuperIterableContentDartGenerator`, `SuperNativeComponentDartGenerator`, `SuperRendererDartGenerator`. |
| `services/pages/editor_page_graph.dart` | `EditorPageGraph`, `EditorPageAppearanceSlice`, `EditorPagePartition` : graphe de dépendances des composants et styles d'une page (collecte, partitionnement par page, duplication profonde, nettoyage d'orphelins à la suppression). |
| `services/pages/editor_page_router.dart` | `EditorPageRouter`, `buildEditorGoRouter` : génération dynamique des routes `GoRouter` (et `ShellRoute` pour les shells partagés `pageCatalog.shells` / `rootShellId` injectant les pages dans `scaffold:outlet`) à partir de `EditorPageCatalog` et chargement à la demande (`_OnDemandEditorPage`) lors de la navigation. |
| `models/calculated_attribute_definition.dart` | `CalculatedAttributeDefinition`, `CalculatedAttributeLanguage`, `RepositoryCalculatedAttributesDocument` : modèle immuable et sérialisable des formules JavaScript d'attributs calculés persistées par repository. |
| `models/repository_json_schema.dart` | `RepositoryJsonSchemaDocument`, `JsonSchemaValidationIssue`, `JsonSchemaValidationResult`, `JsonSchemaValidationException` : modèle immuable et résultats/exceptions de validation JSON Schema associés à un repository. |
| `services/repositories/calculated_attribute.dart` | `CalculatedAttributeFunction`, `CalculatedAttributeContext`, `SynchronousCalculatedAttributeContext`, `CalculatedAttributeDescriptor`, `CalculatedAttributeEngine` : calculs racine/par ligne (`@stats.total`, `articles[?].@montant`), getters typés avec défauts et `ctx.sync`, exécution Dart/JS, cache par génération et graphe inter-repositories isolé par store ; catalogue sans exécution, cycles et erreurs mémorisées. |
| `services/repositories/js_calculated_attribute_runtime.dart` | `JsCalculatedEvaluator`, `QuickJsCalculatedEvaluator`, `JsCalculationException` : exécution QuickJS (`flutter_js`) des formules `(row, ctx, doc)` avec `Proxy` JS et résolution différée des dépendances. |
| `services/repositories/json_list_scope.dart` | `JsonListScope`, `ResolvedJsonBinding` : `InheritedWidget` de contexte de ligne pour les listes/tables/arbres (indices et `arrayTemplate` du tableau parcouru) et résolution des jokers `[?]`. |
| `services/repositories/json_repository_binding.dart` | `JsonRepositoryBinding`, `JsonArrayBinding`, `JsonAttributeBinding` : liaisons réactives `ValueNotifier` sur un document JSON en mémoire. |
| `services/repositories/json_repository_scope.dart` | `JsonRepositoryScope` : `InheritedNotifier` exposant le `JsonRepositoryStore` à tout l'arbre de widgets. |
| `services/repositories/json_repository_store.dart` | `JsonRepositoryStore`, `JsonRepositoryDocument` : magasin multi-documents JSON réactif avec validation JSON Schema stricte bloquante (`schemas/<id>.json` et `RepositoryImpl.jsonSchema`), extraction de chemins, écritures atomiques (`replaceValue`, `updateValue`, `updateArray`) et registres `providers` / `datasources`. |
| `services/repositories/json_schema_validator.dart` | `JsonSchemaValidator` : validateur JSON Schema standard (Draft 7 / Draft 2020-12) en Dart pur, validation de méta-schéma et inférence de schéma initial depuis un document. |
| `services/providers/data_provider_http_transport.dart` | `DataProviderHttpTransport`, `DartIoDataProviderHttpTransport` : transport HTTP injectable, limité en taille et délai, sans redirection automatique. |
| `services/providers/data_provider_registry.dart` | `DataProviderRegistry` : enregistrement, chargement, persistance, exécution (`search`, `execute` pour les datasources) et recherche automatique des providers d'un store. |
| `services/providers/http_data_provider.dart` | `HttpDataProvider`, `defaultProviderEnv` : construction de requêtes GET/POST/PUT/PATCH/DELETE, résolution des gabarits et extraction des lignes JSON. |
| `services/providers/json_definition_folder.dart` | `JsonDefinitionFolder` : lecture, écriture atomique et suppression sérialisées des définitions JSON `<id>.json` (providers, datasources). |
| `services/datasources/datasource_registry.dart` | `DatasourceRegistry` : enregistrement, persistance, exécution des commandes Search / CRUD, pagination, tri, entité courante et synchronisation locale de la liste et du détail. |
| `services/repositories/json_text_controller_binding.dart` | `JsonTextControllerBinding` : synchronisation bidirectionnelle sans boucle entre un `TextEditingController` et un attribut JSON. |
| `services/states/content_hover_scope.dart` | `ContentHoverScope` : propagation de l'état de survol d'un conteneur parent (`IterableContent`) vers ses composants enfants (`AutomaticState.contentHover`). |
| `services/states/surface_state_binding.dart` | `SurfaceStateBinding` : adaptation du lecteur partagé `JsonStringBinding` pour l'état métier nommé (`states.binding`). |
| `services/repositories/json_string_binding.dart` | `JsonStringBinding` : lecture seule réactive d'une chaîne JSON, contexte de ligne/arbre et sélection maître/détail, diagnostics et gestion du cycle de vie. |
| `services/window/window_transparency.dart` | `WindowTransparency`, `WindowEffectType` : pilotage multi-plateforme des effets de transparence et d'opacité de fenêtre via `flutter_acrylic`. |

### 3.6. Widgets d'apparence et de surfaces (`lib/widgets/appearance/` & `lib/widgets/surfaces/` — 13 fichiers)
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `widgets/appearance/appearance_scope.dart` | `AppearanceScope` : `InheritedNotifier` exposant le `ValueNotifier<Appearance>` courant aux widgets du package. |
| `widgets/appearance/dynamic_font_scope.dart` | `DynamicFontScope` : `InheritedNotifier<DynamicFontManager>` monté par `SuperApp` pour notifier composants, éditeurs et catalogue dès qu'une police Google Fonts est chargée. |
| `widgets/appearance/typed_appearance_scope.dart` | `TypedAppearanceScope<T extends Appearance>` : pont typé raccordant un `ValueNotifier<T>` applicatif au `AppearanceScope` générique avec validation par codec. |
| `widgets/appearance/appearance_settings.dart` | `AppearanceSettings`, `showAppearanceSettingsDialog` : boîte de dialogue complète de configuration du thème, des polices, de la transparence et des slots de style. |
| `widgets/appearance/appearance_style_section.dart` | `AppearanceStyleSection` : section réutilisable d'édition des slots de style avec aperçu en direct. |
| `widgets/appearance/appearance_toolbar.dart` | `AppearanceToolbar`, `ApplicationSelectorScope` : barre d'outils flottante et déplaçable donnant accès au mode édition, aux paramètres d'apparence et, si configuré, au sélecteur d'application. |
| `widgets/appearance/application_selector_dialog.dart` | `ApplicationSelectorDialog` : boîte de dialogue de sélection d'application récente, d'ouverture de dossier sur disque et de création vide ou clonée d'une application sandboxée. |
| `widgets/appearance/appearance_transfer_dialog.dart` | `AppearanceTransferDialog` : dialogue d'import/export JSON et Code Dart des styles et dispositions (presse-papiers, fichier ou vue maximisée dans `CodeEditor`). |
| `widgets/surfaces/interaction_effect_box.dart` | `InteractionEffectBox` : wrapper animant les effets d'interaction au survol et au clic (`pressed`, `scale`, `elevation`, `ripple`). |
| `widgets/surfaces/neon_surface.dart` | `NeonSurface` : rendu du halo lumineux néon externe autour d'un conteneur. |
| `widgets/surfaces/scroll_edge_fade.dart` | `ScrollEdgeFade` : masque de fondu progressif en haut et en bas d'une zone défilante. |
| `widgets/surfaces/styled_surface.dart` | `StyledSurface` : application complète d'un `ContainerStyle` (dégradés, images, flou `liquidGlass`, ombres neumorphiques, bordures, motifs, transformations). |
| `widgets/surfaces/super_container.dart` | `SuperContainer` : conteneur de haut niveau résolvant son `ContainerStyle` depuis `AppearanceScope`, ses états (`SurfaceStyleStates`) et ses liaisons JSON. |
| `widgets/surfaces/surface_image_providers.dart` | `ContainerFillImage` (extension `imageProvider()` / `decorationImage()` sur `ContainerFill`), `SurfaceNetworkImage`, `SurfaceMemoryImage`, `SvgMemoryImage` : résolution et chargement des images de fond (URL réseau, Data URI, Base64, SVG inline). |
| `widgets/surfaces/surface_painters.dart` | `DashedBorderPainter`, `InnerShadowPainter`, `SurfacePatternPainter` : `CustomPainter` pour bordures tiretées/pointillées, ombres intérieures et motifs (`grain`, `lines`, `dots`). |

### 3.7. Widgets de composants (`lib/widgets/components/` — 69 fichiers)
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `widgets/components/component_common.dart` | Utilitaires et mixins partagés entre composants (résolution de styles de ligne, `ComponentStateResolutionMixin`, `runComponentEditorTransaction`, `buildComponentTextStyle`, erreurs de diagnostic et helpers `JsonExtractableState`). |
| `widgets/components/component_property_bindings.dart` | `BoundPropertyParsers` et `ComponentPropertyBindingsMixin` : validation typée et observation réactive des `propertyBindings` JSON partagées entre `SuperValue`, `SuperAction`, `SuperIndicator` et `SuperSeparator`. |
| `widgets/components/json_collection_common.dart` | `ResolvedJsonArraySource`, `resolveJsonArraySource`, `buildNativeComponentConfigFromRegions`, `buildRepeatedRegionZoneContent`, `purgeRemovedComponentSlots`, `confirmRemoveCollectionItemDialog` et `wrapWithConfiguredScrollbar` pour les collections JSON (`SuperListView`, `SuperTable`, `SuperTab`, `SuperTreeView`). |
| `widgets/components/super_component.dart` | Contrat type `SuperComponent<C>` (`id`, `config`, `behaviours`), bases `SuperStatefulComponent` et `SuperStatelessComponent`. Les comportements explicites remplacent ceux de l'apparence pour l'instance, sans les persister ; `null` conserve l'apparence. |
| `widgets/components/super_action.dart` | `SuperAction` : bouton/action configurable (variantes Material 3 `filled`/`tonal`/`elevated`/`outlined`/`text`/`icon` ou `surface`, états, liaisons JSON et comportements). |
| `widgets/components/super_action_visual.dart` | `buildSuperActionVisual`, `buildSuperActionTabVisual`, `SuperActionNavigationScope` et `executeSuperActionClick` : rendu visuel et adaptation en destination de navigation pour `SuperAction`. |
| `widgets/components/super_indicator.dart` | `SuperIndicator` : indicateur / icône d'état configurable avec libellé et badge optionnels, états standards/nommés (`SurfaceStateBinding`) et `propertyBindings`. |
| `widgets/components/super_indicator_visual.dart` | `buildSuperIndicatorVisual` : rendu visuel d'un `SuperIndicator` partagé entre le widget d'exécution et l'aperçu de l'éditeur. |
| `widgets/components/super_separator.dart` | `SuperSeparator` : séparateur (`divider`) ou espaceur (`spacer`) horizontal/vertical avec libellé optionnel, style de trait (`solid`/`dashed`/`dotted`), états et liaisons JSON. |
| `widgets/components/super_separator_visual.dart` | `buildSuperSeparatorVisual` : rendu visuel d'un `SuperSeparator` (trait plein/tireté/pointillé, libellé aligné) partagé entre le widget runtime et l'aperçu de l'éditeur. |
| `widgets/components/super_list_view.dart` | `SuperListView` : liste dynamique liée à un tableau JSON, répétant un gabarit `IterableContent` par ligne avec ajout/suppression et sélection. |
| `widgets/components/super_conditional.dart` | `SuperConditional` : conteneur conditionnel affichant la branche correspondant à la valeur d'une liaison de repository JSON, avec barre de sélection des cas en mode édition. |
| `widgets/components/super_tab.dart` | `SuperTab` : composant d'onglets (`TabBar` + `TabBarView`) en mode statique (vues par onglet) ou dynamique (lié à un tableau JSON). |
| `widgets/components/super_table.dart` | `SuperTable` : tableau multi-colonnes avec colonnes figées à gauche, en-tête, pied, redimensionnement de colonnes et `JsonListScope` par ligne. |
| `widgets/components/super_text_field.dart` | `SuperTextField` : champ de saisie stylable lié à `SuperTextFieldConfig`. |
| `widgets/components/super_tree_view.dart` | `SuperTreeView` : arbre hiérarchique récursif à 2 zones (`header` et `data`) lié à un repository JSON. |
| `widgets/components/super_value.dart` | `SuperValue` : composant d'affichage ou de saisie (`text`, `checkbox`, `switchControl`) avec liaison bidirectionnelle `JsonTextBinding` et états. |
| `widgets/components/internal_widget/array/cw_table_layout.dart` | `CwTableLayout` : moteur de disposition interne synchronisant le défilement horizontal et vertical des colonnes figées et défilantes de `SuperTable`. |
| `widgets/components/internal_widget/array/cw_table_row.dart` | `CwTableRow` : rendu synchronisé d'une ligne de `SuperTable` (états de survol/sélection et `ContainerStyle` partagés entre colonnes figées et corps). |
| `widgets/components/internal_widget/treeview/tree_view.dart` | Primitives internes d'aplatissement, d'expansion/repli et de peinture des connecteurs hiérarchiques pour `SuperTreeView`. |
| `widgets/components/internal_widget/widget_breadcrumb.dart` | Fil d'Ariane interne pour la navigation hiérarchique dans les composants/éditeurs. |
| `widgets/components/internal_widget/widget_overflow.dart` | Gestion du débordement gracieux de widgets dans les barres et zones contraintes. |
| `widgets/components/internal_widget/code_editor.dart` | `CodeEditor`, `CodeEditorConfig` : éditeur de code coloré (`flutter_code_editor` / `highlight`) avec numéros de ligne et pliage. |
| `widgets/components/internal_widget/widget_error_banner.dart` | `WidgetErrorBanner` : bandeau d'affichage des erreurs ou de conformité sous `CodeEditor`. |
| `widgets/components/internal_widget/widget_long_json_viewer.dart` | `LongJsonViewerSelectableColored` : visualiseur optimisé pour les documents JSON volumineux. |
| `widgets/components/internal_widget/widget_scroller.dart` | `WidgetScroller` : conteneur à double défilement (horizontal et vertical). |
| `widgets/components/internal_widget/yaml_browser.dart` | `YamlDoc`, `ParseYamlManager` : analyse et navigation par chemin dans les documents YAML de `CodeEditor`. |
| `widgets/components/native/native_component_common.dart` | `NativePreferredSizeWidget`, helpers de construction des régions et slots pour les composants Material natifs. |
| `widgets/components/native/scaffold_page_layout.dart` | `ScaffoldPageLayout` (`SuperScaffold`) : assemblage d'un `Scaffold` Flutter enrichi (`sidebarStart`, `sidebarEnd`, `headerSpan`, `responsiveSidebarToDrawer`, slot `scaffold:outlet`, ou `CustomScrollView` avec `SliverAppBar`) piloté par `ScaffoldPageConfig` et `NativeComponentConfig`. |
| `widgets/components/native/super_app_bar.dart` | `SuperAppBar` : barre d'application Material 3 (`AppBar` / `SliverAppBar`) à régions éditables (`leading`, `title`, `actions`, `bottom`, `flexibleSpace`). |
| `widgets/components/native/super_bottom_app_bar.dart` | `SuperBottomAppBar` : `BottomAppBar` éditable à 3 régions (`left`, `center`, `right`). |
| `widgets/components/native/super_bottom_navigation_bar.dart` | `SuperBottomNavigationBar` : `BottomNavigationBar` dont les destinations sont des composants `SuperAction`. |
| `widgets/components/native/super_expansible.dart` | `SuperExpansible` : panneau dépliable (`Expansible`) à 2 régions (`header`, `body`) avec liaison booléenne JSON optionnelle. |
| `widgets/components/native/super_menu_anchor.dart` | `SuperMenuAnchor` : menu popup (`MenuAnchor`) à 2 régions (`header` ancre et `body` contenu du menu). |
| `widgets/components/native/super_navigation_rail.dart` | `SuperNavigationRail` : `NavigationRail` vertical éditable (`destinations`, propriétés natives `extended`, `minWidth`, `minExtendedWidth`, `labelType`, `groupAlignment`, `elevation`, `backgroundColor`, `indicatorColor`, `useIndicator`) à largeur adaptative. |
| `widgets/components/super_layout/super_layout.dart` | `SuperLayout`, `SuperLayoutSlot` : widget principal de disposition modulaire en 5 zones cardinales (`north`, `south`, `west`, `east`, `center`) ou en grille. |
| `widgets/components/super_layout/registered_super_layout.dart` | `RegisteredSuperLayout` : connecte un `SuperLayout` au `Registry` et à `AppearanceScope` par son identifiant. |
| `widgets/components/super_layout/iterable_content.dart` | `IterableContent` : composant combinant une surface stylisée (`EditableSurface`) et un `SuperLayout` interne sous un même concept de ligne/carte répétable. |
| `widgets/components/super_layout/layout.dart` | Logique de résolution des slots et de construction de l'arbre d'un `SuperLayout`. |
| `widgets/components/super_layout/layout_view.dart` | `SuperLayoutView` : vue d'exécution/édition assemblant les zones cardinales ou la grille, les poignées de redimensionnement et les cibles de dépôt. |
| `widgets/components/super_layout/zone_layout.dart` | Algorithme de disposition des 5 zones cardinales (`north`, `south`, `west`, `east`, `center`) et calcul des tailles effectives. |
| `widgets/components/super_layout/grid_view.dart` | Rendu et glisser-déposer de `SuperLayout` lorsqu'il est configuré en mode Grille (`SuperLayoutMode.grid`). |
| `widgets/components/super_layout/grid_slot_editor.dart` | Contrôles d'édition du placement en grille (ligne, colonne, rowSpan, colSpan) d'un slot. |
| `widgets/components/super_layout/layout_editor.dart` | Actions de modification structurelle d'un `SuperLayoutConfig` (déplacement, échange, redimensionnement, ajout/suppression de slots). |
| `widgets/components/super_layout/layout_dialogs.dart` | Boîtes de dialogue de configuration d'une zone ou d'un `SuperLayout` (axes, flux `ZoneFlowConfig`, grille, barres de défilement). |
| `widgets/components/super_layout/layout_selection.dart` | `LayoutSelectionController`, `LayoutSelectionScope` : gestionnaire de sélection hiérarchique progressive (clic zone → double-clic enfant) en mode édition. |
| `widgets/components/super_layout/layout_slots.dart` | Modèles internes et helpers de résolution des slots placés dans un `SuperLayout`. |
| `widgets/components/super_layout/layout_reset_shortcut.dart` | Raccourci clavier et action de réinitialisation d'une disposition à ses valeurs par défaut. |
| `widgets/components/super_layout/label_scope.dart` | `LabelScope` : visibilité et survol des badges/labels de zones et de composants en mode édition. |
| `widgets/components/super_layout/slot_implementation.dart` | Façade historique réexportant les contrats de slots, leur assemblage, le viewport et les interactions d'édition. |
| `widgets/components/super_layout/slot_core.dart` | Contrats de slot (`SlotImplementation`, `BuilderSlot`, `InstanceSlot`), politique de dimensionnement et détection des slivers. |
| `widgets/components/super_layout/slot_stack.dart` | Assemblage des slots visibles, de leurs actions et des wrappers de contenu ajusté. |
| `widgets/components/super_layout/slot_render_layout.dart` | Layout flex des slots, calcul de leurs contraintes et mesures internes de redimensionnement. |
| `widgets/components/super_layout/zone_scrollable_viewport.dart` | Défilement des zones, barre de défilement et mesure du viewport associée au layout. |
| `widgets/components/super_layout/slot_drag.dart` | Étiquettes, curseurs, indications de position, `SlotDropTargetStack` (pile à profondeur constante testant le `DragTarget` après le contenu) et `SlotZoneTarget`. |
| `widgets/components/super_layout/labeled_slot.dart` | Sélection, survol, overlay, glissement et redimensionnement d'un slot en mode édition. |
| `widgets/components/super_layout/slot_size_editor.dart` | Éditeur de taille préférée et de contraintes (`SlotSizeConstraints`) d'un slot dans un `SuperLayout`. |
| `widgets/components/super_layout/zone_axis_button.dart` | Bouton rapide de bascule d'axe (`horizontal` / `vertical`) et de paramètres de flux sur une zone en mode édition. |
| `widgets/components/super_layout/zone_interactions.dart` | Cibles de glisser-déposer (`DragTarget`) et retour visuel lors du déplacement de slots ou de zones. |
| `widgets/components/super_layout/zone_resize_handle.dart` | Poignée de redimensionnement interactif entre les zones cardinales (`north`, `south`, `west`, `east`) et `center`. |

### 3.8. Widgets du mode Édition (`lib/widgets/editing/` — 120 fichiers)

Le contrôle partagé `widgets/editing/components/shared/editor_number_field.dart`
expose `EditorNumberField` : badge cliquable et popup numérique ancré.
`StyleSliderField` et `EditorHistorySlider` le réutilisent ; les bornes du
slider restent distinctes des bornes de saisie pour les paramètres extensibles.
| Fichier | Rôle et classes principales |
| :--- | :--- |
| `widgets/editing/addition/component_add_wizard.dart` | `ComponentAddWizard` et `showComponentAddWizard` : façade historique et orchestration des étapes, validations, brouillons et requête finale. Les contrats déplacés restent réexportés depuis ce chemin. |
| `widgets/editing/addition/component_add_contracts.dart` | Contrats des familles, configurateurs, candidats, cibles, placements, scope et requête d'ajout partagés par le wizard et le registre. |
| `widgets/editing/addition/component_add_choice.dart` | Recherche, filtres de famille, cartes d'ajout direct et aperçu du composant sélectionné. Les clés et l'ordre historique des candidats sont conservés. |
| `widgets/editing/addition/component_add_placement.dart` | Panneau de sélection de zone ou de placement relatif, aperçus au survol et choix de taille. |
| `widgets/editing/addition/component_add_size_fields.dart` | Brouillon de taille et champs de dimensions; les contrôleurs restent détenus et libérés par le wizard. |
| `widgets/editing/addition/component_add_configurators.dart` | Catalogue des `ComponentAddConfigurator` branchés sur chaque composant de `Registry.bootstrap()`. |
| `widgets/editing/addition/contextual_add.dart` | Menu et logique d'ajout contextuel rapide (`+`) sur une zone, une région native ou un conteneur vide. |
| `widgets/editing/addition/insertion_plan.dart` | `InsertionPlan` : planification atomique de l'insertion d'un composant et de ses sous-configurations initiales dans `Appearance`. |
| `widgets/editing/addition/forms/add_form_common.dart` | Widgets de formulaire partagés entre les assistants d'ajout de composants. |
| `widgets/editing/addition/forms/container_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `Card` ou `IterableContent`. |
| `widgets/editing/addition/forms/expansible_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperExpansible`. |
| `widgets/editing/addition/forms/list_view_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperListView`. |
| `widgets/editing/addition/forms/menu_anchor_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperMenuAnchor`. |
| `widgets/editing/addition/forms/super_action_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperAction`. |
| `widgets/editing/addition/forms/super_indicator_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperIndicator`. |
| `widgets/editing/addition/forms/super_separator_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperSeparator`. |
| `widgets/editing/addition/forms/super_value_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperValue`. |
| `widgets/editing/addition/forms/conditional_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperConditional`. |
| `widgets/editing/addition/forms/tab_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperTab`. |
| `widgets/editing/addition/forms/table_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperTable`. |
| `widgets/editing/addition/forms/tree_view_add_form.dart` | Formulaire de configuration initiale lors de l'ajout d'un `SuperTreeView`. |
| `widgets/editing/ai/design_system_catalog_dialog.dart` | `DesignSystemCatalogDialog` : galerie modale interactive de sélection, d'inspection Markdown et d'import/collage de fichiers `DESIGN.md`. |
| `widgets/editing/ai/design_system_preview_card.dart` | `DesignSystemMiniPreview`, `DesignSystemPreviewCard`, `VibeDesignSystemBar`, `DesignSystemSelectionResult` : miniatures d'interface, cartes d'aperçu à pastilles hexadécimales et barre compacte de sélection/restylage. |
| `widgets/editing/ai/vibe_auto_improve.dart` | `VibeAutoImproveStep`, `VibeAutoImproveProgress`, `VibeChatAutomationController` : contrôleur et modèles de progression permettant à un hôte (`SuperApp`, `StyleEditBanner`, `SuperDesignerApp`) d'ouvrir le chat Vibe IA et d'exécuter séquentiellement et sans interruption les 6 actions rapides (`Préparer depuis la spec` → `Compléter` → `Améliorer` → `Audit & correction` + lots → `Rendre interactif` → `Données réalistes`) avec suivi et arrêt. |
| `widgets/editing/ai/vibe_chat_dialog.dart` | `VibeChatDialog` : panneau/dialogue de chat IA (« Vibe ») préchargeant et composant `SCREEN_JSON_AI_GUIDE.md`, `REPOSITORY_JSON_AI_GUIDE.md`, `BEHAVIOR_JSON_AI_GUIDE.md`, `SCREEN_DESIGN_AI_GUIDE.md` et un préréglage `DESIGN.md` actif optionnel issu de `DesignSystemCatalog` ou d'un `.md` importé (`warmUp`, `loadStaticGuide`, surchargeable via `customDesignGuide`), construisant un prompt JSON compact (`exportCompactAi` ou `exportScopedAi` ciblé sur `VibeChatScope`, usages compris, avec `filterPatchToScope` limitant composants, styles, comportements et usages au sous-arbre) enrichi de `REPOSITORIES DISPONIBLES`, diffusant la réponse SSE en direct (`streamGemini`, `VibeAiSpeedMode`), isolant les entrées invalides par checkpoint partiel et relance delta incrémentale (`VibeDeltaRecovery`), réglant le niveau de questionnement via slider (`VibeQuestioningLevel`), exposant en bas au-dessus de la saisie une barre d'actions rapides (`VibeQuickActionsBar` : `Préparer depuis la spec` en premier lorsqu'une spec `SpecBridge` est active, puis `Compléter`, `Améliorer`, `Audit & correction`, `Rendre interactif`, `Données réalistes`), présentant les cartes interactives `"askUser"` (`VibeAskUserRequest`), créant/fusionnant transactionnellement les repositories JSON avec réécriture d'alias vers 32 hex, savepoints/rollback et Undo/Redo, puis appliquant le patch via `AppearanceTransfer.applyVibe`. |
| `widgets/editing/ai/vibe_delta_recovery.dart` | `VibeDeltaRecovery`, `VibeSalvageOutcome` : récupération incrémentale des composants, styles, comportements, usages et repositories valides déjà streamés lorsqu'une tentative échoue (erreur de schéma, contrat de région, troncature JSON ou composant détaché), construction du prompt de relance delta ciblé et nettoyage final des brouillons non rattachés. |
| `widgets/editing/ai/vibe_incremental_preview.dart` | `VibeIncrementalPreviewApplier`, `VibeIncrementalPreviewStepResult` : application incrémentale en $O(\Delta)$ des paliers d'aperçu SSE (250 ms) sur l'`Appearance` courante avec réécriture incrémentale des alias de repositories, conservation des `slotSizeConstraints` directes d'enfants reçus avant leur parent et ré-évaluation automatique des entrées différées. |
| `widgets/editing/ai/vibe_live_page_router.dart` | `VibeLivePageRouter`, `VibeRouteTarget`, `VibeStepNavigationDecision` : résolution dynamique (avec cache d'index de sous-arbres par `Appearance`) de la page du catalogue (`EditorPageCatalog`) ou de la route racine codée (`'/'`) propriétaire des composants, styles et comportements en cours de streaming ou de patch IA afin d'afficher automatiquement la page en cours de construction. |
| `widgets/editing/ai/vibe_plan_card.dart` | `VibePlanCard` : carte interactive affichant les lots d'un `VibeExecutionPlan`, leur progression et les actions (`Exécuter les lots`, `Annuler`, `Arrêter`, `Réessayer ce lot`, `Ignorer ce lot`). |
| `widgets/editing/ai/vibe_repository_applier.dart` | `VibeRepositoryPromptFormatter`, `VibeRepositoryPatchValidator`, `VibeRepositoryApplier`, `VibeRepositoryTurnTransaction`, `VibeRepositoryPatchEntry`, `VibeRepositoryPatchMode`, `rewriteVibePatchRepositoryAliases` : formatage borné de `REPOSITORIES DISPONIBLES` (données et `jsonSchema`), validation stricte des patches `"repositories"` (`merge`/`replace`, `"jsonSchema"`, interdiction du préfixe `@` et des caractères réservés de `JsonAttributePath`), réécriture des alias `snake_case` vers leurs identifiants 32 hex dans `"vibe"`, suivi transactionnel des schémas modifiés via outil (`applyJsonSchemaFromTool`, `assertAllSchemasValid`) et transaction idempotente SSE/finale avec `rollback()` et callbacks Undo/Redo. |
| `widgets/editing/behaviors/behavior_event_picker.dart` | `BehaviorEventPicker` : sélecteur catégorisé d'événement déclencheur (`BehaviorEvent` par `BehaviorEventCategory`) mettant en avant les événements recommandés pour le type de composant édité. |
| `widgets/editing/behaviors/behavior_validator_editor.dart` | `BehaviorValidatorEditor` : éditeur visuel des conditions de garde (`BehaviorValidator` : source `self`/`component`/`binding`, opérateur, valeur attendue et composites `all`/`any`/`not`). |
| `widgets/editing/behaviors/component_behavior_editor.dart` | `ComponentBehaviorWizard` : assistant de comportements à 3 paramètres (événement, validateur optionnel, action) couvrant navigation, événements, changement de style/visibilité/état (`setStyle`, `setVisibility`, `setState`), scripts JavaScript contrôlés, taille liée, état lié, info-bulle, recherche de provider, commande de datasource, génération PDF et création de ligne. |
| `widgets/editing/behaviors/datasource_action_settings.dart` | `DatasourceActionSettings`, `DatasourceActionDraft` : sélection de la datasource, de la commande et du tri pour l'action `datasource`, avec accès au gestionnaire. |
| `widgets/editing/behaviors/search_provider_settings.dart` | `SearchProviderSettings` : sélection d'un provider pour l'action `searchProvider`, avec accès au gestionnaire. |
| `widgets/editing/behaviors/state_behavior_settings.dart` | `BehaviorTargetComponentSelector`, `SetVisibilityBehaviorSettings`, `SetStateBehaviorSettings` : panneaux de configuration des cibles, de la visibilité (`setVisibility`) et des états interactifs (`setState`). |
| `widgets/editing/behaviors/style_behavior_settings.dart` | `SetStyleBehaviorSettings` : panneau de configuration de `setStyle` (cible, opération `apply`/`toggle`/`reset`, état nommé, couleurs `EditorColorTile`, bordure, rayon, opacité, élévation, typographie et transition). |
| `widgets/editing/components/native_component_editor.dart` | Point d'entrée public de l'éditeur générique des propriétés et régions d'un composant Material natif (`NativeComponentConfig`). |
| `widgets/editing/components/native_editor/native_region_slot.dart` | Contrats de région (`NativeRegion`) et slots d'adaptation de taille préférée (`NativePreferredSizeWidget`, `NativeWidgetSlot`, `NativeInstanceSlot`). |
| `widgets/editing/components/native_editor/native_property_control.dart` | Contrôles d'édition de propriétés déclaratives (`buildNativePropertyControl`) et délégué de flux (`NativeRegionFlowDimensionDelegate`). |
| `widgets/editing/components/native_editor/native_editor_selection.dart` | Extension `NativeComponentEditorSelection` : enregistrement `LayoutSelection`, sélection des régions/slots, actions d'axe et infobulles. |
| `widgets/editing/components/native_editor/native_editor_dialogs.dart` | Extension `NativeComponentEditorDialogs` : boîte de dialogue `configure()` et ouverture de l'éditeur de flux de région. |
| `widgets/editing/components/native_editor/native_editor_slots.dart` | Extension `NativeComponentEditorSlots` : résolution des slots (`slotsFor`), renommage d'instance et dimensionnement (`preferredSizeFor`, `_editSize`). |
| `widgets/editing/components/native_editor/native_editor_addition.dart` | Extension `NativeComponentEditorAddition` : assistant d'ajout (`add`) et insertion contextuelle autour d'un slot ou dans une région. |
| `widgets/editing/components/native_editor/native_editor_interactions.dart` | Extension `NativeComponentEditorInteractions` : glisser-déposer de slots (`_moveSlot`) et actions d'encapsulation (`wrapActionsForSlot`, `wrapActionsForRegion`). |
| `widgets/editing/components/native_editor/native_editor_regions.dart` | Extension `NativeComponentEditorRegions` : rendu des slots, régions Box/Sliver et cible de dépôt/overlays partagés (`_buildRegionZoneTarget`). |
| `widgets/editing/components/native_shape_editor.dart` | Éditeur visuel de forme Material (`NativeShapeConfig`). |
| `widgets/editing/components/shared/component_state_editor_host.dart` | Hôte générique d'édition multi-états et mixin de formulaire feuille (`ComponentStateEditorHost`, `ComponentStateAdapter`, `ComponentLeafFormMixin`, `showStatefulComponentEditorDialog`). |
| `widgets/editing/components/shared/editor_color_fields.dart` | Contrôles de couleurs, liaisons par propriété et champs de boîte partagés (`BoundHexColorField`, `ThemeResetColorTile`, `EditablePropertyBindingScope`, `ComponentEditorPreviewCard`, `buildComponentBoxDimensionFields`). |
| `widgets/editing/components/shared/editor_segmented_field.dart` | Sélecteur segmenté compact avec presets et interrupteur sans marge (`EditorSegmentedField`, `EditorSegmentOption`, `EditorSwitchTile`). |
| `widgets/editing/components/shared/component_typography_controls.dart` | Contrôles et constructeur complet de section typographique (`ComponentFontFamilyField`, `ComponentFontWeightField`, `ComponentItalicSegmentField`, `ComponentTextAlignSegmentField`, `buildComponentTypographyFields`). |
| `widgets/editing/components/shared/surface_quick_controls_section.dart` | Section réutilisable des effets et réglages rapides de surface (`buildSurfaceQuickControlsSection`). |
| `widgets/editing/components/shared/collection_editor_controls.dart` | Contrôles de liaison de collection JSON et éditeur de colonnes de table (`CollectionRepositorySourceFields`, `SuperTableColumnsEditor`, `verifyCollectionBindingTarget`). |
| `widgets/editing/components/super_action_editor.dart` | Fenêtre d'édition complète d'un `SuperAction` (contenu, icône, couleurs, typographie, surface, états, liaisons JSON, comportements). |
| `widgets/editing/components/super_indicator_editor.dart` | Fenêtre d'édition complète d'un `SuperIndicator` (icône, libellé, badge/surface, typographie, états standards/nommés, liaisons JSON). |
| `widgets/editing/components/super_separator_editor.dart` | Fenêtre d'édition complète d'un `SuperSeparator` (type divider/spacer, orientation, style de trait, libellé, états, liaisons JSON). |
| `widgets/editing/components/super_list_view_editor.dart` | Fenêtre d'édition d'un `SuperListView` (liaison JSON, dimensions de ligne, ajout/suppression, message vide). |
| `widgets/editing/components/super_conditional_editor.dart` | Fenêtre d'édition d'un `SuperConditional` (cas nommés, branche par défaut, maintien d'état, liaison JSON). |
| `widgets/editing/components/super_tab_editor.dart` | Fenêtre d'édition d'un `SuperTab` (mode statique/dynamique, onglets, indicateur, style de barre, liaison JSON). |
| `widgets/editing/components/super_table_editor.dart` | Fenêtre d'édition d'un `SuperTable` (colonnes, largeurs/fillPercent, colonnes figées, en-tête/pied, liaison JSON). |
| `widgets/editing/components/super_text_field_settings.dart` | Dialogue de paramètres d'un `SuperTextField`. |
| `widgets/editing/components/super_tree_view_editor.dart` | Fenêtre d'édition d'un `SuperTreeView` (liaison JSON, `childrenKey`, largeur `header`, indentation, connecteurs). |
| `widgets/editing/components/super_value_editor.dart` | Fenêtre d'édition complète d'un `SuperValue` (mode affichage/saisie, type texte/checkbox/switch, typographie, états, liaison JSON). |
| `widgets/editing/dialogs/component_rename_dialog.dart` | `showComponentRenameDialog`, `ComponentRenameDialog`, `ComponentRenameResult` : dialogue Renommer saisissant le nom et l'usage du composant (clé de traduction pré-remplie depuis le nom pour un texte d'explication). |
| `widgets/editing/dialogs/editor_dialog.dart` | `showEditorDialog` : affichage de boîtes de dialogue d'édition ancrées et déplaçables sans masquer la cible éditée. |
| `widgets/editing/dialogs/editor_dialog_header.dart` | `EditorDialogHeader` : barre de titre standard des dialogues d'édition avec glisser-déposer et bouton de fermeture. |
| `widgets/editing/dialogs/editor_tabbed_wizard.dart` | `EditorTabbedWizard` : structure à onglets réutilisable pour les fenêtres d'édition complexes. |
| `widgets/editing/dialogs/editor_target_selector.dart` | Sélecteur permettant de basculer entre les cibles parentes/enfants lors de l'ouverture d'un éditeur. |
| `widgets/editing/dialogs/super_value_json_extract_dialog.dart` | Façade historique et dialogue d'extraction, propriétaire des contrôleurs, de la sauvegarde et des notifications. |
| `widgets/editing/dialogs/json_extract/extract_contracts.dart` | Contrats des cibles extractibles, des blocs détectés et des options de récurrence. |
| `widgets/editing/dialogs/json_extract/extract_detection.dart` | Parcours des slots, alignement des champs et détection de groupes récurrents. |
| `widgets/editing/dialogs/json_extract/extract_payload.dart` | Construction pure du document JSON et des chemins de liaison correspondants. |
| `widgets/editing/dialogs/json_extract/extract_list_conversion.dart` | Conversion des occurrences d'un groupe en `SuperListView` avec bindings, gabarit et nettoyage. |
| `widgets/editing/dialogs/json_extract/extract_sections.dart` | Contrôles de récurrence et cartes de configuration transmises par callbacks. |
| `widgets/editing/dialogs/json_extract/component_data_wizard.dart` | Sélecteur de cible, inventaire des liaisons et ouverture des repositories liés. |
| `widgets/editing/history/editor_history.dart` | `EditorHistoryController`, `EditorHistoryScope`, `EditorHistorySideEffect` : pile Undo / Redo capturant les instantanés d'`Appearance` et les effets compagnons asynchrones sur les repositories JSON (`addTransactionSideEffect`, `undoAsync`, `redoAsync`). |
| `widgets/editing/icons/material_icon_picker.dart` | `MaterialIconPicker` : sélecteur visuel d'icônes Material avec recherche instantanée dans `MaterialIconCatalog`. |
| `widgets/editing/overlay/editor_lasso.dart` | `EditorLassoResolver`, `EditorLassoController`, `EditorLassoPainter` : sélection au lasso (`Ctrl` + clic gauche, multi-tracés) en mode édition, résolution géométrique hiérarchique sur `VibeMountedSlotIndex` et définition du `VibeChatScope` Vibe IA. |
| `widgets/editing/overlay/editor_page_annotations.dart` | Contrôleur et portée locale des annotations temporaires Alt + clic gauche ; surface de capture PNG de la page visible et exclusion des outils flottants. Activés explicitement par SuperDesigner, y compris sa preview SpecForge, sans persistance dans Appearance. |
| `widgets/editing/overlay/editor_overlay.dart` | Superposition globale du mode édition coordonnant les cadres de sélection, les badges et les poignées. |
| `widgets/editing/overlay/editor_resize_handle.dart` | Poignées carrées de 8 px (zone de saisie de 32 px) aux coins et côtés pour redimensionner un slot à la souris. |
| `widgets/editing/overlay/editor_silent_clip_indicator.dart` | `EditorSilentClipIndicator`, `RenderEditorSilentClipIndicator`, `EditorSilentClipWarningPainter` : détection sans impact géométrique et contour hachuré d'avertissement en mode édition lorsqu'un `RenderBox` enfant déborde d'un parent ayant `clipBehavior != Clip.none`. |
| `widgets/editing/overlay/editor_zone_badge.dart` | `EditorZoneBadge`, `EditorZoneHighlight`, `EditorSelectionBorder` : badges déplaçables et contours de survol/sélection des zones et composants. |
| `widgets/editing/overlay/editor_zoom.dart` | Moteur animé, contrôleur, portée, raccourcis de zoom/panoramique et interception du lasso `Ctrl` + clic gauche du canevas en mode édition. |
| `widgets/editing/overlay/editor_zoom_options.dart` | Options immuables du zoom, seuil de grande cible et constantes par défaut partagées. |
| `widgets/editing/overlay/editor_zoom_controls.dart` | Barre flottante, délégué de placement et dialogue de réglage des options du zoom. |
| `widgets/editing/diagnostics/diagnostic_log_panel.dart` | `DiagnosticLogPanel`, `DiagnosticLogBannerButton`, `showDiagnosticLogDialog` : bouton badge coloré par gravité maximale et panneau interactif de consultation/filtrage temps réel des erreurs typées (`debugEntries`). |
| `widgets/editing/overlay/style_edit_banner.dart` | `StyleEditBanner` : bannière déplaçable du mode édition hébergeant les contrôles rapides, le bouton badge du journal d'erreurs et le panneau latéral Vibe IA (raccourci global `F1`, en mode édition comme hors mode édition). |
| `widgets/editing/pages/editor_page_manager.dart` | Gestionnaire des pages de l'application (`EditorPageCatalog` : création, renommage, duplication, suppression, page d'accueil). |
| `widgets/editing/spec_bridge/spec_bridge_sync_dialog.dart` | `SpecBridgeSyncDialog` : boîte de dialogue de chargement, d'analyse de diff et de résolution de conflits d'un dossier de specs SuperSpecForge. |
| `widgets/editing/spec_bridge/spec_bridge_inspector_panel.dart` | `SpecBridgeInspectorPanel` : panneau de consultation des specs de la page active (bindings copiables, slots, champs, règles, maquettes, navigation, resynchronisation et bascule vers Vibe IA). |
| `widgets/editing/repositories/calculated_attributes_dialog.dart` | `CalculatedAttributesDialog` : éditeur visuel et testeur en direct des champs calculés JavaScript (`CodeEditor` JS, sélection de portée `scope`, badges d'exemples en `Wrap`, aperçu des résultats) par repository. |
| `widgets/editing/repositories/floating_repository_editor.dart` | `openFloatingRepositoryEditor`, `openBoundRepositoryOrManager` : fenêtres flottantes non modales d'édition JSON synchronisées avec les repositories. |
| `widgets/editing/repositories/floating_repository_shortcut.dart` | `FloatingRepositoryShortcut`, `resolveSelectedBoundRepositoryId`, `openSelectedComponentRepositoryEditor` : raccourci global `F2` ouvrant l'éditeur JSON flottant sur le `binding` du composant sélectionné ou, à défaut, sur celui de son premier enfant lié (avec repli sur `JsonRepositoryManager`). |
| `widgets/editing/repositories/js_calculated_examples.dart` | `JsCalculatedExample`, `buildJsCalculatedExamples` : générateur de badges d'exemples JS (modèles génériques QuickJS + modèles adaptés au document JSON et à la portée courante). |
| `widgets/editing/repositories/json_repository_manager.dart` | Éditeur et gestionnaire des documents `JsonRepositoryDocument` (import/export JSON, édition de schéma/données). |
| `widgets/editing/repositories/repository_binding_fields.dart` | Champs d'interface réutilisables pour sélectionner un repository et un chemin `JsonTextBinding` avec autocomplétion. |
| `widgets/editing/repositories/repository_schema_dialog.dart` | `RepositorySchemaDialog` : association, édition JSON, test en direct, inférence et dissociation du JSON Schema d'un repository. |
| `widgets/editing/datasources/datasource_form.dart` | `DatasourceForm`, `DatasourceDraft` : formulaire des providers par opération, de la clé, du tri, de la pagination et de l'état de recherche. |
| `widgets/editing/datasources/datasource_manager.dart` | `DatasourceManager` : gestionnaire des datasources (création, test, sauvegarde, lancement de la recherche, suppression protégée). |
| `widgets/editing/providers/data_provider_manager.dart` | Gestionnaire des providers HTTP : création, test, sauvegarde, recherche et suppression. |
| `widgets/editing/providers/http_provider_form.dart` | Formulaire de configuration HTTP et des repositories de filtre, cible et indicateurs. |
| `widgets/editing/slots/editable_single_child.dart` | Conteneur éditable monoenfant (utilisé notamment pour la région `child` d'une `Card`). |
| `widgets/editing/slots/editable_surface.dart` | `EditableSurface` : surface interactive en mode édition permettant d'éditer son `ContainerStyle`, son contenu et ses états. |
| `widgets/editing/slots/editor_context_menu.dart` | `EditorContextMenu`, `VibeChatScope`, `VibeChatScopeTarget` : modèles (mono et multi-cibles) et `InheritedWidget` du menu contextuel riche du mode édition (`EditorSlotAction`, `EditorContextMenuEntry`, pastille de couleur). |
| `widgets/editing/slots/editor_context_menu_dialog.dart` | `part of 'editor_slot.dart'` : route popup, hôte flottant non-modal épinglable (`editor-context-menu-pin`), carte déplaçable et délégué de positionnement du menu contextuel. |
| `widgets/editing/slots/editor_selection_outline.dart` | `part of 'editor_selection_region.dart'` : animation et peintre `EditorSelectionOutline` du cadre de sélection et de survol. |
| `widgets/editing/slots/editor_selection_region.dart` | `EditorSelectionRegion` : détection des clics/doubles-clics et sélection hiérarchique progressive d'un composant ou d'une zone. |
| `widgets/editing/slots/editor_slot.dart` | `EditorSlot`, `EditorSlotState`, `StyleEditScope` : wrapper d'édition universel autour d'un slot de composant (cycle de vie, survol/highlight, rendu Box/Sliver). |
| `widgets/editing/slots/editor_slot_export.dart` | `part of 'editor_slot.dart'` (`EditorSlotExportExtension`) : inspection du graphe vivant des composants et export JSON/Dart ou ouverture IA ciblée. |
| `widgets/editing/slots/editor_slot_menu.dart` | `part of 'editor_slot.dart'` (`EditorSlotMenuExtension`) : construction et ouverture du menu contextuel hiérarchique (`openMenu`, badges, indicateurs, actions rapides). |
| `widgets/editing/slots/editor_slot_targets.dart` | `part of 'editor_slot.dart'` (`EditorSlotTargetsExtension`) : renommage et usage (transaction undo unique), résolution contextuelle et collecte des cibles (`editableChain`, insertions, comportements, données). |
| `widgets/editing/slots/provided_slot_scope.dart` | `ProvidedSlotScope` : portée transmettant les métadonnées et actions du slot parent aux sous-composants. |
| `widgets/editing/slots/sliver_pointer_region.dart` | `part of 'editor_selection_region.dart'` : `BoxPointerRegion` (`RenderProxyBox` à profondeur constante), `SliverSlotScope` et `SliverPointerRegion` (`RenderProxySliver`). |
| `widgets/editing/slots/slot_removal.dart` | Logique de suppression sécurisée d'un slot et nettoyage de ses configurations via `EditorPageGraph`. |
| `widgets/editing/slots/slot_size_editor.dart` | `SlotSizeDimensionDelegate`, `showSlotSizeEditor` : dialogue et contrôles d'édition fine des contraintes `SlotSizeConstraints` d'un slot. |
| `widgets/editing/slots/slot_size_preview.dart` | `part of 'slot_size_editor.dart'` : aperçu géométrique interactif (Layout / Zone / Slot) dans l'éditeur de taille de slot. |
| `widgets/editing/slots/slot_wrapping.dart` | Actions permettant d'envelopper un composant existant dans une `Card` ou un `SuperLayout`, ou de le désenvelopper. |
| `widgets/editing/states/editor_state_controls.dart` | Contrôles génériques d'édition des surcharges d'états (`hover`, `selected`, `automatic`, états métier `named`). |
| `widgets/editing/styles/container_style_dialog.dart` | Ouverture de l'éditeur de `ContainerStyle` dans une fenêtre de dialogue flottante. |
| `widgets/editing/styles/container_style_editor.dart` | `ContainerStyleEditor` : éditeur complet d'un `ContainerStyle` (système de design, fond, dégradé, image, coins, bordures, ombres, néon, états). |
| `widgets/editing/styles/editor_color_tile.dart` | `EditorColorTile` : sélecteur partagé repliable, palette/roue personnalisée et recherche de rôles Material 3. |
| `widgets/editing/styles/independent_spacing_editor.dart` | Éditeur de marges/paddings/rayons/bordures uniformes ou indépendants par côté/coin. |
| `widgets/editing/styles/scrollbar_style_editor.dart` | Éditeur visuel d'un `ScrollbarStyleConfig`. |
| `widgets/editing/styles/style_editor_panel.dart` | Panneau modulaire d'édition des sections d'un style de surface. |
| `widgets/editing/styles/style_extras_controls.dart` | Contrôles d'édition des effets avancés (`ShadowSpec`, `InnerShadow`, `NeonStyle`, `SurfacePattern`, `SurfaceTransform`, `backdropBlur`). |
| `widgets/editing/styles/surface_state_controls.dart` | Interface de sélection et de surcharge des propriétés de `SurfaceStyleStates`. |

---

## 4. Table de routage rapide pour l'IA : Où intervenir ?

| Besoin | Fichiers à consulter / modifier |
| :--- | :--- |
| **Ajouter ou modifier un composant du catalogue** | `lib/models/<comp>_config.dart` → `lib/models/component_config.dart` → `lib/models/json_syntax.dart` → `lib/theme/appearance.dart` & `default_appearance.dart` → `lib/models/registry.dart` → `lib/services/pages/editor_page_graph.dart` → `lib/widgets/components/<comp>.dart` → `lib/widgets/editing/components/<comp>_editor.dart` → `SCREEN_JSON_AI_GUIDE.md` |
| **Ajouter une propriété visuelle sur les cartes/surfaces** | `lib/theme/container_style.dart` (et `container_fill.dart` / `style_extras.dart`) → `lib/theme/surface_style_states.dart` → `lib/widgets/surfaces/styled_surface.dart` → `lib/widgets/editing/styles/container_style_editor.dart` → `SCREEN_JSON_AI_GUIDE.md` |
| **Modifier la résolution des liaisons JSON ou `[?]`** | `lib/models/json_text_binding.dart` → `lib/services/repositories/json_list_scope.dart` → `lib/services/repositories/json_repository_binding.dart` |
| **Ajouter ou modifier un provider / une recherche d'API** | `lib/models/providers/` → `lib/services/providers/` → `lib/models/behaviours/search_provider_action.dart` → `lib/widgets/editing/providers/` & `lib/widgets/editing/behaviors/search_provider_settings.dart` |
| **Ajouter ou modifier une datasource Search / CRUD** | `lib/models/datasources/` → `lib/services/datasources/datasource_registry.dart` → `lib/models/behaviours/datasource_action.dart` → `lib/widgets/editing/datasources/` & `lib/widgets/editing/behaviors/datasource_action_settings.dart` |
| **Modifier l'import/export JSON, le client Gemini, le catalogue `DESIGN.md` ou l'application d'un patch Vibe IA** | `lib/ai/gemini_rest_client.dart` → `lib/ai/call_gemini.dart` → `lib/ai/design_system_catalog.dart` & `lib/ai/design_md_parser.dart` → `lib/ai/vibe_ask_user.dart` → `lib/ai/vibe_stream_parser.dart` → `lib/services/appearance/appearance_codec.dart` & `default_appearance_codec.dart` → `lib/services/appearance/appearance_transfer.dart` → `lib/widgets/editing/ai/vibe_repository_applier.dart`, `design_system_catalog_dialog.dart`, `design_system_preview_card.dart` & `vibe_chat_dialog.dart` → `SCREEN_JSON_AI_GUIDE.md`, `REPOSITORY_JSON_AI_GUIDE.md` & `BEHAVIOR_JSON_AI_GUIDE.md` |
| **Ajouter ou modifier un événement, validateur ou action de comportement** | `lib/models/behaviours/behavior_event.dart`, `behavior_validator.dart` & `lib/models/component_behavior.dart` → `lib/services/behaviors/` (`component_runtime_value_registry.dart`, `behavior_validator_evaluator.dart`, `collection_view_transform.dart`, `behavior_dispatcher.dart`) → `lib/widgets/editing/behaviors/` (`component_behavior_editor.dart`, `behavior_event_picker.dart`, `behavior_validator_editor.dart`) → `BEHAVIOR_JSON_AI_GUIDE.md` & `SCREEN_JSON_AI_GUIDE.md` |
| **Modifier la sélection, le glisser-déposer ou le redimensionnement en édition** | `lib/widgets/components/super_layout/layout_selection.dart` → `lib/widgets/components/super_layout/layout_view.dart` → `lib/widgets/editing/slots/editor_slot.dart` → `lib/widgets/editing/overlay/editor_resize_handle.dart` |

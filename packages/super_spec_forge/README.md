# super_spec_forge

Application Flutter Desktop et bibliothèque Dart de conception de cahier des charges, d'objets métiers et de règles de gestion à partir d'une idée, guidée par un wizard multi-étapes d'agents IA spécialisés.

Le fil d’Ariane de la barre d’application situe la page ouverte : projet, rubrique, page, puis étape du wizard (`Atlas › Spécifier › Besoin métier › Lexique métier`) ou élément sélectionné (`Concevoir › Modèles et contrats › Client`).

Dans **Affichage › Réglages avancés** (barre d’application), la bascule
**Chat AI** masque ou réaffiche les chats IA de gauche, leur rail replié et leur
séparateur. Le contenu principal occupe alors toute la largeur disponible.
Les chats restent visibles par défaut ; le réglage est mémorisé localement,
indépendamment du mode Lecteur/Éditeur et des réglages de visibilité par page.

Le menu suit la vie du projet : **Mon projet**, **Entreprise**, puis
**Application**. Il se réduit à ses icônes sur une fenêtre étroite ou avec le
bouton en bas du menu.

Chaque étape du projet (Cadrer, Spécifier, Évaluer, Concevoir, Construire) a sa
teinte, reprise dans le menu, le fil d’Ariane, le filet de la barre et l’accueil.
**Étape actuelle** signale où en est la feature active, quelle que soit la page
ouverte.

Dans le menu, les pages secondaires pour le rôle actif restent
cliquables et portent un œil « Lecture seule pour ce rôle ». Light, Normal,
Expert et le niveau métier ne changent pas l’accès en édition. Une entrée grisée reste
indisponible (« Sans objet », par exemple). Ce réglage local ne constitue pas
un système d’autorisation par compte.

Le menu propose :
- **Recherche `Ctrl+K`** : pages, étapes, anciens noms et contenus indexés du workspace.
- **Accueil** : prochaine action et avancement déduits des étapes suivies, raccourcis par rôle, pages récentes. Quand toutes les demandes de build d’une feature sont terminées, l’action devient **Clôturer la feature**, puis **Projet clos** quand il n’en reste aucune ouverte.
- **Cadrer** : la citation d’Alberto Brandolini et son illustration figurent en bas de la rubrique, sauf en mode Light.
- **Cadrer › Brief et découpage** : une étape 3 « Partages » réunit les objets métiers communs à plusieurs features. Chaque feature indique si elle a des écrans ; sans choix, elle suit le projet.
- **Spécifier › Avancement du projet** : carte des features par étape (validé, en cours, décision attendue, à faire) ; un clic ouvre l'étape ou les décisions de la feature.
- **Spécifier › Reste à faire**, en dernier après **Scénarios de test** : questions ouvertes et impacts forts regroupés entre features, constats d'audit à compléter ou à ignorer un par un, remarques à ignorer en lot, et déclaration d'un projet sans écran. La page suit la présentation de **Clôturer** : avancement du projet, trois étapes (**Décider**, **Compléter**, **Nettoyer**) en accès libre et groupes repliables. Elle s'ouvre sur la première étape non réglée, se filtre par feature ou sur les seules erreurs, et garde son état quand on part corriger un constat.
- **Évaluer › Sécurité by design** : 12 contrôles, rangés en cinq thèmes repliables et filtrables par état, cherchés dans les exigences et les règles de toutes les features (authentification, habilitations, RGPD, chiffrement, traçabilité…), données sensibles reconnues dans les objets métier et points d'entrée sans protection déclarée. L'onglet Points d'entrée liste aussi, sans IA, les écritures REST et GraphQL dont l'idempotence n'est décrite ni sur la fiche ni dans un cas d'usage lié ; PUT et DELETE n'y figurent que s'ils sont déclarés non idempotents. L'onglet Appels partenaires liste les écritures vers une application externe (ou une cible non précisée) dont le timeout n'est pas traité : relance sans clé d'idempotence, aucun délai maximal, ou suite non décrite. Il rappelle aussi quand relancer. Une nouvelle fiche d'appel sortant qui écrit (REST ou GraphQL) prévoit 0 relance par défaut ; les fiches déjà enregistrées gardent leur réglage. Un contrôle absent s'ajoute au cahier des charges en un clic, ou s'écarte pour tout le projet avec une justification datée, enregistrée dans `project.json` et reprise dans l'export Markdown. Une négation courante (« pas de MFA prévu ») n'est pas comptée et reste signalée ; une exigence formulée par la négative (« aucun accès sans MFA ») l'est. Chaque contrôle mentionné liste les features concernées qui n'en parlent pas. Le relevé est automatique et ne remplace pas une revue de sécurité. Le chat **Architecte sécurité IA** (`SecurityDesignAiAgent`) cherche des failles de conception en neuf familles (surconsommation d'API, c'est-à-dire un appel critique non idempotent exécutable x fois, partenaire sans réponse après un timeout, détournement d'une fonction, accès, exposition de données, intégrité, disponibilité, dépendances externes, détection). Chaque faille porte un scénario, un indice et une exigence proposée, que l'équipe ajoute au cahier des charges ou écarte avec un motif ; l'IA ne peut pas modifier une faille déjà traitée. Failles et conversation sont enregistrées dans `project.json`.
- **Concevoir** : **API** regroupe la reprise des objets métier, les modèles et contrats, les Value Objects, les cas d’usage, les entrées et les sorties. **Front** regroupe les écrans et formulaires, la navigation et les accès, et le design system.
- **Assistant** : chat de la page s'il existe, sinon questions transverses à droite.
- **Affichage** : réglages du prisme, taille de l'interface et visibilité de la page.
- **Relais** : indique qui a la main sur chaque feature (Produit, Architecte, Dev), sans bloquer de droits. Il est enregistré dans `feature.json` (`handoff`) et suit donc Git.

Dans Event Storming, **Maximiser** ouvre la frise dans une page plein écran.
La flèche de retour, Échap ou le retour système ramène à l'atelier ; les
modifications restent synchronisées avec le projet.

### Style « verre »

Cartes et panneaux partagent `SpecForgeGlass` (`lib/widgets/spec_forge_glass.dart`) :
une `Card` sans `color` ni `shape` prend ce style par le thème, un encart utilise
`SpecForgeGlass.panel` et un fond de panneau ou de liste `SpecForgeGlass.fill`.
Une couleur fixe (`Colors.green.shade700`…) passe par `SpecForgeGlass.tone`, qui
l'éclaircit en thème sombre. Ne pas ajouter de `BackdropFilter` : le fond
(`SpecForgeGlassBackdrop`) est déjà un dégradé doux. Un élément posé au-dessus
d'un canevas garde un fond opaque. Une fenêtre aussi : son fond et son
filet viennent du thème (`SpecForgeGlass.dialogTheme`), seul son contenu est en verre. Sur les cartes de rubrique, le chiffre clé est
déduit du sous-titre (`DesignLinkMetric`) et l'état s'ajoute avec `DesignLinkStatus`.

## Étapes du wizard IA de spécification métier

1. **Lexique métier** (`Ubiquitous Language Expert`) : définition des termes canoniques, synonymes à unifier, sigles et conventions de vocabulaire.
2. **Cadrage & Acteurs** (`Product Strategist`) : clarification de l'idée, objectifs, personas, contraintes et hors-périmètre.
3. **Cahier d’exigence** (`Business Analyst`) : modules fonctionnels, exigences (MoSCoW), capacités fonctionnelles et exigences non fonctionnelles.
4. **Objets métiers** (`Domain Modeler`) : entités structurées JSON Schema avec sous-objets, attributs typés (≤ 200/objet, ≤ 200 lignes/tableau), relations (`1:1`, `1:N`, `N:M`) et cycles de vie.
5. **Example Mapping** (`Example Mapper`) : atelier BDD à 4 couleurs (Story **Jaune**, Règles **Bleues**, Exemples concrets **Verts**, Questions ouvertes **Rouges**) pour affiner les objets métiers, injecter des exemples JSON Schema, promouvoir des règles en `RG-xxx` et alimenter les fixtures/Gherkin QA.
6. **Règles de gestion** (`Rule Architect`) : règles `RG-xxx` de validation, calcul, transition d'état, permission et déclencheur (`Quand / Si / Alors`). Le bouton **Règle détaillée** de chaque carte ouvre un dialogue avec un chat IA dédié (Analyste règles de gestion) à gauche, un éditeur Markdown (barre d'outils, aperçu en direct, tableaux, Mermaid, images jointes via `attachment:nom`, collage d'images par Ctrl+V) et une zone de pièces jointes (Excel `.xlsx`, Word `.docx` convertis en Markdown pour l'IA, PDF, images, CSV…) à droite ; le tout est persisté dans `BusinessRuleSpec.detailedSpec` / `detailAttachments` / `detailChatMessages`.
7. **Revue & Export** (`Consistency Auditor`) : analyse de cohérence inter-étapes, export des livrables et **promotion sélective des objets métiers vers l'espace Design** (choix du domaine cible, du type DSL et de la résolution de conflit par objet). Le bouton **Clôturer l’étape** valide la revue sans changer d'atelier.

## Wizard UX & Parcours (6 étapes en aval)

Dans la **preview UX SuperDesigner** (« Maquette »), **Alt + glisser gauche**
dessine sur la page visible. Le chat **F1** propose **Joindre la page annotée**
et le menu **Dessins** (annuler le dernier trait / tout effacer). La capture PNG
exclut les panneaux SpecForge, le chat et les outils flottants ; elle est ajoutée
au brouillon sans envoi automatique. Les annotations sont temporaires et
effacées au changement de page, de preview ou de taille, sans modifier les
spécifications ni les fichiers de l'application.

Accessible depuis **Spécifier › Parcours et écrans**, ce second wizard exploite directement le `SpecForgeProject` actif (personas, capacités fonctionnelles, exigences, objets métiers et règles `RG-xxx`) et permet un enrichissement additif non destructif (`additive_safe`) des objets/attributs métiers et des règles `RG-xxx` :

1. **Parcours utilisateurs & Flows** (`User Journey Architect`) : parcours bout-en-bout (`JRN-xxx`), étapes séquentielles, embranchements et critères de succès par persona et canal cible.
2. **Architecture & Navigation** (`Information Architect`) : arborescence des routes typées (`EditorPageType`) et matrice d'accès par rôle.
3. **Cadre applicatif** (`Architecte Cadre applicatif`) : cadres partagés et régions de navigation.
4. **Écrans, Zones & Interactions** (`Interaction & Screen Designer`) : fiches d'écrans (`SCR-xxx`), schéma visuel interactif des 5 zones (`north`, `west`, `center`, `east`, `south`), blocs composants liés aux objets/attributs métiers, actions `RG-xxx` et états UX (vide, chargement, erreur, lecture seule).
5. **Documents & Éditions A4** (`Document & Print Designer`) : modèles de documents A4/PDF (`DOC-xxx`). Si aucun document n'est nécessaire, utilisez **Clôturer l’étape** sans en créer.
6. **Audit UX & Export SuperDesigner** (`UX Auditor & Handoff Lead`) : **Cohérence UX** pour l'audit croisé Métier↔UX, **Livrables** pour consulter ou copier le prompt Vibe, les schémas et repositories JSON, la spécification UX (Markdown et JSON) et la charte `DESIGN.md`, et **Catalogue exporté** pour vérifier les pages enregistrées qui seront copiées au prochain export.

Dans la revue UX, **Exporter les maquettes** copie l'application d'aperçu commune aux étapes **Écrans** et **Documents** dans `super_designer_app/`, avec ses retouches, ses documents A4, son thème et ses données enregistrées, sans régénération. Ouvrez au moins un aperçu avant l'export. Si le dossier `super_designer_app/` existe déjà à la destination, choisissez un autre dossier. Ouvrez ensuite la copie dans SuperDesigner.

Dans la revue UX, **Clôturer l’étape** enregistre la validation pour la feature active sans ouvrir le wizard de test. Le menu **Spécifier › Parcours et écrans** affiche une coche quand les six étapes UX de cette feature sont validées. Cliquez sur **Étape clôturée** pour rouvrir l'étape.

## Wizard BDD / Gherkin & TDD (4 étapes en aval)

Accessible depuis **Spécifier › Scénarios de test** ou le bouton **BDD / TDD** du bandeau UX, ce troisième wizard couvre aussi bien les projets Backend/API sans UI que les projets Full-Stack avec écrans UX :

1. **Jeux de données & Cas aux limites** (`Test Strategist & Fixture Designer`) : fixtures déterministes (`FIX-xxx`) nominales, valeurs aux bornes JSON Schema, cas d'erreur et habilitations, avec génération 1-clic depuis les schémas.
2. **Features Gherkin BDD (`.feature`)** (`BDD & Gherkin Architect`) : fonctionnalités (`BDD-xxx`), `Contexte`, `Scénario` et `Plan du Scénario` + table `Exemples` en français par défaut (`# language: fr` + sélecteur `FR / EN`), tags normalisés (`@exf`, `@rg`, `@jrn`, `@scr`) et génération 1-clic depuis les capacités fonctionnelles et parcours UX.
3. **Suites TDD Unitaires & Contrats** (`TDD & Contract Engineer`) : suites (`TDD-xxx`) et cas atomiques `Arrange / Act / Assert` (`TC-xxx`) ordonnés en progression *Red → Green → Refactor* avec génération 1-clic depuis les règles `RG-xxx`.
4. **Couverture 360° & Export BDD/TDD** (`QA Coverage Auditor & Export Lead`) : audit croisé Métier + UX ↔ Tests (`QaCoherenceAnalyzer`) et export sur disque (sans HTML) de `features/*.feature`, `fixtures/*.json`, `fixtures_bundle.json`, `specification_bdd_tdd.md`, `specification_qa.json` et `prompt_tdd_agent.md`.

Dans **Jeux d’essais**, **Gherkin BDD** et **Suites TDD**, faites glisser la poignée entre la liste et le détail pour ajuster leur largeur, même en lecture seule. Chaque étape mémorise son réglage ; un double-clic rétablit la largeur initiale. Quand l’espace est trop étroit, les volets restent empilés.

## Persistance par dossier & intégration Git

Les données sont stockées dans un **dossier Workspace sélectionnable** (par défaut `~/.super_spec_forge`, ou tout dépôt Git choisi via le sélecteur de workspace dans la barre d'application) :

Sous Windows, les commandes Git lancées par SpecForge activent `core.longpaths`
pour gérer les chemins longs, sans modifier la configuration Git du dépôt ou de
la machine. Les avertissements Git relatifs aux fins de ligne LF/CRLF ne sont
pas des erreurs de commit.

À l'ouverture ou à la création d'un workspace, SpecForge crée un fichier
`.gitattributes` s'il est absent : les fichiers texte utilisent LF sur tous les
systèmes, sauf les scripts `.bat` et `.cmd` qui utilisent CRLF. Les fichiers
binaires restent inchangés et un fichier `.gitattributes` existant est conservé.
Les fichiers déjà enregistrés dans Git ne sont pas renormalisés automatiquement.

Le badge **Outils** compte les fichiers
avec des changements Git locaux, y compris les fichiers non suivis. Il se
rafraîchit à l'ouverture du workspace, après une sauvegarde et toutes les
10 secondes tant que la fenêtre est visible, même sans le focus. Le suivi
s'arrête quand la fenêtre est masquée ou minimisée et reprend dès son retour.
Dans le menu déplié, cliquez sur le nombre pour ouvrir **Versions**. Un
avertissement remplace le nombre si l'état Git n'a pas pu être vérifié.

Si un fichier du workspace est illisible (conflit Git non résolu, JSON
tronqué…), un bandeau le nomme et le catalogue concerné est verrouillé : rien
n'y est enregistré, pour ne pas effacer les fichiers restés valides. Corrigez le
fichier, puis cliquez sur **Recharger**.

### Recherche hybride embarquée (SQLite FTS5 + Vecteurs RRF)

Un index local dérivé (`.local/search_index.sqlite`, ignoré par Git) est maintenu automatiquement de façon incrémentale par empreinte de contenu sur l'ensemble du workspace (projets, features, règles `RG-xxx`, exigences, objets métiers, chunks de briefs paginés par lignes, domaines/services/capabilities/modèles Design, Value Objects, ADR, glossaire d'entreprise et catalogue Run). Il combine :
- **SQLite FTS5 (BM25 + normalisation des accents)** toujours actif localement et hors-ligne ;
- **Couche vectorielle légère (`Float32List` BLOB + similarité cosinus en `Isolate` + fusion RRF)** configurée en mode `Auto` (Gemini Embeddings ou endpoint OpenAI/local actif), avec override dédié dans **Paramètres → Recherche** (ex. Ollama / `llama.cpp` même sous Claude API/CLI), garde de souveraineté locale et repli transparent sur FTS5 seul.

Cette couche alimente directement :
1. **Recherche multi-projets** (`ProjectSearchView` en mode *Contenu & Sémantique* + outil IA `search_across_projects`) ;
2. **Analyse d'impact & similitudes d'architecture** (`ImpactAnalysisEngine.analyzeHybrid`, incluant la détection d'ADR applicables sans mot commun) ;
3. **Documents de brief** (`search_brief_documents` en mode hybride sur chunks paginés avec numéros de lignes exacts) ;
4. **Déduplication & synonymes cachés** (`WorkspaceSimilarityAnalyzer` : quasi-doublons dans Run, RG et ADR ; découverte de candidats synonymes sémantiques dans Gouvernance Glossaire avec promotion 1-clic vers les règles morphologiques déterministes) ;
5. **Serveur MCP local** : outils lecture seule `semantic_search_workspace` et `find_similar_workspace_items` utilisables par VS Code / Copilot, Claude Code et Cursor.

```text
<workspace>/
├── .gitignore                          # Généré si absent (.local/, exports/, *.tmp.*)
├── .gitattributes                      # Fins de ligne multiplateformes, généré si absent
├── workspace.json                      # Métadonnées du workspace
├── .local/state.json                   # Dernier projet actif sur cette machine (ignoré par Git)
├── .local/search_index.sqlite          # Index hybride dérivé SQLite FTS5 + vecteurs (ignoré par Git)
├── glossary/
│   ├── glossary.json                   # Conventions & ambiguïtés
│   ├── chat.json                       # Historique du chat IA du glossaire
│   └── terms/<slug>.json               # 1 fichier par terme
├── dictionary/
│   ├── preferences.json                # Préférences globales de modélisation
│   └── rules/<slug>.json               # 1 fichier par règle technique
├── domains/
│   └── catalog.json                    # Domaines, environnements, services, configurations & audit
├── adrs/
│   ├── catalog.json                    # Métadonnées du registre ADR
│   ├── chat.json                       # Historique du chat IA Architecte ADR
│   └── records/<slug>.json             # 1 fichier par ADR (MADR) + _order.json
└── projects/<nom-stable>/
    ├── project.json                    # Métadonnées du projet
    ├── spec/
    │   ├── lexicon.json
    │   ├── vision.json
    │   ├── cahier_des_charges.json
    │   ├── model_preferences.json
    │   ├── coherence_issues.json
    │   ├── business_objects/<slug>.json
    │   ├── example_maps/<slug>.json
    │   └── business_rules/<slug>.json
    ├── ux/
    │   ├── navigation.json             # Shell, routes & thème visuel UX
    │   ├── coherence_issues.json       # Diagnostics UX
    │   ├── journeys/<slug>.json        # 1 fichier par parcours (JRN-xxx)
    │   └── screens/<slug>.json         # 1 fichier par écran (SCR-xxx)
    ├── qa/
    │   ├── meta.json                   # Étape QA active & langue Gherkin (fr/en)
    │   ├── coherence_issues.json       # Diagnostics de couverture QA
    │   ├── fixtures/<slug>.json        # 1 fichier par jeu d'essai (FIX-xxx)
    │   ├── features/<slug>.json        # 1 fichier par feature Gherkin (BDD-xxx)
    │   └── tdd_suites/<slug>.json      # 1 fichier par suite TDD (TDD-xxx)
    ├── chats/                          # Historiques IA par étape (Spec, UX, QA & global)
    └── attachments/                    # Pièces jointes dédupliquées
```

Les nouveaux dossiers de projet combinent un nom lisible et un suffixe dérivé
de l’ID (par exemple `gestion-de-budget-it--qes4tyb6`). Les dossiers existants,
y compris ceux nommés `proj_…`, ne sont pas renommés. Le manifeste `project.json`
reste la source de l’ID complet.

Les dossiers d’initiatives, de features et de domaines ainsi que les fichiers
découpés de Spec, UX, QA, Coûts et Design conservent le chemin qui leur a été
attribué. Modifier un titre, un code ou un nom technique ne déplace pas les
fichiers. Lorsqu’une feature change d’initiative, seul son parent change :
son nom est conservé sauf collision, et ses chemins internes restent inchangés.

## Espace Design (4 volets par rôle)

Les pages de conception suivent quatre volets, alignés sur les profils de stacks (`BuildTechStackProfile`) :
1. **Pour l’urbaniste & architecte** : *Gestion des domaines applicatifs*, *Applicatifs*, *Décisions d’architecture (ADR)* et *Cartes des flux système*.
2. **Pour le concepteur backend** : *Modèles & Contrats*, *Catalogue des Value Objects*, *Mapping sortant*, *Cas d’usage & orchestration*, *Points d’entrée entrants* et *Adaptateurs d’infrastructure*.
3. **Pour le concepteur frontend** : *Écrans, Vues & Formulaires* (`frontPresentation`), *Navigation, Shell & Guards* (`frontNavigation`), *Design System & Composants UI*, *Gestion d’état & Flux UI* (`frontState`), *Contrats API, DTOs & Cache client* (`frontData`) et *Capacités natives, Sécurité & Offline* (`frontPlatform`).
4. **Pour le concepteur BFF** : *Écrans & agrégation BFF* (`BffAggregationView`), voir « Atelier BFF ».

Les trois en-têtes concepteurs (Backend, Frontend, BFF) — séparés visuellement de la catégorie globale **Pour l’urbaniste & architecte** — affichent automatiquement le nom du projet en cours lorsqu'un projet est ouvert (`— <Nom du projet>`, à l'image de `Spécifications — <Nom du projet> › <Feature active>` dans **Spec**). Les sous-titres des cartes de la section globale agrègent l'ensemble du workspace (`DomainCatalog` et `AdrCatalog`), tandis que ceux des trois sections concepteurs filtrent les compteurs du `DomainCatalog` sur les domaines impactés par le projet actif (promotions `specOrigin`, synchronisations `objectSyncBaselines`, Event Storming, promotions UX Frontend — avec repli sur le domaine Design actif sélectionné dans le fil d'Ariane), combinent les livrables UX du projet actif (`UxForgeSpec` : thème visuel, routes et écrans) et affichent explicitement les métriques à `0` lorsqu'un projet est sélectionné.

## Gestion des domaines applicatifs

La page **Architecture du SI › Domaines** permet de gérer les domaines
applicatifs, leurs environnements logiques, les applicatifs (microservices,
fronts Web/Mobile, BFF, monolithes, applications externes et outils open-source),
les variables de configuration et les secrets. Les codes sont validés en `kebab-case`, les
clés de configuration en `UPPER_SNAKE_CASE`. Le clonage copie les variables
en clair et crée les secrets en attente de réinitialisation. L'export `.env`
omet les valeurs secrètes et les remplace par des placeholders.

Les valeurs secrètes sont chiffrées en AES-256-GCM. La clé est conservée dans
le coffre sécurisé du système et n'est pas incluse dans le workspace : un
workspace déplacé sur une autre machine ne permet donc pas de déchiffrer ses
secrets sans mécanisme de migration de clé. Le catalogue garde un journal
append-only au niveau de l'application. L'authentification, les rôles
DevOps/SRE, l'adresse IP et le User-Agent ne sont pas disponibles dans cette
application locale et ne sont donc pas simulés.

Dans **Concevoir › Modèles et contrats**, cliquez sur le domaine applicatif en bleu dans le
fil d’Ariane, puis sur le badge du domaine applicatif voulu. Les badges proviennent du
catalogue du workspace actif. Si le catalogue est vide, le bouton
**Gestion des domaines applicatifs** de la page permet d’en créer. Les segments du modèle
et de sa version ne sont affichés que lorsque sa fiche est ouverte. Dans la
barre, la flèche remonte d’un niveau : de la fiche à la liste, puis de la liste
à la rubrique **Concevoir**.

Le volet **Modèles métiers** (SuperCode) commence avec quatre rubriques vides :
`models`, `components`, `dto` et `message`. Saisissez des entrées indentées
(par exemple `vente: model` ou `reponse: xresponsedto`)
Le moteur `super_schema_dsl` valide et enregistre le texte automatiquement
après la saisie : en cas d’erreur, le message s’affiche dans la zone d’erreur
en bas de l’éditeur SuperCode et le dernier arbre valide reste affiché. Dans
la colonne gauche du catalogue, le badge à droite du nom permet de
choisir le type : `model`, `part`, `component`, `createxdto`, `updatexdto`,
`xresponsedto`, `xlistitemdto`, `xquerydto`, `eventxpayloaddto`, `eventxenvelopedto`
ou `flatfile`. Le titre, les quatre états et la version restent dans la colonne de droite.
Le texte et les propriétés sont enregistrés dans le domaine du workspace.
Une poignée verticale sépare l’éditeur DSL et le catalogue, comme entre le
chat et le contenu des écrans Spec : faites-la glisser pour redimensionner les
volets, ou double-cliquez dessus pour revenir à la proportion par défaut
(30 % pour le DSL). Cette largeur est conservée quand vous changez de domaine.
Le nom souligné d’une entrée du catalogue ouvre sa fiche (type, titre,
rubrique, version et états) dans la page suivante d’un `PageView` piloté par
le fil d’Ariane, qui devient *domaine › Liste des modèles et contrats › nom ›
version*. Cliquez sur « Liste des modèles et contrats » ou sur la flèche pour
revenir à la liste, où le brouillon DSL est conservé. Changer de domaine ramène à la liste.
La fiche reprend l’étape Spec **Objets métier** pour un seul objet : à gauche,
un chat IA (Gemini) crée et modifie les attributs du modèle, pose des questions
de clarification et accepte des pièces jointes ; à droite, quatre onglets alignés
sur l’étape Objets métier du wizard Spec : **Objet** (`SuperTreeView` et
inspecteur avec description, jauge, aperçu JSON Schema, ajout, modification et
suppression d’attributs), **RG** (règles de gestion `RG-xxx` du contrat avec
filtrage, création/édition/activation, règle détaillée Markdown, import/synchro
depuis la Spec et synchronisation vers les invariants de la Couche Domain),
**Repository** (`SpecJsonSchemaViewerView` : inspecteur
JSON Schema Draft 2020-12, bac à sable Seed validé en direct et documentation
HTML5 ; la réparation du Seed génère une valeur selon le schéma si le `default`
ou l'exemple sélectionné ne peut pas être converti au type attendu) et **DSL**
(éditeur `CodeEditor` YAML « JSON Schemas Light » avec
validation en direct, boutons « Réinitialiser » et « Appliquer le YAML »). Un attribut
`reference` cible une autre entrée du domaine, désignée par son nom technique.
L’assistant applique les mêmes consignes que l’étape Objets métier
(`SpecStageAgent.attributeModelingRules` et `attributeExamplesJson`) :
dimensionnement, nommage, `schemaConstraints`, `x-mask`, `x-searchable`,
`x-database-index`, `x-enumNames`/`x-enumDescriptions` et `examples`. Chaque tour
reçoit aussi les préférences et règles actives du **Dictionnaire technique & Modèle**.
Le chat partage aussi le fonctionnement de l’étape Objets métier : un
sous-ensemble des outils `SpecForgeToolRegistry` (`DomainModelAiAgent.toolNames`,
appliqués au projet temporaire `DomainModelAiAgent.modelProject`), la sélection
d’un attribut (bloc « FOCUS COURANT », outil `focus_stage_or_object`), le
filtre de l’arbre (outil `filter_business_objects`), le glossaire d’entreprise,
les reprises automatiques, le bouton « Réessayer / Corriger », « + Questions » et
les traces d’outils. Les deux chats sont assemblés à partir des mêmes briques de
`widgets/spec_chat_widgets.dart` (`SpecChatMessageTile`, `SpecStreamingBubble`,
`SpecToolTracesSection`, `SpecChatComposer`).
Des poignées séparent le chat, l’arbre et l’inspecteur ; le chat se replie sur
un rail. L’objet et l’historique du chat sont enregistrés dans le domaine sous
l’ID de l’entrée (sans le contenu des pièces jointes).
Chaque entrée possède un ID stable attribué par `JsonModel` (`super_schema_dsl`) :
un bloc déplacé vers une autre rubrique, renommé, retypé ou coupé puis recollé
garde son titre, ses états, sa version, ses attributs et son chat. Les anciens catalogues, indexés par
chemin `rubrique.nom`, sont migrés au chargement.

Pour les entrées du domaine (`model`, `part`, `component`), l’en-tête de la fiche
expose également le bouton **« Couche Domain »** ouvrant une page de niveau 2
dans le fil d’Ariane (*domaine › Liste des modèles et contrats › nom › version › Couche Domain*).
Cette page combine un chat IA dédié (`DomainLayerAiAgent` — DDD & Architecture Hexagonale,
avec son propre historique persisté sous l’ID de l’entrée) et les **8 onglets**
de la couche Domain avec édition manuelle complète : **RG**, **Invariants**,
**State changing**, **Query**, **Policy Services**, **Factory**, **Domain events**
et **Persistence policy** (port sortant Repository, frontière transactionnelle,
concurrence, suppression et méthodes du port).

La page **Concevoir › Cas d’usage** reprend le même fil d’Ariane
contextualisé par le domaine applicatif en cours (partagé avec **Gestion des domaines applicatifs**
et **Modèles & Contrats**) et combine un chat IA dédié à gauche
(`UseCaseOrchestrationAiAgent` — DDD, CQRS & Saga, nourri automatiquement par
les capacités fonctionnelles, exigences, règles `RG-xxx`, flux Event Storming du projet actif
et les contrats/couches Domain du domaine) avec un atelier à 3 onglets à droite :
**Cartographie** (par Bounded Context), **Use Cases** (10 sections, ports,
événements et scénarios `Given / When / Then`) et **Sagas & Compensations**
(diagrammes Mermaid, matrice de rollback à 8 colonnes et aperçu Markdown/Mermaid).
Chaque carte Use Case et Saga affiche une section **Entrées & sorties associées** :
les points d’entrée et appels sortants liés explicitement (`linkedUseCaseIds` /
`linkedSagaIds`, sans déduction automatique) sous forme de puces cliquables qui ouvrent
la fiche Entrée ou Sortie (retour AppBar vers l’orchestration). Ces liens se gèrent dans
l’onglet **Use Cases & RG** des fiches Entrée/Sortie (volet **Sagas liées**), et l’IA
comme le reverse backend les alimentent via `linkedUseCaseCodes` / `linkedSagaCodes`.

## Reverse engineering métier d’un dépôt

Dans **Architecture du SI › Applications**, le bouton **Reverse engineering**, à côté
de **Découvrir via l’IA**, et la page **Outils › Importer le métier
existant** ouvrent un **wizard guidé en 3 étapes (Stepper)** :
1. **Prompt d’audit IA** : configuration du dossier de sortie des JSON
   (`reverse-spec` par défaut), chemins inclus/exclus, consignes métier, aperçu
   de l’arborescence cible et du prompt complet, et copie dans le presse-papiers.
2. **Import & Bounded Contexts** : chargement du dossier généré (`index.json`,
   `bounded-contexts/*.json`, `bdd/*.json`) ou sélection directe de fichiers
   JSON, contrôle des métriques d’audit et choix des Bounded Contexts à importer.
3. **Projet, Initiatives & Import** : création d’un nouveau projet ou
   enrichissement du projet actif, structuration Projet → Initiatives → Features
   éditable et **assistée par IA** (`ReverseSpecImportAiAgent`), choix des
   ateliers d’initialisation à pré-remplir (Vision & Acteurs, Lexique métier,
   Cahier des charges, Event Storming DSL v1.0, Objets métier, Règles de gestion
   et BDD/Gherkin) et persistance directe dans SuperSpecForge.

L’audit demandé reste strictement en lecture seule sur le code source (seule la
création/mise à jour des JSON sous le dossier de sortie est autorisée) et couvre
le dépôt entier, potentiellement multi-domaines, indépendamment du domaine
sélectionné. L’IA génère une arborescence multi-fichiers :
- `<outputDir>/index.json` (`super_spec_forge.reverse_engineering.index`, v2) :
  manifeste complet des fichiers produits et cartographie transverse (domaines,
  Bounded Contexts, Context Map DDD, dépendances, Modèle C4, systèmes,
  initiatives, capacités, personas/rôles, RG macro transverses, flux
  inter-contextes, couverture et questions) sans dupliquer le détail de chaque
  contexte ;
- `<outputDir>/bounded-contexts/<slug-bc>.json`
  (`super_spec_forge.reverse_engineering.context`, v2) : un fichier détaillé et
  autonome par Bounded Context (objets métier nommés, RG macro/micro,
  événements, parcours Event Storming légers commande → événement(s), preuves
  et références inter-contextes) ;
- `<outputDir>/bdd/glossary.json`, `<outputDir>/bdd/step-catalog.json` et
  `<outputDir>/bdd/<slug-bc>.bdd.json` : approche BDD comportementale sans
  détail UI (glossaire métier unique concepts + actions FR/EN, catalogue
  centralisé d’étapes paramétrées réutilisables, exigences `DOIT`/`SHALL` et
  scénarios atomiques `GIVEN`/`WHEN`/`THEN` couvrant cas vide, nominal, limite,
  refus et erreur).
  Ce fichier porte aussi les **suites TDD** (`tddSuites[]`) : tests déjà présents
  dans le dépôt (`status: "existing"`) et tests à écrire (`"missing"`), importés à
  l'étape QA 3 et complétés au réimport sans écraser les modifications.

Le prompt demande à l’IA de s’organiser en **sous-agents** : un coordinateur
cartographie le dépôt et fige les identifiants/slugs des contextes, puis délègue
à un sous-agent par Bounded Context et à des sous-agents spécialisés par tâche
(personas/rôles, initiatives/features/capacités, RG macro, Event Storming
inter-contextes / Context Map DDD / C4, **Glossaire & BDD**, vérification). Le
coordinateur consolide `index.json` et rend un compte-rendu synthétique ; sans
support des sous-agents, ces rôles sont joués séquentiellement.

Les fichiers JSON produits restent des **contrats intermédiaires versionnés**
(`index` v2, `context` v2, `bdd_glossary` v1, `bdd_step_catalog` v1, `bdd` v1)
avec identifiants stables et références croisées (`*Id`, `stepCatalogId`,
`glossaryTermIds`), preuves, questions ouvertes et couverture. Les parcours
Event Storming restent un modèle léger, distinct du DSL Event Storming v1.0
natif. Ce ne sont ni des exports natifs ni des `specPatch` : **aucun audit,
appel IA ou import n’est exécuté par ce wizard**, et l’importeur reste à
développer.

## Décisions d’architecture (ADR)

Accessible depuis **Architecture du SI › Décisions d'architecture**
ainsi que depuis l’onglet **ADR** de **Gestion des domaines applicatifs**, la rubrique ADR
permet de formaliser le *« pourquoi »* des choix structurants au format MADR
(`ADR-0001`, …) :
- **Portée hybride** : décisions transverses à l’échelle du workspace (`AdrScope.workspace`)
  ou rattachées à un domaine applicatif (`AdrScope.domain`), stockées fichier par fichier
  dans `<workspace>/adrs/records/` pour des diffs Git propres.
- **Cycle de vie & remplacement** : statuts `Proposé`, `Accepté`, `Rejeté`, `Déprécié`,
  `Remplacé`, avec traçabilité bidirectionnelle `supersedesIds` / `supersededById` et clause de
  révision (`reviewDate` / `reviewTrigger`).
- **Impacts sur les applicatifs existants (`AdrSystemImpact`)** : qualification
  intra- ou inter-domaines (type d’impact, criticité, rupture/indisponibilité, actions requises),
  tableau MADR dédié et affichage croisé (badge + détail) directement sur les cartes de
  **Architecture du SI › Applications**.
- **MADR enrichi & exécutable** : critères de décision (`decisionDrivers`), schéma Mermaid,
  règles impératives Build (`enforcementRules`), critères de vérification (`verificationCriteria`),
  plan d’action interactif (`implementationSteps`), impact FinOps (`costImpact`), axes qualité
  (`qualityImpacts`) et liaisons Design complètes (contrats, Value Objects, Use Cases, Sagas).
- **Architecte IA ADR** (`AdrArchitectAiAgent`) : chat dédié à gauche pour comparer les
  options (pour/contre), analyser les impacts sur l’existant, expliciter les compromis et
  détecter les contradictions avec les ADR déjà acceptés, avec injection automatique du
  **scope privilégié de l’ADR sélectionné** (`scope` workspace/domaine applicatif, `kind` fonctionnel/build,
  `techStackId`, `buildLayers`, catégorie, filtres actifs et JSON complet) ainsi que les outils
  IA `inspect_adr` et `focus_adr`.
- **Garde-fou actif dans Design & Build** : tout ADR au statut **Accepté** applicable est
  injecté automatiquement dans les prompts des agents IA **Design** (*Applicatifs*,
  *Modèles & Contrats*, *Couche Domain*, *Cas d’usage & orchestration*) et dans les prompts
  **Build** générés par `BuildHexaPromptGenerator`.
- **Navigation, tri & pagination** : liste triée par défaut du **plus récent au plus ancien**
  (`AdrSortOrder.newestFirst`, avec sélecteur de tri *Plus récents d’abord*, *Plus anciens d’abord*,
  *Modifiés récemment*, *Titre A → Z*) et paginée à **50 ADR par page** (`AdrManagementView.pageSize`).
- **Export Markdown Git** : génération de `docs/adr/ADR-xxxx-<slug>.md` et `docs/adr/README.md`
  ainsi qu’aperçu Markdown en direct.

## Conception Frontend (Design System, Écrans, Maquettes & Figma MCP)

Sous **Concevoir › Front**, trois ateliers interactifs structurent le pont technique entre **Spécifier › Parcours et écrans** (`UxForgeSpec`) et la génération **Build** des applications Web et Mobiles (`FrontendDesignSpec`) :
- **Portée Domaine applicatif & Applicatif Front** (`FrontendApplicationScopeSelector`) : chaque artefact peut être partagé à tous les fronts du domaine applicatif ou rattaché à un applicatif précis (`Front Web` / `App Mobile`) recensé dans **Applicatifs**.
- **Promotion 1-clic non destructive `Spec UX → Design`** (`FrontendDesignPromoter`) : importe la graine visuelle (`UxVisualThemeSeed`), fusionne les écrans (`UxScreenSpec`) et promeut la navigation (`UxNavigationSpec` → shell principal, routes typées avec extraction des `:pathParams`, liaisons écrans et guards initiaux Auth/RBAC) sans écraser les enrichissements techniques existants (jalons `ContractStage`, liens Figma, captures, `props`, `testKey`, guards et notes).
- **Design System & Composants UI** (`DesignSystemComponentsView`) : définition des tokens (`primaryHex`, `secondaryHex`, `neutralHex`, typographie, unité d’espacement, densité, cible WCAG `AA`/`AAA`), lien vers la librairie Figma et catalogue d’atomes/molécules/organismes/templates typés (`props`, `variants`, `emittedEvents`, `testKeyPattern`).
- **Écrans, Vues & Formulaires** (`FrontendScreensViewsView`) : découpage technique en 4 sous-onglets (**Composition & Zones** liées aux composants UI et contrats, **Formulaires & Règles** reliés aux `ValueObjectSpec` et `RG-xxx`, **4 États & Responsive** `loading`/`empty`/`error`/`data`, et **Maquettes & Figma**, dont le compteur inclut les captures locales et la référence Figma enregistrée).
  La poignée entre la liste des écrans et le détail redimensionne les deux panneaux ; un double-clic rétablit la largeur initiale.
- **Navigation, Shell & Guards** (`FrontendNavigationGuardsView`, `FrontendNavigationSpec`) : atelier agnostique Web/Mobile en 4 onglets (**Shells & Layouts** responsives Desktop/Tablette/Mobile, **Routes & Paramètres** hiérarchiques `path`/`query` reliés aux `ValueObjectSpec` et écrans, **Guards & Matrice d’accès** interactive Routes × Guards avec protection anti-open-redirect, et **Deep Links & Erreurs** 404/403/401/500), accompagné d’un bandeau temps réel de diagnostics de cohérence (`FrontendNavigationDiagnostics`) et d’un mode IA dédié (`FrontendDesignWorkspaceMode.navigationAndGuards`).
- **Maquettes locales & Liens Figma structurés** (`FigmaNodeReference`, `FrontendMockupStore`) : extraction automatique de `fileKey` et `nodeId` depuis les URLs Figma (`?node-id=12-34` → `12:34`), statut de synchronisation (*Brouillon*, *Prêt pour dev*, *À mettre à jour*), captures externalisées sous `<workspace>/domains/mockups/` et analyse visuelle en 1 clic par l’agent IA (`FrontendDesignAiAgent`, nourri des ADR Acceptés).
- **Lecture d’une frame Figma dans l’atelier Écrans et formulaires** : dans **Maquettes & Figma**, collez le lien d’une frame (`node-id`), cliquez sur **Appliquer**, puis sur **Lire la maquette**. SpecForge charge le PNG via l’API REST Figma, sans serveur MCP. Utilisez un [jeton personnel Figma](https://developers.figma.com/docs/rest-api/personal-access-tokens/) avec `file_content:read` et un compte ayant accès au fichier. Après la première lecture réussie, le jeton est conservé dans `.local/figma_token.enc` avec une clé dans le coffre sécurisé du système. Il est propre au workspace et à cette installation, et n’est jamais joint au chat. Si Figma signale que le jeton est expiré, révoqué ou invalide, SpecForge le retire et demande une nouvelle saisie au prochain essai. Un refus lié aux droits du fichier conserve le jeton ; **Remplacer le jeton** permet de le changer manuellement. **Joindre au chat IA** ajoute le PNG au brouillon de l’écran ; il n’est transmis au fournisseur IA et enregistré dans la conversation qu’à l’envoi. L’aperçu ne modifie ni Figma ni la galerie locale.
- **Pont direct vers Build & Figma MCP** : suivi des 4 jalons sur les **Composants UI**, **Écrans & Vues**, **Routes Front** et **Guards Navigation** dans **Build → Prompts agentiques**, génération de prompts unitaires par composant/écran/route/guard et injection automatique dans les prompts `frontPresentation`, `frontNavigation` et `boilerplate`.

## Atelier BFF

*Concevoir › Écrans et services* (ou *Design › Écrans & agrégation BFF*) montre, en lecture seule, de quels microservices dépend chaque écran :

- **Matrice** : une ligne par écran, dépliable par endpoint ; une colonne par système appelé. Une case indique les appels, un appel direct sans BFF, ou un lien inconnu.
- **Fiche d'un écran** : endpoints groupés par moment (chargement, envoi, action), chaîne de l'endpoint choisi, autres écrans qui l'utilisent, délai et repli de chaque appel sortant, points à compléter. Un clic ouvre l'atelier concerné.
- **Calcul** (`BffScreenChainResolver`) : `FrontendScreenDesignSpec.apiCalls` → point d'entrée → cas d'usage liés → appels sortants (lien explicite ou port) → système cible. Rien n'est enregistré.
- **Limites** : pas de distinction obligatoire / facultatif ni de simulation de panne ; l'origine de chaque champ renvoyé n'est pas affichée.

## Reverse Design d'un BFF

Un BFF s'importe avec le Reverse API Backend, par le scénario MCP **Audit BFF** ou avec `auditProfile: "bff"` dans `prepare_reverse_design_backend_audit` (automatique si le service ciblé est un BFF) :
- **Consignes dédiées** (`reverse_bff_audit_guide.dart`) : ViewModels classés en DTO, modèles des microservices jamais recopiés, un cas d'usage par endpoint avec l'ordre des appels et les réponses de secours, session et transmission du jeton.
- **Même format et même import** que les microservices ; le dossier par défaut est `reverse-design-bff/`, pour ne pas écraser leur audit.
- **Ordre conseillé** : microservices, BFF, puis front, dans le même domaine.
- **Limite** : dans un domaine, une route (méthode + chemin) ou un contrat n'existe qu'une fois. Un BFF qui expose exactement la même route qu'un microservice serait fusionné avec lui ; le scénario s'arrête et le signale.

## Reverse Design Front (Web & mobile)

**Outils › Importer un front existant** récupère un front existant (Nuxt, Vue, Next.js, React, Angular, SvelteKit, Flutter, React Native, ou une autre technologie avec un guide générique) dans la conception Frontend d'un domaine :
- **Audit** : le prompt (`buildReverseDesignFrontPrompt`) demande à un agent de lire le projet et d'écrire `index.json`, `screens.json` et `navigation.json` sous `reverse-design-front/`. La technologie choisie (`ReverseFrontFramework`) change seulement le guide de lecture du code (`reverse_front_reading_guides.dart`) ; le format JSON et l'import n'en dépendent pas. Pour en ajouter une, il suffit d'un guide et d'une valeur d'énumération.
- **Contenu** : écrans, zones, formulaires, états, routes, guards, shells et **appels API de chaque écran** (`FrontendScreenDesignSpec.apiCalls`). Les composants et les styles ne sont pas audités. Les routes serveur du projet front (`server/api/` de Nuxt, `route.ts` de Next.js, `+server.ts` de SvelteKit…) sont signalées comme un BFF probable, à importer avec le Reverse API Backend.
- **Contrôle** (`ReverseDesignFrontBundleLoader`, `ReverseEvidenceVerifier.verifyFront`) : erreurs localisées, références croisées et preuves comparées au code.
- **Import** (`ReverseDesignFrontImporter`) : ajoute ce qui manque et complète les champs vides, sans jamais remplacer une valeur existante ; les écarts sont listés. L'applicatif Front est retrouvé par son code, ou créé.
- **Lien écran → point d'entrée** (`FrontendApiCallResolver`) : recalculé à partir de la méthode et de la route, dans le même domaine. L'ordre d'import du front et du BFF est donc libre. Une différence de préfixe (`/api/home` et `/home`) est acceptée et signalée.
- **MCP** : `prepare_reverse_design_front_audit`, `validate_and_preview_reverse_design_front_bundle` et `import_reverse_design_front_bundle`. `sections` limite l'import à certains volets ; `list_saved_reverse_imports`, `replay_reverse_import` et `list_changes_since_reverse_audit` prennent aussi en charge ces dossiers. Les éléments importés ne passent pas par la file de modération.
- **Page** : pilotage MCP par défaut (6 scénarios, dont BFF + front enchaînés) ou parcours manuel en 3 étapes : prompt, contrôle (preuves, écrans et appels non reliés, choix des volets), cible et aperçu. Les briques visuelles sont partagées avec le Reverse API Backend (`reverse_wizard_widgets.dart`).

## Suivi Build par domaine

La rubrique **Construire** s'ouvre sur une page d'actions dédiée
proposant notamment deux entrées :
- **Gestion des Stack technique** (`BuildTechStacksView`) : éditeur complet des profils de stacks techniques, arborescences cibles, règles Markdown (avec bascule **Aperçu** / **Édition**) et **Documentation IA** ;
- **Génération des prompts agentiques** (`BuildDesignItemsView`) : affiche, pour le
domaine sélectionné dans le fil d'Ariane (`DesignDomainBreadcrumbBar`, synchronisé
avec l'espace **Design**), l'ensemble des items de conception porteurs des
quatre indicateurs d'avancement (`Conception`, `Validation`, `Code`, `Livraison`) :
- **Value Objects** (`ValueObjectSpec` du domaine et du `Shared Kernel`),
- **Modèles & Contrats** (toutes les entrées du catalogue `DomainContracts` : `model`, `part`, `component`, DTO, messages),
- **Cas d’usage** (`ApplicationUseCaseSpec`),
- **Sagas** (`OrchestrationSagaSpec`),
- **Composants UI** (`FrontendUiComponentSpec`) et **Écrans & Vues** (`FrontendScreenDesignSpec`) lorsqu'une conception Frontend est présente sur le domaine.

Une barre de recherche et de filtrage rapide (catégorie, étape, statut et évolution inter-itérations) permet
d'isoler les éléments à implémenter ou livrer, et un clic direct sur les icônes
d'étapes fait évoluer leur statut (`À faire → En cours → Terminé`) avec
persistance immédiate dans le domaine.

La sélection multiple d'items (`Value Objects`, `Modèles`, `Use Cases`, `Sagas`) active le bouton
**Sélection des Prompts IA**, qui ouvre dans le fil d'Ariane
(*Domaine › Items de design & avancement › Sélection des Prompts IA*) la vue
`BuildPromptsSelectionView` (`BuildHexaPromptGenerator`) regroupant :
- **Value Object** (2 prompts) : *Domain — Implémentation* et *Domain — Test unitaire* (matrice TDD issue des exemples valides/invalides et contraintes JSON Schema),
- **Modèle** (4 prompts) : *Domain — Implémentation*, *Domain — Test unitaire*, *Persistance — Implémentation* et *Persistance — Test unitaire*,
- **Use Case** (2 prompts) : *UseCase / Saga — Implémentation* et *UseCase / Saga — Test unitaire*,
- **Saga** (2 prompts) : *UseCase / Saga — Implémentation* et *UseCase / Saga — Test unitaire*,
- **Outbound, Inbound, Boilerplate, Dev Tools, Check Integration & Playground** (en bas de liste, sans rattachement) : 2 prompts chacun (*Implémentation* & *Test unitaire*).
- **Contrats & API, Agrégation, Downstream, Auth & Cache** (stack BFF, 2 prompts chacun) : ils reprennent les points d'entrée, DTO, cas d'usage et mappings sortants rattachés au BFF ciblé (à défaut, aux BFF du domaine) dans les ateliers backend. Les éléments sans service propriétaire sont inclus et signalés « à vérifier » ; une conception absente est signalée au lieu d'être inventée (`BffDesignPromptSections`).

Chaque prompt démarre par un bloc de métadonnées ```` ```yaml ... ``` ````
normalisé (`kind` `model-*` / `usecase-*` / `saga-*` / `outbound-*` / `inbound-*` / `boilerplate-*` / `dev-tools-*` / `check-integration-*` / `playground-*`, `name`, `title`,
`version` SemVer partagée entre Modèles, Use Cases et Sagas, `domain`,
`description`, `owner: <domain>-team`, `status: approved`, `tags`, `security`,
`ai`, `generation` auto-calculé — incluant `stack` lorsqu'une stack est affectée
au domaine — et `metadata` `created`/`updated` au format `YYYY-MM-DD`), embarque
les **JSON Schemas Draft 2020-12** des modèles (références résolues) et des
contrats `Input`/`Output` des Use Cases, et se termine par une section
d'**extensions paramétrables par stack technique** (`BuildTechStackProfile` :
stack technique globale, **Documentation IA** ajoutée à la toute fin de chaque prompt,
plus arborescence cible avec interpolation `{{domain}}` / `{{module}}` et consignes
spécifiques configurables sur les 9 parties **Domain**, **UseCase / Saga**,
**Outbound**, **Inbound**, **Persistance**, **Boilerplate**, **Dev Tools**,
**Check Integration** et **Playground**, chacune dotée de 2 sous-onglets
*Implémentation* et *Test unitaire*). Le profil **TypeScript / NestJS**
(`ts-nestjs`) est fourni par défaut et entièrement personnalisable dans un
éditeur complet depuis **Build › Gestion des Stack technique** ou directement
depuis le sélecteur de stack de **Génération des prompts agentiques**.

## Partage et synchronisation des objets métiers entre Features (`Spec`)

Chaque `SpecFeatureSpec` (`FEAT-01` MVP, `FEAT-02` Lot 2…) conserve sa propre copie isolée des objets métiers sur disque afin qu'un lot futur ne modifie jamais silencieusement une spécification déjà validée, tout en partageant l'identité canonique des entités via trois mécanismes :

1. **Import & Synchronisation 3-voies (`Feature ↔ Feature` et `Design → Spec`)** (`FeatureObjectSyncEngine`, `ImportSyncBusinessObjectsDialog`) :
   - Depuis l'étape **Objets métiers**, le bouton **« Importer / Synchroniser… »** permet d'importer ou de resynchroniser en 3-voies des objets depuis **une autre feature du projet** (en conservant leurs `id` et `technicalName` canoniques) ou depuis **un domaine fonctionnel Design** (projection inverse automatique des `ValueObjectSpec` scalaires et composites vers la Spec).
   - La photographie de référence `FeatureObjectSyncBaseline` est mémorisée dans `SpecFeatureSpec.objectSyncBaselines` (`spec/object_sync_baselines.json`) pour préserver les attributs propres à la feature cible lors des synchronisations ultérieures.
   - Côté Design, `SpecOriginBaseline.contributingFeatures` cumule toutes les features ayant successivement promu un même contrat (`FEAT-01, FEAT-02`).
2. **Gouvernance `additive_warn_on_validated` & Impacts croisés (`RG`, `UX`, `QA`)** (`CrossFeatureObjectAnalyzer`) :
   - Les enrichissements additifs (nouveaux attributs optionnels, nouvelles valeurs d'énumération, nouveaux états/transitions) sont libres entre features.
   - Toute divergence cassante vis-à-vis d'une feature **Validée** ou impactant les règles `RG-xxx`, écrans **UX** ou fixtures/tests **QA** d'une feature sœur remonte des badges d'alerte cliquables dans `BusinessObjectsEditorView`, la carte *Objets métiers & Partage inter-features* de `ProjectInitiativesView` et les diagnostics `COH-FEAT-001` / `COH-FEAT-002` de `SpecCoherenceAnalyzer`.
3. **Découverte IA multi-sources (Features sœurs + Domaines applicatifs Design) & Auto-Baseline** (`SpecPromptBuilder`, `list_sibling_features_business_objects`, `list_design_domain_models`, `SpecPatchApplier`) :
   - À l'étape **Objets métiers** (dès l'amorce et à chaque tour), l'IA reçoit le catalogue des objets des features sœurs **et** des modèles/composants (`model`, `part`, `component`) ainsi que des `ValueObjectSpec` déjà conçus dans tous les domaines applicatifs actifs de l'espace **Design** (`buildDesignDomainsObjectsDirective`), inspectables en détail via `list_sibling_features_business_objects` et `list_design_domain_models`.
   - Lorsqu'un `specPatch` IA réutilise un objet existant depuis une autre feature ou un domaine applicatif Design, `SpecPatchApplier` initialise automatiquement sa `FeatureObjectSyncBaseline` et produit dans le Chat IA un résumé détaillé par objet (`réutilisé …`, `Δ +a/~m/-r`, `+ nouveau`, `- supprimé`).
4. **Indicateurs visuels (`+ / ~ / -`) & Vue Diff 1-clic dans l'étape Objets métiers** (`BusinessObjectDiffAnalyzer`, `BusinessObjectDiffDialog`) :
   - **En-tête d'objet** : affichage simultané des badges Feature sœur (`Partagé · FEAT-xx · =` ou `Δ +N · ~M`) et Domaine applicatif Design (`Design · <Domaine> · =` ou `Δ …`), plus bouton icône 1-clic d'ouverture du diff.
   - **Arbre (`SuperTreeView`) & Inspecteurs** : pastilles `+` (`+ Nouveau`), `~` (`~ Modifié`) et `~•` (`Sous-champs modifiés`) sur chaque attribut, encart comparatif `Avant → Après` dans `AttributeInspectorPane` et liste des attributs `- Non repris` dans `BusinessObjectInspectorPane`.
   - **Modale `BusinessObjectDiffDialog`** : comparateur complet attribut par attribut avec bascule multi-sources (`Baseline Sync`, `Feature sœur`, `Domaine applicatif Design`), filtre *Différences uniquement* et raccourci direct vers la synchronisation 3-voies.

## Gestion des évolutions inter-itérations (Spec → Design → Build)

1. **Merge 3-voies Spec → Design & détection de dérive amont** (`SpecDesignMergeEngine`, `SpecDesignDriftAnalyzer`) :
   - Chaque contrat promu conserve sa référence d'origine (`SpecOriginBaseline` dans `ContractDetails.specOrigin`).
   - Lors d'une re-promotion en itération N+1 (`PromoteBusinessObjectsDialog`), le mode par défaut **Fusionner (conserver Design)** applique les ajouts/modifications/suppressions de la Spec tout en préservant les liaisons vers les `ValueObjectSpec`, les attributs techniques exclusifs au Design et les index/contraintes `x-database-index` / `x-searchable` / `x-mask`, avec aperçu détaillé du merge avant validation.
   - Les contrats ou références `RG-xxx` / `EXF-xxx` / `UC-xxx` modifiés côté Spec sont signalés dans **Modèles & Contrats** et **Cas d’usage & orchestration**.
2. **Jalons d'itération par domaine, SemVer assisté & Graphe d'impact** (`DomainIterationSnapshot`, `DesignEvolutionAnalyzer`) :
   - La barre de jalon (`DomainIterationSnapshotBar`) permet de figer explicitement chaque itération d'un domaine (*Figer un jalon…*, ex. `Itération 1 — MVP`, capturant Modèles, Couches Domain, Value Objects du domaine et du Shared Kernel, Use Cases et Sagas) et de comparer à tout moment l'état courant à un jalon de référence.
   - Chaque modification est qualifiée (`Patch`, `Mineur`, `Majeur / Breaking`) avec bouton 1-clic de **Bump SemVer suggéré** et propagation transitive d'impact (`Shared/Domain ValueObject → ValueObjects composites → Modèles/Contrats → Use Cases → Sagas`).
3. **Suivi Build non intrusif (`badge_only`) & Prompts IA Delta (`vN → vN+1`)** :
   - Les 4 indicateurs d'étapes (`Conception`, `Validation`, `Code`, `Livraison`) ne sont jamais rétrogradés automatiquement : des badges explicites (`Nouveau`, `Δ Modifié`, `⇄ Impacté`), un bandeau des artefacts supprimés à décommissionner, un filtre rapide *Évolués* et une sélection en 1 clic signalent les écarts depuis le jalon actif.
   - Un contrat modifié après sa livraison garde son statut mais s'affiche **Livré, modifié depuis** et compte comme non livré dans les jalons, la clôture, **Construire** et les projets d'évolution (`ContractDeliveryTracker`). Cliquer sur l'étape **Livraison**, ou clôturer la feature qui l'a modifié, confirme la nouvelle livraison. Changer un titre, une description ou un exemple ne compte pas.
   - Dans **Sélection des Prompts IA**, le sélecteur de mode (**Auto selon jalon**, **Delta `vN → vN+1`**, **Complet from scratch**) injecte automatiquement dans les prompts concernés la section **Évolution Inter-Itérations & Consignes de Migration** (changelog structuré, impacts amont, migrations de persistance et adaptation non régressive des tests unitaires).

## Clôture d’une feature et d’un projet

Un projet décrit un changement ; les domaines applicatifs décrivent le SI. La page **Livrables › Clôturer** reverse donc ce qui est livré dans les domaines, puis fige la feature en quatre étapes (`FeatureClosureEngine`, `FeatureClosureView`) :

1. **Constater** : chaque exigence, règle active, objet métier et écran est **Livré**, **Reporté** ou **Abandonné**. « Livré » est proposé sur preuve : tests liés réussis, contrat livré depuis la reprise de l’objet, ou élément déjà « Existant ». Un test en échec doit être tranché à la main.
2. **Domaines** : objets livrés absents des domaines, écarts avec la spec, objets non livrés déjà présents et contrats partagés avec un autre travail en cours. Chaque alerte se corrige ou s’accepte.
3. **Restes** : les éléments reportés deviennent des demandes du backlog de build ; les demandes ouvertes cochées passent à **Résolue**.
4. **Confirmer** : les contrats livrés sont marqués, un jalon est figé dans chaque domaine touché et le constat (`FeatureClosureRecord`) est enregistré dans `feature.json` (`closures`). Après une erreur, la feature reste ouverte et relancer ne crée aucun doublon.

**Abandonner** demande un motif, ne crée pas de jalon et passe les demandes cochées à **Rejetée**. **Rouvrir** remet la feature en cours et conserve l’historique des constats, sans défaire les jalons ni les demandes.

- Les statuts **Livrée** et **Abandonnée** ne s’obtiennent que par la clôture. Une feature livrée reste prise en compte par les analyses ; une feature abandonnée en est exclue.
- La page rappelle l’avancement du projet et mène aux features qui restent à clore ; la saisie de chacune est conservée. Un projet est clos quand toutes ses features sont closes ou archivées, dont une au moins livrée ou abandonnée. Il est alors rangé dans **Projets clos** sur la page des projets.
- Chaque étape indique ce qu’il y reste à faire. Éléments, alertes et demandes sont réunis en **groupes repliables** : au départ, parmi les éléments et les alertes, seuls sont ouverts les groupes où une décision est attendue. **À confirmer seulement** et **Tout déplier / Tout replier** complètent l’étape Constater. L’état des groupes est conservé avec la saisie.
- Les jalons conservent aussi les règles de gestion des contrats, les éléments non livrés à leur date et la feature d’origine. Un jalon ne devient la référence des évolutions que si tout le domaine est livré, sauf choix contraire.
- L’onglet **Features livrées** d’un domaine (*Architecture du SI › Domaines*) liste les features qui y ont livré un objet, tous projets confondus, d’après ses jalons de clôture. Chaque ligne ouvre, dans le projet d’origine, le **Besoin métier**, les **Parcours et écrans**, les **Scénarios de test** ou le constat ; **Retour** ramène au domaine. Supprimer un jalon de clôture retire la livraison correspondante de la liste.
- Une feature close est en **lecture seule**, pour l’utilisateur, l’IA et le serveur MCP, jusqu’à sa réouverture (`ClosedFeatureGuard`). Ses étapes et ses conversations restent consultables. Les résultats de tests peuvent encore être importés, et ses objets dispatchés vers les domaines.
- Une version antérieure de SpecForge lit ces statuts comme « À cadrer » : mettez toute l’équipe à jour avant la première clôture d’un workspace partagé.

### Nouveau projet à partir des domaines

La carte **Faire évoluer l’existant** de la page **Nouveau projet / évolution** ouvre le cycle suivant : un parcours guidé (**Patrimoine**, **Acquis**, **Évolution**, **Vérifier**) reprend des objets métier des domaines et leurs règles de gestion dans un nouveau projet (`DomainProjectBuilder`).

- Un objet **livré**, ou **présent dans le code** (étape « Code » terminée, par exemple après un reverse), est marqué **Existant**, ainsi que ses règles. Les autres restent **À créer**. **Tout l’existant** sélectionne d’un coup ce qui est en place dans un domaine.
- Les objets référencés dans le même domaine, et les parents dont un objet hérite, sont repris avec la sélection. Les références et l’héritage sont conservés, dans le projet comme à la promotion.
- Deux objets de même nom technique ne peuvent pas être repris ensemble. Deux règles distinctes de même code sont gardées : la seconde est renumérotée.
- **Partir du besoin** : dans l’étape **Patrimoine**, décrivez l’évolution et l’IA présélectionne les objets et les features livrées à reprendre, avec une raison pour chacun (`DomainSelectionAiAgent`). Tout reste modifiable et rien n’est créé sans vous. Une nouvelle proposition remplace la précédente, pas vos choix faits à la main. Noms, descriptions, attributs et titres de règles des domaines sont envoyés au fournisseur d’IA configuré.
- L’étape **Acquis** n’apparaît que si des features closes ont livré les objets choisis, d’après les jalons du domaine. Elle propose de reprendre ce que le domaine ne stocke pas (`DeliveredFeatureImporter`) : exigences, cas d’usage, parcours, écrans, documents, Event Storming, Example Mapping, jeux de données, scénarios et tests, avec les acteurs, modules et termes du lexique qu’ils citent.
  - Seul ce que le constat de clôture déclare **livré** est repris, marqué **Existant**. Ce qui ne concerne que des objets non choisis est laissé de côté.
  - À nom égal, la feature la plus récente l’emporte. Un code déjà pris est renuméroté, y compris dans les textes.
  - Résultats de tests, conversations IA, coûts et contraintes du projet d’origine ne sont pas repris. Une feature rouverte ou dont le projet a disparu est signalée indisponible.
- Pour compléter un projet ouvert, **Ajouter de l’existant…** (étape Objets métier) ouvre le même parcours, sans l’étape **Évolution**. La feature active reçoit les objets choisis avec leurs règles, les acquis qui les concernent et l’état **Existant**. Ce qu’elle contient déjà n’est ni modifié ni dupliqué ; l’ajout s’annule d’un coup.
- L’étape **Vérifier** signale les autres features en cours qui créent ou modifient les mêmes objets, puis les cas d’usage, points d’entrée et objets non repris qui en dépendent (`DomainSelectionImpact`). C’est un avis : la création reste possible.
- Les domaines ne sont pas modifiés. Un objet repris et inchangé n’apparaît pas dans les **Objets métier non dispatchés** ; une fois modifié, promouvez-le : il met à jour son contrat d’origine.
- Dès qu’un objet, une règle, une exigence ou un écran **Existant** change, il passe à **À modifier** et compte dans le chiffrage ; s’il retrouve son contenu d’origine, il redevient **Existant** (`ExistingChangeTracker`). Changer son code ne compte pas. L’état choisi à la main l’emporte : remis à **Existant**, l’élément est suivi à partir de son contenu du moment. Cela vaut aussi pour l’existant issu d’un reverse.
- La page **Évaluer › Ce que ce projet change** (`ProjectChangesView`) liste ce que le projet ajoute, modifie ou laisse inchangé, avec l’avant et l’après de chaque propriété. Le résumé se copie en Markdown pour une revue. Un élément déclaré **À modifier** à la main y figure sans détail : son contenu d’origine n’est pas connu.

## Party Mode & Advanced Elicitation transverses (tous ateliers)

Dans **Besoin métier**, le focus inclut aussi les personas et les cas d’usage. Dans **BDD/TDD**, une même sélection peut contenir plusieurs scénarios Gherkin ou plusieurs cas de test TDD, même s’ils appartiennent à un seul fichier ou à une seule suite. Les diagnostics des revues **Métier**, **UX**, **BDD/TDD** et **FinOps** sont également ciblables dans la portée du chat actif.

Dans **Sécurité by design**, la sélection peut combiner des contrôles, des failles de conception, des données sensibles, des points d’entrée et des appels partenaires, même entre onglets. Un point d’entrée affiché dans plusieurs catégories ne compte qu’une fois. **Lancer l’analyse complète** reste une action à l’échelle du projet.

Depuis la barre compacte au-dessus du champ de saisie de **tous les chats IA** (Spec 9 étapes, UX, QA, FinOps/Cost, Portfolio, Audit 360°, Règle détaillée `RG-xxx`, ADR, Context Map/C4, Modèles & Contrats, Couche Domain, Use Cases/Sagas, Inbound, Outbound, Value Objects, Conception Frontend, Applicatifs & Services, Capacités, Glossaire & Gouvernance, Run/Backlog et Découpage User Stories), deux déclencheurs ouvrent le dialogue dédié plein écran (`WorkshopCollabDialog`) :
- **Party Mode** : table ronde multi-personas (2 à N intervenants présélectionnés selon l'atelier + personas personnalisés partagés avec `ThreeAmigosView`, 1 à 3 tours de table, cadre d'élicitation optionnel, questionnaires interactifs `VibeAskUserCard` et synthèse Facilitateur en plan d'actions cochables).
- **Advanced Elicitation** : challenge ciblé par 1 à 3 lentilles expertes parmi **10 lentilles intégrées** (*Red Team*, *Pre-Mortem J+90*, *Edge-Case Hunter*, *Ambiguity Killer*, *First Principles*, *Avocat du Diable*, *STRIDE / Sécurité & PII*, *Jour 2 / Résilience*, *5 Pourquoi*, *Conflits de parties prenantes*) + lentilles personnalisées, avec constats sourcés par sévérité, enchaînement multi-lentilles (`+ Lentille`) et escalade 1-clic vers **Party Mode**.
- **Focus IA partagé** : cliquez sur l’icône de cible d’un élément pour l’ajouter ou le retirer du focus. Le clic sur le libellé ouvre toujours sa fiche ; dans **Applications** et **Urbanisme SI / Context Map**, le clic sur la carte continue de gérer le focus. Le bandeau **Focus IA** affiche les éléments ciblés sous forme de puces : retirez-les une par une ou cliquez sur **Tout retirer**. Le chat natif, **Party Mode** et **Élicitation** utilisent la même sélection. Sans sélection, chaque atelier conserve son contexte habituel. Le focus suit la portée active (projet, domaine, application ou étape), et les sessions collaboratives sont distinctes par sélection. Le focus guide l’IA : ce n’est pas un verrou d’écriture. Les fiches à périmètre unique et les assistants de génération globale (comme le découpage complet d’une feature en User Stories) conservent leur portée.
- **Garde-fou lecture seule & Handoff natif** : les agents collaboratifs ne disposent que d'outils strictement en lecture seule (`WorkshopCollabAiEngine.isStrictlyReadOnlyTool`) et n'appliquent aucune mutation directe ; les décisions cochées sont transmises via **Appliquer via l'agent** au chat natif de l'atelier (réutilisant les patchs typés et l'historique Undo/Redo existants).
- **Persistance locale (`.local/`)** : les sessions et presets personnalisés sont stockés hors Git dans `<workspace>/.local/workshop_collab/` (`LocalWorkshopCollabStore`).

## Lancement & Validation

```powershell
cd packages\super_spec_forge
flutter pub get
flutter analyze
flutter run -d windows
```

Pendant le développement, lancez seulement les tests liés à la modification ; gardez la suite complète pour la fin, avant le commit :

```powershell
.\tool\test.ps1                            # tests modifiés ou du même nom que les fichiers modifiés (git)
.\tool\test.ps1 existing_change_tracker    # un ou plusieurs tests, séparés par des virgules
.\tool\test.ps1 -Zone ux,qa                # tous les tests commençant par ux ou qa
.\tool\test.ps1 -All                       # suite complète
```

Ajoutez `-List` pour voir la sélection sans rien lancer. Le script attend la fin des autres tests Flutter en cours avant de démarrer : plusieurs exécutions simultanées saturent la machine.

Les tests Reverse Design Backend utilisent des données de test autonomes. Pour
inclure aussi le test d'intégration historique, définir `SPECFORGE_OMS_BUNDLE`
avec le chemin du dossier `reverse-design-backend` du bundle OMS de référence.

## Installateur Windows (Inno Setup)

Prérequis : Visual Studio avec les outils C++ de bureau et Inno Setup 6 (`winget install --id JRSoftware.InnoSetup --exact`).
Depuis la racine du dépôt :

```powershell
.\installer\build-installer.ps1 -App SuperSpecForge
```

L'installateur généré est créé dans `..\..\build\installer\SuperSpecForge-<version>-windows-x64-setup.exe` (à partir du script [SuperSpecForge.iss](../../installer/SuperSpecForge.iss)) et installe l'application dans `%LOCALAPPDATA%\Programs\SuperSpecForge` sans élévation.

### Modèles et contrats

En lecture seule, le catalogue reste consultable et filtrable sans le volet
d'édition YAML. En mode édition, le volet reste disponible, à la demande en
niveau Light.

#### Onglet « Utilisé par »

La fiche d'un objet réunit ses règles de gestion, les cas d'usage qui le manipulent, ses objets parents et ses objets liés (`ContractUsagesTab`, calculé par `ContractUsageResolver`). Le Reverse Design Backend alimente les cas d'usage par `useCases[].usedObjects` (`[{"object": "SaleData", "access": ["read", "write"]}]`, accès `input`, `output`, `read` ou `write`). Sans ce champ, les liens sont déduits de l'agrégat cible, des entrées et sorties, des routes, des ports de persistance et des règles citées.

### Utiliser les BDD et TDD avec un agent IA

- **Lire** : `get_qa_overview` liste les scénarios et les cas TDD avec leur état (`existing` ou `missing`) ; `presence: "missing"` ne garde que les tests à écrire. `inspect_qa_artifact` donne le détail. Les deux acceptent `featureIdOrCode`.
- **Déclarer** : après avoir écrit et lancé les tests, `update_qa_test_presence` passe les cas à `existing` avec l'emplacement du test (mode écriture MCP). Un audit antérieur à cette déclaration ne l'annule pas ; un audit plus récent fait foi.
- **Construire** : les prompts d'implémentation et de tests unitaires des modèles et des cas d'usage citent les scénarios et cas liés par l'objet métier, les règles et les exigences (`LinkedTestsResolver`), à partir du projet ouvert.
- **Suivre** : `import_qa_test_report` (MCP) ou « Importer les résultats » (étape Couverture & Export) lit un rapport JUnit XML et reporte réussite, échec et date sur les cas TDD et scénarios BDD (`QaTestReportImporter`, enregistré dans `qa/test_runs.json`). Le nom du test porte l'étiquette `[FEAT-01/TDD-001/TC-001]` ou `[FEAT-01/SCN-001]` ; sans étiquette, le `testRef` du cas sert de lien.
- **Jeux d'essai** : le Reverse Spec relève les données des tests et des mocks dans `bdd/<slug>.bdd.json -> fixtures[]`. Chaque jeu est `complete` (utilisable tel quel) ou `partial` ; ceux tirés des étapes des scénarios sont partiels, limités à 25 par feature, et le bilan d'import dit combien n'ont pas été repris. Chaque scénario (`fixtureIds`) et chaque cas TDD (`fixtureId`) indique son jeu : la ligne « Données » au-dessus des étapes l'affiche, un clic montre son contenu, et l'absence de jeu est signalée.

# SpecForge — Copywriting Landing Page Produit

> **Kit Marketing SpecForge** · Document 2/3 (Maquette éditoriale prête à intégrer sur le Web)  
> Voir aussi : [Dossier Marketing & Sales Playbook](./MARKETING_PLAYBOOK.md) · [Plaquette Exécutive (One-Pager)](./EXECUTIVE_ONE_PAGER.md)

---

## [SECTION 1 — HERO]

**Sur-titre (Badge)**  
`NOUVEAU PARADIGME · SPEC-DRIVEN AGENTIC ENGINEERING`

**Titre principal (H1)**  
### Arrêtez le *Vibe Coding* et l'IA agentique anarchique.  
### Forgez des logiciels d'entreprise gouvernés de l'idée au Run via une IA experte.

**Sous-titre (Lead)**  
**SpecForge** est l'atelier Desktop *Local-First* qui aligne **Produit, Architecture, Développement, QA et FinOps** autour d'un référentiel vivant sous **Git**. Transformez une idée métier — ou auditez votre code legacy — en contrats DDD, parcours UX, tests BDD/TDD, chiffrage TCO et prompts agentiques prêts à builder.

**Boutons d'action (Double CTA)**  
- **[Bouton Primaire]** : `Télécharger SpecForge pour Windows`  
- **[Bouton Secondaire]** : `Découvrir le parcours 360° →`

**Bandeau de réassurance technique (Micro-badges sous le CTA)**  
`✓ 100 % Local-First & Git-Native` · `✓ Multi-LLM Cloud & Locaux (Gemini, Claude, OpenAI, Strata, Ollama, llama.cpp, LM Studio)` · `✓ DDD, C4, MADR & Architecture Hexagonale` · `✓ Standards ouverts (JSON Schema, OpenAPI, AsyncAPI, Gherkin)`

---

## [SECTION 2 — LE CONSTAT MARCHÉ]

**Sur-titre**  
`POURQUOI L'INGÉNIERIE LOGICIELLE DOIT CHANGER D'OUTILLAGE`

**Titre (H2)**  
### Coder dix fois plus vite sans cadre métier, c'est juste accumuler de la dette dix fois plus vite.

**Corps en 3 colonnes contrastées**

1. **Les docs statiques meurent au Sprint 1**  
   Word, Confluence, Miro et Excel ne compilent pas. Dès que le développement démarre, la spécification diverge du code réel et chaque évolution devient une archéologie coûteuse.
2. **Le *Vibe Coding* et l'IA agentique sans jalon de contrôle cassent l'urbanisation du SI**  
   Prompter un agent de code ou lancer une IA agentique sans jalon de contrôle, sans langage omniprésent, sans règles de gestion formalisées et sans garde-fous d'architecture produit des silos incohérents, avec des règles de gestion dupliquées et des failles de sécurité démultipliées.
3. **SpecForge compile le métier vers l'exécution**  
   Vos exigences, votre lexique, vos contrats JSON Schema, vos ADR et vos scénarios de test forment une **source de vérité unique et exécutable** qui pilote vos agents IA avec une précision chirurgicale.

#### La règle des 30 % : pourquoi « coder vite sans spec » coûte deux fois plus cher
Le code ne représente que **30 % de la complexité réelle d'un projet**. Accélérer ces 30 % avec une IA sans spécifications complètes et alignées sur le code de production déclenche un double gaspillage :
- **Génération de fonctionnalités non voulues** : par nature, une IA cherche à **« combler le vide »** — dès qu'une spec est floue ou désynchronisée, l'agent invente des comportements, écrans ou règles jamais demandés.
- **Over-engineering agentique & coûts IA doublés** : sans bornes ni *Non-objectifs* explicites, l'agent sur-conçoit spontanément (abstractions prématurées, couches et dépendances superflues). Vous payez **une première fois** la génération sur-dimensionnée, puis **une seconde fois (au minimum)** en correctifs, nettoyage et réalignement sur le réel.

<details>
<summary><strong>Comprendre en détail : Qu'est-ce que la dette générée par l'IA agentique ? (7 visages concrets)</strong></summary>

La **dette générée par l’IA agentique** (*Agentic AI Debt*) est l’accumulation accélérée d’un code, d’une architecture et de dépendances produits à haute vitesse par des agents autonomes, **sans gouvernance métier ni garde-fous d’architecture**, jusqu’à ce que le système devienne opaque, coûteux et risqué à faire évoluer. Contrairement à la dette technique classique (souvent née de raccourcis humains conscients), la dette agentique est **massive, silencieuse et systémique**, car une IA génère en quelques minutes ce qu’une équipe mettait des semaines à écrire :

1. **Dette fonctionnelle (« combler le vide »)** : face à une spécification incomplète ou désynchronisée du code de production, l’agent invente des champs, écrans ou règles métier **jamais demandés** pour « boucher les trous ».
2. **Over-engineering agentique** : sans *Non-objectifs* ni Design Patterns imposés, les agents sur-complexifient (abstractions prématurées, couches superflues, généricité inutile et explosion de fichiers), doublant le coût en tokens et en revue.
3. **Duplication des règles & dérive sémantique (synonymes toxiques)** : faute de glossaire partagé et de registre de contrats unique, un agent crée `client_id` dans un service, `customer_account_id` dans un autre, et duplique une même règle de calcul dans trois modules.
4. **Érosion d’architecture (*Architecture Drift*)** : contournement des frontières propres (appels directs BDD depuis un contrôleur ou BFF, logique métier dans l’infrastructure, couplage entre Bounded Contexts et oubli des compensations dans les Sagas).
5. **Appels anarchiques de MCP & perte de contexte** : sans modèle unifié, les agents multiplient les appels désordonnés aux outils/MCP, saturant leur fenêtre de contexte et prenant des décisions locales incohérentes.
6. **Failles de sécurité silencieuses & dette *Supply Chain*** : contrôle d’accès objet absent (**BOLA / IDOR**), fuite **PII** dans les logs, absence d’idempotence sur les files de messages ou ajout de dépendances externes non auditées (*slopsquatting*).
7. **Dette cognitive & « Mur du Day 2 »** : personne n’ayant conçu ni relu en profondeur le code généré, l’équipe perd la maîtrise mentale du système ; lors d’un incident à 3h du matin (latence P99, boucle $O(n^2)$, *race condition*), le **MTTR** explose et les rustines promptées dans l’urgence aggravent la dette.

**Comment SpecForge évite cette dette** : en verrouillant le métier et le vocabulaire avant de coder (Glossaire, `RG-xxx`, *Non-objectifs*, BDD/TDD), en imposant des contrats et des patterns (OpenAPI/AsyncAPI, Architecture Hexagonale, 22 Design Patterns GoF, ADR actifs) et en gardant l’ingénieur en posture de **Product Engineer** effectuant une revue de code chirurgicale.

</details>

<details>
<summary><strong>L’illusion des « Skills à tout faire » : pourquoi empiler des règles Markdown ne suffit pas</strong></summary>

Beaucoup d’équipes pensent gouverner l’IA en accumulant des dizaines de fichiers « Skills » génériques censés tout cadrer à la volée. En pratique, piloter un SI critique par une collection de Skills pose cinq problèmes structurels :

1. **Trop de Skills = saturation & *Skill Confusion*** : empiler des dizaines de fichiers Markdown (architecture, sécurité, front, back, DB, tests, conventions) engorge la fenêtre de contexte du LLM ; les consignes se contredisent et l’attention du modèle se dilue.
2. **Exécution probabiliste : ils s’exécutent… ou pas** : un Skill reste du texte interprété de façon non déterministe. Sous charge ou sur une tâche complexe, l’agent peut ignorer un skill silencieusement, n’en appliquer que la moitié ou déclencher le mauvais.
3. **Coût caché de maintenance & *Skill Sprawl*** : chaque évolution de stack, de règle métier ou de contrat oblige à maintenir à la main des dizaines de skills dispersés entre dépôts — qui se désynchronisent du code réel et deviennent une nouvelle documentation morte.
4. **Aucun validateur d’état ni calcul déterministe** : un Skill *conseille* au LLM quoi faire, mais ne peut ni valider un JSON Schema Draft 2020-12, ni exécuter un audit d’urbanisme, ni calculer un PERT/TCO exact ou vérifier un nommage face au glossaire.
5. **Charge cognitive & commandes de lancement difficiles à retenir** : multiplier les skills oblige chaque développeur à mémoriser des dizaines de commandes slash, de noms d’invocation ou d’arguments exacts pour déclencher le bon workflow au bon moment — créant une friction mentale permanente, des oublis fréquents et le réflexe de revenir à des prompts approximatifs.

**Pourquoi SpecForge surpasse l’approche par Skills** : au lieu de consignes textuelles probabilistes maintenues à la main, SpecForge orchestre **+20 agents spécialisés par atelier**, **outils internes déterministes, exposés par un serveur MCP local** et des **prompts compilés à la demande** par couche et par stack — injectant uniquement le glossaire, les schémas JSON, les ADR *Acceptés* et les Design Patterns exacts requis à l’instant T.

</details>

<details>
<summary><strong>Pourquoi une IHM dédiée surpasse le tout-CLI et les retours Markdown bruts</strong></summary>

Travailler uniquement en CLI (ligne de commande) avec des retours Markdown qui défilent devient vite complexe à suivre pour un humain dès qu’un projet dépasse quelques entités :

1. **Flux CLI linéaires & retours Markdown interminables** : dans un terminal, les réponses de l’IA défilent en longs blocs de texte ; il est difficile de garder une vue d’ensemble stable, de comparer deux versions ou de retrouver une décision enfouie 300 lignes plus haut.
2. **Lire un JSON Schema complexe à l’œil nu est source d’erreurs** : auditer à la main des schémas JSON Draft 2020-12 imbriqués (sous-objets, tableaux, `$ref`, bornes, regex, `x-enumNames`, `x-database-index`, relations `1:N`) en texte brut épuise l’attention et laisse passer des oublis critiques.
3. **L’IHM dédiée rend la complexité immédiatement pilotable** : une interface visuelle spécialisée offre un **Arbre & Inspecteur d’objets synchronisé**, un **validateur Seed en direct**, la frise **Event Storming plein écran**, la **Context Map & C4**, l’**Example Mapping 4 couleurs**, le **comparateur Diff 3-voies (`+ / ~ / -`)** et les **matrices Saga/QA**.
4. **Collaboration multi-profils sans sacrifier les standards ouverts** : grâce au Prisme *Product / Architect / Dev*, un profil métier valide des écrans et règles lisibles sans subir la syntaxe JSON/CLI, tandis que tout reste persisté proprement sous **Git** en JSON/Markdown/**OpenSpec (`specs/`)** pour vos pipelines et agents IDE.

</details>

<details>
<summary><strong>Pourquoi l’IA peine (et se trompe souvent) face aux décisions d’un SI d’envergure ?</strong></summary>

Développer un système d’information d’entreprise ne se résume pas à produire du code qui compile : c’est prendre en continu des milliers d’arbitrages d’urbanisation, de compromis métier, de conformité, d’exploitation et de TCO. Sur ces choix décisifs, l’IA reste structurellement limitée et choisit fréquemment la mauvaise option :

1. **Optimisation locale par probabilité vs cohérence globale du SI** : un LLM génère la réponse statistiquement la plus plausible à partir de sa fenêtre de contexte immédiate. Il optimise ce qui « compile et répond vite » dans un module isolé, au détriment des invariants transverses, de l’urbanisation entre domaines et de la maintenabilité sur 5 à 10 ans.
2. **Cécité au contexte organisationnel, politique et réglementaire** : découper des *Bounded Contexts* (loi de Conway), arbitrer entre autonomie des équipes, souveraineté des données, conformité (RGPD, DORA, NIS2) et contraintes contractuelles dépend de réalités humaines et juridiques absentes du code source.
3. **Compromis irréversibles & coûts cachés invisibles au Jour 1** : choisir entre cohérence forte et *eventual consistency* (Saga), modèle relationnel strict ou événementiel, cache ou recalcul ne se juge pas sur la syntaxe. Sans visibilité sur la volumétrie réelle ni le coût d’une migration à chaud, l’IA opte tantôt pour un raccourci fragile, tantôt pour un *over-engineering* coûteux.
4. **Lissage silencieux des ambiguïtés et dilemmes métier** : face à deux règles de gestion contradictoires, un cas limite financier ou un arbitrage sécurité/ergonomie (RBAC, audit), l’IA « comble le vide » avec un compromis moyen plausible — là où un expert doit trancher nettement ou dire non.
5. **Absence d’imputabilité en production (Day 2)** : une IA ne porte ni la responsabilité juridique d’une faille, ni l’astreinte à 3h du matin face à une transaction bloquée. Plus le SI est critique, plus chaque décision structurante (ADR, contrat, schéma, règle `RG-xxx`) doit être posée, comprise et assumée par des humains.

**Avec SpecForge, l’IA ne décide plus à l’aveugle** : vos experts posent et verrouillent les vrais arbitrages (lexique, règles `RG-xxx`, contextes DDD, ADR MADR, contrats et Sagas) avant de déléguer l’exécution répétitive aux agents.

</details>

<details>
<summary><strong>Pourquoi le développement via IA ne fonctionne-t-il presque jamais du premier coup ? (Limites Front & Back)</strong></summary>

Un agent IA donne l’illusion de livrer 85 à 90 % d’une fonctionnalité en quelques secondes. Pourtant, le code fonctionne très rarement du premier coup en conditions réelles : un LLM prédit une implémentation statistiquement plausible à partir d’un contexte partiel, sans voir l’écran rendu, sans exécuter la base de données ni affronter les contraintes du SI. Les 10 à 15 % restants concentrent l’essentiel des bugs et déclenchent un « effet ping-pong » coûteux en tokens et en régressions — pour des raisons distinctes en **Frontend** et en **Backend** :

**Côté Frontend · UI, UX, États & Rendu**
1. **Cécité visuelle & ergonomie réelle (« coder sans voir »)** : un LLM écrit du layout (CSS, Flutter, Vue, React) à l’aveugle, sans voir le rendu réel dans le viewport — débordements (*overflow*), alignements instables, hiérarchie visuelle plate, contrastes WCAG non tenus et responsive cassé dès qu’un texte s’allonge.
2. **Explosion combinatoire des états d’interface** : le premier jet ne couvre que le *happy path* et oublie presque toujours les états critiques : chargement (*skeleton/spinner*), états vides, erreurs réseau partielles, double-clic concurrent, annulation, pagination, filtres combinés et formulaires non enregistrés.
3. **État client, cycle de vie & effets de bord fragiles** : re-renders en boucle, listeners non libérés, *race conditions* entre appels API asynchrones et désynchronisation entre cache local et état serveur après mutation apparaissent dès les vrais clics utilisateur.
4. **Dérive du Design System, accessibilité & navigation** : sans tokens, composants atomiques et guards RBAC strictement imposés, l’IA réinvente des styles locaux, duplique des widgets existants, casse la navigation clavier/focus et laisse des impasses de routage.
5. **Ping-pong de retouches & régressions en cascade** : corriger un écran en langage naturel (« décale ce bouton », « garde la sélection au tri ») fait souvent régresser un autre comportement d’interface — transformant les 10 % restants en longues boucles de retouches.

**Côté Backend · Domaine, Données, Contrats & Production**
1. **Ambiguïté des règles métier & oubli des cas limites** : sur un prompt générique, l’IA produit une logique nominale plausible mais rate les invariants critiques : arrondis financiers, TVA, fuseaux horaires, droits RBAC par ressource, transitions d’état interdites et règles `Quand / Si / Alors` en conflit.
2. **Désalignement des contrats, schémas & données réelles** : noms de champs approximatifs ou incohérents entre DTO, OpenAPI, événements AsyncAPI et base de données : nullabilité mal gérée, types laxistes, contraintes d’unicité, relations `1:N`, formats de dates et migrations cassantes.
3. **Concurrence, transactions & résilience distribuée omises** : dès le premier jet, l’IA omet couramment l’idempotence, le verrouillage optimiste (`__v`), les transactions multi-agrégats, les Sagas avec compensation/rollback, les timeouts/retries et la gestion des échecs partiels sur les APIs externes.
4. **Performance sous charge & failles de sécurité silencieuses** : un endpoint qui passe avec 5 lignes en base locale cache souvent des requêtes `N+1`, des index manquants, des chargements mémoire non bornés, ou des brèches **BOLA/IDOR**, injections et fuites **PII** dans les logs.
5. **Tests complaisants & décalage d’environnement** : quand l’IA écrit code et tests dans la même foulée, ses mocks trop permissifs valident ses propres hypothèses erronées (voire des APIs ou versions de librairies obsolètes/hallucinées), reportant les pannes à l’intégration.

**Comment SpecForge maximise la réussite dès le premier jet** : plutôt que de corriger un code deviné à l’aveugle, il verrouille l’amont avant la génération. Côté **Frontend**, il cadre parcours, états d’écran, Design System (`DESIGN.md`, `TOKENS.json`, composants atomiques) et guards RBAC — ou bascule sur le studio No-Code IA **SuperDesigner** quand le code sur-mesure n’est pas requis. Côté **Backend**, il fournit des JSON Schemas stricts, règles `RG-xxx`, contrats OpenAPI/AsyncAPI, Sagas, ADR *Acceptés* et suites BDD/TDD rédigées avant le code — éliminant l’essentiel des allers-retours.

</details>

#### Pourquoi Jira, Confluence, Miro & Excel deviennent lourds et obsolètes

Le millefeuille bureautique hérité des années 2000 ralentit vos équipes et pousse les agents IA à des appels anarchiques de MCP faute de modèle unifié :
- **Confluence, Word & Wikis** : de la *documentation morte* en prose libre, jamais validée par schéma et désynchronisée de Git dès le Sprint 1.
- **Jira & Ticketing générique** : le métier fragmenté en milliers de micro-tickets plats sans vision Bounded Context, invariants DDD ni impacts SI — une taxe administrative lourde qui affame les LLM de contexte.
- **Excel de chiffrage & matrices** : des classeurs fragiles déconnectés du périmètre réel, incapables de simuler l'accélération IA ou le TCO Run Cloud/LLM sur 5 ans.
- **Miro & diagrammes figés** : des ateliers Event Storming ou C4 qu'il faut ressaisir manuellement dans le backlog, les APIs et le code.

> **Avec SpecForge**, ces artefacts redeviennent **vivants, typés, audités et versionnés sous Git** — remplaçant 5 à 7 outils SaaS cloisonnés par une seule forge d'ingénierie continue.

#### L'IA augmente vos experts — elle ne doit jamais les remplacer

Dans un contexte d'entreprise à haut risque, **un non-expert ne peut pas bâtir seul une application critique avec un prompt générique**. Les arbitrages d'ingénierie qui font la robustesse d'un système en production ne s'improvisent pas :
- **Design Patterns d'implémentation** (*Strategy, State, Adapter, Chain of Responsibility…*) pour préserver l'évolutivité ;
- **Sagas & matrices de compensation** pour garantir l'intégrité des données en cas d'échec partiel ;
- **Messaging asynchrone & contrats distribués** (*AsyncAPI, événements domaine, Anti-Corruption Layers, idempotence*).

**La voie fiable ? Les 3 Harnais de Gouvernance IA sous le guidage de vos *Product Engineers*.** SpecForge bride l'IA via trois sas successifs — *Harnais Spécification Métier* → *Harnais Contrat & Design* → *Harnais Build & Run* — et libère vos développeurs de 70 % de plomberie CRUD/DTO. Ils deviennent des **Product Engineers** : garants des domaines DDD, du nommage exact, de la performance sous charge (P99, `.lean()`, `__v`) et de la sécurité Day 2 (revue de code chirurgicale contre les failles BOLA ou fuites PII dans les logs).

---

## [SECTION 3 — PARCOURS 360° EN 4 TEMPS]

**Sur-titre**  
`UNE CHAÎNE DE VALEUR CONTINUE, ZÉRO RESSAISIE`

**Titre (H2)**  
### De la première intuition métier au prompt d'implémentation Delta.

#### Étape 01 · Cadrer, Spécifier & Chiffrer (`Spec`)
Co-concevez avec **4 Wizards IA spécialisés** : **Glossaire d'entreprise & Lexique projet** (pour verrouiller chaque terme métier), Cadrage & Personas, Exigences MoSCoW, **Event Storming plein écran**, Objets métiers JSON Schema, **Example Mapping 4 couleurs**, Règles `RG-xxx` enrichies de vos fichiers Word/Excel/PDF, **Parcours et écrans (UX)**, **Scénarios de test (BDD/Gherkin & TDD)**, **Cohérence et décision (Audit 360° Go/No-Go)**, **Estimation des coûts (PERT + TCO 1/3/5 ans)** et **Documentation consolidée par Feature (`FEAT`)**.

#### Étape 02 · Urbaniser, Gouverner les Nommages & Modéliser en DDD (`Design`)
Promouvez vos objets métiers en un clic vers vos domaines applicatifs. Structurez et auditez votre **Capability Map L1/L2**, votre **Context Map DDD** et votre **Modèle C4**. Verrouillez la **gouvernance des nommages** entre **Dictionnaire technique**, entités DDD, contrats **OpenAPI REST** et messages **AsyncAPI** — formant votre **registre unique de contrats polyrepo** et votre export **OpenSpec (`specs/`)**. Affinez la Couche Domain à 8 volets, les Value Objects, les Sagas, les mappings ACL et vos **ADR au format MADR** consultables par tous les agents IA.

#### Étape 03 · Générer le Code Pro & l'UI No-Code (`Build`)
Suivez l'avancement item par item (*Conception → Validation → Code → Livraison*). Générez des **prompts agentiques d'Architecture Hexagonale**, couche par couche et adaptés à votre stack (*NestJS, Flutter Clean/Riverpod, Nuxt* ou vos propres règles), où chaque **ADR Accepté**, vos **matrices TDD** et vos **22 Design Patterns GoF** (*Strategy, Adapter, Chain of Responsibility, State, Decorator…* choisis sur chaque Use Case & Saga) guident l'IA pour produire un code propre, découplé et testable dès le premier jet. Besoin d'un front immédiat ? Exportez directement vos écrans et repositories vers le studio visuel **SuperDesigner**.

#### Étape 04 · Faire vivre le produit sans régression (`Itérations N+1 & Run`)
En Lot 2 ou Lot 3, ne repartez jamais de zéro : **synchronisation et Merge 3-voies** entre Features et Design, détection de dérive, **jalons SemVer assistés** avec graphe de propagation d'impact, **Prompts IA en mode Delta (`vN → vN+1`)**, et pilotage des tâches récurrentes d'exploitation avec **diagrammes d'Ishikawa IT**.

---

## [SECTION 4 — BENTO GRID DES ATOUTS DIFFÉRENCIANTS]

**Sur-titre**  
`CONÇU POUR LES ÉQUIPES EXIGEANTES`

**Titre (H2)**  
### Tout ce qu'il faut pour industrialiser l'IA à l'échelle du SI.

| Carte Bento | Accroche & Valeur | Preuve fonctionnelle intégrée |
| :--- | :--- | :--- |
| **1. +20 Agents IA, Outils Internes & Serveur MCP** | Fini le prompt générique qui devine au hasard. Chaque atelier — Spec, UX, QA, FinOps, Audit 360°, Portfolio, Glossaire, Context Map / Business Capabilities / C4, Design fin et Run SRE — embarque un expert métier qui **adapte ses questions et son vocabulaire à votre profil / prisme** et s'appuie sur des outils internes, exposés par un serveur MCP local (introspection SI & multi-projets, audits et simulateurs déterministes, synchro non destructive, pilotage live de l'écran). | *Product Strategist, Domain Modeler, Context Mapper, ADR Architect, Project Auditor, FinOps & SRE · Questions calibrées par profil/prisme · Outils auditables (`list_business_capabilities`, `run_context_map_coherence_audit`, `inspect_domain_layer`, `simulate_cost_scenario`, `focus_context_map_item`…).* |
| **2. ADR Exécutables & 22 Design Patterns GoF** | Vos décisions d'architecture ne dorment plus dans un wiki : les **ADR Acceptés** et les **Design Patterns d'implémentation choisis** (*Strategy, Adapter, Chain of Responsibility, State…*) pilotent directement chaque Use Case, Saga et prompt Build pour garantir un code IA niveau Senior, découplé et homogène. | *Cycle MADR complet, catalogue 22 patterns Refactoring Guru avec `rationale`, 9 couches Hexagonales & matrices TDD.* |
| **3. OpenSpec (`specs/`), Dossiers par Jalon & Nommages Unifiés** | Exportez vos spécifications exécutables **OpenSpec**, consultez chaque **Dossier Technique figé par jalon** avec **résumé IA par Prisme**, et imposez les mêmes nommages exacts du Glossaire jusqu'aux APIs OpenAPI et messages AsyncAPI en architecture **polyrepo**. | *`OpenSpecSddExporter`, `TechnicalDossierExporter` par jalon, `MarkdownSummaryPrism`, Glossaire & Dictionnaire technique injectés dans toute l'IA.* |
| **4. Qualité Shift-Left : BDD & TDD Natifs** | Générez en un clic vos fixtures aux bornes, vos fichiers `.feature` Gherkin (FR/EN) et vos suites TDD *Red → Green → Refactor* reliés à chaque règle `RG-xxx`. | *Audit automatique de couverture 360° Métier + UX ↔ Tests.* |
| **5. Pont Design System, Figma & No-Code** | Reliez vos tokens WCAG `AA`/`AAA`, vos composants Atomic Design, vos routes/guards RBAC et vos nœuds Figma, puis prévisualisez l'application dans **SuperDesigner**. | *Analyse visuelle IA des maquettes & promotion UX non destructive.* |
| **6. Pilotage FinOps & Audit Go / No-Go** | Mesurez un score de maturité objectif sur 100 avant de lancer le Build et chiffrez CAPEX (PERT 3 points), gain IA, OPEX Cloud/LLM et TCO sur 1, 3 et 5 ans. | *Grille TJM d'entreprise, abaques transverses et export exécutif CSV/Markdown.* |

---

## [SECTION 5 — FOCUS GREENFIELD + BROWNFIELD (REVERSE ENGINEERING)]

**Sur-titre**  
`NEUF OU LEGACY : MÊME RIGUEUR`

**Titre (H2)**  
### Vous avez déjà des centaines de milliers de lignes de code ? Rétro-concevez votre métier.

La plupart des outils de conception vous abandonnent face à un système existant non documenté. **SpecForge intègre un préparateur d'audit de Reverse Engineering métier multi-agents** :

- **Orchestration par sous-agents spécialisés** : un coordinateur cartographie le dépôt entier, fige les Bounded Contexts et délègue l'investigation à des sous-agents par domaine et par mission.
- **Zéro invention, 100 % sourcé** : chaque capacité, persona, rôle RBAC, règle de gestion macro/micro (`Quand / Si / Alors`) et parcours Event Storming (`Commande → Événement`) est justifié par **fichier, symbole et numéros de lignes**, en séparant explicitement faits observés et propositions inférées.
- **Continuité d'architecture immédiate** : obtenez votre Capability Map, votre Context Map DDD, votre Modèle C4 et un contrat JSON structuré par Bounded Context, en lecture seule et dans le strict respect de vos secrets et exclusions.

---

## [SECTION 6 — UN RÉFÉRENTIEL, TROIS REGARDS (`PRISME ADAPTATIF`)]

**Sur-titre**  
`COLLABORATION SANS FRICTION`

**Titre (H2)**  
### Imaginez que… La documentation trop verbeuse — ou trop peu nombreuse —, c'est fini.

**Accroche narrative**  
Imaginez ne plus jamais subir ni les spécifications de 120 pages indigestes, ni une documentation trop peu nombreuse réduite à trois lignes floues qui obligent à deviner les cas critiques.  
- **La documentation s'adapte à vous : toujours complète sous le capot, précise au besoin ou synthétique à l'écran, sans jamais résumer.** Les agents IA comblent les zones d'ombre là où les specs manquaient ; vous passez ensuite en un clic d'une vue épurée pour décider vite à la précision technique intégrale quand vous voulez creuser.
- **Les séances de chat IA s'adaptent également à vous.** **Fini les questions IA difficiles à comprendre avec des réponses hasardeuses** parce que l'IA parle *trop technique* à un métier ou *trop fonctionnel* à un développeur.

Grâce au **Prisme SpecForge**, basculez l'interface entière **et le questionnement des agents IA** en temps réel selon **4 dimensions** — l'IA adapte automatiquement ses questions de clarification, son vocabulaire et son niveau de technicité à votre profil et à votre niveau de maîtrise (`Débutant`, `Intermédiaire`, `Expert`) :

- **Prisme `Product`** · *Idéal pour PM, PO, Business Analysts & Sponsors*  
  Vue épurée centrée sur la valeur, le lexique, les parcours UX, les règles métier, les priorités MoSCoW et le budget — disponible en mode **Lecteur** pour des revues de validation sans risque. **L'IA pose des questions orientées valeur, usages et règles métier, sans jargon technique.**
- **Prisme `Architect`** · *Idéal pour Urbanistes, Enterprise & Solution Architects*  
  Vision transversale des domaines applicatifs, Context Map DDD, Modèle C4, ADR MADR, cohérence inter-features, impacts SI et TCO global. **L'IA oriente ses questions vers les frontières de domaines, les couplages, les arbitrages ADR et les risques SI.**
- **Prisme `Dev`** · *Idéal pour Tech Leads, Développeurs Backend/Frontend/BFF & QA*  
  Accès complet Expert aux identifiants techniques, DSL, JSON Schemas Draft 2020-12, Couche Domain 8 onglets, Sagas, fixtures TDD, stacks techniques et prompts agentiques Delta. **L'IA formule des questions précises sur les contrats, invariants, cas aux limites, résilience et choix d'implémentation.**

> *Astuce ergonomie : masquez en un clic tous les panneaux de Chat IA pour travailler en plein écran sur vos frises Event Storming, vos arbres d'objets ou vos matrices d'architecture.*

---

## [SECTION 7 — SÉCURITÉ, SOUVERAINETÉ & ARCHITECTURE ENTERPRISE]

**Sur-titre**  
`ENTERPRISE-READY PAR CONSTRUCTION`

**Titre (H2)**  
### Vos spécifications sont votre propriété intellectuelle la plus précieuse. Gardez-les chez vous.

- **Local-First & 100 % Git-Native** : aucune base cloud propriétaire. Chaque terme du glossaire, chaque objet métier, chaque écran et chaque ADR est enregistré dans un fichier unitaire propre au sein de votre dossier workspace Git — pensé pour les branches, les diffs lisibles et les Pull Requests.
- **Base vectorielle locale (`SQLite FTS5 + Vecteurs`)** : index hybride embarqué dans votre workspace mêlant recherche exacte et vecteurs sémantiques. **Avantages** : détection instantanée des ADR applicables, impacts, doublons et synonymes cachés — tout en nourrissant vos agents IA/MCP sans serveur externe. **Sécurité** : zéro base vectorielle cloud tierce, index ignoré par Git et garde de souveraineté locale (100 % hors-ligne via Ollama / `llama.cpp` ou FTS5 seul).
- **Liberté Multi-LLM totale (Cloud & LLM locaux)** : connectez **Google Gemini**, **Anthropic Claude** (API ou Claude CLI), **OpenAI** **ou vos propres LLM locaux et serveurs auto-hébergés** avec pré-réglages intégrés (**Strata**, **llama.cpp**, **Ollama**, **LM Studio**, **vLLM**) selon la politique de sécurité et les exigences *air-gap* de votre organisation.
- **Interopérabilité & Réversibilité** : exportez à tout instant en Markdown, HTML5 autonome, JSON Schema Draft 2020-12, OpenAPI, AsyncAPI, Gherkin `.feature`, MADR et CSV.

---

## [SECTION 8 — FAQ]

**SpecForge remplace-t-il mon IDE ou mon agent de code (Copilot, Claude Code, Cursor) ?**  
Non, il se place juste en amont et les démultiplie. Au lieu de prompter à l'aveugle dans l'IDE, SpecForge génère des prompts agentiques hexagonaux complets (schémas résolus, règles `RG-xxx`, ADR *Acceptés*, structure de dossiers de votre stack et tests unitaires attendus) que votre agent de code exécute sans dérive.

**Pouvons-nous personnaliser les prompts Build pour nos propres frameworks et conventions internes ?**  
Oui. L'éditeur de **Stacks techniques** vous permet de cloner les profils fournis (*TypeScript/NestJS*, *Flutter Clean/Riverpod*, *Nuxt*) ou de créer les vôtres couche par couche (arborescence `{{domain}}`/`{{module}}`, règles Markdown d'implémentation et de test, et documentation IA globale).

**Comment l'outil gère-t-il les évolutions après une première mise en production ?**  
SpecForge embarque un moteur de **Merge 3-voies**, des **Jalons d'itération par domaine** avec calcul d'impact SemVer, et un générateur de **Prompts Build en mode Delta (`vN → vN+1`)** qui décrit précisément les migrations à appliquer sans écraser l'existant.

**Peut-on l'utiliser sur un projet purement Backend / API sans interface graphique ?**  
Absolument. Chaque étape optionnelle s'adapte à la typologie du projet : les Scénarios de test (BDD/TDD), la modélisation DDD, les exports OpenAPI/AsyncAPI, les Sagas et les prompts Hexagonaux couvrent intégralement les microservices, APIs et BFF sans imposer de couche UI.

**SpecForge remplace-t-il Jira, Confluence, Word, Miro et Excel ?**  
Oui sur toute la chaîne de conception, spécification, architecture, chiffrage et suivi de réalisation : au lieu d'administrer des micro-tickets plats dans Jira, des pages Confluence vite périmées, des tableaux Miro non exploitables et des classeurs Excel déconnectés, vous pilotez des artefacts typés, audités et versionnés dans Git. Et pour une transition en douceur, tous vos livrables s'exportent en Markdown, HTML5, CSV, Gherkin et OpenAPI.

**Quelle qualité de code une IA produit-elle vraiment avec SpecForge, et comment éviter le « code spaghetti » ?**  
Une IA génère du code médiocre quand les specs sont vagues ; avec des contrats formels, elle atteint un niveau d'ingénierie Senior. SpecForge fournit à l'agent de code des **JSON Schemas Draft 2020-12** stricts, les invariants de la **Couche Domain à 8 volets**, les **ADR Acceptés**, les **matrices de tests TDD** et vos **choix explicites parmi les 22 Design Patterns GoF** (*Strategy, Adapter, Chain of Responsibility, Decorator, State, Factory…* avec leur rôle attendu sur chaque Use Case et Saga) répartis sur **9 couches d'Architecture Hexagonale** — garantissant un code propre, testable, sans couplage accidentel et homogène entre toutes les équipes.

**Un profil non expert peut-il bâtir seul une application d'entreprise grâce à l'IA ?**  
Non, et c'est précisément pourquoi SpecForge a été conçu. Dans un SI à forts enjeux (finance, conformité, intégrations multiples), les **Design Patterns**, les **Sagas avec compensation**, le **messaging asynchrone** et l'urbanisation DDD ne s'improvisent pas : une erreur silencieuse se paie très cher en production. SpecForge place au contraire **l'expertise humaine au centre** — assistée par des agents IA spécialisés par discipline et verrouillée par des garde-fous déterministes — pour multiplier l'impact de vos experts sans jamais livrer le SI à l'improvisation.

**Pourquoi l'ingénieur continue-t-il de lire le code à l'ère de l'IA (*Product Engineer* & *Mur du Day 2*) ?**  
Parce qu'en production à 3h du matin, l'équipe d'astreinte ne débugue pas un YAML : elle débugue des latences P99, une boucle $O(n^2)$, une fuite PII dans les logs ou un contrôle d'accès BOLA. SpecForge élimine les 70 % de plomberie répétitive pour transformer le développeur en **Product Engineer** capable d'effectuer une revue de code **chirurgicale** sur des couches hexagonales nettes et maîtrisées.

**Comment SpecForge évite-t-il les dérives de nommage et la perte de contexte entre microservices (*Polyrepo*) ?**  
Le **Glossaire d'entreprise**, le **Lexique projet** et le **Dictionnaire technique** unifient chaque concept métier jusqu'aux DTOs **OpenAPI** et événements **AsyncAPI** — éliminant les synonymes toxiques (`client_id` vs `customer_account_id`). Et le catalogue de domaines associé à l'export **OpenSpec (`specs/contracts/`)** donne aux agents IA une source unique de vérité sur les services voisins sans coupler vos dépôts.

---

## [SECTION 9 — CALL TO ACTION FINAL]

**Titre (H2)**  
### Prêt à passer du *Vibe Coding* et de l'IA agentique anarchique à l'ingénierie agentique maîtrisée ?

**Sous-titre**  
Déployez SpecForge sur votre poste en deux minutes, pointez-le vers un dépôt Git et forgez votre premier domaine.

- **[Bouton Primaire]** : `Installer SpecForge (Windows x64)`  
- **[Bouton Secondaire]** : `Demander une démonstration Architecture & DSI`

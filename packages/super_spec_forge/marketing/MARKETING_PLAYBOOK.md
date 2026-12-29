# SpecForge — Dossier Marketing & Sales Playbook

> **Kit Marketing SpecForge** · Document 1/3  
> Voir aussi : [Copywriting Landing Page](./LANDING_PAGE.md) · [Plaquette Exécutive (One-Pager)](./EXECUTIVE_ONE_PAGER.md)

---

## 1. Manifeste & Positionnement Stratégique

### La promesse centrale
**SpecForge est la première forge d'ingénierie logicielle gouvernée par la spécification (*Spec-Driven Agentic Engineering*).**

Elle réconcilie ce que l'industrie logicielle a toujours séparé : l'**expression du besoin métier**, l'**architecture d'entreprise (DDD / C4 / ADR)**, le **design UX**, la **stratégie de test (BDD / TDD)**, le **pilotage économique (PERT / FinOps / TCO)** et la **production agentique de code ou d'interfaces No-Code** — au sein d'un référentiel vivant unique, *Local-First* et nativement versionné sous **Git**.

### Le changement d'ère : du *Vibe Coding* au *Spec-Driven Agentic Engineering*
L'adoption massive des assistants IA de génération de code a révélé une vérité brutale aux Directions IT : **générer du code dix fois plus vite sans cadre métier ni contrat d'architecture ne fait que produire de la dette technique dix fois plus vite.**

- **Hier — La documentation morte** : Des cahiers des charges Word, des pages Confluence obsolètes dès le premier sprint, des tableaux Miro déconnectés des schémas JSON et des maquettes Figma coupées des règles de gestion.
- **Aujourd'hui — Le piège du *Vibe Coding* et de l'IA agentique sans jalon de contrôle** : Des prompts improvisés directement dans l'IDE ou des agents autonomes laissés sans jalons de validation qui contournent le langage métier, multiplient des appels anarchiques de MCP, violent les frontières de domaines, oublient les cas aux limites et rendent chaque évolution N+1 imprévisible.
- **Demain avec SpecForge — L'ingénierie agentique gouvernée** : La spécification redevient la **source de vérité exécutable**. Chaque exigence, chaque règle de gestion, chaque contrat JSON Schema, chaque décision d'architecture (ADR) et chaque scénario Gherkin nourrit automatiquement les agents de conception et verrouille les prompts d'implémentation.

### L'IA augmente les experts — elle ne les remplace pas
> **On ne confie pas les commandes d'un avion de ligne à un passager assisté d'un chatbot. Dans un SI d'entreprise à haut risque, l'architecture ne s'improvise pas.**
>
> L'illusion qu'un profil non expert pourrait, seul face à un prompt générique, concevoir une application critique de bout en bout est l'une des erreurs stratégiques les plus coûteuses du moment. Dès qu'un système touche à la donnée sensible, à la facturation, à la conformité ou aux flux distribués, **les décisions structurantes exigent du discernement humain** :
> - **Choix des Design Patterns d'implémentation** (*Strategy, Adapter, State, Chain of Responsibility, Decorator…*) pour éviter le couplage irréversible ;
> - **Orchestration transactionnelle & Sagas / Compensations** : comment annuler proprement une étape 4 quand l'étape 5 échoue en production, gérer l'idempotence et éviter les états corrompus ;
> - **Messaging asynchrone & contrats distribués** (*AsyncAPI, événements de domaine, Anti-Corruption Layers, résilience, backpressure*) entre microservices et systèmes externes.
>
> **La voie d'excellence n'est ni l'artisanat sans IA, ni l'IA sans experts : c'est l'expert augmenté et outillé par des agents IA spécialisés.** C'est exactement la philosophie de **SpecForge** : remettre le Product Manager, l'Urbaniste, l'Architecte et le Tech Lead aux commandes — chacun guidé dans son domaine par des agents experts cadrés, des garde-fous déterministes et ses propres **ADR MADR actifs** — pour transformer la maîtrise d'hier en puissance d'exécution démultipliée.

### La Chaîne des « 3 Harnais de Gouvernance IA » & le « Product Engineer » face au Mur du Day 2
Dans un écosystème critique (banque, retail, finance à fort trafic), une IA générative ne doit jamais être laissée en roue libre : **SpecForge matérialise 3 harnais successifs** qui transforment un moteur probabiliste en chaîne d'ingénierie déterministe :
1. **Harnais 1 · Spécification Métier (*Executable Spec-First*)** : Glossaire omniprésent, exigences MoSCoW, règles `RG-xxx`, Gherkin déclaratif et export **OpenSpec (`specs/`)** verrouillent le sens métier avant toute ligne de code.
2. **Harnais 2 · Contrats & Design Logiciel (*Contract-First*)** : Modèles DDD, Value Objects, Couche Domain à 8 volets, **22 Design Patterns GoF** imposant l'anatomie des classes, contrats **OpenAPI** & **AsyncAPI** et **ADR MADR actifs** empêchent l'IA d'inventer des structures de données ou de casser la cohérence inter-services.
3. **Harnais 3 · Build & Run** : Prompts Hexagonaux par couche calibrés sur vos stacks (*NestJS Fastify, BFF, Nuxt, Flutter Clean*), matrices TDD unitaires, vérifications `.lean()`, verrouillage optimiste `__v`, erreurs RFC 7807 et matrices de compensation Saga.

Cette architecture opérationnelle accompagne la mutation du développeur vers le rôle de **Product Engineer** :
- **Fin de la plomberie à faible valeur** : libéré des 70 % de code répétitif (DTOs, contrôleurs CRUD, mappers boilerplate), l'ingénieur consacre son énergie au domaine DDD, à la sécurité *Defense-in-Depth* et à la valeur utilisateur.
- **Réponse au Mur du « Day 2 » (pourquoi l'humain doit continuer à lire le code)** : à 3h du matin en production, l'astreinte ne débugue pas un YAML — elle débugue du code réel (boucle $O(n^2)$ saturant l'Event Loop, latence P99, race condition asynchrone, fuite PII dans les logs, contrôle BOLA oublié, responsabilité réglementaire DORA/ACPR). Grâce au découpage modulaire par couche et aux prompts ciblés, SpecForge ne supprime pas la revue de code : **il la rend chirurgicale** et préserve l'expertise interne des équipes.

### Imaginez que… La documentation trop verbeuse — ou trop peu nombreuse —, c'est fini
> **Imaginez un monde où personne ne subit plus ni les cahiers des charges de 120 pages indigestes, ni la documentation trop peu nombreuse qui tient en trois lignes floues et laisse chacun deviner les cas critiques.**
>
> - **Fini les deux extrêmes : la documentation s'adapte à vous, complète sous le capot et sans jamais résumer au rabais** : trop souvent, les projets oscillent entre des pavés illisibles et une quasi-absence de spécifications exploitables. Dans SpecForge, les agents IA co-construisent une documentation **riche, exhaustive et structurée** là où elle manque, tandis que vous choisissez votre niveau de lecture en un clic (`Light` / `Normal` / `Expert` + prisme `Product` / `Architect` / `Dev`). Vous affichez **une vue synthétique et immédiatement lisible** pour décider vite, ou **la précision chirurgicale complète** (contraintes JSON Schema, règles `RG-xxx`, bornes, index, invariants DDD) dès que vous en avez besoin. Ce n'est ni un manque d'information ni un résumé appauvri : c'est la **même vérité complète et exacte**, mise à votre échelle de lecture.
> - **Les séances de chat IA s'adaptent également à qui vous êtes** : **fini les questions IA difficiles à comprendre suivies de réponses hasardeuses** parce que l'assistant était *trop technique* pour un Product Manager ou *trop fonctionnel et vague* pour un Tech Lead. Chaque séance de chat IA ajuste en direct son vocabulaire, son angle d'analyse et la formulation de ses arbitrages à votre rôle et votre niveau — pour des échanges fluides, sans quiproquo, qui produisent des spécifications justes du premier coup.

---

## 2. Pitchs Prêts à l'Emploi

### One-Liner (Signature)
> **SpecForge transforme une idée métier — ou un code legacy existant — en architecture DDD, contrats formels, tests BDD/TDD, chiffrage TCO et prompts agentiques d'Architecture Hexagonale prêts à builder, 100 % gouvernés sous Git.**

### Elevator Pitch — 30 secondes
> « Les équipes tech utilisent l'IA pour coder plus vite, mais perdent le contrôle sur la cohérence métier, l'architecture et la maintenabilité. **SpecForge** est la plateforme Desktop *Local-First* qui structure tout l'amont et pilote l'aval : grâce à plus de 20 agents IA spécialisés par rôle, elle guide Product Managers, Architectes et Développeurs depuis le cadrage, l'Event Storming, l'UX et le chiffrage FinOps jusqu'aux contrats DDD, aux ADR exécutables et aux prompts d'implémentation en Architecture Hexagonale. Résultat : zéro hallucination d'architecture, une traçabilité totale sous Git et des évolutions maîtrisées sprint après sprint. »

### Pitch Exécutif — 2 minutes
> « Aujourd'hui, la fracture majeure d'un projet logiciel ne se situe plus dans la vitesse d'écriture d'une fonction, mais dans la perte de sens entre ceux qui définissent le métier, ceux qui urbanisent le SI et les agents IA ou développeurs qui produisent le code.
>
> **SpecForge** comble cette fracture de bout en bout :
> 1. **En amont (`Spec`)**, quatre wizards IA spécialisés transforment une idée brute en référentiel rigoureux : Lexique métier, Cahier d'exigences MoSCoW, Event Storming, Objets métiers en JSON Schema Draft 2020-12, Example Mapping, Règles de gestion détaillées, Parcours & Écrans UX, Suites BDD/Gherkin & TDD, Audit 360° Go/No-Go et Chiffrage PERT + TCO 1/3/5 ans.
> 2. **Sur l'existant (`Reverse Engineering`)**, SpecForge prépare un audit multi-agents en lecture seule capable de rétro-concevoir tout un dépôt legacy en Bounded Contexts, Context Map DDD, modèle C4 et règles métier sourcées à la ligne de code près.
> 3. **Au cœur du SI (`Design`)**, les objets promus deviennent des contrats versionnés SemVer, enrichis d'une couche Domain DDD à 8 volets, de Value Objects, d'orchestrations CQRS/Sagas, de contrats OpenAPI/AsyncAPI, de mappings ACL et d'ADR au format MADR qui agissent comme **garde-fous actifs** dans toute l'IA.
> 4. **À la réalisation (`Build`, `Test`, `Run`)**, la plateforme génère des prompts agentiques calibrés sur votre stack (NestJS, Flutter, Nuxt…) y compris en **mode Delta `vN → vN+1`**, alimente directement le studio No-Code **SuperDesigner**, et structure les opérations récurrentes du Run.
>
> Le tout fonctionne en **Local-First**, fichier par entité dans votre propre dépôt Git, avec vos propres clés Multi-LLM Cloud ou **LLM locaux / auto-hébergés** (Gemini, Claude, OpenAI, **Strata, llama.cpp, Ollama, LM Studio, vLLM**) et chiffrement AES-256-GCM des secrets. Vous industrialisez enfin l'IA à l'échelle de l'entreprise. »

---

## 3. Problème Marché vs Rupture SpecForge

### La Règle des 30 % & le Risque d'Over-Engineering Agentique
**Le développement pur ne représente que 30 % de la complexité d'un projet logiciel.** Les 70 % restants résident dans la compréhension du métier, l'alignement avec le code de production existant, les cas limites, la sécurité, la gestion des erreurs et les évolutions.

Accélérer uniquement ces 30 % de code avec une IA sans disposer de **spécifications complètes et alignées sur la production** déclenche trois effets pervers immédiats :
1. **Génération de fonctionnalités non voulues** : par nature, un LLM déteste l'ambiguïté et cherche à **« combler le vide »**. À la moindre zone d'ombre dans une demande, l'agent invente des comportements, écrans, champs ou workflows jamais demandés.
2. **Over-engineering agentique** : sans garde-fous d'architecture ni *Non-objectifs* explicites, les agents IA sur-conçoivent spontanément (abstractions prématurées, généricité abusive, multiplication de couches ou dépendances inutiles, règles métier dupliquées).
3. **Coûts IA au minimum doublés** : l'entreprise paie **une première fois** en tokens, temps machine et revue pour produire du code sur-dimensionné et hors périmètre — puis paie **une deuxième fois (voire plus)** en correctifs, débogage et suppression de fonctionnalités parasites pour réaligner l'application sur le besoin réel.

**SpecForge traite les 100 % du problème** : il aligne les specs sur l'existant (*Reverse Engineering*, *Merge 3-voies*, *Dossiers par jalon*), explicite les **Non-objectifs** et borne l'IA par des contrats stricts — pour que chaque token consommé produise du code utile du premier coup.

<details>
<summary><strong>Approfondir : Qu'est-ce que la dette générée par l'IA agentique ? (les 7 visages concrets)</strong></summary>

La **dette générée par l’IA agentique** (*Agentic AI Debt*) est l’accumulation accélérée de code, d’architecture et de dépendances produits à haute vitesse par des agents autonomes, **sans gouvernance métier ni garde-fous d’architecture**, jusqu’à rendre le système opaque, coûteux et risqué à faire évoluer. Contrairement à la dette technique classique (issue de raccourcis humains conscients), elle est **massive, silencieuse et systémique** :

1. **Dette fonctionnelle (« combler le vide »)** : face à une spec incomplète ou désynchronisée de la production, l’agent invente des champs, écrans ou règles **jamais demandés**.
2. **Over-engineering agentique** : sans *Non-objectifs* ni Design Patterns imposés, les agents créent des abstractions prématurées, des couches superflues et une généricité inutile, doublant le coût en tokens et en revue.
3. **Duplication des règles & dérive sémantique (synonymes toxiques)** : faute de glossaire partagé et de registre de contrats unique, les agents introduisent des alias divergents (`client_id` vs `customer_account_id`) et dupliquent la logique métier dans plusieurs modules.
4. **Érosion d’architecture (*Architecture Drift*)** : fuites entre couches (contrôleur ou BFF accédant directement à la BDD), logique métier dans l’infrastructure, couplage entre Bounded Contexts et oubli des compensations dans les Sagas.
5. **Appels anarchiques de MCP & perte de contexte** : sans modèle unifié, les agents multiplient les appels désordonnés aux outils/MCP, saturent leur fenêtre de contexte et prennent des décisions incohérentes avec le reste du SI.
6. **Failles de sécurité silencieuses & dette *Supply Chain*** : absence de contrôle d’accès objet (**BOLA / IDOR**), fuite **PII** dans les logs, manque d’idempotence sur les messages ou introduction de packages non audités (*slopsquatting*).
7. **Dette cognitive & « Mur du Day 2 »** : l’équipe perd la maîtrise mentale de sa base de code ; au premier incident critique en production (latence P99, boucle $O(n^2)$, *race condition*), le **MTTR** explose et les correctifs promptés dans l’urgence aggravent la dette.

SpecForge neutralise ces 7 dérives grâce aux **3 Harnais de Gouvernance IA** (*Spec Métier → Contrats & Design → Build & Run*) et à une revue de code humaine **chirurgicale** (*Product Engineer*).

</details>

<details>
<summary><strong>Approfondir : L’illusion des « Skills à tout faire » (trop de skills, maintenance & non-déterminisme)</strong></summary>

Empiler des dizaines de fichiers « Skills » Markdown dans un dépôt donne l’illusion de maîtriser l’IA, mais recrée rapidement les mêmes impasses :
1. **Trop de Skills = *Skill Confusion*** : plus la bibliothèque de skills enfle, plus le contexte sature, les règles se chevauchent ou se contredisent, et l’attention du LLM se dégrade.
2. **Non-déterminisme d’exécution (s’exécutent… ou pas)** : rien ne garantit qu’un skill sera déclenché au bon moment ni suivi jusqu’au bout — sous contrainte de tokens, l’agent oublie silencieusement des directives ou n’en respecte qu’une fraction.
3. **Dette de maintenance (*Skill Sprawl*)** : maintenir à la main des dizaines de skills à chaque évolution de stack, de contrat ou de règle métier reproduit exactement le problème de la documentation morte désynchronisée du code.
4. **Absence de vérificateur déterministe** : un skill est une suggestion textuelle, pas un validateur JSON Schema, un audit de cohérence inter-couches ou un outil typé.
5. **Charge cognitive & commandes de lancement difficiles à retenir** : plus le catalogue de skills grandit, plus les équipes doivent mémoriser de commandes slash, d’alias et d’arguments pour déclencher la bonne procédure — générant de la friction mentale, des erreurs d’invocation et des oublis.

**La réponse SpecForge** : remplacer les skills fourre-tout par **+20 agents spécialisés par atelier**, **outils internes auditables, exposés par un serveur MCP local** et des **prompts générés dynamiquement** à partir des modèles, ADR *Acceptés*, Design Patterns et stacks techniques à jour.

</details>

<details>
<summary><strong>Approfondir : Pourquoi une IHM dédiée surpasse le tout-CLI, les retours Markdown bruts et la lecture de JSON Schemas complexes</strong></summary>

Piloter la conception uniquement en CLI (ligne de commande) avec des sorties Markdown qui défilent atteint vite ses limites cognitives :
1. **Des flux linéaires difficiles à suivre pour un humain** : dans un terminal, chaque itération repousse l’historique vers le haut ; impossible d’avoir une vue structurée stable sur l’ensemble des features, règles et impacts croisés.
2. **La lecture humaine d’un JSON Schema complexe est pénible et risquée** : relire à la main des schémas Draft 2020-12 imbriqués (`$ref`, tableaux, bornes, `x-enumNames`, `x-mask`, `x-database-index`) en JSON/YAML brut fatigue l’attention et masque les incohérences.
3. **Une IHM dédiée apporte un vrai levier de maîtrise** : **Arbre & Inspecteur** avec validateur Seed en direct, **comparateur Diff 3-voies (`+ / ~ / -`)**, frise **Event Storming**, **Context Map & C4**, **Example Mapping 4 couleurs**, éditeur visuel de règles et aperçu WebView2 avec sommaire/Mermaid.
4. **Le meilleur des deux mondes** : l’équipe conçoit visuellement selon son **Prisme (`Product / Architect / Dev`)**, tout en produisant des fichiers **Git**, **OpenSpec (`specs/`)** et des **prompts agentiques** directement consommables en aval par les agents CLI dans l’IDE.

</details>

<details>
<summary><strong>Approfondir : Pourquoi le développement via IA ne fonctionne-t-il presque jamais du premier coup ? (Argumentaire Front & Back)</strong></summary>

Un assistant IA génère vite 85 à 90 % d’une fonctionnalité crédible, mais échoue très souvent au premier essai réel : il prédit du code à partir d’un contexte partiel, sans voir l’écran rendu ni exécuter le système cible, déclenchant un effet ping-pong coûteux en tokens et en régressions.

**Côté Frontend (UI, UX, États & Rendu)** :
1. **Cécité visuelle (« coder sans voir »)** : layout écrit à l’aveugle (overflows, alignements cassés, responsive fragile, contrastes WCAG non respectés).
2. **Explosion des états d’interface** : le premier jet ne traite que le *happy path* et oublie chargement, états vides, erreurs réseau partielles, double-clic, pagination, filtres combinés et formulaires non enregistrés.
3. **État client & cycle de vie fragiles** : re-renders en boucle, listeners non disposés, *race conditions* API et cache client désynchronisé après mutation.
4. **Dérive Design System & navigation** : styles locaux inventés, widgets dupliqués, focus clavier/accessibilité cassés et guards RBAC oubliés.
5. **Régressions en cascade au fil des retouches** : chaque ajustement prompté en langage naturel risque de casser un autre comportement d’écran.

**Côté Backend (Domaine, Données, Contrats & Production)** :
1. **Cas limites métier oubliés** : arrondis, TVA, fuseaux horaires, droits RBAC par ressource, transitions d’état interdites et règles `RG-xxx` contradictoires.
2. **Désalignement contrats / schémas / BDD** : écarts de nommage, nullabilité, typage, contraintes d’unicité, relations `1:N` et migrations cassantes entre DTO, OpenAPI, AsyncAPI et base.
3. **Concurrence & résilience distribuée ignorées** : absence d’idempotence, de verrouillage optimiste (`__v`), de transactions multi-agrégats, de Sagas/compensations et de timeouts/retries.
4. **Performance sous charge & angles morts sécurité** : requêtes `N+1`, index absents, mémoire non bornée, failles BOLA/IDOR ou fuites PII dans les logs.
5. **Tests complaisants & décalage d’environnement** : mocks trop permissifs validant le propre code biaisé de l’IA et APIs/versions de dépendances obsolètes ou hallucinées.

**La réponse SpecForge** : verrouiller l’amont **Front** (parcours, états, `DESIGN.md`, `TOKENS.json`, guards RBAC ou **SuperDesigner** No-Code) et **Back** (JSON Schema, `RG-xxx`, OpenAPI/AsyncAPI, Sagas, ADR *Acceptés*, BDD/TDD avant le code) pour rapprocher la génération IA du « bon du premier coup ».

</details>

<details>
<summary><strong>Approfondir : Pourquoi l’IA peine face aux décisions d’un SI d’envergure</strong></summary>

1. **Optimisation locale par probabilité vs cohérence globale du SI** : Un LLM génère la réponse statistiquement la plus plausible à partir de sa fenêtre de contexte immédiate. Il optimise ce qui « compile et répond vite » dans un module isolé, au détriment des invariants transverses, de l’urbanisation entre domaines et de la maintenabilité sur 5 à 10 ans.
2. **Cécité au contexte organisationnel, politique et réglementaire** : Découper des Bounded Contexts (loi de Conway), arbitrer entre autonomie des équipes, souveraineté des données, conformité (RGPD, DORA, NIS2) et contraintes contractuelles dépend de réalités humaines et juridiques absentes du code source.
3. **Compromis irréversibles & coûts cachés invisibles au Jour 1** : Choisir entre cohérence forte et eventual consistency (Saga), modèle relationnel strict ou événementiel, cache ou recalcul ne se juge pas sur la syntaxe. Sans visibilité sur la volumétrie réelle ni le coût d’une migration à chaud, l’IA opte tantôt pour un raccourci fragile, tantôt pour un over-engineering coûteux.
4. **Lissage silencieux des ambiguïtés et dilemmes métier** : Face à deux règles de gestion contradictoires, un cas limite financier ou un arbitrage sécurité/ergonomie (RBAC, audit), l’IA « comble le vide » avec un compromis moyen plausible — là où un expert doit trancher nettement ou dire non.
5. **Absence d’imputabilité en production (Day 2)** : Une IA ne porte ni la responsabilité juridique d’une faille, ni l’astreinte à 3h du matin face à une transaction bloquée. Plus le SI est critique, plus chaque décision structurante (ADR, contrat, schéma, règle RG-xxx) doit être posée, comprise et assumée par des humains.

**La réponse SpecForge** : vos experts posent et verrouillent les arbitrages (lexique, règles RG-xxx, contextes DDD, ADR MADR, contrats et Sagas) avant de déléguer l’exécution répétitive aux agents.

</details>

| Douleur actuelle dans les organisations IT | Coût réel de l'inaction | La réponse chirurgicale de SpecForge |
| :--- | :--- | :--- |
| **Silos d'outils** (Word/Confluence + Miro + Figma + Swagger + Jira + IDE IA) | Perte de 30 à 40 % d'information à chaque passage de relais Métier → UX → Archi → Dev → QA. | **Continuité 360°** dans un seul workspace : un objet métier défini en Spec alimente l'UX, les fixtures QA, le contrat DDD, l'OpenAPI et le prompt Build. |
| **Accélérer les 30 % de code sans specs alignées sur la prod** | **Coûts IA doublés & over-engineering agentique** : l'IA « comble le vide » par des fonctionnalités non voulues et sur-conçoit (abstractions inutiles), puis vous repaiez en correctifs et nettoyage. | **Alignement Specs ↔ Production (`OpenSpec`, Merge 3-voies, Reverse Engineering, Non-objectifs)** : l'IA ne devine rien et exécute uniquement le périmètre validé. |
| **« Vibe Coding » & IA agentique sans jalon de contrôle** | Code inconsistant, appels anarchiques de MCP, duplication de modèles, contournement des règles d'architecture et explosions de régressions en Lot 2. | **Prompts Agentiques Hexagonaux, 3 Harnais & ADR Actifs** : l'IA qui code reçoit des JSON Schemas résolus, des matrices TDD et les ADR *Acceptés* comme contraintes impératives. |
| **Incapacité à faire évoluer proprement une spec validée** | Dès le sprint 2, le code diverge de la spec ; personne n'ose regénérer de peur d'écraser le travail technique. | **Merge 3-voies Spec ↔ Design, Snapshots SemVer & Prompts Delta (`vN → vN+1`)** préservant les index, Value Objects et enrichissements techniques. |
| **Patrimoine Legacy opaque (« boîte noire »)** | Règles métier enfouies dans le code, refontes risquées et dépendance critique à quelques sachants historiques. | **Reverse Engineering métier multi-agents** : extraction sourcée (fichier, symbole, lignes) des Bounded Contexts, règles `Quand/Si/Alors` et flux Event Storming. |
| **Chiffrages empiriques déconnectés du périmètre** | Dérives budgétaires Build et angles morts sur les coûts Cloud / API LLM / MCO du Run. | **Wizard FinOps intégré** : WBS PERT 3 points lié au périmètre réel, mesure du gain d'accélération IA, OPEX Cloud/LLM et TCO sur 1, 3 et 5 ans. |
| **Crainte de fuite de propriété intellectuelle & vendor lock-in SaaS** | Blocage RSSI / Conformité sur les plateformes SaaS propriétaires enfermant les données dans un cloud tiers. | **Souveraineté Local-First, Git-Native & LLM Locaux** : fichiers JSON/Markdown granulaires dans votre Git, secrets AES-256-GCM dans le coffre OS, choix libre Gemini / Claude / OpenAI ou **LLM locaux 100 % hors-ligne (Strata, llama.cpp, Ollama, LM Studio, vLLM)**. |

### Pourquoi Jira, Confluence, Word, Miro & Excel deviennent lourds et obsolètes

Les suites ALM et bureautiques historiques ont été conçues pour **administrer du travail humain lent et cloisonné**, pas pour alimenter de l'ingénierie agentique gouvernée. À l'ère où les agents IA peuvent concevoir, vérifier et coder en continu, ce millefeuille d'outils devient un frein structurel :

| Outil historique | Pourquoi il devient lourd & obsolète | Comment SpecForge le rend caduc |
| :--- | :--- | :--- |
| **Confluence, Word, SharePoint & Wikis** | **Documentation morte** : rédigée en prose libre sans validation de schéma, jamais synchronisée avec Git. Dès le Sprint 1, les pages deviennent obsolètes et trompent autant les humains que les LLM. | Référentiel typé (`JSON Schema`, `RG-xxx`, `MADR`, `Gherkin`) versionné dans **Git** au même titre que le code. La doc Markdown/HTML5 devient un export généré toujours à jour. |
| **Jira & outils de ticketing génériques** | **Bureaucratie et fragmentation** : le sens métier est pulvérisé en milliers de micro-tickets plats, statuts et champs custom. Une IA qui lit un ticket isolé n'a ni le Bounded Context, ni les invariants DDD, ni les impacts transverses. | Pilotage par **artefacts métier & architecture** (*Initiatives → Features → Objets → Règles → Parcours UX → Suites QA → Items Design & Build* avec suivi *Conception / Validation / Code / Livraison* et jalons SemVer). |
| **Excel (WBS, TJM, matrices de traçabilité)** | **Modèles fragiles et aveugles** : classeurs dupliqués par e-mail, formules cassées au moindre changement de lot, incapables de suivre l'impact d'une règle ajoutée ou de simuler l'accélération IA et le Run Cloud/LLM. | Chiffrage **PERT 3 points**, grille TJM, simulateur *what-if* et **TCO 1/3/5 ans** câblés nativement sur le périmètre réel avec audit FinOps déterministe. |
| **Miro, Lucidchart & schémas isolés** | **Dessins non exploitables** : un Event Storming ou un C4 figé sur un tableau blanc oblige à tout ressaisir à la main dans les APIs, les tests et le code. | Event Storming, **Capability Map**, **Context Map DDD** et **Modèle C4** deviennent des modèles vivants et audités qui pilotent directement les agents Design et Build. |
| **Millefeuille SaaS multi-licences** | **Coût & taxe cognitive** : 5 à 7 abonnements cloud fermés, copier-coller permanents entre outils, perte de contexte et verrouillage propriétaire hors du SI. | Un seul poste **Local-First & Git-Native** sans cloud captif, avec des standards ouverts réversibles à 100 %. |

---

## 4. Les 6 Piliers Technologiques & Méthodologiques

### Pilier 1 — Une Chaîne 360° Sans Couture : de l'Étincelle Métier jusqu'au Run
SpecForge couvre l'intégralité du cycle de vie logiciel grâce à **4 Wizards IA spécialisés en cascade** prolongés par des ateliers d'architecture, de build et d'exploitation :
- **Wizard 1 · Besoin métier (spécification, 9 étapes modulaires)** : *Cadrage & Acteurs*, *Lexique métier (Ubiquitous Language)*, *Cahier d'exigence (MoSCoW & ENF)*, *Event Storming* (avec vue frise plein écran), *Recherche d'impact SI*, *Objets métiers* (JSON Schema Draft 2020-12, cycles de vie, relations), *Example Mapping BDD* (atelier 4 couleurs), *Règles de gestion `RG-xxx`* (`Quand / Si / Alors`, éditeur Markdown/Mermaid dédié + ingestion de pièces jointes Excel `.xlsx`, Word `.docx`, PDF, CSV et images) et *Revue & Cohérence*.
- **Wizard 2 · Parcours et écrans (UX, 6 étapes)** : Parcours utilisateurs bout-en-bout (`JRN-xxx`), architecture & navigation avec matrice d'accès, cadre applicatif partagé, Écrans structurés en 5 zones (`SCR-xxx`) avec les 4 états UX (`loading`, `empty`, `error`, `data`), documents & éditions A4, et audit croisé Métier ↔ UX.
- **Wizard 3 · Scénarios de test (BDD / Gherkin & TDD, 4 étapes)** : Génération 1-clic de jeux de données déterministes aux bornes (`FIX-xxx`), scénarios Gherkin `.feature` bilingues FR/EN tagués (`@exf`, `@rg`, `@jrn`, `@scr`), suites TDD unitaires *Red → Green → Refactor* (`Arrange / Act / Assert`) audit de couverture 360° et import des résultats de tests (rapport JUnit XML).
- **Wizard 4 · Estimation des coûts (FinOps, 4 étapes)** : Grille TJM d'entreprise & facteurs d'accélération IA, découpage WBS PERT 3 points par lot MoSCoW, coûts récurrents Run (Cloud, BDD, jetons LLM, SaaS, TMA/MCO) et synthèse exécutive TCO 1/3/5 ans avec provisions pour risques.
- **Ateliers collaboratifs & validation humaine** : *Party Mode* (table ronde de personas IA avec synthèse) et *Élicitation avancée* (challenge par lentilles critiques) dans presque tous les ateliers, modération des éléments ajoutés par l'IA ou par un import, et page *Reste à faire* réunissant les décisions en attente.
- **Prolongement Run & Opérations** : Gestion des tâches récurrentes d'exploitation et modélisation de résolution d'incidents par **diagrammes d'Ishikawa IT** assistés par IA.
- **Executable Spec-First (`OpenSpec` `specs/`) & Documentation par Jalon avec Résumé par Prisme** :
  - **Export OpenSpec (`OpenSpecSddExporter`)** : exporte directement une arborescence `specs/` prête pour le dépôt de code (`specs/domains/*/spec.md` + `schemas.yaml`, `specs/use-cases/*/spec.md`, `specs/contracts/{rest,events,asyncapi}/`, `specs/infrastructure/`, `specs/architecture/{context,containers,components,adr}/`).
  - **Documentation du projet par FEAT & Jalon (`ProjectDocumentationBuilder` + `TechnicalDossierExporter`)** : consolide dans une vue unifiée les specs de chaque Feature (`Spec`, `UX`, `BDD/TDD`, `Coûts`) et les **dossiers techniques figés par jalon d'itération vs état courant**, avec génération de **résumés IA à la carte par Prisme** (`Product`, `Architect`, `Dev`, *Synthèse exécutive / Décisions & Risques / Plan d'action / Slides*).

### Pilier 2 — Spec-Driven AI : +20 Agents Métier, Outils Internes, Serveur MCP & Génération Agentique Hexagonale
Contrairement aux chatbots généralistes ou aux IDE qui n'ont aucune vue structurée du métier, SpecForge orchestre une **équipe de +20 agents IA ultra-spécialisés** (*Product Strategist*, *Ubiquitous Language Expert*, *Event Storming Facilitator*, *Domain Modeler*, *Rule Architect*, *Context Mapper / Business Architect*, *ADR Architect*, *DDD/CQRS Orchestrator*, *Project Auditor*, *Portfolio Architect*, *FinOps Strategist*, *SRE Run Architect*…) — désormais tous équipés, y compris sans projet Spec ouvert pour les ateliers workspace — d'un **registre interne d'outils métier (architecture *function calling* / type MCP interne, `SpecForgeToolRegistry`)** :
- **4 familles d'outils / MCP internes natifs** :
  1. **Introspection SI, Design fin, Run & multi-projets** : Business Capabilities L1/L2, Context Map DDD, Bounded Contexts et Modèle C4 (`list_business_capabilities`, `get_context_map_overview`, `inspect_bounded_context`, `get_c4_architecture`), Design détaillé (`list_design_domain_models`, `list_value_objects`, `inspect_domain_layer`, `list_design_use_cases`, `list_design_endpoints`, `list_design_outbound_mappings`, `get_frontend_design_overview`, `list_tech_stacks_and_environments`), gouvernance ADR transverse (`inspect_adr`), Exploitation Run (`list_run_tasks`, `inspect_run_task`) et recherche multi-projets (`search_across_projects`, `list_sibling_features_business_objects`).
  2. **Audits & validateurs déterministes** (`run_coherence_audit`, `run_ux_coherence_audit`, `run_qa_coherence_audit`, `run_cost_coherence_audit`, `run_context_map_coherence_audit`, `run_frontend_navigation_audit`, `validate_yaml_light_schema`) : la vérification des invariants, couplages/cycles d'architecture, sécurité de navigation, seuils et traçabilité est exécutée par les moteurs déterministes, jamais approximée par le LLM.
  3. **Synchronisation, simulateurs & amorçage non destructif** (`sync_context_map_from_catalog` avec aperçu `dryRun`, `simulate_cost_scenario` *what-if*, `seed_cost_from_project`, `extract_array_to_business_object`) : les agents synchronisent la cartographie SI, testent des scénarios FinOps ou refactorisent des structures en s'appuyant sur les moteurs exacts du produit.
  4. **Co-pilotage interactif de l'interface** (`focus_stage_or_object`, `filter_business_objects`, `focus_ux_item`, `focus_qa_item`, `focus_cost_item`, `focus_adr`, `focus_context_map_item`, `apply_project_search_filters`, `open_workspace_project`) : l'agent ne reste pas confiné dans un chat passif — il bascule d'étape, focalise un Bounded Context, un ADR ou un attribut exact et filtre l'interface sous vos yeux.
- **Pourquoi ces outils / MCP internes changent tout** :
  - *Zéro hallucination sur l'existant* : chaque réponse s'appuie sur des lectures factuelles et des traces d'outils visibles et auditables, plutôt que sur des suppositions.
  - *Calculs et règles fiables à 100 %* : les audits de cohérence, schémas JSON/YAML et calculs PERT/TCO restent strictement déterministes.
  - *Sobriété et précision du contexte* : l'agent charge paresseusement uniquement l'objet, l'ADR ou la feature pertinente sans noyer la fenêtre de contexte.
  - *Zéro écriture libre destructrice* : les agents posent des questions de clarification structurées, respectent le Glossaire d'entreprise et le Dictionnaire technique, et appliquent uniquement des patchs typés et validés.
- **Usine à Prompts Agentiques (`BuildHexaPromptGenerator`)** : sélectionnez vos Value Objects, Modèles, Use Cases, Sagas ou Composants UI et générez des prompts d'ingénierie prêts à exécuter, dotés d'en-têtes YAML normalisés, des JSON Schemas résolus et des matrices de tests unitaires sur les **couches configurables** de votre stack — 9 en backend hexagonal (*Domain*, *UseCase/Saga*, *Outbound*, *Inbound*, *Persistance*, *Boilerplate*, *Dev Tools*, *Check Integration*, *Playground*).
- **Profils de Stacks Techniques sur mesure** : presets prêts à l'emploi (*TypeScript / NestJS*, *Flutter Clean Architecture / Riverpod*, *TypeScript / Nuxt*) et éditeur complet pour standardiser les conventions de votre propre Software Factory.

### Pilier 3 — Excellence d'Architecture : DDD, Context Map, Gouvernance des Nommages/Contrats & ADR Exécutables
SpecForge élève nativement chaque projet aux standards d'architecture les plus exigeants :
- **Urbanisation multi-échelles & Visibilité Polyrepo (Registre Unique de Contrats)** : Capability Map L1/L2 → Bounded Contexts (classification *Core / Supporting / Generic*, Owner Team) → Context Map DDD visuelle → Cartographie des Applicatifs & Environnements → Modèle C4 (*System Context* & *Container*). Dans une architecture microservices multi-dépôts (*polyrepo*), où un agent IA isolé dans un dépôt ne voit pas les services voisins, le catalogue de domaines et l'export `specs/contracts/` fournissent la **Single Source of Truth** des APIs et événements voisins sans exposer ni dupliquer leur implémentation.
- **Gouvernance stricte des Nommages, des Notions, des Contrats d'API et de Messages** : les synonymes toxiques (`user` vs `customer` vs `client_id` vs `customer_account_id`) détruisent l'interopérabilité des APIs REST et des bus de messages asynchrones. SpecForge verrouille la continuité sémantique de bout en bout : **Glossaire d'entreprise** (termes canoniques + synonymes rejetés) et **Lexique projet** → **Dictionnaire technique & Modèle** (`Id`, `Ref`, `Code`, conventions de nommage) → Objets métiers & Value Objects DDD → **Contrats d'API REST (OpenAPI)** et **Messages / Événements d'intégration (AsyncAPI / schémas d'événements)** → **Mappings ACL sortants** — chaque couche injectant ce vocabulaire canonique dans tous les agents IA et prompts Build.
- **Modélisation tactique profonde** : Éditeur hybride **SuperCode DSL / Arbre visuel / JSON Schema Draft 2020-12 / YAML Light** avec bac à sable de validation Seed en direct et documentation HTML5 auto-générée.
- **Couche Domain à 8 onglets dédiés** : *RG*, *Invariants*, *State Changing*, *Query*, *Policy Services*, *Factory*, *Domain Events* et *Persistence Policy* (frontières transactionnelles, concurrence, ports sortants).
- **Orchestration, Design Patterns & Intégration** : Use Cases CQRS et Sagas (avec matrices de rollback à 8 colonnes, diagrammes Mermaid et **sélection explicite parmi les 22 Design Patterns GoF / Refactoring Guru** — *Créationnels, Structurels, Comportementaux* — assortis de leur justification d'implémentation), Points d'entrée entrants avec exports **OpenAPI & AsyncAPI**, et Mapping sortant *Dual-Tree* / Anti-Corruption Layer (ACL) testable dans un **bac à sable JavaScript pur**.
- **ADR au format MADR à effet actif** : chaque décision d'architecture qualifie ses impacts applicatifs, qualité et FinOps. Surtout, tout ADR au statut **Accepté** est **automatiquement injecté comme règle impérative** dans les agents IA de Design et dans les prompts Build. Les décisions d'architecture ne dorment plus dans un wiki : elles gouvernent le code généré.

### Qualité de Code IA & Choix Gouverné des Design Patterns d'Implémentation
Le plafond de verre d'un assistant de code IA ne vient pas de sa maîtrise syntaxique d'un langage — il vient de **l'ambiguïté de ce qu'on lui demande de construire** :
- **Pourquoi une IA produit un code de qualité « Senior » avec SpecForge** :
  1. **Zéro zone grise fonctionnelle** : alimenté par des **JSON Schemas Draft 2020-12** complets (bornes, expressions régulières, `x-enumNames`, `x-mask`, `x-database-index`), des **Value Objects immuables**, une **Couche Domain à 8 volets** et des règles `RG-xxx` exactes, l'agent de code n'a rien à inventer ni à supposer sur les validations ou la persistance.
  2. **Séparation stricte en Architecture Hexagonale (9 couches)** : impossible pour l'IA de mélanger contrôleurs HTTP, logique métier et requêtes SQL — les prompts isolent *Domain*, *UseCase/Saga*, *Inbound*, *Outbound ACL*, *Persistance*, *Boilerplate*, *Dev Tools*, *Check Integration* et *Playground* selon votre **Stack Technique**.
  3. **Testabilité native *Shift-Left*** : chaque prompt d'implémentation est jumelé à son prompt de **test unitaire** embarquant la matrice TDD issue des cas valides/invalides et des bornes JSON Schema, complétée par les scénarios Gherkin `.feature`.
  4. **Maintenabilité dans le temps (`vN → vN+1`)** : les **Prompts Delta** indiquent à l'IA les migrations exactes et les tests à adapter sans réécrire ni casser l'existant.
- **Choix explicite des 22 Design Patterns GoF (*Refactoring Guru*)** :
  - Sans cadrage, une IA change de style à chaque prompt (*if/else* monolithiques, couplage fort, classes fourre-tout).
  - Dans SpecForge, vos architectes et tech leads sélectionnent explicitement sur chaque **Use Case CQRS** et chaque **Saga** les patterns adaptés parmi les **22 Design Patterns GoF** (*Factory Method, Abstract Factory, Builder, Adapter, Decorator, Facade, Proxy, Chain of Responsibility, Command, Mediator, Memento, Observer, State, Strategy, Template Method, Visitor…*) avec leur **justification d'usage (`rationale`)**.
  - Chaque prompt Build injecte ces patterns et leur rôle attendu (`### Design Patterns de Développement`), garantissant un code idiomatique, découplé, homogène d'une squad à l'autre et immédiatement lisible en revue de code.

### Pilier 4 — Maîtrise du Legacy (Reverse Engineering) & Vie du Produit en Itérations N+1
Un logiciel réel vit sur des années et s'intègre dans un existant. SpecForge est bâti pour le **Brownfield** autant que pour le **Greenfield** :
- **Reverse Engineering Métier Multi-Agents** : préparez un mandat d'audit chirurgical en lecture seule (chemins inclus/exclus, contexte métier) qui orchestre un agent coordinateur et des sous-agents par Bounded Context sur votre dépôt source. Vous obtenez une radiographie complète et **prouvée par fichier, symbole et numéro de ligne** (personas, initiatives, Capability Map, Context Map DDD, C4, règles macro/micro `Quand/Si/Alors`, parcours Event Storming légers et JSON structurés par contexte), en distinguant strictement faits observés et déductions inférées.
- **Partage inter-features & Synchronisation 3-voies** : chaque lot (`FEAT-01 MVP`, `FEAT-02 Lot 2`) travaille en isolation sécurisée sans jamais corrompre une spec validée, avec comparateur visuel Diff 1-clic (`+ / ~ / -`) et alertes d'impacts croisés sur les règles, l'UX et la QA.
- **Merge 3-voies Spec → Design & Jalons SemVer** : lors d'une itération N+1, la re-promotion fusionne les nouveautés métier tout en préservant les Value Objects, index BDD (`x-database-index`), masques et attributs techniques du Design. Figez des jalons de domaine, visualisez la propagation transitive d'impact, appliquez le **Bump SemVer suggéré** (`Patch`, `Mineur`, `Majeur / Breaking`) et générez des **Prompts IA Delta (`vN → vN+1`)** incluant consignes de migration et adaptation non régressive des tests.

### Pilier 5 — Gouvernance Exécutive, FinOps & Souveraineté Local-First
- **Audit Projet 360° & Verdict Go / No-Go** : avant de lancer les développements, `ProjectAuditAnalyzer` calcule un **score de maturité sur 100**, croise la cohérence Spec / Glossaire d'entreprise / Dictionnaire technique / Domaines Design, et trace la décision formelle *Go / Go sous réserve / No-Go*.
- **Architecture Local-First & Git-Native** : aucune base de données opaque. Tout le workspace est stocké en fichiers JSON/Markdown unitaires par entité (`terms/<slug>.json`, `records/ADR-xxxx.json`, `business_objects/<slug>.json`…), garantissant des **diffs Git lisibles ligne à ligne**, des revues de Pull Requests sur les spécifications et un espace Git directement intégré dans l'application.
- **Sécurité & Multi-LLM (Cloud & LLM Locaux)** : variables d'environnement typées, secrets chiffrés localement en **AES-256-GCM** (clé protégée dans le coffre sécurisé de l'OS, jamais committée), journal d'audit *append-only*, et liberté totale du moteur IA : fournisseurs Cloud (**Google Gemini**, **Anthropic Claude API & Claude CLI**, **OpenAI**) **ou serveurs LLM locaux / auto-hébergés** compatibles OpenAI avec pré-réglages natifs (**Strata**, **llama.cpp**, **Ollama**, **LM Studio**, **vLLM**…) pour un fonctionnement **100 % souverain et hors-ligne (*air-gapped*)**.

#### Pourquoi éviter les plateformes SaaS sous juridiction américaine
- **Extraterritorialité juridique (US CLOUD Act / FISA) & conformité** : Même avec une région annoncée en Europe, les fournisseurs soumis au droit américain restent assujettis au CLOUD Act — exposant vos dossiers sensibles face aux exigences RGPD, NIS2, DORA ou défense/finance.
- **Exposition du cœur de propriété intellectuelle métier** : Vos règles de gestion RG-xxx, algorithmes tarifaires, cartographies SI et maquettes haute fidélité valent bien plus que le code seul : les stocker sur des workspaces tiers multiplie les risques de fuite, d’indexation ou d’évolution unilatérale des CGU.
- **Verrouillage éditeur (Vendor Lock-in) & dépendance géopolitique** : Des artefacts enfermés dans des espaces cloud propriétaires (Claude Design, projets OpenAI, outils SaaS GAFAM) sont impossibles à versionner proprement sous Git et exposés aux hausses tarifaires, pannes ou coupures d’accès.
- **Shadow AI & perte d’auditabilité DSI** : Lorsque spécifications et maquettes sont dispersées dans des comptes SaaS individuels (Anthropic, OpenAI, GAFAM), la DSI perd la traçabilité par jalon, le contrôle des accès et la conservation probante.

### Pilier 6 — Collaboration par Prisme Adaptatif & Pont No-Code SuperDesigner / Figma
- **Un référentiel unique, une interface qui s'adapte à chaque interlocuteur (`SpecForgePrism`)** : d'un clic dans la barre supérieure, l'interface ajuste dynamiquement ses vues selon :
  1. Le **Rôle** : `Product`, `Architect` ou `Dev` ;
  2. Le **Niveau métier** : `Intermédiaire` (guidé, pédagogique) ou `Expert` ;
  3. La **Densité d'information** : `Light` (synthèse exécutive), `Normal` ou `Expert` (identifiants techniques, DSL, contraintes JSON Schema, diagnostics) ;
  4. Le **Mode d'interaction** : `Lecteur` (consultation sécurisée sans risque de modification) ou `Éditeur`, avec bascule instantanée des panneaux Chat IA et personnalisation granulaire par page.
- **Questions IA adaptées au profil et au prisme (fini les questions cryptiques et réponses hasardeuses)** : les agents IA n'appliquent pas un questionnaire générique — ils ajustent dynamiquement la formulation de leurs questions (`askUser`), leur vocabulaire et leur profondeur technique selon le **profil / prisme actif** et le niveau de maîtrise (`Débutant`, `Intermédiaire`, `Expert`). Fini le dialogue biaisé où l'assistant pose une question *trop technique* à un métier (qui répond au hasard) ou *trop fonctionnelle* à un développeur (qui manque les contraintes critiques) : un Product Manager reçoit des arbitrages formulés en langage métier, un Architecte des arbitrages d'urbanisation (frontières DDD, couplages, ADR, TCO), et un Tech Lead/Dev des questions pointues sur les contrats, invariants, cas limites et résilience.
- **Documentation complète et exacte à géométrie variable (précise ou synthétique, sans jamais être lacunaire ni résumée)** : fini le choix impossible entre une documentation *trop verbeuse* et une documentation *trop peu nombreuse*. Les agents enrichissent chaque contrat jusqu'au niveau requis, puis la densité `Light / Normal / Expert` et la visibilité granulaire par page adaptent l'affichage sans jamais dégrader ni résumer artificiellement la donnée — vous passez de la vue exécutive épurée à la précision technique intégrale sur le même référentiel.
- **Du Design Frontend au Live Preview No-Code** : définissez vos tokens Design System (cibles d'accessibilité WCAG `AA`/`AAA`), vos composants Atomic Design, vos routes/guards RBAC anti-open-redirect, liez vos nœuds **Figma** avec analyse visuelle IA des maquettes, et générez en 1 clic un dossier d'application fonctionnel pré-lié aux JSON Schemas et Repositories directement prévisualisable et éditable dans **SuperDesigner**.

---

## 5. Argumentaires Ciblés par Persona

### A. Pour les DSI, CTO & VP Engineering
- **Accroche** : *« Industrialisez les gains de productivité de l'IA sans sacrifier l'urbanisation de votre SI ni votre souveraineté. »*
- **Ce qui les convainc** :
  1. **Maîtrise du risque & Gouvernance Go/No-Go** : score de maturité `/100` et audit 360° avant engagement des budgets Build.
  2. **Pilotage économique réaliste** : chiffrage PERT 3 points relié aux livrables réels, visibilité immédiate sur le TCO 1/3/5 ans (incluant coûts Cloud et consommation API/LLM) et quantification transparente de l'accélération IA.
  3. **Capitalisation patrimoniale** : Glossaire d'entreprise transversal, Dictionnaire de modélisation, registre ADR actif et capacité de *Reverse Engineering* sur les actifs legacy.
  4. **Conformité, Souveraineté & Zéro Lock-in** : application Desktop *Local-First*, données 100 % dans vos dépôts Git internes, secrets chiffrés AES-256-GCM par poste, et réversibilité Multi-LLM Cloud (**Gemini, Claude, OpenAI**) ou **LLM locaux On-Premise (Strata, llama.cpp, Ollama, LM Studio, vLLM)** sans aucune donnée sortante.

### B. Pour les Product Managers, Business Analysts & UX Designers
- **Accroche** : *« Passez d'une idée brute ou d'un atelier métier à des spécifications vivantes, testables et immédiatement comprises par la Tech. »*
- **Ce qui les convainc** :
  1. **Co-conception guidée** : un copilote dédié à chaque atelier (Personas, Lexique, MoSCoW, Event Storming plein écran, Example Mapping 4 couleurs) plus une aide pédagogique contextuelle intégrée à chaque étape.
  2. **Valorisation immédiate de l'existant documentaire** : glissez vos fichiers Word `.docx`, grilles tarifaires Excel `.xlsx`, PDF ou captures d'écran directement dans une règle de gestion pour que l'IA formalise les cas nominaux et limites en Markdown/Mermaid.
  3. **Ergonomie sans surcharge technique & IA parlant votre langue** : le prisme **Product · Light / Normal** masque la complexité JSON Schema ou DSL tout en alimentant le même modèle que les architectes, **et les agents IA adaptent automatiquement leurs questions à votre profil métier sans jargon technique**, tandis que le pont **SuperDesigner** fait vivre concrètement les écrans.

### C. Pour les Architectes Logiciels, Tech Leads & Développeurs (*Product Engineers*)
- **Accroche** : *« Passez de 70 % de plomberie répétitive à une ingénierie chirurgicale : forgez les contrats, les nommages et les harnais qui pilotent vos agents. »*
- **Ce qui les convainc** :
  1. **Vrai DDD, Architecture Hexagonale & Registre Polyrepo** : Bounded Contexts, Context Map, C4, Value Objects + Shared Kernel, Couche Domain 8 onglets, Sagas/CQRS, exports **OpenAPI / AsyncAPI / OpenSpec (`specs/`)** et mappings ACL avec sandbox JS — donnant aux agents IA une visibilité complète sur les contrats voisins sans coupler les dépôts.
  2. **Gouvernance des nommages & zéro dérive sémantique** : Glossaire d'entreprise, Lexique projet et Dictionnaire technique unifient les termes exacts des entités, DTOs REST et messages/événements asynchrones jusque dans les prompts Build.
  3. **Qualité de code IA maîtrisée & 22 Design Patterns GoF explicites** : associez directement *Strategy, Chain of Responsibility, Adapter, Decorator, State, Memento, Factory…* et leur justification sur chaque Use Case et Saga — l'IA implémente vos choix d'ingénierie dans les 9 couches Hexagonales au lieu d'improviser du code jetable, et vos revues de code restent centrées sur les invariants, la performance sous charge (P99, `.lean()`, `__v`) et la sécurité (BOLA, PII).
  4. **ADR qui s'exécutent vraiment** : écrire un MADR *Accepté* garantit qu'il sera respecté par tous les prompts d'implémentation générés sur la stack choisie.
  5. **Workflow développeur natif** : éditeur DSL temps réel (`super_schema_dsl`), JSON Schema Draft 2020-12 strict, Git fichier-par-entité pour des Pull Requests propres, SemVer assisté par graphe d'impact, **Dossiers Techniques par Jalon** et **Prompts Delta `vN → vN+1`** qui respectent le code déjà en production.

---

## 6. Matrice de Différenciation Concurrentielle

| Capacité clé | Suites Doc / Wiki (Confluence, Notion, Word) | Assistants Code IA seuls (Cursor, Copilot, Claude Code) | Plateformes Low-Code SaaS fermées | **SpecForge** |
| :--- | :---: | :---: | :---: | :---: |
| **Wizards IA métier structurés** (Lexique, Event Storming, Example Mapping, RG) | ❌ Texte libre statique | ❌ Centré fichier de code | ⚠️ Limité aux formulaires | ✅ **9 étapes guidées & outillées** |
| **Outils / MCP internes pour les agents IA** (introspection SI, Business Capabilities/C4, audits déterministes, synchro, pilotage UI) | ❌ Aucun | ⚠️ Outils fichiers/terminal uniquement | ❌ Boîte noire | ✅ **Outils métier auditables + serveur MCP local** |
| **Prisme adaptatif & questions IA calibrées par profil** (`Product` / `Architect` / `Dev` × niveau) | ❌ Vue unique statique | ❌ Prompt générique technique | ❌ Figé | ✅ **IHM + questions IA adaptées au profil** |
| **Continuité Métier → UX → BDD/Gherkin → TDD → FinOps TCO** | ❌ Outils dispersés | ❌ Hors périmètre | ❌ Partiel, sans TDD/FinOps | ✅ **4 Wizards unifiés & audités** |
| **Urbanisation DDD, Context Map, C4 & Couche Domain Hexagonale** | ⚠️ Schémas manuels figés | ❌ Aucune vue SI globale | ❌ Modèle propriétaire rigide | ✅ **Natif + OpenAPI/AsyncAPI + OpenSpec (`specs/`)** |
| **Gouvernance des nommages, notions, APIs & messages (Glossaire → Contrats)** | ⚠️ Glossaire passif | ❌ Synonymes toxiques fréquents | ⚠️ Isolé par app | ✅ **Glossaire + Dictionnaire injectés dans toute l'IA** |
| **Visibilité multi-dépôts (Polyrepo) & Documentation par Jalon** | ❌ Silos documentaires | ❌ Angle mort hors du repo ouvert | ❌ Hors périmètre | ✅ **Registre Contrats + Dossier Technique par Jalon** |
| **ADR actifs injectés comme garde-fous IA dans le Build** | ❌ Texte passif oublié | ⚠️ Fichiers rules manuels | ❌ Absent | ✅ **Injection automatique MADR Acceptés** |
| **Qualité de code IA & Design Patterns GoF d'implémentation** | ❌ Hors périmètre | ⚠️ Style imprévisible / sans patterns | ❌ Code opaque | ✅ **9 couches Hexa + 22 patterns GoF + matrices TDD** |
| **Gestion d'itérations N+1 (Merge 3-voies, SemVer & Prompts Delta)** | ❌ Copier-coller manuel | ❌ Réécriture risquée | ⚠️ Opaque | ✅ **Merge 3-voies + Prompts Delta `vN→vN+1`** |
| **Reverse Engineering multi-agents sourcé du Legacy** | ❌ Impossible | ⚠️ Ad-hoc non structuré | ❌ Impossible | ✅ **Contrat JSON sourcé par fichier/ligne** |
| **Pont hybride Code Pro (Stacks custom) + No-Code UI (`SuperDesigner`)** | ❌ Aucun | ✅ Code uniquement | ⚠️ No-Code captif uniquement | ✅ **Les deux, sur les mêmes schémas** |
| **Souveraineté Local-First, Git fichier-par-entité & Multi-LLM (Cloud + Local)** | ❌ Cloud SaaS captif | ✅ Local / Multi-LLM | ❌ Enfermement total | ✅ **100 % Git, AES-256-GCM, Gemini/Claude/OpenAI + LLM locaux (Strata, Ollama, llama.cpp, LM Studio)** |

---

## 7. Battlecard Commerciale — Traitement des Objections

### Objection 1 : *« Nos développeurs utilisent déjà Claude Code / GitHub Copilot / Cursor. Pourquoi ajouter SpecForge ? »*
> **Réponse** : SpecForge ne remplace pas votre agent de code dans l'IDE : **il le rend dix fois plus fiable**. Un agent de code excelle quand il reçoit un contrat non ambigu. Sans SpecForge, chaque développeur improvise ses prompts avec une vision partielle du métier. Avec SpecForge, vous alimentez Claude Code, Copilot ou Cursor avec des **prompts agentiques hexagonaux standardisés**, contenant les JSON Schemas Draft 2020-12 résolus, les matrices de tests unitaires issues des règles `RG-xxx`, vos ADR *Acceptés* et même le changelog Delta `vN → vN+1`.

### Objection 2 : *« Rédiger des spécifications complètes ralentit l'agilité et le Time-to-Market. »*
> **Réponse** : C'était vrai quand spécifier signifiait rédiger 120 pages Word à la main qui finissaient à la poubelle. Dans SpecForge, la spécification est **co-générée en quelques heures avec des agents IA spécialisés** à partir d'une simple idée ou de vos documents Excel/Word existants — et chaque minute investie produit directement vos fixtures de test, vos scénarios Gherkin, vos contrats OpenAPI, votre maquette fonctionnelle SuperDesigner, votre chiffrage WBS et vos prompts de développement. Vous ne documentez plus *à côté* du build : **vous compilez le métier vers le build**.

### Objection 3 : *« Nous ne partons presque jamais d'une feuille blanche, nous avons surtout un énorme existant legacy. »*
> **Réponse** : C'est précisément l'un des atouts majeurs de SpecForge. Son module de **Reverse Engineering métier** prépare un audit multi-agents en lecture seule sur votre dépôt complet : il reconstitue vos Bounded Contexts, votre Context Map DDD, votre modèle C4, vos objets métiers et vos règles `Quand / Si / Alors` avec **preuves exactes dans le code source** (fichier, symbole, lignes), sans jamais confondre fait observé et hypothèse. Ensuite, ses moteurs de **synchronisation et de merge 3-voies** permettent de piloter chaque évolution Lot 2 / Lot 3 en mode Delta.

### Objection 4 : *« Nos équipes Produit/Métier vont être intimidées par un outil qui parle de DDD, JSON Schema et Architecture Hexagonale. »*
> **Réponse** : C'est pour cela que SpecForge intègre le **Prisme adaptatif (`SpecForgePrism`)** et le calibrage du questionnement IA par profil. Un Product Manager bascule en un clic sur `Product · Intermédiaire · Light` (ou `Lecteur` pour un sponsor métier) : toute la mécanique technique (DSL, JSON Schema, contraintes BDD) s'efface au profit d'un atelier métier épuré, **et les agents IA adaptent automatiquement leurs questions et leur vocabulaire à son profil et son niveau** (sans jargon technique). Pourtant, quand l'Architecte ouvre le même projet en `Architect · Expert`, il travaille sur exactement les mêmes objets avec des questions d'urbanisation et d'architecture ciblées, sans aucune ressaisie.

### Objection 5 : *« Notre RSSI interdit d'envoyer notre patrimoine applicatif et nos secrets sur une plateforme SaaS externe. »*
> **Réponse** : SpecForge est **100 % Desktop et Local-First**. Vos projets, votre glossaire d'entreprise et vos ADR résident uniquement sur vos postes et dans **votre propre serveur Git** (GitHub Enterprise, GitLab self-hosted, Azure DevOps). Les secrets d'environnement sont chiffrés localement en **AES-256-GCM** via le coffre sécurisé du système d'exploitation (et automatiquement masqués des exports `.env`). Et pour l'IA, vous connectez directement les clés API ou le CLI approuvés par votre DSI (Gemini, Claude, OpenAI) — **ou même des LLM 100 % locaux / auto-hébergés (Strata, llama.cpp, Ollama, LM Studio, vLLM) en circuit totalement fermé sans aucune fuite sur Internet**, voire le mode *Reverse Engineering* par copie de prompt contrôlée sans aucun accès direct de l'outil au code source.

### Objection 6 : *« Que se passe-t-il au Sprint 3 quand les développeurs ont enrichi les modèles techniques et que le métier modifie une règle ? »*
> **Réponse** : Contrairement aux générateurs classiques qui écrasent tout (« one-shot generation »), SpecForge intègre un **moteur de Merge 3-voies (`SpecDesignMergeEngine`)** et des **Jalons d'itération (`DomainIterationSnapshot`)**. Les ajouts métier fusionnent sans détruire vos liaisons Value Objects ni vos index techniques. L'analyseur d'évolution qualifie automatiquement l'impact SemVer (`Patch`, `Mineur`, `Breaking`), propage l'alerte jusqu'aux Use Cases et Sagas impactés, et génère un **Prompt Build Delta** ciblé pour migrer proprement le code et les tests existants.

### Objection 7 : *« Sommes-nous enfermés dans le format de SpecForge si nous arrêtons de l'utiliser un jour ? »*
> **Réponse** : **Zéro enfermement.** Tous vos artefacts résident déjà dans votre dépôt Git sous forme de fichiers JSON lisibles et s'exportent à tout moment vers des standards ouverts universels : arborescence **OpenSpec (`specs/`)**, cahiers des charges & dossiers techniques par jalon **Markdown & HTML5 autonome**, **JSON Schema Draft 2020-12**, **OpenAPI 3**, **AsyncAPI 3**, **MADR (`docs/adr/*.md`)**, features **Gherkin `.feature`**, matrices FinOps **CSV**, chartes **`DESIGN.md`** et prompts Markdown/YAML standards.

### Objection 8 : *« Nous avons déjà Jira, Confluence, Miro et Excel pour gérer nos projets — pourquoi les remettre en cause ? »*
> **Réponse** : Jira, Confluence, Miro et Excel ont été pensés pour **gérer des tickets et des documents humains**, pas pour piloter des agents IA. Chaque copier-coller entre un tableau Miro, une page Confluence, un fichier Excel et un ticket Jira détruit du contexte, fige une documentation qui devient fausse dès le Sprint 1 et coûte des heures de cérémonie bureaucratique. SpecForge élimine cette taxe de saisie et ce millefeuille de licences en unifiant spécification, architecture, tests et chiffrage dans **Git**. Vous n'avez pas à basculer du jour au lendemain : vous pouvez continuer à alimenter vos instances existantes via les exports Markdown, CSV, Gherkin et OpenAPI le temps de constater que l'équipe n'a plus besoin de maintenir la doc morte à la main.

### Objection 9 : *« Avec l'IA, nos métiers ou profils juniors ne peuvent-ils pas créer directement leurs applications seuls, sans mobiliser nos architectes seniors ? »*
> **Réponse** : Pour un prototype jetable, oui ; pour une application d'entreprise en production, c'est un risque majeur de sinistre technique, financier et réglementaire. Un non-expert ne sait pas détecter qu'une IA vient d'introduire un anti-pattern distribué, d'oublier une **compensation de Saga**, de mal modéliser un **canal de messaging asynchrone** ou de contourner une **Anti-Corruption Layer**. SpecForge résout précisément cette équation : il **libère les experts** des tâches de rédaction répétitives grâce à +20 agents spécialisés tout en **matérialisant leur gouvernance** (ADR *Acceptés*, matrices de rollback Saga à 8 colonnes, contrats AsyncAPI/OpenAPI, 22 Design Patterns GoF et audits déterministes). Le métier co-conçoit plus vite dans son prisme `Product`, et l'architecture critique reste verrouillée par les experts.

### Objection 10 : *« Notre priorité est d'aller vite sur le code — pourquoi investir du temps dans des spécifications complètes ? »*
> **Réponse** : Parce que **le développement ne représente que 30 % de la complexité d'un projet**. Si vous accélérez le code avec une IA alors que les spécifications sont incomplètes ou désynchronisées du code de production, l'IA va naturellement **combler le vide** en générant des fonctionnalités non voulues et en tombant dans l'**over-engineering agentique** (abstractions inutiles, sur-complexité, code parasite). Résultat : **vos coûts IA (tokens, temps, revue) doublent ou triplent** entre la génération initiale et les vagues de correctifs pour nettoyer ce qui n'aurait jamais dû être codé. SpecForge sécurise les 70 % décisifs en amont pour que les 30 % de Build soient justes dès la première itération.

### Questions fréquentes des équipes Produit, Architecture & DSI

**SpecForge remplace-t-il Jira, Confluence, Word, Miro et Excel ?**

Oui sur toute la chaîne de conception, spécification, découpage Agile, architecture, chiffrage et suivi de réalisation : au lieu d’administrer des micro-tickets plats dans Jira, des pages Confluence vite périmées, des tableaux Miro non exploitables et des classeurs Excel déconnectés, vous pilotez des artefacts typés, audités et versionnés dans Git — et votre page User stories (SPIDR / INVEST) génère et maintient sans doublon le backlog Build depuis vos Features validées. Et pour une transition en douceur, tous vos livrables s’exportent en Markdown, HTML5, CSV, Gherkin et OpenAPI.

**Quelle qualité de code une IA produit-elle vraiment avec SpecForge, et comment éviter le « code spaghetti » ?**

Une IA génère du code médiocre quand les specs sont vagues ; avec des contrats formels, elle atteint un niveau d’ingénierie Senior. SpecForge fournit à l’agent de code des JSON Schemas Draft 2020-12 stricts, les invariants de la Couche Domain à 8 volets, les ADR Acceptés, les matrices de tests TDD et vos choix explicites parmi les 22 Design Patterns GoF (Strategy, Adapter, Chain of Responsibility, Decorator, State, Factory… avec leur rôle attendu sur chaque Use Case et Saga) répartis sur 9 couches d’Architecture Hexagonale.

**Un profil non expert peut-il bâtir seul une application d’entreprise grâce à l’IA ?**

Non, et c’est précisément pourquoi SpecForge a été conçu. Dans un SI à forts enjeux (finance, conformité, intégrations multiples), les Design Patterns, les Sagas avec compensation, le messaging asynchrone et l’urbanisation DDD ne s’improvisent pas : une erreur silencieuse se paie très cher en production. SpecForge place au contraire l’expertise humaine au centre — assistée par des agents IA spécialisés par discipline et verrouillée par des garde-fous déterministes — pour multiplier l’impact de vos experts sans jamais livrer le SI à l’improvisation.

**Pourquoi l’ingénieur continue-t-il de lire le code à l’ère de l’IA (Product Engineer & Mur du Day 2) ?**

Parce qu’en production à 3h du matin, l’équipe d’astreinte ne débugue pas un YAML : elle débugue des latences P99, une boucle O(n²), une fuite PII dans les logs ou un contrôle d’accès BOLA. SpecForge élimine les 70 % de plomberie répétitive pour transformer le développeur en Product Engineer capable d’effectuer une revue de code chirurgicale sur des couches hexagonales nettes et maîtrisées.

**Comment SpecForge évite-t-il les dérives de nommage et la perte de contexte entre microservices (Polyrepo) ?**

Le Glossaire d’entreprise, le Lexique projet et le Dictionnaire technique unifient chaque concept métier jusqu’aux DTOs OpenAPI et événements AsyncAPI — éliminant les synonymes toxiques (client_id vs customer_account_id). Et le catalogue de domaines associé à l’export OpenSpec (specs/contracts/) donne aux agents IA une source unique de vérité sur les services voisins sans coupler vos dépôts.

---

## 8. Messages Clés à Retenir (Key Takeaways)

1. **Ne codez plus au hasard avec l'IA** : passez du *Vibe Coding* aux **3 Harnais de Gouvernance IA** (*Spec → Contrat/Design → Build/Run*).
2. **Élevez vos ingénieurs en *Product Engineers*** : automatisez la plomberie répétitive, gardez une revue de code chirurgicale face au **Mur du Day 2** (P99, BOLA, PII) et ne remplacez jamais vos experts.
3. **Verrouillez le nommage, les APIs et les messages** : imposez un vocabulaire unique du Glossaire d'entreprise jusqu'à OpenAPI, AsyncAPI, OpenSpec (`specs/`) et vos dépôts polyrepo.
4. **Unifiez toute la chaîne de valeur** : Métier, UX, QA, Architecture DDD, FinOps, Dossiers techniques par jalon et Build dans un seul référentiel Git vivant.
5. **Capitalisez sur le neuf comme sur le legacy** : Wizards IA créatifs en Greenfield, Reverse Engineering multi-agents sourcé et Merge 3-voies en Brownfield.
6. **Gardez 100 % du contrôle** : Local-First, Git-native, chiffrement AES-256-GCM, standards ouverts et liberté Multi-LLM Cloud ou **LLM locaux (Strata, Ollama, llama.cpp, LM Studio, vLLM)**.

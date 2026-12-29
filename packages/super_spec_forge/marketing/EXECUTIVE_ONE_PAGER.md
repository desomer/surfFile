# SpecForge — Plaquette Exécutive (One-Pager Décideurs)

> **Kit Marketing SpecForge** · Document 3/3 (Synthèse COMEX · DSI · CTO · VP Engineering)  
> Voir aussi : [Dossier Marketing & Sales Playbook](./MARKETING_PLAYBOOK.md) · [Copywriting Landing Page](./LANDING_PAGE.md)

---

## Synthèse Exécutive

**SpecForge** est une plateforme Desktop *Local-First* d'**ingénierie logicielle gouvernée par la spécification (*Spec-Driven Agentic Engineering*)**.  
Elle permet aux entreprises de **capter toute la vélocité de l'IA générative** tout en **éliminant la dette technique, les dérives d'architecture, les appels anarchiques de MCP et l'opacité budgétaire** générées par le *Vibe Coding* et l'usage d'IA agentiques sans jalon de contrôle.

En unifiant dans un même référentiel versionné sous **Git** l'expression métier, l'UX, les tests BDD/TDD, l'architecture DDD/C4/ADR, le chiffrage FinOps/TCO et la génération de prompts d'Architecture Hexagonale ou d'écrans No-Code, SpecForge transforme la spécification en **actif industriel vivant et exécutable**.

> **L'IA ne remplace pas vos experts — elle démultiplie leur portée via les « 3 Harnais de Gouvernance IA ».**  
> Dans un SI d'entreprise à haut risque, un non-expert seul face à un assistant IA ne peut pas improviser les **Design Patterns d'implémentation**, les **Sagas et stratégies de compensation/rollback**, ni le **messaging asynchrone et les frontières de domaines**. SpecForge encadre l'IA par **3 harnais successifs** (*Spec Métier → Contrats & Design → Build & Run*) et élève vos développeurs en **Product Engineers** : libérés des 70 % de plomberie répétitive, ils gardent une revue de code chirurgicale sur les enjeux **Day 2** (latence P99, failles BOLA/PII) et verrouillent les arbitrages critiques par des ADR exécutables.

> **Imaginez que… la documentation trop verbeuse — ou trop peu nombreuse —, c'est fini.**  
> Trop de projets souffrent des deux extrêmes : des pavés indigestes de 120 pages ou une documentation quasi inexistante réduite à quelques tickets flous. Dans SpecForge, les agents structurent une base complète là où elle faisait défaut, et **la documentation s'adapte ensuite à vous** : synthétique en un clic pour décider vite, ou précise au détail près dès que vous en avez besoin — **sans jamais résumer ni appauvrir la vérité métier et technique**. **Les séances de chat IA s'adaptent également** à votre rôle et à votre niveau : fini les questions IA cryptiques qui provoquent des réponses hasardeuses parce qu'elles étaient *trop techniques* pour le métier ou *trop fonctionnelles* pour l'ingénierie.

---

## L'Équation Économique : Pourquoi Agir Maintenant ?

| Sans gouvernance amont (*Statu quo + IA dans l'IDE*) | Avec **SpecForge** (*Spec-Driven Agentic Engineering*) |
| :--- | :--- |
| Accélération locale du code, mais **explosion des régressions** et des incohérences métier dès le Lot 2. | **Vélocité IA industrialisée** : les agents de code exécutent des contrats JSON Schema, des matrices TDD et des ADR verrouillés. |
| **Accélérer les 30 % de dev sans specs alignées sur la prod** : l'IA « comble le vide » par des fonctionnalités non voulues, tombe dans l'**over-engineering agentique** et **double la facture IA** (génération parasite + vagues de correctifs). | **Vélocité IA maîtrisée sur 100 % du projet** : spécifications complètes alignées avec la prod, *Non-objectifs* explicites, contrats JSON Schema, matrices TDD et ADR verrouillés dès le premier jet. |
| **Perte de connaissance & lourdeur du millefeuille historique** (Jira, Confluence, Word, Miro, Excel) : micro-tickets fragmentés, documentation morte dès le Sprint 1, ressaisies manuelles et coûts de licences empilés. | **Fin de la bureaucratie & patrimoine unifié sous Git** : un seul poste vivant reliant specs, Event Storming/C4, DDD, QA et FinOps, sans prose morte ni silo d'outils. |
| **Chiffrages flous** et angles morts sur les coûts récurrents Cloud, licences et consommation d'API LLM. | **Visibilité financière complète** : WBS PERT 3 points lié au périmètre réel, mesure du gain IA et **TCO 1, 3 et 5 ans**. |
| **Applications legacy en « boîte noire »** freinant toute transformation du SI. | **Reverse Engineering multi-agents sourcé** reconstituant Bounded Contexts, Context Map, C4 et règles métier prouvées à la ligne près. |

> **Pourquoi Jira, Confluence, Word, Miro & Excel deviennent obsolètes — et pourquoi « coder plus vite » ne suffit pas** : le développement pur ne représente que **30 % de la complexité d'un projet**. Les outils historiques fragmentent les 70 % restants en micro-tickets sans contexte (Jira), figent de la prose déconnectée du code (Confluence/Word), isolent les schémas (Miro) et déconnectent les coûts (Excel). SpecForge remplace cette taxe administrative par une source de vérité typée, versionnée dans Git, qui empêche l'IA de combler le vide ou de sur-concevoir.

<details>
<summary><strong>Focus Décideurs : Les 7 visages de la dette générée par l'IA agentique (et comment SpecForge la bloque)</strong></summary>

1. **Dette fonctionnelle (« combler le vide »)** : sans specs alignées sur la prod, l’IA invente des fonctionnalités non voulues pour boucher les trous.
2. **Over-engineering agentique** : abstractions prématurées, couches superflues et coût IA doublé (génération parasite + correctifs).
3. **Duplication & dérive sémantique** : synonymes toxiques (`client_id` vs `customer_account_id`) et règles métier dupliquées entre services.
4. **Érosion d’architecture (*Architecture Drift*)** : fuites BDD dans les BFF/contrôleurs, couplage entre Bounded Contexts, oubli des compensations de Sagas.
5. **Appels anarchiques de MCP** : exploration désordonnée sans modèle unifié, saturant le contexte des agents.
6. **Failles de sécurité silencieuses & *Supply Chain*** : BOLA/IDOR, fuite PII dans les logs, manque d’idempotence, dépendances non auditées (*slopsquatting*).
7. **Dette cognitive & « Mur du Day 2 »** : perte de maîtrise du code généré faisant exploser le **MTTR** lors des incidents de production (P99, $O(n^2)$, *race conditions*).

**La parade SpecForge** : *Spec-Driven Agentic Engineering* via les **3 Harnais** (*Spec → Contrats/Design → Build/Run*), le **Glossaire & Dictionnaire technique unifiés**, les **ADR MADR actifs** et la posture **Product Engineer** (revue de code chirurgicale).

</details>

<details>
<summary><strong>Focus Décideurs : L’illusion des « Skills à tout faire » (maintenance, saturation & non-déterminisme)</strong></summary>

1. **Trop de Skills = saturation (*Skill Confusion*)** : accumuler des dizaines de skills dilue l’attention du LLM et génère des consignes contradictoires.
2. **Exécution aléatoire (s’exécutent… ou pas)** : un skill reste un texte probabiliste ; rien ne garantit son déclenchement ni son respect intégral.
3. **Coût de maintenance (*Skill Sprawl*)** : des fichiers de skills dispersés se désynchronisent vite des stacks et contrats, recréant de la documentation morte.
4. **Zéro contrôle déterministe** : un skill *conseille* l’IA sans pouvoir valider un schéma ni auditer les invariants.
5. **Charge cognitive & commandes de lancement** : mémoriser des dizaines de commandes slash et paramètres d’invocation crée une friction mentale constante et pousse aux oublis.

**L’avantage SpecForge** : des **agents spécialisés par étape**, **outils internes déterministes, exposés par un serveur MCP local** et des **prompts compilés à la demande** depuis la source de vérité Git.

</details>

<details>
<summary><strong>Focus Ergonomie & Fiabilité : Pourquoi une IHM dédiée surpasse le tout-CLI et les JSON Schemas lus à l’œil nu</strong></summary>

1. **Les retours CLI / Markdown sont linéaires et fatigants à suivre** : dans un terminal, l’humain perd vite la vue d’ensemble entre les itérations, les impacts croisés et les décisions d’architecture.
2. **Un JSON Schema complexe est illisible en texte brut** : vérifier manuellement des objets imbriqués, `$ref`, bornes et extensions sur des centaines de lignes favorise les oublis.
3. **Une IHM dédiée rend la conception lisible et sûre** : Arbre & Inspecteur synchronisé, validateur Seed en direct, Diff visuel 3-voies (`+ / ~ / -`), Event Storming, Context Map / C4 et **Prisme Product / Architect / Dev** — tout en gardant un stockage **100 % Git & OpenSpec** compatible avec vos agents CLI de code.

</details>

<details>
<summary><strong>Focus Réalisme : Pourquoi le développement via IA ne marche presque jamais du premier coup ? (Front & Back)</strong></summary>

Un LLM produit vite 85 à 90 % d’une fonctionnalité plausible, mais les 10 à 15 % restants génèrent des boucles de correction coûteuses :
- **Côté Frontend (UI/UX & État)** : cécité visuelle au rendu réel (*overflow*, responsive, contrastes WCAG), oubli des états non nominaux (chargement, vide, erreur, double-clic, formulaire sale), bugs de cycle de vie / *race conditions* client, dérive du Design System et régressions en cascade lors des retouches en langage naturel.
- **Côté Backend (Domaine, Contrats & Prod)** : règles métier aux bornes oubliées (arrondis, RBAC, transitions d’état), désalignement DTO/OpenAPI/AsyncAPI/BDD, concurrence & résilience omises (idempotence, `__v`, Sagas/compensations), requêtes `N+1` / failles BOLA-PII silencieuses et tests complaisants calqués sur un code biaisé.

**La parade SpecForge** : verrouiller les contrats Front (`DESIGN.md`, `TOKENS.json`, états d’écran, guards RBAC ou studio No-Code **SuperDesigner**) et Back (JSON Schema, `RG-xxx`, OpenAPI/AsyncAPI, Sagas, ADR *Acceptés*, BDD/TDD amont) **avant** la génération de code.

</details>

---

## 4 Leviers de Valeur Stratégique Immédiate

### 1. Time-to-Market accéléré, Qualité *Shift-Left* garantie
Quatre wizards IA spécialisés guident les équipes de l'idée brute jusqu'aux livrables prêts à builder : **Spécification métier en 9 étapes** (Lexique, MoSCoW, Event Storming, JSON Schema Draft 2020-12, Example Mapping, Règles `RG-xxx` nourries des documents Word/Excel/PDF), **Parcours & Écrans UX**, **Suites BDD/Gherkin & TDD**, et **Pont No-Code direct vers SuperDesigner**.

### 2. Gouvernance Objective Go / No-Go & Pilotage FinOps
Avant d'engager les budgets de réalisation, SpecForge délivre un **Audit Projet 360°** (score de maturité `/100`, détection des écarts inter-étapes et inter-features, verdict formel *Go / Go sous réserve / No-Go*) couplé à une estimation **CAPEX (PERT 3 points) + OPEX Run + provisions risques**.

### 3. Urbanisation Durable du SI, Gouvernance des Nommages/Contrats & Qualité de Code IA
Une IA génère du code de niveau Senior dès lors qu'elle est cadrée par des contrats sans ambiguïté ni angle mort multi-dépôts (*polyrepo*). SpecForge verrouille la **gouvernance des nommages** (du Glossaire d'entreprise et du Dictionnaire technique jusqu'aux contrats **OpenAPI**, messages **AsyncAPI** et à l'export **OpenSpec `specs/`**), outille le **Domain-Driven Design** (Capability Map L1/L2, Context Map, C4, Couche Domain à 8 volets, Sagas/CQRS, ACL), rend les **ADR MADR actifs** et associe explicitement les **22 Design Patterns GoF** (*Strategy, Adapter, Chain of Responsibility, State, Decorator…*) à chaque Use Case et Saga. En lot N+1, les **Dossiers Techniques par Jalon** (avec **résumés IA par Prisme**), le **Merge 3-voies**, le **SemVer d'impact** et les **Prompts Build Delta (`vN → vN+1`)** assurent des évolutions chirurgicales sans régression.

### 4. Souveraineté Totale, Sécurité & Zéro Enfermement Propriétaire
- **100 % Local-First & Git-Native** : stockage fichier-par-entité lisible permettant branches, diffs et Pull Requests sur les spécifications comme sur le code, sans cloud tiers imposé.
- **Sécurité Enterprise** : chiffrement local **AES-256-GCM** des secrets d'environnement via le coffre de l'OS (sans exposition dans Git ni dans les exports `.env`) et journal d'audit *append-only*.
- **Indépendance Multi-LLM (Cloud & LLM Locaux) & Standards Ouverts** : compatible **Google Gemini**, **Anthropic Claude** (API & CLI), **OpenAI** **et serveurs LLM locaux / On-Premise** avec pré-réglages intégrés (**Strata**, **llama.cpp**, **Ollama**, **LM Studio**, **vLLM**) pour travailler sans aucune sortie réseau ; exports standards universels (Markdown, HTML5, JSON Schema, OpenAPI, AsyncAPI, Gherkin, MADR, CSV).

---

## SpecForge en Repères Clés

- **Couverture 360° & 3 Harnais IA** : `Spec` → `UX` → `QA (BDD/TDD)` → `FinOps/TCO` → `Design DDD/C4/ADR` → `Build Hexagonal & No-Code` → `Run (Ishikawa IT)`, export **OpenSpec (`specs/`)** et **Documentation projet par FEAT & Jalon** (avec résumés IA par Prisme)
- **Gouvernance des Nommages, Contrats & Polyrepo** : **Glossaire d'entreprise + Lexique projet + Dictionnaire technique** alignant entités, DTOs **OpenAPI REST** et messages **AsyncAPI** dans un registre unique consultable en architecture multi-dépôts
- **+20 Agents IA Métier, Outils Internes & Serveur MCP** : au lieu de laisser le LLM deviner ou calculer à l'aveugle, chaque atelier — y compris l'**Audit Projet 360°**, le **Découpage Produit**, le **Glossaire d'entreprise**, la **Cartographie Context Map / Business Capabilities / C4** et le **Run SRE** — s'appuie sur des outils internes dédiés (introspection multi-projets/Design/ADR/C4/Run, audits déterministes d'urbanisme et de navigation, synchronisation non destructive, simulation FinOps *what-if*, pilotage live de l'interface), garantissant zéro hallucination structurelle, des calculs exacts, une sobriété de contexte et des traces d'exécution auditables
- **Prisme Adaptatif Multi-Profils & Questions IA Calibrées** : `Product` · `Architect` · `Dev` × `Intermédiaire / Expert` × `Light / Normal / Expert` × `Lecteur / Éditeur` — l'interface **et les questions posées par les agents IA** (vocabulaire, angle métier vs technique, niveau de profondeur) s'adaptent automatiquement au profil et au prisme actifs
- **Prompts par Couche (9 en backend hexagonal) & 22 Design Patterns GoF** personnalisables par stack (*TypeScript/NestJS*, *Flutter Clean/Riverpod*, *Nuxt*, ou stacks internes) : injection des ADR *Acceptés*, JSON Schemas résolus, matrices TDD et Design Patterns choisis (*Strategy, Adapter, State, Chain of Responsibility…*) pour un code IA propre, découplé et auditable
- **Déploiement léger** : installateur Desktop Windows sans élévation administrateur (`%LOCALAPPDATA%`), opérationnel en 2 minutes sur tout dépôt Git existant

---

## 3 Scénarios d'Adoption à Fort ROI

1. **Lancement d'un nouveau produit ou service métier (*Greenfield*)**  
   Divisez par trois le temps de cadrage, obtenez un Go/No-Go objectif, un TCO 5 ans défendable en comité d'investissement, un prototype UI SuperDesigner et un backlog de prompts Hexagonaux + tests BDD/TDD prêts pour l'équipe Build.
2. **Reprise en main et modernisation d'un actif critique (*Brownfield / Legacy*)**  
   Exécutez un audit de **Reverse Engineering multi-agents sourcé** pour cartographier les Bounded Contexts et extraire les règles métier enfouies dans le code avant de planifier une refonte incrémentale maîtrisée.
3. **Standardisation d'une Software Factory augmentée par l'IA**  
   Déployez un **Glossaire d'entreprise**, un **Dictionnaire de modélisation**, une **Grille TJM** et vos **Profils de Stacks Techniques & ADR** partagés sous Git afin que toutes les squads produisent un code homogène, auditable et conforme à vos standards.

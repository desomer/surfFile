# Plan de réalisation : menu A de SuperSpecForge

Objectif : remplacer les onglets Spec / Design / Build / Test / Run par un menu permanent qui suit la vie du projet, sans perdre de fonction ni de réglage. Ce document ne contient aucun code.

Référence visuelle : maquette « Menu proposition A » du canevas « SuperSpecForge menus A et B ».

## 1. Principes

- **Les pages ne changent pas.** Seuls le chemin, les libellés et le cadre autour des pages changent.
- **Les identifiants internes restent.** `wizard`, `models_contracts`, etc. sont conservés : les liens du backlog, de la présentation et les tests s'appuient dessus.
- **Un seul catalogue de navigation** alimente le menu, le fil d'Ariane, la recherche et les pages d'étape.
- **L'ancien menu reste disponible** derrière une préférence jusqu'au dernier lot.
- **Chaque lot est livrable seul**, avec ses tests.

## 2. Inventaire des 58 cartes

### 41 cartes actives

| Identifiant | Libellé actuel | Nouvelle place |
|---|---|---|
| `projects` | Nouveau projet / évolution | Accueil › Mes projets |
| `project_search` | Recherche de projet / évolution | Accueil › Trouver un projet |
| `initiatives` | Initiatives & Features | Cadrer › Brief et découpage |
| `project_lexicon` | Lexique du projet / évolution | Cadrer › Vocabulaire du projet |
| `wizard` | Wizard de spécification | Spécifier › Besoin métier |
| `ux_wizard` | Wizard UX & Parcours | Spécifier › Parcours et écrans |
| `qa_wizard` | Wizard BDD / Gherkin & TDD | Spécifier › Scénarios de test |
| `project_audit` | Revue & Audit projet / évolution | Évaluer › Cohérence et décision |
| `si_impact` | Impact sur le SI | Évaluer › Impact sur le SI |
| `security_by_design` | Sécurité by design | Évaluer › Sécurité by design |
| `cost_wizard` | Estimation de coût IT | Évaluer › Estimation des coûts |
| `promote_to_design` | Promouvoir les objets métier | Concevoir › Dispatcher les objets métier |
| `models_contracts` | Modèles & Contrats | Concevoir › Modèles et contrats |
| `value_objects` | Catalogue des Value Objects | Concevoir › Value Objects |
| `usecase_orchestration` | Cas d'usage & orchestration | Concevoir › Cas d'usage |
| `inbound_entry_points` | Points d'entrée entrants | Concevoir › Entrées |
| `outbound_mapping` | Mapping sortant | Concevoir › Sorties |
| `front_presentation` | Écrans, Vues & Formulaires | Concevoir › Écrans et formulaires |
| `front_navigation` | Navigation, Shell & Guards | Concevoir › Navigation et accès |
| `front_design_system` | Design System & Composants UI | Concevoir › Design system |
| `user_story_wizard` | Wizard User Stories | Construire › User stories |
| `build_backlog` | Backlog de build | Construire › Backlog |
| `tech_stacks` | Stacks techniques | Construire › Technologies |
| `agentic_prompts` | Prompts agentiques | Construire › Prompts pour l'IA |
| `front_nocode` | Front NoCode | Construire › Application no code |
| `project_documentation` | Documentation du projet | Livrables › Documentation du projet |
| `openspec` | Dossier technique & OpenSpec | Livrables › Dossier technique |
| `browser_preview` | Voir l'application dans votre navigateur | Livrables › Aperçu dans le navigateur |
| `architecture_plan` | Plan interactif du SI | Architecture du SI › Plan interactif |
| `domain_management` | Gestion des domaines applicatifs | Architecture du SI › Domaines |
| `systems_services` | Applicatifs | Architecture du SI › Applications |
| `context_map` | Urbanisation & Context Map | Architecture du SI › Urbanisation |
| `architecture_decisions` | Décisions d'architecture (ADR) | Architecture du SI › Décisions d'architecture |
| `company_glossary` | Glossaire d'entreprise | Langage et normes › Glossaire d'entreprise |
| `glossary_governance` | Gouvernance Glossaire | Langage et normes › Contrôle du vocabulaire |
| `modeling_dictionary` | Dictionnaire technique & Modèle | Langage et normes › Conventions techniques |
| `enterprise_rates` | Grille TJM & Abaques IT | Langage et normes › Tarifs de référence |
| `run_requests` | Demandes & Triage Run | Demandes et exploitation › Demandes |
| `run_recurring_tasks` | Tâches récurrentes & Ishikawa IT | Demandes et exploitation › Tâches récurrentes |
| `reverse_spec` | Reverse spec | Outils › Importer le métier existant |
| `reverse_design_backend_api` | Reverse API Backend | Outils › Importer une API existante |

### 17 cartes « bientôt disponible »

Toutes vont dans Outils › Feuille de route.

- **Design (8) :** `infra_adapters`, `front_state`, `front_data`, `front_platform`, `bff_contracts`, `bff_orchestration`, `bff_downstream`, `bff_auth_session`.
- **Build (1) :** `back_nocode`.
- **Test (4) :** `test_campaigns`, `test_e2e_integration`, `test_datasets`, `test_performance_security`.
- **Run (4) :** `run_environments`, `run_sandbox`, `run_observability`, `run_finops`.

## 3. Inventaire du reste de l'écran

Tous ces éléments sont représentés dans la maquette A.

### Barre du haut

| Élément actuel | Dans A |
|---|---|
| Titre de page | Fil d'Ariane cliquable, au même format partout |
| Bouton Retour | Conservé à gauche du fil d'Ariane : il ramène à la page d'origine, ce que le fil ne sait pas faire |
| Bouton « Menu Spec / Design… » | Retiré, le menu est permanent |
| Indicateur d'enregistrement | Conservé à droite du fil d'Ariane |
| Sélecteur de feature | Dans l’en-tête de Spécifier et dans le fil d’Ariane des ateliers concernés. Dans Concevoir › Dispatcher les objets métier, l’option « Objets métier non dispatchés » liste les objets sans promotion Design dans toutes les FEAT du projet ; cliquer sur un objet ouvre sa FEAT dans l’atelier. |
| Portée « Tout le projet » (coûts) | Conservée dans la page Estimation |
| Raccourci Lexique et son compteur | Conservé dans les pages Spécifier ; la page est aussi dans Cadrer |
| Renommer le projet | Retiré de la barre ; reste dans Mes projets, Trouver un projet et Brief et découpage |
| Aide ArchiMate | Aide et découverte, et bouton conservé dans Architecture du SI |
| Réglages IA (niveau, questionnement) | Dans le panneau Assistant |
| Annuler / Rétablir | Conservés dans la barre du haut |
| Prisme | Bouton Affichage, avec tous ses réglages |
| Badge d'échelle de l'interface | Dans Affichage |
| Paramètres | Conservés dans la barre du haut |

### Rail de gauche

| Élément actuel | Dans A |
|---|---|
| MCP et voyant « serveur démarré » | Outils › Connexion aux agents IA, voyant sur l'entrée Outils |
| Git et nombre de changements | Outils › Versions, compteur sur l'entrée Outils |
| Question | Bouton Assistant |

### Pages de cartes

| Élément actuel | Dans A |
|---|---|
| Citations et illustrations | En bas des pages d'étape, masquées en Light |
| Carte « Découvrir SpecForge » | Accueil et Aide et découverte |
| Compteurs, scores et alertes des cartes | Sous-titres des pages d'étape ; à ne pas perdre, ils montrent l'état réel |
| Sélecteur de domaine des en-têtes Design | En haut de Concevoir |
| Sélecteur de feature des en-têtes Spec | Remplacé par celui du menu |
| Synchro temps réel de l'aperçu navigateur | Sur la ligne de l'aperçu, dans Livrables |
| Sections repliables | Retirées, les pages d'étape sont courtes |
| « Autres vues, hors prisme » | Retiré, le menu est le même pour tous |
| Cartes désactivées sans projet | Message « Ouvrez ou créez d'abord un projet » |

### Dans les pages, sans changement

Chats par étape et leur taille réglable, ateliers collaboratifs, boutons Aide, étapes des wizards, visibilité par page, bandeau d'étape masquée.

## 4. Lots

### État d'avancement

- **Fait, dans le nouveau menu uniquement :** catalogue (lot 1, sans le regroupement des trois fonctions de navigation existantes), recherche, fil d'Ariane et feuille de route (lot 2), menu et interrupteur (lot 3), accueil et aide (lot 4), Assistant et Affichage (lot 5), relais (lot 6).
- **Interrupteur :** Prisme › « Nouveau menu », activé par défaut (désactivé jusqu'au lot 7) et mémorisé.
- **Écarts avec la maquette :** « Concevoir » et « Construire » ne sont jamais « Terminé », faute de critère sûr ; les réglages IA restent un bouton à côté de l'Assistant ; tant que le relais n'a jamais servi, il ne change pas la prochaine action.
- **Ajouté ensuite :** « Reste à faire » dans Spécifier (décisions regroupées, constats d'audit triés, périmètre des écrans). L'accueil lit désormais l'avancement de toutes les features et ces décisions. L'audit projet (Go / No-Go, constats acquittés) est maintenant enregistré sur disque ; il ne l'était pas.
- **Carte d'avancement :** dans Spécifier, une ligne par feature et une case par étape, avec les écrans et les tests. Une décision attendue prime sur une étape validée ; une étape désactivée ou une feature sans écran ne compte pas.
- **Reste :** noms de l'ancien menu dans les textes de la présentation (lot 4) et bascule (lot 7).

### Lot 0. Préparer

- Mettre à l'abri le travail en cours : `spec_forge_shell.dart`, `spec_links_view.dart` et `design_links_view.dart` ont des modifications non commitées.
- Créer une branche dédiée et relever l'état des tests avant tout changement.
- Relire la maquette complétée à l'écran.

**Terminé quand :** la base est propre et chaque élément de l'inventaire a une place validée.

### Lot 1. Catalogue de navigation (petit, invisible)

- Décrire chaque page une fois : identifiant, rubrique, libellé, terme expert, ancien nom, portée (projet, feature, entreprise), besoin d'un projet.
- Regrouper dans une seule fonction les changements de page. La remise à zéro de la navigation est aujourd'hui recopiée à plusieurs endroits du shell.
- Y raccorder les liens de la présentation (`SpecForgeSolutionDestination`), du backlog (`SpecForgeTaskTarget`) et des artefacts.

**Terminé quand :** rien ne change à l'écran, les tests existants passent, et un test garantit que chaque carte est dans le catalogue.

### Lot 2. Repères dans le menu actuel (moyen)

- Fil d'Ariane unique et cliquable.
- Recherche globale : pages, étapes, actions et anciens noms, puis objets et règles via l'index hybride existant.
- `Ctrl+K` partout, sauf dans l'éditeur de règle détaillée où il insère déjà un lien.
- Cartes « bientôt disponible » regroupées dans la Feuille de route.

**Terminé quand :** toute page active est accessible depuis la recherche par son nouveau et son ancien nom. À ce stade, l'alternative C est livrée.

### Lot 3. Nouveau menu et pages d'étape (grand)

- Menu latéral, sélecteurs de projet et de feature, pages d'étape avec compteurs et citations, distinction visuelle Projet / Entreprise.
- Menu repliable en icônes, car il est plus large que le rail actuel (absent de la maquette).
- Préférence « Nouveau menu », désactivée au départ.

**Terminé quand :** les 40 pages, MCP et Git s'ouvrent depuis le nouveau menu, avec et sans projet, et le Retour ramène à la bonne page.

### Lot 4. Accueil et aide (moyen)

- Prochaine action, avancement, « Je veux… » selon le rôle, pages récentes, première visite.
- Aide et découverte : présentation, notions, plaquette, dossier marketing.
- Liens de la présentation revus avec les nouveaux noms.

**Terminé quand :** la prochaine action est exacte sur un projet vide, en cours et terminé.

### Lot 5. Assistant et Affichage (moyen)

- Bouton Assistant : ouvre le chat de la page s'il existe, sinon le chat Question. Les historiques restent séparés.
- Panneau Affichage : mêmes réglages et mêmes préférences enregistrées que le Prisme actuel.

**Terminé quand :** les préférences existantes sont relues sans perte et les 6 profils gardent leur visibilité.

### Lot 6. Relais (moyen, nouveauté)

- Enregistrer sur chaque feature qui a la main : Produit, Architecte, Dev ou prise en charge, avec la date.
- Transmettre (avec avertissement si des règles sont incomplètes), renvoyer, et afficher « La main est à… » dans le menu.
- Une feature sans cette information est considérée à Produit : les projets existants s'ouvrent sans migration.

**Terminé quand :** le relais survit à la fermeture, passe par Git et ne modifie pas le statut de la feature.

### Lot 7. Bascule (moyen)

- Activer le nouveau menu par défaut, recueillir les retours, puis retirer l'ancien.
- Adapter les tests, le README et les textes qui citent les anciens onglets (39 fichiers du code en contiennent).

**Terminé quand :** il ne reste aucune référence aux anciens onglets dans l'interface.

**Ordre :** 0 → 1 → 2 → 3 → 4 → 5 → 7. Les lots 4 et 5 sont interchangeables. Le relais (lot 6) demande seulement que le lot 4 soit fait : il peut être livré avant ou après la bascule.

## 5. Risques

| Risque | Réponse |
|---|---|
| `spec_forge_shell.dart` dépasse 5 000 lignes et concentre la navigation | Lot 1 avant tout changement visible ; nouveaux composants dans des fichiers séparés |
| 38 fichiers de test sur 147 citent l'ancien menu | Identifiants conservés, ancien menu actif jusqu'au lot 7, fonction commune d'ouverture de page dans les tests |
| Perte de repères | Anciens noms dans la recherche et au niveau Expert |
| Avancement trompeur | Règle de calcul explicite et testée ; en cas de doute, afficher « En cours » |
| Moins de place pour les ateliers | Menu repliable, à tester sur petit écran et avec l'échelle agrandie |

## 6. Décisions validées

1. **Noms.** « Urbanisation & Context Map » devient « Urbanisation » ; « Context Map » reste le terme expert et un mot de recherche. « Value Objects » garde son nom.
2. **Concevoir (9 pages).** Une seule entrée, avec les intertitres Reprise, Backend et Frontend.
3. **Avancement.** Il est déduit des étapes déjà suivies, sans case à cocher.
4. **Portée du relais.** Il est indicatif : il montre qui a la main et ne bloque aucun droit. L'application n'a pas de comptes, le rôle y est un réglage d'affichage.
5. **Condition de transmission.** S'il reste des règles incomplètes, l'application avertit sans interdire. Le destinataire voit combien il en reste.

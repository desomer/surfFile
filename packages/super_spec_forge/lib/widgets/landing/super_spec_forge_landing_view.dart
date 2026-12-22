/// Page Flutter de présentation produit (Landing Page) de `SpecForge`
/// reprenant les 9 sections éditoriales de `marketing/LANDING_PAGE.md`
/// ([SuperSpecForgeLandingView]).
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_prism.dart';
import 'spec_forge_augmented_workshops_view.dart';
import 'spec_forge_domain_behavior_view.dart';
import 'spec_forge_human_checkpoints_view.dart';
import 'spec_forge_no_code_view.dart';
import 'spec_forge_overview_diagram_view.dart';
import 'spec_forge_solution_diagram_view.dart';
import 'spec_forge_solution_nodes.dart';

/// Charge le contenu Markdown d'un document marketing (`EXECUTIVE_ONE_PAGER.md`,
/// `MARKETING_PLAYBOOK.md`, etc.) depuis les assets embarqués ou, en repli,
/// depuis le dossier local `marketing/`.
Future<String> loadMarketingMarkdownDocument(
  String fileName, {
  AssetBundle? bundle,
}) async {
  final loader = bundle ?? rootBundle;
  final assetCandidates = <String>[
    'packages/super_spec_forge/marketing/$fileName',
    'marketing/$fileName',
  ];
  for (final key in assetCandidates) {
    try {
      final content = await loader.loadString(key);
      if (content.trim().isNotEmpty) return content;
    } catch (_) {
      // Tente la source suivante.
    }
  }
  final fileCandidates = <String>[
    'marketing${Platform.pathSeparator}$fileName',
    'packages${Platform.pathSeparator}super_spec_forge${Platform.pathSeparator}marketing${Platform.pathSeparator}$fileName',
  ];
  for (final path in fileCandidates) {
    final file = File(path);
    if (await file.exists()) {
      return file.readAsString();
    }
  }
  throw FlutterError('Document marketing introuvable : $fileName');
}

/// Page de présentation produit de `SpecForge` (*Spec-Driven Agentic
/// Engineering*) structurée en 7 onglets : **Vue d’ensemble** (schéma
/// d'architecture global interactif : application Desktop IA, MCP, agents
/// externes, SQLite hybride et stockage Git-Native), **Enjeux & Vision**
/// (atouts, parcours 360°, prisme multi-rôles, sécurité Enterprise et FAQ),
/// **Approche DDD & BDD** (application du Domain-Driven Design et du
/// Behavior-Driven Development dans SpecForge), **Atelier augmenté** (catalogue
/// complet des wizards, étapes et ateliers de Digital Factory dans l'ordre des
/// bonnes pratiques), **Points de contrôle** (risques d'une IA non cadrée et
/// jalons humains impératifs), **Workflows** (schéma interactif complet par
/// persona avec cartes détaillées au survol) et **No Code** (équilibre Code
/// sur-mesure vs No-Code IA et capacités de `SuperDesigner`).
class SuperSpecForgeLandingView extends StatefulWidget {
  /// Crée la vue Flutter de la landing page produit.
  const SuperSpecForgeLandingView({
    this.hasActiveProject = false,
    this.initialTabIndex = 0,
    this.onStartProject,
    this.onOpenReverseEngineering,
    this.onOpenExecutiveOnePager,
    this.onOpenMarketingPlaybook,
    this.onOpenSolutionDestination,
    this.onBack,
    super.key,
  });

  /// Indique si un projet / évolution est déjà actif dans le workspace.
  final bool hasActiveProject;

  /// Onglet affiché à l'ouverture (`0` = Vue d’ensemble, `1` = Enjeux & Vision,
  /// `2` = Approche DDD & BDD, `3` = Atelier augmenté, `4` = Points de contrôle,
  /// `5` = Workflows, `6` = No Code).
  final int initialTabIndex;

  /// Callback déclenchée pour démarrer ou reprendre un projet dans l'espace Spec.
  final VoidCallback? onStartProject;

  /// Callback déclenchée pour ouvrir le préparateur d'audit Reverse Engineering.
  final VoidCallback? onOpenReverseEngineering;

  /// Callback déclenchée pour consulter la plaquette exécutive (`EXECUTIVE_ONE_PAGER.md`).
  final VoidCallback? onOpenExecutiveOnePager;

  /// Callback déclenchée pour consulter le dossier marketing (`MARKETING_PLAYBOOK.md`).
  final VoidCallback? onOpenMarketingPlaybook;

  /// Callback déclenchée lorsqu'un raccourci d'action du schéma « Solution » est cliqué.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenSolutionDestination;

  /// Callback déclenchée pour revenir à la vue précédente.
  final VoidCallback? onBack;

  @override
  State<SuperSpecForgeLandingView> createState() =>
      _SuperSpecForgeLandingViewState();
}

class _SuperSpecForgeLandingViewState extends State<SuperSpecForgeLandingView>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _workflowSectionKey = GlobalKey();
  SpecForgeRole _previewRole = SpecForgeRole.product;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 7,
      initialIndex: widget.initialTabIndex.clamp(0, 6),
      vsync: this,
    );
  }

  static const List<String> _heroBadges = <String>[
    '100 % Local-First & Git-Native',
    'Multi-LLM Cloud & Locaux (Gemini, Claude, OpenAI, Strata, Ollama, llama.cpp)',
    'DDD, C4, MADR & Architecture Hexagonale',
    'Standards ouverts (JSON Schema, OpenAPI, AsyncAPI, Gherkin)',
  ];

  static const List<({String title, String body, IconData icon})> _marketCards =
      <({String title, String body, IconData icon})>[
        (
          title: 'Les docs statiques meurent au Sprint 1',
          body:
              'Word, Confluence, Miro et Excel ne compilent pas. Dès que le développement démarre, la spécification diverge du code réel et chaque évolution devient une archéologie coûteuse.',
          icon: Icons.description_outlined,
        ),
        (
          title:
              'Le Vibe Coding et l’IA agentique sans jalon de contrôle cassent l’urbanisation du SI',
          body:
              'Prompter un agent de code ou lancer une IA agentique sans jalon de contrôle, sans langage omniprésent, sans règles de gestion formalisées et sans garde-fous d’architecture produit des silos incohérents, avec des règles de gestion dupliquées et des failles de sécurité démultipliées.',
          icon: Icons.warning_amber_rounded,
        ),
        (
          title: 'SpecForge compile le métier vers l’exécution',
          body:
              'Vos exigences, votre lexique, vos contrats JSON Schema, vos ADR et vos scénarios de test forment une source de vérité unique et exécutable qui pilote vos agents IA avec une précision chirurgicale.',
          icon: Icons.auto_awesome_rounded,
        ),
      ];

  static const List<
    ({String step, String tag, String title, String body, IconData icon})
  >
  _workflowSteps =
      <({String step, String tag, String title, String body, IconData icon})>[
        (
          step: '01',
          tag: 'Spec',
          title: 'Cadrer, Spécifier, Découper & Chiffrer',
          body:
              'Co-concevez avec 5 Wizards IA spécialisés : Glossaire d’entreprise & Lexique projet (pour verrouiller chaque terme métier), Cadrage & Personas, Exigences MoSCoW, Event Storming plein écran, Objets métiers JSON Schema, Example Mapping 4 couleurs, Règles RG-xxx enrichies de vos fichiers Word/Excel/PDF, Parcours & Écrans UX, Suites BDD/Gherkin & TDD, Audit 360° Go/No-Go, Chiffrage PERT + TCO 1/3/5 ans, Wizard User Stories (découpage vertical SPIDR / INVEST à 100 % de couverture vers le backlog) et Documentation consolidée par Feature (FEAT).',
          icon: Icons.lightbulb_outline_rounded,
        ),
        (
          step: '02',
          tag: 'Design',
          title: 'Urbaniser, Gouverner les Nommages & Modéliser en DDD',
          body:
              'Promouvez vos objets métiers en un clic vers vos domaines applicatifs. Structurez et auditez votre Capability Map L1/L2, votre Context Map DDD et votre Modèle C4. Verrouillez la gouvernance des nommages entre Dictionnaire technique, entités DDD, contrats OpenAPI REST et messages AsyncAPI — formant votre registre unique de contrats polyrepo et votre export OpenSpec (specs/). Affinez la Couche Domain à 7 volets, les Value Objects, les Sagas, les mappings ACL et vos ADR au format MADR consultables par tous les agents IA.',
          icon: Icons.architecture_rounded,
        ),
        (
          step: '03',
          tag: 'Build',
          title: 'Générer le Code Pro & l’UI No-Code',
          body:
              'Suivez l’avancement item par item (Conception → Validation → Code → Livraison). Générez des prompts agentiques d’Architecture Hexagonale sur 9 couches adaptés à votre stack (NestJS, Flutter Clean/Riverpod, Nuxt ou vos propres règles), où chaque ADR Accepté, vos matrices TDD et vos 22 Design Patterns GoF (Strategy, Adapter, Chain of Responsibility, State, Decorator…) guident l’IA pour produire un code propre, découplé et testable dès le premier jet.',
          icon: Icons.construction_rounded,
        ),
        (
          step: '04',
          tag: 'Itérations N+1 & Run',
          title: 'Faire vivre le produit sans régression',
          body:
              'En Lot 2 ou Lot 3, ne repartez jamais de zéro : synchronisation et Merge 3-voies entre Features et Design, détection de dérive, jalons SemVer assistés avec graphe de propagation d’impact, Prompts IA en mode Delta (vN → vN+1), et pilotage des tâches récurrentes d’exploitation avec diagrammes d’Ishikawa IT.',
          icon: Icons.autorenew_rounded,
        ),
      ];

  static const List<
    ({String title, String value, String proof, IconData icon})
  >
  _bentoItems = <({String title, String value, String proof, IconData icon})>[
    (
      title: '1. +20 Agents IA & 56 Outils / MCP Internes',
      value:
          'Fini le prompt générique qui devine au hasard. Chaque atelier — Spec, UX, QA, FinOps, Audit 360°, Portfolio, Glossaire, Context Map / Business Capabilities / C4, Design fin et Run SRE — embarque un expert métier qui adapte ses questions et son vocabulaire à votre profil / prisme et s’appuie sur 56 outils / MCP internes (introspection SI & multi-projets, audits et simulateurs déterministes, synchro non destructive, pilotage live de l’écran).',
      proof:
          'Product Strategist, User Story Slicer (SPIDR/INVEST), Domain Modeler, Context Mapper, ADR Architect, Project Auditor, FinOps & SRE · Questions calibrées par profil/prisme · 56 outils auditables (list_business_capabilities, run_context_map_coherence_audit, inspect_domain_layer, simulate_cost_scenario, focus_context_map_item…).',
      icon: Icons.psychology_outlined,
    ),
    (
      title: '2. ADR Exécutables & 22 Design Patterns GoF',
      value:
          'Vos décisions d’architecture ne dorment plus dans un wiki : les ADR Acceptés et les Design Patterns d’implémentation choisis (Strategy, Adapter, Chain of Responsibility, State…) pilotent directement chaque Use Case, Saga et prompt Build pour garantir un code IA niveau Senior, découplé et homogène.',
      proof:
          'Cycle MADR complet, catalogue 22 patterns Refactoring Guru avec rationale, 9 couches Hexagonales & matrices TDD.',
      icon: Icons.gavel_rounded,
    ),
    (
      title: '3. OpenSpec (specs/), Dossiers par Jalon & Nommages Unifiés',
      value:
          'Exportez vos spécifications exécutables OpenSpec, consultez chaque Dossier Technique figé par jalon avec résumé IA par Prisme, et imposez les mêmes nommages exacts du Glossaire jusqu’aux APIs OpenAPI et messages AsyncAPI en architecture polyrepo.',
      proof:
          'OpenSpecSddExporter, TechnicalDossierExporter par jalon, MarkdownSummaryPrism, Glossaire & Dictionnaire technique injectés dans toute l’IA.',
      icon: Icons.data_object_rounded,
    ),
    (
      title: '4. Qualité Shift-Left : BDD, TDD & User Stories INVEST',
      value:
          'Générez en un clic vos fixtures aux bornes, vos fichiers .feature Gherkin (FR/EN), vos suites TDD Red → Green → Refactor et découpez chaque Feature en User Stories verticales SPIDR / INVEST prêtes pour le backlog (couverture 100 %, atelier Three Amigos intégré et mise à jour sans doublon).',
      proof:
          'Audit automatique de couverture 360° Métier + UX ↔ Tests & Wizard User Stories 5 étapes.',
      icon: Icons.science_outlined,
    ),
    (
      title: '5. Pont Design System, Figma & No-Code',
      value:
          'Reliez vos tokens WCAG AA/AAA, vos composants Atomic Design, vos routes/guards RBAC et vos nœuds Figma, puis prévisualisez l’application dans SuperDesigner.',
      proof:
          'Analyse visuelle IA des maquettes & promotion UX non destructive.',
      icon: Icons.palette_outlined,
    ),
    (
      title: '6. Pilotage FinOps & Audit Go / No-Go',
      value:
          'Mesurez un score de maturité objectif sur 100 avant de lancer le Build et chiffrez CAPEX (PERT 3 points), gain IA, OPEX Cloud/LLM et TCO sur 1, 3 et 5 ans.',
      proof:
          'Grille TJM d’entreprise, abaques transverses et export exécutif CSV/Markdown.',
      icon: Icons.analytics_outlined,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _reverseEngineeringPoints = <({String title, String detail, IconData icon})>[
    (
      title: 'Orchestration par sous-agents spécialisés',
      detail:
          'Un coordinateur cartographie le dépôt entier, fige les Bounded Contexts et délègue l’investigation à des sous-agents par domaine et par mission.',
      icon: Icons.hub_outlined,
    ),
    (
      title: 'Zéro invention, 100 % sourcé',
      detail:
          'Chaque capacité, persona, rôle RBAC, règle de gestion macro/micro (Quand / Si / Alors) et parcours Event Storming (Commande → Événement) est justifié par fichier, symbole et numéros de lignes, en séparant explicitement faits observés et propositions inférées.',
      icon: Icons.fact_check_outlined,
    ),
    (
      title: 'Continuité d’architecture immédiate',
      detail:
          'Obtenez votre Capability Map, votre Context Map DDD, votre Modèle C4 et un contrat JSON structuré par Bounded Context, en lecture seule et dans le strict respect de vos secrets et exclusions.',
      icon: Icons.account_tree_outlined,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _usCloudSovereigntyRisks = <({String title, String detail, IconData icon})>[
    (
      title: 'Extraterritorialité juridique (US CLOUD Act / FISA) & conformité',
      detail:
          'Même avec une région annoncée en Europe, les fournisseurs soumis au droit américain restent assujettis au CLOUD Act — exposant vos dossiers sensibles face aux exigences RGPD, NIS2, DORA ou défense/finance.',
      icon: Icons.gavel_rounded,
    ),
    (
      title: 'Exposition du cœur de propriété intellectuelle métier',
      detail:
          'Vos règles de gestion RG-xxx, algorithmes tarifaires, cartographies SI et maquettes haute fidélité valent bien plus que le code seul : les stocker sur des workspaces tiers multiplie les risques de fuite, d’indexation ou d’évolution unilatérale des CGU.',
      icon: Icons.shield_outlined,
    ),
    (
      title: 'Verrouillage éditeur (Vendor Lock-in) & dépendance géopolitique',
      detail:
          'Des artefacts enfermés dans des espaces cloud propriétaires (Claude Design, projets OpenAI, outils SaaS GAFAM) sont impossibles à versionner proprement sous Git et exposés aux hausses tarifaires, pannes ou coupures d’accès.',
      icon: Icons.lock_clock_outlined,
    ),
    (
      title: 'Shadow AI & perte d’auditabilité DSI',
      detail:
          'Lorsque spécifications et maquettes sont dispersées dans des comptes SaaS individuels (Anthropic, OpenAI, GAFAM), la DSI perd la traçabilité par jalon, le contrôle des accès et la conservation probante.',
      icon: Icons.visibility_off_outlined,
    ),
  ];

  static const List<({String title, String body, IconData icon})>
  _securityPoints = <({String title, String body, IconData icon})>[
    (
      title: 'Local-First & 100 % Git-Native',
      body:
          'Aucune base cloud propriétaire. Chaque terme du glossaire, chaque objet métier, chaque écran et chaque ADR est enregistré dans un fichier unitaire propre au sein de votre dossier workspace Git — pensé pour les branches, les diffs lisibles et les Pull Requests.',
      icon: Icons.commit_rounded,
    ),
    (
      title: 'Base vectorielle locale (SQLite FTS5 + Vecteurs)',
      body:
          'Index hybride embarqué dans votre workspace mêlant recherche exacte et vecteurs sémantiques. Avantages : détection instantanée des ADR applicables, impacts, doublons et synonymes cachés — tout en nourrissant vos agents IA/MCP sans serveur externe. Sécurité : zéro base vectorielle cloud tierce, index ignoré par Git et garde de souveraineté locale (100 % hors-ligne via Ollama / llama.cpp ou FTS5 seul).',
      icon: Icons.storage_rounded,
    ),
    (
      title: 'Liberté Multi-LLM totale (Cloud & LLM locaux)',
      body:
          'Connectez Google Gemini, Anthropic Claude (API ou Claude CLI), OpenAI ou vos propres LLM locaux et serveurs auto-hébergés avec pré-réglages intégrés (Strata, llama.cpp, Ollama, LM Studio, vLLM) selon les exigences air-gap de votre organisation.',
      icon: Icons.swap_horiz_rounded,
    ),
    (
      title: 'Interopérabilité & Réversibilité',
      body:
          'Exportez à tout instant en Markdown, HTML5 autonome, JSON Schema Draft 2020-12, OpenAPI, AsyncAPI, Gherkin .feature, MADR et CSV.',
      icon: Icons.file_download_outlined,
    ),
  ];

  static const List<({String question, String answer})> _faqItems =
      <({String question, String answer})>[
        (
          question:
              'SpecForge remplace-t-il mon IDE ou mon agent de code (Copilot, Claude Code, Cursor) ?',
          answer:
              'Non, il se place juste en amont et les démultiplie. Au lieu de prompter à l’aveugle dans l’IDE, SpecForge génère des prompts agentiques hexagonaux complets (schémas résolus, règles RG-xxx, ADR Acceptés, structure de dossiers de votre stack et tests unitaires attendus) que votre agent de code exécute sans dérive.',
        ),
        (
          question:
              'Pouvons-nous personnaliser les prompts Build pour nos propres frameworks et conventions internes ?',
          answer:
              'Oui. L’éditeur de Stacks techniques vous permet de cloner les profils fournis (TypeScript/NestJS, Flutter Clean/Riverpod, Nuxt) ou de créer les vôtres sur les 9 couches d’architecture (arborescence {{domain}}/{{module}}, règles Markdown d’implémentation et de test, et documentation IA globale).',
        ),
        (
          question:
              'Comment l’outil gère-t-il les évolutions après une première mise en production ?',
          answer:
              'SpecForge embarque un moteur de Merge 3-voies, des Jalons d’itération par domaine avec calcul d’impact SemVer, et un générateur de Prompts Build en mode Delta (vN → vN+1) qui décrit précisément les migrations à appliquer sans écraser l’existant.',
        ),
        (
          question:
              'Peut-on l’utiliser sur un projet purement Backend / API sans interface graphique ?',
          answer:
              'Absolument. Chaque étape optionnelle s’adapte à la typologie du projet : le Wizard BDD/TDD, la modélisation DDD, les exports OpenAPI/AsyncAPI, les Sagas et les prompts Hexagonaux couvrent intégralement les microservices, APIs et BFF sans imposer de couche UI.',
        ),
        (
          question:
              'SpecForge remplace-t-il Jira, Confluence, Word, Miro et Excel ?',
          answer:
              'Oui sur toute la chaîne de conception, spécification, découpage Agile, architecture, chiffrage et suivi de réalisation : au lieu d’administrer des micro-tickets plats dans Jira, des pages Confluence vite périmées, des tableaux Miro non exploitables et des classeurs Excel déconnectés, vous pilotez des artefacts typés, audités et versionnés dans Git — et votre Wizard User Stories (SPIDR / INVEST) génère et maintient sans doublon le backlog Build depuis vos Features validées. Et pour une transition en douceur, tous vos livrables s’exportent en Markdown, HTML5, CSV, Gherkin et OpenAPI.',
        ),
        (
          question:
              'Quelle qualité de code une IA produit-elle vraiment avec SpecForge, et comment éviter le « code spaghetti » ?',
          answer:
              'Une IA génère du code médiocre quand les specs sont vagues ; avec des contrats formels, elle atteint un niveau d’ingénierie Senior. SpecForge fournit à l’agent de code des JSON Schemas Draft 2020-12 stricts, les invariants de la Couche Domain à 7 volets, les ADR Acceptés, les matrices de tests TDD et vos choix explicites parmi les 22 Design Patterns GoF (Strategy, Adapter, Chain of Responsibility, Decorator, State, Factory… avec leur rôle attendu sur chaque Use Case et Saga) répartis sur 9 couches d’Architecture Hexagonale.',
        ),
        (
          question:
              'Un profil non expert peut-il bâtir seul une application d’entreprise grâce à l’IA ?',
          answer:
              'Non, et c’est précisément pourquoi SpecForge a été conçu. Dans un SI à forts enjeux (finance, conformité, intégrations multiples), les Design Patterns, les Sagas avec compensation, le messaging asynchrone et l’urbanisation DDD ne s’improvisent pas : une erreur silencieuse se paie très cher en production. SpecForge place au contraire l’expertise humaine au centre — assistée par des agents IA spécialisés par discipline et verrouillée par des garde-fous déterministes — pour multiplier l’impact de vos experts sans jamais livrer le SI à l’improvisation.',
        ),
        (
          question:
              'Pourquoi l’ingénieur continue-t-il de lire le code à l’ère de l’IA (Product Engineer & Mur du Day 2) ?',
          answer:
              'Parce qu’en production à 3h du matin, l’équipe d’astreinte ne débugue pas un YAML : elle débugue des latences P99, une boucle O(n²), une fuite PII dans les logs ou un contrôle d’accès BOLA. SpecForge élimine les 70 % de plomberie répétitive pour transformer le développeur en Product Engineer capable d’effectuer une revue de code chirurgicale sur des couches hexagonales nettes et maîtrisées.',
        ),
        (
          question:
              'Comment SpecForge évite-t-il les dérives de nommage et la perte de contexte entre microservices (Polyrepo) ?',
          answer:
              'Le Glossaire d’entreprise, le Lexique projet et le Dictionnaire technique unifient chaque concept métier jusqu’aux DTOs OpenAPI et événements AsyncAPI — éliminant les synonymes toxiques (client_id vs customer_account_id). Et le catalogue de domaines associé à l’export OpenSpec (specs/contracts/) donne aux agents IA une source unique de vérité sur les services voisins sans coupler vos dépôts.',
        ),
      ];

  static const List<({String title, String detail, IconData icon})>
  _siDecisionReasons = <({String title, String detail, IconData icon})>[
    (
      title: '1. Optimisation locale par probabilité vs cohérence globale du SI',
      detail:
          'Un LLM génère la réponse statistiquement la plus plausible à partir de sa fenêtre de contexte immédiate. Il optimise ce qui « compile et répond vite » dans un module isolé, au détriment des invariants transverses, de l’urbanisation entre domaines et de la maintenabilité sur 5 à 10 ans.',
      icon: Icons.my_location_rounded,
    ),
    (
      title: '2. Cécité au contexte organisationnel, politique et réglementaire',
      detail:
          'Découper des Bounded Contexts (loi de Conway), arbitrer entre autonomie des équipes, souveraineté des données, conformité (RGPD, DORA, NIS2) et contraintes contractuelles dépend de réalités humaines et juridiques absentes du code source.',
      icon: Icons.balance_rounded,
    ),
    (
      title: '3. Compromis irréversibles & coûts cachés invisibles au Jour 1',
      detail:
          'Choisir entre cohérence forte et eventual consistency (Saga), modèle relationnel strict ou événementiel, cache ou recalcul ne se juge pas sur la syntaxe. Sans visibilité sur la volumétrie réelle ni le coût d’une migration à chaud, l’IA opte tantôt pour un raccourci fragile, tantôt pour un over-engineering coûteux.',
      icon: Icons.compare_arrows_rounded,
    ),
    (
      title: '4. Lissage silencieux des ambiguïtés et dilemmes métier',
      detail:
          'Face à deux règles de gestion contradictoires, un cas limite financier ou un arbitrage sécurité/ergonomie (RBAC, audit), l’IA « comble le vide » avec un compromis moyen plausible — là où un expert doit trancher nettement ou dire non.',
      icon: Icons.call_split_rounded,
    ),
    (
      title: '5. Absence d’imputabilité en production (Day 2)',
      detail:
          'Une IA ne porte ni la responsabilité juridique d’une faille, ni l’astreinte à 3h du matin face à une transaction bloquée. Plus le SI est critique, plus chaque décision structurante (ADR, contrat, schéma, règle RG-xxx) doit être posée, comprise et assumée par des humains.',
      icon: Icons.gavel_rounded,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _aiFirstShotFrontendLimits = <({String title, String detail, IconData icon})>[
    (
      title: '1. Cécité visuelle & ergonomie réelle (« coder sans voir »)',
      detail:
          'Un LLM écrit du layout (CSS, Flutter, Vue, React) à l’aveugle, sans voir le rendu réel dans le viewport : débordements (overflow), alignements instables, hiérarchie visuelle plate, contrastes WCAG non tenus et responsive cassé dès qu’un texte s’allonge.',
      icon: Icons.visibility_off_outlined,
    ),
    (
      title: '2. Explosion combinatoire des états d’interface',
      detail:
          'Le premier jet ne couvre que le « happy path » et oublie presque toujours les états critiques : chargement (skeleton/spinner), états vides, erreurs réseau partielles, double-clic concurrent, annulation, pagination, filtres combinés et formulaires non enregistrés.',
      icon: Icons.toggle_off_outlined,
    ),
    (
      title: '3. État client, cycle de vie & effets de bord fragiles',
      detail:
          'Re-renders en boucle, listeners non libérés, race conditions entre appels API asynchrones et désynchronisation entre cache local et état serveur après mutation apparaissent dès les vrais clics utilisateur.',
      icon: Icons.sync_problem_rounded,
    ),
    (
      title: '4. Dérive du Design System, accessibilité & navigation',
      detail:
          'Sans tokens, composants atomiques et guards RBAC strictement imposés, l’IA réinvente des styles locaux, duplique des widgets existants, casse la navigation clavier/focus et laisse des impasses de routage.',
      icon: Icons.palette_outlined,
    ),
    (
      title: '5. Ping-pong de retouches & régressions en cascade',
      detail:
          'Corriger un écran en langage naturel (« décale ce bouton », « garde la sélection au tri ») fait souvent régresser un autre comportement d’interface — transformant les 10 % restants en longues boucles de retouches.',
      icon: Icons.replay_rounded,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _aiFirstShotBackendLimits = <({String title, String detail, IconData icon})>[
    (
      title: '1. Ambiguïté des règles métier & oubli des cas limites',
      detail:
          'Sur un prompt générique, l’IA produit une logique nominale plausible mais rate les invariants critiques : arrondis financiers, TVA, fuseaux horaires, droits RBAC par ressource, transitions d’état interdites et règles Quand / Si / Alors en conflit.',
      icon: Icons.rule_rounded,
    ),
    (
      title: '2. Désalignement des contrats, schémas & données réelles',
      detail:
          'Noms de champs approximatifs ou incohérents entre DTO, OpenAPI, événements AsyncAPI et base de données : nullabilité mal gérée, types laxistes, contraintes d’unicité, relations 1:N, formats de dates et migrations cassantes.',
      icon: Icons.schema_outlined,
    ),
    (
      title: '3. Concurrence, transactions & résilience distribuée omises',
      detail:
          'Dès le premier jet, l’IA omet couramment l’idempotence, le verrouillage optimiste (__v), les transactions multi-agrégats, les Sagas avec compensation/rollback, les timeouts/retries et la gestion des échecs partiels sur les APIs externes.',
      icon: Icons.alt_route_rounded,
    ),
    (
      title: '4. Performance sous charge & failles de sécurité silencieuses',
      detail:
          'Un endpoint qui passe avec 5 lignes en base locale cache souvent des requêtes N+1, des index manquants, des chargements mémoire non bornés, ou des brèches BOLA/IDOR, injections et fuites PII dans les logs.',
      icon: Icons.security_rounded,
    ),
    (
      title: '5. Tests complaisants & décalage d’environnement',
      detail:
          'Quand l’IA écrit code et tests dans la même foulée, ses mocks trop permissifs valident ses propres hypothèses erronées (voire des APIs ou versions de librairies obsolètes/hallucinées), reportant les pannes à l’intégration.',
      icon: Icons.science_outlined,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _agenticDebtFaces = <({String title, String detail, IconData icon})>[
    (
      title: '1. Dette fonctionnelle (« combler le vide »)',
      detail:
          'Par nature, un LLM ne tolère pas l’ambiguïté : face à une spécification incomplète ou désynchronisée du code de production, l’agent invente des champs, des écrans ou des règles métier jamais demandés pour « boucher les trous ».',
      icon: Icons.edit_note_rounded,
    ),
    (
      title: '2. Over-engineering agentique',
      detail:
          'Sans Non-objectifs ni Design Patterns imposés, les agents sur-complexifient : abstractions prématurées, couches superflues, généricité inutile et explosion du nombre de fichiers — doublant le coût en tokens et en temps de revue.',
      icon: Icons.layers_outlined,
    ),
    (
      title: '3. Duplication des règles & dérive sémantique (synonymes toxiques)',
      detail:
          'Faute de glossaire partagé et de registre de contrats unique, un agent crée client_id dans un service, customer_account_id dans un autre, et duplique une même règle de calcul dans trois modules au lieu de la centraliser.',
      icon: Icons.content_copy_rounded,
    ),
    (
      title: '4. Érosion d’architecture (Architecture Drift)',
      detail:
          'Les agents contournent les frontières propres pour aller plus vite : appels directs à la base de données depuis un contrôleur ou un BFF, logique métier dispersée dans l’infrastructure, couplage entre Bounded Contexts et oubli des compensations dans les Sagas.',
      icon: Icons.account_tree_outlined,
    ),
    (
      title: '5. Appels anarchiques de MCP & perte de contexte',
      detail:
          'Sans modèle unifié, les agents multiplient les appels désordonnés aux outils/MCP pour explorer ou modifier le SI, saturant leur fenêtre de contexte et prenant des décisions locales incohérentes avec le reste du système.',
      icon: Icons.hub_outlined,
    ),
    (
      title: '6. Failles de sécurité silencieuses & dette Supply Chain',
      detail:
          'Un code généré par IA peut passer tous les tests nominaux tout en embarquant des failles critiques : absence de contrôle d’accès objet (BOLA / IDOR), fuite PII dans les logs, absence d’idempotence ou ajout de dépendances externes non auditées (slopsquatting).',
      icon: Icons.security_rounded,
    ),
    (
      title: '7. Dette cognitive & « Mur du Day 2 »',
      detail:
          'Personne n’ayant réellement conçu ni relu le code en profondeur, l’équipe perd la maîtrise mentale du système. Lors d’un incident en production (latence P99, boucle O(n²), race condition), le MTTR explose et les rustines promptées dans l’urgence aggravent la dette.',
      icon: Icons.nightlight_round,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _skillsIllusionPoints = <({String title, String detail, IconData icon})>[
    (
      title: '1. Trop de Skills = saturation & « Skill Confusion »',
      detail:
          'Empiler des dizaines de fichiers Markdown (architecture, sécurité, front, back, DB, tests, conventions) engorge la fenêtre de contexte du LLM : les consignes entrent en contradiction et l’attention du modèle se dilue.',
      icon: Icons.filter_none_rounded,
    ),
    (
      title: '2. Exécution probabiliste : ils s’exécutent… ou pas',
      detail:
          'Un Skill reste une consigne textuelle interprétée de façon non déterministe. Sous charge ou sur un prompt complexe, l’agent peut ignorer un skill silencieusement, n’en appliquer que la moitié ou déclencher le mauvais.',
      icon: Icons.casino_outlined,
    ),
    (
      title: '3. Coût caché de maintenance & « Skill Sprawl »',
      detail:
          'Chaque évolution de stack, de règle métier ou de contrat oblige à mettre à jour à la main des dizaines de skills dispersés entre dépôts. Vite désynchronisés du code réel, ils deviennent une nouvelle forme de documentation morte qui trompe l’IA.',
      icon: Icons.sync_problem_rounded,
    ),
    (
      title: '4. Aucun validateur d’état ni calcul déterministe',
      detail:
          'Un Skill conseille au LLM quoi faire, mais ne peut ni valider un JSON Schema Draft 2020-12, ni exécuter un audit de cohérence inter-couches, ni calculer un PERT/TCO exact ou vérifier un nommage face au glossaire.',
      icon: Icons.rule_folder_outlined,
    ),
    (
      title: '5. Charge cognitive & commandes de lancement difficiles à retenir',
      detail:
          'Multiplier les skills oblige chaque développeur à mémoriser des dizaines de commandes slash, de noms d’invocation ou d’arguments exacts pour déclencher le bon workflow au bon moment — créant une friction mentale permanente, des oublis fréquents et le réflexe de revenir à des prompts approximatifs.',
      icon: Icons.keyboard_command_key_rounded,
    ),
  ];

  static const List<({String title, String detail, IconData icon})>
  _cliVsDedicatedUiPoints = <({String title, String detail, IconData icon})>[
    (
      title: '1. Flux CLI linéaires & retours Markdown interminables',
      detail:
          'Dans un terminal en ligne de commande, les réponses de l’IA défilent sous forme de longs blocs Markdown linéaires : impossible d’avoir une vue d’ensemble stable, de comparer deux versions ou de retrouver rapidement une décision enfouie 300 lignes plus haut.',
      icon: Icons.terminal_rounded,
    ),
    (
      title: '2. Lire et relire un JSON Schema complexe à l’œil nu est source d’erreurs',
      detail:
          'Auditer à la main des schémas JSON Draft 2020-12 imbriqués (sous-objets, tableaux, \$ref, bornes, regex, x-enumNames, x-database-index, relations 1:N) en texte brut épuise l’attention et laisse passer des oublis critiques.',
      icon: Icons.data_object_rounded,
    ),
    (
      title: '3. L’IHM dédiée rend la complexité immédiatement pilotable',
      detail:
          'Une interface visuelle spécialisée offre ce qu’aucun terminal ne peut fournir : Arbre & Inspecteur d’objets synchronisé, validateur Seed en direct, frise Event Storming plein écran, Context Map & C4, Example Mapping 4 couleurs, comparateur Diff 3-voies (+ / ~ / -) et visualisation des matrices Saga/QA.',
      icon: Icons.dashboard_customize_outlined,
    ),
    (
      title: '4. Collaboration multi-profils sans sacrifier les standards ouverts',
      detail:
          'Grâce au Prisme Product / Architect / Dev, un profil métier valide des écrans et règles clairs sans subir la syntaxe JSON/CLI, tandis que tout reste persisté proprement sous Git en JSON/Markdown/OpenSpec pour vos pipelines et agents IDE.',
      icon: Icons.groups_outlined,
    ),
  ];

  static const List<({String topic, String reason, IconData icon})>
  _expertDomains = <({String topic, String reason, IconData icon})>[
    (
      topic: 'Design Patterns d’implémentation',
      reason:
          'Strategy, State, Adapter, Chain of Responsibility… pour préserver l’évolutivité sans couplage irréversible.',
      icon: Icons.extension_outlined,
    ),
    (
      topic: 'Sagas & Matrices de compensation',
      reason:
          'Garantir l’intégrité des données, l’idempotence et le rollback propre quand une étape échoue en production.',
      icon: Icons.alt_route_rounded,
    ),
    (
      topic: 'Messaging, Contrats & Nommages unifiés',
      reason:
          'AsyncAPI, OpenAPI, Glossaire & Dictionnaire technique pour éviter les synonymes toxiques entre microservices.',
      icon: Icons.hub_outlined,
    ),
  ];

  static const List<({String tool, String reason, IconData icon})>
  _obsoleteTools = <({String tool, String reason, IconData icon})>[
    (
      tool: 'Confluence, Word & Wikis',
      reason:
          'Documentation morte en prose libre, jamais validée par schéma et désynchronisée de Git dès le Sprint 1.',
      icon: Icons.article_outlined,
    ),
    (
      tool: 'Jira & Ticketing générique',
      reason:
          'Métier fragmenté en milliers de micro-tickets plats saisis à la main, remplacés ici par un Wizard User Stories SPIDR/INVEST générant et mettant à jour le backlog à 100 % de traçabilité.',
      icon: Icons.view_list_outlined,
    ),
    (
      tool: 'Excel (WBS, TJM, Matrices)',
      reason:
          'Classeurs fragiles déconnectés du périmètre réel, incapables de simuler l’accélération IA ou le TCO Run sur 5 ans.',
      icon: Icons.table_chart_outlined,
    ),
    (
      tool: 'Miro & Schémas figés',
      reason:
          'Ateliers Event Storming ou C4 non exploitables qu’il faut ressaisir à la main dans le backlog, les APIs et le code.',
      icon: Icons.draw_outlined,
    ),
  ];

  @override
  void dispose() {
    _tabController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  void _handleSolutionDestination(SpecForgeSolutionDestination destination) {
    final handler = widget.onOpenSolutionDestination;
    if (handler != null) {
      handler(destination);
      return;
    }
    switch (destination) {
      case SpecForgeSolutionDestination.specProjects:
      case SpecForgeSolutionDestination.specWizard:
      case SpecForgeSolutionDestination.specUserStoryWizard:
        widget.onStartProject?.call();
      case SpecForgeSolutionDestination.specReverseSpec:
        widget.onOpenReverseEngineering?.call();
      default:
        widget.onBack?.call();
    }
  }

  bool get _hasAnySolutionActionHandler =>
      widget.onOpenSolutionDestination != null ||
      widget.onStartProject != null ||
      widget.onOpenReverseEngineering != null ||
      widget.onBack != null;

  Future<void> _scrollToWorkflow() async {
    final targetContext = _workflowSectionKey.currentContext;
    if (targetContext == null) return;
    await Scrollable.ensureVisible(
      targetContext,
      duration: const Duration(milliseconds: 420),
      curve: Curves.easeOutCubic,
      alignment: 0.04,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Material(
          color: colors.surfaceContainerLow,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: Center(
                  child: TabBar(
                    key: const ValueKey('landing-tab-bar'),
                    controller: _tabController,
                    isScrollable: true,
                    tabAlignment: TabAlignment.center,
                    labelPadding: const EdgeInsets.symmetric(horizontal: 12),
                    dividerColor: Colors.transparent,
                    indicatorSize: TabBarIndicatorSize.label,
                    tabs: const [
                      Tab(
                        key: ValueKey('landing-tab-overview'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.map_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Vue d’ensemble'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-presentation'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.auto_awesome_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Enjeux & Vision'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-domain-behavior'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.hub_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Approche DDD & BDD'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-workshops'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.workspaces_outline, size: 17),
                            SizedBox(width: 8),
                            Text('Atelier augmenté'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-checkpoints'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_user_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Points de contrôle'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-solution'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.account_tree_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Workflows'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-nocode'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.dashboard_customize_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('No Code'),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Divider(
                height: 1,
                thickness: 1,
                color: colors.outlineVariant.withValues(alpha: 0.7),
              ),
            ],
          ),
        ),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            physics: const NeverScrollableScrollPhysics(),
            children: [
              SpecForgeOverviewDiagramView(
                key: const ValueKey('landing-overview-diagram-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
              _buildPresentationTab(theme, colors),
              SpecForgeDomainBehaviorView(
                key: const ValueKey('landing-domain-behavior-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
              SpecForgeAugmentedWorkshopsView(
                key: const ValueKey('landing-workshops-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
              SpecForgeHumanCheckpointsView(
                key: const ValueKey('landing-checkpoints-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
              SpecForgeSolutionDiagramView(
                key: const ValueKey('landing-solution-diagram-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
              SpecForgeNoCodeView(
                key: const ValueKey('landing-nocode-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildPresentationTab(ThemeData theme, ColorScheme colors) {
    return SingleChildScrollView(
      key: const ValueKey('landing-scroll-view'),
      controller: _scrollController,
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1160),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeroSection(theme, colors),
              const SizedBox(height: 40),
              _buildMarketProblemSection(theme, colors),
              const SizedBox(height: 40),
              KeyedSubtree(
                key: _workflowSectionKey,
                child: _buildWorkflowSection(theme, colors),
              ),
              const SizedBox(height: 40),
              _buildBentoSection(theme, colors),
              const SizedBox(height: 40),
              _buildReverseEngineeringSection(theme, colors),
              const SizedBox(height: 40),
              _buildPrismSection(theme, colors),
              const SizedBox(height: 40),
              _buildSecuritySection(theme, colors),
              const SizedBox(height: 40),
              _buildFaqSection(theme, colors),
              const SizedBox(height: 40),
              _buildFinalCtaSection(theme, colors),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSectionEyebrow(
    ThemeData theme,
    ColorScheme colors,
    String text,
  ) {
    return Text(
      text,
      style: theme.textTheme.labelMedium?.copyWith(
        color: colors.primary,
        fontWeight: FontWeight.w700,
        letterSpacing: 1.1,
      ),
    );
  }

  Widget _buildAiFirstShotLimitsPanel({
    required ThemeData theme,
    required ColorScheme colors,
    required Key panelKey,
    required IconData icon,
    required String heading,
    required List<({String title, String detail, IconData icon})> items,
  }) {
    return Container(
      key: panelKey,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 20, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  heading,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  items[i].icon,
                  size: 17,
                  color: colors.primary,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.45,
                        color: colors.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: '${items[i].title} : ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        TextSpan(text: items[i].detail),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildHeroSection(ThemeData theme, ColorScheme colors) {
    final isDark = theme.brightness == Brightness.dark;
    return Container(
      key: const ValueKey('landing-hero-section'),
      padding: const EdgeInsets.all(32),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              colors.surfaceContainerHigh,
              colors.primary,
              isDark ? 0.14 : 0.08,
            )!,
            colors.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: colors.primary.withValues(alpha: isDark ? 0.34 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'NOUVEAU PARADIGME · SPEC-DRIVEN AGENTIC ENGINEERING',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Text(
            'Arrêtez le Vibe Coding et l’IA agentique anarchique.\nForgez des logiciels d’entreprise gouvernés de l’idée au Run via une IA experte.',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.18,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 16),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 860),
            child: Text(
              'SpecForge est l’atelier Desktop Local-First qui aligne Produit, Architecture, Développement, QA et FinOps autour d’un référentiel vivant sous Git. Transformez une idée métier — ou auditez votre code legacy — en contrats DDD, parcours UX, tests BDD/TDD, chiffrage TCO et prompts agentiques prêts à builder.',
              style: theme.textTheme.bodyLarge?.copyWith(
                height: 1.55,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 12,
            runSpacing: 12,
            children: [
              FilledButton.icon(
                key: const ValueKey('landing-hero-primary-cta'),
                onPressed: widget.onStartProject ?? widget.onBack,
                icon: const Icon(Icons.rocket_launch_rounded, size: 18),
                label: Text(
                  widget.hasActiveProject
                      ? 'Reprendre le projet dans Spec'
                      : 'Démarrer un projet dans Spec',
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('landing-hero-secondary-cta'),
                onPressed: _scrollToWorkflow,
                icon: const Icon(Icons.arrow_downward_rounded, size: 18),
                label: const Text('Découvrir le parcours 360°'),
              ),
              if (widget.onOpenExecutiveOnePager != null)
                TextButton.icon(
                  key: const ValueKey('landing-open-one-pager-btn'),
                  onPressed: widget.onOpenExecutiveOnePager,
                  icon: const Icon(Icons.summarize_outlined, size: 18),
                  label: const Text('Plaquette Exécutive (One-Pager)'),
                ),
              if (widget.onOpenMarketingPlaybook != null)
                TextButton.icon(
                  key: const ValueKey('landing-open-playbook-btn'),
                  onPressed: widget.onOpenMarketingPlaybook,
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text('Dossier Marketing & Playbook'),
                ),
            ],
          ),
          const SizedBox(height: 24),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final badge in _heroBadges)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest.withValues(
                      alpha: isDark ? 0.5 : 0.85,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        badge,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMarketProblemSection(ThemeData theme, ColorScheme colors) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionEyebrow(
          theme,
          colors,
          'POURQUOI L’INGÉNIERIE LOGICIELLE DOIT CHANGER D’OUTILLAGE',
        ),
        const SizedBox(height: 8),
        Text(
          'Coder dix fois plus vite sans cadre métier, c’est juste accumuler de la dette dix fois plus vite.',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 900
                ? 3
                : (constraints.maxWidth >= 600 ? 2 : 1);
            final cardWidth =
                (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (var i = 0; i < _marketCards.length; i++)
                  SizedBox(
                    width: cardWidth,
                    child: _InfoCard(
                      icon: _marketCards[i].icon,
                      title: _marketCards[i].title,
                      body: _marketCards[i].body,
                      accent: i == _marketCards.length - 1,
                    ),
                  ),
              ],
            );
          },
        ),
        const SizedBox(height: 18),
        Container(
          key: const ValueKey('landing-30-percent-box'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.errorContainer.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.error.withValues(alpha: 0.28),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(Icons.speed_rounded, size: 22, color: colors.error),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'La règle des 30 % : pourquoi « coder vite sans spec alignée sur le besoin métier » coûte deux fois plus cher',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Le code ne représente que 30 % de la complexité réelle d’un projet. Accélérer ces 30 % sans spécifications complètes alignées avec le besoin métier déclenche un double gaspillage :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.add_circle_outline_rounded,
                    size: 19,
                    color: colors.error,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          color: colors.onSurfaceVariant,
                        ),
                        children: [
                          TextSpan(
                            text: 'Génération de fonctionnalités non voulues : ',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                          const TextSpan(
                            text:
                                'par nature, une IA cherche à « combler le vide » — dès qu’une spec est incomplète ou désynchronisée, l’agent invente des comportements, écrans ou règles jamais demandés.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.layers_clear_outlined,
                    size: 19,
                    color: colors.error,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: RichText(
                      text: TextSpan(
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          color: colors.onSurfaceVariant,
                        ),
                        children: [
                          TextSpan(
                            text:
                                'Over-engineering agentique & coûts IA doublés : ',
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              color: colors.onSurface,
                            ),
                          ),
                          const TextSpan(
                            text:
                                'sans bornes ni Non-objectifs explicites, l’agent sur-conçoit spontanément (abstractions prématurées, couches et dépendances superflues). Vous payez une première fois la génération sur-dimensionnée, puis une seconde fois (au minimum) en correctifs, nettoyage et réalignement sur le réel.',
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const ValueKey('landing-agentic-debt-tile'),
            leading: Icon(
              Icons.menu_book_outlined,
              color: colors.primary,
            ),
            title: Text(
              'Comprendre en détail : Qu’est-ce que la dette générée par l’IA agentique ?',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Déplier pour voir les 7 visages concrets de l’Agentic AI Debt, l’effet sur les coûts et comment l’éviter',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'La dette générée par l’IA agentique (Agentic AI Debt) est l’accumulation accélérée d’un code, d’une architecture et de dépendances produits à haute vitesse par des agents autonomes, sans gouvernance métier ni garde-fous d’architecture, jusqu’à ce que le système devienne opaque, coûteux et risqué à faire évoluer. Contrairement à la dette technique classique (souvent issue de raccourcis humains conscients), la dette agentique est massive, silencieuse et systémique : une IA génère en quelques minutes ce qu’une équipe mettait des semaines à écrire.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Les 7 visages concrets de la dette agentique :',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              const SizedBox(height: 12),
              for (var i = 0; i < _agenticDebtFaces.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _agenticDebtFaces[i].icon,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                            color: colors.onSurfaceVariant,
                          ),
                          children: [
                            TextSpan(
                              text: '${_agenticDebtFaces[i].title} : ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            TextSpan(text: _agenticDebtFaces[i].detail),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  'Comment SpecForge neutralise cette dette : au lieu de renoncer à l’IA, il verrouille le métier et le vocabulaire avant de coder (Glossaire, RG-xxx, Non-objectifs, BDD/TDD), impose des contrats et des patterns (OpenAPI/AsyncAPI, Architecture Hexagonale, 22 Design Patterns GoF, ADR actifs), et place l’ingénieur en Product Engineer effectuant une revue de code chirurgicale.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const ValueKey('landing-skills-illusion-tile'),
            leading: Icon(
              Icons.psychology_alt_outlined,
              color: colors.primary,
            ),
            title: Text(
              'L’illusion des « Skills à tout faire » : pourquoi empiler des règles Markdown ne suffit pas',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Déplier pour comprendre les limites de la maintenance de Skills, leur exécution aléatoire et l’approche déterministe SpecForge',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Beaucoup d’équipes pensent résoudre la gouvernance IA en accumulant des dizaines de fichiers « Skills » génériques censés tout cadrer à la volée. En pratique, piloter une usine logicielle critique par une collection de Skills pose cinq problèmes structurels :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < _skillsIllusionPoints.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _skillsIllusionPoints[i].icon,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                            color: colors.onSurfaceVariant,
                          ),
                          children: [
                            TextSpan(
                              text: '${_skillsIllusionPoints[i].title} : ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            TextSpan(text: _skillsIllusionPoints[i].detail),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  'Pourquoi SpecForge surpasse l’approche par Skills : au lieu d’un empilement de consignes textuelles probabilistes, SpecForge orchestre +20 agents spécialisés par atelier, 56 outils / MCP internes déterministes (introspection, audits, calculateurs) et des prompts compilés à la demande par couche et par stack — injectant uniquement le glossaire, les schémas JSON, les ADR Acceptés et les Design Patterns exacts requis à l’instant T.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const ValueKey('landing-cli-vs-ui-tile'),
            leading: Icon(
              Icons.desktop_windows_outlined,
              color: colors.primary,
            ),
            title: Text(
              'Pourquoi une IHM dédiée surpasse le tout-CLI et les retours Markdown bruts',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Déplier pour voir les limites du travail en ligne de commande et de la lecture manuelle de JSON Schemas complexes',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Travailler uniquement en CLI (ligne de commande) avec des retours Markdown qui défilent devient vite pénible et risqué dès qu’un projet dépasse quelques entités. Une IHM dédiée apporte un vrai saut de clarté et de fiabilité :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < _cliVsDedicatedUiPoints.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _cliVsDedicatedUiPoints[i].icon,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                            color: colors.onSurfaceVariant,
                          ),
                          children: [
                            TextSpan(
                              text: '${_cliVsDedicatedUiPoints[i].title} : ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            TextSpan(text: _cliVsDedicatedUiPoints[i].detail),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  'Le meilleur des deux mondes avec SpecForge : vous pilotez vos spécifications, JSON Schemas et architectures dans une IHM visuelle interactive (avec chat IA côte à côte), tout en conservant des fichiers propres versionnés sous Git, OpenSpec (specs/) et des prompts prêts pour vos agents CLI dans l’IDE.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const ValueKey('landing-si-decisions-tile'),
            leading: Icon(
              Icons.account_tree_outlined,
              color: colors.primary,
            ),
            title: Text(
              'Pourquoi l’IA peine (et se trompe souvent) face aux décisions d’un SI d’envergure ?',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Déplier pour comprendre les 5 raisons structurelles qui rendent les arbitrages d’architecture et métier non délégables à l’IA',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Développer un système d’information d’entreprise ne se résume pas à produire du code qui compile : c’est prendre en continu des milliers d’arbitrages d’urbanisation, de compromis métier, de conformité, d’exploitation et de TCO. Sur ces choix décisifs, l’IA reste structurellement limitée et choisit fréquemment la mauvaise option :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              for (var i = 0; i < _siDecisionReasons.length; i++) ...[
                if (i > 0) const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      _siDecisionReasons[i].icon,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: RichText(
                        text: TextSpan(
                          style: theme.textTheme.bodyMedium?.copyWith(
                            height: 1.45,
                            color: colors.onSurfaceVariant,
                          ),
                          children: [
                            TextSpan(
                              text: '${_siDecisionReasons[i].title} : ',
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            TextSpan(text: _siDecisionReasons[i].detail),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ],
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  'Avec SpecForge, l’IA ne décide plus à l’aveugle : vos experts posent et verrouillent les vrais arbitrages (lexique, règles RG-xxx, contextes DDD, ADR MADR, contrats et Sagas) avant de déléguer l’exécution répétitive aux agents.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 12),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(
              color: colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: ExpansionTile(
            key: const ValueKey('landing-ai-first-shot-limits-tile'),
            leading: Icon(
              Icons.loop_rounded,
              color: colors.primary,
            ),
            title: Text(
              'Pourquoi le développement via IA ne fonctionne-t-il presque jamais du premier coup ? (Front & Back)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            subtitle: Text(
              'Déplier pour analyser les limites concrètes côté Frontend et côté Backend qui créent les boucles de correction',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            childrenPadding: const EdgeInsets.fromLTRB(20, 4, 20, 20),
            expandedCrossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Un agent IA donne l’illusion de livrer 85 à 90 % d’une fonctionnalité en quelques secondes. Pourtant, le code fonctionne très rarement du premier coup en conditions réelles : un LLM prédit une implémentation statistiquement plausible à partir d’un contexte partiel, sans voir l’écran rendu, sans exécuter la base de données ni affronter les contraintes du SI. Les 10 à 15 % restants concentrent l’essentiel des bugs et déclenchent un « effet ping-pong » coûteux en tokens et en régressions — pour des raisons distinctes en Frontend et en Backend :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.5,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              LayoutBuilder(
                builder: (context, constraints) {
                  final twoColumns = constraints.maxWidth >= 820;
                  final panelWidth = twoColumns
                      ? (constraints.maxWidth - 16) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 16,
                    children: [
                      SizedBox(
                        width: panelWidth,
                        child: _buildAiFirstShotLimitsPanel(
                          theme: theme,
                          colors: colors,
                          panelKey: const ValueKey(
                            'landing-ai-first-shot-frontend-card',
                          ),
                          icon: Icons.web_outlined,
                          heading: 'Côté Frontend · UI, UX, États & Rendu',
                          items: _aiFirstShotFrontendLimits,
                        ),
                      ),
                      SizedBox(
                        width: panelWidth,
                        child: _buildAiFirstShotLimitsPanel(
                          theme: theme,
                          colors: colors,
                          panelKey: const ValueKey(
                            'landing-ai-first-shot-backend-card',
                          ),
                          icon: Icons.dns_outlined,
                          heading:
                              'Côté Backend · Domaine, Données & Production',
                          items: _aiFirstShotBackendLimits,
                        ),
                      ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.25),
                  ),
                ),
                child: Text(
                  'Comment SpecForge maximise la réussite dès le premier jet : plutôt que de corriger un code deviné à l’aveugle, il verrouille l’amont avant la génération. Côté Frontend, il cadre parcours, états d’écran, Design System (DESIGN.md, TOKENS.json, composants atomiques) et guards RBAC — ou bascule sur le studio No-Code IA SuperDesigner quand le code sur-mesure n’est pas requis. Côté Backend, il fournit des JSON Schemas stricts, règles RG-xxx, contrats OpenAPI/AsyncAPI, Sagas, ADR Acceptés et suites BDD/TDD rédigées avant le code — éliminant l’essentiel des allers-retours.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.45,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 22),
        Container(
          key: const ValueKey('landing-obsolete-tools-box'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.outlineVariant.withValues(alpha: 0.75),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Pourquoi Jira, Confluence, Miro & Excel deviennent lourds et obsolètes',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                'Conçus pour administrer du suivi humain lent et cloisonné, ces outils imposent une taxe bureaucratique et poussent les agents IA à des appels anarchiques de MCP faute de modèle unifié :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 820 ? 2 : 1;
                  final itemWidth =
                      (constraints.maxWidth - (columns - 1) * 16) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      for (final item in _obsoleteTools)
                        SizedBox(
                          width: itemWidth,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(item.icon, size: 20, color: colors.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: RichText(
                                  text: TextSpan(
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      height: 1.45,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '${item.tool} : ',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSurface,
                                        ),
                                      ),
                                      TextSpan(text: item.reason),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        Container(
          key: const ValueKey('landing-experts-ai-box'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.28),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.workspace_premium_outlined,
                    size: 22,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'L’IA augmente vos experts — elle ne doit jamais les remplacer',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Dans un contexte d’entreprise à haut risque, un non-expert ne peut pas bâtir seul une application critique avec un prompt générique. SpecForge matérialise 3 Harnais de Gouvernance IA (Spec Métier → Contrats & Design → Build & Run) et élève l’ingénieur au rôle de Product Engineer : libéré de 70 % de plomberie CRUD, il concentre sa revue de code chirurgicale sur le Day 2 (latences P99, sécurité BOLA/PII) et pilote des agents spécialisés :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.45,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 900 ? 3 : 1;
                  final itemWidth =
                      (constraints.maxWidth - (columns - 1) * 16) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      for (final item in _expertDomains)
                        SizedBox(
                          width: itemWidth,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(item.icon, size: 20, color: colors.primary),
                              const SizedBox(width: 10),
                              Expanded(
                                child: RichText(
                                  text: TextSpan(
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      height: 1.45,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '${item.topic} : ',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSurface,
                                        ),
                                      ),
                                      TextSpan(text: item.reason),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildWorkflowSection(ThemeData theme, ColorScheme colors) {
    return Column(
      key: const ValueKey('landing-workflow-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionEyebrow(
          theme,
          colors,
          'UNE CHAÎNE DE VALEUR CONTINUE, ZÉRO RESSAISIE',
        ),
        const SizedBox(height: 8),
        Text(
          'De la première intuition métier au prompt d’implémentation Delta.',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 820 ? 2 : 1;
            final cardWidth =
                (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final step in _workflowSteps)
                  SizedBox(
                    width: cardWidth,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.75),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.primaryContainer,
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Text(
                                  'Étape ${step.step} · ${step.tag}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.onPrimaryContainer,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              const Spacer(),
                              Icon(step.icon, size: 22, color: colors.primary),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Text(
                            step.title,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            step.body,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildBentoSection(ThemeData theme, ColorScheme colors) {
    return Column(
      key: const ValueKey('landing-bento-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionEyebrow(theme, colors, 'CONÇU POUR LES ÉQUIPES EXIGEANTES'),
        const SizedBox(height: 8),
        Text(
          'Tout ce qu’il faut pour industrialiser l’IA à l’échelle du SI.',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 960
                ? 3
                : (constraints.maxWidth >= 600 ? 2 : 1);
            final cardWidth =
                (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final item in _bentoItems)
                  SizedBox(
                    width: cardWidth,
                    child: Container(
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.75),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Icon(item.icon, size: 24, color: colors.primary),
                          const SizedBox(height: 12),
                          Text(
                            item.title,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          const SizedBox(height: 8),
                          Text(
                            item.value,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              height: 1.45,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 12),
                          Container(
                            width: double.infinity,
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest.withValues(
                                alpha: 0.65,
                              ),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              item.proof,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontStyle: FontStyle.italic,
                                color: colors.onSurface,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildReverseEngineeringSection(ThemeData theme, ColorScheme colors) {
    return Container(
      key: const ValueKey('landing-reverse-engineering-section'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionEyebrow(theme, colors, 'NEUF OU LEGACY : MÊME RIGUEUR'),
          const SizedBox(height: 8),
          Text(
            'Vous avez déjà des centaines de milliers de lignes de code ? Rétro-concevez votre métier.',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'La plupart des outils de conception vous abandonnent face à un système existant non documenté. SpecForge intègre un préparateur d’audit de Reverse Engineering métier multi-agents :',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          for (var i = 0; i < _reverseEngineeringPoints.length; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  _reverseEngineeringPoints[i].icon,
                  size: 20,
                  color: colors.primary,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.45,
                        color: colors.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: '${_reverseEngineeringPoints[i].title} : ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        TextSpan(text: _reverseEngineeringPoints[i].detail),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
          if (widget.onOpenReverseEngineering != null) ...[
            const SizedBox(height: 18),
            OutlinedButton.icon(
              key: const ValueKey('landing-open-reverse-engineering-btn'),
              onPressed: widget.onOpenReverseEngineering,
              icon: const Icon(Icons.manage_search_rounded, size: 18),
              label: const Text('Ouvrir le préparateur Reverse Engineering'),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildPrismSection(ThemeData theme, ColorScheme colors) {
    final roleCopy = switch (_previewRole) {
      SpecForgeRole.product => (
        audience: 'Idéal pour PM, PO, Business Analysts & Sponsors',
        details:
            'Vue épurée centrée sur la valeur, le lexique, les parcours UX, les règles métier, les priorités MoSCoW et le budget — disponible en mode Lecteur pour des revues de validation sans risque. L’IA pose des questions orientées valeur, usages et règles métier, sans jargon technique.',
        highlights: const <String>[
          'Questions IA en langage métier',
          'Cadrage & Acteurs',
          'Cahier d’exigence MoSCoW',
          'Wizard UX & Parcours',
          'Wizard User Stories (SPIDR / INVEST)',
          'Audit Go / No-Go & FinOps',
        ],
      ),
      SpecForgeRole.architect => (
        audience:
            'Idéal pour Urbanistes, Enterprise & Solution Architects',
        details:
            'Vision transversale des domaines applicatifs, Context Map DDD, Modèle C4, ADR MADR, cohérence inter-features, impacts SI et TCO global. L’IA oriente ses questions vers les frontières de domaines, les couplages, les arbitrages ADR et les risques SI.',
        highlights: const <String>[
          'Questions IA d’urbanisme & ADR',
          'Capability Map & Bounded Contexts',
          'Context Map DDD & Modèle C4',
          'ADR MADR actifs',
          'Audit 360° & Dérive Design',
        ],
      ),
      SpecForgeRole.dev => (
        audience:
            'Idéal pour Tech Leads, Développeurs Backend/Frontend/BFF & QA',
        details:
            'Accès complet Expert aux identifiants techniques, DSL, JSON Schemas Draft 2020-12, Couche Domain 7 onglets, Sagas, fixtures TDD, stacks techniques et prompts agentiques Delta. L’IA formule des questions précises sur les contrats, invariants, cas aux limites, résilience et choix d’implémentation.',
        highlights: const <String>[
          'Questions IA contrats & invariants',
          'SuperCode DSL & JSON Schema 2020-12',
          'Couche Domain 7 onglets & Sagas',
          'Suites TDD & Gherkin .feature',
          'Prompts Hexagonaux 9 couches & Delta',
        ],
      ),
    };

    return Container(
      key: const ValueKey('landing-prism-section'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          _buildSectionEyebrow(theme, colors, 'COLLABORATION SANS FRICTION'),
          const SizedBox(height: 8),
          Text(
            'Imaginez que… La documentation trop verbeuse — ou trop peu nombreuse —, c’est fini.',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Container(
            key: const ValueKey('landing-imagine-box'),
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Imaginez ne plus jamais subir ni les spécifications de 120 pages indigestes, ni une documentation trop peu nombreuse réduite à trois lignes floues qui obligent à deviner les cas critiques.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(Icons.tune_rounded, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'La documentation s’adapte à vous : complète là où elle manquait, synthétique en un clic pour décider vite, ou précise au détail près dès que vous en avez besoin — sans jamais résumer ni appauvrir la vérité métier et technique.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.forum_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Les séances de chat IA s’adaptent également : fini les questions IA difficiles à comprendre avec des réponses hasardeuses parce que l’assistant était trop technique pour le métier ou trop fonctionnel pour l’ingénierie.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Grâce au Prisme SpecForge, basculez l’interface entière et le questionnement des agents IA en temps réel selon 4 dimensions (Rôle, Niveau métier, Densité d’information et Mode Lecteur/Éditeur) :',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          SegmentedButton<SpecForgeRole>(
            key: const ValueKey('landing-prism-role-selector'),
            segments: [
              for (final role in SpecForgeRole.values)
                ButtonSegment<SpecForgeRole>(
                  value: role,
                  icon: Icon(role.icon, size: 18),
                  label: Text('Prisme ${role.label}'),
                ),
            ],
            selected: <SpecForgeRole>{_previewRole},
            onSelectionChanged: (selection) {
              if (selection.isEmpty) return;
              setState(() => _previewRole = selection.first);
            },
          ),
          const SizedBox(height: 16),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(18),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest,
              borderRadius: BorderRadius.circular(14),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.28),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  roleCopy.audience,
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  roleCopy.details,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.5,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final h in roleCopy.highlights)
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(h),
                      ),
                  ],
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            'Astuce ergonomie : masquez en un clic tous les panneaux de Chat IA pour travailler en plein écran sur vos frises Event Storming, vos arbres d’objets ou vos matrices d’architecture.',
            style: theme.textTheme.bodySmall?.copyWith(
              fontStyle: FontStyle.italic,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSecuritySection(ThemeData theme, ColorScheme colors) {
    return Column(
      key: const ValueKey('landing-security-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionEyebrow(
          theme,
          colors,
          'ENTERPRISE-READY PAR CONSTRUCTION',
        ),
        const SizedBox(height: 8),
        Text(
          'Vos spécifications sont votre propriété intellectuelle la plus précieuse. Gardez-les chez vous.',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 18),
        Container(
          key: const ValueKey('landing-us-cloud-sovereignty-box'),
          padding: const EdgeInsets.all(20),
          decoration: BoxDecoration(
            color: colors.errorContainer.withValues(alpha: 0.22),
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: colors.error.withValues(alpha: 0.28),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.public_off_rounded,
                    size: 22,
                    color: colors.error,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'Pourquoi confier vos artefacts aux serveurs américains des GAFAM et géants de l’IA est un risque stratégique',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Text(
                'Déposer vos maquettes, spécifications, règles métier et schémas SI dans des plateformes cloud hébergées aux États-Unis — qu’il s’agisse des GAFAM (Google, Microsoft, Amazon…) ou des acteurs majeurs de l’IA (Anthropic / Claude Design, OpenAI / ChatGPT Projects & Canvas, Cursor, Lovable…) — expose directement votre patrimoine intellectuel :',
                style: theme.textTheme.bodyMedium?.copyWith(
                  height: 1.48,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 14),
              LayoutBuilder(
                builder: (context, constraints) {
                  final columns = constraints.maxWidth >= 820 ? 2 : 1;
                  final itemWidth =
                      (constraints.maxWidth - (columns - 1) * 16) / columns;
                  return Wrap(
                    spacing: 16,
                    runSpacing: 12,
                    children: [
                      for (final risk in _usCloudSovereigntyRisks)
                        SizedBox(
                          width: itemWidth,
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Padding(
                                padding: const EdgeInsets.only(top: 2),
                                child: Icon(
                                  risk.icon,
                                  size: 18,
                                  color: colors.error,
                                ),
                              ),
                              const SizedBox(width: 10),
                              Expanded(
                                child: RichText(
                                  text: TextSpan(
                                    style: theme.textTheme.bodyMedium?.copyWith(
                                      height: 1.45,
                                      color: colors.onSurfaceVariant,
                                    ),
                                    children: [
                                      TextSpan(
                                        text: '${risk.title} : ',
                                        style: TextStyle(
                                          fontWeight: FontWeight.w700,
                                          color: colors.onSurface,
                                        ),
                                      ),
                                      TextSpan(text: risk.detail),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  );
                },
              ),
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.primaryContainer.withValues(alpha: 0.28),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: colors.primary.withValues(alpha: 0.26),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'Avec SpecForge, vos artefacts (glossaire, specs, maquettes, JSON Schemas, cartographie SI, ADR) ne sont jamais hébergés sur un SaaS tiers : ils vivent localement dans votre dépôt Git et peuvent être pilotés à 100 % sur vos LLM locaux ou souverains (Strata, Ollama, llama.cpp, LM Studio, vLLM) en environnement air-gap.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          height: 1.45,
                          color: colors.onSurface,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 18),
        LayoutBuilder(
          builder: (context, constraints) {
            final columns = constraints.maxWidth >= 820 ? 2 : 1;
            final cardWidth =
                (constraints.maxWidth - (columns - 1) * 16) / columns;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                for (final item in _securityPoints)
                  SizedBox(
                    width: cardWidth,
                    child: _InfoCard(
                      icon: item.icon,
                      title: item.title,
                      body: item.body,
                    ),
                  ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildFaqSection(ThemeData theme, ColorScheme colors) {
    return Column(
      key: const ValueKey('landing-faq-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _buildSectionEyebrow(theme, colors, 'QUESTIONS FRÉQUENTES'),
        const SizedBox(height: 8),
        Text(
          'Réponses directes pour vos équipes Produit, Architecture & DSI.',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        Material(
          color: colors.surfaceContainerLow,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
            side: BorderSide(color: colors.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            children: [
              for (var i = 0; i < _faqItems.length; i++) ...[
                if (i > 0)
                  Divider(
                    height: 1,
                    thickness: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.7),
                  ),
                ExpansionTile(
                  key: ValueKey('landing-faq-$i'),
                  title: Text(
                    _faqItems[i].question,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                  expandedAlignment: Alignment.centerLeft,
                  children: [
                    Text(
                      _faqItems[i].answer,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.5,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildFinalCtaSection(ThemeData theme, ColorScheme colors) {
    return Container(
      key: const ValueKey('landing-final-cta-section'),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.3),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'Prêt à passer du Vibe Coding et de l’IA agentique anarchique à l’ingénierie agentique maîtrisée ?',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Déployez SpecForge sur votre poste en deux minutes, pointez-le vers un dépôt Git et forgez votre premier domaine.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          Wrap(
            spacing: 12,
            runSpacing: 10,
            children: [
              FilledButton.icon(
                key: const ValueKey('landing-final-start-btn'),
                onPressed: widget.onStartProject ?? widget.onBack,
                icon: const Icon(Icons.play_arrow_rounded, size: 18),
                label: Text(
                  widget.hasActiveProject
                      ? 'Reprendre mon projet'
                      : 'Démarrer dans SpecForge',
                ),
              ),
              if (widget.onBack != null)
                OutlinedButton.icon(
                  key: const ValueKey('landing-final-back-btn'),
                  onPressed: widget.onBack,
                  icon: const Icon(Icons.arrow_back_rounded, size: 18),
                  label: const Text('Revenir à l’espace de travail'),
                ),
              if (widget.onOpenExecutiveOnePager != null)
                TextButton.icon(
                  key: const ValueKey('landing-final-one-pager-btn'),
                  onPressed: widget.onOpenExecutiveOnePager,
                  icon: const Icon(Icons.summarize_outlined, size: 18),
                  label: const Text('Plaquette Exécutive (One-Pager)'),
                ),
              if (widget.onOpenMarketingPlaybook != null)
                TextButton.icon(
                  key: const ValueKey('landing-final-playbook-btn'),
                  onPressed: widget.onOpenMarketingPlaybook,
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text('Dossier Marketing & Playbook'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.body,
    this.accent = false,
  });

  final IconData icon;
  final String title;
  final String body;
  final bool accent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: accent
            ? colors.primaryContainer.withValues(alpha: 0.35)
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: accent
              ? colors.primary.withValues(alpha: 0.4)
              : colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 24, color: colors.primary),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            body,
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

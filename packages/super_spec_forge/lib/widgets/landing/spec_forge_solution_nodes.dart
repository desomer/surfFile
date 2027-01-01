/// Modèles immuables et catalogue exhaustif des éléments du schéma interactif
/// « Solution » de `SpecForge` ([SolutionPersonaLane], [SolutionNodeKind],
/// [SpecForgeSolutionDestination], [SolutionQuickAction], [SolutionNodeSpec],
/// [SolutionEdgeSpec], [SpecForgeSolutionCatalog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_navigation_catalog.dart';

/// Couloir (persona ou socle transverse) auquel appartient un élément du schéma.
enum SolutionPersonaLane {
  /// Couloir 1 : Persona Product (PM, PO, Business Analyst, Sponsor).
  product(
    id: 'product',
    label: 'Product',
    fullTitle: 'Persona Product',
    subtitle: 'PM · PO · Business Analyst · Sponsor',
    icon: Icons.lightbulb_outline_rounded,
  ),

  /// Couloir 2 : Persona Architecte (Urbaniste SI, Architecte Solution, Tech Lead).
  architect(
    id: 'architect',
    label: 'Architecte',
    fullTitle: 'Persona Architecte',
    subtitle: 'Urbaniste SI · Architecte · Tech Lead',
    icon: Icons.architecture_rounded,
  ),

  /// Couloir 3 : Persona Product Engineer (Développeur Senior, QA, SRE).
  engineer(
    id: 'engineer',
    label: 'Product Engineer',
    fullTitle: 'Persona Product Engineer',
    subtitle: 'Dev Senior · QA · SRE',
    icon: Icons.code_rounded,
  ),

  /// Socle transverse actif sur l'ensemble des 3 couloirs.
  transverse(
    id: 'transverse',
    label: 'Transverse',
    fullTitle: 'Socle Transverse SpecForge',
    subtitle: 'Agents IA · Git-Native · Prisme IHM',
    icon: Icons.hub_outlined,
  );

  const SolutionPersonaLane({
    required this.id,
    required this.label,
    required this.fullTitle,
    required this.subtitle,
    required this.icon,
  });

  /// Identifiant stable du couloir.
  final String id;

  /// Libellé court utilisé dans les filtres et badges.
  final String label;

  /// Titre complet affiché en en-tête de couloir.
  final String fullTitle;

  /// Rôles associés au couloir.
  final String subtitle;

  /// Icône représentative du couloir.
  final IconData icon;
}

/// Nature visuelle d'un élément du schéma interactif « Solution ».
enum SolutionNodeKind {
  /// En-tête de persona en haut de chaque colonne.
  personaHeader,

  /// Point d'entrée / déclencheur mis en avant (accent ambré du croquis).
  entryPoint,

  /// Bloc métier / technique issu du schéma de référence.
  coreStep,

  /// Zone complémentaire ajoutée pour couvrir tout SpecForge.
  addedZone,

  /// Pastille interactive placée sur une passerelle de flux inter-colonnes.
  flowGateway,
}

/// Destination interne dans le shell `SpecForge` déclenchée par un raccourci
/// depuis une carte flottante du schéma « Solution ».
enum SpecForgeSolutionDestination {
  /// Espace Spec › Projets / Évolutions (créer ou ouvrir).
  specProjects('projects'),

  /// Espace Spec › Initiatives & Features.
  specInitiatives('initiatives'),

  /// Espace Spécifier › Besoin métier (ou Projets si aucun projet actif).
  specWizard('wizard'),

  /// Espace Spec › Reverse Spec (audit métier du code source).
  specReverseSpec('reverse_spec'),

  /// Espace Spec › Glossaire d'entreprise.
  specCompanyGlossary('company_glossary'),

  /// Espace Design › Dictionnaire technique & Modèle.
  specModelingDictionary('modeling_dictionary'),

  /// Espace Spec › Grille TJM & Abaques IT.
  specEnterpriseRates('enterprise_rates'),

  /// Espace Spec › Wizard UX & Parcours.
  specUxWizard('ux_wizard'),

  /// Espace Spécifier › Scénarios de test.
  specQaWizard('qa_wizard'),

  /// Espace Spec › Revue & Audit projet 360° Go / No-Go.
  specProjectAudit('project_audit'),

  /// Espace Spec › Estimation de coût IT (PERT & TCO).
  specCostWizard('cost_wizard'),

  /// Espace Spec › Wizard de création de User Stories (SPIDR / INVEST).
  specUserStoryWizard('user_story_wizard'),

  /// Espace Spec › Promouvoir vers Design.
  specPromoteToDesign('promote_to_design'),

  /// Espace Concevoir › Modèles et contrats DDD.
  designModelsContracts('models_contracts'),

  /// Espace Design › Gouvernance Glossaire anti-synonymes toxiques.
  designGlossaryGovernance('glossary_governance'),

  /// Espace Design › Cas d'usage & orchestration (Sagas, Patterns GoF).
  designUsecaseOrchestration('usecase_orchestration'),

  /// Espace Design › Points d'entrée entrants (OpenAPI / AsyncAPI).
  designInboundEntryPoints('inbound_entry_points'),

  /// Espace Architecture du SI › Urbanisation (Capability, Context Map, C4).
  designContextMap('context_map'),

  /// Espace Design › Plan interactif du SI en poupées russes.
  designArchitecturePlan('architecture_plan'),

  /// Espace Design › Design System & Composants UI.
  designFrontDesignSystem('front_design_system'),

  /// Espace Concevoir › Écrans et formulaires Frontend.
  designFrontPresentation('front_presentation'),

  /// Espace Design › Registre des ADR (MADR).
  designAdr('architecture_decisions'),

  /// Espace Design › Dossier technique & OpenSpec (`specs/`).
  designOpenSpec('openspec'),

  /// Espace Build › Backlog de build & Atelier Three Amigos.
  buildBacklog('build_backlog'),

  /// Espace Build › Stacks techniques.
  buildTechStacks('tech_stacks'),

  /// Espace Build › Prompts agentiques Hexagonaux.
  buildAgenticPrompts('agentic_prompts'),

  /// Espace Build › Pont Front NoCode (SuperDesigner).
  buildFrontNoCode('front_nocode'),

  /// Espace Demandes et exploitation › Demandes Run.
  runRequests('run_requests'),

  /// Espace Demandes et exploitation › Tâches récurrentes.
  runRecurringTasks('run_recurring_tasks'),

  /// Espace Spec › Recherche multi-projets & sémantique SQLite hybride.
  specProjectSearch('project_search'),

  /// Espace Spec › Reste à faire (décisions, compléments et remarques).
  specRemainingWork('remaining_work'),

  /// Espace Spec › Impact consolidé sur le SI.
  specSiImpact('si_impact'),

  /// Espace Design › Reverse Design Backend (5 assistants & Inbound/Outbound).
  designReverseBackend('reverse_design_backend_api'),

  /// Espace MCP › Serveur MCP local (127.0.0.1).
  mcpServer('mcp_server'),

  /// Espace Git › Workspace Git-Native.
  gitWorkspace('git_workspace'),

  /// Espace Question › Question globale IA sur le SI.
  globalQuestion('global_question');

  const SpecForgeSolutionDestination(this.pageId);

  /// Identifiant de la page dans [SpecForgeNavSection].
  final String pageId;

  /// Nom de la page dans le menu, repris tel quel sur les boutons.
  String get menuLabel => SpecForgeNavSection.locate(pageId)!.page.label;
}

/// Raccourci d'action affiché dans la carte flottante d'une zone du schéma.
@immutable
class SolutionQuickAction {
  /// Crée un raccourci d'action vers [destination].
  const SolutionQuickAction({
    required this.destination,
    this.icon = Icons.open_in_new_rounded,
    this.primary = false,
  });

  /// Libellé du bouton : nom de la page dans le menu.
  String get label => destination.menuLabel;

  /// Destination cible dans `SpecForgeShell`.
  final SpecForgeSolutionDestination destination;

  /// Icône du bouton.
  final IconData icon;

  /// Indique si le bouton doit être mis en avant comme action principale.
  final bool primary;
}

/// Spécification immuable d'un bloc ou d'une zone de survol du schéma « Solution ».
@immutable
class SolutionNodeSpec {
  /// Crée une zone interactive du schéma.
  const SolutionNodeSpec({
    required this.id,
    required this.title,
    required this.shortSubtitle,
    required this.lane,
    required this.kind,
    required this.icon,
    required this.rect,
    required this.detailedSummary,
    required this.capabilities,
    this.isAddedZone = false,
    this.upstreamIds = const <String>[],
    this.downstreamIds = const <String>[],
    this.actions = const <SolutionQuickAction>[],
  });

  /// Identifiant unique et stable du nœud (utilisé pour les clés et liaisons).
  final String id;

  /// Titre principal affiché sur la boîte du schéma et dans la carte flottante.
  final String title;

  /// Sous-titre court affiché sur la boîte (ou vide pour les pastilles compactes).
  final String shortSubtitle;

  /// Couloir d'appartenance (Product, Architecte, Product Engineer ou Transverse).
  final SolutionPersonaLane lane;

  /// Nature visuelle du nœud.
  final SolutionNodeKind kind;

  /// Icône affichée sur la boîte et dans la carte flottante.
  final IconData icon;

  /// Position et dimensions logiques sur le canvas (`1280 × 936`).
  final Rect rect;

  /// Indique s'il s'agit d'une zone complémentaire ajoutée pour rendre le schéma
  /// exhaustif par rapport au croquis d'origine (affiche le badge `+ SpecForge`).
  final bool isAddedZone;

  /// Explication détaillée affichée dans la carte flottante au survol.
  final String detailedSummary;

  /// Liste structurée des ateliers, livrables et garde-fous SpecForge couverts.
  final List<String> capabilities;

  /// Identifiants des zones amont qui alimentent cet élément.
  final List<String> upstreamIds;

  /// Identifiants des zones aval alimentées par cet élément.
  final List<String> downstreamIds;

  /// Boutons de raccourci optionnels pour ouvrir l'écran SpecForge correspondant.
  final List<SolutionQuickAction> actions;
}

/// Côté d'ancrage d'une flèche sur un bloc du schéma.
enum SolutionAnchorSide { top, bottom, left, right }

/// Flèche courbe dirigée entre deux zones du schéma « Solution ».
@immutable
class SolutionEdgeSpec {
  /// Crée une liaison orientée entre [fromId] et [toId].
  const SolutionEdgeSpec({
    required this.fromId,
    required this.toId,
    this.fromSide = SolutionAnchorSide.bottom,
    this.toSide = SolutionAnchorSide.top,
    this.fromOffset = 0.0,
    this.toOffset = 0.0,
    this.isAddedFlow = false,
    this.curveBend = 0.0,
  });

  /// Identifiant du nœud source.
  final String fromId;

  /// Identifiant du nœud cible.
  final String toId;

  /// Bord de départ sur le nœud source.
  final SolutionAnchorSide fromSide;

  /// Bord d'arrivée sur le nœud cible.
  final SolutionAnchorSide toSide;

  /// Décalage normalisé (`-0.4`..`+0.4`) le long du bord de départ.
  final double fromOffset;

  /// Décalage normalisé (`-0.4`..`+0.4`) le long du bord d'arrivée.
  final double toOffset;

  /// Indique si ce flux correspond à une passerelle complémentaire ajoutée.
  final bool isAddedFlow;

  /// Courbure additionnelle (en pixels) pour éviter tout croisement visuel.
  final double curveBend;
}

/// Catalogue complet et géométrie logique du schéma interactif « Solution ».
abstract final class SpecForgeSolutionCatalog {
  /// Largeur logique du canvas de référence.
  static const double canvasWidth = 1280;

  /// Hauteur logique du canvas de référence.
  static const double canvasHeight = 1440;

  /// Abscisse du séparateur vertical pointillé entre Product et Architecte.
  static const double divider1X = 420;

  /// Abscisse du séparateur vertical pointillé entre Architecte et Product Engineer.
  static const double divider2X = 864;

  /// Ordonnée du séparateur horizontal au-dessus du socle transverse.
  static const double transverseDividerY = 1124;

  /// Liste complète des zones interactives du schéma (croquis + compléments SpecForge).
  static const List<SolutionNodeSpec> nodes = <SolutionNodeSpec>[
    // -------------------------------------------------------------------------
    // EN-TÊTES PERSONAS (Ligne 0)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'persona_product',
      title: 'Persona Product',
      shortSubtitle: 'PM · PO · BA · Sponsor',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.personaHeader,
      icon: Icons.lightbulb_outline_rounded,
      rect: Rect.fromLTWH(78, 20, 240, 62),
      detailedSummary:
          'Le Prisme Product adapte toute l’interface et le vocabulaire des agents IA pour cadrer le besoin métier, prioriser les exigences, concevoir les parcours UX et piloter le budget sans surcharge technique.',
      capabilities: <String>[
        'Vocabulaire orienté métier, valeur, parcours et risques (masque la syntaxe JSON/DSL en mode Light).',
        'Questions IA calibrées automatiquement selon le profil et le niveau de maîtrise.',
        'Source de vérité unique partagée en temps réel avec les Architectes et Product Engineers.',
      ],
      downstreamIds: <String>['enterprise_refs', 'major_project'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specProjects,
          icon: Icons.rocket_launch_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'persona_architect',
      title: 'Persona Architecte',
      shortSubtitle: 'Urbaniste SI · Tech Lead',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.personaHeader,
      icon: Icons.architecture_rounded,
      rect: Rect.fromLTWH(522, 20, 240, 62),
      detailedSummary:
          'Le Prisme Architecte donne une vision transversale du SI : gouvernance des nommages polyrepo, urbanisation DDD/C4, arbitrage des ADR, contrats d’API et maîtrise des coûts globaux.',
      capabilities: <String>[
        'Accès complet aux espaces Spec, Design, Build, Test et Run avec diagnostics de cohérence.',
        'Garde-fous déterministes contre la dette agentique et l’érosion d’architecture.',
        'Arbitrage traçable via ADR MADR exécutables et jalons SemVer d’évolution.',
      ],
      downstreamIds: <String>['adr_openspec', 'business_objects_validation'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designContextMap,
          icon: Icons.account_tree_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'persona_engineer',
      title: 'Persona Product Engineer',
      shortSubtitle: 'Dev Senior · QA · SRE',
      lane: SolutionPersonaLane.engineer,
      kind: SolutionNodeKind.personaHeader,
      icon: Icons.code_rounded,
      rect: Rect.fromLTWH(966, 20, 240, 62),
      detailedSummary:
          'Le Prisme Dev élève le développeur au rôle de Product Engineer : libéré de 70 % de plomberie répétitive, il qualifie les issues, pilote les agents de code couche par couche et sécurise le Day 2.',
      capabilities: <String>[
        'Accès direct aux JSON Schemas, DSL, stacks techniques, suites BDD/TDD et prompts IA.',
        'Revue de code chirurgicale centrée sur la perf (latences P99), la sécurité (BOLA/PII) et la résilience.',
        'Boucle continue entre Build, Tests Shift-Left et exploitation Run (Ishikawa IT).',
      ],
      downstreamIds: <String>['issue_qualification'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildAgenticPrompts,
          icon: Icons.terminal_rounded,
          primary: true,
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // COLONNE 1 — PERSONA PRODUCT (x = 24, width = 348)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'enterprise_refs',
      title: 'Référentiels d’entreprise',
      shortSubtitle: 'Glossaire · Conventions techniques · Tarifs de référence',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.language_rounded,
      rect: Rect.fromLTWH(24, 108, 348, 92),
      detailedSummary:
          'Socle terminologique, normatif et financier partagé entre tous les projets du workspace Git pour garantir un langage omniprésent et des chiffrages homogènes.',
      capabilities: <String>[
        'Glossaire d’entreprise partagé et injecté automatiquement dans tous les prompts IA.',
        'Dictionnaire technique & conventions de modélisation (Id, Ref, Code, dates, booléens).',
        'Grille TJM d’entreprise, abaques T-shirt (j/h) et ratios FinOps réutilisables.',
      ],
      upstreamIds: <String>['persona_product'],
      downstreamIds: <String>['major_project', 'audit_finops'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specCompanyGlossary,
          icon: Icons.language_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specEnterpriseRates,
          icon: Icons.payments_outlined,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'major_project',
      title: 'Projet ou évolution majeure',
      shortSubtitle: 'Mes projets · Brief et découpage en Features (FEAT)',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.entryPoint,
      icon: Icons.rocket_launch_outlined,
      rect: Rect.fromLTWH(24, 224, 348, 94),
      detailedSummary:
          'Point d’entrée stratégique d’une nouvelle forge ou d’une évolution de Lot N+1 : structurez la vision en Initiatives et Features (FEAT) avec documentation consolidée et recherche multi-projets.',
      capabilities: <String>[
        'Lancement depuis un brief métier libre ou import de documents (Word, Excel, PDF).',
        'Découpage hiérarchique en Initiatives et Features (FEAT) pilotées indépendamment.',
        'Recherche transversale par domaine applicatif impacté, étape et livrables.',
        'Étape « Partages » : objets métiers communs à plusieurs features, à réconcilier en premier.',
        'Documentation projet consolidée automatiquement par FEAT et par jalon.',
      ],
      upstreamIds: <String>['persona_product', 'enterprise_refs'],
      downstreamIds: <String>['spec_process'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specProjects,
          icon: Icons.create_new_folder_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specInitiatives,
          icon: Icons.account_tree_rounded,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'spec_process',
      title: 'Besoin métier & Règles de gestion',
      shortSubtitle:
          'Ateliers IA : Vision · Event Storming · Objets métiers · Example Mapping · RG-xxx',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.coreStep,
      icon: Icons.auto_awesome_rounded,
      rect: Rect.fromLTWH(24, 342, 348, 118),
      detailedSummary:
          'Wizard de spécification guidé par ateliers pour obtenir des Règles de gestion détaillées (RG-xxx) rigoureusement appliquées aux objets métiers, sans zone grise ni sur-spécification.',
      capabilities: <String>[
        'Cadrage, Personas, Non-objectifs explicites et exigences priorisées MoSCoW.',
        'Frise Event Storming plein écran (Acteurs → Commandes → Agrégats → Événements).',
        'Objets métiers typés en JSON Schema Draft 2020-12 avec validateur Seed temps réel.',
        'Example Mapping 4 couleurs et Règles de gestion RG-xxx liées aux attributs et lexique projet.',
      ],
      upstreamIds: <String>['major_project', 'reverse_spec'],
      downstreamIds: <String>[
        'gateway_promotion',
        'ux_workshops',
        'product_interactive_mockups',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specWizard,
          icon: Icons.auto_awesome_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'reverse_spec',
      title: 'Importer le métier existant',
      shortSubtitle: 'Reverse spec · Audit du code en lecture seule · Sourcé fichier/ligne',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.entryPoint,
      icon: Icons.manage_search_rounded,
      rect: Rect.fromLTWH(24, 486, 348, 96),
      detailedSummary:
          'Point d’entrée d’un projet existant : récupère la vérité métier cachée dans un dépôt legacy : un orchestrateur et des sous-agents spécialisés cartographient le code en lecture seule sans rien inventer.',
      capabilities: <String>[
        'Identification des Bounded Contexts, capacités métier, personas et rôles RBAC réels.',
        'Extraction des règles de gestion macro/micro (Quand / Si / Alors) et parcours Event Storming.',
        'Traçabilité stricte fichier + symbole + numéros de lignes (faits observés vs inférés).',
        'Export JSON structuré directement réinjectable dans SpecForge et le Design.',
      ],
      downstreamIds: <String>['spec_process', 'gateway_promotion'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specReverseSpec,
          icon: Icons.manage_search_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'ux_workshops',
      title: 'Parcours et écrans',
      shortSubtitle: 'Wizard UX · Navigation · Documents A4 · Audit UX',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.design_services_rounded,
      rect: Rect.fromLTWH(24, 608, 348, 96),
      detailedSummary:
          'Transforme les règles métier et cas d’usage en parcours utilisateurs cohérents, arborescence de navigation et écrans concrets, prévisualisables en direct en maquette interactive.',
      capabilities: <String>[
        'Parcours utilisateurs bout-en-bout, points de friction et liens directs aux règles RG-xxx.',
        'Définition du Shell, de la navigation et des écrans avec composants et actions.',
        'Analyse visuelle IA de maquettes/captures et promotion UX non destructive vers Design.',
        'Prévisualisation interactive haute fidélité et export `DESIGN.md` / Markdown.',
      ],
      upstreamIds: <String>['spec_process'],
      downstreamIds: <String>[
        'product_interactive_mockups',
        'frontend_bff_design',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specUxWizard,
          icon: Icons.design_services_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'product_interactive_mockups',
      title: 'Application no code',
      shortSubtitle:
          'Maquettes interactives haute fidélité · Respect des objets métiers découverts',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.dashboard_customize_outlined,
      rect: Rect.fromLTWH(24, 728, 348, 104),
      detailedSummary:
          'Permet au Persona Product de concevoir et manipuler des maquettes interactives très poussées, directement branchées sur les objets métiers, attributs et règles découverts en atelier — sans jamais dériver du modèle.',
      capabilities: <String>[
        'Composition visuelle d’écrans réalistes (tableaux, formulaires, fiches, onglets et états) pilotée par les JSON Schemas découverts.',
        'Respect strict des objets métiers découverts : champs typés, contraintes, énumérations et jeux de données réels synchronisés.',
        'Validation rapide avec les utilisateurs finaux sur une maquette cliquable avant d’engager le développement.',
        'Export structuré par écran et repositories de données réutilisables directement en Design Frontend et Build.',
      ],
      upstreamIds: <String>['spec_process', 'ux_workshops'],
      downstreamIds: <String>['audit_finops', 'frontend_bff_design'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildFrontNoCode,
          icon: Icons.dashboard_customize_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specUxWizard,
          icon: Icons.design_services_rounded,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'audit_finops',
      title: 'Cohérence et décision · Estimation des coûts',
      shortSubtitle: 'Audit 360° Go/No-Go · Score /100 · PERT · TCO 1-3-5 ans',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.analytics_outlined,
      rect: Rect.fromLTWH(24, 856, 348, 106),
      detailedSummary:
          'Valide la maturité réelle du dossier avant de lancer le Build (verdict Go/No-Go) et chiffre précisément les charges, le gain IA et le coût total de possession sur 1, 3 et 5 ans.',
      capabilities: <String>[
        'Audit déterministe 360° (Spec, UX, BDD/TDD, doublons inter-features, dérive Design) avec score /100.',
        'Chiffrage WBS par méthode PERT 3 points (optimiste / probable / pessimiste) lié à la grille TJM.',
        'Simulateur de gain IA réaliste, estimation OPEX Cloud/LLM et TCO consolidé à 1, 3 et 5 ans.',
        'Export exécutif CSV & Markdown prêt pour comité d’investissement.',
      ],
      upstreamIds: <String>['enterprise_refs', 'product_interactive_mockups'],
      downstreamIds: <String>['user_story_wizard', 'adr_openspec'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specProjectAudit,
          icon: Icons.fact_check_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specCostWizard,
          icon: Icons.calculate_rounded,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'user_story_wizard',
      title: 'User stories (SPIDR / INVEST)',
      shortSubtitle:
          'Découpage 5 étapes · Couverture 100 % Spec/UX/BDD · Three Amigos · Backlog',
      lane: SolutionPersonaLane.product,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.playlist_add_check_rounded,
      rect: Rect.fromLTWH(24, 986, 348, 106),
      detailedSummary:
          'Transforme une Feature validée (Spec, UX et Gherkin BDD) en un lot traçable de User Stories verticales SPIDR / INVEST, avec pré-découpage déterministe, affinage IA, détection d’orphelins et réconciliation 1-pour-1 avec le backlog.',
      capabilities: <String>[
        'Évaluation de maturité des 3 piliers (Spec, UX, Gherkin) et stratégies de slicing (SPIDR Vertical, par Feature BDD, par Écran UX, Enabler technique).',
        'Atelier interactif avec Assistant IA dédié (scinder, fusionner, réordonner), aperçu Markdown / édition structurée et Three Amigos intégré par story.',
        'Contrôle déterministe INVEST, détection des cycles de dépendances et couverture 100 % des EXF, RG-xxx, écrans SCR et scénarios SCN.',
        'Réconciliation 1-pour-1 avec le backlog actif (création ou mise à jour REQ-xxx sans doublon, ou création d’un backlog dédié).',
      ],
      upstreamIds: <String>['audit_finops', 'spec_process', 'ux_workshops'],
      downstreamIds: <String>['issue_qualification', 'qa_shift_left'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specUserStoryWizard,
          icon: Icons.playlist_add_check_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildBacklog,
          icon: Icons.inbox_rounded,
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PASSERELLE 1 (Sur la ligne pointillée Product ↔ Architecte, x = 420)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'gateway_promotion',
      title: 'Promotion & Merge 3-voies',
      shortSubtitle: 'Spec → Design',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.flowGateway,
      isAddedZone: true,
      icon: Icons.merge_type_rounded,
      rect: Rect.fromLTWH(378, 412, 84, 64),
      detailedSummary:
          'Passerelle bidirectionnelle qui promeut en un clic les objets métiers, règles et écrans validés vers les domaines Design, tout en gérant les évolutions N+1 sans écraser l’existant.',
      capabilities: <String>[
        'Promotion assistée des objets métiers Spec (ou issus de Reverse Spec) vers le catalogue Design.',
        'Moteur de Merge 3-voies (+ ajouts / ~ modifications / - suppressions) et détection de dérive.',
        'Synchronisation incrémentale pour les Lots 2 et 3 sans ressaisie manuelle.',
      ],
      upstreamIds: <String>['spec_process', 'reverse_spec'],
      downstreamIds: <String>['business_objects_validation'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specPromoteToDesign,
          icon: Icons.rocket_launch_rounded,
          primary: true,
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // COLONNE 2 — PERSONA ARCHITECTE (x = 468, width = 348)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'adr_openspec',
      title: 'Décisions d’architecture · Dossier technique',
      shortSubtitle: 'ADR (MADR) · Jalons SemVer · OpenSpec (specs/)',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.gavel_rounded,
      rect: Rect.fromLTWH(468, 134, 348, 102),
      detailedSummary:
          'Formalise les choix structurants en ADR exécutables, fige des jalons SemVer par domaine avec propagation d’impact et exporte le registre OpenSpec (`specs/`) pour tous les dépôts.',
      capabilities: <String>[
        'Cycle complet MADR (Proposé, Accepté, Déprécié, Superseded) transverse et par domaine.',
        'Les ADR Acceptés sont injectés automatiquement dans les prompts IA de Design et Build.',
        'Jalons d’itération SemVer, Dossier technique figé avec résumé IA par Prisme.',
        'Export OpenSpec (`specs/`) et prompt Codebase pour architecture polyrepo.',
      ],
      upstreamIds: <String>['persona_architect', 'audit_finops'],
      downstreamIds: <String>[
        'business_objects_validation',
        'gateway_contracts_prompts',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designAdr,
          icon: Icons.gavel_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designOpenSpec,
          icon: Icons.integration_instructions_outlined,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'business_objects_validation',
      title: 'Modèles et contrats · Contrôle du vocabulaire',
      shortSubtitle:
          'Objets métiers DDD · Value Objects · Couche Domain · Gouvernance Glossaire',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.coreStep,
      icon: Icons.data_object_rounded,
      rect: Rect.fromLTWH(468, 272, 348, 118),
      detailedSummary:
          'Consolide les objets métiers dans leur Bounded Context cible, verrouille la Couche Domain à 8 volets et élimine les synonymes toxiques entre microservices.',
      capabilities: <String>[
        'Modèles & Contrats DDD (entités, agrégats, DTO, messages, DSL & JSON Schema strict).',
        'Catalogue des Value Objects immuables (Shared Kernel et spécifiques par domaine).',
        'Couche Domain à 8 volets (invariants, cycle de vie, services domaine, événements, preview JS pur).',
        'Gouvernance Glossaire anti-synonymes toxiques (`client_id` vs `customer_account_id`) et Dictionnaire technique.',
      ],
      upstreamIds: <String>[
        'adr_openspec',
        'gateway_promotion',
        'reverse_backend_api',
      ],
      downstreamIds: <String>['usecases_flows_validation'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designModelsContracts,
          icon: Icons.data_object_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designGlossaryGovernance,
          icon: Icons.gpp_good_outlined,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'usecases_flows_validation',
      title: 'Cas d’usage · Entrées · Sorties',
      shortSubtitle:
          'Orchestration · Sagas · 22 Patterns GoF · OpenAPI/AsyncAPI · Mapping ACL',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.coreStep,
      icon: Icons.alt_route_rounded,
      rect: Rect.fromLTWH(468, 424, 348, 118),
      detailedSummary:
          'Spécifie précisément les cas d’usage applicatifs, les Sagas avec compensation, les Design Patterns GoF attendus et tous les contrats entrants/sortants du domaine.',
      capabilities: <String>[
        'Cas d’usage, commandes, queries et Sagas distribuées avec matrice de compensation & idempotence.',
        'Sélection argumentée parmi 22 Design Patterns GoF (Strategy, Adapter, State, Decorator, Chain…).',
        'Points d’entrée entrants exportables en OpenAPI REST et AsyncAPI événementiel.',
        'Mapping sortant double-arbre (Anti-Corruption Layer / ACL) vers les systèmes externes.',
      ],
      upstreamIds: <String>['business_objects_validation'],
      downstreamIds: <String>[
        'gateway_contracts_prompts',
        'frontend_bff_design',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designUsecaseOrchestration,
          icon: Icons.check_circle_outline_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designInboundEntryPoints,
          icon: Icons.hub_outlined,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'frontend_bff_design',
      title: 'Écrans et formulaires · Design system',
      shortSubtitle: 'Navigation et accès · 4 états · Guards RBAC · Tokens · Figma · BFF',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.palette_outlined,
      rect: Rect.fromLTWH(468, 574, 348, 122),
      detailedSummary:
          'Aligne l’architecture Frontend et BFF sur les contrats métiers : Design System WCAG, liens Figma, formulaires typés avec 4 états visuels et routes protégées par guards RBAC.',
      capabilities: <String>[
        'Écrans, sous-widgets, validations de formulaires et 4 états (loading / empty / error / data).',
        'Navigation typée, Shell applicatif, guards d’authentification/RBAC et deep links.',
        'Design System unifié (`DESIGN.md`, `TOKENS.json` WCAG AA/AAA, composants Atomic Design & Figma).',
        'Alimentation directe des prompts Frontend/BFF et du studio de maquettes interactives No-Code.',
      ],
      upstreamIds: <String>[
        'ux_workshops',
        'product_interactive_mockups',
        'usecases_flows_validation',
      ],
      downstreamIds: <String>['gateway_contracts_prompts'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designFrontDesignSystem,
          icon: Icons.palette_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designFrontPresentation,
          icon: Icons.dashboard_customize_outlined,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'cartography_urbanisation',
      title: 'Urbanisation · Plan interactif',
      shortSubtitle:
          'Capability Map · Bounded Contexts · Context Map DDD · C4',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.coreStep,
      icon: Icons.account_tree_rounded,
      rect: Rect.fromLTWH(468, 728, 348, 122),
      detailedSummary:
          'Maintient une cartographie vivante et auditée du SI, synchronisée avec vos domaines, applicatifs et contrats — loin des schémas Miro figés et périmés.',
      capabilities: <String>[
        'Capability Map L1/L2 (Core / Supporting / Generic) et Bounded Contexts avec Owner Teams.',
        'Context Map interactive (relations DDD Upstream/Downstream, ACL, OHS, Shared Kernel, risques).',
        'Modèle C4 synchronisé et vue « Plan interactif du SI » en poupées russes par zoom progressif.',
        'Audit de cohérence déterministe et export Markdown / Mermaid à jour.',
      ],
      upstreamIds: <String>['usecases_flows_validation'],
      downstreamIds: <String>['adr_openspec'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designContextMap,
          icon: Icons.account_tree_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designArchitecturePlan,
          icon: Icons.layers_rounded,
        ),
      ],
    ),

    SolutionNodeSpec(
      id: 'reverse_backend_api',
      title: 'Importer une API existante',
      shortSubtitle:
          'Reverse API Backend · Audit technique · 5 volets pré-remplis',
      lane: SolutionPersonaLane.architect,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.settings_backup_restore_rounded,
      rect: Rect.fromLTWH(468, 884, 348, 112),
      detailedSummary:
          'Point de départ d’un backend déjà en service : un audit technique du code produit des contrats JSON, contrôlés puis importés dans le domaine applicatif de votre choix.',
      capabilities: <String>[
        'Pré-remplit les modèles et contrats, Value Objects, mappings sortants, cas d’usage et points d’entrée.',
        'Import par fichiers JSON, ou directement par votre agent IA via le serveur MCP.',
        'Choix des volets à importer et fusion avec un domaine existant ou création d’un nouveau.',
      ],
      downstreamIds: <String>['business_objects_validation'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.designReverseBackend,
          icon: Icons.settings_backup_restore_rounded,
          primary: true,
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PASSERELLE 2 (Sur la ligne pointillée Architecte ↔ Product Engineer, x = 864)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'gateway_contracts_prompts',
      title: 'Compilation Contrats → Prompts',
      shortSubtitle: 'Design → Build',
      lane: SolutionPersonaLane.engineer,
      kind: SolutionNodeKind.flowGateway,
      isAddedZone: true,
      icon: Icons.bolt_rounded,
      rect: Rect.fromLTWH(822, 514, 84, 64),
      detailedSummary:
          'Compile de manière déterministe tous les artefacts validés (JSON Schemas résolus, ADR Acceptés, 22 Design Patterns GoF, matrices TDD et conventions de stack) en instructions chirurgicales pour vos agents de code.',
      capabilities: <String>[
        'Évite le « Skill Sprawl » et la saturation de contexte : n’injecte que le contexte exact de la couche cible.',
        'Gère le mode Initial (v1) comme le mode Delta (vN → vN+1) pour préserver le code existant.',
        'Garantit la traçabilité complète Exigence → Contrat → Code → Test.',
      ],
      upstreamIds: <String>[
        'adr_openspec',
        'usecases_flows_validation',
        'frontend_bff_design',
      ],
      downstreamIds: <String>['tasks_prompts_ai'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildAgenticPrompts,
          icon: Icons.terminal_rounded,
          primary: true,
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // COLONNE 3 — PERSONA PRODUCT ENGINEER (x = 912, width = 348)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'issue_qualification',
      title: 'Backlog · Demandes · Three Amigos',
      shortSubtitle:
          'Build / Run · 7 types · Matrice Risque/Impact · Atelier multi-agents',
      lane: SolutionPersonaLane.engineer,
      kind: SolutionNodeKind.entryPoint,
      icon: Icons.inbox_rounded,
      rect: Rect.fromLTWH(912, 212, 348, 108),
      detailedSummary:
          'Point d’entrée opérationnel des tickets Build et Run : qualifiez les incidents, anomalies, évolutions et dettes, puis enrichissez ou découpez chaque brief lors d’un atelier collaboratif multi-agents « Three Amigos ».',
      capabilities: <String>[
        '7 types de demandes (Incident, Defect, Product/Tech Enhancement, Debt, Archi, AI) avec éditeur Markdown split temps réel.',
        'Vues Liste, Kanban et Matrice Impact / Complexité / Risque + pièces jointes locales.',
        'Atelier « Three Amigos » multi-agents IA (Produit, Archi, QA, Dev, sécurité…) pour challenger et découper un ticket.',
        'Passerelles directes pour escalader une issue vers un projet Spec, un ADR ou une tâche Run.',
      ],
      upstreamIds: <String>['persona_engineer', 'user_story_wizard'],
      downstreamIds: <String>['qa_shift_left', 'tasks_prompts_ai'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildBacklog,
          icon: Icons.inbox_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.runRequests,
          icon: Icons.support_agent_rounded,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'qa_shift_left',
      title: 'Scénarios de test (BDD / Gherkin & TDD)',
      shortSubtitle: 'Fixtures aux bornes · .feature FR/EN · Suites TDD Red→Green→Refactor',
      lane: SolutionPersonaLane.engineer,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.science_rounded,
      rect: Rect.fromLTWH(912, 356, 348, 108),
      detailedSummary:
          'Verrouille la qualité avant même l’écriture du code : jeux d’essais aux bornes, scénarios Gherkin exécutables et matrices TDD reliées à chaque règle de gestion RG-xxx.',
      capabilities: <String>[
        'Génération et édition de fixtures (cas nominaux, limites et cas d’erreur).',
        'Scénarios BDD `.feature` Gherkin (FR/EN) prêts pour Cucumber / Playwright / tests d’acceptation.',
        'Matrices de tests unitaires TDD (Red → Green → Refactor) injectées dans les prompts Build.',
        'Audit automatique de couverture 360° Métier + UX ↔ Tests.',
        'Import des résultats de tests (rapport JUnit XML) sur les cas TDD et scénarios BDD.',
      ],
      upstreamIds: <String>['issue_qualification'],
      downstreamIds: <String>['tasks_prompts_ai'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specQaWizard,
          icon: Icons.science_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'tasks_prompts_ai',
      title: 'Prompts pour l’IA · Technologies',
      shortSubtitle:
          'Suivi items · Stacks par couche · Prompts Hexagonaux & Delta',
      lane: SolutionPersonaLane.engineer,
      kind: SolutionNodeKind.coreStep,
      icon: Icons.construction_rounded,
      rect: Rect.fromLTWH(912, 504, 348, 130),
      detailedSummary:
          'Pilote la réalisation item par item (Conception → Validation → Code → Livraison) et génère des prompts agentiques par couche prêts pour Copilot, Claude Code ou Cursor.',
      capabilities: <String>[
        'Profils de Stacks techniques personnalisables (NestJS, Flutter Clean/Riverpod, Nuxt ou custom), avec des couches adaptées au type : backend, BFF, front web ou mobile.',
        'Prompts d’implémentation et de tests unitaires par modèle, Value Object, Use Case, Saga, port entrant/sortant et UI.',
        'Mode Delta (vN → vN+1) pour faire évoluer le code en production sans régression ni réécriture.',
        'Pont Front No-Code générant les specs par écran et repositories JSON reliés aux objets métiers.',
      ],
      upstreamIds: <String>[
        'gateway_contracts_prompts',
        'issue_qualification',
        'qa_shift_left',
      ],
      downstreamIds: <String>['run_operations'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildAgenticPrompts,
          icon: Icons.terminal_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.buildTechStacks,
          icon: Icons.layers_rounded,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'run_operations',
      title: 'Tâches récurrentes & Ishikawa IT',
      shortSubtitle: 'Tâches SRE · Diagrammes causes-effets · Env. & secrets AES-256-GCM',
      lane: SolutionPersonaLane.engineer,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.autorenew_rounded,
      rect: Rect.fromLTWH(912, 682, 348, 132),
      detailedSummary:
          'Sécurise le « Day 2 » en production : pilotage des tâches récurrentes SRE, analyse structurée des incidents par diagrammes d’Ishikawa IT et gestion chiffrée des environnements.',
      capabilities: <String>[
        'Catalogue des tâches récurrentes d’exploitation (cadence, usage, scope et actions préventives).',
        'Diagrammes d’Ishikawa IT interactifs pour capitaliser les causes racines et plans de remédiation.',
        'Gestion des environnements applicatifs avec chiffrement fort AES-256-GCM des secrets dans le coffre OS.',
        'Boucle de retour vers le backlog Run/Build pour transformer les incidents en améliorations durables.',
      ],
      upstreamIds: <String>['tasks_prompts_ai'],
      downstreamIds: <String>['issue_qualification'],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.runRecurringTasks,
          icon: Icons.autorenew_rounded,
          primary: true,
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // SOCLE TRANSVERSE (y = 1164 et 1302, 2 rangées de 3 zones couvrant tout le cycle)
    // -------------------------------------------------------------------------
    SolutionNodeSpec(
      id: 'transverse_agents_mcp',
      title: '+20 Agents IA & Connexion aux agents IA',
      shortSubtitle:
          'Serveur MCP · Multi-LLM Cloud & Locaux (Gemini, Claude, OpenAI, Strata, Ollama…)',
      lane: SolutionPersonaLane.transverse,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.psychology_outlined,
      rect: Rect.fromLTWH(24, 1164, 396, 116),
      detailedSummary:
          'Chaque atelier embarque un agent IA expert adossé à des outils internes déterministes (introspection SI, audits, simulateurs) et compatible Cloud comme LLM locaux air-gap.',
      capabilities: <String>[
        'Agents spécialisés par discipline (Product Strategist, Domain Modeler, Context Mapper, ADR Architect, FinOps, SRE…).',
        'Outils déterministes auditables, exposés à vos propres agents par le serveur MCP local (vérification de cohérence, calculs PERT/TCO, pilotage d’écran live).',
        'Question globale transverse sur l’ensemble du workspace (projets, domaines, ADR, glossaire).',
        'Liberté Multi-LLM totale : Gemini, Claude API/CLI, OpenAI, Strata, Ollama, llama.cpp, LM Studio, vLLM.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.globalQuestion,
          icon: Icons.question_answer_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.mcpServer,
          icon: Icons.cable_rounded,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'transverse_local_git',
      title: '100 % Local-First & Git-Native',
      shortSubtitle: 'Fichiers unitaires sous Git · Branches · Diffs lisibles · Pull Requests',
      lane: SolutionPersonaLane.transverse,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.commit_rounded,
      rect: Rect.fromLTWH(442, 1164, 396, 116),
      detailedSummary:
          'Zéro verrouillage cloud propriétaire : chaque terme, objet métier, ADR, écran ou ticket est un fichier propre dans votre dépôt Git, prêt pour la revue en Pull Request.',
      capabilities: <String>[
        'Workspace Git intégré directement dans l’application (statut, diff, commits, branches).',
        'Interopérabilité et réversibilité totales : Markdown, HTML5 autonome, JSON Schema, OpenAPI, AsyncAPI, Gherkin, MADR, CSV.',
        'Confidentialité Enterprise : aucune donnée envoyée hors du fournisseur LLM que vous choisissez.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.gitWorkspace,
          icon: Icons.commit_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'transverse_prism_ui',
      title: 'Prisme Multi-Rôles & IHM Visuelle Dédiée',
      shortSubtitle: 'Product / Architect / Dev × Light / Normal / Expert · Visibilité par page',
      lane: SolutionPersonaLane.transverse,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.tune_rounded,
      rect: Rect.fromLTWH(860, 1164, 400, 116),
      detailedSummary:
          'Contrairement aux flux CLI/Markdown linéaires, l’IHM dédiée rend la complexité immédiatement pilotable tout en adaptant chaque écran au rôle et au niveau d’information voulu.',
      capabilities: <String>[
        'Prisme temps réel : Rôle (Product / Architect / Dev) × Maîtrise (Intermédiaire / Expert) × Richesse (Light / Normal / Expert).',
        'Visibilité fine personnalisable notion par notion sur chaque écran.',
        'Outils visuels impossibles en terminal : Arbre JSON Schema, Event Storming, Context Map, Plan zoomable, Diff 3-voies et Ishikawa.',
      ],
    ),
    SolutionNodeSpec(
      id: 'transverse_collab_workshops',
      title: 'Party Mode & Élicitation avancée',
      shortSubtitle:
          'Table ronde multi-agents · Lentilles critiques · Dans presque tous les ateliers',
      lane: SolutionPersonaLane.transverse,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.groups_outlined,
      rect: Rect.fromLTWH(24, 1302, 396, 116),
      detailedSummary:
          'Deux modes collaboratifs, lancés depuis le chat des ateliers, pour confronter un livrable à plusieurs points de vue avant de le valider.',
      capabilities: <String>[
        'Party Mode : plusieurs personas IA débattent du sujet, puis un facilitateur en fait la synthèse.',
        'Élicitation avancée : challenge par lentilles (Red Team, Pre-Mortem, cas limites, sécurité, 5 Pourquoi…).',
        'Constats et actions priorisés, que vous choisissez de transmettre à l’agent de l’atelier.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specWizard,
          icon: Icons.groups_outlined,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'transverse_moderation',
      title: 'Modération & Reste à faire',
      shortSubtitle:
          'Provenance des éléments · Validation humaine · Décisions en attente',
      lane: SolutionPersonaLane.transverse,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.rule_rounded,
      rect: Rect.fromLTWH(442, 1302, 396, 116),
      detailedSummary:
          'Garde l’humain aux commandes : les éléments ajoutés ou modifiés par l’IA ou par un import sont signalés pour relecture, et le travail restant est réuni sur une seule page.',
      capabilities: <String>[
        'Provenance affichée sur les éléments suivis : IA, Reverse Spec ou Reverse Design.',
        'Relecture des éléments signalés dans les ateliers concernés.',
        'Page « Reste à faire » : décisions à prendre, éléments à compléter et remarques du projet.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specRemainingWork,
          icon: Icons.checklist_rounded,
          primary: true,
        ),
      ],
    ),
    SolutionNodeSpec(
      id: 'transverse_si_impact',
      title: 'Impact sur le SI',
      shortSubtitle:
          'Impacts consolidés · Similitudes · Risques · Recherche multi-projets',
      lane: SolutionPersonaLane.transverse,
      kind: SolutionNodeKind.addedZone,
      isAddedZone: true,
      icon: Icons.radar_rounded,
      rect: Rect.fromLTWH(860, 1302, 400, 116),
      detailedSummary:
          'Réunit les impacts identifiés dans toutes les Features du projet pour arbitrer leurs effets sur le système d’information.',
      capabilities: <String>[
        'Actifs impactés, similitudes d’architecture et risques, regroupés par actif du SI.',
        'Arbitrage rapide (valider ou écarter) et accès direct à la Feature d’origine.',
        'Recherche multi-projets pour retrouver les projets proches ou touchant le même domaine.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specSiImpact,
          icon: Icons.radar_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          destination: SpecForgeSolutionDestination.specProjectSearch,
          icon: Icons.manage_search_rounded,
        ),
      ],
    ),
  ];

  /// Liaisons orientées reliant les blocs du schéma (reprises du croquis + flux ajoutés).
  static const List<SolutionEdgeSpec> edges = <SolutionEdgeSpec>[
    // Colonne 1 — Product
    SolutionEdgeSpec(
      fromId: 'persona_product',
      toId: 'enterprise_refs',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'enterprise_refs',
      toId: 'major_project',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'major_project',
      toId: 'spec_process',
      curveBend: -12,
    ),
    SolutionEdgeSpec(
      fromId: 'reverse_spec',
      toId: 'spec_process',
      fromSide: SolutionAnchorSide.top,
      toSide: SolutionAnchorSide.bottom,
      fromOffset: -0.18,
      toOffset: -0.18,
      curveBend: -8,
    ),
    SolutionEdgeSpec(
      fromId: 'spec_process',
      toId: 'ux_workshops',
      fromSide: SolutionAnchorSide.left,
      toSide: SolutionAnchorSide.left,
      fromOffset: 0.25,
      toOffset: -0.1,
      isAddedFlow: true,
      curveBend: -22,
    ),
    SolutionEdgeSpec(
      fromId: 'ux_workshops',
      toId: 'product_interactive_mockups',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'spec_process',
      toId: 'product_interactive_mockups',
      fromSide: SolutionAnchorSide.left,
      toSide: SolutionAnchorSide.left,
      fromOffset: 0.35,
      toOffset: 0.0,
      isAddedFlow: true,
      curveBend: -22,
    ),
    SolutionEdgeSpec(
      fromId: 'product_interactive_mockups',
      toId: 'audit_finops',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'audit_finops',
      toId: 'user_story_wizard',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'product_interactive_mockups',
      toId: 'frontend_bff_design',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      fromOffset: -0.15,
      toOffset: 0.2,
      isAddedFlow: true,
    ),

    // Flux Colonne 1 → Passerelle Promotion → Colonne 2
    SolutionEdgeSpec(
      fromId: 'spec_process',
      toId: 'gateway_promotion',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      fromOffset: 0.15,
      toOffset: -0.22,
    ),
    SolutionEdgeSpec(
      fromId: 'reverse_spec',
      toId: 'gateway_promotion',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      fromOffset: -0.1,
      toOffset: 0.22,
    ),
    SolutionEdgeSpec(
      fromId: 'gateway_promotion',
      toId: 'business_objects_validation',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      toOffset: 0.12,
    ),

    // Colonne 2 — Architecte
    SolutionEdgeSpec(
      fromId: 'persona_architect',
      toId: 'adr_openspec',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'adr_openspec',
      toId: 'business_objects_validation',
      curveBend: 10,
    ),
    SolutionEdgeSpec(
      fromId: 'business_objects_validation',
      toId: 'usecases_flows_validation',
      curveBend: -14,
    ),
    SolutionEdgeSpec(
      fromId: 'usecases_flows_validation',
      toId: 'frontend_bff_design',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'ux_workshops',
      toId: 'frontend_bff_design',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'frontend_bff_design',
      toId: 'cartography_urbanisation',
      isAddedFlow: true,
    ),

    SolutionEdgeSpec(
      fromId: 'reverse_backend_api',
      toId: 'business_objects_validation',
      fromSide: SolutionAnchorSide.left,
      toSide: SolutionAnchorSide.left,
      toOffset: 0.35,
      isAddedFlow: true,
      curveBend: -20,
    ),

    // Flux Colonne 2 → Passerelle Contrats → Colonne 3
    SolutionEdgeSpec(
      fromId: 'usecases_flows_validation',
      toId: 'gateway_contracts_prompts',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      fromOffset: 0.15,
      toOffset: -0.2,
    ),
    SolutionEdgeSpec(
      fromId: 'frontend_bff_design',
      toId: 'gateway_contracts_prompts',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      fromOffset: -0.15,
      toOffset: 0.2,
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'gateway_contracts_prompts',
      toId: 'tasks_prompts_ai',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.left,
      toOffset: -0.1,
    ),

    // Colonne 3 — Product Engineer
    SolutionEdgeSpec(
      fromId: 'persona_engineer',
      toId: 'issue_qualification',
      curveBend: 10,
    ),
    SolutionEdgeSpec(
      fromId: 'issue_qualification',
      toId: 'qa_shift_left',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'qa_shift_left',
      toId: 'tasks_prompts_ai',
      isAddedFlow: true,
    ),
    SolutionEdgeSpec(
      fromId: 'issue_qualification',
      toId: 'tasks_prompts_ai',
      fromSide: SolutionAnchorSide.right,
      toSide: SolutionAnchorSide.right,
      fromOffset: 0.2,
      toOffset: -0.2,
      curveBend: 22,
    ),
    SolutionEdgeSpec(
      fromId: 'tasks_prompts_ai',
      toId: 'run_operations',
      isAddedFlow: true,
    ),
  ];

  /// Index rapide des nœuds par identifiant.
  static final Map<String, SolutionNodeSpec> byId =
      Map<String, SolutionNodeSpec>.unmodifiable({
        for (final node in nodes) node.id: node,
      });

  /// Retourne le nœud d'identifiant [id], ou `null` s'il n'existe pas.
  static SolutionNodeSpec? findById(String id) => byId[id];

  /// Retourne l'ensemble des identifiants directement reliés à [nodeId]
  /// (y compris [nodeId] lui-même) via [edges].
  static Set<String> connectedNodeIds(String nodeId) {
    final result = <String>{nodeId};
    for (final edge in edges) {
      if (edge.fromId == nodeId) result.add(edge.toId);
      if (edge.toId == nodeId) result.add(edge.fromId);
    }
    return result;
  }
}

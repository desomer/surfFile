/// Modèles immuables et catalogue exhaustif des blocs et flux du schéma
/// interactif « Vue d’ensemble » de `SpecForge` ([OverviewNodeCategory],
/// [OverviewEdgeStyle], [OverviewNodeSpec], [OverviewEdgeSpec],
/// [SpecForgeOverviewCatalog]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Catégorie visuelle et architecturale d'un bloc du schéma « Vue d’ensemble ».
enum OverviewNodeCategory {
  /// Atelier IA augmenté / interaction conversationnelle (pilules orange).
  aiWorkshop(
    id: 'ai_workshop',
    label: 'Ateliers & Dialogue IA',
    icon: Icons.auto_awesome_rounded,
  ),

  /// Connecteur MCP (serveur local SpecForge ou pastilles MCP externes).
  mcpConnector(
    id: 'mcp_connector',
    label: 'Connecteur MCP',
    icon: Icons.cable_rounded,
  ),

  /// Module cœur interne de l'application Desktop SpecForge (blocs ambrés).
  coreModule(
    id: 'core_module',
    label: 'Cœur SpecForge',
    icon: Icons.widgets_outlined,
  ),

  /// Stockage local hybride (SQLite FTS5 + Vecteurs) ou persistance Git-Native.
  storage(
    id: 'storage',
    label: 'Index & Persistance Git',
    icon: Icons.storage_rounded,
  ),

  /// Outil externe, agent IA ou dépôt de code source.
  externalActor(
    id: 'external_actor',
    label: 'Écosystème externe',
    icon: Icons.hub_outlined,
  );

  const OverviewNodeCategory({
    required this.id,
    required this.label,
    required this.icon,
  });

  /// Identifiant technique stable de la catégorie.
  final String id;

  /// Libellé court affiché dans les badges et la légende.
  final String label;

  /// Icône associée à la catégorie.
  final IconData icon;
}

/// Style de tracé d'une flèche entre deux blocs du schéma « Vue d’ensemble ».
enum OverviewEdgeStyle {
  /// Flux principal continu (trait plein).
  solid,

  /// Flux secondaire ou lecture locale directe en lecture seule (pointillés).
  dashed,
}

/// Spécification immuable d'un bloc interactif du schéma « Vue d’ensemble ».
@immutable
class OverviewNodeSpec {
  /// Crée une fiche de bloc pour le schéma « Vue d’ensemble ».
  const OverviewNodeSpec({
    required this.id,
    required this.title,
    required this.shortSubtitle,
    required this.category,
    required this.icon,
    required this.rect,
    required this.detailedSummary,
    required this.capabilities,
    this.isPill = false,
    this.isDashed = false,
    this.isVertical = false,
    this.showExternalMcpBadge = false,
    this.technicalNote,
    this.actions = const <SolutionQuickAction>[],
  });

  /// Identifiant unique et stable du bloc.
  final String id;

  /// Titre affiché dans le bloc et dans sa carte d'explication.
  final String title;

  /// Sous-titre synthétique affiché sous le titre (ou dans la barre verticale).
  final String shortSubtitle;

  /// Catégorie visuelle et architecturale du bloc.
  final OverviewNodeCategory category;

  /// Icône représentative du bloc.
  final IconData icon;

  /// Emprise géométrique sur le canevas logique (`1140 × 900`).
  final Rect rect;

  /// Explication fonctionnelle et technique détaillée en français au survol.
  final String detailedSummary;

  /// Points clés concrets implémentés dans `SpecForge`.
  final List<String> capabilities;

  /// Affiche le bloc sous forme de pilule arrondie (bandeaux IA & MCP).
  final bool isPill;

  /// Affiche une bordure en pointillés (agents externes).
  final bool isDashed;

  /// Adapte la mise en page pour les barres verticales étroites.
  final bool isVertical;

  /// Affiche une pastille `MCP` sur la bordure inférieure (Miro, IcePanel).
  final bool showExternalMcpBadge;

  /// Précision technique ou de gouvernance mise en encadré dans la fiche.
  final String? technicalNote;

  /// Raccourcis cliquables vers les écrans réels de `SpecForgeShell`.
  final List<SolutionQuickAction> actions;
}

/// Spécification immuable d'une flèche reliant deux blocs du schéma.
@immutable
class OverviewEdgeSpec {
  /// Crée une connexion orientée ou bidirectionnelle entre [fromId] et [toId].
  const OverviewEdgeSpec({
    required this.id,
    required this.fromId,
    required this.toId,
    required this.fromAlignment,
    required this.toAlignment,
    this.bidirectional = false,
    this.style = OverviewEdgeStyle.solid,
    this.label,
    this.curveBend = 0.0,
    this.controlPoints = const <Offset>[],
  });

  /// Identifiant unique de la flèche.
  final String id;

  /// Identifiant du bloc source.
  final String fromId;

  /// Identifiant du bloc cible.
  final String toId;

  /// Point d'ancrage normalisé (`-1..1`) sur la bordure du bloc source.
  final Alignment fromAlignment;

  /// Point d'ancrage normalisé (`-1..1`) sur la bordure du bloc cible.
  final Alignment toAlignment;

  /// Dessine une pointe de flèche aux deux extrémités si `true`.
  final bool bidirectional;

  /// Style du trait (plein ou pointillé).
  final OverviewEdgeStyle style;

  /// Étiquette courte optionnelle affichée près du milieu de la flèche.
  final String? label;

  /// Courbure latérale légère lorsque [controlPoints] est vide.
  final double curveBend;

  /// Points de passage intermédiaires explicites sur le canevas logique.
  final List<Offset> controlPoints;
}

/// Catalogue exhaustif des blocs, cadres, flèches et explications en français
/// du schéma « Vue d’ensemble » de `SpecForge`.
abstract final class SpecForgeOverviewCatalog {
  /// Largeur nominale du canevas logique.
  static const double canvasWidth = 1140.0;

  /// Hauteur nominale du canevas logique.
  static const double canvasHeight = 812.0;

  /// Rectangle du cadre pointillé principal `Native IA Desktop App`.
  static const Rect desktopAppFrameRect = Rect.fromLTWH(36, 200, 904, 412);

  /// Emprise du cylindre visuel `Git` accolé au stockage Git-Native.
  static const Rect gitCylinderRect = Rect.fromLTWH(1068, 376, 52, 88);

  /// Liste ordonnée de tous les blocs interactifs du schéma.
  static const List<OverviewNodeSpec> nodes = <OverviewNodeSpec>[
    // ── Écosystème externe haut : Miro · IcePanel & Orchestrateur Agent ──
    OverviewNodeSpec(
      id: 'miro_icepanel',
      title: 'Miro · IcePanel',
      shortSubtitle: 'Tableaux, ateliers & cartographie C4 externes',
      category: OverviewNodeCategory.externalActor,
      icon: Icons.layers_outlined,
      rect: Rect.fromLTWH(354, 14, 284, 54),
      showExternalMcpBadge: true,
      detailedSummary:
          'Outils externes de collaboration visuelle (Miro) et de modélisation C4 (IcePanel) disposant chacun de leur propre serveur MCP. SpecForge intègre nativement l’Event Storming, l’Example Mapping et sa vue « Plan façon IcePanel » en poupées russes zoomables, tout en permettant à un agent IA externe de projeter ou synchroniser votre source de vérité vers Miro ou IcePanel si vos équipes les utilisent encore.',
      capabilities: <String>[
        'Aucune dépendance obligatoire : ateliers visuels (Event Storming, Example Mapping) et vue Plan façon IcePanel sont natifs dans SpecForge.',
        'Connexion indirecte via « Your favorite Agent » agissant comme client MCP des serveurs SpecForge, Miro et IcePanel.',
        'Publication de la cartographie C4, Context Map, Event Storming et parcours UX sans double saisie manuelle.',
      ],
      technicalNote:
          'Flux MCP actuel : SpecForge expose un serveur MCP lecture seule par défaut ; l’agent lit SpecForge puis publie vers Miro / IcePanel (un import inverse nécessite des outils d’écriture ou une écriture dans les fichiers Git du workspace).',
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir le Plan interactif du SI',
          destination: SpecForgeSolutionDestination.designArchitecturePlan,
          icon: Icons.account_tree_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Serveur MCP local',
          destination: SpecForgeSolutionDestination.mcpServer,
          icon: Icons.cable_rounded,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'top_agent',
      title: 'Your favorite Agent',
      shortSubtitle: 'Orchestrateur MCP · Claude, Copilot, Cursor…',
      category: OverviewNodeCategory.externalActor,
      icon: Icons.smart_toy_outlined,
      rect: Rect.fromLTWH(360, 102, 272, 54),
      isDashed: true,
      detailedSummary:
          'Agent IA externe de votre choix (Claude Code, VS Code / GitHub Copilot, Cursor, OpenCode ou client MCP HTTP/SSE) jouant le rôle de client orchestrateur entre les serveurs MCP de SpecForge, Miro et IcePanel.',
      capabilities: <String>[
        'Interroge simultanément le serveur MCP local de SpecForge et les serveurs MCP tiers (Miro, IcePanel).',
        'Récupère la source de vérité vivante (Context Map, C4, Event Storming, ADR, domaines, recherche SQLite hybride).',
        'Publie des vues de restitution ou prépare des propositions d’évolution contrôlées.',
      ],
      technicalNote:
          'Convention MCP : c’est toujours l’agent qui initie les appels vers chaque serveur MCP (SpecForge, Miro, IcePanel).',
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Extraits de config MCP',
          destination: SpecForgeSolutionDestination.mcpServer,
          icon: Icons.integration_instructions_outlined,
          primary: true,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'mcp_top',
      title: 'MCP Connector',
      shortSubtitle: 'Serveur MCP local · 127.0.0.1:3847',
      category: OverviewNodeCategory.mcpConnector,
      icon: Icons.cable_rounded,
      rect: Rect.fromLTWH(396, 178, 200, 44),
      isPill: true,
      detailedSummary:
          'Serveur MCP (Model Context Protocol) embarqué dans l’application Desktop sur 127.0.0.1 (transports Streamable HTTP /mcp et HTTP+SSE /sse). Il expose de façon gouvernée et auditable les outils d’introspection, de recherche hybride et d’architecture aux agents externes.',
      capabilities: <String>[
        'Écoute uniquement en loopback local (127.0.0.1) avec protection DNS rebinding et token Bearer optionnel.',
        'Mode lecture seule activé par défaut (allowMutatingTools = false) pour protéger le référentiel.',
        'Mutations ciblées activables à la demande + journal d’appels temps réel inspectable.',
      ],
      technicalNote:
          'Les deux pastilles « MCP Connector » (haut et bas) représentent le même serveur MCP local utilisé par deux profils d’agents : Architecture/Ateliers en haut et Build Agent en bas.',
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir l’onglet MCP',
          destination: SpecForgeSolutionDestination.mcpServer,
          icon: Icons.cable_rounded,
          primary: true,
        ),
      ],
    ),

    // ── Bandeau supérieur interne : Ateliers IA augmentés & Dialogue ──
    OverviewNodeSpec(
      id: 'visual_workshop',
      title: 'Visual Moderate IA Augmented Workshop',
      shortSubtitle:
          'Wizards guidés · Modération · Party Mode · Advanced Elicitation · Three Amigos',
      category: OverviewNodeCategory.aiWorkshop,
      icon: Icons.workspaces_outline,
      rect: Rect.fromLTWH(60, 232, 520, 46),
      isPill: true,
      detailedSummary:
          'Moteur d’ateliers visuels augmentés par plus de 20 agents IA spécialisés et 56 outils internes déterministes. Chaque atelier associe vos experts humains, un facilitateur IA calibré sur votre Prisme (Product / Architect / Dev) et des jalons de modération explicites avant toute écriture durable.',
      capabilities: <String>[
        'Modération humaine sur les propositions IA, complétée par le Party Mode (table ronde multi-personas).',
        'Advanced Elicitation par lentilles critiques pour débusquer les angles morts et hypothèses implicites.',
        'Atelier Three Amigos (Product, Dev, QA) intégré sur les User Stories et demandes du backlog.',
        'Multi-LLM au choix : Gemini, Claude (API & CLI), OpenAI ou serveurs locaux (Strata, Ollama, llama.cpp, LM Studio, vLLM).',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir le Wizard Spec',
          destination: SpecForgeSolutionDestination.specWizard,
          icon: Icons.auto_awesome_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Backlog & Three Amigos',
          destination: SpecForgeSolutionDestination.buildBacklog,
          icon: Icons.groups_outlined,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'ia_knowledge_dialog',
      title: 'IA Knowledge Dialog',
      shortSubtitle: 'Question globale SI · Recherche sémantique',
      category: OverviewNodeCategory.aiWorkshop,
      icon: Icons.forum_outlined,
      rect: Rect.fromLTWH(598, 232, 236, 46),
      isPill: true,
      detailedSummary:
          'Dialogue IA transverse sur l’ensemble de la connaissance du workspace. Posez des questions en langage naturel sur vos projets, règles RG-xxx, objets métier, domaines Design, ADR et briefs — alimenté en temps réel par la recherche hybride SQLite et les outils d’introspection.',
      capabilities: <String>[
        'Onglet « Question » : réponses sourcées, synthèses Markdown et diagrammes Mermaid à la demande.',
        'Recherche IA multi-projets croisant lexique, exigences, règles de gestion, ADR et contrats.',
        'Adaptation automatique du niveau de détail selon votre Prisme (Product, Architect ou Dev).',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir Question globale',
          destination: SpecForgeSolutionDestination.globalQuestion,
          icon: Icons.forum_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Recherche multi-projets',
          destination: SpecForgeSolutionDestination.specProjectSearch,
          icon: Icons.manage_search_rounded,
        ),
      ],
    ),

    // ── Colonne gauche interne : Projects Discovery & Change Proposal ──
    OverviewNodeSpec(
      id: 'projects_discovery',
      title: 'Projects Discovery',
      shortSubtitle:
          'Initiatives & Features\nWizard Spec 9 étapes\nUX & No-Code\nQA BDD/TDD\nAudit 360° Go/No-Go',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.lightbulb_outline_rounded,
      rect: Rect.fromLTWH(60, 290, 160, 224),
      detailedSummary:
          'Espace complet de découverte produit et de cadrage fonctionnel : de l’idée brute (ou d’un brief Word/Excel/PDF) jusqu’aux spécifications vérifiées, parcours UX, prototypes No-Code SuperDesigner, scénarios Gherkin/TDD et verdict objectif Go / No-Go.',
      capabilities: <String>[
        'Découpage Portfolio en Initiatives & Features (FEAT) avec documentation consolidée par jalon.',
        'Wizard Spec : Lexique, Vision, Exigences MoSCoW, Event Storming plein écran, Objets JSON Schema, Example Mapping et Règles RG-xxx.',
        'Wizards aval intégrés : UX & Parcours (pont No-Code SuperDesigner) et QA (Fixtures, Gherkin BDD & suites TDD).',
        'Audit Projet 360° (/100) détectant les écarts inter-étapes, inter-features et dérives avec le Design.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Projets & Évolutions',
          destination: SpecForgeSolutionDestination.specProjects,
          icon: Icons.folder_open_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Audit Projet 360°',
          destination: SpecForgeSolutionDestination.specProjectAudit,
          icon: Icons.fact_check_outlined,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'change_proposal',
      title: 'Change Proposal',
      shortSubtitle: 'Backlog · User Stories · Run',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.assignment_outlined,
      rect: Rect.fromLTWH(60, 524, 160, 72),
      detailedSummary:
          'Sas structuré de qualification des évolutions, anomalies et demandes Run. Transforme vos Features validées en User Stories découpées (SPIDR / INVEST), arbitre l’impact business/technique et alimente les backlogs Build et Run sans doublon.',
      capabilities: <String>[
        'Wizard User Stories (SPIDR / INVEST) à 100 % de couverture vers le backlog Build.',
        'Triage unifié sur 7 types (Incident, Defect, Product/Tech Enhancement, Debt, Archi, AI) en Kanban ou matrice.',
        'Passerelles directes vers les ateliers Three Amigos, la création d’ADR et les tâches récurrentes / Ishikawa IT.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Backlog de Build',
          destination: SpecForgeSolutionDestination.buildBacklog,
          icon: Icons.inbox_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Wizard User Stories',
          destination: SpecForgeSolutionDestination.specUserStoryWizard,
          icon: Icons.auto_stories_outlined,
        ),
      ],
    ),

    // ── Colonne centre-gauche : ADR, Impact, Project Cost, Change by Spec ──
    OverviewNodeSpec(
      id: 'adr',
      title: 'ADR',
      shortSubtitle: 'Registre MADR actif',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.gavel_rounded,
      rect: Rect.fromLTWH(296, 290, 156, 54),
      detailedSummary:
          'Registre d’Architecture Decision Records au format MADR piloté par un architecte IA dédié. Les ADR au statut « Accepté » ne dorment pas dans un wiki : ils sont injectés directement dans les analyses d’impact, les Use Cases et les prompts de génération de code.',
      capabilities: <String>[
        'Cycle de vie complet (Proposé, Accepté, Obsolète, Remplacé) versionné fichier par fichier sous Git.',
        'Détection sémantique automatique des ADR applicables à une nouvelle Feature via SQLite hybride.',
        'Injection déterministe des décisions verrouillées dans tous les prompts Build Hexagonaux.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir les ADR',
          destination: SpecForgeSolutionDestination.designAdr,
          icon: Icons.gavel_rounded,
          primary: true,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'impact_discovery',
      title: 'Impact Discovery',
      shortSubtitle: 'Impact SI · Similitudes & risques',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.radar_rounded,
      rect: Rect.fromLTWH(238, 354, 214, 98),
      detailedSummary:
          'Moteur d’analyse d’impact transverse sur le Système d’Information. Croise chaque Feature avec les domaines, services, contrats, objets métier et ADR existants — en combinant analyse structurelle et recherche sémantique hybride SQLite.',
      capabilities: <String>[
        'Détection des actifs SI impactés, risques de régression et conflits de règles métier.',
        'Repérage de similitudes d’architecture et d’ADR applicables même sans mot-clé identique.',
        'Vue consolidée « Impact sur le SI » avec arbitrage rapide (Valider / Écarter) et passage direct au chiffrage.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Impact sur le SI',
          destination: SpecForgeSolutionDestination.specSiImpact,
          icon: Icons.radar_rounded,
          primary: true,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'project_cost',
      title: 'Project Cost',
      shortSubtitle: 'FinOps PERT · OPEX · TCO 1–5 ans',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.euro_rounded,
      rect: Rect.fromLTWH(238, 462, 200, 54),
      detailedSummary:
          'Atelier FinOps de chiffrage budgétaire relié au périmètre réel du projet et à la grille TJM d’entreprise. Évalue CAPEX, OPEX Run (Cloud, licences, API LLM), provisions risques et gains de vélocité IA avant comité d’investissement.',
      capabilities: <String>[
        'WBS PERT 3 points (Optimiste / Probable / Pessimiste) pré-alimenté depuis les Features et impacts.',
        'Simulation « what-if », coûts récurrents Run et projection TCO complète à 1, 3 et 5 ans.',
        'Exports CSV, Markdown et dossiers de chiffrage auditables sous Git.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Estimation de coût IT',
          destination: SpecForgeSolutionDestination.specCostWizard,
          icon: Icons.calculate_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Grille TJM',
          destination: SpecForgeSolutionDestination.specEnterpriseRates,
          icon: Icons.table_chart_outlined,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'change_by_spec',
      title: 'Change by spec Management',
      shortSubtitle: 'OpenSpec · Prompts Hexagonaux & Delta',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.terminal_rounded,
      rect: Rect.fromLTWH(238, 524, 214, 72),
      detailedSummary:
          'Compilateur de spécifications vers l’exécution agentique. SpecForge ne modifie pas directement votre code source : il produit des livrables déterministes (OpenSpec specs/, prompts d’Architecture Hexagonale sur 9 couches et modes Delta vN → vN+1) exécutés par votre Build Agent.',
      capabilities: <String>[
        'Dossier technique & export OpenSpec (specs/ : domains, use-cases, infrastructure, architecture).',
        'Prompts Hexagonaux paramétrés par stack (NestJS, Flutter, Nuxt…) injectant ADR, TDD et 22 Design Patterns GoF.',
        'Merge 3-voies, SemVer d’impact et Prompts Delta (vN → vN+1) pour faire évoluer sans régression.',
      ],
      technicalNote:
          'Séparation nette des responsabilités : SpecForge gouverne et compile la spécification ; « Your favorite Build Agent » applique les changements dans les dépôts sources.',
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Prompts agentiques',
          destination: SpecForgeSolutionDestination.buildAgenticPrompts,
          icon: Icons.terminal_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Dossier & OpenSpec',
          destination: SpecForgeSolutionDestination.designOpenSpec,
          icon: Icons.description_outlined,
        ),
      ],
    ),

    // ── Colonne centre-droite : Architect Hub, Domains Repo, Reverse Spec ──
    OverviewNodeSpec(
      id: 'architect_hub',
      title: 'Architect Hub',
      shortSubtitle:
          'Capability Map · Context Map · C4 · Plan façon IcePanel · Glossaire',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.architecture_rounded,
      rect: Rect.fromLTWH(470, 290, 364, 106),
      detailedSummary:
          'Poste d’urbanisme SI et d’architecture d’entreprise vivant. Unifie cartographie métier (Capabilities L1/L2, Value Streams), découpage DDD (Bounded Contexts, Context Map), vues C4, Plan zoomable en poupées russes « façon IcePanel » et gouvernance du vocabulaire.',
      capabilities: <String>[
        'Vue Plan interactive en poupées russes (Domaines → Bounded Contexts → Applicatifs → Modèles).',
        'Audits déterministes de cohérence Context Map, C4 et anti-synonymes toxiques (Glossaire & Dictionnaire technique).',
        'Synchronisation continue avec le catalogue des applicatifs, environnements et secrets chiffrés AES-256-GCM.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Urbanisation & Context Map',
          destination: SpecForgeSolutionDestination.designContextMap,
          icon: Icons.map_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Plan interactif du SI',
          destination: SpecForgeSolutionDestination.designArchitecturePlan,
          icon: Icons.layers_outlined,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'domains_spec_repo',
      title: 'Domains Spec Repository',
      shortSubtitle:
          'Modèles & Contrats DSL · Couche Domain · VO · Sagas · Inbound/Outbound · Front',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.schema_outlined,
      rect: Rect.fromLTWH(470, 406, 364, 108),
      detailedSummary:
          'Référentiel typé et versionné de tous vos domaines applicatifs (Backend, Frontend et BFF). Aligne strictement les nommages et contrats depuis les objets métier jusqu’aux APIs OpenAPI, événements AsyncAPI, Sagas et écrans UI en architecture polyrepo.',
      capabilities: <String>[
        'Modèles & Contrats (DSL YAML Light + JSON Schema Draft 2020-12) et Couche Domain Hexagonale à 7 onglets.',
        'Catalogue des Value Objects, Use Cases CQRS, Sagas avec compensations et 22 Design Patterns GoF.',
        'Mapping sortant (clients REST/AsyncAPI & ACL), Points d’entrée entrants et conception Frontend / Design System.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Modèles & Contrats',
          destination: SpecForgeSolutionDestination.designModelsContracts,
          icon: Icons.schema_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Use Cases & Sagas',
          destination: SpecForgeSolutionDestination.designUsecaseOrchestration,
          icon: Icons.alt_route_rounded,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'reverse_spec',
      title: 'Reverse Spec + Reverse Outbound / Inbound',
      shortSubtitle:
          'Audit métier Bounded Contexts · Reverse Backend 5 assistants',
      category: OverviewNodeCategory.coreModule,
      icon: Icons.history_edu_outlined,
      rect: Rect.fromLTWH(470, 524, 364, 72),
      detailedSummary:
          'Double chaîne de rétro-ingénierie assistée par IA pour reprendre en main un patrimoine existant (Brownfield / Legacy). SpecForge génère des prompts d’audit multi-fichiers exécutés par votre Build Agent sur vos dépôts sources, puis importe et fusionne intelligemment les bundles JSON.',
      capabilities: <String>[
        'Reverse Spec : reconstitue Bounded Contexts, Context Map, objets métier, règles RG-xxx et scénarios BDD sourcés.',
        'Reverse Design Backend : pré-remplit les 5 assistants (Value Objects, Modèles/Contrats, Mapping Outbound, Use Cases/Sagas et Endpoints Inbound).',
        'Fusion intelligente non destructive avec détection de conflits et choix du domaine cible.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Reverse Spec',
          destination: SpecForgeSolutionDestination.specReverseSpec,
          icon: Icons.history_edu_outlined,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Reverse Design Backend',
          destination: SpecForgeSolutionDestination.designReverseBackend,
          icon: Icons.api_rounded,
        ),
      ],
    ),

    // ── Barre verticale droite interne : SQLite Hybride ──
    OverviewNodeSpec(
      id: 'local_sqlite_hybrid',
      title: 'Local SQLite Hybrid',
      shortSubtitle: 'FTS5 + Vector RRF',
      category: OverviewNodeCategory.storage,
      icon: Icons.troubleshoot_rounded,
      rect: Rect.fromLTWH(852, 290, 72, 306),
      isVertical: true,
      detailedSummary:
          'Index local embarqué dans .local/search_index.sqlite (ignoré par Git) combinant recherche plein texte SQLite FTS5 (BM25 + normalisation des accents) et couche vectorielle Float32List BLOB avec fusion RRF (Reciprocal Rank Fusion) exécutée en Isolate.',
      capabilities: <String>[
        'Mise à jour incrémentale par empreinte de contenu sur projets, briefs, domaines, VO, ADR, glossaire et Run.',
        'Préserve la précision exacte sur les codes (RG-042, EXF-012, ADR-004) tout en révélant la proximité sémantique.',
        'Alimente la recherche multi-projets, l’Impact Discovery, la déduplication/synonymes et les outils MCP sémantiques.',
        'Repli 100 % hors-ligne sur FTS5 seul et garde de souveraineté locale pour les embeddings (ex. Ollama / llama.cpp).',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Recherche sémantique',
          destination: SpecForgeSolutionDestination.specProjectSearch,
          icon: Icons.manage_search_rounded,
          primary: true,
        ),
      ],
    ),

    // ── Zone droite externe : Stockage Git-Native & Traçabilité ──
    OverviewNodeSpec(
      id: 'git_traceability',
      title: 'Git-Native Storage',
      shortSubtitle: 'Traçabilité\nBranches, diffs\n& PR via votre\nforge Git',
      category: OverviewNodeCategory.storage,
      icon: Icons.commit_rounded,
      rect: Rect.fromLTWH(934, 282, 152, 276),
      detailedSummary:
          'Stockage 100 % Local-First et Git-Native fichier-par-entité (projets, objets, règles, domaines, ADR, glossaire). L’atelier Git intégré gère branches, diffs, commits assistés par IA, push et pull ; la revue par Pull Request s’effectue nativement sur votre forge Git (GitHub, GitLab, Azure DevOps…).',
      capabilities: <String>[
        'Format JSON/Markdown lisible et diffable sans base cloud propriétaire ni enfermement éditeur.',
        'Atelier Git embarqué : init, status, diff ligne à ligne, stage/unstage, messages de commit IA, branches, push/pull.',
        'Les artefacts locaux dérivés (.local/search_index.sqlite, codebase_links.json) sont automatiquement exclus par .gitignore.',
      ],
      technicalNote:
          'Les Pull Requests ne sont pas créées directement par API depuis SpecForge : elles découlent naturellement du push de vos branches vers votre forge Git.',
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir l’atelier Git',
          destination: SpecForgeSolutionDestination.gitWorkspace,
          icon: Icons.commit_rounded,
          primary: true,
        ),
      ],
    ),

    // ── Zone basse externe : MCP Connector bas, Build Agent & Source Repos ──
    OverviewNodeSpec(
      id: 'mcp_bottom',
      title: 'MCP Connector',
      shortSubtitle: 'Serveur MCP local · 127.0.0.1:3847',
      category: OverviewNodeCategory.mcpConnector,
      icon: Icons.cable_rounded,
      rect: Rect.fromLTWH(96, 590, 200, 44),
      isPill: true,
      detailedSummary:
          'Point d’entrée MCP utilisé par votre agent de développement pour interroger en direct la source de vérité SpecForge pendant l’implémentation : contrats JSON Schema, règles RG-xxx, ADR Acceptés, recherche sémantique SQLite et introspection codebase.',
      capabilities: <String>[
        'Configurations prêtes à copier pour VS Code / Copilot, Claude Code, OpenCode, Cursor et clients génériques.',
        'Évite les appels MCP anarchiques : l’agent reçoit des réponses structurées, typées et sobres en tokens.',
        'Journalisation en direct de chaque requête JSON-RPC et contrôle granulaire outil par outil.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Ouvrir le serveur MCP',
          destination: SpecForgeSolutionDestination.mcpServer,
          icon: Icons.cable_rounded,
          primary: true,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'build_agent',
      title: 'Your favorite Build Agent',
      shortSubtitle:
          'VS Code / GitHub Copilot · Claude Code · Cursor · OpenCode',
      category: OverviewNodeCategory.externalActor,
      icon: Icons.smart_toy_rounded,
      rect: Rect.fromLTWH(60, 662, 880, 56),
      isDashed: true,
      detailedSummary:
          'Votre agent de code habituel dans l’IDE ou le terminal. Il fait le pont opérationnel entre SpecForge et vos dépôts sources : il consomme les Prompts Hexagonaux, dossiers OpenSpec et le serveur MCP pour implémenter le code, et exécute les audits Reverse Engineering pour produire les bundles JSON.',
      capabilities: <String>[
        'Implémentation guidée : exécute les prompts Hexagonaux 9 couches + OpenSpec specs/ en consultant le MCP.',
        'Reverse Engineering : audite un ou plusieurs dépôts sources et génère les bundles JSON structurés pour SpecForge.',
        'Liberté totale d’outillage : aucune dépendance à un IDE ou un agent de code propriétaire.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Prompts agentiques',
          destination: SpecForgeSolutionDestination.buildAgenticPrompts,
          icon: Icons.terminal_rounded,
          primary: true,
        ),
        SolutionQuickAction(
          label: 'Configurer MCP',
          destination: SpecForgeSolutionDestination.mcpServer,
          icon: Icons.cable_rounded,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'source_repo_a',
      title: 'Source Repo A',
      shortSubtitle: 'Service / Frontend / BFF',
      category: OverviewNodeCategory.externalActor,
      icon: Icons.source_outlined,
      rect: Rect.fromLTWH(256, 742, 178, 56),
      detailedSummary:
          'Dépôt de code source applicatif (microservice, BFF, frontend web/mobile ou monolithe) modifié par « Your favorite Build Agent » à partir des spécifications et prompts compilés par SpecForge, puis audité en retour pour maintenir l’alignement.',
      capabilities: <String>[
        'Reçoit le code généré et les tests BDD/TDD exécutés par le Build Agent selon vos stacks techniques.',
        'Peut être rattaché localement en lecture seule à SpecForge pour les inspections codebase et le triage Run.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Stacks techniques',
          destination: SpecForgeSolutionDestination.buildTechStacks,
          icon: Icons.layers_rounded,
          primary: true,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'source_repo_mid',
      title: 'Source Repos …',
      shortSubtitle: 'Architecture polyrepo',
      category: OverviewNodeCategory.externalActor,
      icon: Icons.folder_copy_outlined,
      rect: Rect.fromLTWH(462, 742, 178, 56),
      detailedSummary:
          'Ensemble des dépôts de votre SI en architecture polyrepo. Grâce au registre unique de nommages, aux contrats OpenAPI/AsyncAPI et aux Reverse audits multi-dépôts, SpecForge garantit la cohérence entre services sans imposer un monorepo.',
      capabilities: <String>[
        'Gouvernance partagée des DTOs, événements AsyncAPI et Value Objects à travers plusieurs dépôts.',
        'Audits Reverse Spec et Reverse Design Backend cumulables sur l’ensemble des services du SI.',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Reverse Spec',
          destination: SpecForgeSolutionDestination.specReverseSpec,
          icon: Icons.history_edu_outlined,
          primary: true,
        ),
      ],
    ),
    OverviewNodeSpec(
      id: 'source_repo_z',
      title: 'Source Repo Z',
      shortSubtitle: 'Legacy ou service externe',
      category: OverviewNodeCategory.externalActor,
      icon: Icons.inventory_2_outlined,
      rect: Rect.fromLTWH(668, 742, 178, 56),
      detailedSummary:
          'Dépôt existant (legacy ou brique métier critique) analysé en rétro-ingénierie pour cartographier ses Bounded Contexts, règles métier enfouies, appels sortants (Outbound) et points d’entrée (Inbound) avant toute modernisation.',
      capabilities: <String>[
        'Extraction sourcée des contrats Inbound (REST/AsyncAPI) et Outbound (clients externes & ACL).',
        'Lecture locale directe en lecture seule possible sur le poste développeur (LocalCodebaseLinksStore).',
      ],
      actions: <SolutionQuickAction>[
        SolutionQuickAction(
          label: 'Reverse Design Backend',
          destination: SpecForgeSolutionDestination.designReverseBackend,
          icon: Icons.api_rounded,
          primary: true,
        ),
      ],
    ),
  ];

  /// Connexions et flux entre blocs du schéma « Vue d’ensemble ».
  static const List<OverviewEdgeSpec> edges = <OverviewEdgeSpec>[
    // Haut : Miro · IcePanel ↔ Your favorite Agent ↔ MCP Connector
    OverviewEdgeSpec(
      id: 'edge_miro_icepanel_agent',
      fromId: 'miro_icepanel',
      toId: 'top_agent',
      fromAlignment: Alignment.bottomCenter,
      toAlignment: Alignment.topCenter,
      bidirectional: true,
    ),
    OverviewEdgeSpec(
      id: 'edge_agent_mcp_top',
      fromId: 'top_agent',
      toId: 'mcp_top',
      fromAlignment: Alignment.bottomCenter,
      toAlignment: Alignment.topCenter,
      bidirectional: true,
    ),

    // Bas : MCP Connector ↔ Build Agent
    OverviewEdgeSpec(
      id: 'edge_mcp_bottom_build_agent',
      fromId: 'build_agent',
      toId: 'mcp_bottom',
      fromAlignment: Alignment(-0.7, -1.0),
      toAlignment: Alignment.bottomCenter,
      bidirectional: true,
      label: 'MCP',
    ),

    // Bas : Change by spec → Build Agent (Prompts & OpenSpec)
    OverviewEdgeSpec(
      id: 'edge_change_to_build_agent',
      fromId: 'change_by_spec',
      toId: 'build_agent',
      fromAlignment: Alignment.bottomCenter,
      toAlignment: Alignment(-0.35, -1.0),
      label: 'Prompts & OpenSpec',
    ),

    // Bas : Build Agent → Reverse Spec (Bundles JSON d'audit)
    OverviewEdgeSpec(
      id: 'edge_build_agent_to_reverse',
      fromId: 'build_agent',
      toId: 'reverse_spec',
      fromAlignment: Alignment(0.35, -1.0),
      toAlignment: Alignment.bottomCenter,
      label: 'Bundles JSON',
    ),

    // Bas : Build Agent ↔ Source Repos A / ... / Z
    OverviewEdgeSpec(
      id: 'edge_build_agent_repo_a',
      fromId: 'build_agent',
      toId: 'source_repo_a',
      fromAlignment: Alignment(-0.35, 1.0),
      toAlignment: Alignment.topCenter,
      bidirectional: true,
    ),
    OverviewEdgeSpec(
      id: 'edge_build_agent_repo_mid',
      fromId: 'build_agent',
      toId: 'source_repo_mid',
      fromAlignment: Alignment(0.12, 1.0),
      toAlignment: Alignment.topCenter,
      bidirectional: true,
    ),
    OverviewEdgeSpec(
      id: 'edge_build_agent_repo_z',
      fromId: 'build_agent',
      toId: 'source_repo_z',
      fromAlignment: Alignment(0.58, 1.0),
      toAlignment: Alignment.topCenter,
      bidirectional: true,
    ),
  ];

  /// Retourne le bloc correspondant à [id], ou `null` s'il est introuvable.
  static OverviewNodeSpec? findById(String id) {
    for (final node in nodes) {
      if (node.id == id) return node;
    }
    return null;
  }

  /// Retourne l'ensemble des identifiants directement reliés à [nodeId]
  /// (incluant [nodeId] lui-même) pour la mise en surbrillance au survol.
  static Set<String> connectedNodeIds(String nodeId) {
    final connected = <String>{nodeId};
    for (final edge in edges) {
      if (edge.fromId == nodeId) connected.add(edge.toId);
      if (edge.toId == nodeId) connected.add(edge.fromId);
    }
    return connected;
  }

  /// Retourne les identifiants des blocs directement connectés (hors [nodeId]).
  static List<OverviewNodeSpec> relatedNodes(String nodeId) {
    final ids = <String>{};
    for (final edge in edges) {
      if (edge.fromId == nodeId) ids.add(edge.toId);
      if (edge.toId == nodeId) ids.add(edge.fromId);
    }
    return <OverviewNodeSpec>[
      for (final id in ids) ?findById(id),
    ];
  }
}

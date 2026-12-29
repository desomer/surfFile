/// Page Flutter de présentation produit (Landing Page) de `SpecForge`
/// reprenant les 9 sections éditoriales de `marketing/LANDING_PAGE.md`
/// ([SuperSpecForgeLandingView]).
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_prism.dart';
import 'spec_forge_human_checkpoints_view.dart';
import 'spec_forge_ideal_workflow_schema.dart';
import 'spec_forge_no_code_view.dart';
import 'spec_forge_overview_diagram_view.dart';
import 'spec_forge_solution_nodes.dart';
import 'spec_forge_workflows_view.dart';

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

/// Page de présentation produit de `SpecForge` structurée en 4 onglets :
/// **Découvrir** (accroche, bénéfices, workflow idéal en 6 étapes, Prisme par
/// rôle, No-Code et questions fréquentes), **Workflows** (schéma interactif par
/// persona et catalogue détaillé des ateliers), **Contrôle humain** (risques
/// d'une IA non cadrée et jalons de validation) et **Architecture** (schéma
/// global : application Desktop IA, MCP, agents externes, SQLite et Git).
///
/// L'approche DDD & BDD est présentée dans l'aide « Notions de SpecForge » et
/// l'argumentaire commercial dans `MARKETING_PLAYBOOK.md`.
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

  /// Onglet affiché à l'ouverture (`0` = Découvrir, `1` = Workflows,
  /// `2` = Contrôle humain, `3` = Architecture).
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
  bool _workflowExpanded = true;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(
      length: 4,
      initialIndex: widget.initialTabIndex.clamp(0, 3),
      vsync: this,
    );
  }

  static const List<String> _heroBadges = <String>[
    '100 % Local-First & Git-Native',
    'Multi-LLM Cloud & Locaux (Gemini, Claude, OpenAI, Strata, Ollama, llama.cpp)',
    'DDD, C4, MADR & Architecture Hexagonale',
    'Standards ouverts (JSON Schema, OpenAPI, AsyncAPI, Gherkin)',
  ];

  static const List<({String title, String body, IconData icon})> _benefits =
      <({String title, String body, IconData icon})>[
    (
      title: 'Une source de vérité unique, sous Git',
      body:
          'Lexique, exigences, objets métiers, règles, décisions d’architecture et tests vivent dans le même référentiel, versionné dans votre propre dépôt.',
      icon: Icons.account_tree_outlined,
    ),
    (
      title: 'Une IA cadrée, des experts qui décident',
      body:
          'Des agents spécialisés préparent chaque étape à partir de vos règles et de votre vocabulaire. Vos experts relisent, arbitrent et valident.',
      icon: Icons.verified_user_outlined,
    ),
    (
      title: 'De l’idée au code, sans ressaisie',
      body:
          'Impact sur le SI, chiffrage, User Stories et prompts de développement découlent de la même spécification, et suivent ses évolutions.',
      icon: Icons.rocket_launch_outlined,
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
              'Oui. L’éditeur de Stacks techniques vous permet de cloner les profils fournis (TypeScript/NestJS, Flutter Clean/Riverpod, Nuxt) ou de créer les vôtres couche par couche (arborescence {{domain}}/{{module}}, règles Markdown d’implémentation et de test, et documentation IA globale).',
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
              'Absolument. Chaque étape optionnelle s’adapte à la typologie du projet : les Scénarios de test (BDD/TDD), la modélisation DDD, les exports OpenAPI/AsyncAPI, les Sagas et les prompts Hexagonaux couvrent intégralement les microservices, APIs et BFF sans imposer de couche UI.',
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
                        key: ValueKey('landing-tab-presentation'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.auto_awesome_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Découvrir'),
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
                        key: ValueKey('landing-tab-checkpoints'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.verified_user_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Contrôle humain'),
                          ],
                        ),
                      ),
                      Tab(
                        key: ValueKey('landing-tab-overview'),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.map_outlined, size: 17),
                            SizedBox(width: 8),
                            Text('Architecture'),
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
              _buildPresentationTab(theme, colors),
              SpecForgeWorkflowsView(
                key: const ValueKey('landing-workflows-view'),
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
              SpecForgeOverviewDiagramView(
                key: const ValueKey('landing-overview-diagram-view'),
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
              _buildBenefitsSection(theme),
              const SizedBox(height: 40),
              KeyedSubtree(
                key: _workflowSectionKey,
                child: LayoutBuilder(
                  builder: (context, constraints) =>
                      SpecForgeIdealWorkflowSchema(
                        expanded: _workflowExpanded,
                        onToggleExpanded: () => setState(
                          () => _workflowExpanded = !_workflowExpanded,
                        ),
                        availableWidth: constraints.maxWidth,
                        onOpenDestination: _hasAnySolutionActionHandler
                            ? _handleSolutionDestination
                            : null,
                      ),
                ),
              ),
              const SizedBox(height: 40),
              _buildPrismSection(theme, colors),
              const SizedBox(height: 40),
              SpecForgeNoCodeView(
                key: const ValueKey('landing-nocode-view'),
                onOpenDestination: _hasAnySolutionActionHandler
                    ? _handleSolutionDestination
                    : null,
              ),
              const SizedBox(height: 40),
              _buildFaqSection(theme, colors),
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
                label: const Text('Voir le parcours en 6 étapes'),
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
                      Flexible(
                        child: Text(
                          badge,
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colors.onSurface,
                          ),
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

  Widget _buildBenefitsSection(ThemeData theme) {
    return LayoutBuilder(
      key: const ValueKey('landing-benefits-section'),
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 820 ? 3 : 1;
        final cardWidth =
            (constraints.maxWidth - (columns - 1) * 16) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final benefit in _benefits)
              SizedBox(
                width: cardWidth,
                child: _InfoCard(
                  icon: benefit.icon,
                  title: benefit.title,
                  body: benefit.body,
                ),
              ),
          ],
        );
      },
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
          'Parcours et écrans (UX)',
          'User stories (SPIDR / INVEST)',
          'Cohérence, décision & Estimation des coûts',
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
            'Accès complet Expert aux identifiants techniques, DSL, JSON Schemas Draft 2020-12, Couche Domain 8 onglets, Sagas, fixtures TDD, stacks techniques et prompts agentiques Delta. L’IA formule des questions précises sur les contrats, invariants, cas aux limites, résilience et choix d’implémentation.',
        highlights: const <String>[
          'Questions IA contrats & invariants',
          'SuperCode DSL & JSON Schema 2020-12',
          'Couche Domain 8 onglets & Sagas',
          'Suites TDD & Gherkin .feature',
          'Prompts Hexagonaux par couche & Delta',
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

}

class _InfoCard extends StatelessWidget {
  const _InfoCard({
    required this.icon,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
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

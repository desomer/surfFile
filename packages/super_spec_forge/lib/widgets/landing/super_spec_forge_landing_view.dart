/// Page Flutter de présentation produit (Landing Page) de `SpecForge`
/// reprenant les 9 sections éditoriales de `marketing/LANDING_PAGE.md`
/// ([SuperSpecForgeLandingView]).
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_prism.dart';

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
/// Engineering*) affichant les atouts, le parcours 360°, le prisme multi-rôles,
/// la sécurité Enterprise et la FAQ interactive.
class SuperSpecForgeLandingView extends StatefulWidget {
  /// Crée la vue Flutter de la landing page produit.
  const SuperSpecForgeLandingView({
    this.hasActiveProject = false,
    this.onStartProject,
    this.onOpenReverseEngineering,
    this.onOpenExecutiveOnePager,
    this.onOpenMarketingPlaybook,
    this.onBack,
    super.key,
  });

  /// Indique si un projet / évolution est déjà actif dans le workspace.
  final bool hasActiveProject;

  /// Callback déclenchée pour démarrer ou reprendre un projet dans l'espace Spec.
  final VoidCallback? onStartProject;

  /// Callback déclenchée pour ouvrir le préparateur d'audit Reverse Engineering.
  final VoidCallback? onOpenReverseEngineering;

  /// Callback déclenchée pour consulter la plaquette exécutive (`EXECUTIVE_ONE_PAGER.md`).
  final VoidCallback? onOpenExecutiveOnePager;

  /// Callback déclenchée pour consulter le dossier marketing (`MARKETING_PLAYBOOK.md`).
  final VoidCallback? onOpenMarketingPlaybook;

  /// Callback déclenchée pour revenir à la vue précédente.
  final VoidCallback? onBack;

  @override
  State<SuperSpecForgeLandingView> createState() =>
      _SuperSpecForgeLandingViewState();
}

class _SuperSpecForgeLandingViewState extends State<SuperSpecForgeLandingView> {
  final ScrollController _scrollController = ScrollController();
  final GlobalKey _workflowSectionKey = GlobalKey();
  SpecForgeRole _previewRole = SpecForgeRole.product;

  static const List<String> _heroBadges = <String>[
    '100 % Local-First & Git-Native',
    'Multi-LLM (Gemini, Claude, OpenAI)',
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
          title: 'Le Vibe Coding casse l’urbanisation du SI',
          body:
              'Prompter un agent de code directement dans l’IDE sans langage omniprésent, sans règles de gestion formalisées et sans garde-fous d’architecture produit des silos incohérents et impossibles à maintenir.',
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
          title: 'Cadrer, Spécifier & Chiffrer',
          body:
              'Co-concevez avec 4 Wizards IA spécialisés : Cadrage & Personas, Lexique métier (Ubiquitous Language), Exigences MoSCoW, Event Storming plein écran, Objets métiers JSON Schema, Example Mapping 4 couleurs, Règles RG-xxx enrichies de vos fichiers Word/Excel/PDF, Parcours & Écrans UX, Suites BDD/Gherkin & TDD, Audit 360° Go/No-Go et Chiffrage PERT + TCO 1/3/5 ans.',
          icon: Icons.lightbulb_outline_rounded,
        ),
        (
          step: '02',
          tag: 'Design',
          title: 'Urbaniser & Modéliser en DDD',
          body:
              'Promouvez vos objets métiers en un clic vers vos domaines applicatifs. Structurez et auditez votre Capability Map L1/L2, votre Context Map DDD et votre Modèle C4 (avec synchronisation et audit d’urbanisme déterministes). Affinez la Couche Domain à 7 volets, le catalogue de Value Objects, les orchestrations CQRS & Sagas, les contrats OpenAPI / AsyncAPI, les mappings sortants ACL (avec bac à sable JS) et vos ADR au format MADR consultables par tous les agents IA.',
          icon: Icons.architecture_rounded,
        ),
        (
          step: '03',
          tag: 'Build',
          title: 'Générer le Code Pro & l’UI No-Code',
          body:
              'Suivez l’avancement item par item (Conception → Validation → Code → Livraison). Générez des prompts agentiques d’Architecture Hexagonale sur 9 couches adaptés à votre stack (NestJS, Flutter Clean/Riverpod, Nuxt ou vos propres règles), où chaque ADR Accepté agit automatiquement comme garde-fou. Exportez directement vos écrans et repositories vers le studio visuel SuperDesigner.',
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
          'Product Strategist, Domain Modeler, Context Mapper, ADR Architect, Project Auditor, FinOps & SRE · Questions calibrées par profil/prisme · 56 outils auditables (list_business_capabilities, run_context_map_coherence_audit, inspect_domain_layer, simulate_cost_scenario, focus_context_map_item…).',
      icon: Icons.psychology_outlined,
    ),
    (
      title: '2. ADR Exécutables (MADR)',
      value:
          'Vos décisions d’architecture ne prennent plus la poussière dans un wiki : dès qu’un ADR est Accepté, il verrouille automatiquement tous les agents Design et les prompts Build.',
      proof:
          'Cycle de vie complet, impacts applicatifs & FinOps, export docs/adr/.',
      icon: Icons.gavel_rounded,
    ),
    (
      title: '3. Éditeur Hybride Quadruple Vue',
      value:
          'Passez instantanément de l’arbre visuel au DSL SuperCode, au JSON Schema Draft 2020-12 ou au YAML Light, avec validation de données Seed en direct et doc HTML5.',
      proof:
          'ID stables à travers les renommages, contraintes BDD, masques et index.',
      icon: Icons.data_object_rounded,
    ),
    (
      title: '4. Qualité Shift-Left : BDD & TDD Natifs',
      value:
          'Générez en un clic vos fixtures aux bornes, vos fichiers .feature Gherkin (FR/EN) et vos suites TDD Red → Green → Refactor reliés à chaque règle RG-xxx.',
      proof: 'Audit automatique de couverture 360° Métier + UX ↔ Tests.',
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

  static const List<({String title, String body, IconData icon})>
  _securityPoints = <({String title, String body, IconData icon})>[
    (
      title: 'Local-First & 100 % Git-Native',
      body:
          'Aucune base cloud propriétaire. Chaque terme du glossaire, chaque objet métier, chaque écran et chaque ADR est enregistré dans un fichier unitaire propre au sein de votre dossier workspace Git — pensé pour les branches, les diffs lisibles et les Pull Requests.',
      icon: Icons.commit_rounded,
    ),
    (
      title: 'Chiffrement fort des secrets (AES-256-GCM)',
      body:
          'Gérez vos environnements et configurations applicatives en toute sécurité ; les secrets sont chiffrés via une clé conservée exclusivement dans le coffre sécurisé de votre OS et remplacés par des placeholders lors des exports .env.',
      icon: Icons.enhanced_encryption_outlined,
    ),
    (
      title: 'Liberté Multi-LLM totale',
      body:
          'Connectez Google Gemini, Anthropic Claude (API ou Claude CLI) ou OpenAI selon la politique de sécurité et les accords-cadres de votre organisation.',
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
      ];

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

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
            'Arrêtez le Vibe Coding.\nForgez des logiciels d’entreprise gouvernés de l’idée au Run.',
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
              'SpecForge est l’atelier Desktop Local-First qui aligne Produit, Architecture, Développement, QA et FinOps autour d’un référentiel vivant sous Git. Transformez une idée métier — ou auditez votre code legacy — en contrats DDD, parcours UX, tests BDD/TDD, chiffrage TCO et prompts agentiques d’Architecture Hexagonale prêts à builder.',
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
            'Chaque profil voit exactement ce dont il a besoin. Sur la même donnée.',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Grâce au Prisme SpecForge, basculez l’interface entière et le questionnement des agents IA en temps réel selon 4 dimensions (Rôle, Niveau métier, Densité d’information et Mode Lecteur/Éditeur) : l’IA adapte automatiquement ses questions, son vocabulaire et son niveau de technicité à votre profil.',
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
            'Prêt à passer du Vibe Coding à l’ingénierie agentique maîtrisée ?',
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

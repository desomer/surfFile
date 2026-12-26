/// Schéma visuel interactif du « Workflow idéal IA-First » affiché dans
/// l'onglet « Vue d’ensemble » de `SpecForge` ([IdealWorkflowPhase],
/// [IdealWorkflowStepSpec], [SpecForgeIdealWorkflowSchema]).
library;

import 'dart:math' as math;
import 'dart:ui' show PathMetric;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Phase macro du workflow idéal IA-first de `SpecForge`.
enum IdealWorkflowPhase {
  /// Phase 1 : capitalisation du patrimoine existant dans la source de vérité.
  foundation(
    id: 'foundation',
    badge: 'PHASE 1 · CAPITALISER LE PATRIMOINE EXISTANT',
    subtitle: 'Du code source existant vers une cartographie SI gouvernée et indexée',
  ),

  /// Phase 2 : lancement continu de nouveaux projets et évolutions chiffrées.
  delivery(
    id: 'delivery',
    badge: 'PHASE 2 · SPÉCIFIER, ANALYSER L’IMPACT & CHIFFRER EN CONTINU',
    subtitle: 'Nouveau projet ou évolution Delta (vN → vN+1) pilotés par l’impact réel',
  );

  const IdealWorkflowPhase({
    required this.id,
    required this.badge,
    required this.subtitle,
  });

  /// Identifiant technique stable de la phase.
  final String id;

  /// Libellé court affiché dans l'en-tête de la zone de phase.
  final String badge;

  /// Sous-titre synthétique de la phase.
  final String subtitle;
}

/// Spécification immuable d'une étape du schéma « Workflow idéal IA-First ».
@immutable
class IdealWorkflowStepSpec {
  /// Crée une étape du workflow idéal.
  const IdealWorkflowStepSpec({
    required this.id,
    required this.stepNumber,
    required this.phase,
    required this.title,
    required this.aiTag,
    required this.summary,
    required this.artifacts,
    required this.icon,
    required this.destination,
    required this.actionLabel,
  });

  /// Identifiant unique de l'étape.
  final String id;

  /// Numéro d'ordre formaté (`01`..`06`).
  final String stepNumber;

  /// Phase macro d'appartenance.
  final IdealWorkflowPhase phase;

  /// Titre court affiché dans le bloc du schéma.
  final String title;

  /// Pastille indiquant le levier IA-First de l'étape.
  final String aiTag;

  /// Description synthétique orientée résultat.
  final String summary;

  /// Artefacts clés produits ou exploités à cette étape.
  final List<String> artifacts;

  /// Icône représentative de l'étape.
  final IconData icon;

  /// Destination SpecForge ouverte lors du clic sur le raccourci de l'étape.
  final SpecForgeSolutionDestination destination;

  /// Libellé court du bouton d'accès direct.
  final String actionLabel;
}

/// Schéma visuel du workflow idéal IA-first :
/// 1. Import Reverse des dépôts Git existants → Génération / ajout d'ADR →
///    Cartographie Architect Hub & Domains Spec Repository ;
/// 2. Jalon « Socle SI vivant prêt & indexé » ;
/// 3. Spécification d'un nouveau projet ou d'une évolution → Analyse d'impact
///    détaillée sur le SI → Chiffrage FinOps objectif & passage en Build Agent ;
/// 4. Boucle continue Git-Native enrichissant la base à chaque évolution.
class SpecForgeIdealWorkflowSchema extends StatelessWidget {
  /// Crée la section pliable du schéma de workflow idéal IA-first.
  const SpecForgeIdealWorkflowSchema({
    required this.expanded,
    required this.onToggleExpanded,
    required this.availableWidth,
    this.onOpenDestination,
    super.key,
  });

  /// Catalogue ordonné des 6 étapes clés du workflow idéal IA-first.
  static const List<IdealWorkflowStepSpec> steps = <IdealWorkflowStepSpec>[
    IdealWorkflowStepSpec(
      id: 'reverse_git',
      stepNumber: '01',
      phase: IdealWorkflowPhase.foundation,
      title: 'Reverse des sources Git',
      aiTag: 'IA · Prompts Reverse',
      summary:
          'Import Reverse Spec (métier, Bounded Contexts, règles RG-xxx) et Reverse Backend (modèles DDD, Value Objects, contrats Inbound/Outbound) depuis vos dépôts Git existants.',
      artifacts: <String>['Dépôts Git', 'Reverse Spec', 'Inbound / Outbound'],
      icon: Icons.history_edu_outlined,
      destination: SpecForgeSolutionDestination.specReverseSpec,
      actionLabel: 'Reverse Spec',
    ),
    IdealWorkflowStepSpec(
      id: 'generate_adr',
      stepNumber: '02',
      phase: IdealWorkflowPhase.foundation,
      title: 'Génération & ajout d’ADR',
      aiTag: 'IA · Architecte MADR',
      summary:
          'Rédaction assistée ou import de vos décisions d’architecture (sécurité, Sagas, patterns, infra). Les ADR Acceptés deviennent automatiquement opposables aux projets et prompts.',
      artifacts: <String>['Registre MADR', 'ADR Acceptés', 'Garde-fous IA'],
      icon: Icons.gavel_rounded,
      destination: SpecForgeSolutionDestination.designAdr,
      actionLabel: 'Registre ADR',
    ),
    IdealWorkflowStepSpec(
      id: 'architect_hub_mapping',
      stepNumber: '03',
      phase: IdealWorkflowPhase.foundation,
      title: 'Cartographie Architect Hub',
      aiTag: 'IA · Urbanisme SI',
      summary:
          'Consolidation dans Architect Hub (Capabilities, Context Map, C4, Plan façon IcePanel), Glossaire et Domains Spec Repository, indexés localement en SQLite hybride.',
      artifacts: <String>['Context Map & C4', 'Plan IcePanel', 'SQLite Hybride'],
      icon: Icons.architecture_rounded,
      destination: SpecForgeSolutionDestination.designContextMap,
      actionLabel: 'Architect Hub',
    ),
    IdealWorkflowStepSpec(
      id: 'spec_project_evolution',
      stepNumber: '04',
      phase: IdealWorkflowPhase.delivery,
      title: 'Spécification Projet / Évolution',
      aiTag: 'IA · Wizards guidés',
      summary:
          'Cadrage IA-first d’un nouveau projet ou d’une évolution Delta (vN → vN+1) : Initiatives & Features, Wizard Spec 9 étapes, Event Storming, UX et scénarios QA BDD/TDD.',
      artifacts: <String>['Wizard Spec', 'Mode Delta', 'UX & BDD/TDD'],
      icon: Icons.auto_awesome_rounded,
      destination: SpecForgeSolutionDestination.specWizard,
      actionLabel: 'Wizard Spec',
    ),
    IdealWorkflowStepSpec(
      id: 'detailed_impact_analysis',
      stepNumber: '05',
      phase: IdealWorkflowPhase.delivery,
      title: 'Analyse d’impact détaillée',
      aiTag: 'IA · FTS5 + Vecteurs',
      summary:
          'Croisement automatique avec Architect Hub, Domains Spec Repository et ADR Acceptés : actifs SI touchés, similitudes à réutiliser et risques de régression arbitrables.',
      artifacts: <String>['Impact SI', 'Similitudes', 'ADR applicables'],
      icon: Icons.radar_rounded,
      destination: SpecForgeSolutionDestination.specSiImpact,
      actionLabel: 'Impact sur le SI',
    ),
    IdealWorkflowStepSpec(
      id: 'cost_and_build',
      stepNumber: '06',
      phase: IdealWorkflowPhase.delivery,
      title: 'Chiffrage réel & Build Agent',
      aiTag: 'IA · FinOps & OpenSpec',
      summary:
          'Chiffrage FinOps PERT & TCO 1–5 ans adossé à l’impact réel (réutilisé vs créé + coût ADR), puis génération User Stories, OpenSpec (specs/) et Prompts Hexagonaux.',
      artifacts: <String>['PERT & TCO', 'User Stories', 'OpenSpec & Prompts'],
      icon: Icons.euro_rounded,
      destination: SpecForgeSolutionDestination.specCostWizard,
      actionLabel: 'Chiffrage & TCO',
    ),
  ];

  /// Indique si le schéma détaillé est déplié.
  final bool expanded;

  /// Callback de pliage / dépliage de la section.
  final VoidCallback onToggleExpanded;

  /// Largeur disponible utilisée pour basculer entre disposition horizontale et verticale.
  final double availableWidth;

  /// Callback optionnel pour naviguer directement vers l'écran SpecForge d'une étape.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  Color _stepAccent(
    IdealWorkflowStepSpec step,
    ColorScheme colors,
    bool isDark,
  ) => switch (step.id) {
    'reverse_git' => isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    'generate_adr' =>
      isDark ? const Color(0xFFF6C445) : const Color(0xFFB45309),
    'architect_hub_mapping' =>
      isDark ? const Color(0xFFF6C445) : const Color(0xFFCA8A04),
    'spec_project_evolution' =>
      isDark ? const Color(0xFFFF9E5E) : const Color(0xFFEA580C),
    'detailed_impact_analysis' =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0284C7),
    _ => colors.primary,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final orangeAccent =
        isDark ? const Color(0xFFFF9E5E) : const Color(0xFFEA580C);
    final amberAccent =
        isDark ? const Color(0xFFF6C445) : const Color(0xFFB45309);
    final emeraldAccent =
        isDark ? const Color(0xFF34D399) : const Color(0xFF059669);
    final cyanAccent =
        isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490);

    final foundationSteps = steps
        .where((s) => s.phase == IdealWorkflowPhase.foundation)
        .toList(growable: false);
    final deliverySteps = steps
        .where((s) => s.phase == IdealWorkflowPhase.delivery)
        .toList(growable: false);
    final horizontalFlow = availableWidth >= 860;

    return Container(
      key: const ValueKey('overview-ideal-workflow'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.72),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(7),
                decoration: BoxDecoration(
                  color: orangeAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.auto_awesome_rounded,
                  size: 18,
                  color: orangeAccent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: orangeAccent.withValues(alpha: 0.15),
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: orangeAccent.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Text(
                            'WORKFLOW IDÉAL · IA-FIRST',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w800,
                              color: orangeAccent,
                              letterSpacing: 0.35,
                            ),
                          ),
                        ),
                        Text(
                          'Du reverse Git au chiffrage et à la spécification de vos projets & évolutions',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w800,
                            color: colors.onSurface,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'En deux temps orchestrés par l’IA : on capture d’abord la réalité du SI existant (Reverse Git, ADR, Architect Hub), puis chaque nouveau projet ou évolution bénéficie instantanément d’une analyse d’impact détaillée et d’un chiffrage objectif.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                        height: 1.42,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              TextButton.icon(
                key: const ValueKey('overview-ideal-workflow-toggle'),
                onPressed: onToggleExpanded,
                icon: Icon(
                  expanded
                      ? Icons.keyboard_arrow_up_rounded
                      : Icons.keyboard_arrow_down_rounded,
                  size: 18,
                ),
                label: Text(expanded ? 'Réduire' : 'Détailler'),
              ),
            ],
          ),
          if (expanded) ...[
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(14),
              child: CustomPaint(
                painter: _WorkflowGridBackgroundPainter(
                  backgroundColor: isDark
                      ? colors.surfaceContainerLowest
                      : const Color(0xFFFAFAFC),
                  gridColor: colors.outlineVariant.withValues(
                    alpha: isDark ? 0.16 : 0.28,
                  ),
                ),
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.65),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _buildAiFirstRibbon(
                        theme: theme,
                        colors: colors,
                        isDark: isDark,
                        orangeAccent: orangeAccent,
                      ),
                      const SizedBox(height: 12),
                      _buildPhaseTrack(
                        phase: IdealWorkflowPhase.foundation,
                        phaseSteps: foundationSteps,
                        accentColor: amberAccent,
                        horizontalFlow: horizontalFlow,
                        theme: theme,
                        colors: colors,
                        isDark: isDark,
                      ),
                      _buildReadinessGate(
                        theme: theme,
                        colors: colors,
                        isDark: isDark,
                        emeraldAccent: emeraldAccent,
                        amberAccent: amberAccent,
                      ),
                      _buildPhaseTrack(
                        phase: IdealWorkflowPhase.delivery,
                        phaseSteps: deliverySteps,
                        accentColor: orangeAccent,
                        horizontalFlow: horizontalFlow,
                        theme: theme,
                        colors: colors,
                        isDark: isDark,
                      ),
                      const SizedBox(height: 10),
                      _buildContinuousLoopFooter(
                        theme: theme,
                        colors: colors,
                        isDark: isDark,
                        cyanAccent: cyanAccent,
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildAiFirstRibbon({
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required Color orangeAccent,
  }) {
    const pillars = <(IconData, String)>[
      (Icons.terminal_rounded, 'Prompts Reverse & Build prêts'),
      (Icons.psychology_alt_outlined, 'Assistants IA par atelier'),
      (Icons.manage_search_rounded, 'Index SQLite FTS5 + Vecteurs RRF'),
      (Icons.verified_user_outlined, 'Modération humaine & Git-Native'),
    ];

    return Container(
      key: const ValueKey('overview-ideal-workflow-ai-ribbon'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: orangeAccent.withValues(alpha: isDark ? 0.14 : 0.1),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: orangeAccent.withValues(alpha: 0.42),
        ),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.auto_awesome_rounded, size: 15, color: orangeAccent),
              const SizedBox(width: 6),
              Text(
                'PILOTAGE IA-FIRST DE BOUT EN BOUT',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w800,
                  color: orangeAccent,
                  letterSpacing: 0.35,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              for (final pillar in pillars)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow.withValues(
                      alpha: isDark ? 0.78 : 0.92,
                    ),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: orangeAccent.withValues(alpha: 0.28),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(pillar.$1, size: 12, color: orangeAccent),
                      const SizedBox(width: 5),
                      Text(
                        pillar.$2,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          fontWeight: FontWeight.w600,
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

  Widget _buildPhaseTrack({
    required IdealWorkflowPhase phase,
    required List<IdealWorkflowStepSpec> phaseSteps,
    required Color accentColor,
    required bool horizontalFlow,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final frameBg = accentColor.withValues(alpha: isDark ? 0.06 : 0.045);
    final frameBorder = accentColor.withValues(alpha: isDark ? 0.42 : 0.36);

    final Widget stepsFlow;
    if (horizontalFlow) {
      stepsFlow = IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (var i = 0; i < phaseSteps.length; i++) ...[
              Expanded(
                child: _IdealWorkflowStepCard(
                  step: phaseSteps[i],
                  accentColor: _stepAccent(phaseSteps[i], colors, isDark),
                  isDark: isDark,
                  stretchHeight: true,
                  onOpenDestination: onOpenDestination,
                ),
              ),
              if (i < phaseSteps.length - 1)
                _WorkflowConnectorArrow(
                  horizontal: true,
                  color: accentColor,
                ),
            ],
          ],
        ),
      );
    } else {
      stepsFlow = Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < phaseSteps.length; i++) ...[
            _IdealWorkflowStepCard(
              step: phaseSteps[i],
              accentColor: _stepAccent(phaseSteps[i], colors, isDark),
              isDark: isDark,
              stretchHeight: false,
              onOpenDestination: onOpenDestination,
            ),
            if (i < phaseSteps.length - 1)
              _WorkflowConnectorArrow(
                horizontal: false,
                color: accentColor,
              ),
          ],
        ],
      );
    }

    return CustomPaint(
      painter: _WorkflowDashedFramePainter(
        color: frameBorder,
        fillColor: frameBg,
        radius: 14,
      ),
      child: Container(
        key: ValueKey('overview-ideal-workflow-phase-${phase.id}'),
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    phase.badge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w800,
                      color: accentColor,
                      letterSpacing: 0.35,
                    ),
                  ),
                ),
                Text(
                  phase.subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            stepsFlow,
          ],
        ),
      ),
    );
  }

  Widget _buildReadinessGate({
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required Color emeraldAccent,
    required Color amberAccent,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _WorkflowVerticalBridge(color: amberAccent, height: 14),
          Container(
            key: const ValueKey('overview-ideal-workflow-ready-gate'),
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: emeraldAccent.withValues(alpha: isDark ? 0.14 : 0.1),
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                color: emeraldAccent.withValues(alpha: 0.62),
                width: 1.3,
              ),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 4,
              alignment: WrapAlignment.center,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  Icons.verified_rounded,
                  size: 16,
                  color: emeraldAccent,
                ),
                Text(
                  'SOCLE SI VIVANT PRÊT',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: emeraldAccent,
                    letterSpacing: 0.35,
                  ),
                ),
                Text(
                  '· Patrimoine Reverse, ADR Acceptés et cartographie Architect Hub indexés — prêt pour spécifier et chiffrer vos nouveaux projets ou évolutions',
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: colors.onSurface,
                  ),
                ),
              ],
            ),
          ),
          _WorkflowVerticalBridge(color: emeraldAccent, height: 14),
        ],
      ),
    );
  }

  Widget _buildContinuousLoopFooter({
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
    required Color cyanAccent,
  }) {
    return Container(
      key: const ValueKey('overview-ideal-workflow-feedback-loop'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: cyanAccent.withValues(alpha: isDark ? 0.1 : 0.07),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: cyanAccent.withValues(alpha: 0.34),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(Icons.autorenew_rounded, size: 16, color: cyanAccent),
          const SizedBox(width: 8),
          Expanded(
            child: RichText(
              text: TextSpan(
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  color: colors.onSurface,
                  height: 1.38,
                ),
                children: [
                  TextSpan(
                    text: 'Boucle continue Git-Native : ',
                    style: TextStyle(
                      fontWeight: FontWeight.w800,
                      color: cyanAccent,
                    ),
                  ),
                  const TextSpan(
                    text:
                        'chaque projet ou évolution promu vers Design (Promote / Merge) enrichit automatiquement Architect Hub, Domains Spec Repository, le registre ADR et l’index SQLite — la cartographie reste toujours vivante pour l’évolution suivante.',
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _IdealWorkflowStepCard extends StatefulWidget {
  const _IdealWorkflowStepCard({
    required this.step,
    required this.accentColor,
    required this.isDark,
    required this.stretchHeight,
    this.onOpenDestination,
  });

  final IdealWorkflowStepSpec step;
  final Color accentColor;
  final bool isDark;
  final bool stretchHeight;
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  @override
  State<_IdealWorkflowStepCard> createState() => _IdealWorkflowStepCardState();
}

class _IdealWorkflowStepCardState extends State<_IdealWorkflowStepCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final step = widget.step;
    final accent = widget.accentColor;
    final interactive = widget.onOpenDestination != null;

    return MouseRegion(
      cursor: interactive ? SystemMouseCursors.click : SystemMouseCursors.basic,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        onTap: interactive
            ? () => widget.onOpenDestination!(step.destination)
            : null,
        child: AnimatedContainer(
          key: ValueKey('overview-ideal-workflow-step-${step.id}'),
          duration: const Duration(milliseconds: 140),
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: widget.isDark
                ? colors.surfaceContainerLow.withValues(
                    alpha: _hovered ? 0.98 : 0.9,
                  )
                : Colors.white.withValues(alpha: _hovered ? 1.0 : 0.96),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: accent.withValues(alpha: _hovered ? 0.82 : 0.42),
              width: _hovered ? 1.6 : 1.15,
            ),
            boxShadow: _hovered
                ? <BoxShadow>[
                    BoxShadow(
                      color: accent.withValues(alpha: 0.16),
                      blurRadius: 10,
                      offset: const Offset(0, 3),
                    ),
                  ]
                : <BoxShadow>[
                    BoxShadow(
                      color: Colors.black.withValues(
                        alpha: widget.isDark ? 0.16 : 0.04,
                      ),
                      blurRadius: 4,
                      offset: const Offset(0, 1),
                    ),
                  ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: widget.stretchHeight
                ? MainAxisSize.max
                : MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: accent.withValues(alpha: widget.isDark ? 0.2 : 0.14),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      step.stepNumber,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w900,
                        color: accent,
                      ),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: (widget.isDark
                                  ? const Color(0xFFFF9E5E)
                                  : const Color(0xFFEA580C))
                              .withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          step.aiTag,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 9.8,
                            fontWeight: FontWeight.w700,
                            color: widget.isDark
                                ? const Color(0xFFFFB27D)
                                : const Color(0xFFC2410C),
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Icon(step.icon, size: 16, color: accent),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      step.title,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                        height: 1.2,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                step.summary,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontSize: 11.5,
                  color: colors.onSurfaceVariant,
                  height: 1.38,
                ),
              ),
              if (widget.stretchHeight) const Spacer(),
              const SizedBox(height: 8),
              Wrap(
                spacing: 5,
                runSpacing: 4,
                children: [
                  for (final artifact in step.artifacts)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withValues(
                          alpha: widget.isDark ? 0.55 : 0.72,
                        ),
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.45),
                        ),
                      ),
                      child: Text(
                        artifact,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 9.8,
                          fontWeight: FontWeight.w600,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                ],
              ),
              if (interactive) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerRight,
                  child: InkWell(
                    key: ValueKey('overview-ideal-workflow-action-${step.id}'),
                    borderRadius: BorderRadius.circular(999),
                    onTap: () => widget.onOpenDestination!(step.destination),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 4,
                        vertical: 2,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Text(
                            step.actionLabel,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                              color: accent,
                            ),
                          ),
                          const SizedBox(width: 3),
                          Icon(
                            Icons.arrow_forward_rounded,
                            size: 13,
                            color: accent,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _WorkflowConnectorArrow extends StatelessWidget {
  const _WorkflowConnectorArrow({
    required this.horizontal,
    required this.color,
  });

  final bool horizontal;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (horizontal) {
      return SizedBox(
        width: 26,
        child: Center(
          child: CustomPaint(
            size: const Size(26, 20),
            painter: _WorkflowArrowPainter(
              horizontal: true,
              color: color.withValues(alpha: 0.85),
            ),
          ),
        ),
      );
    }
    return SizedBox(
      height: 22,
      child: Center(
        child: CustomPaint(
          size: const Size(20, 22),
          painter: _WorkflowArrowPainter(
            horizontal: false,
            color: color.withValues(alpha: 0.85),
          ),
        ),
      ),
    );
  }
}

class _WorkflowVerticalBridge extends StatelessWidget {
  const _WorkflowVerticalBridge({
    required this.color,
    required this.height,
  });

  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 24,
      height: height,
      child: CustomPaint(
        painter: _WorkflowArrowPainter(
          horizontal: false,
          color: color.withValues(alpha: 0.85),
        ),
      ),
    );
  }
}

class _WorkflowArrowPainter extends CustomPainter {
  const _WorkflowArrowPainter({
    required this.horizontal,
    required this.color,
  });

  final bool horizontal;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final stroke = Paint()
      ..color = color
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..style = PaintingStyle.stroke;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    if (horizontal) {
      final y = size.height / 2;
      final startX = 2.0;
      final tipX = size.width - 2.0;
      canvas.drawLine(Offset(startX, y), Offset(tipX - 6, y), stroke);
      final head = Path()
        ..moveTo(tipX, y)
        ..lineTo(tipX - 7.5, y - 4.5)
        ..lineTo(tipX - 7.5, y + 4.5)
        ..close();
      canvas.drawPath(head, fill);
    } else {
      final x = size.width / 2;
      final startY = 1.0;
      final tipY = size.height - 1.0;
      canvas.drawLine(Offset(x, startY), Offset(x, tipY - 5.5), stroke);
      final head = Path()
        ..moveTo(x, tipY)
        ..lineTo(x - 4.5, tipY - 7.0)
        ..lineTo(x + 4.5, tipY - 7.0)
        ..close();
      canvas.drawPath(head, fill);
    }
  }

  @override
  bool shouldRepaint(covariant _WorkflowArrowPainter oldDelegate) =>
      oldDelegate.horizontal != horizontal || oldDelegate.color != color;
}

class _WorkflowGridBackgroundPainter extends CustomPainter {
  const _WorkflowGridBackgroundPainter({
    required this.backgroundColor,
    required this.gridColor,
  });

  final Color backgroundColor;
  final Color gridColor;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = backgroundColor);
    final paint = Paint()
      ..color = gridColor
      ..strokeWidth = 0.65;
    const step = 24.0;
    for (double x = step; x < size.width; x += step) {
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), paint);
    }
    for (double y = step; y < size.height; y += step) {
      canvas.drawLine(Offset(0, y), Offset(size.width, y), paint);
    }
  }

  @override
  bool shouldRepaint(covariant _WorkflowGridBackgroundPainter oldDelegate) =>
      oldDelegate.backgroundColor != backgroundColor ||
      oldDelegate.gridColor != gridColor;
}

class _WorkflowDashedFramePainter extends CustomPainter {
  const _WorkflowDashedFramePainter({
    required this.color,
    required this.fillColor,
    required this.radius,
  });

  final Color color;
  final Color fillColor;
  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final rrect = RRect.fromRectAndRadius(
      (Offset.zero & size).deflate(0.75),
      Radius.circular(radius),
    );
    canvas.drawRRect(rrect, Paint()..color = fillColor);

    final path = Path()..addRRect(rrect);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25;
    const dashLength = 6.0;
    const gapLength = 5.0;

    for (final PathMetric metric in path.computeMetrics()) {
      double distance = 0;
      while (distance < metric.length) {
        final next = math.min(distance + dashLength, metric.length);
        canvas.drawPath(metric.extractPath(distance, next), stroke);
        distance += dashLength + gapLength;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _WorkflowDashedFramePainter oldDelegate) =>
      oldDelegate.color != color ||
      oldDelegate.fillColor != fillColor ||
      oldDelegate.radius != radius;
}

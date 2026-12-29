/// Bouton et boîte de dialogue pédagogique expliquant les notions clés de
/// chaque étape de `SuperSpecForge` et leur impact concret dans le processus
/// complet ([SpecForgeNotionsHelpButton], [SpecForgeNotionsHelpDialog],
/// [showSpecForgeNotionsHelpDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_stage.dart';
import '../landing/spec_forge_domain_behavior_view.dart';
import '../landing/spec_forge_solution_nodes.dart';

/// Bouton « Aide » réutilisable dans l'en-tête des ateliers du wizard SpecForge.
///
/// Ouvre [SpecForgeNotionsHelpDialog] pré-positionné sur [stage] afin
/// d'expliquer les notions de l'étape et leur impact dans tout le processus.
class SpecForgeNotionsHelpButton extends StatelessWidget {
  /// Crée le bouton d'aide associé à l'étape [stage].
  const SpecForgeNotionsHelpButton({
    required this.stage,
    this.buttonKey,
    this.label = 'Aide',
    super.key,
  });

  /// Étape ouverte par défaut à l'ouverture de la fenêtre d'aide.
  final SpecForgeStage stage;

  /// Clé optionnelle appliquée au bouton (par défaut `spec-notions-help-btn-<stage>`).
  final Key? buttonKey;

  /// Libellé affiché sur le bouton.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Comprendre les notions de « ${stage.title} » et leur impact dans le processus SpecForge',
      child: OutlinedButton.icon(
        key: buttonKey ?? ValueKey('spec-notions-help-btn-${stage.name}'),
        onPressed: () => showSpecForgeNotionsHelpDialog(
          context,
          initialStage: stage,
        ),
        icon: const Icon(Icons.help_outline_rounded, size: 16),
        label: Text(label),
      ),
    );
  }
}

/// Affiche le guide interactif des notions et impacts du processus SpecForge.
///
/// Lorsque [initialStage] est renseigné, le dialogue s'ouvre directement sur la
/// fiche de cette étape tout en permettant de consulter la vue d'ensemble et
/// toutes les autres étapes. [onOpenDestination] active les raccourcis de la
/// fiche « Approche DDD & BDD » : le dialogue se ferme avant la navigation.
Future<void> showSpecForgeNotionsHelpDialog(
  BuildContext context, {
  SpecForgeStage? initialStage,
  ValueChanged<SpecForgeSolutionDestination>? onOpenDestination,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => SpecForgeNotionsHelpDialog(
      initialStage: initialStage,
      onOpenDestination: onOpenDestination,
    ),
  );
}

/// Notion détaillée d'une étape SpecForge et son impact dans le processus.
@immutable
class _StageNotionGuide {
  const _StageNotionGuide({
    required this.title,
    required this.icon,
    required this.badge,
    required this.definition,
    required this.processImpact,
    required this.bestPractice,
  });

  final String title;
  final IconData icon;
  final String badge;
  final String definition;
  final String processImpact;
  final String bestPractice;
}

/// Guide complet d'une étape [SpecForgeStage].
@immutable
class _StageGuideData {
  const _StageGuideData({
    required this.stage,
    required this.roleInProcess,
    required this.inputs,
    required this.outputs,
    required this.notions,
  });

  final SpecForgeStage stage;
  final String roleInProcess;
  final List<String> inputs;
  final List<String> outputs;
  final List<_StageNotionGuide> notions;
}

/// Boîte de dialogue interactive détaillant les notions de chaque étape de
/// SpecForge et leurs impacts amont/aval.
class SpecForgeNotionsHelpDialog extends StatefulWidget {
  /// Crée le dialogue d'aide, optionnellement focalisé sur [initialStage].
  const SpecForgeNotionsHelpDialog({
    this.initialStage,
    this.onOpenDestination,
    super.key,
  });

  /// Étape initialement sélectionnée (`null` affiche la vue d'ensemble).
  final SpecForgeStage? initialStage;

  /// Callback optionnel des raccourcis de la fiche « Approche DDD & BDD ».
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  @override
  State<SpecForgeNotionsHelpDialog> createState() =>
      _SpecForgeNotionsHelpDialogState();
}

class _SpecForgeNotionsHelpDialogState
    extends State<SpecForgeNotionsHelpDialog> {
  // `null` correspond à la vue d'ensemble du processus complet.
  late SpecForgeStage? _selectedStage = widget.initialStage;
  static const String _domainBehaviorPage = 'domain_behavior';

  bool _showDomainBehavior = false;
  final ScrollController _detailScrollController = ScrollController();

  @override
  void dispose() {
    _detailScrollController.dispose();
    super.dispose();
  }

  void _selectStage(SpecForgeStage? stage) {
    if (_selectedStage == stage && !_showDomainBehavior) return;
    setState(() {
      _selectedStage = stage;
      _showDomainBehavior = false;
    });
    if (_detailScrollController.hasClients) {
      _detailScrollController.jumpTo(0);
    }
  }

  void _selectDomainBehavior() => setState(() {
    _selectedStage = null;
    _showDomainBehavior = true;
  });

  void _openDestination(SpecForgeSolutionDestination destination) {
    Navigator.of(context).pop();
    widget.onOpenDestination!(destination);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mediaSize = MediaQuery.sizeOf(context);
    final dialogWidth = (mediaSize.width * 0.84).clamp(520.0, 1080.0);
    final dialogHeight = (mediaSize.height * 0.80).clamp(400.0, 720.0);

    return AlertDialog(
      key: const ValueKey('spec-forge-notions-help-dialog'),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.menu_book_rounded,
              size: 20,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Aide — Notions & impacts dans SpecForge'),
                Text(
                  'Comprendre chaque concept métier et ce qu’il alimente dans les étapes suivantes, l’audit et les autres ateliers.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final useSideNav = constraints.maxWidth >= 680;
            if (!useSideNav) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildCompactSelector(context, colors),
                  const SizedBox(height: 10),
                  Expanded(child: _buildDetailPane(context, colors)),
                ],
              );
            }
            return Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 248,
                  child: _buildSideNavigation(context, colors),
                ),
                const SizedBox(width: 14),
                Expanded(child: _buildDetailPane(context, colors)),
              ],
            );
          },
        ),
      ),
      actions: [
        if (_selectedStage != null || _showDomainBehavior)
          TextButton.icon(
            key: const ValueKey('spec-help-overview-link-btn'),
            onPressed: () => _selectStage(null),
            icon: const Icon(Icons.account_tree_outlined, size: 16),
            label: const Text('Vue d’ensemble du processus'),
          ),
        FilledButton(
          key: const ValueKey('spec-help-close-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _buildCompactSelector(BuildContext context, ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: DropdownButton<Object?>(
        value: _showDomainBehavior ? _domainBehaviorPage : _selectedStage,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        items: [
          const DropdownMenuItem<Object?>(
            value: null,
            child: Text('0. Vue d’ensemble du processus SpecForge'),
          ),
          for (final stage in SpecForgeStage.values)
            DropdownMenuItem<Object?>(
              value: stage,
              child: Text(
                '${stage.stepNumber}. ${stage.title}'
                '${stage.isOptional ? ' (Optionnelle)' : ''}',
              ),
            ),
          const DropdownMenuItem<Object?>(
            value: _domainBehaviorPage,
            child: Text('Approche DDD & BDD'),
          ),
        ],
        onChanged: (value) => value == _domainBehaviorPage
            ? _selectDomainBehavior()
            : _selectStage(value as SpecForgeStage?),
      ),
    );
  }

  Widget _buildSideNavigation(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: ListView(
        padding: const EdgeInsets.all(8),
        children: [
          _NavStageTile(
            key: const ValueKey('spec-help-nav-overview'),
            selected: _selectedStage == null && !_showDomainBehavior,
            icon: Icons.account_tree_outlined,
            stepBadge: '0',
            title: 'Vue d’ensemble',
            subtitle: 'Chaîne SpecForge & aval',
            isOptional: false,
            onTap: () => _selectStage(null),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: Text(
              'ÉTAPES DU WIZARD (1 À 9)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          for (final stage in SpecForgeStage.values)
            _NavStageTile(
              key: ValueKey('spec-help-nav-${stage.name}'),
              selected: _selectedStage == stage,
              icon: stage.icon,
              stepBadge: '${stage.stepNumber}',
              title: stage.shortLabel,
              subtitle: stage.agentTitle,
              isOptional: stage.isOptional,
              onTap: () => _selectStage(stage),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: Text(
              'MÉTHODE',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          _NavStageTile(
            key: const ValueKey('spec-help-nav-domain-behavior'),
            selected: _showDomainBehavior,
            icon: Icons.hub_outlined,
            stepBadge: '+',
            title: 'Approche DDD & BDD',
            subtitle: 'Domaine, exemples & patterns',
            isOptional: false,
            onTap: _selectDomainBehavior,
          ),
        ],
      ),
    );
  }

  Widget _buildDetailPane(BuildContext context, ColorScheme colors) {
    final stage = _selectedStage;
    return Container(
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: _showDomainBehavior
          ? SpecForgeDomainBehaviorView(
              onOpenDestination: widget.onOpenDestination == null
                  ? null
                  : _openDestination,
            )
          : Scrollbar(
        controller: _detailScrollController,
        thumbVisibility: true,
        child: SingleChildScrollView(
          controller: _detailScrollController,
          padding: const EdgeInsets.all(16),
          child: stage == null
              ? _buildOverviewContent(context)
              : _buildStageContent(context, _stageGuides[stage]!),
        ),
      ),
    );
  }

  Widget _buildOverviewContent(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    const phases = <({
      String stepRange,
      String title,
      IconData icon,
      String summary,
      String impact,
    })>[
      (
        stepRange: 'Étapes 1 → 2',
        title: 'Alignement stratégique & Langage commun',
        icon: Icons.lightbulb_outline_rounded,
        summary:
            'Cadrage & Acteurs pose le problème, les objectifs, les personas, les contraintes et le hors-périmètre. Le Lexique métier fixe un vocabulaire unique partagé entre toutes les features du projet.',
        impact:
            'Ces deux étapes verrouillent le périmètre et la terminologie injectés dans tous les agents IA, les exports et l’Audit de cohérence.',
      ),
      (
        stepRange: 'Étape 3',
        title: 'Cahier d’exigence (Colonne vertébrale fonctionnelle)',
        icon: Icons.assignment_outlined,
        summary:
            'Structure les Modules, Exigences fonctionnelles (EXF-xxx + MoSCoW), Acteurs, Capacités fonctionnelles (scénarios) et Exigences non fonctionnelles (ENF-xxx).',
        impact:
            'Alimente directement l’amorçage Event Storming, la Recherche d’impact, l’Example Mapping, les Parcours/Écrans UX, les tests Gherkin et le découpage FinOps (WBS).',
      ),
      (
        stepRange: 'Étapes 4 → 7',
        title: 'Modélisation domaine, Données & Raffinement par l’exemple',
        icon: Icons.hub_outlined,
        summary:
            'Event Storming (4, optionnelle) modélise la chronologie métier ; Recherche d’impact (5, optionnelle) repère l’existant réutilisable ; Objets métiers (6) formalise le modèle JSON Schema ; Example Mapping (7, optionnelle) confronte les objets à des cas concrets.',
        impact:
            'Produit le modèle de données canonique (attributs, relations, cycles de vie) qui sert de socle aux Règles de gestion, à Design et à Build.',
      ),
      (
        stepRange: 'Étapes 8 → 9',
        title: 'Règles de gestion, Audit de cohérence & Handoff',
        icon: Icons.verified_outlined,
        summary:
            'Les Règles de gestion (RG-xxx) formalisent validations, calculs, transitions, droits et déclencheurs sur les objets métiers. Revue & Export audite la cohérence inter-étapes (COH-*) et génère les livrables.',
        impact:
            'Garantit la traçabilité complète avant de poursuivre vers les wizards UX, BDD/TDD, FinOps ou la promotion vers Design.',
      ),
    ];

    const downstreamTargets = <({
      IconData icon,
      String title,
      String feedsFrom,
      String description,
    })>[
      (
        icon: Icons.design_services_outlined,
        title: 'Wizard UX & Parcours',
        feedsFrom: 'Personas, Capacités fonctionnelles, Objets & Règles',
        description:
            'Transforme les capacités et modèles de données en parcours utilisateurs, routes de navigation, écrans et documents.',
      ),
      (
        icon: Icons.science_outlined,
        title: 'Wizard BDD / Gherkin & TDD',
        feedsFrom: 'EXF, Critères d’acceptation, Example Mapping & RG-xxx',
        description:
            'Génère les jeux de données (fixtures), scénarios Gherkin (.feature) et suites de tests unitaires TDD.',
      ),
      (
        icon: Icons.fact_check_outlined,
        title: 'Revue & Audit projet + FinOps',
        feedsFrom: 'EXF MoSCoW, Hotspots, Risques d’impact & Objets',
        description:
            'Évalue la maturité Go / No-Go inter-features puis estime la charge PERT, le WBS par module et les coûts Build/Run.',
      ),
      (
        icon: Icons.architecture_rounded,
        title: 'Design & Build',
        feedsFrom: 'Objets métiers, Event Storming, ENF & Règles RG-xxx',
        description:
            'Promeut les objets vers les Domaines applicatifs (Contrats, Use Cases/Sagas, Endpoints, ACL) puis génère les prompts et écrans.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                'Comment fonctionne le processus SpecForge ?',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'SpecForge guide la spécification d’une feature en 9 étapes progressives : '
                'chaque notion saisie en amont enrichit automatiquement le contexte IA, la détection d’incohérences '
                'et les ateliers aval (UX, QA, Chiffrage, Design et Build).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurface,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        Text(
          'Les 4 temps du wizard SpecForge',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final phase in phases)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Row(
                  children: [
                    Icon(phase.icon, size: 17, color: colors.primary),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        phase.stepRange,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        phase.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                Text(
                  phase.summary,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    height: 1.4,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Icon(
                      Icons.arrow_forward_rounded,
                      size: 14,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        phase.impact,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w500,
                          height: 1.35,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        Text(
          'Ce que SpecForge alimente ensuite',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final target in downstreamTargets)
              ConstrainedBox(
                constraints: const BoxConstraints(minWidth: 240, maxWidth: 360),
                child: Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 5,
                    children: [
                      Row(
                        children: [
                          Icon(target.icon, size: 16, color: colors.secondary),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              target.title,
                              style: theme.textTheme.labelLarge?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Text(
                        'Sources : ${target.feedsFrom}',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      Text(
                        target.description,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          height: 1.35,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
          ],
        ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.secondaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(
                'Notions transverses : Prisme & Étapes optionnelles',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '• Prisme (Rôle × Niveau dans la barre du haut) : adapte la densité d’affichage (Light / Normal / Expert) et les droits d’édition sans jamais supprimer vos données.\n'
                '• Étapes optionnelles (4. Event Storming, 5. Recherche d’impact, 7. Example Mapping) : activables/désactivables par feature depuis Initiatives & Features selon la complexité du besoin.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  height: 1.4,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStageContent(BuildContext context, _StageGuideData guide) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final stage = guide.stage;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 12,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: colors.primary.withValues(alpha: 0.35),
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Icon(stage.icon, size: 20, color: colors.primary),
                  Text(
                    'Étape ${stage.stepNumber}/9 · ${stage.title}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (stage.isOptional)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        'Optionnelle',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onTertiaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Agent IA : ${stage.agentTitle}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                guide.roleInProcess,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurface,
                  height: 1.45,
                ),
              ),
              Wrap(
                spacing: 12,
                runSpacing: 6,
                children: [
                  if (guide.inputs.isNotEmpty)
                    _FlowChipsRow(
                      label: 'Amont :',
                      icon: Icons.login_rounded,
                      items: guide.inputs,
                      background: colors.surfaceContainerHighest,
                      foreground: colors.onSurface,
                    ),
                  if (guide.outputs.isNotEmpty)
                    _FlowChipsRow(
                      label: 'Impact aval :',
                      icon: Icons.output_rounded,
                      items: guide.outputs,
                      background: colors.secondaryContainer.withValues(
                        alpha: 0.75,
                      ),
                      foreground: colors.onSecondaryContainer,
                    ),
                ],
              ),
            ],
          ),
        ),
        Text(
          'Notions de l’étape et impact dans SpecForge (${guide.notions.length})',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final notion in guide.notions)
          _NotionCard(notion: notion),
      ],
    );
  }
}

class _NavStageTile extends StatelessWidget {
  const _NavStageTile({
    required this.selected,
    required this.icon,
    required this.stepBadge,
    required this.title,
    required this.subtitle,
    required this.isOptional,
    required this.onTap,
    super.key,
  });

  final bool selected;
  final IconData icon;
  final String stepBadge;
  final String title;
  final String subtitle;
  final bool isOptional;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: selected
            ? colors.primaryContainer.withValues(alpha: 0.8)
            : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 11,
                  backgroundColor: selected
                      ? colors.primary
                      : colors.surfaceContainerHighest,
                  child: Text(
                    stepBadge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: selected
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Icon(
                  icon,
                  size: 16,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: selected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                                color: selected
                                    ? colors.onPrimaryContainer
                                    : colors.onSurface,
                              ),
                            ),
                          ),
                          if (isOptional)
                            Text(
                              'opt.',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                      Text(
                        subtitle,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _FlowChipsRow extends StatelessWidget {
  const _FlowChipsRow({
    required this.label,
    required this.icon,
    required this.items,
    required this.background,
    required this.foreground,
  });

  final String label;
  final IconData icon;
  final List<String> items;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Wrap(
      spacing: 6,
      runSpacing: 4,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: theme.colorScheme.onSurfaceVariant),
            const SizedBox(width: 4),
            Text(
              label,
              style: theme.textTheme.labelSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        for (final item in items)
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: background,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              item,
              style: theme.textTheme.labelSmall?.copyWith(
                color: foreground,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
      ],
    );
  }
}

class _NotionCard extends StatelessWidget {
  const _NotionCard({required this.notion});

  final _StageNotionGuide notion;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(13),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(11),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Icon(notion.icon, size: 17, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  notion.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  notion.badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          Text(
            notion.definition,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              height: 1.4,
            ),
          ),
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(
                    Icons.bolt_rounded,
                    size: 15,
                    color: colors.primary,
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurface,
                        height: 1.38,
                      ),
                      children: [
                        const TextSpan(
                          text: 'Impact dans SpecForge : ',
                          style: TextStyle(fontWeight: FontWeight.w700),
                        ),
                        TextSpan(text: notion.processImpact),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(
                  Icons.tips_and_updates_outlined,
                  size: 14,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  notion.bestPractice,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                    height: 1.35,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

const Map<SpecForgeStage, _StageGuideData> _stageGuides =
    <SpecForgeStage, _StageGuideData>{
      SpecForgeStage.vision: _StageGuideData(
        stage: SpecForgeStage.vision,
        roleInProcess:
            'Pose le cadre stratégique de la feature avant toute rédaction détaillée : pourquoi on construit cette fonctionnalité, pour qui, avec quelles limites et quelles contraintes.',
        inputs: <String>['Idée / Brief initial'],
        outputs: <String>[
          'Lexique (2)',
          'Cahier d’exigence (3)',
          'Event Storming (4)',
          'UX & Chiffrage',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Vision, Problème & Proposition de valeur',
            icon: Icons.lightbulb_outline_rounded,
            badge: 'Cadrage',
            definition:
                'Synthèse de l’idée, du problème métier adressé et de la valeur concrète apportée aux utilisateurs.',
            processImpact:
                'Injectés dans le contexte de tous les agents IA (étapes 2 à 9) pour garder des propositions cohérentes avec le besoin initial, et publiés en tête des exports Markdown/HTML.',
            bestPractice:
                'Restez orienté besoin métier et résultat attendu plutôt que solution technique prématurée.',
          ),
          _StageNotionGuide(
            title: 'Objectifs',
            icon: Icons.flag_outlined,
            badge: 'Mesurable',
            definition:
                'Résultats attendus (gains de temps, réduction d’erreurs, conformité, objectifs chiffrés) qui justifient la feature.',
            processImpact:
                'Guident la priorisation MoSCoW des exigences (étape 3) et servent de critères d’évaluation lors de la Revue & Audit projet.',
            bestPractice:
                'Formulez des objectifs courts et vérifiables afin de trancher facilement entre Must et Could.',
          ),
          _StageNotionGuide(
            title: 'Personas (Acteurs)',
            icon: Icons.groups_outlined,
            badge: 'Référentiel',
            definition:
                'Profils utilisateurs ou rôles opérationnels avec leurs objectifs et irritants (pain points).',
            processImpact:
                'Réutilisés directement comme Acteurs dans le Cahier d’exigence (EXF et Capacités fonctionnelles), comme acteurs ACT-* dans l’Event Storming, dans les règles d’habilitation (permission), les Parcours UX et les profils de coût. Un persona inutilisé déclenche une alerte de cohérence.',
            bestPractice:
                'Distinguez uniquement les rôles qui ont des droits, besoins ou écrans distincts.',
          ),
          _StageNotionGuide(
            title: 'Contraintes & Hors périmètre',
            icon: Icons.block_rounded,
            badge: 'Garde-fou',
            definition:
                'Limites imposées (réglementation, délais, OS, intégrations) et sujets explicitement exclus du lot.',
            processImpact:
                'Les contraintes nourrissent les ENF (étape 3), la Recherche d’impact (étape 5) et les ADR. Le hors-périmètre empêche les agents IA d’ajouter des exigences, objets ou règles hors scope.',
            bestPractice:
                'Notez explicitement ce qui est reporté en V2 pour éviter toute dérive lors des ateliers suivants.',
          ),
        ],
      ),
      SpecForgeStage.lexicon: _StageGuideData(
        stage: SpecForgeStage.lexicon,
        roleInProcess:
            'Établit le vocabulaire canonique partagé à l’échelle de tout le projet (Ubiquitous Language DDD) afin que métier, architecture, UX et tests parlent exactement la même langue.',
        inputs: <String>['Cadrage (1)', 'Glossaire d’entreprise'],
        outputs: <String>[
          'Cahier d’exigence (3)',
          'Event Storming (4)',
          'Objets métiers (6)',
          'Règles (8)',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Terme canonique & Définition',
            icon: Icons.menu_book_outlined,
            badge: 'Transverse projet',
            definition:
                'Nom officiel retenu pour un concept métier et sa définition sans ambiguïté, partagés entre toutes les features du projet.',
            processImpact:
                'Les agents IA de toutes les étapes ont pour consigne stricte d’utiliser ce terme exact dans les EXF, noms d’objets métiers, attributs, règles RG-xxx et scénarios Gherkin. L’analyseur d’usage mesure sa couverture.',
            bestPractice:
                'Préférez un nom singulier clair et vérifiez les homonymes entre domaines.',
          ),
          _StageNotionGuide(
            title: 'Synonymes, Sigles & Termes ambigus',
            icon: Icons.compare_arrows_rounded,
            badge: 'Anti-doublon',
            definition:
                'Variantes ou acronymes à unifier sous le terme canonique, ainsi que les faux-amis à distinguer (ex. Client facturé vs Site livré).',
            processImpact:
                'Évite qu’une même notion génère deux Objets métiers différents à l’étape 6 ou des règles contradictoires à l’étape 8 ; les agents IA ne doivent plus réintroduire les synonymes écartés.',
            bestPractice:
                'Documentez chaque sigle métier dès qu’il apparaît dans les échanges ou documents sources.',
          ),
          _StageNotionGuide(
            title: 'Conventions & Glossaire d’entreprise',
            icon: Icons.language_rounded,
            badge: 'Gouvernance',
            definition:
                'Règles transverses (devises HT/TTC, formats de dates, unités) et alignement avec le glossaire global de l’organisation.',
            processImpact:
                'L’audit de cohérence (COH-LEX-004/005) détecte automatiquement les termes proscrits ou dépréciés par l’entreprise jusque dans les noms d’Objets métiers.',
            bestPractice:
                'Importez d’abord les termes existants du glossaire d’entreprise avant de créer des néologismes.',
          ),
        ],
      ),
      SpecForgeStage.specifications: _StageGuideData(
        stage: SpecForgeStage.specifications,
        roleInProcess:
            'Colonne vertébrale fonctionnelle de SpecForge : traduit la vision en Modules, Exigences fonctionnelles (EXF), Acteurs, Capacités fonctionnelles et Exigences non fonctionnelles (ENF) traçables.',
        inputs: <String>['Cadrage & Personas (1)', 'Lexique métier (2)'],
        outputs: <String>[
          'Event Storming (4)',
          'Recherche d’impact (5)',
          'Example Mapping (7)',
          'UX · QA · FinOps',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Modules',
            icon: Icons.widgets_outlined,
            badge: 'Structurant',
            definition:
                'Sous-ensembles fonctionnels cohérents regroupant les exigences d’un même pan du besoin (ex. Structure analytique, Enveloppes CAPEX/OPEX).',
            processImpact:
                'Chaque module du Cahier d’exigence peut devenir un Bounded Context (.es.yaml) en Event Storming. Les modules structurent aussi la navigation UX, les lots WBS FinOps et l’audit de couverture.',
            bestPractice:
                'Visez 2 à 6 modules par feature : un module sans EXF associée sera signalé en cohérence.',
          ),
          _StageNotionGuide(
            title: 'Exigences fonctionnelles (EXF-xxx) & MoSCoW',
            icon: Icons.checklist_rtl_rounded,
            badge: 'Traçabilité EXF',
            definition:
                'Besoins métier unitaires dotés d’un code (EXF-001…), d’un module, d’acteurs et d’une priorité MoSCoW : Must (indispensable MVP), Should (important), Could (confort), Won’t (exclu du lot).',
            processImpact:
                'Référencées dans la Recherche d’impact, l’Example Mapping, l’Audit de cohérence et le chiffrage FinOps (priorité Must = périmètre MVP critique). Une EXF orpheline ou sans module remonte en alerte.',
            bestPractice:
                'Une EXF doit décrire un résultat observable et vérifiable ; évitez de mélanger plusieurs sujets dans une même EXF.',
          ),
          _StageNotionGuide(
            title: 'Critères d’acceptation',
            icon: Icons.fact_check_outlined,
            badge: 'Vérifiabilité',
            definition:
                'Conditions concrètes permettant de prouver qu’une EXF est correctement réalisée.',
            processImpact:
                'Servent de point de départ aux exemples verts de l’Example Mapping (étape 7), aux règles RG-xxx (étape 8) et à la génération des scénarios BDD / Gherkin dans le Wizard QA.',
            bestPractice:
                'Formulez des critères factuels et testables (seuils, statuts attendus, messages, délais).',
          ),
          _StageNotionGuide(
            title: 'Acteurs',
            icon: Icons.person_outline_rounded,
            badge: 'Rôles & Droits',
            definition:
                'Personas issus du Cadrage (ou ajoutés ici et synchronisés dans le Cadrage) reliés aux EXF et aux Capacités fonctionnelles.',
            processImpact:
                'Alimentent les couloirs d’acteurs ACT-* dans l’Event Storming, les matrices de droits (règles permission) et le ciblage par persona dans les Parcours UX.',
            bestPractice:
                'Vérifiez que chaque acteur déclaré porte au moins une EXF ou une Capacité fonctionnelle.',
          ),
          _StageNotionGuide(
            title: 'Capacités fonctionnelles (Use Cases)',
            icon: Icons.auto_stories_rounded,
            badge: 'Boîte noire',
            definition:
                'Scénarios d’interaction Acteur ↔ Système détaillant Préconditions, Scénario nominal, Scénarios alternatifs/erreurs et Postconditions.',
            processImpact:
                'Amorce les commandes/événements de l’Event Storming (étape 4), se relie à l’Example Mapping (étape 7), génère directement les Parcours & Écrans UX, les scénarios Gherkin et les Cas d’usage / Sagas dans Design.',
            bestPractice:
                'Utilisez-les pour capturer la promesse fonctionnelle vue par l’utilisateur ; l’Event Storming (étape 4) détaillera la mécanique interne événementielle.',
          ),
          _StageNotionGuide(
            title: 'Exigences non fonctionnelles (ENF-xxx)',
            icon: Icons.speed_rounded,
            badge: 'Qualité & SLAs',
            definition:
                'Exigences transverses de Performance, Sécurité, Ergonomie, Fiabilité, Conformité, Scalabilité ou Interopérabilité assorties d’une métrique cible.',
            processImpact:
                'Conditionnent les choix d’architecture (Recherche d’impact & ADR), les contraintes techniques de Build, les tests de charge/sécurité et les coûts d’infrastructure Run/Opex en FinOps.',
            bestPractice:
                'Précisez toujours une métrique chiffrée (ex. < 200 ms, chiffrement AES-256, RPO 15 min) dans targetMetric.',
          ),
        ],
      ),
      SpecForgeStage.eventStorming: _StageGuideData(
        stage: SpecForgeStage.eventStorming,
        roleInProcess:
            'Modélise la dynamique événementielle du métier dans le temps (« boîte blanche » DDD, format .es.yaml) pour préparer la frontière des agrégats, les règles réactives et les intégrations.',
        inputs: <String>[
          'Modules & Capacités (3)',
          'Acteurs (1)',
          'Catalogue Systèmes (Design)',
        ],
        outputs: <String>[
          'Objets métiers (6)',
          'Règles RG-xxx (8)',
          'Sagas & ACL (Design)',
          'Risques FinOps',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Bounded Context (.es.yaml)',
            icon: Icons.crop_free_rounded,
            badge: 'Frontière DDD',
            definition:
                'Document autonome représentant un sous-domaine métier cohérent avec son propre catalogue et sa frise chronologique.',
            processImpact:
                'Prépare le découpage en Domaines applicatifs dans Design ; les références inter-contextes (CTX:EVT-xx) identifient les besoins d’intégration asynchrone ou de Saga.',
            bestPractice:
                'Créez un document par module ou sous-domaine métier distinct plutôt qu’un flux monolithique.',
          ),
          _StageNotionGuide(
            title: 'Commande (Bleu) & Événement domaine (Orange)',
            icon: Icons.bolt_rounded,
            badge: 'Causalité',
            definition:
                'La Commande (verbe à l’infinitif) exprime l’intention ; l’Événement (participe passé, EVT-xx) ou les Outcomes (branches OU nominal/erreur) actent le résultat qui déclenche la suite (triggered_by, all_of, any_of).',
            processImpact:
                'Les payloads et data enrichissent les attributs des Objets métiers ; les outcomes et événements révèlent les états et transitions de cycle de vie et préparent les Use Cases CQRS / Sagas en Design.',
            bestPractice:
                'Respectez infinitif pour les commandes (« Valider le budget ») et participe passé en fin de nom pour les événements (« Budget validé »).',
          ),
          _StageNotionGuide(
            title: 'Agrégat (AGG-*) & Read Model (Vert)',
            icon: Icons.hub_outlined,
            badge: 'Modèle & Vues',
            definition:
                'L’Agrégat (Grand Jaune) est l’entité garante des invariants métier ; le Read Model (Vert) est la projection/écran consultée par l’acteur avant d’agir.',
            processImpact:
                'Les AGG-* alimentent et enrichissent les Objets métiers de l’étape 6. Les Read Models guident les DTO de lecture et les écrans UX.',
            bestPractice:
                'Gardez des agrégats centrés sur la cohérence transactionnelle et listez leurs attributs clés dans les données d’événements.',
          ),
          _StageNotionGuide(
            title: 'Politique (Violet) & Système externe (EXT-*)',
            icon: Icons.auto_awesome_motion_rounded,
            badge: 'Automatismes & ACL',
            definition:
                'La Politique automatise « Quand [événement], alors [commande] ». Le Système externe représente une API ou application tierce hors du domaine.',
            processImpact:
                'Chaque Politique peut être promue directement en Règle de gestion RG-xxx (type trigger) à l’étape 8. Les EXT-* alimentent les Outbound Mappings (ACL) dans Design.',
            bestPractice:
                'Reliez les EXT-* aux applications déjà déclarées dans Systèmes & Services quand elles existent.',
          ),
          _StageNotionGuide(
            title: 'Hotspot (Rose vif · HS-*)',
            icon: Icons.warning_amber_rounded,
            badge: 'Zone d’ombre',
            definition:
                'Question ouverte, désaccord métier ou risque technique relevé sur une étape du flux (sévérité + responsable + statut ouvert/résolu).',
            processImpact:
                'Tout hotspot ouvert reste signalé dans l’Audit de cohérence (étape 9) et peut être repris comme risque projet en FinOps. Une fois résolu, sa décision guide les étapes suivantes.',
            bestPractice:
                'Arbitrez les hotspots critiques avant de figer les Objets métiers et les Règles de gestion.',
          ),
        ],
      ),
      SpecForgeStage.impactAnalysis: _StageGuideData(
        stage: SpecForgeStage.impactAnalysis,
        roleInProcess:
            'Analyse le patrimoine existant du workspace (Design + autres features) avant la modélisation détaillée pour favoriser la réutilisation, éviter les doublons et anticiper les régressions.',
        inputs: <String>[
          'Cahier d’exigence (3)',
          'Event Storming (4)',
          'Catalogue Design & Features sœurs',
        ],
        outputs: <String>[
          'Objets métiers (6)',
          'Audit & Risques FinOps',
          'Promotion Design',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Impacts sur le patrimoine existant',
            icon: Icons.radar_rounded,
            badge: '4 axes SI',
            definition:
                'Détection des Domaines applicatifs, Applicatifs, Capacités et Objets métiers existants touchés par la nouvelle feature, avec stratégie (Réutiliser, Étendre, Modifier, Intégrer ou Créer).',
            processImpact:
                'Les impacts de type Objet métier passés au statut « Validé » alimentent directement l’étape 6 (« Alimenter Objets métiers ») en conservant leurs identifiants et attributs canoniques.',
            bestPractice:
                'Sollicitez d’abord l’agent Impact Architect dans le chat IA puis arbitrez chaque constat (Validé / Écarté) avec l’architecte.',
          ),
          _StageNotionGuide(
            title: 'Similitudes d’architecture',
            icon: Icons.architecture_rounded,
            badge: 'Patterns réutilisables',
            definition:
                'Recommandations issues des domaines existants (frontières de domaine, topologie Front/BFF/Service, mutualisation de capacités, Value Objects partagés, ACL/Sagas).',
            processImpact:
                'Les similitudes validées contraignent l’agent Domain Modeler (étape 6) à reprendre les Value Objects et conventions de domaine déjà éprouvés plutôt que de réinventer des structures.',
            bestPractice:
                'Inspectez les compromis (tradeoffs) avant d’accepter un couplage avec un domaine déjà validé.',
          ),
          _StageNotionGuide(
            title: 'Risques d’architecture',
            icon: Icons.shield_outlined,
            badge: 'Gouvernance',
            definition:
                'Points de vigilance liés aux évolutions d’actifs partagés (ex. compatibilité ascendante sur une feature déjà validée ou capacité en décommissionnement).',
            processImpact:
                'Remontent dans la synthèse de l’Audit de cohérence et servent à dimensionner les provisions pour risques dans l’estimation FinOps.',
            bestPractice:
                'Toute évolution sur un objet partagé doit rester additive pour ne pas casser les features sœurs.',
          ),
        ],
      ),
      SpecForgeStage.businessObjects: _StageGuideData(
        stage: SpecForgeStage.businessObjects,
        roleInProcess:
            'Définit le modèle de données canonique (JSON Schema & DSL YAML) et les cycles de vie métier. C’est le pivot central sur lequel s’appuient règles, tests, écrans et architecture.',
        inputs: <String>[
          'Lexique (2)',
          'Event Storming (4)',
          'Recherche d’impact (5)',
        ],
        outputs: <String>[
          'Example Mapping (7)',
          'Règles RG-xxx (8)',
          'UX · QA · Promotion Design',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Objet métier & Aggregate Root',
            icon: Icons.data_object_rounded,
            badge: 'Entité pivot',
            definition:
                'Entité métier structurée (max 200 attributs, tableaux imbriqués <= 200 lignes ; au-delà, objet séparé). Un Aggregate Root porte la cohérence transactionnelle d’un groupe d’entités.',
            processImpact:
                'Cible obligatoire des Règles de gestion (étape 8), base des tableaux Example Mapping (étape 7), source des Repositories JSON Schema pour les composants UI, et contrat promu vers Design.',
            bestPractice:
                'Respectez strictement le seuil de 200 lignes par tableau imbriqué et réutilisez les objets partagés via la synchronisation inter-features.',
          ),
          _StageNotionGuide(
            title: 'Attributs typés & Contraintes JSON Schema',
            icon: Icons.tune_rounded,
            badge: 'Validation & UI',
            definition:
                'Champs scalaire, énumération ou sous-objet enrichis par des contraintes JSON Schema (min/max, pattern, format, x-mask, x-searchable, x-database-index, x-enumNames, examples).',
            processImpact:
                'Pilotent automatiquement les masques de saisie et champs d’écrans UX, l’indexation BDD/recherche, les valeurs réalistes des fixtures QA et la génération des DTOs dans Design & Build.',
            bestPractice:
                'Renseignez des examples conformes aux contraintes sur chaque attribut : ils nourrissent les aperçus Seed et les tests.',
          ),
          _StageNotionGuide(
            title: 'Relations (1:1, 1:N, N:M)',
            icon: Icons.account_tree_outlined,
            badge: 'Graphe de données',
            definition:
                'Liens typés entre objets métiers indiquant la cardinalité et l’obligation.',
            processImpact:
                'Vérifiés par l’audit de cohérence (absence de cible manquante), traduits en clés/références dans les schémas YAML/JSON et exploités dans les écrans maître-détail UX.',
            bestPractice:
                'Préférez une relation vers un objet dédié dès qu’une collection dépasse 200 éléments.',
          ),
          _StageNotionGuide(
            title: 'Cycle de vie (États & Transitions)',
            icon: Icons.sync_rounded,
            badge: 'Machine à états',
            definition:
                'Liste des états possibles (dont un état initial et d’éventuels états terminaux) et transitions autorisées avec déclencheur et garde.',
            processImpact:
                'Synchronisé avec les événements Event Storming, sert de base aux règles RG-xxx de catégorie stateTransition (étape 8), aux badges/actions des écrans UX et aux scénarios de transition QA.',
            bestPractice:
                'Assurez-vous qu’au moins un état est marqué comme initial dès qu’un objet possède un statut évolutif.',
          ),
        ],
      ),
      SpecForgeStage.exampleMapping: _StageGuideData(
        stage: SpecForgeStage.exampleMapping,
        roleInProcess:
            'Atelier BDD à 4 couleurs permettant de challenger les Objets métiers et les règles pressenties à l’aide d’exemples concrets avant de figer les Règles de gestion.',
        inputs: <String>[
          'EXF & Capacités (3)',
          'Objets métiers (6)',
        ],
        outputs: <String>[
          'Affinage Objets (6)',
          'Règles RG-xxx (8)',
          'Scénarios Gherkin (QA)',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Story (Carte Jaune)',
            icon: Icons.sticky_note_2_outlined,
            badge: 'Périmètre',
            definition:
                'Sujet exploré, rattaché à un Objet métier cible (et optionnellement à une Capacité fonctionnelle ou des EXF).',
            processImpact:
                'Assure la traçabilité entre le Cahier d’exigence, l’Objet métier et les scénarios de test QA.',
            bestPractice:
                'Créez un tableau par objet ou comportement critique plutôt qu’un grand tableau fourre-tout.',
          ),
          _StageNotionGuide(
            title: 'Règle (Carte Bleue)',
            icon: Icons.rule_rounded,
            badge: 'Invariant',
            definition:
                'Énoncé d’une règle métier à illustrer par des exemples (validation, calcul, transition, droit, déclencheur).',
            processImpact:
                'Peut être promue directement en Règle de gestion formelle RG-xxx à l’étape 8 sans ressaisie.',
            bestPractice:
                'Si une règle nécessite trop d’exemples contradictoires, scindez-la en deux règles simples.',
          ),
          _StageNotionGuide(
            title: 'Exemple concret (Carte Verte)',
            icon: Icons.check_circle_outline_rounded,
            badge: 'Given / When / Then',
            definition:
                'Cas concret (nominal, limite boundary, erreur, transition, habilitation) avec valeurs d’entrée, résultat attendu et attributs éventuellement découverts.',
            processImpact:
                'Le bouton « Enrichir l’objet » injecte les valeurs d’exemple ou nouveaux attributs découverts directement dans le schéma de l’Objet métier (étape 6), et chaque exemple prépare les plans Gherkin (Wizard QA).',
            bestPractice:
                'Couvrez systématiquement les bornes exactes (ex. 499,99 vs 500,00) et les cas d’erreur.',
          ),
          _StageNotionGuide(
            title: 'Question / Zone d’ombre (Carte Rouge)',
            icon: Icons.help_center_outlined,
            badge: 'Point à trancher',
            definition:
                'Ambiguïté ou cas limite non tranché, relié à un objet ou attribut précis, avec son impact.',
            processImpact:
                'Toute question rouge non résolue génère une alerte dans l’Audit de cohérence (étape 9) tant qu’elle n’a pas reçu de réponse.',
            bestPractice:
                'Transformez chaque réponse validée en règle bleue et exemple vert associés.',
          ),
        ],
      ),
      SpecForgeStage.businessRules: _StageGuideData(
        stage: SpecForgeStage.businessRules,
        roleInProcess:
            'Formalise l’ensemble des règles métier exécutables et testables (RG-xxx), explicitement rattachées aux Objets métiers et attributs modélisés.',
        inputs: <String>[
          'Politiques Event Storming (4)',
          'Objets métiers (6)',
          'Example Mapping (7)',
        ],
        outputs: <String>[
          'Audit de cohérence (9)',
          'Tests BDD/TDD (QA)',
          'Design & Prompts Build',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Code RG-xxx & Priorité',
            icon: Icons.gavel_rounded,
            badge: 'Traçabilité RG',
            definition:
                'Identifiant unique séquentiel (RG-001…) accompagné d’un niveau de criticité (Critique, Haute, Moyenne, Basse).',
            processImpact:
                'Cité dans l’Audit de cohérence, les spécifications Design (Domain Layer), les tests Gherkin/TDD et les prompts Build pour garantir qu’aucune règle métier n’est oubliée dans le code.',
            bestPractice:
                'Conservez des codes RG-xxx stables même lorsque le libellé d’une règle est précisé.',
          ),
          _StageNotionGuide(
            title: 'Catégories de règles (5 types)',
            icon: Icons.category_outlined,
            badge: 'Typologie',
            definition:
                'Validation (intégrité/bornes), Calcul (formules/totaux), Transition d’état (gardes & effets), Habilitation (droits par persona), Déclencheur (actions automatiques).',
            processImpact:
                'Permet aux étapes Design et Build de placer chaque règle au bon endroit : validation DTO/formulaire, propriété calculée, garde de machine à états, contrôle RBAC ou handler d’événement.',
            bestPractice:
                'Évitez de mélanger un calcul et un contrôle d’habilitation dans la même règle.',
          ),
          _StageNotionGuide(
            title: 'Clauses formelles (Quand / Si / Alors / Message)',
            icon: Icons.code_rounded,
            badge: 'Spécification testable',
            definition:
                'Structure déterministe : Déclencheur (trigger), Condition logique (condition), Effet attendu (effect) et Message d’erreur utilisateur (errorMessage).',
            processImpact:
                'Fournit directement les messages d’erreur des écrans UX, les assertions des tests unitaires TDD (Wizard QA) et la logique métier générée dans Build.',
            bestPractice:
                'Nommez les attributs réels des objets dans Condition/Effet et rédigez un errorMessage compréhensible par l’utilisateur final.',
          ),
          _StageNotionGuide(
            title: 'Ciblage Objets & Attributs',
            icon: Icons.link_rounded,
            badge: 'Intégrité',
            definition:
                'Liens explicites vers targetObjectIds et targetAttributes concernés par la règle.',
            processImpact:
                'Contrôlés par SpecCoherenceAnalyzer : un objet cible supprimé ou un attribut inexistant est immédiatement signalé en erreur/avertissement.',
            bestPractice:
                'Vérifiez que chaque règle référence au moins un Objet métier existant.',
          ),
        ],
      ),
      SpecForgeStage.reviewExport: _StageGuideData(
        stage: SpecForgeStage.reviewExport,
        roleInProcess:
            'Dernier jalon du wizard métier : vérifie la cohérence transversale entre toutes les étapes, génère les livrables documentaires/techniques et orchestre le passage vers UX, QA ou Design.',
        inputs: <String>['Toutes les étapes (1 → 8)'],
        outputs: <String>[
          'Livrables MD / HTML / JSON / YAML',
          'Wizard UX & QA',
          'Promotion Design',
        ],
        notions: <_StageNotionGuide>[
          _StageNotionGuide(
            title: 'Audit de cohérence inter-étapes (COH-*)',
            icon: Icons.verified_outlined,
            badge: 'Qualité',
            definition:
                'Contrôle automatique (plus audit IA optionnel) croisant Lexique, Glossaire d’entreprise, Cadrage, Cahier d’exigence, Event Storming, Objets métiers, Example Mapping et Règles.',
            processImpact:
                'Détecte termes proscrits, acteurs ou EXF orphelins, règles ciblant des objets absents, dépassements des 200 attributs/lignes, hotspots ou questions rouges encore ouverts.',
            bestPractice:
                'Traitez toutes les erreurs bloquantes avant de clôturer l’étape ou de promouvoir vers Design.',
          ),
          _StageNotionGuide(
            title: 'Exports multi-formats',
            icon: Icons.download_rounded,
            badge: 'Livrables',
            definition:
                'Génération prête à l’emploi en Markdown/HTML (avec diagrammes Mermaid), JSON Schema + Seed, DSL YAML, Event Storming .es.yaml et JSON complet.',
            processImpact:
                'Permet de partager une spécification complète hors outil, de versionner des artefacts lisibles dans Git ou d’alimenter super_designer.',
            bestPractice:
                'Relisez l’aperçu Markdown avant revue métier ou archivage.',
          ),
          _StageNotionGuide(
            title: 'Passerelles aval (UX, BDD/TDD, Promotion Design)',
            icon: Icons.rocket_launch_outlined,
            badge: 'Handoff',
            definition:
                'Actions de continuité permettant d’ouvrir le Wizard UX & Parcours, le Wizard QA BDD/TDD ou de promouvoir les Objets métiers vers les Domaines applicatifs Design.',
            processImpact:
                'Clôture l’étape 9 et transmet l’ensemble du référentiel validé aux phases de conception d’interface, de test et d’architecture logicielle.',
            bestPractice:
                'Passez par le Wizard UX puis le Wizard BDD/TDD si la feature comporte des écrans ou règles critiques.',
          ),
        ],
      ),
    };

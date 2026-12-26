/// Bouton et boîte de dialogue pédagogique expliquant les notions clés de
/// chaque étape de l'atelier « Urbanisation & Context Map » et leur impact
/// concret dans `SpecForge` ([ContextMapNotionsHelpButton],
/// [ContextMapNotionsHelpDialog], [showContextMapNotionsHelpDialog]).
library;

import 'package:material_ui/material_ui.dart';

import 'context_map_wizard_stepper.dart';

/// Bouton « Aide » réutilisable dans l'en-tête de l'atelier
/// « Urbanisation & Context Map ».
///
/// Ouvre [ContextMapNotionsHelpDialog] pré-positionné sur [stage] afin
/// d'expliquer les notions de l'étape et leur impact dans tout le processus.
class ContextMapNotionsHelpButton extends StatelessWidget {
  /// Crée le bouton d'aide associé à l'étape [stage].
  const ContextMapNotionsHelpButton({
    required this.stage,
    this.buttonKey,
    this.label = 'Aide',
    super.key,
  });

  /// Étape ouverte par défaut à l'ouverture de la fenêtre d'aide.
  final ContextMapWizardStage stage;

  /// Clé optionnelle appliquée au bouton (par défaut `context-map-notions-help-btn-<stage>`).
  final Key? buttonKey;

  /// Libellé affiché sur le bouton.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Comprendre les notions de « ${stage.shortLabel} » et leur impact dans SpecForge',
      child: OutlinedButton.icon(
        key: buttonKey ?? ValueKey('context-map-notions-help-btn-${stage.name}'),
        onPressed: () => showContextMapNotionsHelpDialog(
          context,
          initialStage: stage,
        ),
        icon: const Icon(Icons.help_outline_rounded, size: 16),
        label: Text(label),
      ),
    );
  }
}

/// Affiche le guide interactif des notions et impacts de l'atelier
/// « Urbanisation & Context Map ».
///
/// Lorsque [initialStage] est renseigné, le dialogue s'ouvre directement sur la
/// fiche de cette étape tout en permettant de consulter la vue d'ensemble et
/// toutes les autres étapes.
Future<void> showContextMapNotionsHelpDialog(
  BuildContext context, {
  ContextMapWizardStage? initialStage,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => ContextMapNotionsHelpDialog(initialStage: initialStage),
  );
}

/// Notion détaillée d'une étape de cartographie SI et son impact dans SpecForge.
@immutable
class _ContextMapNotionGuide {
  const _ContextMapNotionGuide({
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

/// Guide complet d'une étape [ContextMapWizardStage].
@immutable
class _ContextMapStageGuideData {
  const _ContextMapStageGuideData({
    required this.stage,
    required this.roleInProcess,
    required this.inputs,
    required this.outputs,
    required this.notions,
  });

  final ContextMapWizardStage stage;
  final String roleInProcess;
  final List<String> inputs;
  final List<String> outputs;
  final List<_ContextMapNotionGuide> notions;
}

/// Boîte de dialogue interactive détaillant les notions de chaque étape de
/// l'atelier « Urbanisation & Context Map » et leurs impacts amont/aval.
class ContextMapNotionsHelpDialog extends StatefulWidget {
  /// Crée le dialogue d'aide, optionnellement focalisé sur [initialStage].
  const ContextMapNotionsHelpDialog({this.initialStage, super.key});

  /// Étape initialement sélectionnée (`null` affiche la vue d'ensemble).
  final ContextMapWizardStage? initialStage;

  @override
  State<ContextMapNotionsHelpDialog> createState() =>
      _ContextMapNotionsHelpDialogState();
}

class _ContextMapNotionsHelpDialogState
    extends State<ContextMapNotionsHelpDialog> {
  late ContextMapWizardStage? _selectedStage = widget.initialStage;
  final ScrollController _detailScrollController = ScrollController();

  @override
  void dispose() {
    _detailScrollController.dispose();
    super.dispose();
  }

  void _selectStage(ContextMapWizardStage? stage) {
    if (_selectedStage == stage) return;
    setState(() => _selectedStage = stage);
    if (_detailScrollController.hasClients) {
      _detailScrollController.jumpTo(0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mediaSize = MediaQuery.sizeOf(context);
    final dialogWidth = (mediaSize.width * 0.84).clamp(520.0, 1080.0);
    final dialogHeight = (mediaSize.height * 0.80).clamp(400.0, 720.0);

    return AlertDialog(
      key: const ValueKey('context-map-notions-help-dialog'),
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
                const Text('Aide — Urbanisation & Context Map'),
                Text(
                  'Comprendre chaque couche d’architecture (Capabilities, DDD, Applicatifs, C4) et son impact dans SpecForge.',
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
        if (_selectedStage != null)
          TextButton.icon(
            key: const ValueKey('context-map-help-overview-link-btn'),
            onPressed: () => _selectStage(null),
            icon: const Icon(Icons.account_tree_outlined, size: 16),
            label: const Text('Vue d’ensemble de l’atelier'),
          ),
        FilledButton(
          key: const ValueKey('context-map-help-close-btn'),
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
      child: DropdownButton<ContextMapWizardStage?>(
        value: _selectedStage,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        items: [
          const DropdownMenuItem<ContextMapWizardStage?>(
            value: null,
            child: Text('0. Vue d’ensemble de l’atelier'),
          ),
          for (final stage in ContextMapWizardStage.values)
            DropdownMenuItem<ContextMapWizardStage?>(
              value: stage,
              child: Text('${stage.stepNumber}. ${stage.shortLabel}'),
            ),
        ],
        onChanged: _selectStage,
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
            key: const ValueKey('context-map-help-nav-overview'),
            selected: _selectedStage == null,
            icon: Icons.account_tree_outlined,
            stepBadge: '0',
            title: 'Vue d’ensemble',
            subtitle: 'Continuum SI & impact aval',
            onTap: () => _selectStage(null),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: Text(
              'ÉTAPES DE L’ATELIER (1 À 5)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          for (final stage in ContextMapWizardStage.values)
            _NavStageTile(
              key: ValueKey('context-map-help-nav-${stage.name}'),
              selected: _selectedStage == stage,
              icon: stage.icon,
              stepBadge: '${stage.stepNumber}',
              title: stage.shortLabel,
              subtitle: stage.agentTitle,
              onTap: () => _selectStage(stage),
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
      child: Scrollbar(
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
        stepRange: 'Étape 1',
        title: 'Capability Map & Architecture Métier',
        icon: Icons.grid_view_rounded,
        summary:
            'Cartographie ce que l’entreprise fait (Capabilities L1/L2, Fonctions métier, Produits, Chaînes de valeur & Processus) et classe chaque capacité en Core, Supporting ou Generic.',
        impact:
            'Oriente les investissements, prépare le découpage en Bounded Contexts et justifie la stratégie « Build vs Buy ».',
      ),
      (
        stepRange: 'Étapes 2 → 3',
        title: 'Bounded Contexts & Context Map (DDD)',
        icon: Icons.account_tree_rounded,
        summary:
            'Découpe les domaines applicatifs en Bounded Contexts (avec Owner Team, APIs exposées et Events publiés), puis formalise leurs relations stratégiques (OHS/PL, ACL, CS, SK…) et dépendances techniques.',
        impact:
            'Verrouille les frontières de responsabilité entre équipes, détecte les couplages risqués (sharedDatabase, BBoM) et alimente la couche Domain et les mappings ACL.',
      ),
      (
        stepRange: 'Étapes 4 → 5',
        title: 'Applicatifs & Modèle C4 (L1 / L2 / L3)',
        icon: Icons.view_in_ar_outlined,
        summary:
            'Rattache les Fronts, BFF, Microservices, Workers et systèmes externes aux Bounded Contexts, puis projette l’ensemble en diagrammes C4 (System Context, Container & Component) avec flux et protocoles.',
        impact:
            'Fournit une vue technique exploitable dans le Plan en poupées russes, le Dossier Technique Mermaid et les prompts d’implémentation Build.',
      ),
    ];

    const downstreamTargets = <({
      IconData icon,
      String title,
      String feedsFrom,
      String description,
    })>[
      (
        icon: Icons.layers_rounded,
        title: 'Plan interactif du SI (Vue IcePanel en poupées russes)',
        feedsFrom: 'Capabilities, Bounded Contexts, Applicatifs & C4',
        description:
            'Permet de naviguer par zoom progressif depuis les Domaines et Capabilities jusqu’aux Services, APIs et Agrégats.',
      ),
      (
        icon: Icons.hub_outlined,
        title: 'Design Backend (Domain, Endpoints & ACL)',
        feedsFrom: 'Bounded Contexts, APIs exposées, Events & Relations DDD',
        description:
            'Les frontières DDD et relations ACL/OHS guident le découpage de la Couche Domain, des contrats OpenAPI/AsyncAPI et des adaptateurs sortants.',
      ),
      (
        icon: Icons.gavel_rounded,
        title: 'ADR MADR & Audit d’urbanisme',
        feedsFrom: 'Couplages, Dépendances critiques & Orphelins',
        description:
            'L’audit déterministe repère les capabilities sans BC, BC sans owner/applicatif, cycles ou couplages forts afin de déclencher les ADR associés.',
      ),
      (
        icon: Icons.construction_rounded,
        title: 'Build, Reverse Engineering & Dossier Technique',
        feedsFrom: 'Architecture complète (Étapes 1 → 5)',
        description:
            'Enrichit les prompts hexagonaux et consolide les diagrammes Mermaid C4/Context Map dans le Dossier Technique.',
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
                'Comment fonctionne l’atelier Urbanisation & Context Map ?',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Cet atelier relie la vision métier à l’architecture logicielle en 5 étapes progressives : '
                'chaque couche s’appuie sur la précédente, peut être amorcée automatiquement via « Synchroniser » '
                'et co-construite avec l’Architecte IA et ses outils d’audit.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurface,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        Text(
          'Les 3 temps du continuum d’urbanisme',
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
          'Ce que l’atelier alimente ensuite',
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
                'Outils transverses : Synchroniser, Filtres & Architecte IA',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '• Synchroniser : amorce ou complète de manière non destructive les Capabilities, Bounded Contexts, APIs/Events et conteneurs C4 à partir de vos Domaines, Applicatifs et Specs.\n'
                '• Filtres globaux au-dessus des étapes (Recherche, Domaine, Bounded Context, Classification DDD, Équipe, Maturité, Pattern DDD, Mode d’échange, Criticité, Type d’applicatif, Type C4, Non rattachés) : restent synchronisés sur toutes les étapes et sont injectés dans le contexte du chat IA.\n'
                '• Aperçu & Export Mermaid : génère à tout moment le dossier complet avec diagrammes Mermaid (Capability Map, Context Map, C4Context & C4Container).',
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

  Widget _buildStageContent(
    BuildContext context,
    _ContextMapStageGuideData guide,
  ) {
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
                    'Étape ${stage.stepNumber}/5 · ${stage.shortLabel}',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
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
        for (final notion in guide.notions) _NotionCard(notion: notion),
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
    required this.onTap,
    super.key,
  });

  final bool selected;
  final IconData icon;
  final String stepBadge;
  final String title;
  final String subtitle;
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
                      Text(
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

  final _ContextMapNotionGuide notion;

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

const Map<ContextMapWizardStage, _ContextMapStageGuideData> _stageGuides =
    <ContextMapWizardStage, _ContextMapStageGuideData>{
      ContextMapWizardStage.capabilityMap: _ContextMapStageGuideData(
        stage: ContextMapWizardStage.capabilityMap,
        roleInProcess:
            'Décrit ce que l’organisation sait faire indépendamment de l’organigramme ou des outils techniques : capacités métier L1/L2, fonctions, produits, chaînes de valeur et processus.',
        inputs: <String>[
          'Domaines applicatifs',
          'Cadrage & Cahier d’exigence',
          'Glossaire d’entreprise',
        ],
        outputs: <String>[
          'Bounded Contexts (2)',
          'Plan IcePanel',
          'Audit d’urbanisme',
        ],
        notions: <_ContextMapNotionGuide>[
          _ContextMapNotionGuide(
            title: 'Business Capabilities L1 / L2 (ArchiMate Strategy)',
            icon: Icons.grid_view_rounded,
            badge: 'Couche Strategy',
            definition:
                'Savoir-faire métier stables que l’entreprise possède, organisés sur 2 niveaux (racines L1 et sous-capacités L2), indépendants des applications et de la technologie.',
            processImpact:
                'Reliées aux Domaines, Bounded Contexts et réalisées par les Fonctions applicatives (relation ArchiMate Realization), elles structurent le niveau supérieur du Plan en poupées russes.',
            bestPractice:
                'Formulez toujours en groupe nominal métier (ex. « Gestion des identités et accès »), jamais par un verbe d’action ou le nom d’un logiciel (ce sont des Application Functions).',
          ),
          _ContextMapNotionGuide(
            title: 'Classification stratégique (Core / Supporting / Generic)',
            icon: Icons.stars_outlined,
            badge: 'Priorisation DDD',
            definition:
                'Distingue le cœur différenciant de l’entreprise (Core), les capacités spécifiques de support (Supporting) et les commodités standards (Generic).',
            processImpact:
                'Guide l’effort de modélisation DDD, les choix « Build vs Buy » dans Applicatifs (4) et déclenche des alertes d’audit lorsqu’un Core dépend d’un autre contexte sans protection.',
            bestPractice:
                'Réservez « Core » aux 20 % de capacités qui créent un avantage concurrentiel réel.',
          ),
          _ContextMapNotionGuide(
            title: 'Fonctions métier & Produits',
            icon: Icons.inventory_2_outlined,
            badge: 'Organisation',
            definition:
                'Regroupent respectivement les unités fonctionnelles de l’entreprise et les produits numériques ou offres délivrés aux utilisateurs.',
            processImpact:
                'Enrichissent le contexte de l’Architecte IA et alignent la gouvernance produit avec les Bounded Contexts et les équipes propriétaires.',
            bestPractice:
                'Reliez chaque Produit aux Capabilities qu’il concrétise pour éviter les doublons entre équipes.',
          ),
          _ContextMapNotionGuide(
            title: 'Chaînes de valeur (Value Streams) & Processus métier',
            icon: Icons.route_rounded,
            badge: 'Flux bout en bout',
            definition:
                'Séquences d’étapes créant de la valeur pour un bénéficiaire (Value Streams) et processus opérationnels détaillés traversant plusieurs capacités.',
            processImpact:
                'Aident à vérifier que les découpages en Bounded Contexts et les flux événementiels couvrent bien le parcours métier de bout en bout.',
            bestPractice:
                'Partez des Value Streams majeurs avant de figer les frontières des Bounded Contexts.',
          ),
        ],
      ),
      ContextMapWizardStage.boundedContexts: _ContextMapStageGuideData(
        stage: ContextMapWizardStage.boundedContexts,
        roleInProcess:
            'Matérialise les frontières sémantiques et organisationnelles du Domain-Driven Design : à l’intérieur d’un Bounded Context, chaque terme du langage ubiquitaire possède un sens unique et précis.',
        inputs: <String>[
          'Capability Map (1)',
          'Domaines applicatifs',
          'Lexique & Objets métiers',
        ],
        outputs: <String>[
          'Context Map (3)',
          'Applicatifs (4)',
          'Modèle C4 (5)',
          'Couche Domain',
        ],
        notions: <_ContextMapNotionGuide>[
          _ContextMapNotionGuide(
            title: 'Bounded Context & Domaine fonctionnel',
            icon: Icons.workspaces_outline,
            badge: 'Frontière DDD',
            definition:
                'Sous-entité autonome rattachée à un FunctionalDomain (1 Domaine peut contenir N Bounded Contexts), avec son périmètre de modèle et son langage propre.',
            processImpact:
                'Constitue les nœuds principaux du Context Map (étape 3), du Plan IcePanel et du regroupement C4 ; garantit l’isolation des modèles de données Design.',
            bestPractice:
                'Scindez un domaine dès qu’un même mot (ex. « Client » ou « Commande ») recouvre des règles et attributs différents selon le contexte.',
          ),
          _ContextMapNotionGuide(
            title: 'Owner Team & Langage ubiquitaire',
            icon: Icons.groups_outlined,
            badge: 'Team Topologies',
            definition:
                'Équipe produit/engineering responsable du Bounded Context et glossaire des concepts clés partagés en son sein.',
            processImpact:
                'Aligne l’architecture logicielle sur la loi de Conway inversée et signale en audit tout Bounded Context sans propriétaire identifié.',
            bestPractice:
                'Visez une règle simple : 1 Bounded Context = 1 Owner Team clairement identifiée.',
          ),
          _ContextMapNotionGuide(
            title: 'APIs exposées (Synchrones)',
            icon: Icons.api_rounded,
            badge: 'Contrats entrants',
            definition:
                'Interfaces synchrones publiées par le contexte (protocole REST/gRPC/GraphQL, route/endpoint, SLA et service porteur).',
            processImpact:
                'Documente les contrats Open Host Service dans le Context Map et prépare la conception détaillée dans « Points d’entrée entrants ».',
            bestPractice:
                'Exposez des contrats orientés cas d’usage métier plutôt que des CRUD bruts de tables.',
          ),
          _ContextMapNotionGuide(
            title: 'Events publiés (Asynchrones)',
            icon: Icons.bolt_rounded,
            badge: 'Domain Events',
            definition:
                'Événements métier nommés au passé composé (ex. `OrderValidated`) publiés sur un topic/canal avec leur payload clé.',
            processImpact:
                'Alimente les flux asynchrones du Context Map, les contrats AsyncAPI et le découplage événementiel entre contextes.',
            bestPractice:
                'Publiez uniquement des faits métier immuables avec l’identifiant et les données strictement utiles aux consommateurs.',
          ),
        ],
      ),
      ContextMapWizardStage.contextMap: _ContextMapStageGuideData(
        stage: ContextMapWizardStage.contextMap,
        roleInProcess:
            'Cartographie les interactions stratégiques (relations DDD) et les couplages techniques entre Bounded Contexts et systèmes externes sur un graphe interactif et une matrice dédiée.',
        inputs: <String>[
          'Bounded Contexts (2)',
          'Applicatifs externes',
          'Mappings sortants',
        ],
        outputs: <String>[
          'Modèle C4 (5)',
          'Mappings sortants (ACL)',
          'ADR & Audit SI',
        ],
        notions: <_ContextMapNotionGuide>[
          _ContextMapNotionGuide(
            title: 'Relations DDD orientées (Upstream → Downstream)',
            icon: Icons.arrow_forward_rounded,
            badge: 'Stratégique',
            definition:
                'Définit le rapport de force et de traduction entre fournisseur (Upstream) et consommateur (Downstream) : OHS/PL (service ouvert + contrat publié), ACL (couche anti-corruption), Customer-Supplier (CS) ou Conformist (CF).',
            processImpact:
                'Les relations ACL justifient directement la création d’adaptateurs dans « Mapping sortant (ACL) » ; un Core en Conformist ou couplé à un BBoM déclenche une alerte d’audit.',
            bestPractice:
                'Protégez systématiquement vos contextes Core par une ACL face aux systèmes legacy ou éditeurs externes.',
          ),
          _ContextMapNotionGuide(
            title: 'Relations symétriques & Zones legacy',
            icon: Icons.handshake_outlined,
            badge: 'Gouvernance',
            definition:
                'Partnership (P, co-évolution), Shared Kernel (SK, noyau partagé gouverné), Separate Ways (SW, découplage assumé) et Big Ball of Mud (BBoM, legacy à isoler).',
            processImpact:
                'Rend explicites les dépendances d’équipes (Shared Kernel, Partnership) afin d’arbitrer les ADR transverses et d’éviter les couplages implicites.',
            bestPractice:
                'Limitez les Shared Kernels aux Value Objects véritablement invariants et documentez-les.',
          ),
          _ContextMapNotionGuide(
            title: 'Dépendances techniques & Criticité',
            icon: Icons.cable_rounded,
            badge: 'Couplage runtime',
            definition:
                'Liens techniques concrets (`syncApi`, `asyncEvent`, `sharedDatabase`, `batchFile`, `librarySdk`) assortis d’un niveau de criticité (`low` à `critical`), d’un protocole et d’un contrat.',
            processImpact:
                'L’audit détecte les cycles de dépendances et signale les anti-patterns critiques comme `sharedDatabase` entre deux Bounded Contexts distincts.',
            bestPractice:
                'Remplacez toute `sharedDatabase` entre contextes par une API ou un flux événementiel asynchrone.',
          ),
          _ContextMapNotionGuide(
            title: 'Graphe interactif & Matrice Relations / Dépendances',
            icon: Icons.hub_outlined,
            badge: 'Visualisation',
            definition:
                'Double vue : canevas déplaçable/zoomable avec auto-disposition et badges Core/Supporting/Generic, ou tableau complet CRUD.',
            processImpact:
                'Permet de manipuler visuellement la topologie et d’exporter immédiatement le diagramme Mermaid Context Map dans le Dossier Technique.',
            bestPractice:
                'Utilisez « Auto-disposition » après ajout de nouveaux contextes puis ajustez les positions clés manuellement.',
          ),
        ],
      ),
      ContextMapWizardStage.applications: _ContextMapStageGuideData(
        stage: ContextMapWizardStage.applications,
        roleInProcess:
            'Fait le pont concret entre l’architecture DDD (Bounded Contexts) et le parc applicatif réel (Fronts, BFF, Microservices, Workers, Outils OSS et Systèmes externes).',
        inputs: <String>[
          'Catalogue Applicatifs',
          'Bounded Contexts (2)',
        ],
        outputs: <String>[
          'Modèle C4 (5)',
          'Plan IcePanel',
          'Build & Tech Stacks',
        ],
        notions: <_ContextMapNotionGuide>[
          _ContextMapNotionGuide(
            title: 'Applicatifs (Application Components) & Fonctions applicatives',
            icon: Icons.apps_rounded,
            badge: 'Couche Application',
            definition:
                'Classification de chaque Application Component (`webFront`, `mobileApp`, `bff`, `microservice`, `worker`, `ossTool`, `externalApp`) et de ses Application Functions (fonctions et sous-fonctions internes portées par le composant).',
            processImpact:
                'Détermine automatiquement le type de conteneur C4 (`webApp`, `bff`, `apiService`, `worker`, `externalSystem`) lors de la synchronisation ; les Application Functions réalisent les Business Capabilities (Realization) sans jamais les remplacer.',
            bestPractice:
                'Séparez les BFF des microservices métier et décrivez dans chaque applicatif ses Application Functions (ex. « Authentifier un salarié sur le portail CSE ») plutôt que dans la Capability Map.',
          ),
          _ContextMapNotionGuide(
            title: 'Rattachement Applicatifs ↔ Bounded Contexts',
            icon: Icons.link_rounded,
            badge: 'Alignement',
            definition:
                'Association 1-clic entre chaque applicatif déployable et le ou les Bounded Contexts qu’il implémente.',
            processImpact:
                'Permet de vérifier que chaque Bounded Context est porté par un applicatif réel et alimente l’imbrication du Plan en poupées russes.',
            bestPractice:
                'Privilégiez des microservices dédiés à un seul Bounded Context afin de préserver l’autonomie de déploiement.',
          ),
          _ContextMapNotionGuide(
            title: 'Détection des applicatifs orphelins',
            icon: Icons.warning_amber_rounded,
            badge: 'Hygiène SI',
            definition:
                'Repère les applicatifs internes qui ne sont encore rattachés à aucun Bounded Context.',
            processImpact:
                'Évite les angles morts lors de la projection C4 et des audits de cohérence d’urbanisme.',
            bestPractice:
                'Résolvez les orphelins avant de passer à l’étape Modèle C4 pour obtenir un diagramme L2 complet.',
          ),
        ],
      ),
      ContextMapWizardStage.c4Model: _ContextMapStageGuideData(
        stage: ContextMapWizardStage.c4Model,
        roleInProcess:
            'Traduit la cartographie métier et applicative en diagrammes d’architecture logicielle normalisés C4 (Context, Container, Component) et en syntaxe Mermaid exportable.',
        inputs: <String>[
          'Bounded Contexts (2)',
          'Context Map (3)',
          'Applicatifs (4)',
        ],
        outputs: <String>[
          'Diagrammes Mermaid C4',
          'Dossier Technique',
          'Plan IcePanel',
        ],
        notions: <_ContextMapNotionGuide>[
          _ContextMapNotionGuide(
            title: 'C4 Niveau 1 · System Context',
            icon: Icons.public_rounded,
            badge: 'Vue macro',
            definition:
                'Positionne le système étudié au centre face à ses Acteurs humains (`Person` / `Person_Ext`) et aux systèmes externes partenaires.',
            processImpact:
                'Sert de synthèse exécutive dans le Dossier Technique et aide à valider le périmètre d’intégration dès le cadrage.',
            bestPractice:
                'Gardez le Niveau 1 lisible : regroupez les utilisateurs par rôle métier réel et n’y affichez pas les bases de données internes.',
          ),
          _ContextMapNotionGuide(
            title: 'C4 Niveau 2 · Container Diagram',
            icon: Icons.dns_outlined,
            badge: 'Déploiement logique',
            definition:
                'Détaille les unités exécutables et stockages (`webApp`, `mobileApp`, `bff`, `apiService`, `worker`, `database`, `messageBroker`, `cache`, `externalSystem`) avec technologie et protocole.',
            processImpact:
                'Se synchronise avec vos Applicatifs et Bounded Contexts, et vérifie que chaque bloc technique critique est bien représenté dans l’architecture.',
            bestPractice:
                'Précisez toujours la technologie et le protocole sur les flux (ex. `HTTPS / REST`, `Kafka / AsyncAPI`).',
          ),
          _ContextMapNotionGuide(
            title: 'C4 Niveau 3 · Component Diagram',
            icon: Icons.extension_outlined,
            badge: 'Structure interne',
            definition:
                'Zoome à l’intérieur d’un conteneur sur ses composants applicatifs : Contrôleurs, Use Cases, Agrégats Domain, Ports/Repositories et Adaptateurs ACL.',
            processImpact:
                'Relie la cartographie macro aux briques hexagonales de Design (Couche Domain, Use Cases, Endpoints et Mappings sortants).',
            bestPractice:
                'Réservez le Niveau 3 aux conteneurs Core complexes ou critiques plutôt que de détailler chaque utilitaire.',
          ),
          _ContextMapNotionGuide(
            title: 'Flux C4 & Aperçu / Export Mermaid',
            icon: Icons.description_outlined,
            badge: 'Livrable',
            definition:
                'Interactions orientées entre acteurs, conteneurs et systèmes compilées automatiquement en blocs `C4Context` et `C4Container` Mermaid.',
            processImpact:
                'Génère instantanément une documentation vivante versionnable dans Git via « Aperçu & Export Mermaid » et le Dossier Technique complet.',
            bestPractice:
                'Utilisez des verbes d’action concis sur chaque relation (ex. « Valide la commande via »).',
          ),
        ],
      ),
    };

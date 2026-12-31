/// Bouton et boîte de dialogue pédagogique expliquant le fonctionnement des
/// calculs FinOps, des formules PERT/P80/EMV/TCO et du pré-chiffrage
/// automatique sur chaque étape du wizard Coûts IT
/// ([CostCalculationHelpButton], [CostCalculationHelpDialog],
/// [showCostCalculationHelpDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/cost/cost_forge_stage.dart';

/// Bouton « Aide » réutilisable dans l'en-tête de chacune des 4 étapes du
/// wizard Coûts IT.
///
/// Ouvre [CostCalculationHelpDialog] pré-positionné sur [stage] afin
/// d'expliquer les formules de calcul, le pré-chiffrage automatique et l'impact
/// des paramètres de l'étape.
class CostCalculationHelpButton extends StatelessWidget {
  /// Crée le bouton d'aide associé à l'étape [stage].
  const CostCalculationHelpButton({
    required this.stage,
    this.buttonKey,
    this.label = 'Aide',
    super.key,
  });

  /// Étape ouverte par défaut à l'ouverture de la fenêtre d'aide.
  final CostForgeStage stage;

  /// Clé optionnelle appliquée au bouton (par défaut `cost-help-btn-<stage>`).
  final Key? buttonKey;

  /// Libellé affiché sur le bouton.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Comprendre les formules de calcul et le pré-chiffrage de « ${stage.shortLabel} »',
      child: OutlinedButton.icon(
        key: buttonKey ?? ValueKey('cost-help-btn-${stage.name}'),
        onPressed: () =>
            showCostCalculationHelpDialog(context, initialStage: stage),
        icon: const Icon(Icons.help_outline_rounded, size: 16),
        label: Text(label),
      ),
    );
  }
}

/// Affiche le guide interactif des calculs FinOps et du pré-chiffrage
/// automatique du wizard Coûts IT.
///
/// Lorsque [initialStage] est renseigné, le dialogue s'ouvre directement sur
/// la fiche de cette étape tout en permettant de consulter la vue d'ensemble et
/// les 3 autres étapes.
Future<void> showCostCalculationHelpDialog(
  BuildContext context, {
  CostForgeStage? initialStage,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => CostCalculationHelpDialog(initialStage: initialStage),
  );
}

@immutable
class _CostHelpTopic {
  const _CostHelpTopic({
    required this.title,
    required this.icon,
    required this.badge,
    required this.summary,
    this.formula,
    required this.details,
    required this.tip,
  });

  final String title;
  final IconData icon;
  final String badge;
  final String summary;
  final String? formula;
  final List<String> details;
  final String tip;
}

@immutable
class _CostStageGuideData {
  const _CostStageGuideData({
    required this.stage,
    required this.roleInCalculation,
    required this.inputs,
    required this.outputs,
    required this.topics,
  });

  final CostForgeStage stage;
  final String roleInCalculation;
  final List<String> inputs;
  final List<String> outputs;
  final List<_CostHelpTopic> topics;
}

/// Boîte de dialogue interactive expliquant le fonctionnement des calculs
/// FinOps (TJM, PERT, P80, ratios transverses, gains IA, pré-chiffrage
/// automatique, Run OPEX, Risques EMV et TCO 1/3/5 ans).
class CostCalculationHelpDialog extends StatefulWidget {
  /// Crée le dialogue d'aide de calcul, optionnellement focalisé sur [initialStage].
  const CostCalculationHelpDialog({this.initialStage, super.key});

  /// Étape initialement sélectionnée (`null` affiche la vue d'ensemble).
  final CostForgeStage? initialStage;

  @override
  State<CostCalculationHelpDialog> createState() =>
      _CostCalculationHelpDialogState();
}

class _CostCalculationHelpDialogState extends State<CostCalculationHelpDialog> {
  late CostForgeStage? _selectedStage = widget.initialStage;
  final ScrollController _detailScrollController = ScrollController();

  @override
  void dispose() {
    _detailScrollController.dispose();
    super.dispose();
  }

  void _selectStage(CostForgeStage? stage) {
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
    final dialogHeight = (mediaSize.height * 0.80).clamp(400.0, 740.0);

    return AlertDialog(
      key: const ValueKey('cost-calculation-help-dialog'),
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
              Icons.calculate_outlined,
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
                const Text('Aide — Comment fonctionne le calcul des coûts IT'),
                Text(
                  'Formules PERT/P80, pré-chiffrage automatique depuis la Spec, ratios transverses, gains IA, OPEX Run, risques EMV et TCO.',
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
                  _buildCompactSelector(colors),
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
            key: const ValueKey('cost-help-overview-link-btn'),
            onPressed: () => _selectStage(null),
            icon: const Icon(Icons.account_tree_outlined, size: 16),
            label: const Text('Vue d’ensemble du calcul'),
          ),
        FilledButton(
          key: const ValueKey('cost-help-close-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _buildCompactSelector(ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: DropdownButton<CostForgeStage?>(
        value: _selectedStage,
        isExpanded: true,
        underline: const SizedBox.shrink(),
        items: [
          const DropdownMenuItem<CostForgeStage?>(
            value: null,
            child: Text('0. Vue d’ensemble du moteur FinOps'),
          ),
          for (final stage in CostForgeStage.values)
            DropdownMenuItem<CostForgeStage?>(
              value: stage,
              child: Text('${stage.stepNumber}. ${stage.title}'),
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
          _CostNavStageTile(
            key: const ValueKey('cost-help-nav-overview'),
            selected: _selectedStage == null,
            icon: Icons.account_tree_outlined,
            stepBadge: '0',
            title: 'Vue d’ensemble',
            subtitle: 'Chaîne de calcul & pré-chiffrage',
            onTap: () => _selectStage(null),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(8, 10, 8, 4),
            child: Text(
              'ÉTAPES DE CHIFFRAGE (1 À 4)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurfaceVariant,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.5,
              ),
            ),
          ),
          for (final stage in CostForgeStage.values)
            _CostNavStageTile(
              key: ValueKey('cost-help-nav-${stage.name}'),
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

    const steps = <({
      CostForgeStage stage,
      String formula,
      String summary,
    })>[
      (
        stage: CostForgeStage.rateCardAssumptions,
        formula:
            'TJM actif (Interne / Externe / Moyenne Hybride) · Abaques PERT · Ratios transverses · Gains IA',
        summary:
            'Fixe les paramètres directeurs du chiffrage : devise, mode de réalisation, cible d’utilisateurs, grille TJM, abaques T-shirt (XS à 3XL), pourcentages transverses et accélération IA.',
      ),
      (
        stage: CostForgeStage.buildWbs,
        formula:
            'E = (O + 4M + P) / 6 · WBS P80 = Σ E + 0,8416 × √(Σ Var) · Build = (WBS + Transverses) × (1 + Aléas%)',
        summary:
            'Estime chaque lot de réalisation en T-shirt, jours fixes ou PERT 3 points, rattaché aux exigences, objets métiers, écrans UX et tests BDD/TDD, puis calcule les enveloppes MVP, V1 et Cible.',
      ),
      (
        stage: CostForgeStage.runOpex,
        formula:
            'Année N = Coût annuel Année 1 × (1 + Croissance%)^(N - 1) · Coût/user = Run mensuel / Cible utilisateurs',
        summary:
            'Projette sur 1 à 5 ans les coûts récurrents Cloud, bases de données, APIs/LLM, licences SaaS, sécurité et MCO/TMA avec croissance annuelle composée.',
      ),
      (
        stage: CostForgeStage.tcoReviewExport,
        formula:
            'EMV = (Jours × Proba% × TJM) + (Fixe × Proba%) · TCO(N ans) = Build Cible + Σ EMV + Cumul Run(1..N)',
        summary:
            'Valorise les risques budgétaires en EMV, exécute l’audit de cohérence FinOps (couverture 360° des artefacts) et consolide le TCO 1/3/5 ans pour l’export Markdown, CSV et JSON.',
      ),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(
                'Un moteur FinOps 100 % déterministe, assisté par l’IA',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Tous les totaux, percentiles P80, économies IA, projections Run pluriannuelles et TCO sont recalculés instantanément par le moteur déterministe CostCalculator. '
                'L’IA et le pré-chiffrage automatique proposent ou enrichissent les postes, mais les formules financières restent strictement reproductibles et vérifiables.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurface,
                  height: 1.45,
                ),
              ),
            ],
          ),
        ),
        Text(
          'Chaîne de calcul sur les 4 étapes',
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        for (final item in steps)
          InkWell(
            borderRadius: BorderRadius.circular(10),
            onTap: () => _selectStage(item.stage),
            child: Container(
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
                      Icon(item.stage.icon, size: 17, color: colors.primary),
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
                          'Étape ${item.stage.stepNumber}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onPrimaryContainer,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          item.stage.title,
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                  Text(
                    item.summary,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  _FormulaBox(formula: item.formula),
                ],
              ),
            ),
          ),
        Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: colors.secondaryContainer.withValues(alpha: 0.35),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: colors.outlineVariant),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.auto_fix_high_rounded,
                    size: 17,
                    color: colors.secondary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Comment fonctionne le pré-chiffrage automatique (« Pré-chiffrer depuis la Spec ») ?',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                'Le pré-chiffrage automatique (CostAutoSeeder) est idempotent et non destructif : il n’écrase jamais vos postes existants et n’ajoute que les éléments manquants.\n'
                '• WBS Build : scanne les exigences fonctionnelles (EF/EXF), objets métiers, écrans UX, features BDD, suites TDD et ENF (sécurité/scalabilité/conformité) non couverts, et calcule une taille T-shirt initiale selon leur complexité.\n'
                '• Socle Run OPEX : uniquement si la liste Run est vide, crée un socle par défaut (Cloud Prod, Staging/Dev, BDD managée, MCO/TMA et API IA/LLM si mentionnée ou >= 1 000 utilisateurs).\n'
                '• Risques EMV : convertit chaque Hotspot Event Storming non couvert en risque budgétaire pondéré selon sa sévérité.',
                style: theme.textTheme.bodySmall?.copyWith(height: 1.45),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildStageContent(BuildContext context, _CostStageGuideData guide) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            color: colors.primaryContainer.withValues(alpha: 0.4),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 8,
            children: [
              Row(
                children: [
                  Icon(guide.stage.icon, size: 20, color: colors.primary),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primary,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      'Étape ${guide.stage.stepNumber}/4',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      guide.stage.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                guide.roleInCalculation,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurface,
                  height: 1.45,
                ),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final input in guide.inputs)
                    _FlowTagChip(
                      icon: Icons.login_rounded,
                      label: 'Entrée : $input',
                      color: colors.secondaryContainer,
                      foreground: colors.onSecondaryContainer,
                    ),
                  for (final output in guide.outputs)
                    _FlowTagChip(
                      icon: Icons.logout_rounded,
                      label: 'Produit : $output',
                      color: colors.tertiaryContainer,
                      foreground: colors.onTertiaryContainer,
                    ),
                ],
              ),
            ],
          ),
        ),
        for (final topic in guide.topics) _CostHelpTopicCard(topic: topic),
      ],
    );
  }
}

class _CostNavStageTile extends StatelessWidget {
  const _CostNavStageTile({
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
        color: selected ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Container(
                  width: 24,
                  height: 24,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    color: selected
                        ? colors.primary
                        : colors.surfaceContainerHighest,
                    shape: BoxShape.circle,
                  ),
                  child: Text(
                    stepBadge,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: selected
                          ? colors.onPrimary
                          : colors.onSurfaceVariant,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.labelLarge?.copyWith(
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
                          color: selected
                              ? colors.onPrimaryContainer.withValues(alpha: 0.8)
                              : colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Icon(
                  icon,
                  size: 16,
                  color: selected
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _CostHelpTopicCard extends StatelessWidget {
  const _CostHelpTopicCard({required this.topic});

  final _CostHelpTopic topic;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Icon(topic.icon, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  topic.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  topic.badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          Text(
            topic.summary,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              height: 1.45,
            ),
          ),
          if (topic.formula != null) _FormulaBox(formula: topic.formula!),
          for (final detail in topic.details)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '• ',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Expanded(
                  child: Text(
                    detail,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: colors.surface,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.tips_and_updates_outlined,
                  size: 15,
                  color: colors.tertiary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    topic.tip,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurface,
                      height: 1.35,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FormulaBox extends StatelessWidget {
  const _FormulaBox({required this.formula});

  final String formula;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(Icons.functions_rounded, size: 15, color: colors.primary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              formula,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w600,
                color: colors.onSurface,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _FlowTagChip extends StatelessWidget {
  const _FlowTagChip({
    required this.icon,
    required this.label,
    required this.color,
    required this.foreground,
  });

  final IconData icon;
  final String label;
  final Color color;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

const Map<CostForgeStage, _CostStageGuideData> _stageGuides =
    <CostForgeStage, _CostStageGuideData>{
      CostForgeStage.rateCardAssumptions: _CostStageGuideData(
        stage: CostForgeStage.rateCardAssumptions,
        roleInCalculation:
            'Cette étape définit les règles financières de référence appliquées à tous les calculs Build, Run et Risques : TJM actifs selon le mode de delivery, calibres T-shirt PERT, ratios transverses, gains de productivité IA et volumétrie cible d’utilisateurs.',
        inputs: <String>[
          'Grille tarifaire d’entreprise (optionnelle)',
          'Périmètre projet & complexité',
        ],
        outputs: <String>[
          'TJM effectifs par profil',
          'Abaques T-shirt O/M/P',
          'Ratios transverses & gains IA',
        ],
        topics: <_CostHelpTopic>[
          _CostHelpTopic(
            title: 'TJM effectif & Mode de réalisation',
            icon: Icons.badge_outlined,
            badge: 'Valorisation j/h → €',
            summary:
                'Chaque profil dispose d’un TJM interne (coût chargé) et d’un TJM externe (ESN / prestataire). Le mode contractuel choisit automatiquement le taux utilisé dans tous les lots WBS et risques.',
            formula:
                'Interne = TJM_int · Régie/Forfait = TJM_ext · Hybride = (TJM_int + TJM_ext) / 2',
            details: <String>[
              'Si un lot référence un profil absent, le moteur se replie automatiquement sur le premier profil de sa discipline.',
              'Les boutons « Importer Grille Entreprise » et « Sauver en Grille Entreprise » synchronisent vos TJM, abaques T-shirt, ratios et gains IA à l’échelle du workspace.',
            ],
            tip:
                'Changer de mode de réalisation met immédiatement à jour l’ensemble des budgets Build, P80, Risques EMV et TCO sans modifier vos charges en jours/homme.',
          ),
          _CostHelpTopic(
            title: 'Cible utilisateurs (volumétrie active)',
            icon: Icons.groups_outlined,
            badge: 'Dimensionnement Run',
            summary:
                'Représente le nombre d’utilisateurs actifs attendus en production. Ce paramètre n’augmente pas le Build directement : il pilote le dimensionnement Run OPEX et les ratios unitaires.',
            formula:
                'Coût mensuel / utilisateur = Run mensuel Année 1 / Cible utilisateurs',
            details: <String>[
              'À l’étape 3 (Run & Cloud), il calcule le KPI de coût mensuel par utilisateur.',
              'Lors du pré-chiffrage automatique du socle Run, le seuil >= 1 000 utilisateurs passe l’infra Cloud Prod de 180 à 450 €/mois, la BDD managée de 120 à 280 €/mois et active une ligne API IA/LLM à 350 €/mois.',
              'Il est transmis à l’agent IA Cloud & FinOps Architect pour dimensionner compute, licences SaaS, APIs tierces et support.',
            ],
            tip:
                'Les raccourcis (100, 1 000, 10 000, 50 000) couvrent les paliers courants, mais l’agent IA peut enregistrer n’importe quelle cible exacte >= 1.',
          ),
          _CostHelpTopic(
            title: 'Simulateur d’accélération IA',
            icon: Icons.bolt_rounded,
            badge: 'Gains 0 à 90 %',
            summary:
                'Permet de comparer en temps réel un chiffrage classique et un chiffrage assisté par IA selon des pourcentages de gain réglables par discipline.',
            formula: 'Charge_IA = Charge_PERT × (1 - Gain_discipline% / 100)',
            details: <String>[
              'Valeurs par défaut : Backend 25 %, Frontend/UX 25 %, Data & Intégrations 20 %, QA/BDD 35 %, DevSecOps 15 %, Pilotage & Specs 20 %.',
              'Un lot WBS marqué « non éligible IA » conserve sa charge classique à 100 %.',
              'Lorsque l’accélération IA est activée, les gains Pilotage, DevSecOps et QA s’appliquent aussi aux activités transverses correspondantes.',
            ],
            tip:
                'L’indicateur « Économie IA » mesure l’écart complet (WBS direct + activités transverses + provision d’aléas) entre le scénario classique et le scénario assisté par IA.',
          ),
          _CostHelpTopic(
            title: 'Ratios transverses, Contingence & Abaques T-shirt',
            icon: Icons.tune_rounded,
            badge: 'Forfaits Build',
            summary:
                'Les activités transverses sont ajoutées automatiquement en pourcentage de la charge WBS directe, suivies d’une provision pour aléas.',
            formula:
                'Transverses = (PM% + ArchiDevOps% + QA%) × Σ WBS · Aléas = Contingence% × (Σ WBS + Transverses)',
            details: <String>[
              'Défauts : Pilotage 15 %, Architecture/DevOps 10 %, Recette/QA transverse 10 %, Contingence/Aléas 15 %.',
              'Chaque activité transverse est valorisée au TJM effectif du profil correspondant (PM, DevSecOps, QA).',
              'Abaques T-shirt PERT par défaut (O / M / P) : XS = 0,5/1/2 (1,1 j/h), S = 1/2/4 (2,2 j/h), M = 3/5/8 (5,2 j/h), L = 6/10/16 (10,3 j/h), XL = 12/20/32 (20,7 j/h), 2XL = 24/40/64 (41,3 j/h), 3XL = 48/80/128 (82,7 j/h).',
            ],
            tip:
                'Pour éviter tout double comptage, ne créez pas de lots WBS génériques de gestion de projet ou de CI/CD courant si ces ratios sont déjà > 0 %.',
          ),
        ],
      ),
      CostForgeStage.buildWbs: _CostStageGuideData(
        stage: CostForgeStage.buildWbs,
        roleInCalculation:
            'Cette étape décompose le projet en lots Build traçables (WBS-001…) et calcule les charges espérées PERT, l’enveloppe prudente P80, les coûts directs/transverses et la comparaison par lotissement MoSCoW.',
        inputs: <String>[
          'TJM, abaques T-shirt, ratios & gains IA (Étape 1)',
          'Exigences, Objets, Écrans UX, BDD & TDD',
        ],
        outputs: <String>[
          'Lots WBS chiffrés & traçables',
          'Budgets MVP / V1 / Cible & P80',
        ],
        topics: <_CostHelpTopic>[
          _CostHelpTopic(
            title: 'Formule PERT 3 points et 3 modes de saisie',
            icon: Icons.functions_rounded,
            badge: 'O / M / P',
            summary:
                'En ingénierie logicielle, les dérapages sont asymétriques vers le haut. La formule PERT pondère 3 bornes (Optimiste O, Probable M, Pessimiste P) pour obtenir une moyenne réaliste et mesurer l’incertitude.',
            formula:
                'E = (O + 4M + P) / 6 · σ = (P - O) / 6 · Variance = σ²',
            details: <String>[
              'Taille T-shirt (XS..3XL) : un clic applique directement les bornes O/M/P du barème défini à l’étape 1.',
              'Jours/homme fixe : saisit un nombre unique d et pose O = M = P = d (variance nulle, aucune incertitude ajoutée).',
              'PERT 3 points sur mesure : saisit librement O, M et P ; le moteur trie automatiquement pour garantir 0 <= O <= M <= P.',
            ],
            tip:
                'Exemple : un lot M (3 / 5 / 8 j/h) donne E = (3 + 20 + 8) / 6 = 5,17 j/h (affiché 5,2 j/h), légèrement au-dessus du nominal pour refléter le risque de dérive.',
          ),
          _CostHelpTopic(
            title: 'Charge & Budget prudents P80 (portefeuille)',
            icon: Icons.shield_outlined,
            badge: 'Confiance 80 %',
            summary:
                'Plutôt que d’additionner tous les pires cas P (irréaliste), le moteur agrège les variances statistiques des lots pour calculer le 80e percentile (z = 0,8416).',
            formula:
                'WBS_P80 = Σ E + 0,8416 × √(Σ Var) · Budget_P80 = Budget_Build × (WBS_P80 / Σ E)',
            details: <String>[
              'Plus un projet comporte de lots indépendants, plus les aléas positifs et négatifs se compensent partiellement.',
              'Le KPI « WBS Direct » affiche la charge PERT classique (Σ E) et son P80, tandis que « Charge Totale » et « Budget Build » intègrent les ratios transverses, les aléas et l’accélération IA active.',
              'Les camemberts « Répartition par métier » ventilent la charge et le coût des lots WBS directs. La barre de charge totale montre la part du WBS direct, des charges transverses et de la provision pour aléas, avec les gains IA s’ils sont activés.',
              'Le filtre de discipline permet de cocher plusieurs métiers et de revenir à « Toutes disciplines ». Comme le périmètre, il met à jour les KPI, les graphiques et la liste des lots ; la recherche et le filtre de modération ne modifient que la liste.',
            ],
            tip:
                'Utilisez le Budget Build pour le pilotage opérationnel et l’enveloppe P80 pour sécuriser une demande budgétaire auprès d’un sponsor.',
          ),
          _CostHelpTopic(
            title: 'Pré-chiffrage automatique depuis la Spec',
            icon: Icons.auto_fix_high_rounded,
            badge: 'Idempotent & sûr',
            summary:
                'Le bouton « Pré-chiffrer depuis la Spec » parcourt tous les artefacts du projet qui ne sont pas encore rattachés à un lot WBS et crée automatiquement des lots calibrés par heuristiques de complexité.',
            details: <String>[
              'Exigences fonctionnelles (EF/EXF) → Backend : score = nb critères d’acceptation + nb acteurs (<= 2 → S, <= 5 → M, > 5 → L).',
              'Objets métiers → Data : score = attributs + 2×relations + états + transitions (<= 4 → XS, <= 10 → S, <= 22 → M, > 22 → L).',
              'Écrans UX → Frontend/UX : calibrés selon le pattern d’écran, le nombre de zones/slots et d’actions.',
              'Features Gherkin BDD & Suites TDD → QA/BDD : calibrées selon le nombre de scénarios ou de cas unitaires.',
              'ENF sécurité / scalabilité / conformité → DevSecOps : taille S ou M selon la métrique cible et le détail.',
              'Ajoute également le socle Run (si vide) et les risques EMV liés aux Hotspots Event Storming non couverts.',
            ],
            tip:
                'L’opération est strictement additive : relancer le pré-chiffrage après avoir ajouté de nouvelles exigences ne crée que les lots manquants sans toucher à vos ajustements.',
          ),
          _CostHelpTopic(
            title: 'Filtres MoSCoW (MVP, V1, Cible, Tout)',
            icon: Icons.filter_alt_outlined,
            badge: 'Lotissement',
            summary:
                'Les filtres recalculent dynamiquement tous les KPI Build (WBS Direct, Charge Totale, Budget Build, P80 et Économie IA) pour arbitrer le périmètre.',
            details: <String>[
              'MVP (Must) : uniquement les lots indispensables.',
              'V1 (Must + Should) : MVP + lots importants.',
              'Cible (Must + Should + Could) : périmètre nominal retenu par défaut dans le TCO de l’étape 4.',
              'Tout (incl. Won’t) : inclut aussi les lots reportés pour mesurer le coût d’un périmètre étendu.',
            ],
            tip:
                'Les lots « Won’t » restent documentés et chiffrés mais sont exclus du TCO cible tant qu’ils ne sont pas remontés en Could/Should/Must.',
          ),
        ],
      ),
      CostForgeStage.runOpex: _CostStageGuideData(
        stage: CostForgeStage.runOpex,
        roleInCalculation:
            'Cette étape modélise les dépenses récurrentes d’exploitation (OPEX) sur 5 ans : infrastructure Cloud, bases de données, APIs tierces, inférence IA/LLM, licences SaaS, sécurité et MCO/TMA.',
        inputs: <String>[
          'Devise & Cible utilisateurs (Étape 1)',
          'Exigences non fonctionnelles & intégrations',
        ],
        outputs: <String>[
          'Run mensuel / annuel (Année 1)',
          'Projections OPEX cumulées 3 ans et 5 ans',
        ],
        topics: <_CostHelpTopic>[
          _CostHelpTopic(
            title: 'Mensualisation, annualisation & croissance composée',
            icon: Icons.trending_up_rounded,
            badge: 'Projection 1..5 ans',
            summary:
                'Chaque poste actif (enabled = true) est ramené sur une base mensuelle et annuelle en Année 1, puis projeté sur les années 2 à 5 selon son taux de croissance annuelle.',
            formula:
                'Période = Coût_unitaire × Quantité · Année_N = Année_1 × (1 + Croissance% / 100)^(N - 1)',
            details: <String>[
              'Cycle mensuel : Année 1 = Période × 12 · Cycle annuel : Mensuel lissé = Période / 12.',
              'Cumul 3 ans = Année 1 + Année 2 + Année 3 · Cumul 5 ans = Somme des années 1 à 5.',
              'Un taux négatif (jusqu’à -50 %) permet de modéliser une dégressivité ou une optimisation FinOps (ex. Reserved Instances).',
            ],
            tip:
                'Décochez un poste Run pour tester son retrait de la simulation OPEX/TCO sans perdre sa configuration.',
          ),
          _CostHelpTopic(
            title: 'Socle Run pré-chiffré automatiquement',
            icon: Icons.cloud_sync_outlined,
            badge: 'Amorçage OPEX',
            summary:
                'Le bouton « Ajouter socle Run » (ou le pré-chiffrage global) initialise un socle cohérent uniquement lorsque aucun poste Run n’existe encore.',
            details: <String>[
              'Infrastructure Cloud Production : 180 €/mois (< 1 000 utilisateurs) ou 450 €/mois (>= 1 000), croissance +10 %/an.',
              'Environnements Staging & Dev : 90 €/mois, croissance +5 %/an.',
              'Base de données managée & Sauvegardes : 120 €/mois (< 1 000) ou 280 €/mois (>= 1 000), croissance +10 %/an.',
              'Forfait MCO / TMA & Support : 1 200 €/mois, croissance +3 %/an.',
              'Consommation API IA / Tokens LLM : ajoutée si la spec mentionne l’IA/LLM ou si cible >= 1 000 (150 ou 350 €/mois, +15 %/an).',
            ],
            tip:
                'Les « Presets rapides » permettent d’ajouter en un clic un poste type dans chacune des 7 catégories OPEX.',
          ),
          _CostHelpTopic(
            title: 'Coût mensuel par utilisateur actif',
            icon: Icons.person_outline_rounded,
            badge: 'Unit Economics',
            summary:
                'Permet de vérifier la viabilité économique du service (tarification SaaS, coût interne par collaborateur).',
            formula: 'Coût / utilisateur = Run mensuel Année 1 / Cible utilisateurs',
            details: <String>[
              'Se met à jour dès que vous modifiez un poste Run ou la cible d’utilisateurs à l’étape 1.',
            ],
            tip:
                'Comparez ce coût unitaire à la valeur métier ou au prix d’abonnement envisagé pour valider le business model.',
          ),
        ],
      ),
      CostForgeStage.tcoReviewExport: _CostStageGuideData(
        stage: CostForgeStage.tcoReviewExport,
        roleInCalculation:
            'Cette étape consolide le Coût Complet de Possession (TCO) à 1, 3 et 5 ans en combinant le Build Cible, les provisions de risques probabilisés (EMV) et le cumul Run OPEX, puis vérifie la cohérence FinOps avant export.',
        inputs: <String>[
          'Build Cible effectif (Étape 2)',
          'Cumul Run OPEX 1/3/5 ans (Étape 3)',
          'Hotspots Event Storming & Risques',
        ],
        outputs: <String>[
          'TCO 1 / 3 / 5 ans',
          'Audit FinOps & Dossier MD / CSV / JSON',
        ],
        topics: <_CostHelpTopic>[
          _CostHelpTopic(
            title: 'Calcul du TCO 1 an / 3 ans / 5 ans',
            icon: Icons.analytics_outlined,
            badge: 'CAPEX + Risques + OPEX',
            summary:
                'Le TCO agrège l’investissement initial retenu (Build Cible effectif : IA ou classique selon l’option active), la réserve risques EMV et les coûts d’exploitation cumulés.',
            formula:
                'TCO(N ans) = Build_Cible_effectif + Σ EMV_Risques + Cumul_Run_OPEX(1..N)',
            details: <String>[
              'Build_Cible_effectif correspond au périmètre « Cible (Must + Should + Could) » incluant transverses et aléas.',
              'Les tableaux comparatifs présentent simultanément MVP, V1, Cible, Classique vs Assisté IA et l’enveloppe prudente P80.',
            ],
            tip:
                'Sur 3 à 5 ans, le Run OPEX (Cloud + TMA) dépasse souvent le Build initial : le TCO évite de sous-estimer le coût réel de possession.',
          ),
          _CostHelpTopic(
            title: 'Provisions Risques EMV & pré-chiffrage Hotspots',
            icon: Icons.warning_amber_rounded,
            badge: 'Espérance mathématique',
            summary:
                'Chaque risque budgétaire est valorisé en EMV (Expected Monetary Value) en pondérant son impact en jours/homme et son surcoût forfaitaire par sa probabilité de survenance.',
            formula:
                'EMV = (Impact_jours × Proba% / 100 × TJM_profil) + (Coût_fixe × Proba% / 100)',
            details: <String>[
              'Lors du pré-chiffrage automatique, chaque Hotspot Event Storming non couvert génère un risque calibré selon sa sévérité :',
              'Bloquant → 70 % / 10 j/h · Élevé → 55 % / 7 j/h · Moyen → 40 % / 5 j/h · Faible → 20 % / 2 j/h.',
            ],
            tip:
                'Les risques EMV couvrent des incertitudes identifiées et nommées (ex. intégration tiers, conformité), en complément de la contingence générale Build.',
          ),
          _CostHelpTopic(
            title: 'Audit de cohérence FinOps & Exports',
            icon: Icons.fact_check_outlined,
            badge: 'Contrôle 360°',
            summary:
                'L’analyseur déterministe (CostCoherenceAnalyzer) contrôle automatiquement la complétude et la validité financière avant export.',
            details: <String>[
              'COST-EF-UNCOVERED / COST-UX-UNCOVERED : exigences Must/Should ou écrans UX non rattachés à un lot WBS.',
              'COST-PROFILE-MISSING / COST-ZERO-RATE : profil TJM introuvable ou TJM effectif à 0 € sur un lot ou un risque.',
              'COST-RUN-MISSING : absence de poste Run actif en Production/Global ou absence de forfait MCO/TMA.',
              'COST-IMPACT-UNCOVERED : impact SI validé dont aucun lot WBS ne porte la charge.',
              'COST-EXISTING-COSTED : lot WBS ne portant que des éléments marqués « Existant ».',
              'COST-HOTSPOT-UNCOVERED : Hotspot Event Storming ouvert sans provision de risque liée (erreur si Bloquant).',
              'COST-HOTSPOT-RESOLVED : risque encore provisionné alors que son Hotspot est résolu.',
              'Exports générés : dossier exécutif Markdown/HTML, 3 feuilles CSV compatibles Excel FR (WBS, Run, Synthèse TCO) et sauvegarde JSON complète.',
            ],
            tip:
                'Corrigez en priorité les erreurs rouges (TJM nul, profil manquant, Hotspot bloquant) avant de diffuser le dossier budgétaire.',
          ),
        ],
      ),
    };

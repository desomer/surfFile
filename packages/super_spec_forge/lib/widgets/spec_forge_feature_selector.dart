/// Sélecteur de feature de la rubrique « Spécifier » : nom complet, initiatives, avancement
/// et relais ([SpecForgeFeatureSelector]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/business_object_spec.dart';
import '../models/spec_feature_handoff.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';

/// Bouton affichant la feature active et ouvrant la liste des features de
/// [project], regroupées par initiative.
class SpecForgeFeatureSelector extends StatefulWidget {
  /// Crée le sélecteur.
  const SpecForgeFeatureSelector({
    required this.project,
    required this.onSelected,
    required this.onManage,
    super.key,
  });

  /// Projet ouvert.
  final SpecForgeProject project;

  /// Change de feature ; `null` pendant une réponse de l'IA.
  final ValueChanged<SpecFeatureSpec>? onSelected;

  /// Ouvre la gestion des initiatives et features.
  final VoidCallback onManage;

  /// Nombre de features à partir duquel un champ de recherche est proposé.
  static const int searchThreshold = 6;

  @override
  State<SpecForgeFeatureSelector> createState() =>
      _SpecForgeFeatureSelectorState();
}

class _SpecForgeFeatureSelectorState extends State<SpecForgeFeatureSelector> {
  final MenuController _menuController = MenuController();

  void _toggle() =>
      _menuController.isOpen ? _menuController.close() : _menuController.open();

  @override
  Widget build(BuildContext context) {
    final feature = widget.project.activeFeature;
    final canSelect = widget.onSelected != null;
    return MenuAnchor(
      controller: _menuController,
      alignmentOffset: const Offset(0, 4),
      style: MenuStyle(
        padding: const WidgetStatePropertyAll<EdgeInsetsGeometry>(
          EdgeInsets.zero,
        ),
        shape: WidgetStatePropertyAll<OutlinedBorder>(
          RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
            side: BorderSide(
              color: Theme.of(context).colorScheme.outlineVariant,
            ),
          ),
        ),
      ),
      menuChildren: <Widget>[
        _FeaturePanel(
          project: widget.project,
          onSelected: (selected) {
            _menuController.close();
            if (selected.id != feature.id) widget.onSelected?.call(selected);
          },
          onManage: () {
            _menuController.close();
            widget.onManage();
          },
        ),
      ],
      builder: (context, _, _) => Tooltip(
        message: canSelect
            ? '${feature.displayLabel}\nChanger de feature'
            : 'Une réponse de l’IA est en cours : changement suspendu',
        child: _FeatureTrigger(
          feature: feature,
          onTap: canSelect ? _toggle : null,
        ),
      ),
    );
  }
}

class _FeatureTrigger extends StatelessWidget {
  const _FeatureTrigger({required this.feature, required this.onTap});

  final SpecFeatureSpec feature;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final code = feature.code.trim();
    return Material(
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: InkWell(
        key: const ValueKey('nav-feature-switcher'),
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 6, 8, 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      code.isEmpty ? 'Feature' : 'Feature · $code',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      feature.name,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                        height: 1.25,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 4),
              Icon(
                Icons.unfold_more_rounded,
                size: 18,
                color: colors.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _FeaturePanel extends StatefulWidget {
  const _FeaturePanel({
    required this.project,
    required this.onSelected,
    required this.onManage,
  });

  final SpecForgeProject project;
  final ValueChanged<SpecFeatureSpec> onSelected;
  final VoidCallback onManage;

  @override
  State<_FeaturePanel> createState() => _FeaturePanelState();
}

class _FeaturePanelState extends State<_FeaturePanel> {
  final _scrollController = ScrollController();
  String _query = '';

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  static String _fold(String input) =>
      BusinessAttribute.foldLatinAccents(input).toLowerCase();

  bool _matches(SpecInitiative initiative, SpecFeatureSpec feature) {
    final text = _fold('${feature.displayLabel} ${initiative.displayLabel}');
    return _fold(_query)
        .split(RegExp(r'\s+'))
        .every((word) => text.contains(word));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final project = widget.project;
    final groups = <(SpecInitiative, List<SpecFeatureSpec>)>[
      for (final initiative in project.initiatives)
        (
          initiative,
          initiative.features
              .where((feature) => _matches(initiative, feature))
              .toList(growable: false),
        ),
    ]..removeWhere((group) => group.$2.isEmpty);

    return SizedBox(
      key: const ValueKey('nav-feature-panel'),
      width: 420,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (project.totalFeatureCount >=
              SpecForgeFeatureSelector.searchThreshold)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
              child: TextField(
                key: const ValueKey('nav-feature-search'),
                autofocus: true,
                onChanged: (value) => setState(() => _query = value.trim()),
                onSubmitted: (_) {
                  final first = groups.firstOrNull?.$2.firstOrNull;
                  if (first != null) widget.onSelected(first);
                },
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  hintText: 'Code, nom ou initiative',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 420),
            child: SingleChildScrollView(
              controller: _scrollController,
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if (groups.isEmpty)
                    const Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Aucune feature trouvée'),
                    ),
                  for (final (initiative, features) in groups) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
                      child: Text(
                        initiative.displayLabel,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    for (final feature in features)
                      _FeatureRow(
                        feature: feature,
                        projectInitialIdea: project.initialIdea,
                        isActive: feature.id == project.activeFeatureId,
                        onTap: () => widget.onSelected(feature),
                      ),
                  ],
                ],
              ),
            ),
          ),
          const Divider(height: 1),
          TextButton.icon(
            key: const ValueKey('nav-feature-manage'),
            style: TextButton.styleFrom(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.all(16),
              shape: const RoundedRectangleBorder(),
            ),
            onPressed: widget.onManage,
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('Gérer les initiatives et features'),
          ),
        ],
      ),
    );
  }
}

class _FeatureRow extends StatelessWidget {
  const _FeatureRow({
    required this.feature,
    required this.projectInitialIdea,
    required this.isActive,
    required this.onTap,
  });

  final SpecFeatureSpec feature;
  final String projectInitialIdea;
  final bool isActive;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = isActive
        ? colors.onSecondaryContainer
        : colors.onSurface;
    final code = feature.code.trim();
    final total = feature.enabledFeatureScopedStages.length;
    final validated = feature.validatedFeatureStagesCountFor(
      projectInitialIdea: projectInitialIdea,
    );
    final holder = feature.handoff.step == SpecFeatureHandoffStep.taken
        ? 'prise en charge par le Dev'
        : 'la main est ${feature.handoff.step.recipient}';
    return Semantics(
      selected: isActive,
      button: true,
      child: Material(
        color: isActive ? colors.secondaryContainer : Colors.transparent,
        child: InkWell(
          key: ValueKey('nav-feature-${feature.id}'),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  width: 24,
                  child: isActive
                      ? Icon(Icons.check_rounded, size: 18, color: foreground)
                      : null,
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        code.isEmpty ? feature.name : '$code · ${feature.name}',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: foreground,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${feature.effectiveStatus.label} · '
                        '$validated/$total étapes validées · $holder',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isActive
                              ? foreground
                              : colors.onSurfaceVariant,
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

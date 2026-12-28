/// Arbitrage des règles de gestion que l'audit décrit autrement que le projet
/// ([showReverseRuleArbitrationDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/business_rule_spec.dart';
import '../../services/reverse_spec_feature_merger.dart';

/// Présente [divergences] côte à côte et retourne les clés des règles pour
/// lesquelles la version de l'audit est choisie, ou `null` si l'utilisateur
/// annule.
Future<Set<String>?> showReverseRuleArbitrationDialog(
  BuildContext context, {
  required List<ReverseSpecRuleDivergence> divergences,
}) => showDialog<Set<String>>(
  context: context,
  builder: (_) => _ArbitrationDialog(divergences: divergences),
);

class _ArbitrationDialog extends StatefulWidget {
  const _ArbitrationDialog({required this.divergences});

  final List<ReverseSpecRuleDivergence> divergences;

  @override
  State<_ArbitrationDialog> createState() => _ArbitrationDialogState();
}

class _ArbitrationDialogState extends State<_ArbitrationDialog> {
  late final Set<String> _accepted = {
    for (final d in widget.divergences)
      if (d.accepted) d.key,
  };

  void _choose(Iterable<String> keys, {required bool audited}) => setState(
    () => audited ? _accepted.addAll(keys) : _accepted.removeAll(keys.toSet()),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final keys = widget.divergences.map((d) => d.key);
    return AlertDialog(
      key: const ValueKey('reverse-rule-arbitration-dialog'),
      title: Text('Arbitrer ${widget.divergences.length} règle(s)'),
      content: SizedBox(
        width: 960,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Text(
              'Le code de la règle, ses exemples et ses liens sont conservés dans tous les cas.',
              style: theme.textTheme.bodySmall,
            ),
            Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => _choose(keys, audited: false),
                  child: const Text('Garder toutes les miennes'),
                ),
                TextButton(
                  key: const ValueKey('reverse-rule-arbitration-all-audit'),
                  onPressed: () => _choose(keys, audited: true),
                  child: const Text('Prendre toutes celles de l’audit'),
                ),
              ],
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: widget.divergences.length,
                separatorBuilder: (_, _) => const SizedBox(height: 12),
                itemBuilder: (_, index) =>
                    _buildRule(theme, widget.divergences[index]),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('reverse-rule-arbitration-apply'),
          onPressed: () => Navigator.of(context).pop(Set.of(_accepted)),
          child: const Text('Appliquer mes choix'),
        ),
      ],
    );
  }

  Widget _buildRule(ThemeData theme, ReverseSpecRuleDivergence divergence) {
    final audited = _accepted.contains(divergence.key);
    final versions = [
      _RuleVersion(
        key: ValueKey('reverse-rule-mine-${divergence.current.code}'),
        title: 'Votre projet',
        rule: divergence.current,
        other: divergence.audited,
        selected: !audited,
        onSelect: () => _choose([divergence.key], audited: false),
      ),
      _RuleVersion(
        key: ValueKey('reverse-rule-audit-${divergence.current.code}'),
        title: 'Audit',
        rule: divergence.audited,
        other: divergence.current,
        selected: audited,
        onSelect: () => _choose([divergence.key], audited: true),
      ),
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        Text(
          '${divergence.current.code} · ${divergence.featureName}',
          style: theme.textTheme.titleSmall,
        ),
        LayoutBuilder(
          builder: (context, constraints) => constraints.maxWidth < 600
              ? Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 8,
                  children: versions,
                )
              : IntrinsicHeight(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [for (final v in versions) Expanded(child: v)],
                  ),
                ),
        ),
      ],
    );
  }
}

class _RuleVersion extends StatelessWidget {
  const _RuleVersion({
    required this.title,
    required this.rule,
    required this.other,
    required this.selected,
    required this.onSelect,
    super.key,
  });

  final String title;
  final BusinessRuleSpec rule;
  final BusinessRuleSpec other;
  final bool selected;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget field(String label, String value, String otherValue) {
      final changed = value.trim() != otherValue.trim();
      return Text.rich(
        TextSpan(
          children: [
            TextSpan(
              text: '$label : ',
              style: TextStyle(color: colors.onSurfaceVariant),
            ),
            TextSpan(
              text: value.trim().isEmpty ? '—' : value,
              style: changed
                  ? const TextStyle(fontWeight: FontWeight.w700)
                  : null,
            ),
          ],
        ),
        style: theme.textTheme.bodySmall,
      );
    }

    return Semantics(
      selected: selected,
      button: true,
      child: InkWell(
        onTap: onSelect,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: selected
                ? colors.primaryContainer.withValues(alpha: 0.35)
                : null,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: selected ? colors.primary : colors.outlineVariant,
              width: selected ? 2 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Row(
                spacing: 6,
                children: [
                  Icon(
                    selected
                        ? Icons.radio_button_checked_rounded
                        : Icons.radio_button_off_rounded,
                    size: 18,
                    color: selected ? colors.primary : colors.outline,
                  ),
                  Expanded(
                    child: Text(title, style: theme.textTheme.labelLarge),
                  ),
                ],
              ),
              field('Titre', rule.title, other.title),
              field('Quand', rule.trigger, other.trigger),
              field('Si', rule.condition, other.condition),
              field('Alors', rule.effect, other.effect),
            ],
          ),
        ),
      ),
    );
  }
}

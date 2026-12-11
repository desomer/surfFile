/// Composants UI réutilisables d'indication et de modération des éléments
/// générés depuis un Reverse Spec ([ReverseSpecModerationBadge],
/// [ReverseSpecModerationBanner]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/reverse_spec_moderation.dart';

/// Signature de callback appelée lorsqu'un utilisateur modère un artefact.
typedef ReverseSpecModerateCallback =
    Future<void> Function(
      ReverseSpecModerationStatus status, {
      String? reviewerNote,
    });

/// Pastille compacte cliquable signalant qu'un artefact provient d'un Reverse
/// Spec (`À modérer`, `Validé`, `Rejeté`), affichant sa certitude (`Observé`,
/// `Inféré`) et ouvrant un dialogue rapide de modération avec preuves source.
class ReverseSpecModerationBadge extends StatelessWidget {
  /// Crée le badge pour [entry]. Si [entry] vaut `null`, retourne un widget vide.
  const ReverseSpecModerationBadge({
    required this.entry,
    this.onModerate,
    this.compact = true,
    super.key,
  });

  /// Entrée de provenance & modération, ou `null` si l'élément n'est pas issu
  /// d'un import Reverse Spec.
  final ReverseSpecModerationEntry? entry;

  /// Callback de mise à jour du statut de modération.
  final ReverseSpecModerateCallback? onModerate;

  /// Mode compact adapté aux en-têtes de cartes et lignes de liste.
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final item = entry;
    if (item == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final (Color bg, Color fg, IconData icon) = switch (item.status) {
      ReverseSpecModerationStatus.pendingReview => (
        isDark ? const Color(0xFF4A3208) : const Color(0xFFFFF3CD),
        isDark ? const Color(0xFFFFD54F) : const Color(0xFF8A5300),
        Icons.rate_review_outlined,
      ),
      ReverseSpecModerationStatus.approved => (
        isDark ? const Color(0xFF1B3B2B) : const Color(0xFFE6F4EA),
        isDark ? const Color(0xFF81C784) : const Color(0xFF137333),
        Icons.verified_outlined,
      ),
      ReverseSpecModerationStatus.rejected => (
        isDark ? const Color(0xFF4A1B1B) : const Color(0xFFFCE8E6),
        isDark ? const Color(0xFFEF9A9A) : const Color(0xFFC5221F),
        Icons.cancel_outlined,
      ),
    };

    final assessTag = item.assessment == ReverseSpecAssessment.observed
        ? ''
        : ' · ${item.assessment.label}';
    final label = 'Reverse · ${item.status.label}$assessTag';
    final tooltipText = [
      '${item.status.description} (${item.assessment.label})',
      if (item.sourceContext.isNotEmpty) 'Contexte : ${item.sourceContext}',
      if (item.evidenceRefs.isNotEmpty)
        'Preuves : ${item.evidenceRefs.take(3).join(', ')}',
      if (item.reviewerNote.isNotEmpty) 'Note : ${item.reviewerNote}',
      if (onModerate != null) 'Cliquez pour modérer',
    ].join('\n');

    return Tooltip(
      message: tooltipText,
      child: InkWell(
        key: ValueKey('reverse-mod-badge-${item.compositeKey}'),
        onTap: onModerate == null
            ? null
            : () => _openModerationDialog(context, item, onModerate!),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 10,
            vertical: compact ? 3 : 5,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: fg.withValues(alpha: 0.45)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 13 : 15, color: fg),
              const SizedBox(width: 4),
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  static Future<void> _openModerationDialog(
    BuildContext context,
    ReverseSpecModerationEntry item,
    ReverseSpecModerateCallback onModerate,
  ) async {
    final decision = await showDialog<
      ({ReverseSpecModerationStatus status, String note})
    >(
      context: context,
      builder: (_) => _ReverseSpecModerationDialog(item: item),
    );
    if (decision != null) {
      await onModerate(decision.status, reviewerNote: decision.note);
    }
  }
}

class _ReverseSpecModerationDialog extends StatefulWidget {
  const _ReverseSpecModerationDialog({required this.item});

  final ReverseSpecModerationEntry item;

  @override
  State<_ReverseSpecModerationDialog> createState() =>
      _ReverseSpecModerationDialogState();
}

class _ReverseSpecModerationDialogState
    extends State<_ReverseSpecModerationDialog> {
  late ReverseSpecModerationStatus _selectedStatus = widget.item.status;
  late final TextEditingController _noteCtrl = TextEditingController(
    text: widget.item.reviewerNote,
  );

  @override
  void dispose() {
    _noteCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final item = widget.item;
    return AlertDialog(
      key: const ValueKey('reverse-mod-dialog'),
      title: Text('Modération Reverse Spec · ${item.artifactKind.label}'),
      content: SizedBox(
        width: 520,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  Chip(
                    label: Text('Certitude : ${item.assessment.label}'),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (item.sourceContext.isNotEmpty)
                    Chip(
                      label: Text('Contexte : ${item.sourceContext}'),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (item.evidenceRefs.isNotEmpty) ...[
                Text(
                  'Preuves source (${item.evidenceRefs.length}) :',
                  style: Theme.of(context).textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Theme.of(context)
                        .colorScheme
                        .surfaceContainerHighest
                        .withValues(alpha: 0.5),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      for (final ref in item.evidenceRefs)
                        SelectableText(
                          '• $ref',
                          style: Theme.of(context).textTheme.bodySmall
                              ?.copyWith(fontFamily: 'monospace'),
                        ),
                    ],
                  ),
                ),
              ],
              SegmentedButton<ReverseSpecModerationStatus>(
                key: const ValueKey('reverse-mod-status-selector'),
                segments: const [
                  ButtonSegment(
                    value: ReverseSpecModerationStatus.pendingReview,
                    icon: Icon(Icons.rate_review_outlined, size: 16),
                    label: Text('À modérer'),
                  ),
                  ButtonSegment(
                    value: ReverseSpecModerationStatus.approved,
                    icon: Icon(Icons.verified_outlined, size: 16),
                    label: Text('Validé'),
                  ),
                  ButtonSegment(
                    value: ReverseSpecModerationStatus.rejected,
                    icon: Icon(Icons.cancel_outlined, size: 16),
                    label: Text('Rejeté'),
                  ),
                ],
                selected: <ReverseSpecModerationStatus>{_selectedStatus},
                onSelectionChanged: (sel) =>
                    setState(() => _selectedStatus = sel.first),
              ),
              TextField(
                key: const ValueKey('reverse-mod-note-field'),
                controller: _noteCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Note de modération (optionnel)',
                  hintText: 'Justification métier, correction à prévoir…',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('reverse-mod-save-btn'),
          onPressed: () => Navigator.of(context).pop((
            status: _selectedStatus,
            note: _noteCtrl.text.trim(),
          )),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Bandeau de synthèse de modération affiché en haut d'un atelier lorsqu'au
/// moins un artefact importé depuis Reverse Spec attend une revue.
class ReverseSpecModerationBanner extends StatelessWidget {
  /// Crée le bandeau pour les catégories [kinds] de [registry].
  const ReverseSpecModerationBanner({
    required this.registry,
    required this.kinds,
    required this.onApproveAll,
    this.onlyPendingFilter,
    this.onToggleOnlyPending,
    super.key,
  });

  /// Registre de modération applicable.
  final ReverseSpecModerationRegistry registry;

  /// Catégories d'artefacts affichées dans cet atelier.
  final Set<ReverseSpecArtifactKind> kinds;

  /// Callback validant en lot tous les éléments en attente de [kinds].
  final VoidCallback? onApproveAll;

  /// État optionnel du filtre « À modérer uniquement ».
  final bool? onlyPendingFilter;

  /// Callback basculant le filtre « À modérer uniquement ».
  final ValueChanged<bool>? onToggleOnlyPending;

  @override
  Widget build(BuildContext context) {
    final entries = registry.entriesForKinds(kinds);
    if (entries.isEmpty) return const SizedBox.shrink();

    final pending = entries
        .where((e) => e.status == ReverseSpecModerationStatus.pendingReview)
        .length;
    final approved = entries
        .where((e) => e.status == ReverseSpecModerationStatus.approved)
        .length;
    final rejected = entries
        .where((e) => e.status == ReverseSpecModerationStatus.rejected)
        .length;

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentBg = pending > 0
        ? (isDark ? const Color(0xFF3E2B0A) : const Color(0xFFFFF8E1))
        : (isDark ? const Color(0xFF183326) : const Color(0xFFE8F5E9));
    final accentFg = pending > 0
        ? (isDark ? const Color(0xFFFFD54F) : const Color(0xFF8A5300))
        : (isDark ? const Color(0xFF81C784) : const Color(0xFF137333));

    return Container(
      key: ValueKey('reverse-mod-banner-${kinds.map((k) => k.name).join('_')}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: accentBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentFg.withValues(alpha: 0.4)),
      ),
      child: Wrap(
        spacing: 10,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                pending > 0
                    ? Icons.rate_review_outlined
                    : Icons.verified_outlined,
                size: 18,
                color: accentFg,
              ),
              const SizedBox(width: 8),
              Text(
                pending > 0
                    ? 'Reverse Spec : $pending à modérer · $approved validé(s)${rejected > 0 ? ' · $rejected rejeté(s)' : ''}'
                    : 'Reverse Spec : $approved validé(s)${rejected > 0 ? ' · $rejected rejeté(s)' : ''} (modération complète)',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: accentFg,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              if (onlyPendingFilter != null && onToggleOnlyPending != null)
                FilterChip(
                  key: const ValueKey('reverse-mod-filter-pending'),
                  label: const Text('À modérer uniquement'),
                  visualDensity: VisualDensity.compact,
                  selected: onlyPendingFilter!,
                  onSelected: onToggleOnlyPending,
                ),
              if (pending > 0 && onApproveAll != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('reverse-mod-approve-all'),
                  onPressed: onApproveAll,
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('Tout valider'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

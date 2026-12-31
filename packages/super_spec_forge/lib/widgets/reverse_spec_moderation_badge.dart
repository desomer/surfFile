/// Composants UI réutilisables d'indication et de modération des éléments
/// générés, modifiés ou supprimés par l'IA, un import Reverse Spec ou un import
/// Reverse Design ([ReverseSpecModerationBadge], [ReverseSpecModerationBanner],
/// [ReverseSpecDeletedArtifactRow], [moderationCardDecoration]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/reverse_spec_moderation.dart';

/// Signature de callback appelée lorsqu'un utilisateur modère un artefact.
typedef ReverseSpecModerateCallback =
    Future<void> Function(
      ReverseSpecModerationStatus status, {
      String? reviewerNote,
    });

/// Style visuel de surbrillance d'une carte ou ligne en attente de modération
/// (sur le modèle de la surbrillance du lexique métier).
typedef ModerationCardStyle = ({
  Color? cardBg,
  Color? cardBorder,
  double borderWidth,
});

/// Calcule la couleur de fond et la bordure de mise en évidence pour une carte
/// associée à [entry] (`null` ou validée = style neutre sans surcharge).
ModerationCardStyle moderationCardDecoration(
  ReverseSpecModerationEntry? entry,
  ColorScheme colors,
) {
  if (entry == null || entry.status == ReverseSpecModerationStatus.approved) {
    return (cardBg: null, cardBorder: null, borderWidth: 1.0);
  }
  final isDark = colors.brightness == Brightness.dark;
  if (entry.status == ReverseSpecModerationStatus.rejected ||
      entry.changeKind == ReverseSpecChangeKind.deleted) {
    return (
      cardBg: Colors.red.withValues(alpha: isDark ? 0.14 : 0.06),
      cardBorder: Colors.red.withValues(alpha: isDark ? 0.65 : 0.52),
      borderWidth: 1.5,
    );
  }
  // En attente de validation (`pendingReview`)
  if (entry.changeKind == ReverseSpecChangeKind.modified) {
    return (
      cardBg: Colors.orange.withValues(alpha: isDark ? 0.14 : 0.07),
      cardBorder: Colors.orange.withValues(alpha: isDark ? 0.68 : 0.56),
      borderWidth: 1.6,
    );
  }
  if (entry.origin == ReverseSpecModerationOrigin.ai) {
    return (
      cardBg: Colors.green.withValues(alpha: isDark ? 0.14 : 0.07),
      cardBorder: Colors.green.withValues(alpha: isDark ? 0.68 : 0.56),
      borderWidth: 1.6,
    );
  }
  return (
    cardBg: Colors.amber.withValues(alpha: isDark ? 0.13 : 0.08),
    cardBorder: Colors.amber.withValues(alpha: isDark ? 0.68 : 0.58),
    borderWidth: 1.6,
  );
}

/// Pastille compacte cliquable signalant qu'un artefact provient d'un import
/// Reverse Spec, Reverse Design ou d'un ajout/modification IA (`À modérer`,
/// `Validé`, `Rejeté`), ouvrant un dialogue de modération et offrant en option
/// une validation rapide en 1 clic ([showQuickApprove]) et un retrait en 1 clic
/// une fois validé ([onDismiss]).
class ReverseSpecModerationBadge extends StatelessWidget {
  /// Crée le badge pour [entry]. Si [entry] vaut `null`, retourne un widget vide.
  const ReverseSpecModerationBadge({
    required this.entry,
    this.onModerate,
    this.onDismiss,
    this.compact = true,
    this.showOrigin = true,
    this.showQuickApprove = false,
    super.key,
  });

  /// Entrée de provenance & modération, ou `null` si l'élément n'est pas suivi.
  final ReverseSpecModerationEntry? entry;

  /// Callback de mise à jour du statut de modération.
  final ReverseSpecModerateCallback? onModerate;

  /// Callback retirant cette entrée du registre de modération.
  final VoidCallback? onDismiss;

  /// Mode compact adapté aux en-têtes de cartes et lignes de liste.
  final bool compact;

  /// Affiche le préfixe d'origine (`Reverse`, `Reverse Design`, `IA`) dans le libellé.
  /// Mettre à `false` dans les lignes d'arbres denses lorsque le bandeau affiche déjà l'origine.
  final bool showOrigin;

  /// Affiche un bouton compact « ✓ » à côté du badge lorsque l'élément est en
  /// attente de modération afin de valider en 1 clic.
  final bool showQuickApprove;

  @override
  Widget build(BuildContext context) {
    final item = entry;
    if (item == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final (Color bg, Color fg, IconData icon) = switch (item.status) {
      ReverseSpecModerationStatus.pendingReview
          when item.changeKind == ReverseSpecChangeKind.deleted =>
        (
          isDark ? const Color(0xFF4A1B1B) : const Color(0xFFFCE8E6),
          isDark ? const Color(0xFFEF9A9A) : const Color(0xFFC5221F),
          Icons.delete_outline_rounded,
        ),
      ReverseSpecModerationStatus.pendingReview =>
        item.origin == ReverseSpecModerationOrigin.ai &&
                item.changeKind == ReverseSpecChangeKind.added
            ? (
                isDark ? const Color(0xFF173B28) : const Color(0xFFE6F4EA),
                isDark ? const Color(0xFF81C784) : const Color(0xFF137333),
                Icons.auto_awesome_rounded,
              )
            : (item.changeKind == ReverseSpecChangeKind.modified
                  ? (
                      isDark
                          ? const Color(0xFF4A2C0A)
                          : const Color(0xFFFFF0DB),
                      isDark
                          ? const Color(0xFFFFB74D)
                          : const Color(0xFFA04B00),
                      item.origin == ReverseSpecModerationOrigin.ai
                          ? Icons.auto_fix_high_rounded
                          : Icons.rate_review_outlined,
                    )
                  : (
                      isDark
                          ? const Color(0xFF4A3208)
                          : const Color(0xFFFFF3CD),
                      isDark
                          ? const Color(0xFFFFD54F)
                          : const Color(0xFF8A5300),
                      Icons.rate_review_outlined,
                    )),
      ReverseSpecModerationStatus.approved => (
        (isDark ? const Color(0xFF81C784) : const Color(0xFF137333))
            .withValues(alpha: isDark ? 0.10 : 0.08),
        isDark
            ? const Color(0xFF81C784).withValues(alpha: 0.85)
            : const Color(0xFF137333).withValues(alpha: 0.85),
        Icons.verified_outlined,
      ),
      ReverseSpecModerationStatus.rejected => (
        isDark ? const Color(0xFF4A1B1B) : const Color(0xFFFCE8E6),
        isDark ? const Color(0xFFEF9A9A) : const Color(0xFFC5221F),
        Icons.cancel_outlined,
      ),
    };

    final assessTag =
        item.origin == ReverseSpecModerationOrigin.ai ||
            item.assessment == ReverseSpecAssessment.observed
        ? ''
        : ' · ${item.assessment.label}';
    final changeTag =
        item.origin == ReverseSpecModerationOrigin.ai ||
            item.changeKind != ReverseSpecChangeKind.added
        ? ' · ${item.changeKind.shortLabel}'
        : '';
    final label = showOrigin
        ? '${item.origin.shortLabel}$changeTag · ${item.status.label}$assessTag'
        : '${item.status.label}$assessTag';
    final tooltipText = [
      '${item.origin.label} (${item.changeKind.label}) — ${item.status.description}',
      if (item.origin != ReverseSpecModerationOrigin.ai)
        'Certitude : ${item.assessment.label}',
      if (item.sourceContext.isNotEmpty) 'Source : ${item.sourceContext}',
      if (item.evidenceRefs.isNotEmpty)
        'Preuves : ${item.evidenceRefs.take(3).join(', ')}',
      if (item.reviewerNote.isNotEmpty) 'Note : ${item.reviewerNote}',
      if (onModerate != null) 'Cliquez pour modérer (valider / rejeter)',
    ].join('\n');

    final pill = Tooltip(
      message: tooltipText,
      child: InkWell(
        key: ValueKey('reverse-mod-badge-${item.compositeKey}'),
        onTap: onModerate == null
            ? null
            : () => _openModerationDialog(
                context,
                item,
                onModerate!,
                onDismiss: onDismiss,
              ),
        borderRadius: BorderRadius.circular(8),
        child: Container(
          padding: EdgeInsets.symmetric(
            horizontal: compact ? 7 : 10,
            vertical: compact ? 3 : 5,
          ),
          decoration: BoxDecoration(
            color: bg,
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: fg.withValues(
                alpha: item.status == ReverseSpecModerationStatus.approved
                    ? 0.28
                    : 0.45,
              ),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: compact ? 13 : 15, color: fg),
              const SizedBox(width: 4),
              Flexible(
                child: Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final canQuickApprove =
        showQuickApprove &&
        onModerate != null &&
        item.status == ReverseSpecModerationStatus.pendingReview;
    final canQuickDismiss =
        onDismiss != null &&
        item.status == ReverseSpecModerationStatus.approved;
    if (!canQuickApprove && !canQuickDismiss) return pill;

    final approveFg = isDark
        ? const Color(0xFF81C784)
        : const Color(0xFF137333);
    final approveBg = isDark
        ? const Color(0xFF1B3B2B)
        : const Color(0xFFE6F4EA);

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        Flexible(child: pill),
        if (canQuickApprove) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: 'Valider rapidement cet élément',
            child: InkWell(
              key: ValueKey('reverse-mod-quick-approve-${item.compositeKey}'),
              onTap: () => onModerate!(ReverseSpecModerationStatus.approved),
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 5 : 7,
                  vertical: compact ? 3 : 5,
                ),
                decoration: BoxDecoration(
                  color: approveBg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: approveFg.withValues(alpha: 0.45)),
                ),
                child: Icon(
                  Icons.check_rounded,
                  size: compact ? 13 : 15,
                  color: approveFg,
                ),
              ),
            ),
          ),
        ],
        if (canQuickDismiss) ...[
          const SizedBox(width: 4),
          Tooltip(
            message: 'Retirer ce badge validé',
            child: InkWell(
              key: ValueKey('reverse-mod-quick-dismiss-${item.compositeKey}'),
              onTap: onDismiss,
              borderRadius: BorderRadius.circular(8),
              child: Container(
                padding: EdgeInsets.symmetric(
                  horizontal: compact ? 4 : 6,
                  vertical: compact ? 3 : 5,
                ),
                decoration: BoxDecoration(
                  color: bg,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: fg.withValues(alpha: 0.28)),
                ),
                child: Icon(
                  Icons.close_rounded,
                  size: compact ? 13 : 15,
                  color: fg,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }

  static Future<void> _openModerationDialog(
    BuildContext context,
    ReverseSpecModerationEntry item,
    ReverseSpecModerateCallback onModerate, {
    VoidCallback? onDismiss,
  }) async {
    final decision = await showDialog<
      ({
        ReverseSpecModerationStatus status,
        String note,
        bool dismiss,
      })
    >(
      context: context,
      builder: (_) => _ReverseSpecModerationDialog(
        item: item,
        canDismiss: onDismiss != null,
      ),
    );
    if (decision == null) return;
    if (decision.dismiss) {
      onDismiss?.call();
      return;
    }
    await onModerate(decision.status, reviewerNote: decision.note);
  }
}

class _ReverseSpecModerationDialog extends StatefulWidget {
  const _ReverseSpecModerationDialog({
    required this.item,
    this.canDismiss = false,
  });

  final ReverseSpecModerationEntry item;
  final bool canDismiss;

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
      title: Text(
        'Modération ${item.origin.label} · ${item.artifactKind.label}',
      ),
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
                    label: Text('Origine : ${item.origin.label}'),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    label: Text('Changement : ${item.changeKind.label}'),
                    visualDensity: VisualDensity.compact,
                  ),
                  Chip(
                    label: Text('Certitude : ${item.assessment.label}'),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (item.sourceContext.isNotEmpty)
                    Chip(
                      label: Text('Source : ${item.sourceContext}'),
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
        if (widget.canDismiss)
          TextButton.icon(
            key: const ValueKey('reverse-mod-dismiss-btn'),
            onPressed: () => Navigator.of(context).pop((
              status: _selectedStatus,
              note: _noteCtrl.text.trim(),
              dismiss: true,
            )),
            icon: const Icon(Icons.visibility_off_outlined, size: 16),
            label: const Text('Retirer le badge'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('reverse-mod-save-btn'),
          onPressed: () => Navigator.of(context).pop((
            status: _selectedStatus,
            note: _noteCtrl.text.trim(),
            dismiss: false,
          )),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Bandeau de synthèse de modération affiché en haut d'un atelier lorsqu'au
/// moins un artefact ajouté/modifié par l'IA, un import Reverse Spec ou un
/// import Reverse Design est suivi.
class ReverseSpecModerationBanner extends StatelessWidget {
  /// Crée le bandeau pour les catégories [kinds] de [registry].
  const ReverseSpecModerationBanner({
    required this.registry,
    required this.kinds,
    required this.onApproveAll,
    this.onClearApproved,
    this.onlyPendingFilter,
    this.onToggleOnlyPending,
    this.onOpenAuditReport,
    this.approveAllLabel = 'Tout valider',
    this.clearApprovedLabel = 'Retirer les validés',
    this.extraAction,
    this.onRestoreDeleted,
    this.onConfirmDeleted,
    this.showDeletedRows = true,
    super.key,
  });

  /// Registre de modération applicable.
  final ReverseSpecModerationRegistry registry;

  /// Catégories d'artefacts affichées dans cet atelier.
  final Set<ReverseSpecArtifactKind> kinds;

  /// Callback validant en lot tous les éléments en attente de [kinds].
  final VoidCallback? onApproveAll;

  /// Callback retirant du registre les éléments déjà validés (`approved`) de [kinds].
  final VoidCallback? onClearApproved;

  /// État optionnel du filtre « À modérer uniquement ».
  final bool? onlyPendingFilter;

  /// Callback basculant le filtre « À modérer uniquement ».
  final ValueChanged<bool>? onToggleOnlyPending;

  /// Callback optionnelle ouvrant le rapport d'audit Reverse Spec persisté.
  final VoidCallback? onOpenAuditReport;

  /// Libellé du bouton de validation en lot.
  final String approveAllLabel;

  /// Libellé du bouton de retrait des éléments validés.
  final String clearApprovedLabel;

  /// Widget d'action secondaire optionnel (ex. validation globale multi-étapes).
  final Widget? extraAction;

  /// Callback restaurant un élément supprimé en attente de modération.
  final ValueChanged<ReverseSpecModerationEntry>? onRestoreDeleted;

  /// Callback confirmant définitivement une suppression en attente.
  final ValueChanged<ReverseSpecModerationEntry>? onConfirmDeleted;

  /// Affiche sous le bandeau les lignes rouges barrées des suppressions en
  /// attente (désactiver lorsqu'un panneau dédié les affiche déjà).
  final bool showDeletedRows;

  static String _originTitleFor(List<ReverseSpecModerationEntry> entries) {
    final origins = {for (final e in entries) e.origin};
    if (origins.length == 1) {
      return origins.first.label;
    }
    final ordered = <String>[
      if (origins.contains(ReverseSpecModerationOrigin.ai)) 'IA',
      if (origins.contains(ReverseSpecModerationOrigin.reverseSpec))
        'Reverse Spec',
      if (origins.contains(ReverseSpecModerationOrigin.reverseDesign))
        'Reverse Design',
    ];
    return 'Revue (${ordered.join(' · ')})';
  }

  @override
  Widget build(BuildContext context) {
    final entries = registry.entriesForKinds(kinds);
    if (entries.isEmpty) return const SizedBox.shrink();

    final pendingEntries = entries
        .where((e) => e.status == ReverseSpecModerationStatus.pendingReview)
        .toList();
    final pending = pendingEntries.length;
    final pendingAdded = pendingEntries
        .where((e) => e.changeKind == ReverseSpecChangeKind.added)
        .length;
    final pendingModified = pendingEntries
        .where((e) => e.changeKind == ReverseSpecChangeKind.modified)
        .length;
    final pendingDeletions = registry.pendingDeletionsForKinds(kinds)
      ..sort((a, b) => a.deletedLabel.compareTo(b.deletedLabel));
    final approved = entries
        .where((e) => e.status == ReverseSpecModerationStatus.approved)
        .length;
    final rejected = entries
        .where((e) => e.status == ReverseSpecModerationStatus.rejected)
        .length;
    final originTitle = _originTitleFor(entries);
    final pendingBreakdown =
        pending > 0 && (pendingModified > 0 || pendingDeletions.isNotEmpty)
        ? ' (${[
            if (pendingAdded > 0) '$pendingAdded ajout(s)',
            if (pendingModified > 0) '$pendingModified modif.',
            if (pendingDeletions.isNotEmpty) '${pendingDeletions.length} suppr.',
          ].join(', ')})'
        : '';

    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final accentBg = pending > 0
        ? (isDark ? const Color(0xFF3E2B0A) : const Color(0xFFFFF8E1))
        : (isDark ? const Color(0xFF183326) : const Color(0xFFE8F5E9));
    final accentFg = pending > 0
        ? (isDark ? const Color(0xFFFFD54F) : const Color(0xFF8A5300))
        : (isDark ? const Color(0xFF81C784) : const Color(0xFF137333));

    final banner = Container(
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
              Flexible(
                child: Text(
                  pending > 0
                      ? '$originTitle : $pending à modérer$pendingBreakdown · $approved validé(s)${rejected > 0 ? ' · $rejected rejeté(s)' : ''}'
                      : '$originTitle : $approved validé(s)${rejected > 0 ? ' · $rejected rejeté(s)' : ''} (modération complète)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accentFg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (onlyPendingFilter != null && onToggleOnlyPending != null)
                FilterChip(
                  key: const ValueKey('reverse-mod-filter-pending'),
                  label: const Text('À modérer uniquement'),
                  visualDensity: VisualDensity.compact,
                  selected: onlyPendingFilter!,
                  onSelected: onToggleOnlyPending,
                ),
              if (onOpenAuditReport != null)
                OutlinedButton.icon(
                  key: const ValueKey('reverse-mod-open-audit-report'),
                  onPressed: onOpenAuditReport,
                  icon: const Icon(Icons.manage_search_rounded, size: 16),
                  label: const Text('Rapport d’audit'),
                ),
              if (pending > 0 && onApproveAll != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('reverse-mod-approve-all'),
                  onPressed: onApproveAll,
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: Text(approveAllLabel),
                ),
              if (approved > 0 && onClearApproved != null)
                if (pending == 0 && rejected == 0)
                  FilledButton.tonalIcon(
                    key: const ValueKey('reverse-mod-clear-approved'),
                    onPressed: onClearApproved,
                    icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                    label: Text(clearApprovedLabel),
                  )
                else
                  OutlinedButton.icon(
                    key: const ValueKey('reverse-mod-clear-approved'),
                    onPressed: onClearApproved,
                    icon: const Icon(Icons.cleaning_services_outlined, size: 16),
                    label: Text(clearApprovedLabel),
                  ),
              ?extraAction,
            ],
          ),
        ],
      ),
    );
    if (pendingDeletions.isEmpty || !showDeletedRows) return banner;
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 6,
      children: [
        banner,
        for (final entry in pendingDeletions)
          ReverseSpecDeletedArtifactRow(
            entry: entry,
            onRestore: onRestoreDeleted == null
                ? null
                : () => onRestoreDeleted!(entry),
            onConfirm: onConfirmDeleted == null
                ? null
                : () => onConfirmDeleted!(entry),
          ),
      ],
    );
  }
}

/// Ligne « fantôme » d'un artefact supprimé en attente de modération, affichée
/// en rouge barré avec les actions « Restaurer » et « Confirmer ».
class ReverseSpecDeletedArtifactRow extends StatelessWidget {
  /// Crée la ligne pour la suppression [entry].
  const ReverseSpecDeletedArtifactRow({
    required this.entry,
    this.onRestore,
    this.onConfirm,
    super.key,
  });

  /// Entrée de modération décrivant la suppression.
  final ReverseSpecModerationEntry entry;

  /// Callback de restauration de l'élément supprimé.
  final VoidCallback? onRestore;

  /// Callback de confirmation définitive de la suppression.
  final VoidCallback? onConfirm;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isDark = theme.brightness == Brightness.dark;
    final fg = isDark ? const Color(0xFFEF9A9A) : const Color(0xFFC5221F);
    final bg = Colors.red.withValues(alpha: isDark ? 0.14 : 0.06);
    final label = entry.deletedLabel.isNotEmpty
        ? entry.deletedLabel
        : entry.artifactId;
    return Container(
      key: ValueKey('reverse-mod-deleted-${entry.compositeKey}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: fg.withValues(alpha: 0.55), width: 1.5),
      ),
      child: Row(
        spacing: 8,
        children: [
          Icon(Icons.delete_outline_rounded, size: 18, color: fg),
          Text(
            '${entry.origin.shortLabel} · ${entry.artifactKind.label}',
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: FontWeight.w700,
            ),
          ),
          Expanded(
            child: Tooltip(
              message:
                  'Supprimé par ${entry.origin.label}'
                  '${entry.sourceContext.isNotEmpty ? ' (${entry.sourceContext})' : ''}'
                  ' — en attente de confirmation',
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: fg,
                  decoration: TextDecoration.lineThrough,
                  decorationColor: fg,
                ),
              ),
            ),
          ),
          if (onRestore != null)
            TextButton.icon(
              key: ValueKey('reverse-mod-restore-${entry.compositeKey}'),
              onPressed: onRestore,
              icon: const Icon(Icons.restore_rounded, size: 16),
              label: const Text('Restaurer'),
            ),
          if (onConfirm != null)
            OutlinedButton.icon(
              key: ValueKey('reverse-mod-confirm-delete-${entry.compositeKey}'),
              onPressed: onConfirm,
              style: OutlinedButton.styleFrom(
                foregroundColor: fg,
                side: BorderSide(color: fg.withValues(alpha: 0.6)),
              ),
              icon: const Icon(Icons.delete_forever_outlined, size: 16),
              label: const Text('Confirmer'),
            ),
        ],
      ),
    );
  }
}

/// Ouvre le dialogue persistant de consultation du [ReverseSpecAuditReport]
/// (synthèse, couverture filtrable par statut et suites `nextSteps`).
Future<void> showReverseSpecAuditReportDialog(
  BuildContext context,
  ReverseSpecAuditReport report,
) => showDialog<void>(
  context: context,
  builder: (_) => _ReverseSpecAuditReportDialog(report: report),
);

class _ReverseSpecAuditReportDialog extends StatefulWidget {
  const _ReverseSpecAuditReportDialog({required this.report});

  final ReverseSpecAuditReport report;

  @override
  State<_ReverseSpecAuditReportDialog> createState() =>
      _ReverseSpecAuditReportDialogState();
}

class _ReverseSpecAuditReportDialogState
    extends State<_ReverseSpecAuditReportDialog> {
  String _statusFilter = 'all';

  List<ReverseSpecAuditCoverageItem> get _filteredCoverage {
    final all = widget.report.coverage;
    if (_statusFilter == 'all') return all;
    if (_statusFilter == 'notInspected') {
      return all
          .where(
            (c) => c.status == 'notInspected' || c.status == 'not_inspected',
          )
          .toList(growable: false);
    }
    return all.where((c) => c.status == _statusFilter).toList(growable: false);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final report = widget.report;
    final filtered = _filteredCoverage;

    return AlertDialog(
      key: const ValueKey('reverse-spec-audit-report-dialog'),
      title: Row(
        children: [
          Icon(Icons.manage_search_rounded, color: colors.primary),
          const SizedBox(width: 10),
          const Expanded(child: Text('Rapport d’audit Reverse Spec')),
        ],
      ),
      content: SizedBox(
        width: 720,
        height: 520,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 12,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (report.repository.isNotEmpty)
                    Chip(
                      avatar: const Icon(Icons.folder_outlined, size: 16),
                      label: Text(report.repository),
                      visualDensity: VisualDensity.compact,
                    ),
                  if (report.revision.isNotEmpty)
                    Chip(
                      avatar: const Icon(Icons.commit_rounded, size: 16),
                      label: Text(report.revision),
                      visualDensity: VisualDensity.compact,
                    ),
                  Chip(
                    label: Text('Statut : ${report.status}'),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (report.exposedApisCount > 0)
                    Chip(
                      label: Text('${report.exposedApisCount} API exposée(s)'),
                      visualDensity: VisualDensity.compact,
                    ),
                  if (report.crossContextFlowsCount > 0)
                    Chip(
                      label: Text(
                        '${report.crossContextFlowsCount} flux inter-contextes',
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
              if (report.summary.isNotEmpty)
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(report.summary, style: theme.textTheme.bodyMedium),
                ),
              if (report.nextSteps.isNotEmpty) ...[
                Text(
                  'Prochaines étapes recommandées (${report.nextSteps.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                for (final step in report.nextSteps)
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('→ '),
                      Expanded(
                        child: Text(step, style: theme.textTheme.bodySmall),
                      ),
                    ],
                  ),
              ],
              if (report.coverage.isNotEmpty) ...[
                Text(
                  'Couverture d’inspection (${report.coverage.length} zone(s))',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    ChoiceChip(
                      label: Text('Tous (${report.coverage.length})'),
                      selected: _statusFilter == 'all',
                      onSelected: (_) => setState(() => _statusFilter = 'all'),
                    ),
                    ChoiceChip(
                      label: Text('Inspectés (${report.inspectedCount})'),
                      selected: _statusFilter == 'inspected',
                      onSelected: (_) =>
                          setState(() => _statusFilter = 'inspected'),
                    ),
                    if (report.partialCount > 0)
                      ChoiceChip(
                        label: Text('Partiels (${report.partialCount})'),
                        selected: _statusFilter == 'partial',
                        onSelected: (_) =>
                            setState(() => _statusFilter = 'partial'),
                      ),
                    ChoiceChip(
                      label: Text('Non inspectés (${report.notInspectedCount})'),
                      selected: _statusFilter == 'notInspected',
                      onSelected: (_) =>
                          setState(() => _statusFilter = 'notInspected'),
                    ),
                    ChoiceChip(
                      label: Text('Exclus (${report.excludedCount})'),
                      selected: _statusFilter == 'excluded',
                      onSelected: (_) =>
                          setState(() => _statusFilter = 'excluded'),
                    ),
                  ],
                ),
                for (final cov in filtered)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 2),
                    child: Text(
                      '• [${cov.status}] ${cov.path}'
                      '${cov.reason.isNotEmpty ? ' — ${cov.reason}' : ''}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

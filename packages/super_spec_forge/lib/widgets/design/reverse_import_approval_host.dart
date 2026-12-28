/// Présente à l'utilisateur les imports Reverse Spec demandés par MCP et
/// recueille sa décision ([ReverseImportApprovalHost]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show DirectoryPickerCallback;

import '../../models/reverse_spec_bundle.dart';
import '../../services/reverse_import_approval_controller.dart';
import 'reverse_spec_import_report_panel.dart';

/// Ouvre la fenêtre de contrôle dès qu'un import attend une décision.
///
/// À placer sous le `Navigator` de l'application.
class ReverseImportApprovalHost extends StatefulWidget {
  /// Crée l'hôte autour de [child].
  const ReverseImportApprovalHost({
    required this.approvals,
    required this.child,
    this.pickDirectory,
    super.key,
  });

  /// Demandes à présenter.
  final ReverseImportApprovalController approvals;

  /// Contenu de l'application.
  final Widget child;

  /// Sélecteur natif de dossier (injectable en test).
  final DirectoryPickerCallback? pickDirectory;

  @override
  State<ReverseImportApprovalHost> createState() =>
      _ReverseImportApprovalHostState();
}

class _ReverseImportApprovalHostState extends State<ReverseImportApprovalHost> {
  bool _open = false;

  @override
  void initState() {
    super.initState();
    _attach(widget.approvals);
  }

  @override
  void didUpdateWidget(ReverseImportApprovalHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.approvals, widget.approvals)) {
      _detach(oldWidget.approvals);
      _attach(widget.approvals);
    }
  }

  @override
  void dispose() {
    _detach(widget.approvals);
    super.dispose();
  }

  void _attach(ReverseImportApprovalController approvals) => approvals
    ..attachHost()
    ..addListener(_present);

  void _detach(ReverseImportApprovalController approvals) => approvals
    ..removeListener(_present)
    ..detachHost();

  Future<void> _present() async {
    if (_open || !mounted) return;
    _open = true;
    try {
      for (
        var ticket = widget.approvals.current;
        ticket != null && mounted;
        ticket = widget.approvals.current
      ) {
        final shown = ticket;
        await showDialog<void>(
          context: context,
          barrierDismissible: false,
          builder: (_) => _ApprovalDialog(
            approvals: widget.approvals,
            ticket: shown,
            pickDirectory: widget.pickDirectory,
          ),
        );
        if (shown.status == ReverseImportApprovalStatus.pending) break;
        unawaited(_announce(shown));
      }
    } finally {
      _open = false;
    }
  }

  Future<void> _announce(ReverseImportApprovalTicket ticket) async {
    final message = switch (ticket.status) {
      ReverseImportApprovalStatus.expired =>
        'Import annulé : aucune réponse dans le délai.',
      ReverseImportApprovalStatus.accepted => await ticket.outcome.then(
        (outcome) => outcome.error == null
            ? 'Import terminé : « ${outcome.data['projectName'] ?? ticket.plan.projectName} ».'
            : 'Import impossible : ${outcome.error}',
      ),
      _ => null,
    };
    if (message == null || !mounted) return;
    ScaffoldMessenger.maybeOf(context)
        ?.showSnackBar(SnackBar(content: Text(message)));
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class _ApprovalDialog extends StatefulWidget {
  const _ApprovalDialog({
    required this.approvals,
    required this.ticket,
    this.pickDirectory,
  });

  final ReverseImportApprovalController approvals;
  final ReverseImportApprovalTicket ticket;
  final DirectoryPickerCallback? pickDirectory;

  @override
  State<_ApprovalDialog> createState() => _ApprovalDialogState();
}

class _ApprovalDialogState extends State<_ApprovalDialog> {
  final _comment = TextEditingController();
  late ReverseSpecImportOptions _options = widget.ticket.options;
  int _errorsCount = 0;
  bool _closed = false;

  @override
  void initState() {
    super.initState();
    widget.approvals.addListener(_closeIfDecided);
  }

  @override
  void dispose() {
    widget.approvals.removeListener(_closeIfDecided);
    _comment.dispose();
    super.dispose();
  }

  /// Ferme la fenêtre après une décision, une expiration ou un remplacement.
  void _closeIfDecided() {
    if (_closed ||
        !mounted ||
        widget.ticket.status == ReverseImportApprovalStatus.pending) {
      return;
    }
    _closed = true;
    // Retirer cette fenêtre précise, même si une autre s'est ouverte dessus.
    final route = ModalRoute.of(context);
    if (route != null) Navigator.of(context).removeRoute(route);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ticket = widget.ticket;
    final project = ticket.existingProject;
    final deadline = TimeOfDay.fromDateTime(ticket.expiresAt).format(context);
    return PopScope(
      canPop: false,
      child: AlertDialog(
        key: const ValueKey('reverse-import-approval-dialog'),
        icon: const Icon(Icons.hub_outlined),
        title: const Text('L’IA demande un import Reverse Spec'),
        content: SizedBox(
          width: 860,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Text(
                  project == null
                      ? 'Créer le projet « ${ticket.plan.projectName} »'
                      : 'Enrichir le projet « ${project.name} »',
                  style: theme.textTheme.titleMedium,
                ),
                SelectableText(
                  'Audit : ${ticket.bundle.sourceLocation}',
                  style: theme.textTheme.bodySmall,
                ),
                ReverseSpecImportReportPanel(
                  bundle: ticket.bundle,
                  plan: ticket.plan,
                  options: _options,
                  onOptionsChanged: (options) =>
                      setState(() => _options = options),
                  existingProject: project,
                  pickDirectory: widget.pickDirectory,
                  onErrorsCountChanged: (count) =>
                      setState(() => _errorsCount = count),
                ),
                TextField(
                  key: const ValueKey('reverse-import-approval-comment'),
                  controller: _comment,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'À corriger (envoyé à l’IA si vous refusez)',
                  ),
                ),
                Text(
                  'Rien n’est enregistré avant votre accord. Sans réponse avant $deadline, l’import est annulé.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          OutlinedButton(
            key: const ValueKey('reverse-import-approval-reject'),
            onPressed: () =>
                widget.approvals.reject(ticket.id, comment: _comment.text),
            child: const Text('Refuser'),
          ),
          FilledButton(
            key: const ValueKey('reverse-import-approval-accept'),
            onPressed: () => unawaited(
              widget.approvals.accept(ticket.id, options: _options),
            ),
            child: Text(
              _errorsCount > 0
                  ? 'Accepter malgré $_errorsCount erreur(s)'
                  : 'Accepter',
            ),
          ),
        ],
      ),
    );
  }
}

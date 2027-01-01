/// Bandeau signalant les fichiers illisibles du workspace
/// ([StorageLoadFailureBanner]) et les sauvegardes échouées
/// ([StorageSaveFailureBanner]).
library;

import 'package:material_ui/material_ui.dart';

import '../services/spec_store_load_guard.dart';

/// Nomme les fichiers en cause et propose de recharger le workspace.
class StorageLoadFailureBanner extends StatelessWidget {
  /// Crée le bandeau de [failures].
  const StorageLoadFailureBanner({
    required this.failures,
    required this.onReload,
    super.key,
  });

  /// Chargements échoués, non vide.
  final List<SpecStorageLoadFailure> failures;

  /// Recharge le workspace ; `null` pendant une génération ou une sauvegarde.
  final VoidCallback? onReload;

  @override
  Widget build(BuildContext context) => _StorageBanner(
    key: const ValueKey('storage-load-failure-banner'),
    message:
        'Contenu illisible, verrouillé pour protéger vos fichiers. '
        'Corrigez-le, puis rechargez.\n'
        '${failures.map((f) => f.description).join('\n')}',
    actionKey: const ValueKey('storage-load-failure-reload'),
    actionLabel: 'Recharger',
    onAction: onReload,
  );
}

/// Nomme les modifications absentes du disque et propose de réessayer.
class StorageSaveFailureBanner extends StatelessWidget {
  /// Crée le bandeau de [failures].
  const StorageSaveFailureBanner({
    required this.failures,
    required this.onRetry,
    super.key,
  });

  /// Sauvegardes échouées, non vide.
  final List<String> failures;

  /// Retente les sauvegardes ; `null` pendant une sauvegarde.
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => _StorageBanner(
    key: const ValueKey('storage-save-failure-banner'),
    message:
        'Modifications non enregistrées : elles seront perdues à la '
        'fermeture.\n${failures.join('\n')}',
    actionKey: const ValueKey('storage-save-failure-retry'),
    actionLabel: 'Réessayer',
    onAction: onRetry,
  );
}

class _StorageBanner extends StatelessWidget {
  const _StorageBanner({
    required this.message,
    required this.actionKey,
    required this.actionLabel,
    required this.onAction,
    super.key,
  });

  final String message;
  final Key actionKey;
  final String actionLabel;
  final VoidCallback? onAction;

  @override
  Widget build(BuildContext context) {
    final foreground = Theme.of(context).colorScheme.onErrorContainer;
    return Material(
      color: Theme.of(context).colorScheme.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          spacing: 8,
          children: [
            Icon(Icons.warning_amber_rounded, size: 18, color: foreground),
            Expanded(
              child: Text(
                message,
                maxLines: 6,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(color: foreground),
              ),
            ),
            TextButton(
              key: actionKey,
              style: TextButton.styleFrom(foregroundColor: foreground),
              onPressed: onAction,
              child: Text(actionLabel),
            ),
          ],
        ),
      ),
    );
  }
}

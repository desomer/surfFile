/// Composant mutualisé d'historique du moteur d'états ([StatechartHistoryView])
/// et boîte de dialogue modale ouvrable depuis le bouton « Historique » de `F4`
/// ou directement via le raccourci clavier `F5` ([StatechartHistoryDialog]).
///
/// Affiche en temps réel et par ordre chronologique décroissant :
/// - les gardes de navigation lancées ([RouteGuardHistoryRecord]) ;
/// - les changements d'état de toutes les machines actives ([StateTransitionRecord]) ;
/// accompagnés de leur heure exacte (`HH:mm:ss.SSS`) et de l'action d'origine.
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/state_machines/state_machine_models.dart';
import '../../../services/state_machines/app_state_machine_runtime.dart';
import '../../../services/state_machines/route_guard_coordinator.dart';
import '../../../services/state_machines/state_machine_interpreter.dart';
import '../../appearance/state_machine_scope.dart';

/// Filtre d'affichage dans [StatechartHistoryDialog].
enum _HistoryFilter {
  all('Tout'),
  guards('Gardes'),
  transitions('Changements d’état');

  const _HistoryFilter(this.label);
  final String label;
}

class _UnifiedHistoryItem {
  const _UnifiedHistoryItem({
    required this.timestamp,
    required this.isGuard,
    required this.title,
    required this.subtitle,
    required this.origin,
    required this.statusLabel,
    required this.statusColor,
    required this.icon,
    this.machineId,
    this.badgeText,
    this.extraNote,
  });

  final DateTime timestamp;
  final bool isGuard;
  final String title;
  final String subtitle;
  final String origin;
  final String statusLabel;
  final Color statusColor;
  final IconData icon;
  final String? machineId;
  final String? badgeText;
  final String? extraNote;
}

/// Formate un [DateTime] local en heure précise `HH:mm:ss.SSS`.
String formatStatechartHistoryTime(DateTime timestamp) {
  final local = timestamp.toLocal();
  final hh = local.hour.toString().padLeft(2, '0');
  final mm = local.minute.toString().padLeft(2, '0');
  final ss = local.second.toString().padLeft(2, '0');
  final ms = local.millisecond.toString().padLeft(3, '0');
  return '$hh:$mm:$ss.$ms';
}

/// Vue mutualisée (filtres + liste chronologique live) partagée entre
/// [StatechartHistoryDialog] (bouton Historique dans `F4`) et
/// [StatechartHistoryPage] (page dédiée ouvrable avec `F5`).
class StatechartHistoryView extends StatefulWidget {
  /// Crée la vue mutualisée d'historique du moteur d'états.
  const StatechartHistoryView({
    this.runtime,
    this.guardCoordinator,
    super.key,
  });

  /// Moteur runtime des machines à états.
  final AppStateMachineRuntime? runtime;

  /// Coordinateur de gardes de navigation.
  final RouteGuardCoordinator? guardCoordinator;

  /// Compte le nombre total d'entrées actuellement présentes dans l'historique.
  static int totalEntryCount({
    AppStateMachineRuntime? runtime,
    RouteGuardCoordinator? guardCoordinator,
  }) {
    var count = guardCoordinator?.history.length ?? 0;
    if (runtime != null) {
      for (final id in runtime.catalog.machines.keys) {
        count += runtime.snapshotFor(id)?.history.length ?? 0;
      }
    }
    return count;
  }

  /// Efface l'historique conjoint du [runtime] et du [guardCoordinator].
  static void clearAll({
    AppStateMachineRuntime? runtime,
    RouteGuardCoordinator? guardCoordinator,
  }) {
    runtime?.clearHistory();
    guardCoordinator?.clearHistory();
  }

  @override
  State<StatechartHistoryView> createState() => _StatechartHistoryViewState();
}

class _StatechartHistoryViewState extends State<StatechartHistoryView> {
  _HistoryFilter _filter = _HistoryFilter.all;
  String? _machineFilter;

  List<_UnifiedHistoryItem> _collectItems(ColorScheme scheme) {
    final items = <_UnifiedHistoryItem>[];

    // 1. Gardes de navigation évaluées.
    final guardHistory =
        widget.guardCoordinator?.history ?? const <RouteGuardHistoryRecord>[];
    for (final rec in guardHistory) {
      final decisionColor = switch (rec.decision) {
        RouteGuardDecision.allow => Colors.green.shade700,
        RouteGuardDecision.deny => scheme.error,
        RouteGuardDecision.redirect => Colors.amber.shade900,
      };
      final redirectSuffix =
          rec.redirectLocation != null && rec.redirectLocation!.isNotEmpty
          ? ' → ${rec.redirectLocation}'
          : '';
      items.add(
        _UnifiedHistoryItem(
          timestamp: rec.timestamp,
          isGuard: true,
          machineId: rec.machineId,
          badgeText: rec.phase?.jsonName ?? 'garde',
          title: '${rec.guardName} (${rec.fromPath} → ${rec.targetPath})',
          subtitle:
              'Décision : ${rec.decision.jsonName}$redirectSuffix'
              '${rec.machineId != null ? ' · Machine : ${rec.machineId}' : ''}',
          origin: rec.origin,
          statusLabel: rec.decision.jsonName.toUpperCase(),
          statusColor: decisionColor,
          icon: Icons.shield_outlined,
          extraNote: rec.reason,
        ),
      );
    }

    // 2. Changements d'état de chaque machine active.
    final runtime = widget.runtime;
    if (runtime != null) {
      for (final machineId in runtime.catalog.machines.keys) {
        final snapshot = runtime.snapshotFor(machineId);
        if (snapshot == null) continue;
        for (final rec in snapshot.history) {
          final fromText = rec.fromStates.isEmpty
              ? '—'
              : rec.fromStates.join(', ');
          final toText = rec.toStates.isEmpty ? '—' : rec.toStates.join(', ');
          items.add(
            _UnifiedHistoryItem(
              timestamp: rec.timestamp,
              isGuard: false,
              machineId: machineId,
              badgeText: machineId,
              title: rec.accepted
                  ? '$fromText → $toText'
                  : '$fromText (événement ${rec.eventType} ignoré)',
              subtitle:
                  'Événement : ${rec.eventType}'
                  '${rec.guard != null ? ' · Garde : [${rec.guard}]' : ''}',
              origin: rec.origin ?? 'Événement direct (${rec.eventType})',
              statusLabel: rec.accepted ? 'TRANSITION' : 'IGNORÉ',
              statusColor: rec.accepted
                  ? scheme.primary
                  : scheme.onSurfaceVariant,
              icon: rec.accepted
                  ? Icons.swap_horiz_rounded
                  : Icons.block_outlined,
              extraNote: rec.note,
            ),
          );
        }
      }
    }

    // Tri chronologique décroissant (plus récent en haut).
    items.sort((a, b) => b.timestamp.compareTo(a.timestamp));
    return items;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final listenables = <Listenable>[
      if (widget.runtime != null) widget.runtime!,
      if (widget.guardCoordinator != null) widget.guardCoordinator!,
    ];

    return ListenableBuilder(
      listenable: Listenable.merge(listenables),
      builder: (context, _) {
        final allItems = _collectItems(scheme);
        final machineIds = <String>{
          for (final item in allItems)
            if (item.machineId != null && item.machineId!.isNotEmpty)
              item.machineId!,
        }.toList()..sort();

        final filtered = allItems.where((item) {
          if (_filter == _HistoryFilter.guards && !item.isGuard) {
            return false;
          }
          if (_filter == _HistoryFilter.transitions && item.isGuard) {
            return false;
          }
          if (_machineFilter != null && item.machineId != _machineFilter) {
            return false;
          }
          return true;
        }).toList(growable: false);

        final guardCount = allItems.where((i) => i.isGuard).length;
        final transitionCount = allItems.length - guardCount;

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Barre de filtres.
            Container(
              padding: const EdgeInsets.symmetric(
                horizontal: 16,
                vertical: 8,
              ),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      SegmentedButton<_HistoryFilter>(
                        segments: [
                          ButtonSegment(
                            value: _HistoryFilter.all,
                            label: Text('Tout (${allItems.length})'),
                          ),
                          ButtonSegment(
                            value: _HistoryFilter.guards,
                            label: Text('Gardes ($guardCount)'),
                            icon: const Icon(Icons.shield_outlined, size: 15),
                          ),
                          ButtonSegment(
                            value: _HistoryFilter.transitions,
                            label: Text('États ($transitionCount)'),
                            icon: const Icon(
                              Icons.swap_horiz_rounded,
                              size: 15,
                            ),
                          ),
                        ],
                        selected: <_HistoryFilter>{_filter},
                        onSelectionChanged: (s) =>
                            setState(() => _filter = s.first),
                      ),
                      if (machineIds.isNotEmpty)
                        SizedBox(
                          width: 210,
                          child: DropdownButtonFormField<String?>(
                            initialValue: machineIds.contains(_machineFilter)
                                ? _machineFilter
                                : null,
                            isExpanded: true,
                            isDense: true,
                            decoration: const InputDecoration(
                              isDense: true,
                              contentPadding: EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 8,
                              ),
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  'Toutes les machines',
                                  style: TextStyle(fontSize: 12),
                                ),
                              ),
                              for (final id in machineIds)
                                DropdownMenuItem<String?>(
                                  value: id,
                                  child: Text(
                                    id,
                                    style: const TextStyle(fontSize: 12),
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setState(() => _machineFilter = v),
                          ),
                        ),
                    ],
                  ),
                ),

                // Liste chronologique.
                Expanded(
                  child: filtered.isEmpty
                      ? Center(
                          child: Text(
                            allItems.isEmpty
                                ? 'Aucune garde ni aucun changement d’état enregistré pour le moment.'
                                : 'Aucune entrée ne correspond aux filtres actifs.',
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          padding: const EdgeInsets.all(14),
                          itemCount: filtered.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final item = filtered[index];
                            return Container(
                              padding: const EdgeInsets.all(11),
                              decoration: BoxDecoration(
                                color: scheme.surface,
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: scheme.outlineVariant,
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  // Heure précise.
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 7,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: scheme.surfaceContainerHighest,
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      formatStatechartHistoryTime(
                                        item.timestamp,
                                      ),
                                      style: const TextStyle(
                                        fontFamily: 'JetBrains Mono',
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Icon(
                                    item.icon,
                                    size: 18,
                                    color: item.statusColor,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Row(
                                          children: [
                                            Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 6,
                                                    vertical: 2,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: item.statusColor
                                                    .withValues(alpha: 0.14),
                                                borderRadius:
                                                    BorderRadius.circular(5),
                                              ),
                                              child: Text(
                                                item.statusLabel,
                                                style: TextStyle(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: item.statusColor,
                                                ),
                                              ),
                                            ),
                                            if (item.badgeText != null) ...[
                                              const SizedBox(width: 6),
                                              Container(
                                                padding:
                                                    const EdgeInsets.symmetric(
                                                      horizontal: 6,
                                                      vertical: 2,
                                                    ),
                                                decoration: BoxDecoration(
                                                  color: scheme
                                                      .secondaryContainer,
                                                  borderRadius:
                                                      BorderRadius.circular(5),
                                                ),
                                                child: Text(
                                                  item.badgeText!,
                                                  style: TextStyle(
                                                    fontSize: 10,
                                                    fontWeight: FontWeight.w600,
                                                    color: scheme
                                                        .onSecondaryContainer,
                                                  ),
                                                ),
                                              ),
                                            ],
                                            const SizedBox(width: 8),
                                            Expanded(
                                              child: Text(
                                                item.title,
                                                style: const TextStyle(
                                                  fontSize: 12.5,
                                                  fontWeight: FontWeight.w700,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        const SizedBox(height: 3),
                                        Text(
                                          item.subtitle,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            color: scheme.onSurfaceVariant,
                                          ),
                                        ),
                                        const SizedBox(height: 4),
                                        Row(
                                          children: [
                                            Icon(
                                              Icons.touch_app_outlined,
                                              size: 13,
                                              color: scheme.primary,
                                            ),
                                            const SizedBox(width: 4),
                                            Expanded(
                                              child: Text(
                                                'Origine : ${item.origin}',
                                                style: TextStyle(
                                                  fontSize: 11.5,
                                                  fontWeight: FontWeight.w600,
                                                  color: scheme.onSurface,
                                                ),
                                              ),
                                            ),
                                          ],
                                        ),
                                        if (item.extraNote != null &&
                                            item.extraNote!.isNotEmpty) ...[
                                          const SizedBox(height: 2),
                                          Text(
                                            item.extraNote!,
                                            style: TextStyle(
                                              fontSize: 11,
                                              fontStyle: FontStyle.italic,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ],
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
            ),
          ],
        );
      },
    );
  }
}

/// Dialogue modal affichant l'historique horodaté (ouvert depuis le bouton
/// « Historique » de `F4` ou directement via le raccourci **`F5`**).
class StatechartHistoryDialog extends StatelessWidget {
  /// Crée le dialogue d'historique unifié.
  const StatechartHistoryDialog({
    this.runtime,
    this.guardCoordinator,
    super.key,
  });

  /// Moteur runtime des machines à états.
  final AppStateMachineRuntime? runtime;

  /// Coordinateur de gardes de navigation.
  final RouteGuardCoordinator? guardCoordinator;

  static int _openCount = 0;
  static NavigatorState? _activeNavigator;

  /// Indique si le dialogue d'historique est actuellement ouvert.
  static bool get isOpen =>
      _openCount > 0 && (_activeNavigator?.mounted ?? false);

  /// Ferme le dialogue d'historique s'il est actuellement ouvert (bascule `F5`).
  static bool closeIfOpen() {
    final nav = _activeNavigator;
    if (!isOpen || nav == null || !nav.canPop()) {
      _openCount = 0;
      _activeNavigator = null;
      return false;
    }
    nav.pop();
    return true;
  }

  /// Ouvre le dialogue d'historique (résout automatiquement le runtime ambiant si omis).
  static Future<void> show(
    BuildContext context, {
    AppStateMachineRuntime? runtime,
    RouteGuardCoordinator? guardCoordinator,
  }) async {
    if (isOpen) return;
    final nav = Navigator.maybeOf(context);
    if (nav == null) return;
    final resolvedRuntime = runtime ?? AppStateMachineScope.maybeReadOf(context);
    final resolvedCoordinator =
        guardCoordinator ?? AppStateMachineScope.coordinatorReadOf(context);
    _openCount = 1;
    _activeNavigator = nav;
    try {
      await showDialog<void>(
        context: context,
        builder: (_) => StatechartHistoryDialog(
          runtime: resolvedRuntime,
          guardCoordinator: resolvedCoordinator,
        ),
      );
    } finally {
      if (identical(_activeNavigator, nav)) {
        _openCount = 0;
        _activeNavigator = null;
      }
    }
  }

  /// Compte le nombre total d'entrées actuellement présentes dans l'historique.
  static int totalEntryCount({
    AppStateMachineRuntime? runtime,
    RouteGuardCoordinator? guardCoordinator,
  }) => StatechartHistoryView.totalEntryCount(
    runtime: runtime,
    guardCoordinator: guardCoordinator,
  );

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final listenables = <Listenable>[
      ?runtime,
      ?guardCoordinator,
    ];

    return Dialog(
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: SizedBox(
        width: 920,
        height: 620,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                border: Border(
                  bottom: BorderSide(color: scheme.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Icon(Icons.history_rounded, color: scheme.primary),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'Historique du moteur — Gardes & Changements d’état (F5)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  ListenableBuilder(
                    listenable: Listenable.merge(listenables),
                    builder: (context, _) {
                      final count = StatechartHistoryView.totalEntryCount(
                        runtime: runtime,
                        guardCoordinator: guardCoordinator,
                      );
                      return TextButton.icon(
                        key: const ValueKey('statechart-history-clear'),
                        onPressed: count == 0
                            ? null
                            : () => StatechartHistoryView.clearAll(
                                runtime: runtime,
                                guardCoordinator: guardCoordinator,
                              ),
                        icon: const Icon(Icons.delete_sweep_outlined, size: 17),
                        label: const Text('Effacer'),
                      );
                    },
                  ),
                  IconButton(
                    tooltip: 'Fermer (F5 / Échap)',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
            ),
            Expanded(
              child: StatechartHistoryView(
                runtime: runtime,
                guardCoordinator: guardCoordinator,
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLow,
                border: Border(top: BorderSide(color: scheme.outlineVariant)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Fermer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

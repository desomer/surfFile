/// Onglet d'édition de la matrice des gardes de navigation
/// ([RouteGuardsEditorTab]) : `canActivate`, `canDeactivate` et `resolve`.
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../models/editor_page_config.dart';
import '../../../models/state_machines/state_machine_models.dart';

/// Éditeur structuré des [RouteGuardBinding] d'un [AppStateMachineCatalog].
class RouteGuardsEditorTab extends StatelessWidget {
  /// Crée l'onglet d'édition des gardes de route.
  const RouteGuardsEditorTab({
    required this.catalog,
    required this.pageCatalog,
    required this.onCatalogChanged,
    super.key,
  });

  /// Catalogue courant des machines et gardes.
  final AppStateMachineCatalog catalog;

  /// Catalogue de pages de l'application (suggestions de routes).
  final EditorPageCatalog pageCatalog;

  /// Callback de mise à jour du catalogue.
  final ValueChanged<AppStateMachineCatalog> onCatalogChanged;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final guards = catalog.routeGuards;

    return Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Gardes de navigation (Route Guards)',
                      style: TextStyle(
                        fontSize: 15,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'Interceptez les transitions d’écran (canDeactivate → canActivate → resolve) et liez-les à vos machines à états.',
                      style: TextStyle(
                        fontSize: 12,
                        color: scheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('route-guards-add-btn'),
                onPressed: catalog.machines.isEmpty
                    ? null
                    : () => _editGuardDialog(context, existing: null),
                icon: const Icon(Icons.add_moderator_outlined, size: 18),
                label: const Text('Nouvelle garde'),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Expanded(
            child: guards.isEmpty
                ? Center(
                    child: Text(
                      catalog.machines.isEmpty
                          ? 'Créez d’abord une machine à états avant d’ajouter une garde de route.'
                          : 'Aucune garde de navigation définie. Ajoutez une garde canActivate, canDeactivate ou resolve.',
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : ListView.separated(
                    itemCount: guards.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 8),
                    itemBuilder: (context, idx) {
                      final guard = guards[idx];
                      final phaseColor = switch (guard.phase) {
                        RouteGuardPhase.canActivate => scheme.primary,
                        RouteGuardPhase.canDeactivate => Colors.purple,
                        RouteGuardPhase.resolve => Colors.teal,
                      };
                      return Card(
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(10),
                          side: BorderSide(color: scheme.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Row(
                            children: [
                              Switch(
                                value: guard.enabled,
                                onChanged: (v) => onCatalogChanged(
                                  catalog.withRouteGuard(
                                    guard.copyWith(enabled: v),
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: phaseColor.withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  guard.phase.jsonName,
                                  style: TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w700,
                                    color: phaseColor,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      '${guard.name} · ${guard.routePattern}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                      ),
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      'Machine : ${guard.machineId}'
                                      '${guard.triggerEvent != null ? ' · Event : ${guard.triggerEvent}' : ''}'
                                      ' · allow: [${guard.allowStates.join(', ')}]'
                                      '${guard.redirectPath != null ? ' · redirect → ${guard.redirectPath}' : ''}',
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              IconButton(
                                tooltip: 'Modifier',
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () =>
                                    _editGuardDialog(context, existing: guard),
                              ),
                              IconButton(
                                tooltip: 'Supprimer',
                                color: scheme.error,
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                onPressed: () => onCatalogChanged(
                                  catalog.withoutRouteGuard(guard.id),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Future<void> _editGuardDialog(
    BuildContext context, {
    required RouteGuardBinding? existing,
  }) async {
    final machineIds = catalog.machines.keys.toList()..sort();
    var machineId = existing?.machineId ?? machineIds.first;
    var phase = existing?.phase ?? RouteGuardPhase.canActivate;
    var fallback = existing?.fallbackDecision ?? RouteGuardDecision.redirect;
    var appendReturnUrl = existing?.appendReturnUrl ?? true;

    final nameCtrl = TextEditingController(
      text: existing?.name ?? 'Accès protégé',
    );
    final routeCtrl = TextEditingController(
      text:
          existing?.routePattern ??
          pageCatalog.pages.firstOrNull?.path ??
          '/dashboard*',
    );
    final eventCtrl = TextEditingController(text: existing?.triggerEvent ?? '');
    final allowCtrl = TextEditingController(
      text: existing?.allowStates.join(', ') ?? 'authenticated',
    );
    final denyCtrl = TextEditingController(
      text: existing?.denyStates.join(', ') ?? '',
    );
    final redirectStatesCtrl = TextEditingController(
      text: existing?.redirectStates.join(', ') ?? 'idle',
    );
    final redirectPathCtrl = TextEditingController(
      text: existing?.redirectPath ?? '/login',
    );
    final timeoutCtrl = TextEditingController(
      text: '${existing?.timeoutMs ?? 10000}',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setLocal) => AlertDialog(
          title: Text(
            existing == null
                ? 'Nouvelle garde de navigation'
                : 'Modifier la garde',
          ),
          content: SizedBox(
            width: 520,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextField(
                    controller: nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom de la garde',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: routeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Motif de route (ex. /admin/* ou *)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: DropdownButtonFormField<RouteGuardPhase>(
                          initialValue: phase,
                          decoration: const InputDecoration(
                            labelText: 'Phase',
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final p in RouteGuardPhase.values)
                              DropdownMenuItem(value: p, child: Text(p.label)),
                          ],
                          onChanged: (v) {
                            if (v != null) setLocal(() => phase = v);
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: machineIds.contains(machineId)
                        ? machineId
                        : machineIds.first,
                    decoration: const InputDecoration(
                      labelText: 'Machine à états associée',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final id in machineIds)
                        DropdownMenuItem(
                          value: id,
                          child: Text('${catalog.machines[id]!.name} ($id)'),
                        ),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => machineId = v);
                    },
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: eventCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'Événement déclencheur (optionnel, mode asynchrone)',
                      hintText: 'ex. ATTEMPT_LEAVE ou CHECK_AUTH',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: allowCtrl,
                    decoration: const InputDecoration(
                      labelText: 'États autorisant (allow, séparés par virgule)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: denyCtrl,
                    decoration: const InputDecoration(
                      labelText: 'États bloquant (deny, séparés par virgule)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    controller: redirectStatesCtrl,
                    decoration: const InputDecoration(
                      labelText:
                          'États redirigeant (redirect, séparés par virgule)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: redirectPathCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Route de redirection (ex. /login)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: timeoutCtrl,
                          keyboardType: TextInputType.number,
                          decoration: const InputDecoration(
                            labelText: 'Timeout async (ms)',
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<RouteGuardDecision>(
                    initialValue: fallback,
                    decoration: const InputDecoration(
                      labelText: 'Décision par défaut / en cas de timeout',
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      for (final d in RouteGuardDecision.values)
                        DropdownMenuItem(value: d, child: Text(d.label)),
                    ],
                    onChanged: (v) {
                      if (v != null) setLocal(() => fallback = v);
                    },
                  ),
                  CheckboxListTile(
                    value: appendReturnUrl,
                    contentPadding: EdgeInsets.zero,
                    dense: true,
                    title: const Text(
                      'Injecter ?returnUrl=<destination> lors d’une redirection',
                    ),
                    onChanged: (v) =>
                        setLocal(() => appendReturnUrl = v ?? true),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );

    List<String> splitCsv(String raw) => <String>[
      for (final s in raw.split(','))
        if (s.trim().isNotEmpty) s.trim(),
    ];

    if (saved == true &&
        nameCtrl.text.trim().isNotEmpty &&
        routeCtrl.text.trim().isNotEmpty) {
      final guard = RouteGuardBinding(
        id: existing?.id ?? 'guard_${shortid.generate()}',
        name: nameCtrl.text.trim(),
        routePattern: routeCtrl.text.trim(),
        phase: phase,
        machineId: machineId,
        triggerEvent: eventCtrl.text.trim().isEmpty
            ? null
            : eventCtrl.text.trim(),
        allowStates: splitCsv(allowCtrl.text),
        denyStates: splitCsv(denyCtrl.text),
        redirectStates: splitCsv(redirectStatesCtrl.text),
        redirectPath: redirectPathCtrl.text.trim().isEmpty
            ? null
            : redirectPathCtrl.text.trim(),
        appendReturnUrl: appendReturnUrl,
        timeoutMs: int.tryParse(timeoutCtrl.text.trim()) ?? 10000,
        fallbackDecision: fallback,
        enabled: existing?.enabled ?? true,
      );
      onCatalogChanged(catalog.withRouteGuard(guard));
    }

    nameCtrl.dispose();
    routeCtrl.dispose();
    eventCtrl.dispose();
    allowCtrl.dispose();
    denyCtrl.dispose();
    redirectStatesCtrl.dispose();
    redirectPathCtrl.dispose();
    timeoutCtrl.dispose();
  }
}

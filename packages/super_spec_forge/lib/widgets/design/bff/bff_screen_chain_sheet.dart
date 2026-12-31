/// Fiche d'un écran dans l'atelier BFF : ses endpoints, puis la chaîne de
/// celui qui est sélectionné ([BffScreenChainSheet]).
library;

import 'package:material_ui/material_ui.dart';

import '../../../models/frontend_screen_api_call_spec.dart';
import '../../../services/bff_screen_chain_resolver.dart';
import 'bff_aggregation_matrix.dart' show bffWarningColor;

/// Affiche, en lecture seule, d'où viennent les données d'un écran.
class BffScreenChainSheet extends StatelessWidget {
  /// Crée la fiche de [chain].
  const BffScreenChainSheet({
    required this.overview,
    required this.chain,
    required this.callIndex,
    required this.onSelectCall,
    required this.onOpenChain,
    required this.onBack,
    required this.onOpenScreen,
    required this.onOpenEndpoint,
    required this.onOpenContracts,
    required this.onOpenUseCase,
    required this.onOpenOutbound,
    super.key,
  });

  /// Vue d'ensemble, pour l'écran suivant et les endpoints partagés.
  final BffAggregationOverview overview;

  /// Écran affiché.
  final BffScreenChain chain;

  /// Rang de l'appel sélectionné.
  final int callIndex;

  /// Sélectionne un autre appel de l'écran.
  final ValueChanged<int> onSelectCall;

  /// Ouvre la fiche d'un autre écran.
  final void Function(String screenId, int callIndex) onOpenChain;

  /// Revient à la matrice.
  final VoidCallback onBack;

  /// Ouvre l'écran dans son atelier.
  final VoidCallback onOpenScreen;

  /// Ouvre le point d'entrée d'une chaîne.
  final ValueChanged<BffEndpointChain> onOpenEndpoint;

  /// Ouvre les contrats.
  final VoidCallback onOpenContracts;

  /// Ouvre un cas d'usage, ou la liste avec `null`.
  final ValueChanged<String?> onOpenUseCase;

  /// Ouvre un appel sortant, ou la liste avec `null`.
  final void Function(BffEndpointChain, BffChainOutboundCall?) onOpenOutbound;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final endpoints = chain.endpoints;
    final index = endpoints.isEmpty
        ? 0
        : callIndex.clamp(0, endpoints.length - 1);
    final selected = endpoints.isEmpty ? null : endpoints[index];
    final position = overview.screens.indexOf(chain);
    void openAt(int offset) {
      final count = overview.screens.length;
      onOpenChain(
        overview.screens[(position + offset + count) % count].screen.id,
        0,
      );
    }

    return SingleChildScrollView(
      padding: const EdgeInsets.all(20),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1200),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 20,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('bff-sheet-back'),
                    onPressed: onBack,
                    icon: const Icon(Icons.chevron_left_rounded),
                    label: const Text('Tous les écrans'),
                  ),
                  if (overview.screens.length > 1) ...[
                    OutlinedButton(
                      key: const ValueKey('bff-sheet-previous'),
                      onPressed: () => openAt(-1),
                      child: const Text('Écran précédent'),
                    ),
                    OutlinedButton(
                      key: const ValueKey('bff-sheet-next'),
                      onPressed: () => openAt(1),
                      child: const Text('Écran suivant'),
                    ),
                  ],
                  TextButton.icon(
                    key: const ValueKey('bff-sheet-open-screen'),
                    onPressed: onOpenScreen,
                    icon: const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text('Ouvrir l’écran dans son atelier'),
                  ),
                ],
              ),
              Wrap(
                spacing: 12,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    chain.screen.name,
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  Text(
                    chain.screen.routePath,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              if (selected == null)
                const Text('Cet écran ne décrit aucun appel API.')
              else ...[
                _section(
                  context,
                  'Endpoints appelés par cet écran',
                  _buildEndpoints(context, index),
                ),
                _buildShared(context, selected),
                _section(
                  context,
                  'Chaîne de ${selected.call.signature}',
                  _buildChain(context, selected),
                ),
                if (selected.outboundCalls.isNotEmpty)
                  _section(
                    context,
                    'Microservices appelés',
                    _buildOutbound(context, selected),
                  ),
                if (chain.gapsCount > 0)
                  _section(context, 'À compléter', _buildGaps(context))
                else
                  Text(
                    'Rien à compléter : chaque endpoint de cet écran a une chaîne complète.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _section(BuildContext context, String title, Widget child) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    spacing: 10,
    children: [
      Text(
        title,
        style: Theme.of(context).textTheme.titleMedium
            ?.copyWith(fontWeight: FontWeight.w600),
      ),
      child,
    ],
  );

  Widget _buildEndpoints(BuildContext context, int selectedIndex) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Wrap(
      spacing: 16,
      runSpacing: 16,
      children: [
        for (final trigger in FrontendApiCallTrigger.values)
          if (chain.endpoints.any((e) => e.call.trigger == trigger))
            SizedBox(
              width: 300,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 8,
                children: [
                  Text(trigger.label, style: theme.textTheme.labelLarge),
                  for (final (index, endpoint) in chain.endpoints.indexed)
                    if (endpoint.call.trigger == trigger)
                      Material(
                        color: index == selectedIndex
                            ? colors.primaryContainer
                            : colors.surfaceContainerLowest,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                          side: BorderSide(
                            color: index == selectedIndex
                                ? colors.primary
                                : colors.outlineVariant,
                          ),
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Semantics(
                          selected: index == selectedIndex,
                          child: InkWell(
                            key: ValueKey('bff-endpoint-$index'),
                            onTap: () => onSelectCall(index),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Text(
                                    endpoint.call.signature,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  if (endpoint.call.purpose.isNotEmpty)
                                    Text(
                                      endpoint.call.purpose,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  Text(
                                    endpoint.gaps.isNotEmpty
                                        ? endpoint.gaps
                                              .map((g) => g.label)
                                              .join(', ')
                                        : endpoint.isDirect
                                        ? 'Appel direct, sans BFF'
                                        : 'Chaîne complète',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w500,
                                      color: endpoint.gaps.isEmpty
                                          ? null
                                          : bffWarningColor(context),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                      ),
                ],
              ),
            ),
      ],
    );
  }

  Widget _buildShared(BuildContext context, BffEndpointChain endpoint) {
    final others = overview.screensSharing(
      endpoint.endpointId,
      chain.screen.id,
    );
    if (others.isEmpty) return const SizedBox.shrink();
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        const Text('Cet endpoint sert aussi à :'),
        for (final other in others)
          ActionChip(
            key: ValueKey('bff-shared-${other.screen.id}'),
            label: Text(other.screen.name),
            onPressed: () => onOpenChain(
              other.screen.id,
              other.endpoints.indexWhere(
                (e) => e.endpointId == endpoint.endpointId,
              ),
            ),
          ),
      ],
    );
  }

  Widget _buildChain(BuildContext context, BffEndpointChain endpoint) {
    final match = endpoint.match;
    final owner = endpoint.owner;
    final steps = <Widget>[
      _step(
        context,
        id: 'endpoint',
        label: owner == null || endpoint.isDirect
            ? 'Point d’entrée'
            : 'Point d’entrée du BFF',
        value: match == null
            ? null
            : '${endpoint.call.signature}\n${owner?.name ?? 'Service non précisé'}'
                  '${match.exact ? '' : '\nPréfixe différent'}',
        missing: 'À créer',
        onTap: () => onOpenEndpoint(endpoint),
      ),
      _step(
        context,
        id: 'contract',
        label: 'Données renvoyées',
        value: endpoint.contractNames.isEmpty
            ? null
            : endpoint.contractNames.join('\n'),
        missing: 'Non précisées',
        optional: true,
        onTap: onOpenContracts,
      ),
      if (!endpoint.isDirect)
        _step(
          context,
          id: 'usecase',
          label: 'Cas d’usage',
          value: endpoint.useCases.isEmpty
              ? null
              : endpoint.useCases.map((u) => u.name).join('\n'),
          missing: 'À relier',
          onTap: () => onOpenUseCase(endpoint.useCases.firstOrNull?.id),
        ),
      _step(
        context,
        id: 'targets',
        label: 'Microservices',
        value: endpoint.targets.isEmpty
            ? null
            : endpoint.targets.map((t) => t.name).join('\n'),
        missing: 'Inconnus',
        onTap: endpoint.isDirect
            ? () => onOpenEndpoint(endpoint)
            : () => onOpenOutbound(endpoint, null),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth < 720) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 8,
            children: steps,
          );
        }
        return IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              for (final (index, step) in steps.indexed) ...[
                if (index > 0)
                  const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 2),
                    child: Icon(Icons.chevron_right_rounded, size: 20),
                  ),
                Expanded(child: step),
              ],
            ],
          ),
        );
      },
    );
  }

  Widget _step(
    BuildContext context, {
    required String id,
    required String label,
    required String? value,
    required String missing,
    required VoidCallback onTap,
    bool optional = false,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final warning = optional
        ? colors.onSurfaceVariant
        : bffWarningColor(context);
    return Material(
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: value == null && !optional ? warning : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: ValueKey('bff-step-$id'),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Text(label, style: theme.textTheme.bodySmall),
              Text(
                value ?? missing,
                style: theme.textTheme.bodyMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                  color: value == null ? warning : null,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildOutbound(BuildContext context, BffEndpointChain endpoint) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Column(
        children: [
          for (final (index, outbound) in endpoint.outboundCalls.indexed) ...[
            if (index > 0) const Divider(height: 1),
            ListTile(
              key: ValueKey('bff-outbound-$index'),
              onTap: () => onOpenOutbound(endpoint, outbound),
              title: Text('${outbound.target.name} · ${outbound.signature}'),
              subtitle: Text(_outboundSummary(outbound)),
              trailing: const Icon(Icons.chevron_right_rounded),
            ),
          ],
        ],
      ),
    );
  }

  static String _outboundSummary(BffChainOutboundCall outbound) {
    final fallbacks = <String>{
      for (final rule in outbound.details.errorMappings)
        if (rule.fallbackStrategy.trim().isNotEmpty)
          rule.fallbackStrategy.trim(),
    };
    return <String>[
      'Cas d’usage : ${outbound.useCases.map((u) => u.name).join(', ')}',
      if (outbound.target.service == null) 'système cible à préciser',
      'délai max ${outbound.details.resilience.timeoutMs} ms',
      fallbacks.isEmpty
          ? 'aucun repli décrit'
          : 'repli : ${fallbacks.join(', ')}',
    ].join(' · ');
  }

  Widget _buildGaps(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        for (final (index, endpoint) in chain.endpoints.indexed)
          for (final gap in endpoint.gaps)
            Container(
              key: ValueKey('bff-gap-$index-${gap.name}'),
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 8),
              decoration: BoxDecoration(
                color: bffWarningColor(context).withValues(alpha: 0.12),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                spacing: 16,
                children: [
                  Expanded(
                    child: Text(
                      _gapMessage(endpoint, gap),
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  FilledButton(
                    key: ValueKey('bff-gap-action-$index-${gap.name}'),
                    onPressed: () => switch (gap) {
                      BffChainGap.endpoint ||
                      BffChainGap.useCase => onOpenEndpoint(endpoint),
                      BffChainGap.outbound => onOpenOutbound(endpoint, null),
                      BffChainGap.target => onOpenOutbound(
                        endpoint,
                        endpoint.outboundCalls.firstWhere(
                          (o) => o.target.service == null,
                        ),
                      ),
                    },
                    child: Text(switch (gap) {
                      BffChainGap.endpoint => 'Voir les points d’entrée',
                      BffChainGap.useCase => 'Relier un cas d’usage',
                      BffChainGap.outbound => 'Relier un appel',
                      BffChainGap.target => 'Préciser le système',
                    }),
                  ),
                ],
              ),
            ),
      ],
    );
  }

  static String _gapMessage(BffEndpointChain endpoint, BffChainGap gap) {
    final signature = endpoint.call.signature;
    return switch (gap) {
      BffChainGap.endpoint =>
        'Le front appelle $signature, mais aucun point d’entrée du domaine n’y correspond, ou plusieurs conviennent.',
      BffChainGap.useCase =>
        '$signature n’est lié à aucun cas d’usage : on ne sait pas quels services il appelle.',
      BffChainGap.outbound =>
        '$signature a un cas d’usage, mais aucun appel sortant ne lui est relié.',
      BffChainGap.target =>
        '$signature déclenche un appel sortant dont le système cible n’est pas précisé.',
    };
  }
}

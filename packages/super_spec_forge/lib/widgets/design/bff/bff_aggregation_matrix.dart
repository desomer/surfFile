/// Matrice écrans × microservices de l'atelier BFF, avec son volet de détail
/// ([BffAggregationMatrix]).
library;

import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../services/bff_screen_chain_resolver.dart';

/// Couleur des points à compléter, lisible en thème clair et sombre.
Color bffWarningColor(BuildContext context) =>
    Theme.of(context).brightness == Brightness.dark
    ? const Color(0xFFFFB77C)
    : const Color(0xFF8A4B00);

/// Accorde [noun] avec [count] (« 1 écran », « 2 écrans »).
String bffCount(int count, String noun) =>
    '$count $noun${count > 1 ? 's' : ''}';

/// Case ou colonne sélectionnée ; `screenId` nul désigne la colonne entière.
typedef _Selection = ({
  String? screenId,
  int? callIndex,
  BffChainTarget target,
});

/// Une ligne par écran, dépliable par endpoint ; une colonne par système.
class BffAggregationMatrix extends StatefulWidget {
  /// Crée la matrice de [overview].
  const BffAggregationMatrix({
    required this.overview,
    required this.hasBff,
    required this.expandedScreenIds,
    required this.onToggleExpanded,
    required this.onOpenScreen,
    required this.onOpenOutbound,
    super.key,
  });

  /// Chaînes à afficher.
  final BffAggregationOverview overview;

  /// Vrai si le domaine déclare un BFF.
  final bool hasBff;

  /// Écrans dépliés.
  final Set<String> expandedScreenIds;

  /// Déplie ou replie un écran.
  final ValueChanged<String> onToggleExpanded;

  /// Ouvre la fiche d'un écran sur un de ses appels.
  final void Function(String screenId, int callIndex) onOpenScreen;

  /// Ouvre les mappings sortants vers une cible.
  final ValueChanged<BffChainTarget> onOpenOutbound;

  @override
  State<BffAggregationMatrix> createState() => _BffAggregationMatrixState();
}

class _BffAggregationMatrixState extends State<BffAggregationMatrix> {
  static const double _headerHeight = 64;
  static const double _screenHeight = 64;
  static const double _endpointHeight = 56;
  static const double _nameWidth = 300;
  static const double _stateWidth = 180;
  static const double _minTargetWidth = 140;

  final ScrollController _horizontal = ScrollController();
  _Selection? _selection;

  @override
  void dispose() {
    _horizontal.dispose();
    super.dispose();
  }

  /// Sélection encore valable, à défaut la première colonne.
  _Selection? get _effectiveSelection {
    final targets = widget.overview.targets;
    final current = _selection;
    if (current != null &&
        targets.contains(current.target) &&
        (current.screenId == null ||
            widget.overview.screens.any(
              (s) =>
                  s.screen.id == current.screenId &&
                  (current.callIndex ?? 0) < math.max(1, s.endpoints.length),
            ))) {
      return current;
    }
    return targets.isEmpty
        ? null
        : (screenId: null, callIndex: null, target: targets.first);
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final wide = constraints.maxWidth >= 1080;
      final matrix = _buildMain(context);
      final detail = _buildDetail(context);
      if (!wide) {
        return SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(padding: const EdgeInsets.all(16), child: matrix),
              ?detail,
            ],
          ),
        );
      }
      return Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(20),
              child: matrix,
            ),
          ),
          if (detail != null)
            SizedBox(
              width: 340,
              child: ColoredBox(
                color: Theme.of(context).colorScheme.surfaceContainerLow,
                child: SingleChildScrollView(child: detail),
              ),
            ),
        ],
      );
    },
  );

  Widget _buildMain(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 14,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 4,
          children: [
            Text(
              'Quel écran dépend de quel service ?',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            Text(
              'Déplie un écran pour voir ses endpoints. Clique sur son nom pour ouvrir sa fiche.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (!widget.hasBff)
          Text(
            'Aucun BFF n’est déclaré dans ce domaine : les appels des écrans sont affichés quand même.',
            key: const ValueKey('bff-none-declared'),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: bffWarningColor(context),
            ),
          ),
        DecoratedBox(
          position: DecorationPosition.foreground,
          decoration: BoxDecoration(
            border: Border.all(color: colors.outlineVariant),
            borderRadius: BorderRadius.circular(12),
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: Material(
              color: colors.surfaceContainerLowest,
              child: LayoutBuilder(builder: _buildTable),
            ),
          ),
        ),
        _buildLegend(context),
      ],
    );
  }

  Widget _buildTable(BuildContext context, BoxConstraints constraints) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final targets = widget.overview.targets;
    // Sur une fenêtre étroite, les noms laissent de la place aux services.
    final nameWidth = math.min(_nameWidth, constraints.maxWidth * 0.4);
    final stateWidth = math.min(_stateWidth, constraints.maxWidth * 0.25);
    final available = constraints.maxWidth - nameWidth - stateWidth;
    final targetWidth = targets.isEmpty
        ? available
        : math.max(_minTargetWidth, available / targets.length);
    final names = <Widget>[_headerLabel(context, 'Écrans et endpoints')];
    final states = <Widget>[_headerLabel(context, 'État')];
    final rows = <Widget>[
      Row(
        children: [
          for (final target in targets)
            SizedBox(width: targetWidth, child: _targetHeader(context, target)),
        ],
      ),
    ];
    for (final screen in widget.overview.screens) {
      final expanded = widget.expandedScreenIds.contains(screen.screen.id);
      names.add(_screenName(context, screen, expanded: expanded));
      states.add(_screenState(context, screen));
      rows.add(
        Row(
          children: [
            for (final target in targets)
              SizedBox(
                width: targetWidth,
                child: _cell(context, screen, target, null),
              ),
          ],
        ),
      );
      if (!expanded) continue;
      for (final (index, endpoint) in screen.endpoints.indexed) {
        names.add(_endpointName(context, screen, index));
        states.add(
          _stateCell(
            context,
            height: _endpointHeight,
            text: endpoint.gaps.map((g) => g.label).join(', '),
            color: bffWarningColor(context),
            shaded: true,
          ),
        );
        rows.add(
          Row(
            children: [
              for (final target in targets)
                SizedBox(
                  width: targetWidth,
                  child: _cell(context, screen, target, index),
                ),
            ],
          ),
        );
      }
    }

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        SizedBox(
          width: nameWidth,
          child: Column(children: names),
        ),
        SizedBox(
          width: available,
          child: targets.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'Aucun microservice relié pour l’instant.',
                    style: theme.textTheme.bodyMedium,
                  ),
                )
              : Scrollbar(
                  controller: _horizontal,
                  child: SingleChildScrollView(
                    controller: _horizontal,
                    scrollDirection: Axis.horizontal,
                    // Les fonds `Ink` se peignent sur le Material parent : il
                    // doit défiler avec eux pour être rogné.
                    child: Material(
                      type: MaterialType.transparency,
                      child: Column(children: rows),
                    ),
                  ),
                ),
        ),
        Container(
          width: stateWidth,
          foregroundDecoration: BoxDecoration(
            border: Border(left: BorderSide(color: colors.outlineVariant)),
          ),
          child: Column(children: states),
        ),
      ],
    );
  }

  Widget _frame(
    BuildContext context, {
    required double height,
    required Widget child,
    bool shaded = false,
    bool header = false,
    EdgeInsetsGeometry padding = const EdgeInsets.symmetric(horizontal: 12),
  }) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      height: height,
      width: double.infinity,
      alignment: Alignment.centerLeft,
      padding: padding,
      decoration: BoxDecoration(
        color: header
            ? colors.surfaceContainerLow
            : shaded
            ? colors.surfaceContainerLow.withValues(alpha: 0.6)
            : null,
        border: Border(
          right: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.5),
          ),
          top: header
              ? BorderSide.none
              : BorderSide(color: colors.outlineVariant.withValues(alpha: 0.5)),
        ),
      ),
      child: child,
    );
  }

  Widget _headerLabel(BuildContext context, String label) => _frame(
    context,
    height: _headerHeight,
    header: true,
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelLarge
          ?.copyWith(fontWeight: FontWeight.w600),
    ),
  );

  Widget _targetHeader(BuildContext context, BffChainTarget target) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final selection = _effectiveSelection;
    final selected = selection?.screenId == null && selection?.target == target;
    return _frame(
      context,
      height: _headerHeight,
      header: true,
      padding: const EdgeInsets.all(4),
      child: Semantics(
        selected: selected,
        child: InkWell(
          key: ValueKey('bff-target-${target.key}'),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(
            () =>
                _selection = (screenId: null, callIndex: null, target: target),
          ),
          child: Ink(
            decoration: BoxDecoration(
              color: selected ? colors.primaryContainer : null,
              borderRadius: BorderRadius.circular(8),
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    target.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    target.service == null
                        ? 'À préciser'
                        : bffCount(
                            widget.overview.screensUsing(target).length,
                            'écran',
                          ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: target.service == null
                          ? bffWarningColor(context)
                          : null,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _screenName(
    BuildContext context,
    BffScreenChain screen, {
    required bool expanded,
  }) {
    final theme = Theme.of(context);
    final id = screen.screen.id;
    return _frame(
      context,
      height: _screenHeight,
      padding: const EdgeInsets.only(left: 2, right: 4),
      child: Row(
        children: [
          IconButton(
            key: ValueKey('bff-expand-$id'),
            tooltip: expanded ? 'Replier' : 'Déplier les endpoints',
            onPressed: screen.endpoints.isEmpty
                ? null
                : () => widget.onToggleExpanded(id),
            icon: Icon(
              expanded
                  ? Icons.expand_more_rounded
                  : Icons.chevron_right_rounded,
            ),
          ),
          Expanded(
            child: _nameButton(
              context,
              key: ValueKey('bff-open-$id'),
              title: screen.screen.name,
              titleStyle: theme.textTheme.titleSmall,
              subtitle: screen.endpoints.isEmpty
                  ? 'Aucun appel API'
                  : bffCount(screen.endpoints.length, 'endpoint'),
              onTap: () => widget.onOpenScreen(id, 0),
            ),
          ),
        ],
      ),
    );
  }

  Widget _endpointName(BuildContext context, BffScreenChain screen, int index) {
    final call = screen.endpoints[index].call;
    return _frame(
      context,
      height: _endpointHeight,
      shaded: true,
      padding: const EdgeInsets.only(left: 58, right: 4),
      child: _nameButton(
        context,
        key: ValueKey('bff-open-${screen.screen.id}-$index'),
        title: call.signature,
        titleStyle: Theme.of(context).textTheme.bodyMedium,
        subtitle: call.trigger.label,
        onTap: () => widget.onOpenScreen(screen.screen.id, index),
      ),
    );
  }

  Widget _nameButton(
    BuildContext context, {
    required Key key,
    required String title,
    required TextStyle? titleStyle,
    required String subtitle,
    required VoidCallback onTap,
  }) => Tooltip(
    message: title,
    waitDuration: const Duration(milliseconds: 600),
    child: InkWell(
      key: key,
      borderRadius: BorderRadius.circular(8),
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
        child: SizedBox(
          width: double.infinity,
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: titleStyle?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
              Text(
                subtitle,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ],
          ),
        ),
      ),
    ),
  );

  Widget _screenState(BuildContext context, BffScreenChain screen) {
    final gaps = screen.gapsCount;
    return _stateCell(
      context,
      height: _screenHeight,
      text: screen.endpoints.isEmpty
          ? 'Appels non décrits'
          : gaps == 0
          ? 'Rien à compléter'
          : '${bffCount(gaps, 'point')} à compléter',
      color: gaps > 0
          ? bffWarningColor(context)
          : Theme.of(context).colorScheme.onSurfaceVariant,
    );
  }

  Widget _stateCell(
    BuildContext context, {
    required double height,
    required String text,
    required Color color,
    bool shaded = false,
  }) => _frame(
    context,
    height: height,
    shaded: shaded,
    child: Text(
      text,
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
      style: Theme.of(context).textTheme.bodySmall
          ?.copyWith(color: color, fontWeight: FontWeight.w500),
    ),
  );

  Widget _cell(
    BuildContext context,
    BffScreenChain screen,
    BffChainTarget target,
    int? callIndex,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final endpoints = callIndex == null
        ? screen.endpoints
        : <BffEndpointChain>[screen.endpoints[callIndex]];
    final calls = <BffChainOutboundCall>[
      for (final endpoint in endpoints) ...endpoint.callsTo(target),
    ];
    final direct = endpoints
        .where((e) => e.isDirect && e.targets.contains(target))
        .length;
    final total = calls.length + direct;
    final unknown = total == 0 && endpoints.any((e) => e.isUnknown);
    final label = total == 0
        ? (unknown ? 'Inconnu' : 'Aucun appel')
        : calls.isEmpty
        ? 'Appel direct'
        : bffCount(total, 'appel');
    final detail = calls.length == 1 && direct == 0
        ? calls.single.signature
        : '';
    final selection = _effectiveSelection;
    final selected =
        selection != null &&
        selection.screenId == screen.screen.id &&
        selection.callIndex == callIndex &&
        selection.target == target;
    final foreground = total > 0
        ? colors.onPrimaryContainer
        : unknown
        ? bffWarningColor(context)
        : colors.onSurfaceVariant;
    return _frame(
      context,
      height: callIndex == null ? _screenHeight : _endpointHeight,
      shaded: callIndex != null,
      padding: const EdgeInsets.all(4),
      child: Semantics(
        selected: selected,
        label: '${screen.screen.name}, ${target.name}',
        child: InkWell(
          key: ValueKey(
            'bff-cell-${screen.screen.id}-${callIndex ?? 'all'}-${target.key}',
          ),
          borderRadius: BorderRadius.circular(8),
          onTap: () => setState(
            () => _selection = (
              screenId: screen.screen.id,
              callIndex: callIndex,
              target: target,
            ),
          ),
          child: Ink(
            decoration: BoxDecoration(
              color: total > 0 ? colors.primaryContainer : null,
              borderRadius: BorderRadius.circular(8),
              border: selected
                  ? Border.all(color: colors.onSurface, width: 2)
                  : unknown
                  ? Border.all(color: foreground.withValues(alpha: 0.6))
                  : null,
            ),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            child: SizedBox(
              width: double.infinity,
              height: double.infinity,
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: foreground,
                      fontWeight: total > 0 ? FontWeight.w600 : null,
                    ),
                  ),
                  if (detail.isNotEmpty)
                    Text(
                      detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: foreground,
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildLegend(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    Widget item(BoxDecoration decoration, String label) => Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 8,
      children: [
        Container(
          width: 16,
          height: 16,
          decoration: decoration.copyWith(
            borderRadius: BorderRadius.circular(4),
          ),
        ),
        Flexible(child: Text(label, style: theme.textTheme.bodySmall)),
      ],
    );
    return Wrap(
      spacing: 20,
      runSpacing: 8,
      children: [
        item(
          BoxDecoration(color: colors.primaryContainer),
          'Le service est appelé',
        ),
        item(
          BoxDecoration(border: Border.all(color: bffWarningColor(context))),
          'Inconnu : la chaîne est incomplète',
        ),
      ],
    );
  }

  Widget? _buildDetail(BuildContext context) {
    final selection = _effectiveSelection;
    if (selection == null) return null;
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final target = selection.target;
    final screen = widget.overview.screens
        .where((s) => s.screen.id == selection.screenId)
        .firstOrNull;
    final lines = <({String label, String value})>[];
    final String kicker;
    final String title;
    final String intro;

    void addLines(BffEndpointChain endpoint, {String prefix = ''}) {
      final calls = endpoint.callsTo(target);
      if (calls.isEmpty && !endpoint.targets.contains(target)) return;
      lines.add((
        label:
            '$prefix${endpoint.call.signature} · ${endpoint.call.trigger.label}',
        value: calls.isEmpty
            ? 'Appel direct, sans passer par un BFF'
            : calls.map((c) => c.signature).join('\n'),
      ));
    }

    var callIndex = selection.callIndex ?? 0;
    if (screen == null) {
      final users = widget.overview.screensUsing(target);
      kicker = target.service?.kind.shortLabel ?? 'Système à préciser';
      title = target.name;
      intro = users.length > 1
          ? '${users.length} écrans en dépendent.'
          : 'Un seul écran en dépend.';
      for (final user in users) {
        for (final endpoint in user.endpoints) {
          addLines(endpoint, prefix: '${user.screen.name}\n');
        }
      }
    } else {
      final index = selection.callIndex;
      final endpoints = index == null
          ? screen.endpoints
          : <BffEndpointChain>[screen.endpoints[index]];
      endpoints.forEach(addLines);
      kicker = screen.screen.name;
      title = target.name;
      final unknown = endpoints.where((e) => e.isUnknown).toList();
      if (lines.isNotEmpty) {
        intro = lines.length > 1
            ? 'Appelé par ${lines.length} endpoints de cet écran.'
            : 'Appelé par un endpoint de cet écran.';
        if (index == null) {
          callIndex = screen.endpoints.indexWhere(
            (e) => e.targets.contains(target),
          );
        }
      } else if (unknown.isNotEmpty) {
        intro = 'Lien inconnu : la chaîne s’arrête avant les microservices. La fiche montre quoi compléter.';
        for (final endpoint in unknown) {
          lines.add((
            label: endpoint.call.signature,
            value: endpoint.gaps.map((g) => g.label).join(', '),
          ));
        }
        if (index == null) callIndex = screen.endpoints.indexOf(unknown.first);
      } else {
        intro = 'Ce service n’est pas appelé ici.';
      }
    }

    return Padding(
      key: const ValueKey('bff-detail'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 14,
        children: [
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(kicker, style: theme.textTheme.bodySmall),
              Text(
                title,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          Text(intro, style: theme.textTheme.bodyMedium),
          if (lines.isNotEmpty)
            Material(
              color: colors.surfaceContainerLowest,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (index, line) in lines.indexed) ...[
                    if (index > 0) const Divider(height: 1),
                    Padding(
                      padding: const EdgeInsets.all(12),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          Text(line.label, style: theme.textTheme.bodySmall),
                          Text(
                            line.value,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w500,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          Align(
            alignment: Alignment.centerLeft,
            child: screen == null
                ? OutlinedButton(
                    key: const ValueKey('bff-detail-open-outbound'),
                    onPressed: () => widget.onOpenOutbound(target),
                    child: const Text('Voir les mappings sortants'),
                  )
                : FilledButton.tonal(
                    key: const ValueKey('bff-detail-open-screen'),
                    onPressed: () =>
                        widget.onOpenScreen(screen.screen.id, callIndex),
                    child: const Text('Ouvrir la fiche de l’écran'),
                  ),
          ),
        ],
      ),
    );
  }
}

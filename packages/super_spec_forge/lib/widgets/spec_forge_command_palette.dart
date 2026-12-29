/// Recherche globale `Ctrl+K` du nouveau menu
/// ([showSpecForgeCommandPalette], [SpecForgeCommand]).
library;

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../models/business_object_spec.dart';
import '../models/hybrid_search_models.dart';

/// Résultat proposé par la recherche globale.
@immutable
class SpecForgeCommand {
  /// Crée un résultat ; [keywords] complète le texte cherché sans l'afficher.
  const SpecForgeCommand({
    required this.id,
    required this.label,
    required this.kind,
    required this.icon,
    required this.onSelected,
    this.detail = '',
    this.keywords = '',
  });

  /// Identifiant stable, utilisé pour les clés de test.
  final String id;

  /// Libellé principal.
  final String label;

  /// Emplacement ou ancien nom affiché sous [label].
  final String detail;

  /// Nature du résultat (Page, Étape, Action…).
  final String kind;

  /// Icône du résultat.
  final IconData icon;

  /// Termes supplémentaires reconnus par la recherche.
  final String keywords;

  /// Action exécutée après la fermeture de la recherche.
  final VoidCallback onSelected;
}

/// Filtre [commands] sur tous les mots de [query], sans tenir compte des
/// accents ni de la casse ; les libellés commençant par la requête passent en
/// tête, sans autre changement d'ordre.
List<SpecForgeCommand> filterSpecForgeCommands(
  List<SpecForgeCommand> commands,
  String query,
) {
  final words = _fold(query).split(RegExp(r'\s+')).where((w) => w.isNotEmpty);
  if (words.isEmpty) return commands;
  final starts = <SpecForgeCommand>[];
  final inLabel = <SpecForgeCommand>[];
  final others = <SpecForgeCommand>[];
  for (final command in commands) {
    final label = _fold(command.label);
    final text = '$label ${_fold('${command.detail} ${command.keywords}')}';
    if (!words.every(text.contains)) continue;
    if (label.startsWith(words.first)) {
      starts.add(command);
    } else if (words.every(label.contains)) {
      inLabel.add(command);
    } else {
      others.add(command);
    }
  }
  return <SpecForgeCommand>[...starts, ...inLabel, ...others];
}

String _fold(String input) =>
    BusinessAttribute.foldLatinAccents(input).toLowerCase();

/// Ouvre la recherche globale, puis exécute le résultat choisi.
///
/// [searchContent] interroge l'index du workspace et [commandForHit] associe
/// chaque contenu trouvé à son ouverture (`null` pour l'ignorer).
Future<void> showSpecForgeCommandPalette(
  BuildContext context, {
  required List<SpecForgeCommand> commands,
  required Future<HybridSearchResponse> Function(String query) searchContent,
  required SpecForgeCommand? Function(HybridSearchHit hit) commandForHit,
}) async {
  final selected = await showDialog<SpecForgeCommand>(
    context: context,
    builder: (_) => _CommandPaletteDialog(
      commands: commands,
      searchContent: searchContent,
      commandForHit: commandForHit,
    ),
  );
  selected?.onSelected();
}

class _CommandPaletteDialog extends StatefulWidget {
  const _CommandPaletteDialog({
    required this.commands,
    required this.searchContent,
    required this.commandForHit,
  });

  final List<SpecForgeCommand> commands;
  final Future<HybridSearchResponse> Function(String query) searchContent;
  final SpecForgeCommand? Function(HybridSearchHit hit) commandForHit;

  @override
  State<_CommandPaletteDialog> createState() => _CommandPaletteDialogState();
}

class _CommandPaletteDialogState extends State<_CommandPaletteDialog> {
  static const int _maxCommands = 8;
  static const int _minContentQueryLength = 2;
  static const double _rowHeight = 56;

  final _scrollController = ScrollController();
  Timer? _debounce;
  int _generation = 0;
  int _highlighted = 0;
  bool _searching = false;
  bool _contentFailed = false;
  String _query = '';
  List<SpecForgeCommand> _content = const <SpecForgeCommand>[];

  List<SpecForgeCommand> get _results => <SpecForgeCommand>[
    ...filterSpecForgeCommands(widget.commands, _query).take(_maxCommands),
    ..._content,
  ];

  @override
  void dispose() {
    _debounce?.cancel();
    _scrollController.dispose();
    super.dispose();
  }

  void _onQueryChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    final generation = ++_generation;
    final searchesContent = query.length >= _minContentQueryLength;
    setState(() {
      _query = query;
      _highlighted = 0;
      _content = const <SpecForgeCommand>[];
      _contentFailed = false;
      _searching = searchesContent;
    });
    if (_scrollController.hasClients) _scrollController.jumpTo(0);
    if (!searchesContent) return;
    _debounce = Timer(const Duration(milliseconds: 250), () async {
      var content = const <SpecForgeCommand>[];
      var failed = false;
      try {
        final response = await widget.searchContent(query);
        content = response.hits
            .map(widget.commandForHit)
            .nonNulls
            .toList(growable: false);
      } catch (_) {
        // Les pages et actions restent utilisables sans l'index.
        failed = true;
      }
      if (!mounted || generation != _generation) return;
      setState(() {
        _content = content;
        _contentFailed = failed;
        _searching = false;
      });
    });
  }

  void _moveHighlight(int delta) {
    final count = _results.length;
    if (count == 0) return;
    setState(() => _highlighted = (_highlighted + delta) % count);
    if (!_scrollController.hasClients) return;
    final position = _scrollController.position;
    final top = _highlighted * _rowHeight;
    if (top < position.pixels) {
      _scrollController.jumpTo(top);
    } else if (top + _rowHeight >
        position.pixels + position.viewportDimension) {
      _scrollController.jumpTo(
        (top + _rowHeight - position.viewportDimension).clamp(
          0,
          position.maxScrollExtent,
        ),
      );
    }
  }

  void _select(SpecForgeCommand command) => Navigator.of(context).pop(command);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final results = _results;
    return Dialog(
      key: const ValueKey('spec-forge-command-palette'),
      alignment: const Alignment(0, -0.6),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 680, maxHeight: 560),
        child: CallbackShortcuts(
          bindings: <ShortcutActivator, VoidCallback>{
            const SingleActivator(LogicalKeyboardKey.arrowDown): () =>
                _moveHighlight(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () =>
                _moveHighlight(-1),
          },
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  key: const ValueKey('spec-forge-command-input'),
                  autofocus: true,
                  onChanged: _onQueryChanged,
                  onSubmitted: (_) {
                    if (results.isNotEmpty) _select(results[_highlighted]);
                  },
                  decoration: InputDecoration(
                    prefixIcon: const Icon(Icons.search_rounded),
                    hintText: 'Une page, une règle, une action, un ancien nom…',
                    border: const OutlineInputBorder(),
                    suffixIcon: _searching
                        ? const Padding(
                            padding: EdgeInsets.all(14),
                            child: SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : null,
                  ),
                ),
              ),
              if (results.isEmpty && !_searching)
                const Padding(
                  padding: EdgeInsets.fromLTRB(20, 4, 20, 24),
                  child: Text('Aucun résultat'),
                ),
              Flexible(
                child: ListView.builder(
                  controller: _scrollController,
                  shrinkWrap: true,
                  itemExtent: _rowHeight,
                  itemCount: results.length,
                  itemBuilder: (context, index) {
                    final command = results[index];
                    return ListTile(
                      key: ValueKey('command-${command.id}'),
                      dense: true,
                      selected: index == _highlighted,
                      selectedTileColor: colors.secondaryContainer,
                      selectedColor: colors.onSecondaryContainer,
                      leading: Icon(command.icon, size: 20),
                      title: Text(
                        command.label,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: command.detail.isEmpty
                          ? null
                          : Text(
                              command.detail,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                      trailing: Text(
                        command.kind,
                        style: theme.textTheme.labelSmall,
                      ),
                      onTap: () => _select(command),
                    );
                  },
                ),
              ),
              if (_contentFailed)
                Padding(
                  padding: const EdgeInsets.all(12),
                  child: Text(
                    'La recherche dans les contenus est indisponible.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.error,
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

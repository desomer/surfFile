/// Sélection locale partagée entre un catalogue et son chat IA.
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_ai_context_snapshot.dart';

/// Périmètre explicite d'un tour ou d'un atelier collaboratif.
@immutable
class SpecChatFocus {
  const SpecChatFocus._(this.items);

  /// Identifiants des éléments ciblés, associés à leur libellé.
  final Map<String, String> items;

  /// Lit la sélection courante dans le catalogue parent.
  static SpecChatFocus read(BuildContext context) =>
      context.getInheritedWidgetOfExactType<_FocusScope>()?.focus ??
      const SpecChatFocus._({});

  /// Écoute les modifications de la sélection du catalogue parent.
  static SpecChatFocus watch(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<_FocusScope>()?.focus ??
      const SpecChatFocus._({});

  /// Clé indépendante de l'ordre des clics.
  String scopeKey(String base) => selectionKey(base, items.keys);

  /// Construit la même clé pour les ateliers à sélection typée.
  static String selectionKey(String base, Iterable<String> ids) => ids.isEmpty
      ? base
      : '$base:focus:${(ids.toList()..sort()).map(Uri.encodeComponent).join(',')}';

  /// Identifie un élément dont l'identifiant n'est unique que dans son parent.
  static String nestedItemId(String parentId, String itemId) =>
      '${Uri.encodeComponent(parentId)}/${Uri.encodeComponent(itemId)}';

  /// Restreint la demande aux éléments ciblés, sans changer la portée par défaut.
  String request(String text, {bool requestsMoreQuestions = false}) {
    if (items.isEmpty) return text;
    final effectiveText = text.trim().isNotEmpty
        ? text
        : requestsMoreQuestions
        ? 'Pose des questions complémentaires sur le périmètre sélectionné.'
        : 'Analyse les pièces jointes pour le périmètre sélectionné.';
    return addToPrompt(effectiveText);
  }

  /// Préfixe un prompt déjà construit sans modifier le message affiché.
  String addToPrompt(String prompt) =>
      items.isEmpty ? prompt : '$_directive\n\n$prompt';

  /// Ajoute au prochain contexte le même périmètre que celui du chat.
  SpecAiContextInspection? inspection(SpecAiContextInspection? inspection) {
    if (inspection == null || items.isEmpty) return inspection;
    return SpecAiContextInspection(
      preview: inspection.preview.withPrompt(
        addToPrompt(inspection.preview.prompt),
      ),
      lastSent: inspection.lastSent,
    );
  }

  String get _directive => [
    'PÉRIMÈTRE ACTUEL DU FOCUS IA (prioritaire sur la fiche affichée) :',
    for (final entry in items.entries) '- ${entry.value} (id: ${entry.key})',
    'Limite le travail demandé à ces éléments. Les autres éléments du '
        'contexte et de l’historique ne servent que de référence.',
  ].join('\n');
}

/// Assemble le chat et une revue qui calcule elle-même ses cibles de focus.
typedef SpecChatFocusWorkspaceBuilder =
    Widget Function(Widget workspace, Map<String, String> focusItems);

/// Conserve les éléments ciblés pour le catalogue et le chat d'une même portée.
class SpecChatFocusScope extends StatefulWidget {
  /// [scopeId] change quand le projet, le domaine ou l'application change.
  const SpecChatFocusScope({
    required this.scopeId,
    required this.items,
    required this.child,
    super.key,
  });

  /// Identité métier du catalogue affiché.
  final Object scopeId;

  /// Éléments encore disponibles dans le catalogue, indépendamment de la recherche.
  final Map<String, String> items;

  /// Contient à la fois la liste et son chat.
  final Widget child;

  @override
  State<SpecChatFocusScope> createState() => _SpecChatFocusScopeState();
}

class _SpecChatFocusScopeState extends State<SpecChatFocusScope> {
  final Set<String> _selected = {};

  @override
  void didUpdateWidget(SpecChatFocusScope oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.scopeId != widget.scopeId) {
      _selected.clear();
    } else {
      _selected.retainAll(widget.items.keys);
    }
  }

  @override
  Widget build(BuildContext context) => _FocusScope(
    focus: SpecChatFocus._(
      Map.unmodifiable({
        for (final entry in widget.items.entries)
          if (_selected.contains(entry.key)) entry.key: entry.value,
      }),
    ),
    labels: Map.unmodifiable(widget.items),
    setSelected: (id, selected) => setState(() {
      if (selected) {
        _selected.add(id);
      } else {
        _selected.remove(id);
      }
    }),
    clear: () => setState(_selected.clear),
    child: widget.child,
  );
}

class _FocusScope extends InheritedWidget {
  const _FocusScope({
    required this.focus,
    required this.labels,
    required this.setSelected,
    required this.clear,
    required super.child,
  });

  final SpecChatFocus focus;
  final Map<String, String> labels;
  final void Function(String, bool) setSelected;
  final VoidCallback clear;

  @override
  bool updateShouldNotify(_FocusScope oldWidget) =>
      focus.items != oldWidget.focus.items || labels != oldWidget.labels;
}

/// Icône de ciblage indépendante du clic qui ouvre la fiche principale.
class SpecChatFocusToggle extends StatelessWidget {
  /// Bascule le focus de l'élément [itemId] de la liste courante.
  const SpecChatFocusToggle({required this.itemId, super.key});

  /// Identifiant de l'élément dans le catalogue.
  final String itemId;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_FocusScope>();
    final label = scope?.labels[itemId];
    if (scope == null || label == null) {
      return const SizedBox.shrink();
    }
    final selected = scope.focus.items.containsKey(itemId);
    if (scope.labels.length < 2 && !selected) {
      return const SizedBox.shrink();
    }
    return SpecChatFocusButton(
      key: ValueKey('spec-chat-focus-toggle-$itemId'),
      label: label,
      selected: selected,
      onToggle: () => scope.setSelected(itemId, !selected),
    );
  }
}

/// Bouton de ciblage commun aux listes et aux ateliers à portée typée.
class SpecChatFocusButton extends StatelessWidget {
  /// Affiche le viseur vide ou plein selon [selected].
  const SpecChatFocusButton({
    required this.label,
    required this.selected,
    required this.onToggle,
    this.iconSize = 18,
    this.compact = true,
    super.key,
  });

  final String label;
  final bool selected;
  final VoidCallback onToggle;
  final double iconSize;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return IconButton(
      tooltip: selected
          ? 'Retirer $label du focus IA'
          : 'Cibler $label dans le focus IA',
      isSelected: selected,
      iconSize: iconSize,
      visualDensity: compact ? VisualDensity.compact : null,
      padding: compact ? EdgeInsets.zero : null,
      constraints: compact
          ? const BoxConstraints(minWidth: 28, minHeight: 28)
          : null,
      color: selected ? colors.primary : colors.onSurfaceVariant,
      onPressed: onToggle,
      icon: const Icon(Icons.center_focus_weak_outlined),
      selectedIcon: const Icon(Icons.center_focus_strong_rounded),
    );
  }
}

/// Un élément affiché dans le bandeau de focus.
typedef SpecChatFocusBarItem = ({
  String id,
  String label,
  IconData icon,
  String? tooltip,
});

/// Bandeau de focus commun, avec retrait individuel ou global.
class SpecChatFocusBar extends StatelessWidget {
  const SpecChatFocusBar({
    required this.items,
    required this.keyPrefix,
    this.onRemove,
    this.onClear,
    super.key,
  });

  final List<SpecChatFocusBarItem> items;
  final String keyPrefix;
  final ValueChanged<String>? onRemove;
  final VoidCallback? onClear;

  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final remove = onRemove;
    return Container(
      key: ValueKey('$keyPrefix-focus-bar'),
      padding: const EdgeInsets.fromLTRB(12, 7, 8, 7),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.32),
        border: Border(
          top: BorderSide(color: colors.primary.withValues(alpha: 0.35)),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 4,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(
                    Icons.center_focus_strong_rounded,
                    size: 15,
                    color: colors.primary,
                  ),
                  Flexible(
                    child: Text(
                      'Focus IA (${items.length})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (onClear != null)
                TextButton(
                  key: ValueKey('$keyPrefix-focus-clear'),
                  style: TextButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    minimumSize: const Size(0, 24),
                  ),
                  onPressed: onClear,
                  child: const Text(
                    'Tout retirer',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
            ],
          ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 80),
            child: SingleChildScrollView(
              child: Wrap(
                spacing: 6,
                runSpacing: 4,
                children: [
                  for (final item in items)
                    InputChip(
                      key: ValueKey('$keyPrefix-focus-chip-${item.id}'),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: Icon(item.icon, size: 14, color: colors.primary),
                      tooltip: item.tooltip ?? item.label,
                      label: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 230),
                        child: Text(
                          item.label,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      deleteButtonTooltipMessage: 'Retirer du focus IA',
                      onDeleted: remove == null ? null : () => remove(item.id),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Bandeau des éléments actuellement partagés par les trois modes IA.
class SpecChatFocusSummary extends StatelessWidget {
  /// Affiche le focus du catalogue parent, s'il n'est pas vide.
  const SpecChatFocusSummary({required this.keyPrefix, super.key});

  final String keyPrefix;

  @override
  Widget build(BuildContext context) {
    final scope = context.dependOnInheritedWidgetOfExactType<_FocusScope>();
    if (scope == null || scope.focus.items.isEmpty) {
      return const SizedBox.shrink();
    }
    return SpecChatFocusBar(
      keyPrefix: keyPrefix,
      items: [
        for (final entry in scope.focus.items.entries)
          (
            id: entry.key,
            label: entry.value,
            icon: Icons.center_focus_strong_rounded,
            tooltip: null,
          ),
      ],
      onRemove: (id) => scope.setSelected(id, false),
      onClear: scope.clear,
    );
  }
}

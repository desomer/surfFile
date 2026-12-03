/// Poignée verticale de redimensionnement partagée entre panneaux (`SplitView`) ([SpecSplitHandle]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_prism_scope.dart';

/// Ligne de travail dont seul le dernier enfant reste visible sans Chat AI.
///
/// Les enfants précédents (chat ou rail replié, puis séparateur) sont masqués
/// sans perdre leur état ; le dernier enfant est le contenu principal flexible.
class SpecChatSplitRow extends StatelessWidget {
  /// Crée une ligne chat/contenu respectant la visibilité globale du prisme.
  const SpecChatSplitRow({
    required this.children,
    this.crossAxisAlignment = CrossAxisAlignment.center,
    super.key,
  }) : assert(children.length > 0);

  /// Chat, séparateur et contenu principal flexible, dans cet ordre.
  final List<Widget> children;

  /// Alignement vertical des panneaux.
  final CrossAxisAlignment crossAxisAlignment;

  @override
  Widget build(BuildContext context) {
    final showAiChat = SpecForgePrismScope.of(context).showAiChat;
    return Row(
      crossAxisAlignment: crossAxisAlignment,
      children: [
        for (final child in children.take(children.length - 1))
          Visibility(
            visible: showAiChat,
            maintainState: true,
            child: child,
          ),
        children.last,
      ],
    );
  }
}

/// Séparateur vertical interactif avec indicateur central et surbrillance au survol.
class SpecSplitHandle extends StatefulWidget {
  /// Largeur standard de la poignée en pixels logiques.
  static const double width = 8.0;

  /// Crée une poignée de redimensionnement horizontale.
  const SpecSplitHandle({
    required this.onHorizontalDragUpdate,
    this.onHorizontalDragDown,
    this.onHorizontalDragEnd,
    this.onDoubleTap,
    super.key,
  });

  /// Callback optionnel appelé dès l’appui initial avant déplacement.
  final GestureDragDownCallback? onHorizontalDragDown;

  /// Callback appelé lors du glisser horizontal de la poignée.
  final GestureDragUpdateCallback onHorizontalDragUpdate;

  /// Callback optionnel appelé à la fin du glisser horizontal.
  final GestureDragEndCallback? onHorizontalDragEnd;

  /// Callback optionnel sur double-clic (ex. réinitialisation de la proportion).
  final VoidCallback? onDoubleTap;

  @override
  State<SpecSplitHandle> createState() => _SpecSplitHandleState();
}

class _SpecSplitHandleState extends State<SpecSplitHandle> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return MouseRegion(
      cursor: SystemMouseCursors.resizeColumn,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onDoubleTap: widget.onDoubleTap,
        onHorizontalDragDown: widget.onHorizontalDragDown,
        onHorizontalDragUpdate: widget.onHorizontalDragUpdate,
        onHorizontalDragEnd: widget.onHorizontalDragEnd,
        child: Container(
          width: SpecSplitHandle.width,
          decoration: BoxDecoration(
            color: _hovered
                ? colors.primary.withValues(alpha: 0.14)
                : colors.surfaceContainerLow,
            border: Border.symmetric(
              vertical: BorderSide(
                color: _hovered
                    ? colors.primary.withValues(alpha: 0.5)
                    : colors.outlineVariant,
              ),
            ),
          ),
          child: Center(
            child: Container(
              width: 2,
              height: 28,
              decoration: BoxDecoration(
                color: _hovered ? colors.primary : colors.outlineVariant,
                borderRadius: BorderRadius.circular(1),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Séparation redimensionnable entre la liste et le détail des ateliers QA.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../services/spec_forge_controller.dart';
import '../spec_split_handle.dart';

/// Affiche les deux volets côte à côte et mémorise la largeur de la liste.
class QaMasterDetailSplit extends StatefulWidget {
  /// Crée la séparation pour un atelier QA en disposition horizontale.
  const QaMasterDetailSplit({
    required this.controller,
    required this.panelKey,
    required this.master,
    required this.detail,
    this.defaultMasterWidth = 270.0,
    super.key,
  });

  /// Contrôleur qui mémorise les largeurs des volets.
  final SpecForgeController controller;

  /// Clé de persistance propre à l'atelier.
  final String panelKey;

  /// Volet contenant la liste.
  final Widget master;

  /// Volet contenant le détail de la sélection.
  final Widget detail;

  /// Largeur de la liste avant personnalisation ou après un double-clic.
  final double defaultMasterWidth;

  @override
  State<QaMasterDetailSplit> createState() => _QaMasterDetailSplitState();
}

class _QaMasterDetailSplitState extends State<QaMasterDetailSplit> {
  static const _minMasterWidth = 180.0;
  static const _minDetailWidth = 360.0;

  final _rowKey = GlobalKey();
  double _dragOffset = SpecSplitHandle.width / 2;

  double? _leadingX(Offset position) {
    final box = _rowKey.currentContext?.findRenderObject();
    if (box is! RenderBox) return null;
    final x = box.globalToLocal(position).dx;
    return Directionality.of(context) == TextDirection.rtl
        ? box.size.width - x
        : x;
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxMasterWidth =
            constraints.maxWidth - SpecSplitHandle.width - _minDetailWidth;
        final masterWidth =
            (widget.controller.panelWidth(widget.panelKey) ??
                    widget.defaultMasterWidth)
                .clamp(_minMasterWidth, maxMasterWidth);
        return Row(
          key: _rowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(width: masterWidth, child: widget.master),
            SpecSplitHandle(
              key: const ValueKey('qa-master-split-handle'),
              onDoubleTap: () => setState(() {
                unawaited(widget.controller.clearPanelWidth(widget.panelKey));
              }),
              onHorizontalDragDown: (details) {
                final x = _leadingX(details.globalPosition);
                _dragOffset = x == null
                    ? SpecSplitHandle.width / 2
                    : (x - masterWidth).clamp(0.0, SpecSplitHandle.width);
              },
              onHorizontalDragUpdate: (details) {
                final x = _leadingX(details.globalPosition);
                if (x == null) return;
                final width = (x - _dragOffset).clamp(
                  _minMasterWidth,
                  maxMasterWidth,
                );
                if (width == masterWidth) return;
                setState(() {
                  widget.controller.setPanelWidth(widget.panelKey, width);
                });
              },
              onHorizontalDragEnd: (_) =>
                  unawaited(widget.controller.persistPanelWidths()),
            ),
            Expanded(child: widget.detail),
          ],
        );
      },
    );
  }
}

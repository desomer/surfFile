/// Export de la vue courante (filtrée) du Plan interactif du SI en diagramme
/// **Mermaid** (`flowchart LR`) et en image **PNG HD** (`@2x`)
/// ([PlanGraphExporter], [showPlanExportDialog]).
library;

import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/architecture_plan_graph.dart';

/// Exporteur pur du graphe projeté du Plan vers Mermaid et PNG.
abstract final class PlanGraphExporter {
  static String _mermaidId(String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
    return cleaned.isEmpty ? 'node_x' : 'n_$cleaned';
  }

  static String _escapeLabel(String raw) => raw
      .replaceAll('"', "'")
      .replaceAll('\n', ' ')
      .replaceAll('[', '(')
      .replaceAll(']', ')')
      .trim();

  /// Génère un diagramme Mermaid `flowchart LR` fidèle à la vue courante
  /// ([focusNode] jusqu'au palier [zoomDepth]).
  static String toMermaid(
    ArchitecturePlanGraph graph, {
    PlanNode? focusNode,
    PlanZoomDepth zoomDepth = PlanZoomDepth.l3Applications,
  }) {
    final root = focusNode ?? graph.root;
    final maxDepth = zoomDepth.depth;
    final buf = StringBuffer()..writeln('flowchart LR');

    final visibleIds = <String>{};
    final pivotIds = <String>[];
    final impactedIds = <String>[];

    void emitNode(PlanNode node, String indent) {
      final expand = node.children.isNotEmpty && node.depth < maxDepth;
      final mid = _mermaidId(node.id);
      final title = _escapeLabel(node.title);
      final tag = node.kind.shortLabel;

      if (expand) {
        visibleIds.add(node.id);
        buf.writeln('${indent}subgraph $mid ["$title ($tag)"]');
        for (final child in node.children) {
          emitNode(child, '$indent  ');
        }
        buf.writeln('${indent}end');
      } else {
        visibleIds.add(node.id);
        final sub = node.subtitle.trim().isNotEmpty
            ? '<br/><small>${_escapeLabel(node.subtitle)}</small>'
            : '';
        final shape = switch (node.kind) {
          PlanNodeKind.actor => '(["$title$sub"])',
          PlanNodeKind.serviceApi => '{{"$title$sub"}}',
          _ => '["$title$sub"]',
        };
        buf.writeln('$indent$mid$shape');
        if (node.hopDistance == 0) pivotIds.add(mid);
        if (node.isProjectImpacted) impactedIds.add(mid);
      }
    }

    for (final child in root.children) {
      emitNode(child, '  ');
    }

    // Arêtes résolues sur les nœuds visibles
    final emittedEdges = <String>{};
    for (final edge in graph.edges) {
      final src = graph.resolveVisibleEndpoint(
        edge.sourceNodeId,
        visibleIds,
        stopAtRootId: root.id,
      );
      final dst = graph.resolveVisibleEndpoint(
        edge.targetNodeId,
        visibleIds,
        stopAtRootId: root.id,
      );
      if (src == null || dst == null || src == dst) continue;
      if (graph.isDescendantOrSelf(src, dst) ||
          graph.isDescendantOrSelf(dst, src)) {
        continue;
      }
      final label = _escapeLabel(
        edge.label.isNotEmpty ? edge.label : edge.kind.label,
      );
      final dedupeKey = '$src|$dst|$label';
      if (!emittedEdges.add(dedupeKey)) continue;
      final arrow = edge.isSymmetric
          ? (edge.isAsync ? '<-.->' : '<-->')
          : (edge.isAsync ? '-.->' : '-->');
      final sId = _mermaidId(src);
      final dId = _mermaidId(dst);
      if (label.isNotEmpty) {
        buf.writeln('  $sId $arrow|"$label"| $dId');
      } else {
        buf.writeln('  $sId $arrow $dId');
      }
    }

    if (pivotIds.isNotEmpty) {
      buf
        ..writeln(
          '  classDef pivot fill:#4f46e5,stroke:#312e81,color:#ffffff,stroke-width:2px',
        )
        ..writeln('  class ${pivotIds.join(',')} pivot');
    }
    if (impactedIds.isNotEmpty) {
      buf
        ..writeln(
          '  classDef impacted stroke:#d97706,stroke-width:2.5px',
        )
        ..writeln('  class ${impactedIds.join(',')} impacted');
    }

    return buf.toString();
  }

  /// Capture le [GlobalKey] d'un `RepaintBoundary` en octets PNG HD.
  static Future<Uint8List?> captureBoundaryToPng(
    GlobalKey boundaryKey, {
    double pixelRatio = 2.0,
  }) async {
    final renderObj = boundaryKey.currentContext?.findRenderObject();
    if (renderObj is! RenderRepaintBoundary) return null;
    final image = await renderObj.toImage(pixelRatio: pixelRatio);
    try {
      final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
      return byteData?.buffer.asUint8List();
    } finally {
      image.dispose();
    }
  }
}

/// Ouvre le dialogue d'export de la vue courante (Mermaid + PNG HD).
Future<void> showPlanExportDialog({
  required BuildContext context,
  required ArchitecturePlanGraph graph,
  required PlanNode focusNode,
  required PlanZoomDepth zoomDepth,
  required GlobalKey? canvasBoundaryKey,
  String? defaultExportDirectory,
}) {
  final mermaid = PlanGraphExporter.toMermaid(
    graph,
    focusNode: focusNode,
    zoomDepth: zoomDepth,
  );
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => _PlanExportDialog(
      mermaid: mermaid,
      canvasBoundaryKey: canvasBoundaryKey,
      defaultExportDirectory: defaultExportDirectory,
    ),
  );
}

class _PlanExportDialog extends StatefulWidget {
  const _PlanExportDialog({
    required this.mermaid,
    required this.canvasBoundaryKey,
    this.defaultExportDirectory,
  });

  final String mermaid;
  final GlobalKey? canvasBoundaryKey;
  final String? defaultExportDirectory;

  @override
  State<_PlanExportDialog> createState() => _PlanExportDialogState();
}

class _PlanExportDialogState extends State<_PlanExportDialog> {
  late final TextEditingController _pathCtrl;
  bool _savingPng = false;
  String? _statusMessage;
  bool _copiedMermaid = false;

  @override
  void initState() {
    super.initState();
    final dir =
        widget.defaultExportDirectory ?? Directory.systemTemp.path;
    final stamp = DateTime.now()
        .toIso8601String()
        .replaceAll(':', '-')
        .split('.')
        .first;
    final sep = Platform.pathSeparator;
    _pathCtrl = TextEditingController(
      text: '$dir${dir.endsWith(sep) ? '' : sep}plan_si_$stamp.png',
    );
  }

  @override
  void dispose() {
    _pathCtrl.dispose();
    super.dispose();
  }

  Future<void> _copyMermaid() async {
    await Clipboard.setData(ClipboardData(text: widget.mermaid));
    if (!mounted) return;
    setState(() {
      _copiedMermaid = true;
      _statusMessage = 'Diagramme Mermaid copié dans le presse-papiers.';
    });
  }

  Future<void> _savePng() async {
    final boundaryKey = widget.canvasBoundaryKey;
    final path = _pathCtrl.text.trim();
    if (boundaryKey == null || path.isEmpty || _savingPng) return;

    setState(() {
      _savingPng = true;
      _statusMessage = null;
    });
    try {
      final bytes = await PlanGraphExporter.captureBoundaryToPng(boundaryKey);
      if (bytes == null) {
        if (mounted) {
          setState(() => _statusMessage = 'Impossible de capturer le canevas.');
        }
        return;
      }
      final file = File(path);
      await file.parent.create(recursive: true);
      await file.writeAsBytes(bytes, flush: true);
      if (mounted) {
        setState(
          () => _statusMessage =
              'Image PNG enregistrée (${(bytes.length / 1024).round()} Ko) : $path',
        );
      }
    } catch (e) {
      if (mounted) {
        setState(() => _statusMessage = 'Erreur d’export PNG : $e');
      }
    } finally {
      if (mounted) setState(() => _savingPng = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.ios_share_rounded, size: 20, color: colors.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('Exporter la vue courante')),
        ],
      ),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              // Section 1 : Mermaid
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Diagramme Mermaid (prêt pour ADR / Markdown / GitHub)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('plan-export-copy-mermaid-btn'),
                    onPressed: _copyMermaid,
                    icon: Icon(
                      _copiedMermaid ? Icons.check_rounded : Icons.copy_rounded,
                      size: 15,
                    ),
                    label: Text(_copiedMermaid ? 'Copié' : 'Copier Mermaid'),
                  ),
                ],
              ),
              Container(
                key: const ValueKey('plan-export-mermaid-preview'),
                constraints: const BoxConstraints(maxHeight: 220),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: SingleChildScrollView(
                  primary: false,
                  child: SelectableText(
                    widget.mermaid,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      fontSize: 11.5,
                    ),
                  ),
                ),
              ),

              const Divider(height: 8),

              // Section 2 : PNG HD
              Text(
                'Capture Image PNG HD (@2x)',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Row(
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('plan-export-png-path-field'),
                      controller: _pathCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Chemin de destination (.png)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.icon(
                    key: const ValueKey('plan-export-save-png-btn'),
                    onPressed:
                        _savingPng || widget.canvasBoundaryKey == null
                            ? null
                            : _savePng,
                    icon: _savingPng
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.image_outlined, size: 16),
                    label: const Text('Enregistrer PNG'),
                  ),
                ],
              ),

              if (_statusMessage != null)
                Text(
                  _statusMessage!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.primary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}

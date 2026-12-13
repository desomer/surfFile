/// Onglet d'édition source standard ([StatechartCodeTab]) supportant
/// bidirectionnellement **XState v5 JSON** et **W3C SCXML (XML)** avec
/// validation temps réel, copie presse-papiers et application directe au graphe.
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/state_machines/state_machine_models.dart';
import '../../../services/state_machines/scxml_codec.dart';

/// Format standard affiché dans l'onglet Code.
enum StatechartCodeFormat {
  /// Format canonique XState v5 JSON.
  xstateJson('XState v5 JSON'),

  /// Format standard W3C SCXML (XML 1.0).
  scxml('W3C SCXML (XML)');

  /// Construit un format source.
  const StatechartCodeFormat(this.label);

  /// Libellé affiché.
  final String label;
}

/// Onglet d'édition de code standard XState v5 JSON / W3C SCXML.
class StatechartCodeTab extends StatefulWidget {
  /// Crée l'onglet code standard.
  const StatechartCodeTab({
    required this.machine,
    required this.onApplyMachine,
    super.key,
  });

  /// Machine actuellement sélectionnée.
  final StateMachineConfig machine;

  /// Callback invoquée lorsqu'une modification valide du code est appliquée au graphe.
  final ValueChanged<StateMachineConfig> onApplyMachine;

  @override
  State<StatechartCodeTab> createState() => _StatechartCodeTabState();
}

class _StatechartCodeTabState extends State<StatechartCodeTab> {
  final TextEditingController _controller = TextEditingController();
  StatechartCodeFormat _format = StatechartCodeFormat.xstateJson;
  String? _error;
  String? _notice;

  @override
  void initState() {
    super.initState();
    _syncFromMachine();
  }

  @override
  void didUpdateWidget(StatechartCodeTab oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.machine != widget.machine) {
      _syncFromMachine();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _syncFromMachine() {
    _error = null;
    _notice = null;
    _controller.text = _format == StatechartCodeFormat.xstateJson
        ? const JsonEncoder.withIndent('  ').convert(widget.machine.toJson())
        : ScxmlCodec.encode(widget.machine);
  }

  void _switchFormat(StatechartCodeFormat next) {
    if (_format == next) return;
    setState(() {
      _format = next;
      _syncFromMachine();
    });
  }

  void _applyCode() {
    try {
      final StateMachineConfig parsed;
      if (_format == StatechartCodeFormat.xstateJson) {
        final raw = jsonDecode(_controller.text);
        parsed = StateMachineConfig.fromJson(raw, fallbackId: widget.machine.id);
      } else {
        parsed = ScxmlCodec.decode(
          _controller.text,
          fallbackId: widget.machine.id,
        );
      }
      setState(() {
        _error = null;
        _notice = 'Modèle ${_format.label} appliqué au graphe avec succès.';
      });
      widget.onApplyMachine(parsed);
    } on FormatException catch (e) {
      setState(() {
        _error = e.message;
        _notice = null;
      });
    } catch (e) {
      setState(() {
        _error = '$e';
        _notice = null;
      });
    }
  }

  Future<void> _copyToClipboard() async {
    await Clipboard.setData(ClipboardData(text: _controller.text));
    if (!mounted) return;
    setState(() => _notice = 'Copié dans le presse-papiers (${_format.label}).');
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              SegmentedButton<StatechartCodeFormat>(
                segments: const [
                  ButtonSegment(
                    value: StatechartCodeFormat.xstateJson,
                    label: Text('XState v5 JSON'),
                    icon: Icon(Icons.data_object, size: 16),
                  ),
                  ButtonSegment(
                    value: StatechartCodeFormat.scxml,
                    label: Text('W3C SCXML'),
                    icon: Icon(Icons.code, size: 16),
                  ),
                ],
                selected: <StatechartCodeFormat>{_format},
                onSelectionChanged: (set) => _switchFormat(set.first),
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  OutlinedButton.icon(
                    onPressed: _copyToClipboard,
                    icon: const Icon(Icons.copy_outlined, size: 16),
                    label: const Text('Copier'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () => setState(_syncFromMachine),
                    icon: const Icon(Icons.refresh, size: 16),
                    label: const Text('Recharger'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('statechart-code-apply'),
                    onPressed: _applyCode,
                    icon: const Icon(Icons.check, size: 16),
                    label: const Text('Appliquer au graphe'),
                  ),
                ],
              ),
            ],
          ),
          if (_error != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _error!,
                style: TextStyle(
                  color: scheme.error,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          if (_notice != null)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Text(
                _notice!,
                style: TextStyle(
                  color: Colors.green.shade700,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          const SizedBox(height: 10),
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerLowest,
                border: Border.all(color: scheme.outlineVariant),
                borderRadius: BorderRadius.circular(10),
              ),
              child: TextField(
                key: const ValueKey('statechart-code-editor-field'),
                controller: _controller,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(
                  fontFamily: 'JetBrains Mono',
                  fontSize: 12,
                  height: 1.45,
                ),
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  contentPadding: EdgeInsets.all(14),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

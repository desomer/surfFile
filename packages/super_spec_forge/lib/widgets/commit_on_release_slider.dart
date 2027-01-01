/// Curseur qui n'enregistre sa valeur qu'au relâchement ([CommitOnReleaseSlider]).
library;

import 'package:material_ui/material_ui.dart';

/// Curseur à valeurs entières dont le glissement reste local : un glissement
/// compte ainsi pour une seule modification, donc une seule annulation.
class CommitOnReleaseSlider extends StatefulWidget {
  /// Crée un curseur de [min] à [max] pour la valeur enregistrée [value].
  const CommitOnReleaseSlider({
    required this.value,
    required this.min,
    required this.max,
    required this.divisions,
    required this.onCommitted,
    required this.builder,
    this.labelOf,
    this.sliderKey,
    super.key,
  });

  /// Valeur enregistrée.
  final double value;

  /// Borne basse.
  final double min;

  /// Borne haute.
  final double max;

  /// Nombre de crans.
  final int divisions;

  /// Reçoit la valeur arrondie au relâchement si elle a changé ; `null`
  /// désactive le curseur.
  final ValueChanged<double>? onCommitted;

  /// Dispose [slider] avec la valeur affichée, qui suit le glissement.
  final Widget Function(BuildContext context, double value, Widget slider)
  builder;

  /// Clé du [Slider] transmis à [builder].
  final Key? sliderKey;

  /// Bulle affichée pendant le glissement.
  final String Function(double value)? labelOf;

  @override
  State<CommitOnReleaseSlider> createState() => _CommitOnReleaseSliderState();
}

class _CommitOnReleaseSliderState extends State<CommitOnReleaseSlider> {
  /// Valeur en cours de glissement, pas encore enregistrée.
  double? _draft;

  void _commit(double raw) {
    final next = raw.roundToDouble();
    if (next != widget.value) widget.onCommitted?.call(next);
    if (mounted) setState(() => _draft = null);
  }

  @override
  Widget build(BuildContext context) {
    final value = _draft ?? widget.value;
    final enabled = widget.onCommitted != null;
    return widget.builder(
      context,
      value,
      Slider(
        key: widget.sliderKey,
        value: value.clamp(widget.min, widget.max),
        min: widget.min,
        max: widget.max,
        divisions: widget.divisions,
        label: widget.labelOf?.call(value),
        onChanged: enabled
            ? (raw) => setState(() => _draft = raw.roundToDouble())
            : null,
        onChangeEnd: enabled ? _commit : null,
      ),
    );
  }
}

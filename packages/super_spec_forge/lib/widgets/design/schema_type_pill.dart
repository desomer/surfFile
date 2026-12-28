/// Pastille typographique colorée affichant un type DSL ou référencé dans les
/// arbres de schémas (`Points d'entrée entrants`, `Mapping sortant`, etc.)
/// ([SchemaTypePill]).
library;

import 'package:material_ui/material_ui.dart';

/// Pastille compacte indiquant le type d'un champ (primitif ou modèle référencé).
class SchemaTypePill extends StatelessWidget {
  /// Crée une pastille de type colorée.
  const SchemaTypePill({
    required this.label,
    required this.color,
    this.tooltip,
    super.key,
  });

  /// Libellé du type affiché (ex. `string`, `AfterSalesOfOrderResponseDto[]`).
  final String label;

  /// Couleur d'accentuation de la pastille.
  final Color color;

  /// Info-bulle facultative affichée au survol.
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final pill = DecoratedBox(
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.13),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'monospace',
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: color,
          ),
        ),
      ),
    );
    if (tooltip != null && tooltip!.isNotEmpty) {
      return Tooltip(message: tooltip!, child: pill);
    }
    return pill;
  }
}

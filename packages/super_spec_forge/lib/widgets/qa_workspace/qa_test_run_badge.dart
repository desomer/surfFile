/// Badge du dernier résultat d'un test ([QaTestRunBadge]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/qa/qa_test_run.dart';

/// Affiche l'issue du dernier lancement, sa date et le message d'échec.
class QaTestRunBadge extends StatelessWidget {
  /// Crée le badge ; [run] vaut `null` pour un test jamais lancé.
  const QaTestRunBadge({required this.run, super.key});

  /// Dernier résultat connu.
  final QaTestRun? run;

  /// Date locale courte (`29/12/2026 14:05`).
  static String formatDate(DateTime date) {
    final local = date.toLocal();
    String two(int n) => '$n'.padLeft(2, '0');
    return '${two(local.day)}/${two(local.month)}/${local.year} '
        '${two(local.hour)}:${two(local.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final (icon, color) = switch (run?.status) {
      QaTestStatus.passed => (
        Icons.check_circle_rounded,
        isDark ? Colors.green.shade300 : Colors.green.shade800,
      ),
      QaTestStatus.failed => (Icons.cancel_rounded, colors.error),
      QaTestStatus.skipped => (
        Icons.remove_circle_outline_rounded,
        colors.onSurfaceVariant,
      ),
      null => (Icons.radio_button_unchecked_rounded, colors.onSurfaceVariant),
    };
    final result = run;
    return Tooltip(
      message: result == null
          ? 'Aucun rapport de tests ne contient ce test'
          : [
              'Lancé le ${formatDate(result.ranAt)}',
              if (result.testName.isNotEmpty) result.testName,
              if (result.message.isNotEmpty) result.message,
            ].join('\n'),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(6),
          border: Border.all(color: color.withValues(alpha: 0.6)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          spacing: 4,
          children: [
            Icon(icon, size: 13, color: color),
            Text(
              result?.status.label ?? 'Jamais lancé',
              style: theme.textTheme.labelSmall?.copyWith(
                color: color,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

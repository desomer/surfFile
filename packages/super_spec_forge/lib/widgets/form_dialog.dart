/// Petit cadre commun des formulaires de saisie ([FormDialog]) : en-tête
/// compact, champs, puis ce qui manque et les boutons.
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_glass.dart';
import 'wizard_dialog_widgets.dart';

/// Fenêtre d'un formulaire court.
///
/// Les parcours à plusieurs choix utilisent plutôt une [WizardDialog].
class FormDialog extends StatelessWidget {
  /// Crée la fenêtre.
  const FormDialog({
    required this.title,
    required this.content,
    required this.actions,
    this.icon = Icons.edit_note_rounded,
    this.subtitle,
    this.required = const {},
    this.message,
    this.error,
    this.width = 560,
    this.scrollable = true,
    super.key,
  });

  /// Pictogramme de l'en-tête.
  final IconData icon;

  /// Ce que l'on saisit, le plus souvent un [Text].
  final Widget title;

  /// Précision facultative sous le titre.
  final String? subtitle;

  /// Champs du formulaire.
  final Widget content;

  /// Boutons, le principal en dernier.
  final List<Widget> actions;

  /// Champs à remplir, par libellé ; le pied de page cite ceux encore vides.
  final Map<String, TextEditingController> required;

  /// Message affiché quand aucun champ de [required] ne manque.
  final String? message;

  /// Erreur affichée à la place de [message].
  final String? error;

  /// Largeur maximale.
  final double width;

  /// Faux si [content] défile lui-même ou remplit la hauteur disponible.
  final bool scrollable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const padding = EdgeInsets.fromLTRB(24, 20, 24, 20);
    return Dialog(
      clipBehavior: Clip.antiAlias,
      backgroundColor: colors.surface,
      shape: SpecForgeGlass.dialogShape(colors),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(theme),
            Flexible(
              child: Theme(
                data: theme.copyWith(
                  inputDecorationTheme: theme.inputDecorationTheme.copyWith(
                    border: const OutlineInputBorder(),
                    // Libellé en haut des champs de plusieurs lignes.
                    alignLabelWithHint: true,
                  ),
                ),
                child: scrollable
                    ? SingleChildScrollView(padding: padding, child: content)
                    : Padding(padding: padding, child: content),
              ),
            ),
            ListenableBuilder(
              listenable: Listenable.merge(required.values),
              builder: (context, _) {
                final missing = [
                  for (final MapEntry(:key, :value) in required.entries)
                    if (value.text.trim().isEmpty) key,
                ];
                return WizardFooter(
                  message: missing.isEmpty
                      ? message ?? ''
                      : 'À remplir : ${missing.join(', ')}',
                  error: error,
                  actions: actions,
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme) {
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(24, 16, 24, 14),
        child: Row(
          children: [
            WizardIconBadge(
              icon: icon,
              background: colors.primaryContainer,
              foreground: colors.onPrimaryContainer,
              size: 36,
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  DefaultTextStyle.merge(
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                    child: title,
                  ),
                  if (subtitle case final subtitle?)
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

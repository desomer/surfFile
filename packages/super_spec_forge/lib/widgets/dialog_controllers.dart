/// Ouverture d'une fenêtre de saisie qui libère ses champs au bon moment
/// ([showDialogWithControllers]).
library;

import 'package:material_ui/material_ui.dart';

/// Ouvre une fenêtre et libère [controllers] quand elle a disparu de l'écran.
///
/// Le résultat de [showDialog] arrive dès le début de l'animation de
/// fermeture, alors que les champs sont encore affichés : libérer leurs
/// contrôleurs à ce moment provoque une erreur. L'appelant peut encore lire
/// leur texte après la fermeture, mais ne doit pas les libérer lui-même.
Future<T?> showDialogWithControllers<T>({
  required BuildContext context,
  required List<ChangeNotifier> controllers,
  required WidgetBuilder builder,
}) => showDialog<T>(
  context: context,
  builder: (context) => _ControllersOwner(
    controllers: controllers,
    child: Builder(builder: builder),
  ),
);

/// Libère [controllers] lorsqu'il quitte l'arbre, après son contenu.
class _ControllersOwner extends StatefulWidget {
  const _ControllersOwner({required this.controllers, required this.child});

  final List<ChangeNotifier> controllers;
  final Widget child;

  @override
  State<_ControllersOwner> createState() => _ControllersOwnerState();
}

class _ControllersOwnerState extends State<_ControllersOwner> {
  @override
  void dispose() {
    for (final controller in widget.controllers) {
      controller.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

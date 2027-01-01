/// Menu historique pour les tests qui parcourent encore les onglets Spec,
/// Design, Build, Test et Run : le nouveau menu est affiché par défaut.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

/// Crée un contrôleur sur le menu historique, libéré à la fin du test.
SpecForgeMenuModeController classicMenu() {
  final menu = SpecForgeMenuModeController(
    initialMode: SpecForgeMenuMode.classic,
    persist: false,
  );
  addTearDown(menu.dispose);
  return menu;
}

/// Navigation des tests par le menu principal, quelle que soit la largeur de
/// la fenêtre (le menu se réduit à des icônes sur les petites).
library;

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

export 'package:super_spec_forge/models/spec_forge_navigation_catalog.dart'
    show SpecForgeNavSection;

SpecForgeLifecycleMenu _menu(WidgetTester tester) =>
    tester.widget(find.byType(SpecForgeLifecycleMenu));

/// Ouvre la page [id] ; l'appelant attend ensuite l'affichage.
void openMenuPage(WidgetTester tester, String id) =>
    _menu(tester).onOpenPage(SpecForgeNavSection.locate(id)!.page);

/// Ouvre la page de la rubrique [section].
void openMenuSection(WidgetTester tester, SpecForgeNavSection section) =>
    _menu(tester).onOpenSection(section);

/// Fil d'Ariane affiché, éléments séparés par « › ».
String breadcrumbOf(WidgetTester tester) => tester
    .widget<SpecForgeBreadcrumb>(find.byType(SpecForgeBreadcrumb))
    .crumbs
    .map((crumb) => crumb.label)
    .join(' › ');

/// Réduit le menu à ses icônes, pour laisser aux ateliers toute leur largeur :
/// la police de test, très large, y fait sinon déborder certaines lignes.
Future<void> collapseMenu(WidgetTester tester) async {
  await tester.tap(find.byKey(const ValueKey('nav-collapse-btn')));
  await tester.pumpAndSettle();
}

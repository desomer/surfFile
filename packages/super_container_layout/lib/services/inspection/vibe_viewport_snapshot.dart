/// Modèles immuables d'instantané de visibilité viewport ([VibeVisibleTabState],
/// [VibeVisibleViewportSnapshot]) partagés sans dépendance aux outils IA natifs.
library;

import 'package:flutter/foundation.dart' show immutable;

/// État immuable d'un composant `SuperTab` visible en mode « Uniquement visible ».
@immutable
class VibeVisibleTabState {
  /// Construit le descripteur de l'onglet actif à conserver.
  VibeVisibleTabState({
    required this.tabComponentId,
    required this.activeIndex,
    required this.tabId,
    required this.label,
    required this.contentZone,
    List<String> inactiveZones = const <String>[],
  }) : inactiveZones = List<String>.unmodifiable(inactiveZones);

  /// Identifiant du composant `SuperTab`.
  final String tabComponentId;

  /// Indice 0-based de l'onglet actuellement affiché.
  final int activeIndex;

  /// Identifiant du slot d'onglet actif.
  final String tabId;

  /// Libellé lisible de l'onglet actif.
  final String label;

  /// Zone de contenu active (`content:<tabId>` ou `content`).
  final String contentZone;

  /// Zones de contenu des onglets inactifs (à préserver sans modification).
  final List<String> inactiveZones;
}

/// Instantané immuable de l'onglet actif, de la position de scroll et des composants
/// réellement visibles à l'écran pour le mode « Uniquement visible ».
@immutable
class VibeVisibleViewportSnapshot {
  /// Construit un instantané de visibilité viewport.
  VibeVisibleViewportSnapshot({
    required this.hasMeasuredViewport,
    Set<String> visibleComponentIds = const <String>{},
    Set<String> ancestorComponentIds = const <String>{},
    Set<String> protectedOffscreenComponentIds = const <String>{},
    List<String> orderedVisibleSlotSummaries = const <String>[],
    List<VibeVisibleTabState> activeTabs = const <VibeVisibleTabState>[],
    List<String> scrollPositionSummaries = const <String>[],
  }) : visibleComponentIds = Set<String>.unmodifiable(visibleComponentIds),
       ancestorComponentIds = Set<String>.unmodifiable(ancestorComponentIds),
       protectedOffscreenComponentIds = Set<String>.unmodifiable(
         protectedOffscreenComponentIds,
       ),
       orderedVisibleSlotSummaries = List<String>.unmodifiable(
         orderedVisibleSlotSummaries,
       ),
       activeTabs = List<VibeVisibleTabState>.unmodifiable(activeTabs),
       scrollPositionSummaries = List<String>.unmodifiable(
         scrollPositionSummaries,
       );

  /// Indique si au moins un `RenderBox` monté a pu être mesuré à l'écran.
  final bool hasMeasuredViewport;

  /// Identifiants des composants ayant une surface effectivement visible dans le viewport courant.
  final Set<String> visibleComponentIds;

  /// Conteneurs ancêtres menant aux composants visibles (ex. `root`, `mainLayout`, `SuperTab` actif).
  final Set<String> ancestorComponentIds;

  /// Composants existants de la page situés hors champ (onglet inactif ou hors scroll courant),
  /// à ne ni modifier ni supprimer.
  final Set<String> protectedOffscreenComponentIds;

  /// Résumés ordonnés (haut → bas, gauche → droite) des slots et zones visibles à l'écran.
  final List<String> orderedVisibleSlotSummaries;

  /// Onglets actuellement affichés dans les `SuperTab` visibles.
  final List<VibeVisibleTabState> activeTabs;

  /// Positions actuelles des zones défilables montées.
  final List<String> scrollPositionSummaries;

  /// Formate le contexte runtime injecté dans le prompt IA en mode « Uniquement visible ».
  String toPromptContext() {
    final buffer = StringBuffer()
      ..writeln(
        'CONTEXTE RUNTIME « UNIQUEMENT VISIBLE » (ONGLET & SCROLL COURANTS) :',
      );
    if (activeTabs.isNotEmpty) {
      buffer.writeln('• Onglet(s) actif(s) verrouillé(s) :');
      for (final tab in activeTabs) {
        final inactiveInfo = tab.inactiveZones.isEmpty
            ? ''
            : ' | zones inactives interdites : ${tab.inactiveZones.join(', ')}';
        buffer.writeln(
          '  - ${tab.tabComponentId} → onglet actif [${tab.activeIndex}] "${tab.label}" '
          '(zone active : "${tab.contentZone}"$inactiveInfo)',
        );
      }
    }
    if (scrollPositionSummaries.isNotEmpty) {
      buffer.writeln('• Position(s) de scroll courante(s) verrouillée(s) :');
      for (final s in scrollPositionSummaries) {
        buffer.writeln('  - $s');
      }
    }
    if (orderedVisibleSlotSummaries.isNotEmpty) {
      buffer.writeln(
        '• Éléments et zones actuellement visibles à l’écran (${orderedVisibleSlotSummaries.length}) : '
        '${orderedVisibleSlotSummaries.take(45).join(', ')}',
      );
    }
    if (protectedOffscreenComponentIds.isNotEmpty) {
      final sample = protectedOffscreenComponentIds.take(35).join(', ');
      final more = protectedOffscreenComponentIds.length > 35
          ? ' (+${protectedOffscreenComponentIds.length - 35} autres)'
          : '';
      buffer.writeln(
        '• Composants hors champ (onglets masqués ou hors scroll courant — NE PAS modifier ni retirer des placements) : '
        '$sample$more',
      );
    }
    return buffer.toString().trimRight();
  }
}

/// Tient à jour l'état « Existant » des éléments d'un projet
/// ([ExistingChangeTracker]) : modifié, un élément existant passe à
/// « À modifier » ; revenu à son contenu d'origine, il redevient « Existant ».
library;

import 'dart:convert';

import '../models/feature_object_sync_baseline.dart';
import '../models/implementation_state.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';

/// Compare deux versions d'un projet et en déduit les états de réalisation.
///
/// Le contenu d'origine est retenu ([SpecFeatureSpec.existingOriginals]) à la
/// première modification. Un état choisi par l'utilisateur ou par l'IA l'emporte
/// toujours : l'original devient alors le contenu du moment, ou il est vidé si
/// l'élément n'est plus suivi.
abstract final class ExistingChangeTracker {
  /// Contenu d'un élément dont l'état a été fixé à la main.
  static const _untracked = '';

  /// Retourne [after] avec ses états à jour, compte tenu de [before].
  ///
  /// Appliquée deux fois au même changement, elle donne le même résultat : une
  /// même version passe par l'écran puis par la sauvegarde.
  static SpecForgeProject track(
    SpecForgeProject? before,
    SpecForgeProject after,
  ) {
    if (before == null || before.id != after.id || identical(before, after)) {
      return after;
    }
    final changed = <String, SpecFeatureSpec>{};
    for (final feature in after.allFeatures) {
      final previous = before.featureById(feature.id);
      if (previous == null ||
          identical(previous, feature) ||
          feature.status.isClosed) {
        continue;
      }
      final next = _trackFeature(previous, feature);
      if (!identical(next, feature)) changed[feature.id] = next;
    }
    if (changed.isEmpty) return after;
    return after.copyWith(
      initiatives: [
        for (final initiative in after.initiatives)
          initiative.copyWith(
            features: [
              for (final feature in initiative.features)
                changed[feature.id] ?? feature,
            ],
          ),
      ],
      activeFeatureId: after.activeFeatureId,
      updatedAt: after.updatedAt,
    );
  }

  static SpecFeatureSpec _trackFeature(
    SpecFeatureSpec before,
    SpecFeatureSpec after,
  ) {
    final states = {...after.implementationStates};
    final prints = {...after.existingOriginals};
    final oldItems = _itemsOf(before);
    for (final MapEntry(key: id, value: item) in _itemsOf(after).entries) {
      final oldItem = oldItems[id];
      if (oldItem == null) continue;
      final oldState = before.implementationStateOf(id);
      final state = after.implementationStateOf(id);
      final oldPrint = before.existingOriginals[id];
      final print = after.existingOriginals[id];
      if (oldPrint == null &&
          print == null &&
          oldState != ImplementationState.existing) {
        continue;
      }

      final isSame = identical(oldItem, item) || oldItem == item;
      final content = isSame ? '' : contentOf(item);
      final isSameContent = isSame || content == contentOf(oldItem);
      String current() => content.isEmpty ? contentOf(item) : content;

      // Repris à nouveau du domaine : sa version fait foi.
      final baseline = after.objectSyncBaselines[id];
      if (baseline != null &&
          baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
          baseline != before.objectSyncBaselines[id] &&
          (oldState == ImplementationState.existing ||
              (oldPrint ?? _untracked).isNotEmpty)) {
        _evaluate(
          states,
          prints,
          id,
          contentOf(baseline.baseObject),
          current(),
        );
        continue;
      }

      if (print == null) {
        if (oldPrint == null) {
          // Première modification d'un élément existant.
          if (!isSameContent && state != ImplementationState.toCreate) {
            _evaluate(states, prints, id, contentOf(oldItem), current());
          }
        } else if (oldPrint.isNotEmpty && state == ImplementationState.existing) {
          // Version préparée avant que l'original ne soit retenu.
          _evaluate(states, prints, id, oldPrint, current());
        }
        continue;
      }
      if (oldPrint != null && print != oldPrint) {
        // Version préparée avant un choix d'état ; sinon, c'est une annulation,
        // qui porte déjà son propre état.
        if (isSameContent && state == oldState) prints[id] = oldPrint;
        continue;
      }
      if (oldPrint != null && state != oldState) {
        // État choisi explicitement.
        prints[id] = switch (state) {
          ImplementationState.existing => current(),
          ImplementationState.toModify when !isSameContent => print,
          _ => _untracked,
        };
        continue;
      }
      if (print.isNotEmpty && !isSameContent) {
        _evaluate(states, prints, id, print, current());
      }
    }
    if (_sameMap(states, after.implementationStates) &&
        _sameMap(prints, after.existingOriginals)) {
      return after;
    }
    return after.copyWith(
      implementationStates: states,
      existingOriginals: prints,
    );
  }

  static void _evaluate(
    Map<String, ImplementationState> states,
    Map<String, String> prints,
    String id,
    String reference,
    String current,
  ) {
    prints[id] = reference;
    states[id] = reference == current
        ? ImplementationState.existing
        : ImplementationState.toModify;
  }

  /// Éléments suivis. Les impacts SI n'en sont pas : ce sont des constats.
  static Map<String, Object> _itemsOf(SpecFeatureSpec feature) => {
    for (final r in feature.cahierDesCharges.functionalRequirements) r.id: r,
    for (final r in feature.cahierDesCharges.nonFunctionalRequirements) r.id: r,
    for (final r in feature.businessRules) r.id: r,
    for (final s in feature.uxSpec.screens) s.id: s,
    for (final o in feature.businessObjects) o.id: o,
  };

  /// Contenu comparable d'un élément, en JSON, sans ce qui ne demande aucune
  /// réalisation : identifiant, code et échanges IA.
  static String contentOf(Object item) {
    final json = (item as dynamic).toJson() as Map<String, Object?>;
    return jsonEncode({
      for (final entry in json.entries)
        if (!_ignored.contains(entry.key)) entry.key: entry.value,
    });
  }

  static const _ignored = {
    'id',
    'code',
    'detailChatMessages',
    'repositoryAlias',
  };

  static bool _sameMap<V>(Map<String, V> a, Map<String, V> b) =>
      a.length == b.length && a.entries.every((e) => b[e.key] == e.value);
}

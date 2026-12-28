/// Aperçu d'un import Reverse Spec avant enregistrement : validation, objets
/// ajoutés ou enrichis et couverture des attributs ([ReverseSpecImportPreview]),
/// partagé par l'écran d'import et les outils MCP.
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import 'reverse_consistency_analyzer.dart';
import 'reverse_evidence_verifier.dart';
import 'reverse_spec_bundle_validator.dart';
import 'reverse_spec_project_importer.dart';

/// Anomalies de [bundle] au format texte, à transmettre à l'IA pour correction.
String buildReverseSpecCorrectionReport(
  ReverseSpecBundle bundle, {
  ReverseSpecValidationReport? validation,
  ReverseEvidenceReport? evidence,
  List<ReverseInconsistency> inconsistencies = const <ReverseInconsistency>[],
}) {
  return [
    'Corrige l’audit Reverse Spec « ${bundle.sourceLocation} » sans rien inventer : le code source fait foi. Si le code ne prouve pas un constat, retire-le ou ouvre une `openQuestion`.',
    if (validation != null && validation.errors.isNotEmpty) ...[
      '\n## Erreurs bloquantes',
      for (final e in validation.errors) '- `${e.path}` : ${e.message}',
    ],
    if (evidence != null && evidence.issues.isNotEmpty) ...[
      '\n## Preuves à corriger (code : ${evidence.repositoryDirectory})',
      for (final i in evidence.issues)
        '- `${i.evidence.id}` ${i.evidence.compactRef} — ${i.problem.label} : ${i.message}'
            '${i.usedBy.isEmpty ? '' : ' Utilisée par : ${i.usedBy.join(', ')}.'}',
    ],
    if (inconsistencies.isNotEmpty) ...[
      '\n## Écarts avec l’audit Backend, à départager dans le code',
      for (final i in inconsistencies)
        '- ${i.subject} — ${i.kind.label} : ${i.message}',
    ],
    if (validation != null && validation.warnings.isNotEmpty) ...[
      '\n## Avertissements',
      for (final w in validation.warnings) '- `${w.path}` : ${w.message}',
    ],
  ].join('\n');
}

/// Changement apporté par l'import à un objet métier d'une feature.
@immutable
class ReverseSpecObjectChange {
  /// Construit un changement d'objet.
  ReverseSpecObjectChange({
    required this.isNew,
    required this.feature,
    required this.object,
    required this.technicalName,
    required Map<String, List<String>> details,
  }) : details = Map<String, List<String>>.unmodifiable({
         for (final entry in details.entries)
           entry.key: List<String>.unmodifiable(entry.value),
       });

  /// Vrai si l'objet n'existait pas dans la feature.
  final bool isNew;

  /// Nom de la feature.
  final String feature;

  /// Nom métier de l'objet.
  final String object;

  /// Nom technique de l'objet.
  final String technicalName;

  /// Éléments touchés par nature (`attributesAdded`, `relationsAdded`…).
  final Map<String, List<String>> details;

  static const Map<String, String> _labels = <String, String>{
    'attributesAdded': 'attribut(s) ajouté(s)',
    'attributesLinked': 'lié(s)',
    'attributesDetailed': 'détaillé(s)',
    'attributesRemoved': 'retiré(s)',
    'relationsAdded': 'relation(s) ajoutée(s)',
    'relationsRemoved': 'relation(s) retirée(s)',
    'statesChanged': 'état(s)',
    'transitionsAdded': 'transition(s)',
  };

  /// Résumé français (`3 attribut(s) ajouté(s) · 1 relation(s) ajoutée(s)`).
  String get summary => [
    for (final entry in _labels.entries)
      if (details[entry.key] case final items? when items.isNotEmpty)
        '${items.length} ${entry.value}',
  ].join(' · ');

  /// Sérialise le changement en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'change': isNew ? 'added' : 'enriched',
    'feature': feature,
    'object': object,
    'technicalName': technicalName,
    ...details,
  };
}

/// Résultat simulé d'un import ; rien n'est enregistré.
@immutable
class ReverseSpecImportPreview {
  /// Construit un aperçu immuable.
  ReverseSpecImportPreview({
    required this.projectId,
    required this.projectName,
    required this.stats,
    required List<ReverseSpecObjectChange> objectChanges,
  }) : objectChanges = List<ReverseSpecObjectChange>.unmodifiable(
         objectChanges,
       );

  /// Simule l'import de [bundle] dans [existingProject], ou dans un nouveau
  /// projet s'il est `null`.
  factory ReverseSpecImportPreview.simulate({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecImportOptions options,
    SpecForgeProject? existingProject,
  }) {
    final result = ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: options,
      existingProject: existingProject,
    );
    return ReverseSpecImportPreview(
      projectId: result.project.id,
      projectName: result.project.name,
      stats: result.stats,
      objectChanges: compareObjects(existingProject, result.project),
    );
  }

  /// Identifiant du projet obtenu.
  final String projectId;

  /// Nom du projet obtenu.
  final String projectName;

  /// Compteurs de l'import simulé.
  final ReverseSpecImportStats stats;

  /// Objets métier ajoutés ou enrichis, par feature.
  final List<ReverseSpecObjectChange> objectChanges;

  /// Objets métier ajoutés ou enrichis entre [before] et [after].
  static List<ReverseSpecObjectChange> compareObjects(
    SpecForgeProject? before,
    SpecForgeProject after,
  ) {
    final previous = {
      for (final f in before?.allFeatures ?? const <SpecFeatureSpec>[])
        f.id: {for (final o in f.businessObjects) o.id: o},
    };
    final changes = <ReverseSpecObjectChange>[];
    for (final feature in after.allFeatures) {
      final known =
          previous[feature.id] ?? const <String, BusinessObjectSpec>{};
      final names = {for (final o in feature.businessObjects) o.id: o.name};
      for (final object in feature.businessObjects) {
        final old = known[object.id];
        if (old == object) continue;
        final oldAttributes = {
          for (final a in old?.attributes ?? const <BusinessAttribute>[])
            a.name: a,
        };
        final oldRelationIds = {
          for (final r in old?.relations ?? const <BusinessRelation>[]) r.id,
        };
        changes.add(
          ReverseSpecObjectChange(
            isNew: old == null,
            feature: feature.name,
            object: object.name,
            technicalName: object.technicalName,
            details: <String, List<String>>{
              'attributesAdded': [
                for (final a in object.attributes)
                  if (!oldAttributes.containsKey(a.name)) a.name,
              ],
              'attributesLinked': [
                for (final a in object.attributes)
                  if (a.type == BusinessAttributeType.reference &&
                      oldAttributes[a.name]?.referenceObjectId !=
                          a.referenceObjectId)
                    '${a.name} → ${names[a.referenceObjectId] ?? a.referenceObjectId}',
              ],
              'attributesDetailed': [
                for (final a in object.attributes)
                  if (oldAttributes[a.name] case final previous?
                      when previous != a &&
                          previous.referenceObjectId == a.referenceObjectId)
                    previous.type == a.type
                        ? a.name
                        : '${a.name} : ${previous.type.name} → ${a.type.name}',
              ],
              'attributesRemoved': [
                for (final name in oldAttributes.keys)
                  if (!object.attributes.any((a) => a.name == name)) name,
              ],
              'relationsRemoved': [
                for (final r in old?.relations ?? const <BusinessRelation>[])
                  if (!object.relations.any((n) => n.id == r.id)) r.name,
              ],
              'relationsAdded': [
                for (final r in object.relations)
                  if (!oldRelationIds.contains(r.id))
                    '${r.name} → ${names[r.targetObjectId] ?? r.targetObjectId}',
              ],
              'statesChanged': [
                for (final s in object.lifecycleStates)
                  if (!(old?.lifecycleStates.contains(s) ?? false))
                    s.isTerminal ? '${s.name} (final)' : s.name,
              ],
              'transitionsAdded': [
                for (final t in object.lifecycleTransitions)
                  if (!(old?.lifecycleTransitions.any((o) => o.id == t.id) ??
                      false))
                    '${t.fromState} → ${t.toState}',
              ],
            },
          ),
        );
      }
    }
    return changes;
  }
}

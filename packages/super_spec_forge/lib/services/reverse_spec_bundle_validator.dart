/// Contrôle de cohérence d'un [ReverseSpecBundle] avant import : fichiers
/// manquants ou illisibles et références croisées non résolues
/// ([ReverseSpecBundleValidator]).
library;

import 'package:flutter/foundation.dart';

import '../models/reverse_spec_bundle.dart';

/// Anomalie localisée relevée dans un bundle Reverse Spec.
@immutable
class ReverseSpecValidationIssue {
  /// Construit une anomalie de validation.
  const ReverseSpecValidationIssue({required this.path, required this.message});

  /// Fichier et élément concernés (ex. `bounded-contexts/orders.json#rg-1`).
  final String path;

  /// Explication exploitable pour corriger le fichier.
  final String message;

  /// Sérialise l'anomalie en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'message': message,
  };
}

/// Rapport de validation d'un bundle Reverse Spec.
@immutable
class ReverseSpecValidationReport {
  /// Construit un rapport immuable.
  ReverseSpecValidationReport({
    required List<ReverseSpecValidationIssue> errors,
    required List<ReverseSpecValidationIssue> warnings,
  }) : errors = List<ReverseSpecValidationIssue>.unmodifiable(errors),
       warnings = List<ReverseSpecValidationIssue>.unmodifiable(warnings);

  /// Anomalies bloquantes (perte ou mauvais rattachement de données).
  final List<ReverseSpecValidationIssue> errors;

  /// Anomalies non bloquantes.
  final List<ReverseSpecValidationIssue> warnings;

  /// Vrai si au moins une anomalie est bloquante.
  bool get hasErrors => errors.isNotEmpty;
}

/// Vérifie qu'un [ReverseSpecBundle] peut être importé sans perte silencieuse.
abstract final class ReverseSpecBundleValidator {
  /// Valide [bundle] sur le périmètre [selectedBoundedContextIds].
  static ReverseSpecValidationReport validate(
    ReverseSpecBundle bundle, {
    required Set<String> selectedBoundedContextIds,
  }) {
    final errors = <ReverseSpecValidationIssue>[];
    final warnings = <ReverseSpecValidationIssue>[];
    void error(String path, String message) => errors.add(
      ReverseSpecValidationIssue(path: path, message: message),
    );
    void warn(String path, String message) => warnings.add(
      ReverseSpecValidationIssue(path: path, message: message),
    );

    // Le chargeur ne signale que des fichiers absents ou illisibles : leur
    // contenu serait perdu à l'import.
    for (final message in bundle.warnings.toSet()) {
      error('bundle', message);
    }

    final contexts = bundle.contextFilesByBcId.values;
    final domainIds = {
      for (final d in bundle.domains) d.id,
      for (final c in contexts)
        for (final d in c.domains) d.id,
    };
    final initiativeIds = {
      for (final i in bundle.initiatives) i.id,
      for (final c in contexts)
        for (final i in c.initiatives) i.id,
    };
    final systemIds = {
      for (final s in bundle.systems) s.id,
      for (final c in contexts)
        for (final s in c.systems) s.id,
    };
    final featureIds = {
      for (final c in contexts)
        for (final f in c.features) f.id,
    };
    final objectIds = {
      for (final c in contexts)
        for (final o in c.businessObjects) o.id,
    };
    final eventIds = {
      for (final c in contexts)
        for (final e in c.domainEvents) e.id,
    };
    final ruleIds = {
      for (final r in bundle.macroBusinessRules) r.id,
      for (final c in contexts)
        for (final r in c.businessRules) r.id,
    };
    final questionIds = {
      for (final q in bundle.openQuestions) q.id,
      for (final c in contexts)
        for (final q in c.openQuestions) q.id,
      for (final b in bundle.bddFilesByBcId.values)
        for (final q in b.openQuestions) q.id,
    };
    final stepIds = {for (final s in bundle.stepCatalogEntries) s.id};

    /// Contrôle que chaque identifiant de [ids] figure dans [known].
    void requireRefs(
      String path,
      String field,
      Iterable<String> ids,
      Set<String> known, {
      bool blocking = true,
    }) {
      final missing = {
        for (final id in ids)
          if (id.trim().isNotEmpty && !known.contains(id)) id,
      };
      if (missing.isEmpty) return;
      final message =
          '`$field` référence ${missing.map((m) => '« $m »').join(', ')}, introuvable dans le bundle.';
      blocking ? error(path, message) : warn(path, message);
    }

    final ruleOwnerByCode = <String, String>{};
    void checkRule(ReverseSpecBusinessRule rule, String file) {
      final path = '$file#${rule.id}';
      requireRefs(path, 'featureIds', rule.featureIds, featureIds);
      requireRefs(path, 'targetObjectIds', rule.targetObjectIds, objectIds);
      requireRefs(path, 'parentRuleId', [rule.parentRuleId], ruleIds);
      _checkEvidence(bundle, path, rule.evidenceIds, warn);
      final code = rule.code.trim().toLowerCase();
      if (code.isEmpty || code == 'rg') {
        warn(path, 'Règle sans `code` : un code RG sera attribué à l’import.');
        return;
      }
      final owner = ruleOwnerByCode.putIfAbsent(code, () => rule.id);
      if (owner != rule.id) {
        warn(
          path,
          'Le code ${rule.code} est déjà porté par « $owner » : la règle sera renumérotée à l’import.',
        );
      }
    }

    for (final rule in bundle.macroBusinessRules) {
      checkRule(rule, 'index.json');
    }

    for (final bc in bundle.boundedContexts) {
      if (!selectedBoundedContextIds.contains(bc.id)) continue;
      final bcPath = 'index.json#${bc.id}';
      if (bc.domainIds.where(domainIds.contains).isEmpty) {
        error(
          bcPath,
          '`domainIds` ne désigne aucun domaine déclaré : le contexte serait rattaché à un domaine arbitraire.',
        );
      } else {
        requireRefs(
          bcPath,
          'domainIds',
          bc.domainIds,
          domainIds,
          blocking: false,
        );
      }
      requireRefs(bcPath, 'systemIds', bc.systemIds, systemIds, blocking: false);

      final ctx = bundle.contextFilesByBcId[bc.id];
      if (ctx == null) {
        const message =
            'Aucun fichier détaillé `bounded-contexts/<slug>.json` chargé pour ce contexte.';
        bc.status == 'complete'
            ? error(bcPath, message)
            : warn(bcPath, message);
      } else {
        final file = ctx.sourcePath;
        if (ctx.features.isEmpty) {
          warn(file, 'Aucune feature : une feature générique sera créée.');
        }
        for (final feature in ctx.features) {
          final path = '$file#${feature.id}';
          requireRefs(path, 'initiativeId', [
            feature.initiativeId,
          ], initiativeIds);
          if (feature.initiativeId.isEmpty) {
            warn(path, 'Feature sans `initiativeId`.');
          }
          _checkEvidence(bundle, path, feature.evidenceIds, warn);
        }
        for (final rule in ctx.businessRules) {
          checkRule(rule, file);
        }
        for (final object in ctx.businessObjects) {
          requireRefs(
            '$file#${object.id}',
            'relations[].targetObjectId',
            object.relations.map((r) => r.targetObjectId),
            objectIds,
            blocking: false,
          );
        }
        for (final event in ctx.domainEvents) {
          final path = '$file#${event.id}';
          requireRefs(path, 'featureIds', event.featureIds, featureIds);
          requireRefs(
            path,
            'businessObjectIds',
            event.businessObjectIds,
            objectIds,
          );
        }
        for (final flow in ctx.eventStormFlows) {
          final flowPath = '$file#${flow.id}';
          requireRefs(flowPath, 'featureIds', flow.featureIds, featureIds);
          for (final step in flow.steps) {
            final path = '$flowPath/step-${step.step}';
            requireRefs(path, 'aggregateObjectId', [
              step.aggregateObjectId,
            ], objectIds);
            requireRefs(
              path,
              'emittedEventIds',
              step.emittedEventIds,
              eventIds,
            );
            requireRefs(
              path,
              'triggeredByEventIds',
              step.triggeredByEventIds,
              eventIds,
            );
            requireRefs(path, 'businessRuleIds', step.businessRuleIds, ruleIds);
            requireRefs(
              path,
              'openQuestionIds',
              step.openQuestionIds,
              questionIds,
            );
            requireRefs(
              path,
              'externalSystemId',
              [step.externalSystemId],
              systemIds,
              blocking: false,
            );
          }
        }
      }

      final bdd = bundle.bddFilesByBcId[bc.id];
      if (bdd == null) continue;
      for (final capability in bdd.capabilities) {
        for (final requirement in capability.requirements) {
          final path = '${bdd.sourcePath}#${requirement.id}';
          requireRefs(path, 'featureIds', requirement.featureIds, featureIds);
          requireRefs(
            path,
            'businessRuleIds',
            requirement.businessRuleIds,
            ruleIds,
          );
          requireRefs(
            path,
            'businessObjectIds',
            requirement.businessObjectIds,
            objectIds,
          );
          for (final scenario in requirement.scenarios) {
            final scenarioPath = '$path/${scenario.id}';
            requireRefs(
              scenarioPath,
              'businessRuleIds',
              scenario.businessRuleIds,
              ruleIds,
            );
            requireRefs(
              scenarioPath,
              'stepCatalogId',
              scenario.steps.map((s) => s.stepCatalogId),
              stepIds,
              blocking: false,
            );
          }
        }
      }
    }

    return ReverseSpecValidationReport(errors: errors, warnings: warnings);
  }

  static void _checkEvidence(
    ReverseSpecBundle bundle,
    String path,
    List<String> evidenceIds,
    void Function(String path, String message) warn,
  ) {
    final missing = [
      for (final id in evidenceIds)
        if (!bundle.evidenceById.containsKey(id)) id,
    ];
    if (missing.isNotEmpty) {
      warn(path, 'Preuve(s) introuvable(s) : ${missing.join(', ')}.');
    }
  }
}

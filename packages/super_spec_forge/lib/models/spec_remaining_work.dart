/// Reste à faire sur les spécifications d'un projet : décisions à prendre
/// ([SpecPendingDecisions]), éléments à compléter et remarques
/// ([SpecRemainingWork]).
library;

import 'package:flutter/foundation.dart';

import 'business_object_spec.dart';
import 'example_mapping_spec.dart';
import 'impact_analysis_spec.dart';
import 'project_audit_spec.dart';
import 'spec_coherence_issue.dart';
import 'spec_forge_project.dart';
import 'spec_forge_stage.dart';
import 'spec_initiative.dart';
import 'spec_screens_scope.dart';

/// Décision attendue sur une ou plusieurs features. Une même question posée
/// dans plusieurs features n'apparaît qu'une fois.
@immutable
sealed class SpecPendingDecision {
  const SpecPendingDecision({
    required this.key,
    required this.title,
    required this.detail,
    required this.featureIds,
  });

  /// Identifiant stable, commun à toutes les occurrences regroupées.
  final String key;

  /// Question posée ou élément touché.
  final String title;

  /// Contexte utile pour décider.
  final String detail;

  /// Features concernées, dans l'ordre du portefeuille.
  final List<String> featureIds;
}

/// Question ouverte d'un Example Mapping.
final class SpecPendingQuestion extends SpecPendingDecision {
  /// Crée une question ouverte.
  const SpecPendingQuestion({
    required super.key,
    required super.title,
    required super.detail,
    required super.featureIds,
  });
}

/// Impact fort sur le SI, en attente d'arbitrage.
final class SpecPendingImpact extends SpecPendingDecision {
  /// Crée un impact à arbitrer.
  const SpecPendingImpact({
    required super.key,
    required super.title,
    required super.detail,
    required super.featureIds,
  });
}

/// Décisions en attente sur les features non archivées d'un projet.
@immutable
class SpecPendingDecisions {
  const SpecPendingDecisions._(this.all);

  /// Lit les décisions en attente de [project], celles qui touchent le plus de
  /// features en premier.
  factory SpecPendingDecisions.of(SpecForgeProject project) {
    final questions = <String, (String, String, List<String>)>{};
    final impacts = <String, (String, String, List<String>)>{};
    void add(
      Map<String, (String, String, List<String>)> target,
      String key,
      String title,
      String detail,
      String featureId,
    ) {
      final features = target
          .putIfAbsent(key, () => (title, detail, <String>[]))
          .$3;
      if (!features.contains(featureId)) features.add(featureId);
    }

    for (final feature in activeFeaturesOf(project)) {
      // Une étape désactivée sur la feature n'attend plus de décision.
      final stories = feature.isStageEnabled(SpecForgeStage.exampleMapping)
          ? feature.exampleMappings
          : const <ExampleMapStory>[];
      for (final story in stories) {
        for (final question in story.questions) {
          if (question.resolved) continue;
          add(
            questions,
            questionKey(question.question),
            question.question.trim(),
            question.impact.trim(),
            feature.id,
          );
        }
      }
      final impactFindings =
          feature.isStageEnabled(SpecForgeStage.impactAnalysis)
          ? feature.impactAnalysis.findings
          : const <ImpactFindingSpec>[];
      for (final finding in impactFindings) {
        if (!isPendingImpact(finding)) continue;
        add(
          impacts,
          impactKey(finding),
          '${finding.targetKind.label} · ${finding.targetName}',
          <String>[
            finding.actionType.label,
            finding.proposedChanges.trim(),
            finding.rationale.trim(),
          ].where((part) => part.isNotEmpty).join(' — '),
          feature.id,
        );
      }
    }

    final all = <SpecPendingDecision>[
      for (final MapEntry(:key, value: (title, detail, features))
          in questions.entries)
        SpecPendingQuestion(
          key: key,
          title: title,
          detail: detail,
          featureIds: List<String>.unmodifiable(features),
        ),
      for (final MapEntry(:key, value: (title, detail, features))
          in impacts.entries)
        SpecPendingImpact(
          key: key,
          title: title,
          detail: detail,
          featureIds: List<String>.unmodifiable(features),
        ),
    ];
    // Tri stable : à portée égale, l'ordre du portefeuille est conservé.
    final ordered = all.indexed.toList()
      ..sort((a, b) {
        final byReach = b.$2.featureIds.length.compareTo(
          a.$2.featureIds.length,
        );
        return byReach != 0 ? byReach : a.$1.compareTo(b.$1);
      });
    return SpecPendingDecisions._(
      List<SpecPendingDecision>.unmodifiable([
        for (final (_, decision) in ordered) decision,
      ]),
    );
  }

  /// Aucune décision en attente.
  static const SpecPendingDecisions none = SpecPendingDecisions._(
    <SpecPendingDecision>[],
  );

  /// Toutes les décisions, les plus partagées en premier.
  final List<SpecPendingDecision> all;

  /// Décisions concernant la feature [featureId].
  List<SpecPendingDecision> forFeature(String featureId) => all
      .where((decision) => decision.featureIds.contains(featureId))
      .toList(growable: false);

  /// Features ni archivées, ni rattachées à une initiative archivée.
  static List<SpecFeatureSpec> activeFeaturesOf(SpecForgeProject project) =>
      <SpecFeatureSpec>[
        for (final initiative in project.initiatives)
          if (initiative.status != SpecPortfolioStatus.archived)
            for (final feature in initiative.features)
              if (feature.status != SpecPortfolioStatus.archived) feature,
      ];

  /// Clé de regroupement d'une question, sans tenir compte de la casse, des
  /// accents, des espaces ni de la ponctuation.
  static String questionKey(String question) => 'q:${_fold(question)}';

  /// Clé de regroupement d'un impact : même cible, même action, même texte.
  static String impactKey(ImpactFindingSpec finding) => <String>[
    'i',
    finding.targetKind.name,
    finding.targetId.isEmpty ? _fold(finding.targetName) : finding.targetId,
    finding.actionType.name,
    _fold('${finding.proposedChanges} ${finding.rationale}'),
  ].join(':');

  /// Vrai pour un impact fort encore à arbitrer.
  static bool isPendingImpact(ImpactFindingSpec finding) =>
      finding.awaitsDecision;

  static String _fold(String text) =>
      BusinessAttribute.foldLatinAccents(text)
          .toLowerCase()
          .replaceAll(RegExp(r'[^a-z0-9]+'), ' ')
          .trim();
}

/// Constats de même nature, regroupés pour être traités ensemble.
@immutable
class SpecWorkGroup {
  /// Crée un groupe non vide de constats.
  const SpecWorkGroup({required this.label, required this.findings});

  /// Nature commune des constats.
  final String label;

  /// Constats regroupés.
  final List<ProjectAuditFinding> findings;

  /// Restreint le groupe à [featureId], ou `null` s'il n'en reste rien.
  SpecWorkGroup? forFeature(String featureId) {
    final kept = findings
        .where((finding) => finding.featureId == featureId)
        .toList(growable: false);
    return kept.isEmpty ? null : SpecWorkGroup(label: label, findings: kept);
  }
}

/// Reste à faire d'un projet, déduit de ses décisions et de son audit.
@immutable
class SpecRemainingWork {
  const SpecRemainingWork._({
    required this.decisions,
    required this.toComplete,
    required this.remarks,
    required this.undecidedScreenFindings,
    required this.excludedScreenFindings,
  });

  /// Trie [findings], les constats de l'audit de [project].
  ///
  /// Les constats sur les écrans ne comptent dans [toComplete] que pour les
  /// features qui en ont (voir [SpecForgeProject.screensScopeOf]).
  factory SpecRemainingWork.from(
    SpecForgeProject project,
    Iterable<ProjectAuditFinding> findings, {
    SpecPendingDecisions? decisions,
  }) {
    SpecScreensScope scopeOf(ProjectAuditFinding finding) {
      final feature = project.featureById(finding.featureId);
      return feature == null
          ? project.projectAudit.screensScope
          : project.screensScopeOf(feature);
    }

    final complete = <ProjectAuditFinding>[];
    final remarks = <ProjectAuditFinding>[];
    final undecidedScreens = <ProjectAuditFinding>[];
    final excludedScreens = <ProjectAuditFinding>[];
    for (final finding in findings) {
      if (finding.acknowledged || _decisionCodes.contains(finding.code)) {
        continue;
      }
      if (finding.category == ProjectAuditCategory.ux) {
        switch (scopeOf(finding)) {
          case SpecScreensScope.undecided:
            undecidedScreens.add(finding);
            continue;
          case SpecScreensScope.outOfScope:
            excludedScreens.add(finding);
            continue;
          case SpecScreensScope.inScope:
            break;
        }
      }
      (finding.severity == CoherenceSeverity.info ? remarks : complete).add(
        finding,
      );
    }
    return SpecRemainingWork._(
      decisions: decisions ?? SpecPendingDecisions.of(project),
      toComplete: _group(complete),
      remarks: _group(remarks),
      undecidedScreenFindings: List<ProjectAuditFinding>.unmodifiable(
        undecidedScreens,
      ),
      excludedScreenFindings: List<ProjectAuditFinding>.unmodifiable(
        excludedScreens,
      ),
    );
  }

  /// Contrôles déjà présentés comme décisions : questions ouvertes d'Example
  /// Mapping et impacts forts en attente.
  static const Set<String> _decisionCodes = <String>{
    'COH-EM-001',
    'COH-IMP-001',
  };

  /// Décisions en attente.
  final SpecPendingDecisions decisions;

  /// Constats à traiter, erreurs en premier puis groupes les plus fournis.
  final List<SpecWorkGroup> toComplete;

  /// Remarques sans urgence.
  final List<SpecWorkGroup> remarks;

  /// Constats sur des écrans dont la présence reste à préciser.
  final List<ProjectAuditFinding> undecidedScreenFindings;

  /// Constats écartés, leur feature n'ayant pas d'écran.
  final List<ProjectAuditFinding> excludedScreenFindings;

  /// Nombre total de constats de [groups].
  static int countOf(Iterable<SpecWorkGroup> groups) =>
      groups.fold(0, (total, group) => total + group.findings.length);

  static List<SpecWorkGroup> _group(List<ProjectAuditFinding> findings) {
    final groups = <String, List<ProjectAuditFinding>>{};
    for (final finding in findings) {
      groups
          .putIfAbsent(natureOf(finding.title), () => <ProjectAuditFinding>[])
          .add(finding);
    }
    int errors(SpecWorkGroup group) => group.findings
        .where((finding) => finding.severity == CoherenceSeverity.error)
        .length;
    return <SpecWorkGroup>[
      for (final MapEntry(:key, :value) in groups.entries)
        SpecWorkGroup(
          label: key,
          findings: List<ProjectAuditFinding>.unmodifiable(value),
        ),
    ]..sort((a, b) {
      final byErrors = errors(b).compareTo(errors(a));
      return byErrors != 0
          ? byErrors
          : b.findings.length.compareTo(a.findings.length);
    });
  }

  /// Retire d'un titre de constat ce qui désigne un élément précis :
  /// « Règle active non testée : RG-1 » devient « Règle active non testée ».
  static String natureOf(String title) {
    var nature = title
        .trim()
        .replaceFirst(RegExp(r'^\[[^\]]*\]\s*'), '')
        .replaceFirst(RegExp(r'^\d+\s+'), '');
    for (final separator in const [' : ', ' « ', ' sur ', ' dans ']) {
      final index = nature.indexOf(separator);
      if (index > 0) nature = nature.substring(0, index);
    }
    nature = nature.trim().replaceFirst(RegExp(r'\s+(sur|dans)$'), '');
    if (nature.isEmpty) return title.trim();
    // Un code seul ne dit rien : on précise ce que c'est.
    if (RegExp(r'^[A-Z0-9]+(-[A-Z0-9]+)+$').hasMatch(nature)) {
      return 'Contrôle $nature';
    }
    return nature[0].toUpperCase() + nature.substring(1);
  }
}

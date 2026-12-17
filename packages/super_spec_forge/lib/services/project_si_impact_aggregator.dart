/// Service immuable de consolidation des **Impacts sur le SI** identifiés dans
/// toutes les Features (`FEAT`) d'un [SpecForgeProject]
/// ([ProjectSiImpactAggregator], [ProjectSiImpactReport],
/// [FeatureImpactFindingEntry], [SiImpactedAssetSummary],
/// [FeatureSimilarityEntry], [FeatureImpactRiskEntry]).
library;

import 'package:flutter/foundation.dart';

import '../models/impact_analysis_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';

/// Constat d'impact unitaire rattaché à sa Feature (`FEAT`) et son Initiative source.
@immutable
class FeatureImpactFindingEntry {
  /// Crée une entrée immuable d'impact SI issu d'une FEAT.
  const FeatureImpactFindingEntry({
    required this.initiative,
    required this.feature,
    required this.finding,
    required this.assetKey,
  });

  /// Initiative parente de la FEAT.
  final SpecInitiative initiative;

  /// Feature (`FEAT`) dans laquelle cet impact a été identifié.
  final SpecFeatureSpec feature;

  /// Constat d'impact issu de l'étape 5 (`Recherche d'impact`) de [feature].
  final ImpactFindingSpec finding;

  /// Clé canonique de regroupement identifiant l'actif SI ciblé.
  final String assetKey;
}

/// Similitude d'architecture rattachée à sa Feature (`FEAT`) source.
@immutable
class FeatureSimilarityEntry {
  /// Crée une entrée immuable de similitude d'architecture issue d'une FEAT.
  const FeatureSimilarityEntry({
    required this.initiative,
    required this.feature,
    required this.similarity,
  });

  /// Initiative parente de la FEAT.
  final SpecInitiative initiative;

  /// Feature (`FEAT`) source.
  final SpecFeatureSpec feature;

  /// Similitude d'architecture identifiée dans [feature].
  final ArchitectureSimilaritySpec similarity;
}

/// Risque ou point de vigilance d'architecture rattaché à sa Feature (`FEAT`) source.
@immutable
class FeatureImpactRiskEntry {
  /// Crée une entrée immuable de risque d'architecture issu d'une FEAT.
  const FeatureImpactRiskEntry({
    required this.initiative,
    required this.feature,
    required this.risk,
  });

  /// Initiative parente de la FEAT.
  final SpecInitiative initiative;

  /// Feature (`FEAT`) source.
  final SpecFeatureSpec feature;

  /// Libellé du risque ou point de vigilance.
  final String risk;
}

/// Synthèse consolidée par actif SI (domaine applicatif, applicatif, capacité
/// ou objet métier) regroupant l'ensemble des constats issus des FEAT du projet.
@immutable
class SiImpactedAssetSummary {
  /// Crée une synthèse immuable pour un actif SI impacté.
  SiImpactedAssetSummary({
    required this.assetKey,
    required this.targetKind,
    required this.targetId,
    required this.targetCode,
    required this.targetName,
    required this.targetDomainId,
    required this.targetDomainName,
    required this.sourceScope,
    required List<FeatureImpactFindingEntry> entries,
  }) : entries = List<FeatureImpactFindingEntry>.unmodifiable(entries);

  /// Clé canonique unique de cet actif SI dans le rapport.
  final String assetKey;

  /// Catégorie d'actif SI (`domain`, `service`, `capability`, `businessObject`).
  final ImpactTargetKind targetKind;

  /// Identifiant technique éventuel dans le catalogue Design / workspace.
  final String targetId;

  /// Code technique éventuel de l'actif SI.
  final String targetCode;

  /// Nom affiché de l'actif SI.
  final String targetName;

  /// Identifiant du domaine applicatif parent éventuel.
  final String targetDomainId;

  /// Nom du domaine applicatif parent ou de la feature source.
  final String targetDomainName;

  /// Origine de l'actif (`design`, `feature`, `workspace`).
  final String sourceScope;

  /// Ensemble des constats d'impact pointant sur cet actif SI, toutes FEAT confondues.
  final List<FeatureImpactFindingEntry> entries;

  /// Constats non écartés (`proposed` ou `accepted`).
  List<FeatureImpactFindingEntry> get activeEntries => <FeatureImpactFindingEntry>[
    for (final entry in entries)
      if (entry.finding.status != ImpactDecisionStatus.rejected) entry,
  ];

  /// Vrai si au moins un constat sur cet actif n'est pas écarté.
  bool get hasActiveImpact => activeEntries.isNotEmpty;

  /// Nombre de constats validés.
  int get acceptedCount => entries
      .where((e) => e.finding.status == ImpactDecisionStatus.accepted)
      .length;

  /// Nombre de constats proposés (en attente de validation).
  int get proposedCount => entries
      .where((e) => e.finding.status == ImpactDecisionStatus.proposed)
      .length;

  /// Nombre de constats écartés.
  int get rejectedCount => entries
      .where((e) => e.finding.status == ImpactDecisionStatus.rejected)
      .length;

  /// Nombre distinct de FEAT impactant cet actif (sur les constats actifs, ou
  /// sur tous les constats si tous sont écartés).
  int get distinctFeatureCount {
    final source = activeEntries.isNotEmpty ? activeEntries : entries;
    return <String>{for (final e in source) e.feature.id}.length;
  }

  /// Niveau d'impact le plus élevé retenu pour cet actif.
  ImpactLevel get maxImpactLevel {
    final source = activeEntries.isNotEmpty ? activeEntries : entries;
    var best = ImpactLevel.low;
    for (final entry in source) {
      if (_impactLevelWeight(entry.finding.impactLevel) >
          _impactLevelWeight(best)) {
        best = entry.finding.impactLevel;
      }
    }
    return best;
  }

  /// Types d'actions recommandées distincts sur cet actif.
  Set<ImpactActionType> get actionTypes {
    final source = activeEntries.isNotEmpty ? activeEntries : entries;
    return <ImpactActionType>{
      for (final entry in source) entry.finding.actionType,
    };
  }
}

/// Rapport consolidé des impacts sur le SI identifiés dans toutes les FEAT d'un projet.
@immutable
class ProjectSiImpactReport {
  /// Crée un rapport immuable d'impacts SI.
  ProjectSiImpactReport({
    required this.project,
    required List<FeatureImpactFindingEntry> findings,
    required List<SiImpactedAssetSummary> groupedAssets,
    required List<FeatureSimilarityEntry> similarities,
    required List<FeatureImpactRiskEntry> risks,
    required this.featuresWithFindingsCount,
    required this.featuresWithAnyImpactDataCount,
  }) : findings = List<FeatureImpactFindingEntry>.unmodifiable(findings),
       groupedAssets = List<SiImpactedAssetSummary>.unmodifiable(groupedAssets),
       similarities = List<FeatureSimilarityEntry>.unmodifiable(similarities),
       risks = List<FeatureImpactRiskEntry>.unmodifiable(risks);

  /// Projet source.
  final SpecForgeProject project;

  /// Liste ordonnée de tous les constats d'impact issus de toutes les FEAT.
  final List<FeatureImpactFindingEntry> findings;

  /// Synthèse regroupée par actif SI impacté.
  final List<SiImpactedAssetSummary> groupedAssets;

  /// Liste consolidée des similitudes d'architecture identifiées dans les FEAT.
  final List<FeatureSimilarityEntry> similarities;

  /// Liste consolidée des risques d'architecture identifiés dans les FEAT.
  final List<FeatureImpactRiskEntry> risks;

  /// Nombre de FEAT possédant au moins un constat d'impact (non écarté de préférence, ou total).
  final int featuresWithFindingsCount;

  /// Nombre de FEAT possédant une donnée d'impact (constat, similitude, risque ou synthèse).
  final int featuresWithAnyImpactDataCount;

  /// Nombre total de FEAT du projet.
  int get totalFeaturesCount => project.totalFeatureCount;

  /// Nombre total de constats d'impact (tous statuts confondus).
  int get totalFindingsCount => findings.length;

  /// Nombre de constats actifs (`proposed` + `accepted`).
  int get activeFindingsCount => findings
      .where((e) => e.finding.status != ImpactDecisionStatus.rejected)
      .length;

  /// Nombre de constats validés (`accepted`).
  int get acceptedFindingsCount => findings
      .where((e) => e.finding.status == ImpactDecisionStatus.accepted)
      .length;

  /// Nombre de constats proposés (`proposed`).
  int get proposedFindingsCount => findings
      .where((e) => e.finding.status == ImpactDecisionStatus.proposed)
      .length;

  /// Nombre de constats écartés (`rejected`).
  int get rejectedFindingsCount => findings
      .where((e) => e.finding.status == ImpactDecisionStatus.rejected)
      .length;

  /// Nombre de constats actifs de niveau Fort (`ImpactLevel.high`).
  int get activeHighImpactCount => findings
      .where(
        (e) =>
            e.finding.status != ImpactDecisionStatus.rejected &&
            e.finding.impactLevel == ImpactLevel.high,
      )
      .length;

  /// Nombre d'actifs SI distincts ayant au moins un constat actif.
  int get activeImpactedAssetsCount =>
      groupedAssets.where((a) => a.hasActiveImpact).length;

  /// Compte les constats pour une catégorie [kind] donnée.
  int countFindingsByKind(
    ImpactTargetKind kind, {
    bool includeRejected = true,
  }) => findings
      .where(
        (e) =>
            e.finding.targetKind == kind &&
            (includeRejected ||
                e.finding.status != ImpactDecisionStatus.rejected),
      )
      .length;

  /// Compte les actifs SI distincts pour une catégorie [kind] donnée.
  int countAssetsByKind(
    ImpactTargetKind kind, {
    bool activeOnly = true,
  }) => groupedAssets
      .where(
        (a) => a.targetKind == kind && (!activeOnly || a.hasActiveImpact),
      )
      .length;

  /// Vrai lorsqu'aucune donnée d'impact n'a encore été identifiée dans les FEAT.
  bool get isEmpty =>
      findings.isEmpty && similarities.isEmpty && risks.isEmpty;
}

int _impactLevelWeight(ImpactLevel level) => switch (level) {
  ImpactLevel.high => 3,
  ImpactLevel.medium => 2,
  ImpactLevel.low => 1,
};

int _decisionSortWeight(ImpactDecisionStatus status) => switch (status) {
  ImpactDecisionStatus.accepted => 0,
  ImpactDecisionStatus.proposed => 1,
  ImpactDecisionStatus.rejected => 2,
};

int _kindSortWeight(ImpactTargetKind kind) => switch (kind) {
  ImpactTargetKind.domain => 0,
  ImpactTargetKind.service => 1,
  ImpactTargetKind.capability => 2,
  ImpactTargetKind.businessObject => 3,
};

String _normKeyPart(String value) =>
    value.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Agrégateur consolidant les impacts SI de toutes les FEAT d'un [SpecForgeProject].
abstract final class ProjectSiImpactAggregator {
  /// Calcule la clé canonique de regroupement d'un [ImpactFindingSpec].
  static String assetKeyFor(ImpactFindingSpec finding) {
    final targetId = _normKeyPart(finding.targetId);
    if (targetId.isNotEmpty) {
      return '${finding.targetKind.name}::id::$targetId';
    }
    final targetCode = _normKeyPart(finding.targetCode);
    final targetName = _normKeyPart(finding.targetName);
    final domainKey = _normKeyPart(
      finding.targetDomainId.isNotEmpty
          ? finding.targetDomainId
          : finding.targetDomainName,
    );
    final labelPart = targetCode.isNotEmpty ? targetCode : targetName;
    return '${finding.targetKind.name}::$domainKey::$labelPart';
  }

  /// Consolide les impacts, actifs SI, similitudes et risques de toutes les FEAT de [project].
  static ProjectSiImpactReport build(SpecForgeProject project) {
    final findings = <FeatureImpactFindingEntry>[];
    final similarities = <FeatureSimilarityEntry>[];
    final risks = <FeatureImpactRiskEntry>[];
    final groupedBuckets = <String, List<FeatureImpactFindingEntry>>{};
    final featuresWithFindings = <String>{};
    final featuresWithAnyImpactData = <String>{};

    for (final initiative in project.initiatives) {
      for (final feature in initiative.features) {
        final impact = feature.impactAnalysis;
        if (impact.hasContent) {
          featuresWithAnyImpactData.add(feature.id);
        }
        if (impact.findings.isNotEmpty) {
          featuresWithFindings.add(feature.id);
        }
        for (final finding in impact.findings) {
          final key = assetKeyFor(finding);
          final entry = FeatureImpactFindingEntry(
            initiative: initiative,
            feature: feature,
            finding: finding,
            assetKey: key,
          );
          findings.add(entry);
          groupedBuckets
              .putIfAbsent(key, () => <FeatureImpactFindingEntry>[])
              .add(entry);
        }
        for (final similarity in impact.similarities) {
          similarities.add(
            FeatureSimilarityEntry(
              initiative: initiative,
              feature: feature,
              similarity: similarity,
            ),
          );
        }
        for (final risk in impact.risks) {
          risks.add(
            FeatureImpactRiskEntry(
              initiative: initiative,
              feature: feature,
              risk: risk,
            ),
          );
        }
      }
    }

    findings.sort((a, b) {
      final statusCmp = _decisionSortWeight(
        a.finding.status,
      ).compareTo(_decisionSortWeight(b.finding.status));
      if (statusCmp != 0) return statusCmp;
      final levelCmp = _impactLevelWeight(
        b.finding.impactLevel,
      ).compareTo(_impactLevelWeight(a.finding.impactLevel));
      if (levelCmp != 0) return levelCmp;
      final kindCmp = _kindSortWeight(
        a.finding.targetKind,
      ).compareTo(_kindSortWeight(b.finding.targetKind));
      if (kindCmp != 0) return kindCmp;
      final nameCmp = a.finding.targetName.toLowerCase().compareTo(
        b.finding.targetName.toLowerCase(),
      );
      if (nameCmp != 0) return nameCmp;
      return a.feature.displayLabel.toLowerCase().compareTo(
        b.feature.displayLabel.toLowerCase(),
      );
    });

    final groupedAssets = <SiImpactedAssetSummary>[];
    for (final entry in groupedBuckets.entries) {
      final list = List<FeatureImpactFindingEntry>.from(entry.value)
        ..sort((a, b) {
          final levelCmp = _impactLevelWeight(
            b.finding.impactLevel,
          ).compareTo(_impactLevelWeight(a.finding.impactLevel));
          if (levelCmp != 0) return levelCmp;
          return a.feature.displayLabel.toLowerCase().compareTo(
            b.feature.displayLabel.toLowerCase(),
          );
        });
      final primary = list.first.finding;
      var targetId = primary.targetId;
      var targetCode = primary.targetCode;
      var targetDomainId = primary.targetDomainId;
      var targetDomainName = primary.targetDomainName;
      for (final item in list) {
        if (targetId.isEmpty && item.finding.targetId.isNotEmpty) {
          targetId = item.finding.targetId;
        }
        if (targetCode.isEmpty && item.finding.targetCode.isNotEmpty) {
          targetCode = item.finding.targetCode;
        }
        if (targetDomainId.isEmpty && item.finding.targetDomainId.isNotEmpty) {
          targetDomainId = item.finding.targetDomainId;
        }
        if (targetDomainName.isEmpty &&
            item.finding.targetDomainName.isNotEmpty) {
          targetDomainName = item.finding.targetDomainName;
        }
      }
      groupedAssets.add(
        SiImpactedAssetSummary(
          assetKey: entry.key,
          targetKind: primary.targetKind,
          targetId: targetId,
          targetCode: targetCode,
          targetName: primary.targetName,
          targetDomainId: targetDomainId,
          targetDomainName: targetDomainName,
          sourceScope: primary.sourceScope,
          entries: list,
        ),
      );
    }

    groupedAssets.sort((a, b) {
      if (a.hasActiveImpact != b.hasActiveImpact) {
        return a.hasActiveImpact ? -1 : 1;
      }
      final levelCmp = _impactLevelWeight(
        b.maxImpactLevel,
      ).compareTo(_impactLevelWeight(a.maxImpactLevel));
      if (levelCmp != 0) return levelCmp;
      final featCmp = b.distinctFeatureCount.compareTo(a.distinctFeatureCount);
      if (featCmp != 0) return featCmp;
      final kindCmp = _kindSortWeight(
        a.targetKind,
      ).compareTo(_kindSortWeight(b.targetKind));
      if (kindCmp != 0) return kindCmp;
      return a.targetName.toLowerCase().compareTo(b.targetName.toLowerCase());
    });

    similarities.sort((a, b) {
      final statusCmp = _decisionSortWeight(
        a.similarity.status,
      ).compareTo(_decisionSortWeight(b.similarity.status));
      if (statusCmp != 0) return statusCmp;
      final scoreCmp = b.similarity.similarityScore.compareTo(
        a.similarity.similarityScore,
      );
      if (scoreCmp != 0) return scoreCmp;
      return a.feature.displayLabel.toLowerCase().compareTo(
        b.feature.displayLabel.toLowerCase(),
      );
    });

    return ProjectSiImpactReport(
      project: project,
      findings: findings,
      groupedAssets: groupedAssets,
      similarities: similarities,
      risks: risks,
      featuresWithFindingsCount: featuresWithFindings.length,
      featuresWithAnyImpactDataCount: featuresWithAnyImpactData.length,
    );
  }

  /// Génère une synthèse Markdown prête à copier des impacts SI consolidés.
  static String toMarkdown(ProjectSiImpactReport report) {
    final buf = StringBuffer()
      ..writeln('# Impact sur le SI — ${report.project.name}')
      ..writeln()
      ..writeln(
        '- **Impacts actifs** : ${report.activeFindingsCount} '
        '(${report.acceptedFindingsCount} validé(s), '
        '${report.proposedFindingsCount} proposé(s), '
        '${report.rejectedFindingsCount} écarté(s))',
      )
      ..writeln(
        '- **Impacts forts** : ${report.activeHighImpactCount}',
      )
      ..writeln(
        '- **Actifs SI distincts impactés** : ${report.activeImpactedAssetsCount}',
      )
      ..writeln(
        '- **FEAT avec impacts** : ${report.featuresWithFindingsCount}/${report.totalFeaturesCount}',
      )
      ..writeln();

    if (report.findings.isEmpty) {
      buf.writeln('_Aucun impact sur le SI identifié dans les FEAT._');
      return buf.toString();
    }

    buf
      ..writeln('## Liste des impacts identifiés dans les FEAT')
      ..writeln()
      ..writeln(
        '| FEAT | Type | Actif SI | Domaine | Niveau | Action | Statut |',
      )
      ..writeln('| --- | --- | --- | --- | --- | --- | --- |');

    String esc(String v) => v.replaceAll('|', '\\|').replaceAll('\n', ' ');

    for (final entry in report.findings) {
      final f = entry.finding;
      buf.writeln(
        '| ${esc(entry.feature.displayLabel)} '
        '| ${esc(f.targetKind.label)} '
        '| ${esc(f.targetName)} '
        '| ${esc(f.targetDomainName.isEmpty ? '—' : f.targetDomainName)} '
        '| ${esc(f.impactLevel.label)} '
        '| ${esc(f.actionType.label)} '
        '| ${esc(f.status.label)} |',
      );
    }

    if (report.risks.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('## Risques & points de vigilance')
        ..writeln();
      for (final item in report.risks) {
        buf.writeln('- **${item.feature.displayLabel}** : ${item.risk}');
      }
    }

    return buf.toString();
  }
}

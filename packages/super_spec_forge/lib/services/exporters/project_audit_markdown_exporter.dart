/// Exportateur Markdown consolidé du rapport de Revue & Audit projet ([ProjectAuditMarkdownExporter]).
library;

import '../../models/project_audit_spec.dart';
import '../../models/spec_coherence_issue.dart';
import '../../models/spec_forge_project.dart';
import '../project_audit_analyzer.dart';

/// Génère un rapport d'audit projet complet et autonome au format Markdown.
abstract final class ProjectAuditMarkdownExporter {
  /// Exporte le [report] consolidé du [project] en document Markdown prêt à partager
  /// ou archiver avant le passage au chiffrage IT.
  static String export(SpecForgeProject project, ProjectAuditReport report) {
    final buf = StringBuffer();
    final audit = project.projectAudit;

    buf.writeln('# Rapport de Revue & Audit Projet — ${project.name}');
    buf.writeln();
    buf.writeln(
      '- **Projet** : `${project.id}` — ${project.name}',
    );
    buf.writeln(
      '- **Date d’audit (UTC)** : ${report.generatedAt.toIso8601String()}',
    );
    buf.writeln(
      '- **Score de maturité avant chiffrage** : **${report.readinessScore} / 100**',
    );
    buf.writeln(
      '- **Verdict recommandé (automatique)** : ${report.recommendedDecision.label}',
    );
    buf.writeln(
      '- **Décision enregistrée** : **${audit.decision.label}**'
      '${audit.reviewerName.isNotEmpty ? ' (par ${audit.reviewerName})' : ''}',
    );
    if (audit.reviewedAt != null) {
      buf.writeln(
        '- **Date de décision (UTC)** : ${audit.reviewedAt!.toIso8601String()}',
      );
    }
    if (audit.decisionSummary.trim().isNotEmpty) {
      buf.writeln();
      buf.writeln('> **Synthèse / Réserves** : ${audit.decisionSummary.trim()}');
    }
    buf.writeln();

    // Indicateurs synthétiques
    buf.writeln('## 1. Synthèse exécutive');
    buf.writeln();
    buf.writeln('| Indicateur | Valeur |');
    buf.writeln('| --- | ---: |');
    buf.writeln('| Initiatives | ${project.initiatives.length} |');
    buf.writeln(
      '| Features actives auditées | ${report.activeFeatureSummaries.length} |',
    );
    buf.writeln('| Termes du lexique partagé | ${report.lexiconTermsCount} |');
    buf.writeln('| Erreurs bloquantes actives | ${report.errorsCount} |');
    buf.writeln('| Points d’attention actifs | ${report.warningsCount} |');
    buf.writeln('| Suggestions actives | ${report.infosCount} |');
    buf.writeln(
      '| Constats acquittés | ${report.acknowledgedFindings.length} |',
    );
    buf.writeln(
      '| Objets métiers canoniques partagés | ${report.portfolioCrossObjectSummary.sharedCanonicalObjectCount} / ${report.portfolioCrossObjectSummary.uniqueCanonicalObjectCount} |',
    );
    buf.writeln(
      '| Domaines Design en dérive | ${report.driftedDomainsCount} / ${report.domainDriftReports.length} |',
    );
    buf.writeln();

    // Matrice de maturité par feature
    buf.writeln('## 2. Matrice de maturité par Initiative & Feature');
    buf.writeln();
    buf.writeln(
      '| Initiative | Feature | Priorité | Statut | Spec (EXF/Obj/RG) | UX (Parc./Écr.) | BDD/TDD (Scén./TDD) | Anomalies (E/W) | Maturité |',
    );
    buf.writeln(
      '| --- | --- | --- | --- | :---: | :---: | :---: | :---: | ---: |',
    );
    for (final f in report.featureSummaries) {
      final statusSuffix = f.isArchived && !f.effectiveStatus.isClosed
          ? ' *(archivée)*'
          : '';
      buf.writeln(
        '| ${_esc(f.initiativeDisplayLabel)} '
        '| ${_esc(f.displayLabel)}$statusSuffix '
        '| ${f.priority.code} '
        '| ${f.effectiveStatus.label} '
        '| ${f.functionalRequirementsCount} / ${f.businessObjectsCount} / ${f.businessRulesCount} '
        '| ${f.uxJourneysCount} / ${f.uxScreensCount} '
        '| ${f.qaScenariosCount} / ${f.qaTddCasesCount} '
        '| ${f.errorsCount} / ${f.warningsCount} '
        '| **${f.readinessScore}%** |',
      );
    }
    buf.writeln();

    // Constats détaillés par gravité
    buf.writeln('## 3. Constats & Anomalies actives');
    buf.writeln();
    if (report.activeFindings.isEmpty) {
      buf.writeln(
        '_Aucune anomalie active détectée. Le projet est cohérent et prêt pour l’estimation de coût IT._',
      );
      buf.writeln();
    } else {
      _writeFindingsSection(
        buf,
        '### 3.1 Erreurs bloquantes',
        report.activeFindings
            .where((f) => f.severity == CoherenceSeverity.error)
            .toList(),
      );
      _writeFindingsSection(
        buf,
        '### 3.2 Points d’attention',
        report.activeFindings
            .where((f) => f.severity == CoherenceSeverity.warning)
            .toList(),
      );
      _writeFindingsSection(
        buf,
        '### 3.3 Suggestions d’amélioration',
        report.activeFindings
            .where((f) => f.severity == CoherenceSeverity.info)
            .toList(),
      );
    }

    if (report.acknowledgedFindings.isNotEmpty) {
      _writeFindingsSection(
        buf,
        '## 4. Constats acquittés (${report.acknowledgedFindings.length})',
        report.acknowledgedFindings,
      );
    }

    // Gouvernance inter-features
    buf.writeln('## 5. Gouvernance inter-features des objets métiers');
    buf.writeln();
    final cross = report.portfolioCrossObjectSummary;
    if (cross.sharedCanonicalObjectCount == 0) {
      buf.writeln(
        '_Aucun objet métier partagé entre plusieurs features actives._',
      );
      buf.writeln();
    } else {
      buf.writeln(
        '- **Objets canoniques uniques** : ${cross.uniqueCanonicalObjectCount}',
      );
      buf.writeln(
        '- **Objets partagés inter-features** : ${cross.sharedCanonicalObjectCount}',
      );
      buf.writeln(
        '- **Features comportant une alerte inter-features** : ${cross.featuresWithWarningsCount}',
      );
      buf.writeln();
      for (final fSummary in report.activeFeatureSummaries) {
        final fReport = cross.reportForFeature(fSummary.featureId);
        if (fReport == null || fReport.sharedObjectCount == 0) continue;
        buf.writeln('### ${fSummary.displayLabel}');
        for (final obj in fReport.byObjectId.values) {
          if (!obj.isSharedAcrossFeatures) continue;
          final linksText = [
            for (final link in obj.siblingLinks)
              '${link.featureDisplayLabel} (${link.divergence.label})',
          ].join(', ');
          buf.writeln(
            '- **${obj.objectName}** (`${obj.technicalName}`) — partagé avec : $linksText',
          );
          for (final link in obj.siblingLinks) {
            for (final impact in link.downstreamImpacts) {
              buf.writeln(
                '  - Impact [${impact.area.label}] sur ${impact.featureCode} / ${impact.artifactRef} : ${impact.summary}',
              );
            }
          }
        }
        buf.writeln();
      }
    }

    // Dérive Design
    buf.writeln('## 6. Alignement Spec ↔ Design');
    buf.writeln();
    if (report.domainDriftReports.isEmpty) {
      buf.writeln(
        '_Aucun domaine Design déclaré dans le workspace courant._',
      );
      buf.writeln();
    } else {
      for (final dReport in report.domainDriftReports.values) {
        final state = dReport.hasAnyDrift ? 'En dérive' : 'Synchronisé';
        buf.writeln(
          '- **${dReport.domainName}** : $state '
          '(${dReport.driftedContractsCount} contrat(s) en dérive, '
          '${dReport.linkedSpecRefDrifts.length} référence(s) Spec impactée(s))',
        );
        for (final c in dReport.driftedContracts) {
          buf.writeln('  - Contrat `${c.entryName}` : ${c.summary}');
        }
        for (final r in dReport.linkedSpecRefDrifts) {
          buf.writeln(
            '  - Référence `${r.refCode}` (${r.ownerName}) : ${r.summary}',
          );
        }
      }
      buf.writeln();
    }

    return buf.toString();
  }

  static void _writeFindingsSection(
    StringBuffer buf,
    String heading,
    List<ProjectAuditFinding> items,
  ) {
    if (items.isEmpty) return;
    buf.writeln(heading);
    buf.writeln();
    for (final item in items) {
      final scope = item.featureDisplayLabel.isNotEmpty
          ? '[${item.featureDisplayLabel}] '
          : '[Projet] ';
      final aiBadge = item.isAi ? ' *(IA)*' : '';
      buf.writeln(
        '- **$scope`${item.code}` — ${item.title}**$aiBadge (${item.category.label})',
      );
      if (item.description.isNotEmpty) {
        buf.writeln('  - ${item.description}');
      }
      if (item.suggestion.isNotEmpty) {
        buf.writeln('  - *Piste corrective* : ${item.suggestion}');
      }
    }
    buf.writeln();
  }

  static String _esc(String value) => value.replaceAll('|', '\\|').trim();
}

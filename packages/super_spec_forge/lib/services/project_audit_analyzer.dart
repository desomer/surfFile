/// Moteur d'audit consolidé 360° à l'échelle d'un [SpecForgeProject] complet
/// ([ProjectAuditAnalyzer], [ProjectAuditReport], [FeatureAuditSummary]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/project_audit_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/spec_initiative.dart';
import '../models/ux/ux_forge_stage.dart';
import 'cross_feature_object_analyzer.dart';
import 'qa_coherence_analyzer.dart';
import 'spec_coherence_analyzer.dart';
import 'spec_design_drift_analyzer.dart';
import 'ux_coherence_analyzer.dart';

/// Synthèse de maturité et de conformité calculée pour une [SpecFeatureSpec].
@immutable
class FeatureAuditSummary {
  /// Construit une fiche de synthèse d'audit pour une feature.
  const FeatureAuditSummary({
    required this.initiativeId,
    required this.initiativeCode,
    required this.initiativeName,
    required this.featureId,
    required this.featureCode,
    required this.featureName,
    required this.priority,
    required this.targetRelease,
    required this.effectiveStatus,
    required this.isArchived,
    required this.personasCount,
    required this.functionalRequirementsCount,
    required this.nonFunctionalRequirementsCount,
    required this.useCasesCount,
    required this.businessObjectsCount,
    required this.businessRulesCount,
    required this.uxJourneysCount,
    required this.uxScreensCount,
    required this.qaFixturesCount,
    required this.qaFeaturesCount,
    required this.qaScenariosCount,
    required this.qaTddCasesCount,
    required this.specValidatedStages,
    required this.specTotalStages,
    required this.uxValidatedStages,
    required this.qaValidatedStages,
    required this.errorsCount,
    required this.warningsCount,
    required this.infosCount,
    required this.sharedObjectsCount,
    required this.crossFeatureWarningsCount,
    required this.readinessScore,
  });

  /// Identifiant de l'initiative parente.
  final String initiativeId;

  /// Code court de l'initiative parente.
  final String initiativeCode;

  /// Nom de l'initiative parente.
  final String initiativeName;

  /// Identifiant unique de la feature.
  final String featureId;

  /// Code court de la feature (ex. `FEAT-01`).
  final String featureCode;

  /// Nom lisible de la feature.
  final String featureName;

  /// Priorité MoSCoW de la feature.
  final RequirementPriority priority;

  /// Jalon / release cible (ex. `MVP`, `Lot 1`).
  final String targetRelease;

  /// Statut effectif dans le portefeuille.
  final SpecPortfolioStatus effectiveStatus;

  /// Vrai si la feature (ou son initiative) est archivée.
  final bool isArchived;

  /// Nombre de personas définis.
  final int personasCount;

  /// Nombre d'exigences fonctionnelles (`EXF`).
  final int functionalRequirementsCount;

  /// Nombre d'exigences non fonctionnelles (`ENF`).
  final int nonFunctionalRequirementsCount;

  /// Nombre de capacités fonctionnelles (`UC`).
  final int useCasesCount;

  /// Nombre d'objets métiers modélisés.
  final int businessObjectsCount;

  /// Nombre de règles de gestion (`RG`).
  final int businessRulesCount;

  /// Nombre de parcours UX.
  final int uxJourneysCount;

  /// Nombre d'écrans UX.
  final int uxScreensCount;

  /// Nombre de jeux d'essais QA (`FIX`).
  final int qaFixturesCount;

  /// Nombre de fichiers `.feature` Gherkin.
  final int qaFeaturesCount;

  /// Nombre total de scénarios Gherkin.
  final int qaScenariosCount;

  /// Nombre total de cas TDD.
  final int qaTddCasesCount;

  /// Nombre d'étapes Spec validées.
  final int specValidatedStages;

  /// Nombre total d'étapes Spec actives sur cette feature.
  final int specTotalStages;

  /// Nombre d'étapes UX validées (sur 4).
  final int uxValidatedStages;

  /// Nombre d'étapes QA validées (sur 4).
  final int qaValidatedStages;

  /// Nombre d'anomalies actives de gravité `error` sur cette feature.
  final int errorsCount;

  /// Nombre d'anomalies actives de gravité `warning` sur cette feature.
  final int warningsCount;

  /// Nombre d'anomalies actives de gravité `info` sur cette feature.
  final int infosCount;

  /// Nombre d'objets métiers partagés avec au moins une feature sœur.
  final int sharedObjectsCount;

  /// Nombre d'objets métiers présentant une alerte inter-features.
  final int crossFeatureWarningsCount;

  /// Score de maturité prêt-pour-chiffrage (0 à 100).
  final int readinessScore;

  /// Libellé combinant code court et nom de la feature.
  String get displayLabel => featureCode.trim().isEmpty
      ? featureName
      : '${featureCode.trim()} · $featureName';

  /// Libellé combinant code court et nom de l'initiative.
  String get initiativeDisplayLabel => initiativeCode.trim().isEmpty
      ? initiativeName
      : '${initiativeCode.trim()} · $initiativeName';

  /// Vrai si le volet Spec possède un socle minimal exploitable.
  bool get hasSpecCore =>
      functionalRequirementsCount > 0 && businessObjectsCount > 0;

  /// Vrai si le volet UX possède au moins un parcours ou un écran.
  bool get hasUxContent => uxJourneysCount > 0 || uxScreensCount > 0;

  /// Vrai si le volet BDD/TDD possède au moins un scénario Gherkin ou cas TDD.
  bool get hasQaContent => qaScenariosCount > 0 || qaTddCasesCount > 0;
}

/// Rapport consolidé d'audit 360° produit par [ProjectAuditAnalyzer.analyze].
@immutable
class ProjectAuditReport {
  /// Construit un rapport d'audit projet immuable.
  ProjectAuditReport({
    required this.projectId,
    required this.projectName,
    required this.generatedAt,
    required this.lexiconTermsCount,
    required this.readinessScore,
    required this.recommendedDecision,
    required this.portfolioCrossObjectSummary,
    List<FeatureAuditSummary> featureSummaries = const <FeatureAuditSummary>[],
    List<ProjectAuditFinding> findings = const <ProjectAuditFinding>[],
    Map<String, DomainSpecDriftReport> domainDriftReports =
        const <String, DomainSpecDriftReport>{},
  }) : featureSummaries = List<FeatureAuditSummary>.unmodifiable(
         featureSummaries,
       ),
       findings = List<ProjectAuditFinding>.unmodifiable(findings),
       domainDriftReports = Map<String, DomainSpecDriftReport>.unmodifiable(
         domainDriftReports,
       );

  /// Identifiant du projet audité.
  final String projectId;

  /// Nom du projet audité.
  final String projectName;

  /// Horodatage UTC de calcul du rapport.
  final DateTime generatedAt;

  /// Nombre de termes dans le lexique métier partagé.
  final int lexiconTermsCount;

  /// Score global de maturité du projet (0..100) avant chiffrage IT.
  final int readinessScore;

  /// Verdict recommandé automatiquement au vu des constats actifs et du score.
  final ProjectAuditDecision recommendedDecision;

  /// Synthèse inter-features des objets métiers partagés.
  final PortfolioCrossObjectSummary portfolioCrossObjectSummary;

  /// Matrice de maturité par feature (toutes initiatives confondues).
  final List<FeatureAuditSummary> featureSummaries;

  /// Liste complète et triée des constats (déterministes + IA), actifs et acquittés.
  final List<ProjectAuditFinding> findings;

  /// Rapports de dérive Spec ↔ Design indexés par `domainId`.
  final Map<String, DomainSpecDriftReport> domainDriftReports;

  /// Features non archivées prises en compte dans le score projet.
  List<FeatureAuditSummary> get activeFeatureSummaries =>
      featureSummaries.where((f) => !f.isArchived).toList(growable: false);

  /// Constats non acquittés.
  List<ProjectAuditFinding> get activeFindings =>
      findings.where((f) => !f.acknowledged).toList(growable: false);

  /// Constats acquittés par l'équipe.
  List<ProjectAuditFinding> get acknowledgedFindings =>
      findings.where((f) => f.acknowledged).toList(growable: false);

  /// Nombre d'erreurs bloquantes actives.
  int get errorsCount => activeFindings
      .where((f) => f.severity == CoherenceSeverity.error)
      .length;

  /// Nombre de points d'attention actifs.
  int get warningsCount => activeFindings
      .where((f) => f.severity == CoherenceSeverity.warning)
      .length;

  /// Nombre de suggestions actives.
  int get infosCount =>
      activeFindings.where((f) => f.severity == CoherenceSeverity.info).length;

  /// Nombre de constats issus de l'agent IA Auditeur Projet.
  int get aiFindingsCount => findings.where((f) => f.isAi).length;

  /// Nombre de domaines Design présentant au moins une dérive avec la Spec.
  int get driftedDomainsCount =>
      domainDriftReports.values.where((r) => r.hasAnyDrift).length;

  /// Nombre total de contrats Design en dérive avec la Spec.
  int get totalContractDriftsCount => domainDriftReports.values.fold<int>(
    0,
    (sum, r) => sum + r.driftedContractsCount,
  );

  /// Nombre total de références `RG`/`EXF`/`UC` en dérive côté Design.
  int get totalSpecRefDriftsCount => domainDriftReports.values.fold<int>(
    0,
    (sum, r) => sum + r.linkedSpecRefDrifts.length,
  );

  /// Retourne les constats d'une catégorie donnée.
  List<ProjectAuditFinding> findingsByCategory(
    ProjectAuditCategory category, {
    bool includeAcknowledged = false,
  }) => findings
      .where(
        (f) =>
            f.category == category && (includeAcknowledged || !f.acknowledged),
      )
      .toList(growable: false);

  /// Retourne les constats rattachés à une feature donnée.
  List<ProjectAuditFinding> findingsForFeature(
    String featureId, {
    bool includeAcknowledged = false,
  }) => findings
      .where(
        (f) =>
            f.featureId == featureId &&
            (includeAcknowledged || !f.acknowledged),
      )
      .toList(growable: false);
}

/// Exécute un audit statique et consolidé 360° sur l'ensemble d'un [SpecForgeProject]
/// (toutes initiatives & features non archivées, Spec + UX + BDD/TDD, lexique/glossaire,
/// gouvernance inter-features, dérive Design et constats IA persistés).
abstract final class ProjectAuditAnalyzer {
  /// Calcule le [ProjectAuditReport] complet pour [project].
  static ProjectAuditReport analyze(
    SpecForgeProject project, {
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferences,
    DomainCatalog? domainCatalog,
  }) {
    final acknowledgedIds = project.projectAudit.acknowledgedFindingIds;
    final allFindings = <ProjectAuditFinding>[];
    final seenIds = <String>{};

    void addFinding(ProjectAuditFinding finding) {
      var candidateId = finding.id.trim().isEmpty
          ? 'aud_${allFindings.length + 1}'
          : finding.id.trim();
      if (!seenIds.add(candidateId)) {
        var suffix = 2;
        while (!seenIds.add('${candidateId}_$suffix')) {
          suffix++;
        }
        candidateId = '${candidateId}_$suffix';
      }
      final isAck =
          finding.acknowledged || acknowledgedIds.contains(candidateId);
      allFindings.add(
        finding.copyWith(id: candidateId, acknowledged: isAck),
      );
    }

    // 1. Synthèse inter-features des objets métiers
    final crossSummary = CrossFeatureObjectAnalyzer.analyzePortfolio(project);

    // 2. Contrôles transverses de portefeuille (codes dupliqués sur initiatives/features)
    _collectPortfolioStructureFindings(project, addFinding);

    // 3. Audit multi-features (Spec + UX + BDD/TDD + issues IA par feature)
    var lexiconCollected = false;
    final featureSummaries = <FeatureAuditSummary>[];

    for (final initiative in project.initiatives) {
      for (final feature in initiative.features) {
        final isArchived =
            initiative.status == SpecPortfolioStatus.archived ||
            feature.status == SpecPortfolioStatus.archived;

        final featureFindings = <ProjectAuditFinding>[];
        if (!isArchived) {
          final scopedProject = project.activeFeatureId == feature.id
              ? project
              : project.selectFeature(feature.id);

          // 3a. Spec (cadrage, lexique une seule fois, CDC, Event Storming, objets, Example Mapping, RG, inter-features)
          final specLocalIssues = SpecCoherenceAnalyzer.analyze(
            scopedProject,
            companyGlossary: companyGlossary,
            modelPreferences: modelPreferences,
          );
          final specLocalIds = <String>{for (final i in specLocalIssues) i.id};
          final specAiIssues = feature.coherenceIssues
              .where((i) => i.source == 'ai' && !specLocalIds.contains(i.id))
              .toList();

          for (final issue in [...specLocalIssues, ...specAiIssues]) {
            final isProjectLexicon = issue.stage == SpecForgeStage.lexicon;
            if (isProjectLexicon) {
              if (lexiconCollected) continue;
              addFinding(
                ProjectAuditFinding(
                  id: 'proj_lex_${issue.id}',
                  severity: issue.severity,
                  category: ProjectAuditCategory.lexicon,
                  code: issue.code,
                  title: issue.title,
                  description: issue.description,
                  suggestion: issue.suggestion,
                  source: issue.source,
                  targetWizard: 'lexicon',
                  targetStageName: SpecForgeStage.lexicon.name,
                  targetRef: issue.targetRef,
                ),
              );
              continue;
            }

            final isCrossFeat = issue.code.toUpperCase().startsWith('COH-FEAT');
            final finding = ProjectAuditFinding(
              id: 'spec_${feature.id}_${issue.id}',
              severity: issue.severity,
              category: isCrossFeat
                  ? ProjectAuditCategory.crossFeature
                  : (issue.code == 'COH-LEX-004' || issue.code == 'COH-LEX-005'
                        ? ProjectAuditCategory.lexicon
                        : ProjectAuditCategory.spec),
              code: issue.code,
              title: issue.title,
              description: issue.description,
              suggestion: issue.suggestion,
              source: issue.source,
              featureId: feature.id,
              featureCode: feature.code,
              featureName: feature.name,
              targetWizard: 'spec',
              targetStageName: issue.stage.name,
              targetRef: issue.targetRef,
            );
            featureFindings.add(finding);
            addFinding(finding);
          }
          lexiconCollected = true;

          // 3b. UX & Parcours
          final uxLocalIssues = UxCoherenceAnalyzer.analyze(
            scopedProject,
            companyGlossary: companyGlossary,
          );
          final uxLocalIds = <String>{for (final i in uxLocalIssues) i.id};
          final uxAiIssues = feature.uxSpec.coherenceIssues
              .where((i) => i.source == 'ai' && !uxLocalIds.contains(i.id))
              .toList();

          if (!feature.uxSpec.hasContent &&
              feature.cahierDesCharges.functionalRequirements.isNotEmpty) {
            final missingUxFinding = ProjectAuditFinding(
              id: 'aud_ux_missing_${feature.id}',
              severity: CoherenceSeverity.warning,
              category: ProjectAuditCategory.ux,
              code: 'AUD-UX-001',
              title: 'Volet UX & Parcours non encore conçu',
              description:
                  'La feature « ${feature.displayLabel} » possède des exigences fonctionnelles mais aucun parcours ni écran dans le Wizard UX.',
              suggestion:
                  'Modélisez au moins les parcours clés et écrans principaux dans le Wizard UX avant le chiffrage.',
              featureId: feature.id,
              featureCode: feature.code,
              featureName: feature.name,
              targetWizard: 'ux',
              targetStageName: UxForgeStage.userJourneys.name,
              targetRef: feature.code.isNotEmpty ? feature.code : feature.id,
            );
            featureFindings.add(missingUxFinding);
            addFinding(missingUxFinding);
          }

          for (final issue in [...uxLocalIssues, ...uxAiIssues]) {
            final finding = ProjectAuditFinding(
              id: 'ux_${feature.id}_${issue.id}',
              severity: issue.severity,
              category: ProjectAuditCategory.ux,
              code: issue.code,
              title: issue.title,
              description: issue.description,
              suggestion: issue.suggestion,
              source: issue.source,
              featureId: feature.id,
              featureCode: feature.code,
              featureName: feature.name,
              targetWizard: 'ux',
              targetStageName: issue.stage.name,
              targetRef: issue.targetRef,
            );
            featureFindings.add(finding);
            addFinding(finding);
          }

          // 3c. QA BDD / Gherkin & TDD
          final qaLocalIssues = QaCoherenceAnalyzer.analyze(
            scopedProject,
            companyGlossary: companyGlossary,
          );
          final qaLocalIds = <String>{for (final i in qaLocalIssues) i.id};
          final qaAiIssues = feature.qaSpec.coherenceIssues
              .where((i) => i.source == 'ai' && !qaLocalIds.contains(i.id))
              .toList();

          if (!feature.qaSpec.hasContent &&
              (feature.cahierDesCharges.functionalRequirements.isNotEmpty ||
                  feature.businessRules.isNotEmpty)) {
            final missingQaFinding = ProjectAuditFinding(
              id: 'aud_qa_missing_${feature.id}',
              severity: CoherenceSeverity.warning,
              category: ProjectAuditCategory.qa,
              code: 'AUD-QA-001',
              title: 'Volet BDD / Gherkin & TDD non encore couvert',
              description:
                  'La feature « ${feature.displayLabel} » comporte des exigences ou règles métier sans aucun jeu d’essai, scénario Gherkin ni suite TDD.',
              suggestion:
                  'Ajoutez les jeux d’essais et scénarios d’acceptation BDD dans le Wizard BDD / TDD.',
              featureId: feature.id,
              featureCode: feature.code,
              featureName: feature.name,
              targetWizard: 'qa',
              targetStageName: QaForgeStage.testFixtures.name,
              targetRef: feature.code.isNotEmpty ? feature.code : feature.id,
            );
            featureFindings.add(missingQaFinding);
            addFinding(missingQaFinding);
          }

          for (final issue in [...qaLocalIssues, ...qaAiIssues]) {
            final finding = ProjectAuditFinding(
              id: 'qa_${feature.id}_${issue.id}',
              severity: issue.severity,
              category: ProjectAuditCategory.qa,
              code: issue.code,
              title: issue.title,
              description: issue.description,
              suggestion: issue.suggestion,
              source: issue.source,
              featureId: feature.id,
              featureCode: feature.code,
              featureName: feature.name,
              targetWizard: 'qa',
              targetStageName: issue.stage.name,
              targetRef: issue.targetRef,
            );
            featureFindings.add(finding);
            addFinding(finding);
          }
        }

        // Calcul de la fiche de maturité de la feature
        final featureAckAdjusted = [
          for (final f in featureFindings)
            f.copyWith(acknowledged: acknowledgedIds.contains(f.id)),
        ];
        final activeFeatureFindings = featureAckAdjusted
            .where((f) => !f.acknowledged)
            .toList();
        final fErrors = activeFeatureFindings
            .where((f) => f.severity == CoherenceSeverity.error)
            .length;
        final fWarnings = activeFeatureFindings
            .where((f) => f.severity == CoherenceSeverity.warning)
            .length;
        final fInfos = activeFeatureFindings
            .where((f) => f.severity == CoherenceSeverity.info)
            .length;

        final crossReport = crossSummary.reportForFeature(feature.id);
        final enabledStages = feature.enabledSpecStages;
        final specValidated = enabledStages
            .where(
              (s) =>
                  (s == SpecForgeStage.lexicon
                      ? project.lexiconStageState
                      : feature.stageStateFor(s))
                  .status ==
                  SpecStageStatus.validated,
            )
            .length;
        final uxValidated = UxForgeStage.values
            .where(
              (s) =>
                  feature.uxSpec.stageStateFor(s).status ==
                  SpecStageStatus.validated,
            )
            .length;
        final qaValidated = QaForgeStage.values
            .where(
              (s) =>
                  feature.qaSpec.stageStateFor(s).status ==
                  SpecStageStatus.validated,
            )
            .length;

        final featureScore = _computeFeatureReadinessScore(
          feature: feature,
          errorsCount: fErrors,
          warningsCount: fWarnings,
        );

        featureSummaries.add(
          FeatureAuditSummary(
            initiativeId: initiative.id,
            initiativeCode: initiative.code,
            initiativeName: initiative.name,
            featureId: feature.id,
            featureCode: feature.code,
            featureName: feature.name,
            priority: feature.priority,
            targetRelease: feature.targetRelease,
            effectiveStatus: feature.effectiveStatus,
            isArchived: isArchived,
            personasCount: feature.vision.personas.length,
            functionalRequirementsCount:
                feature.cahierDesCharges.functionalRequirements.length,
            nonFunctionalRequirementsCount:
                feature.cahierDesCharges.nonFunctionalRequirements.length,
            useCasesCount: feature.cahierDesCharges.useCases.length,
            businessObjectsCount: feature.businessObjects.length,
            businessRulesCount: feature.businessRules.length,
            uxJourneysCount: feature.uxSpec.journeys.length,
            uxScreensCount: feature.uxSpec.screens.length,
            qaFixturesCount: feature.qaSpec.fixtures.length,
            qaFeaturesCount: feature.qaSpec.features.length,
            qaScenariosCount: feature.qaSpec.totalScenarioCount,
            qaTddCasesCount: feature.qaSpec.totalTddCaseCount,
            specValidatedStages: specValidated,
            specTotalStages: enabledStages.length,
            uxValidatedStages: uxValidated,
            qaValidatedStages: qaValidated,
            errorsCount: fErrors,
            warningsCount: fWarnings,
            infosCount: fInfos,
            sharedObjectsCount: crossReport?.sharedObjectCount ?? 0,
            crossFeatureWarningsCount: crossReport?.warningObjectCount ?? 0,
            readinessScore: featureScore,
          ),
        );
      }
    }

    // 4. Contrôle de dérive Spec ↔ Design sur les domaines du catalogue
    final domainDriftReports =
        (domainCatalog != null && domainCatalog.domains.isNotEmpty)
        ? SpecDesignDriftAnalyzer.analyzeCatalog(
            project: project,
            catalog: domainCatalog,
          )
        : const <String, DomainSpecDriftReport>{};

    for (final report in domainDriftReports.values) {
      for (final contract in report.driftedContracts) {
        addFinding(
          ProjectAuditFinding(
            id: 'drift_contract_${report.domainId}_${contract.entryId}',
            severity: contract.isMissingInSpec
                ? CoherenceSeverity.error
                : CoherenceSeverity.warning,
            category: ProjectAuditCategory.designDrift,
            code: contract.isMissingInSpec
                ? 'AUD-DRIFT-001'
                : 'AUD-DRIFT-002',
            title:
                'Dérive Design (${report.domainName}) : ${contract.entryName}',
            description: contract.summary,
            suggestion: contract.isMissingInSpec
                ? 'Vérifiez si le contrat Design « ${contract.entryName} » doit être archivé ou rattaché à un objet Spec.'
                : 'Synchronisez ou fusionnez les évolutions Spec vers Design › Modèles & Contrats (« ${report.domainName} »).',
            targetWizard: 'design',
            targetDomainId: report.domainId,
            targetRef: contract.entryName,
          ),
        );
      }
      for (final refDrift in report.linkedSpecRefDrifts) {
        addFinding(
          ProjectAuditFinding(
            id: 'drift_ref_${report.domainId}_${refDrift.ownerId}_${refDrift.refCode}',
            severity: refDrift.status == SpecRefDriftStatus.missingInSpec
                ? CoherenceSeverity.error
                : CoherenceSeverity.warning,
            category: ProjectAuditCategory.designDrift,
            code: 'AUD-DRIFT-003',
            title:
                'Référence Spec en dérive (${report.domainName}) : ${refDrift.refCode}',
            description: '${refDrift.ownerName} — ${refDrift.summary}',
            suggestion:
                'Mettez à jour la référence « ${refDrift.refCode} » dans le domaine applicatif Design « ${report.domainName} ».',
            targetWizard: 'design',
            targetDomainId: report.domainId,
            targetRef: refDrift.refCode,
          ),
        );
      }
    }

    // 5. Constats persistés par l'agent Auditeur Projet IA
    for (final aiFinding in project.projectAudit.aiFindings) {
      addFinding(aiFinding.copyWith(source: 'ai'));
    }

    // 6. Tri déterministe : actifs avant acquittés, puis error > warning > info, puis code
    allFindings.sort((a, b) {
      if (a.acknowledged != b.acknowledged) {
        return a.acknowledged ? 1 : -1;
      }
      final sevCmp = a.severity.index.compareTo(b.severity.index);
      if (sevCmp != 0) return sevCmp;
      final catCmp = a.category.index.compareTo(b.category.index);
      if (catCmp != 0) return catCmp;
      final featCmp = a.featureCode.compareTo(b.featureCode);
      if (featCmp != 0) return featCmp;
      return a.code.compareTo(b.code);
    });

    // 7. Score global projet & recommandation Go / Go sous réserve / No-Go
    final activeSummaries = featureSummaries
        .where((f) => !f.isArchived)
        .toList();
    final baseScore = activeSummaries.isEmpty
        ? 0
        : (activeSummaries.fold<int>(0, (s, f) => s + f.readinessScore) /
                  activeSummaries.length)
              .round();

    final projectOnlyActiveFindings = allFindings
        .where((f) => !f.acknowledged && f.featureId.isEmpty)
        .toList();
    final projErrors = projectOnlyActiveFindings
        .where((f) => f.severity == CoherenceSeverity.error)
        .length;
    final projWarnings = projectOnlyActiveFindings
        .where((f) => f.severity == CoherenceSeverity.warning)
        .length;
    final lexiconBonus = project.lexicon.terms.isNotEmpty ? 5 : 0;
    final globalScore = (baseScore + lexiconBonus - projErrors * 10 - projWarnings * 3)
        .clamp(0, 100);

    final activeAll = allFindings.where((f) => !f.acknowledged).toList();
    final totalActiveErrors = activeAll
        .where((f) => f.severity == CoherenceSeverity.error)
        .length;
    final totalActiveWarnings = activeAll
        .where((f) => f.severity == CoherenceSeverity.warning)
        .length;

    final recommended = (totalActiveErrors > 0 || globalScore < 50)
        ? ProjectAuditDecision.noGo
        : (totalActiveWarnings > 0 || globalScore < 80)
        ? ProjectAuditDecision.goWithReserves
        : ProjectAuditDecision.go;

    return ProjectAuditReport(
      projectId: project.id,
      projectName: project.name,
      generatedAt: DateTime.now().toUtc(),
      lexiconTermsCount: project.lexicon.terms.length,
      readinessScore: globalScore,
      recommendedDecision: recommended,
      portfolioCrossObjectSummary: crossSummary,
      featureSummaries: featureSummaries,
      findings: allFindings,
      domainDriftReports: domainDriftReports,
    );
  }

  static void _collectPortfolioStructureFindings(
    SpecForgeProject project,
    void Function(ProjectAuditFinding finding) addFinding,
  ) {
    final seenInitCodes = <String>{};
    final seenFeatCodes = <String>{};
    for (final init in project.initiatives) {
      final normInitCode = init.code.trim().toUpperCase();
      if (normInitCode.isNotEmpty && !seenInitCodes.add(normInitCode)) {
        addFinding(
          ProjectAuditFinding(
            id: 'aud_dup_init_code_${init.id}',
            severity: CoherenceSeverity.warning,
            category: ProjectAuditCategory.crossFeature,
            code: 'AUD-PORT-001',
            title: 'Code d’initiative dupliqué : $normInitCode',
            description:
                'L’initiative « ${init.name} » réutilise le code court « $normInitCode » déjà présent dans le portefeuille.',
            suggestion:
                'Attribuez un code unique à chaque initiative dans Initiatives & Features.',
            targetWizard: 'initiatives',
            targetRef: normInitCode,
          ),
        );
      }
      for (final feat in init.features) {
        if (init.status == SpecPortfolioStatus.archived ||
            feat.status == SpecPortfolioStatus.archived) {
          continue;
        }
        final normFeatCode = feat.code.trim().toUpperCase();
        if (normFeatCode.isNotEmpty && !seenFeatCodes.add(normFeatCode)) {
          addFinding(
            ProjectAuditFinding(
              id: 'aud_dup_feat_code_${feat.id}',
              severity: CoherenceSeverity.warning,
              category: ProjectAuditCategory.crossFeature,
              code: 'AUD-PORT-002',
              title: 'Code de feature dupliqué : $normFeatCode',
              description:
                  'La feature « ${feat.name} » réutilise le code court « $normFeatCode » déjà attribué à une autre feature.',
              suggestion:
                  'Rendez les codes courts de features uniques pour fiabiliser la traçabilité et le chiffrage.',
              featureId: feat.id,
              featureCode: feat.code,
              featureName: feat.name,
              targetWizard: 'initiatives',
              targetRef: normFeatCode,
            ),
          );
        }
      }
    }
  }

  static int _computeFeatureReadinessScore({
    required SpecFeatureSpec feature,
    required int errorsCount,
    required int warningsCount,
  }) {
    var score = 0;
    // Socle Spec Métier (50 pts)
    if (feature.vision.personas.isNotEmpty) score += 8;
    if (feature.cahierDesCharges.functionalRequirements.isNotEmpty) score += 14;
    if (feature.cahierDesCharges.useCases.isNotEmpty) score += 6;
    if (feature.businessObjects.isNotEmpty) score += 12;
    if (feature.businessRules.isNotEmpty) score += 10;

    // Socle UX & Parcours (25 pts)
    if (feature.uxSpec.journeys.isNotEmpty) score += 12;
    if (feature.uxSpec.screens.isNotEmpty) score += 13;

    // Socle BDD / Gherkin & TDD (25 pts)
    if (feature.qaSpec.fixtures.isNotEmpty) score += 8;
    if (feature.qaSpec.totalScenarioCount > 0) score += 10;
    if (feature.qaSpec.totalTddCaseCount > 0) score += 7;

    // Pénalités qualité
    score -= errorsCount * 12;
    score -= warningsCount * 3;
    return score.clamp(0, 100);
  }
}

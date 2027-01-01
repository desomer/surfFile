/// Moteur pur de clôture d'une feature ([FeatureClosureEngine]) : il propose un
/// verdict par élément, relève les alertes et calcule ce qui sera écrit.
///
/// Il n'écrit rien et ne fait pas appel à l'IA : l'exécution est assurée par
/// `SpecForgeController.closeFeature`.
library;

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_iteration_snapshot.dart';
import '../models/feature_closure.dart';
import '../models/implementation_state.dart';
import '../models/qa/qa_test_run.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/run_requests_ui_state.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_origin_baseline.dart';
import 'qa_test_report_importer.dart';
import 'spec_design_drift_analyzer.dart';

/// Désigne un élément de la feature à constater.
typedef ClosureItemKey = ({ClosureArtifactKind kind, String id});

/// Contenu d'un backlog, avec sa place dans le workspace.
typedef ClosureBacklog = ({
  RequestsBacklogScope scope,
  String backlogId,
  RunCatalog catalog,
});

/// Élément à constater, avec ce que l'application en sait.
@immutable
class ClosureItem {
  /// Crée un élément.
  const ClosureItem({
    required this.kind,
    required this.id,
    this.code = '',
    required this.label,
    this.evidence = ClosureEvidence.none,
    this.evidenceDetail = '',
    this.failedTestsCount = 0,
  });

  /// Nature de l'élément.
  final ClosureArtifactKind kind;

  /// Identifiant dans la feature.
  final String id;

  /// Code métier, ou vide.
  final String code;

  /// Libellé.
  final String label;

  /// Preuve de livraison trouvée.
  final ClosureEvidence evidence;

  /// Précision sur la preuve, ou sur ce qui manque.
  final String evidenceDetail;

  /// Tests liés en échec : signalés, sans bloquer.
  final int failedTestsCount;

  /// Clé de l'élément.
  ClosureItemKey get key => (kind: kind, id: id);

  /// Verdict proposé, ou `null` s'il reste à confirmer.
  ClosureVerdict? get proposedVerdict =>
      evidence == ClosureEvidence.none ? null : ClosureVerdict.delivered;

  /// Code et libellé réunis.
  String get displayLabel => code.isEmpty ? label : '$code · $label';
}

/// Contrat d'un domaine qui porte un objet métier de la feature.
@immutable
class ClosureContract {
  /// Crée un rattachement.
  const ClosureContract({
    required this.objectId,
    required this.domainId,
    required this.domainName,
    required this.entryId,
    required this.entryName,
    required this.isDelivered,
    this.sharedWith = '',
    this.driftSummary = '',
  });

  /// Objet métier de la feature.
  final String objectId;

  /// Domaine du contrat.
  final String domainId;

  /// Nom du domaine.
  final String domainName;

  /// Identifiant du contrat.
  final String entryId;

  /// Nom du contrat.
  final String entryName;

  /// Vrai si l'étape « Livraison » est terminée.
  final bool isDelivered;

  /// Autre projet ou feature en cours qui a aussi modifié ce contrat, ou vide.
  /// Sa livraison ne peut alors pas être déduite de cette seule clôture.
  final String sharedWith;

  /// Écart avec la spécification, ou vide.
  final String driftSummary;
}

/// Demande ouverte que la clôture peut résoudre.
typedef ClosureOpenRequest = ({
  RequestsBacklogScope scope,
  String backlogId,
  RunRequest request,

  /// Vrai si la demande vise le projet entier, et non cette seule feature.
  bool isProjectWide,
});

/// Ce que le moteur sait avant toute décision.
@immutable
class FeatureClosurePreparation {
  /// Crée une préparation.
  FeatureClosurePreparation({
    required this.closureId,
    required this.project,
    required this.feature,
    required List<ClosureItem> items,
    required List<ClosureContract> contracts,
    required List<ClosureOpenRequest> openRequests,
  }) : items = List<ClosureItem>.unmodifiable(items),
       contracts = List<ClosureContract>.unmodifiable(contracts),
       openRequests = List<ClosureOpenRequest>.unmodifiable(openRequests);

  /// Identifiant du futur constat. Il ne dépend que de la feature et du nombre
  /// de ses constats : une reprise après erreur retrouve ce qui a déjà été créé.
  final String closureId;

  /// Projet analysé.
  final SpecForgeProject project;

  /// Feature à clore.
  final SpecFeatureSpec feature;

  /// Éléments à constater.
  final List<ClosureItem> items;

  /// Contrats des domaines qui portent les objets de la feature.
  final List<ClosureContract> contracts;

  /// Demandes ouvertes proposées à « Résolue ».
  final List<ClosureOpenRequest> openRequests;

  /// Verdicts proposés, sans les éléments à confirmer.
  Map<ClosureItemKey, ClosureVerdict> get proposedVerdicts => {
    for (final item in items) item.key: ?item.proposedVerdict,
  };

  /// Éléments sans preuve : à l'utilisateur de trancher.
  List<ClosureItem> get itemsToConfirm => items
      .where((item) => item.proposedVerdict == null)
      .toList(growable: false);

  /// Alertes sur les domaines, compte tenu des [verdicts].
  List<ClosureAcceptedAlert> alertsFor(
    Map<ClosureItemKey, ClosureVerdict> verdicts,
  ) {
    final alerts = <ClosureAcceptedAlert>[];
    for (final item in items) {
      if (item.kind != ClosureArtifactKind.businessObject) continue;
      final verdict = verdicts[item.key];
      if (verdict == null) continue;
      final linked = contracts.where((c) => c.objectId == item.id);
      if (verdict != ClosureVerdict.delivered) {
        for (final contract in linked) {
          if (contract.isDelivered) continue;
          alerts.add(
            ClosureAcceptedAlert(
              kind: ClosureAlertKind.undeliveredInDomain,
              message:
                  '« ${item.label} » n’est pas livré mais figure dans le '
                  'domaine ${contract.domainName}.',
              artifactId: item.id,
              domainId: contract.domainId,
            ),
          );
        }
        continue;
      }
      if (linked.isEmpty) {
        alerts.add(
          ClosureAcceptedAlert(
            kind: ClosureAlertKind.notPromoted,
            message:
                '« ${item.label} » est livré mais ne figure dans aucun domaine.',
            artifactId: item.id,
          ),
        );
      }
      for (final contract in linked) {
        if (contract.driftSummary.isNotEmpty) {
          alerts.add(
            ClosureAcceptedAlert(
              kind: ClosureAlertKind.specDrift,
              message:
                  '« ${item.label} » diffère du domaine '
                  '${contract.domainName} : ${contract.driftSummary}',
              artifactId: item.id,
              domainId: contract.domainId,
            ),
          );
        }
        if (contract.sharedWith.isNotEmpty && !contract.isDelivered) {
          alerts.add(
            ClosureAcceptedAlert(
              kind: ClosureAlertKind.sharedContract,
              message:
                  '« ${contract.entryName} » (${contract.domainName}) est aussi '
                  'modifié par ${contract.sharedWith} : il ne sera pas marqué '
                  'livré.',
              artifactId: item.id,
              domainId: contract.domainId,
            ),
          );
        }
      }
    }
    return alerts;
  }
}

/// Décisions de l'utilisateur pour clore une feature.
@immutable
class FeatureClosureDecision {
  /// Crée des décisions.
  FeatureClosureDecision({
    required this.outcome,
    Map<ClosureItemKey, ClosureVerdict> verdicts =
        const <ClosureItemKey, ClosureVerdict>{},
    List<ClosureAcceptedAlert> acceptedAlerts = const <ClosureAcceptedAlert>[],
    Set<String> resolvedRequestIds = const <String>{},
    this.groupDeferred = false,
    Map<String, bool> activateBaselineByDomain = const <String, bool>{},
    this.author = '',
    this.note = '',
  }) : verdicts = Map<ClosureItemKey, ClosureVerdict>.unmodifiable(verdicts),
       acceptedAlerts = List<ClosureAcceptedAlert>.unmodifiable(acceptedAlerts),
       resolvedRequestIds = Set<String>.unmodifiable(resolvedRequestIds),
       activateBaselineByDomain = Map<String, bool>.unmodifiable(
         activateBaselineByDomain,
       );

  /// Issue de la clôture.
  final FeatureClosureOutcome outcome;

  /// Verdict de chaque élément.
  final Map<ClosureItemKey, ClosureVerdict> verdicts;

  /// Alertes que l'utilisateur accepte de laisser en l'état.
  final List<ClosureAcceptedAlert> acceptedAlerts;

  /// Demandes ouvertes à passer à « Résolue », ou à « Rejetée » pour un abandon.
  final Set<String> resolvedRequestIds;

  /// Vrai pour réunir tous les éléments reportés dans une seule demande.
  final bool groupDeferred;

  /// Choix explicite d'activer ou non le jalon d'un domaine comme référence.
  /// Sans choix, il l'est seulement si tout le domaine est livré.
  final Map<String, bool> activateBaselineByDomain;

  /// Auteur de la clôture.
  final String author;

  /// Note de livraison, ou motif d'un abandon.
  final String note;
}

/// Clôture refusée : la feature et les données n'ont pas été modifiées.
class FeatureClosureException implements Exception {
  /// Crée un refus motivé.
  const FeatureClosureException(this.message);

  /// Motif lisible en français.
  final String message;

  @override
  String toString() => message;
}

/// Livraison d'une feature dans un domaine, lue dans ses jalons de clôture.
@immutable
class DomainDeliveredFeature {
  /// Crée une livraison à partir de ses jalons, du plus récent au plus ancien.
  DomainDeliveredFeature(List<DomainIterationSnapshot> snapshots)
    : assert(snapshots.isNotEmpty),
      snapshots = List<DomainIterationSnapshot>.unmodifiable(snapshots);

  /// Jalons créés par les clôtures de la feature : plusieurs si elle a été
  /// rouverte puis close à nouveau.
  final List<DomainIterationSnapshot> snapshots;

  /// Dernier jalon.
  DomainIterationSnapshot get latest => snapshots.first;

  /// Projet et feature.
  SnapshotOrigin get origin => latest.origin!;

  /// Noms des contrats livrés par la dernière clôture, à sa date.
  List<String> get deliveredContractNames => [
    for (final id in origin.deliveredEntryIds) ?latest.models[id]?.name,
  ];
}

/// Prépare, contrôle et calcule la clôture d'une feature.
abstract final class FeatureClosureEngine {
  /// Rassemble ce qui est connu de la feature [featureId] de [project].
  static FeatureClosurePreparation prepare({
    required SpecForgeProject project,
    required String featureId,
    required DomainCatalog catalog,
    List<ClosureBacklog> backlogs = const <ClosureBacklog>[],
  }) {
    final feature = project.featureById(featureId);
    if (feature == null) {
      throw const FeatureClosureException('Cette feature n’existe plus.');
    }
    if (feature.status.isClosed) {
      throw FeatureClosureException(
        'La feature « ${feature.displayLabel} » est déjà close.',
      );
    }
    final closureId =
        'clo_${project.id}_${feature.id}_${feature.closures.length + 1}';
    final contracts = _contractsOf(project, feature, catalog);
    return FeatureClosurePreparation(
      closureId: closureId,
      project: project,
      feature: feature,
      items: _itemsOf(project, feature, catalog, contracts),
      contracts: contracts,
      openRequests: _openRequestsOf(project, feature, backlogs, closureId),
    );
  }

  /// Features livrées dans [domain], la plus récente en premier. Les jalons
  /// figés à la main n'ont pas d'origine et n'y figurent pas.
  static List<DomainDeliveredFeature> deliveredFeaturesOf(
    FunctionalDomain domain,
  ) {
    final snapshots = [
      for (final snapshot in domain.iterationSnapshots)
        if (snapshot.origin != null) snapshot,
    ]..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final byFeature = <(String, String), List<DomainIterationSnapshot>>{};
    for (final snapshot in snapshots) {
      final origin = snapshot.origin!;
      byFeature
          .putIfAbsent((origin.projectId, origin.featureId), () => [])
          .add(snapshot);
    }
    return [for (final group in byFeature.values) DomainDeliveredFeature(group)];
  }

  /// Refuse une décision incomplète ou incohérente.
  static void check(
    FeatureClosurePreparation preparation,
    FeatureClosureDecision decision,
  ) {
    final abandoned = decision.outcome == FeatureClosureOutcome.abandoned;
    if (abandoned && decision.note.trim().isEmpty) {
      throw const FeatureClosureException('Un abandon doit être motivé.');
    }
    final known = {for (final item in preparation.items) item.key};
    final undecided = known.difference(decision.verdicts.keys.toSet()).length;
    if (undecided > 0) {
      throw FeatureClosureException(
        undecided == 1
            ? 'Il reste 1 élément à confirmer.'
            : 'Il reste $undecided éléments à confirmer.',
      );
    }
    if (decision.verdicts.keys.any((key) => !known.contains(key))) {
      throw const FeatureClosureException(
        'La feature a changé depuis le constat : vérifiez les éléments.',
      );
    }
    final hasDelivered = decision.verdicts.values.contains(
      ClosureVerdict.delivered,
    );
    if (abandoned && hasDelivered) {
      throw const FeatureClosureException(
        'Une feature abandonnée ne peut pas contenir d’élément livré.',
      );
    }
    if (!abandoned && known.isEmpty) {
      throw const FeatureClosureException(
        'Cette feature n’a aucun contenu à livrer : spécifiez-la, '
        'abandonnez-la ou laissez-la ouverte.',
      );
    }
    if (!abandoned && !hasDelivered) {
      throw const FeatureClosureException(
        'Aucun élément n’est livré : abandonnez la feature ou laissez-la ouverte.',
      );
    }
    final accepted = decision.acceptedAlerts.toSet();
    final pending = preparation
        .alertsFor(decision.verdicts)
        .where((alert) => !accepted.contains(alert))
        .toList();
    if (pending.isNotEmpty) {
      throw FeatureClosureException(
        'Alerte à corriger ou à accepter : ${pending.first.message}',
      );
    }
    final open = {
      for (final entry in preparation.openRequests) entry.request.id,
    };
    if (decision.resolvedRequestIds.any((id) => !open.contains(id))) {
      throw const FeatureClosureException(
        'Une demande à résoudre n’est plus ouverte : vérifiez la liste.',
      );
    }
  }

  /// Demandes à créer pour les éléments reportés, avec un identifiant stable.
  static List<RunRequest> deferredRequests(
    FeatureClosurePreparation preparation,
    FeatureClosureDecision decision, {
    DateTime? now,
  }) {
    final project = preparation.project;
    final feature = preparation.feature;
    final deferred = [
      for (final item in preparation.items)
        if (decision.verdicts[item.key] == ClosureVerdict.deferred) item,
    ];
    if (deferred.isEmpty) return const <RunRequest>[];
    final at = (now ?? DateTime.now()).toUtc();

    RunRequest build(String suffix, String title, List<ClosureItem> items) {
      List<String> idsOf(ClosureArtifactKind kind) => [
        for (final item in items)
          if (item.kind == kind) item.id,
      ];
      return RunRequest(
        id: 'runreq_${preparation.closureId}_$suffix',
        code: '',
        title: title,
        description: [
          'Reporté à la clôture de ${feature.displayLabel} (${project.name}) :',
          for (final item in items)
            '- ${item.kind.label} ${item.displayLabel}',
        ].join('\n'),
        requester: decision.author,
        links: RunRequestLinks(
          projectId: project.id,
          initiativeId: project.initiativeOfFeature(feature.id)?.id,
          featureId: feature.id,
          requirementIds: idsOf(ClosureArtifactKind.requirement),
          businessRuleIds: idsOf(ClosureArtifactKind.businessRule),
          screenIds: idsOf(ClosureArtifactKind.screen),
        ),
        createdAt: at,
        updatedAt: at,
      );
    }

    if (decision.groupDeferred && deferred.length > 1) {
      return [
        build(
          'group',
          'Reste à livrer de ${feature.displayLabel} '
              '(${deferred.length} éléments)',
          deferred,
        ),
      ];
    }
    return [
      for (final item in deferred)
        build(
          '${item.kind.name}_${item.id}',
          'Reporté : ${item.displayLabel}',
          [item],
        ),
    ];
  }

  /// Vrai si [request] a été créée par la clôture [closureId], y compris lors
  /// d'une tentative interrompue.
  static bool isCreatedBy(RunRequest request, String closureId) =>
      request.id.startsWith('runreq_${closureId}_');

  /// Marque les contrats livrés et fige un jalon dans chaque domaine touché.
  ///
  /// Rejouée avec la même clôture, elle ne crée pas de second jalon : elle
  /// remet à jour le premier si le domaine a changé entre-temps.
  static ({DomainCatalog catalog, Map<String, String> snapshotIdsByDomain})
  applyToCatalog(
    DomainCatalog catalog,
    FeatureClosurePreparation preparation,
    FeatureClosureDecision decision, {
    DateTime? now,
  }) {
    if (decision.outcome == FeatureClosureOutcome.abandoned) {
      return (catalog: catalog, snapshotIdsByDomain: const <String, String>{});
    }
    final at = (now ?? DateTime.now()).toUtc();
    final feature = preparation.feature;
    final deliveredByDomain = <String, List<ClosureContract>>{};
    for (final contract in preparation.contracts) {
      final verdict = decision.verdicts[(
        kind: ClosureArtifactKind.businessObject,
        id: contract.objectId,
      )];
      if (verdict == ClosureVerdict.delivered) {
        deliveredByDomain.putIfAbsent(contract.domainId, () => []).add(contract);
      }
    }

    var next = catalog;
    final snapshotIds = <String, String>{};
    final snapshotId = 'snap_${preparation.closureId}';
    for (final MapEntry(key: domainId, value: delivered)
        in deliveredByDomain.entries) {
      var domain = next.domains.where((d) => d.id == domainId).firstOrNull;
      if (domain == null) continue;
      domain = _markDelivered(domain, delivered);

      final previous = domain.iterationSnapshots
          .where((s) => s.id == snapshotId)
          .firstOrNull;
      DomainIterationSnapshot capture(DateTime createdAt) =>
          DomainIterationSnapshot.capture(
            id: snapshotId,
            iterationNumber:
                previous?.iterationNumber ??
                domain!.iterationSnapshots.fold<int>(
                      0,
                      (max, s) => s.iterationNumber > max
                          ? s.iterationNumber
                          : max,
                    ) +
                    1,
            label: _truncate(
              '${preparation.project.name.trim()} — ${feature.displayLabel}',
              120,
            ),
            notes: _truncate(decision.note.trim(), 2000),
            createdAt: createdAt,
            domain: domain!,
            catalog: next.copyWith(
              domains: [
                for (final d in next.domains) d.id == domainId ? domain : d,
              ],
            ),
            origin: SnapshotOrigin(
              projectId: preparation.project.id,
              projectName: preparation.project.name,
              featureId: feature.id,
              featureCode: feature.code,
              featureName: feature.name,
              deliveredEntryIds: {
                for (final contract in delivered) contract.entryId,
              }.toList(),
            ),
          );
      var snapshot = capture(previous?.createdAt ?? at);
      if (previous != null && previous != snapshot) snapshot = capture(at);

      final activate =
          decision.activateBaselineByDomain[domainId] ??
          (snapshot.undeliveredArtifacts?.isEmpty ?? false);
      final snapshots = previous == null
          ? [...domain.iterationSnapshots, snapshot]
          : [
              for (final s in domain.iterationSnapshots)
                s.id == snapshotId ? snapshot : s,
            ];
      final updated = domain.copyWith(
        iterationSnapshots: snapshots,
        activeBaselineSnapshotId: activate
            ? snapshotId
            : domain.activeBaselineSnapshotId,
      );
      snapshotIds[domainId] = snapshotId;
      next = next.copyWith(
        domains: [
          for (final d in next.domains) d.id == domainId ? updated : d,
        ],
      );
    }
    if (next != catalog) next = next.copyWith(updatedAt: at);
    return (catalog: next, snapshotIdsByDomain: snapshotIds);
  }

  /// Construit le constat à enregistrer sur la feature.
  static FeatureClosureRecord buildRecord(
    FeatureClosurePreparation preparation,
    FeatureClosureDecision decision, {
    required Map<String, String> snapshotIdsByDomain,
    required List<String> createdRequestIds,
    DateTime? now,
  }) {
    final record = FeatureClosureRecord(
      id: preparation.closureId,
      outcome: decision.outcome,
      closedAt: now ?? DateTime.now(),
      author: decision.author.trim(),
      note: decision.note.trim(),
      entries: [
        for (final item in preparation.items)
          ClosureVerdictEntry(
            kind: item.kind,
            artifactId: item.id,
            code: item.code,
            label: item.label,
            verdict: decision.verdicts[item.key]!,
            evidence: decision.verdicts[item.key] == ClosureVerdict.delivered
                ? item.evidence
                : ClosureEvidence.none,
            evidenceDetail: item.evidenceDetail,
          ),
      ],
      acceptedAlerts: preparation.alertsFor(decision.verdicts),
      snapshotIdsByDomain: snapshotIdsByDomain,
      createdRequestIds: createdRequestIds,
      resolvedRequestIds: decision.resolvedRequestIds.toList()..sort(),
    );
    record.validate();
    return record;
  }

  // ---------------------------------------------------------------------------
  // Éléments et preuves
  // ---------------------------------------------------------------------------

  static List<ClosureItem> _itemsOf(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    DomainCatalog catalog,
    List<ClosureContract> contracts,
  ) {
    final tests = _FeatureTests(feature);
    final fresh = _freshlyDelivered(project, feature, catalog, contracts);

    ClosureItem item(
      ClosureArtifactKind kind,
      String id,
      String code,
      String label, {
      String contractDetail = '',
    }) {
      final results = tests.of(kind, id, code);
      final failed = results.where((r) => r == QaTestStatus.failed).length;
      final passed = results.where((r) => r == QaTestStatus.passed).length;
      final (evidence, detail) = switch (null) {
        // Un échec l'emporte sur toute preuve : à l'utilisateur de trancher.
        _ when failed > 0 => (
          ClosureEvidence.none,
          failed == 1 ? '1 test en échec' : '$failed tests en échec',
        ),
        _ when results.isNotEmpty && passed == results.length => (
          ClosureEvidence.testsPassed,
          passed == 1 ? '1 test réussi' : '$passed tests réussis',
        ),
        _ when contractDetail.isNotEmpty => (
          ClosureEvidence.contractDelivered,
          contractDetail,
        ),
        _
            when feature.implementationStates[id] ==
                ImplementationState.existing =>
          (ClosureEvidence.alreadyInPlace, ''),
        _ when results.isNotEmpty => (
          ClosureEvidence.none,
          '$passed test(s) réussi(s) sur ${results.length}',
        ),
        _ => (ClosureEvidence.none, ''),
      };
      return ClosureItem(
        kind: kind,
        id: id,
        code: code.trim(),
        label: label.trim().isEmpty ? id : label.trim(),
        evidence: evidence,
        evidenceDetail: detail,
        failedTestsCount: failed,
      );
    }

    final cdc = feature.cahierDesCharges;
    return [
      for (final r in cdc.functionalRequirements)
        item(ClosureArtifactKind.requirement, r.id, r.code, r.title),
      for (final r in cdc.nonFunctionalRequirements)
        item(ClosureArtifactKind.requirement, r.id, r.code, r.title),
      for (final rule in feature.businessRules)
        // Une règle désactivée n'est pas à livrer.
        if (rule.active)
          item(
            ClosureArtifactKind.businessRule,
            rule.id,
            rule.code,
            rule.title,
            contractDetail: _ruleContractDetail(rule, catalog, contracts, fresh),
          ),
      for (final object in feature.businessObjects)
        item(
          ClosureArtifactKind.businessObject,
          object.id,
          '',
          object.name,
          contractDetail: fresh.contains(object.id)
              ? contracts
                    .where((c) => c.objectId == object.id)
                    .map((c) => '${c.entryName} (${c.domainName})')
                    .join(', ')
              : '',
        ),
      for (final screen in feature.uxSpec.screens)
        item(ClosureArtifactKind.screen, screen.id, '', screen.name),
    ];
  }

  /// Objets dont tous les contrats sont livrés *pour cette feature*.
  ///
  /// L'étape « Livraison » n'est jamais rétrogradée : si elle était déjà acquise
  /// dans un jalon antérieur à la reprise de l'objet, ou si le contrat est
  /// partagé ou en écart, elle ne prouve rien.
  static Set<String> _freshlyDelivered(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    DomainCatalog catalog,
    List<ClosureContract> contracts,
  ) {
    bool isProof(ClosureContract contract) {
      if (!contract.isDelivered ||
          contract.sharedWith.isNotEmpty ||
          contract.driftSummary.isNotEmpty) {
        return false;
      }
      final domain = catalog.domains
          .where((d) => d.id == contract.domainId)
          .first;
      final origin = domain.contracts!.details[contract.entryId]?.specOrigin;
      if (origin == null || origin.projectId != project.id) return false;
      final promotedAt =
          origin.contributingFeatures
              .where((c) => c.featureId == feature.id)
              .firstOrNull
              ?.promotedAt ??
          origin.promotedAt;
      return !domain.iterationSnapshots.any(
        (s) =>
            s.createdAt.isBefore(promotedAt) &&
            s.models.containsKey(contract.entryId) &&
            s.undeliveredArtifacts != null &&
            !s.undeliveredArtifacts!.any(
              (a) =>
                  a.kind == SnapshotArtifactKind.model &&
                  a.id == contract.entryId,
            ),
      );
    }

    return {
      for (final object in feature.businessObjects)
        if (contracts.where((c) => c.objectId == object.id) case final linked
            when linked.isNotEmpty && linked.every(isProof))
          object.id,
    };
  }

  /// Contrats livrés qui portent [rule] à l'identique, ou vide.
  static String _ruleContractDetail(
    BusinessRuleSpec rule,
    DomainCatalog catalog,
    List<ClosureContract> contracts,
    Set<String> freshObjectIds,
  ) {
    bool isSame(BusinessRuleSpec other) =>
        (other.id == rule.id ||
            (rule.code.trim().isNotEmpty &&
                other.code.trim().toLowerCase() ==
                    rule.code.trim().toLowerCase())) &&
        other.title.trim() == rule.title.trim() &&
        other.condition.trim() == rule.condition.trim() &&
        other.effect.trim() == rule.effect.trim();
    return {
      for (final contract in contracts)
        if (freshObjectIds.contains(contract.objectId))
          for (final domain in catalog.domains)
            if (domain.id == contract.domainId)
              if (domain.contracts?.entryById(contract.entryId)
                  case final entry?)
                if (domain.contracts!.businessRulesFor(entry).any(isSame))
                  '${contract.entryName} (${contract.domainName})',
    }.join(', ');
  }

  // ---------------------------------------------------------------------------
  // Domaines
  // ---------------------------------------------------------------------------

  static List<ClosureContract> _contractsOf(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    DomainCatalog catalog,
  ) {
    // La dérive se mesure depuis la feature à clore, pas depuis celle affichée.
    final scoped = project.activeFeatureId == feature.id
        ? project
        : project.selectFeature(feature.id);
    final driftByDomain = <String, Map<String, ContractSpecDrift>>{};
    String driftOf(FunctionalDomain domain, String entryId) {
      final drifts = driftByDomain.putIfAbsent(
        domain.id,
        () => {
          for (final drift in SpecDesignDriftAnalyzer.analyzeDomain(
            project: scoped,
            domain: domain,
            catalog: catalog,
          ).contractDrifts)
            drift.entryId: drift,
        },
      );
      final drift = drifts[entryId];
      return drift != null && drift.hasDrift ? drift.summary : '';
    }

    return [
      for (final object in feature.businessObjects)
        for (final (domain, entryId) in _entriesOf(
          project,
          feature,
          object,
          catalog,
        ))
          _contractOf(
            project,
            feature,
            object,
            domain,
            entryId,
            driftOf(domain, entryId),
          ),
    ];
  }

  static ClosureContract _contractOf(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    BusinessObjectSpec object,
    FunctionalDomain domain,
    String entryId,
    String drift,
  ) {
    final contracts = domain.contracts!;
    final details = contracts.details[entryId] ?? ContractDetails.defaults;
    return ClosureContract(
      objectId: object.id,
      domainId: domain.id,
      domainName: domain.name,
      entryId: entryId,
      entryName: contracts.entryById(entryId)!.name,
      isDelivered:
          details.states[ContractStage.delivery] == ContractStatus.done,
      sharedWith: _otherContributor(project, feature, details.specOrigin),
      driftSummary: drift,
    );
  }

  /// Contrats de [object] : ceux que sa feature a promus, sinon l'unique contrat
  /// de même nom (l'origine est remplacée quand un autre projet le promeut).
  static List<(FunctionalDomain, String)> _entriesOf(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    BusinessObjectSpec object,
    DomainCatalog catalog,
  ) {
    final name = object.technicalName.trim().toLowerCase();
    final promoted = <(FunctionalDomain, String)>[];
    final sameName = <(FunctionalDomain, String)>[];
    for (final domain in catalog.domains) {
      final contracts = domain.contracts;
      if (contracts == null) continue;
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          final origin = contracts.details[entry.id]?.specOrigin;
          final hasName =
              DomainContracts.technicalNameOf(entry).trim().toLowerCase() ==
              name;
          final isOwnProject = origin != null && origin.projectId == project.id;
          final contributed =
              isOwnProject &&
              (origin.featureId.isEmpty ||
                  origin.featureId == feature.id ||
                  origin.contributingFeatures.any(
                    (c) => c.featureId == feature.id,
                  ));
          if (contributed && (origin.specObjectId == object.id || hasName)) {
            promoted.add((domain, entry.id));
          } else if (hasName) {
            sameName.add((domain, entry.id));
          }
        }
      }
    }
    if (promoted.isNotEmpty) return promoted;
    return sameName.length == 1 ? sameName : const [];
  }

  static String _otherContributor(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    SpecOriginBaseline? origin,
  ) {
    if (origin == null) return '';
    if (origin.projectId != project.id) {
      return origin.projectName.trim().isEmpty
          ? 'un autre projet'
          : 'le projet « ${origin.projectName.trim()} »';
    }
    final others = <String>{
      if (origin.featureId.isNotEmpty) origin.featureId,
      for (final c in origin.contributingFeatures) c.featureId,
    }..remove(feature.id);
    for (final id in others) {
      final other = project.featureById(id);
      if (other != null && other.status.isOpen) return other.displayLabel;
    }
    return '';
  }

  static FunctionalDomain _markDelivered(
    FunctionalDomain domain,
    List<ClosureContract> delivered,
  ) {
    var contracts = domain.contracts;
    if (contracts == null) return domain;
    for (final contract in delivered) {
      if (contract.sharedWith.isNotEmpty) continue;
      final entry = contracts!.entryById(contract.entryId);
      if (entry == null) continue;
      final details = contracts.details[entry.id] ?? ContractDetails.defaults;
      if (details.states[ContractStage.delivery] == ContractStatus.done) {
        continue;
      }
      contracts = contracts.edit(
        entry,
        entry.type,
        details.copyWith(
          states: {
            ...details.states,
            ContractStage.delivery: ContractStatus.done,
          },
        ),
      );
    }
    return identical(contracts, domain.contracts)
        ? domain
        : domain.copyWith(contracts: contracts);
  }

  // ---------------------------------------------------------------------------
  // Demandes
  // ---------------------------------------------------------------------------

  static List<ClosureOpenRequest> _openRequestsOf(
    SpecForgeProject project,
    SpecFeatureSpec feature,
    List<ClosureBacklog> backlogs,
    String closureId,
  ) {
    final isLast = !project.initiatives.any(
      (initiative) =>
          !initiative.status.isExcluded &&
          initiative.features.any((f) => f.id != feature.id && f.status.isOpen),
    );
    final result = <ClosureOpenRequest>[];
    for (final backlog in backlogs) {
      for (final request in backlog.catalog.requests) {
        if (!request.status.isOpen || isCreatedBy(request, closureId)) continue;
        final projectId = request.links.projectId?.trim() ?? '';
        final featureId = request.links.featureId?.trim() ?? '';
        final isOwn =
            featureId == feature.id &&
            // L'identifiant de la feature initiale est le même dans tous les
            // projets : seul, il ne désigne rien.
            (projectId == project.id ||
                (projectId.isEmpty &&
                    featureId != SpecFeatureSpec.defaultFeatureId));
        final isProjectWide =
            isLast && featureId.isEmpty && projectId == project.id;
        if (isOwn || isProjectWide) {
          result.add((
            scope: backlog.scope,
            backlogId: backlog.backlogId,
            request: request,
            isProjectWide: isProjectWide,
          ));
        }
      }
    }
    return result;
  }

  static String _truncate(String text, int max) => text.length <= max
      ? text
      : '${String.fromCharCodes(text.runes.take(max ~/ 2 - 1))}…';
}

/// Résultats des tests de la feature, par élément cité.
class _FeatureTests {
  _FeatureTests(this.feature);

  final SpecFeatureSpec feature;

  /// Dernier résultat de chaque test lié (`null` s'il n'a jamais été lancé).
  List<QaTestStatus?> of(ClosureArtifactKind kind, String id, String code) {
    final wanted = {id.trim(), if (code.trim().isNotEmpty) code.trim()}
        .map((ref) => ref.toLowerCase())
        .toSet();
    bool cites(List<String> refs) =>
        refs.any((ref) => wanted.contains(ref.trim().toLowerCase()));
    final qa = feature.qaSpec;
    return [
      for (final gherkin in qa.features)
        for (final scenario in gherkin.scenarios)
          if (switch (kind) {
            ClosureArtifactKind.requirement => cites(scenario.requirementIds),
            ClosureArtifactKind.businessRule => cites(scenario.businessRuleIds),
            ClosureArtifactKind.screen => cites(scenario.screenIds),
            ClosureArtifactKind.businessObject => false,
          })
            qa.testRuns[scenario.id]?.status,
      for (final suite in qa.tddSuites)
        for (final testCase in suite.cases)
          if (switch (kind) {
            ClosureArtifactKind.requirement => cites(testCase.requirementIds),
            ClosureArtifactKind.businessRule => cites(testCase.businessRuleIds),
            ClosureArtifactKind.screen => cites(testCase.screenIds),
            ClosureArtifactKind.businessObject => cites([suite.targetObjectId]),
          })
            qa
                .testRuns[QaTestReportImporter.caseKey(suite.id, testCase.id)]
                ?.status,
    ];
  }
}

/// Persistance locale multi-projets adaptée à Git pour `super_spec_forge` ([SpecProjectStore]).
///
/// Chaque projet est persisté sous `<rootDirectory>/projects/<dossier-stable>/` :
/// - `project.json` : métadonnées légères du projet ;
/// - `spec/*.json` : domaines (lexique, cadrage, cahier des charges, préférences, cohérence) ;
/// - `spec/event_storming/<slug>.es.yaml` : 1 fichier Event Storming DSL v1.0 par Bounded Context (+ `es-dsl.schema.json` et `_order.json`) ;
/// - `spec/business_objects/<slug>.json` : 1 fichier par objet métier (+ `_order.json`) ;
/// - `spec/business_rules/<slug>.json` : 1 fichier par règle de gestion (+ `_order.json`) ;
/// - `ux/navigation.json` : étape UX courante, architecture de navigation et thème visuel ;
/// - `ux/coherence_issues.json` : diagnostics de cohérence Métier↔UX ;
/// - `ux/journeys/<slug>.json` : 1 fichier par parcours utilisateur (+ `_order.json`) ;
/// - `ux/screens/<slug>.json` : 1 fichier par écran UX (+ `_order.json`) ;
/// - `qa/meta.json` : étape QA courante et langue des mots-clés Gherkin ;
/// - `qa/coherence_issues.json` : diagnostics de couverture 360° et cohérence Métier+UX↔QA ;
/// - `qa/step_catalog.json` : catalogue des étapes BDD réutilisables ;
/// - `qa/test_runs.json` : derniers résultats des tests BDD et TDD ;
/// - `qa/fixtures/<slug>.json` : 1 fichier par jeu d'essai QA (+ `_order.json`) ;
/// - `qa/features/<slug>.json` : 1 fichier par fonctionnalité Gherkin BDD (+ `_order.json`) ;
/// - `qa/tdd_suites/<slug>.json` : 1 fichier par suite de tests TDD (+ `_order.json`) ;
/// - `cost/assumptions.json` : étape Coûts courante, devise, TJM, calibres T-shirt, ratios transverses, gains IA et notes d'hypothèses ;
/// - `cost/coherence_issues.json` : diagnostics de cohérence financière et couverture WBS/Run/Risques ;
/// - `cost/wbs/<slug>.json` : 1 fichier par lot de travaux Build WBS (+ `_order.json`) ;
/// - `cost/run/<slug>.json` : 1 fichier par poste récurrent d'exploitation Run / OPEX (+ `_order.json`) ;
/// - `cost/risks/<slug>.json` : 1 fichier par risque budgétaire EMV (+ `_order.json`) ;
/// - `chats/*.json` : historique des conversations par étape (`stage_*.json`, `ux_*.json`, `qa_*.json`, `cost_*.json`) et chat global ;
/// - `attachments/*` : contenu texte ou binaire des pièces jointes externalisées.
///
/// L'état local machine (dernier projet actif) est stocké dans
/// `<rootDirectory>/.local/state.json` (ignoré par Git).
library;

import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/cost/cost_coherence_issue.dart';
import '../models/cost/cost_forge_spec.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/cost/cost_risk_item_spec.dart';
import '../models/cost/cost_run_item_spec.dart';
import '../models/cost/cost_wbs_item_spec.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/feature_closure.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/impact_analysis_spec.dart';
import '../models/implementation_state.dart';
import '../models/qa/bdd_step_catalog_entry.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_coherence_issue.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/qa_forge_spec.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/qa/qa_test_run.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_brief_index.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/project_audit_spec.dart';
import '../models/spec_feature_handoff.dart';
import '../models/spec_initiative.dart';
import '../models/spec_screens_scope.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_stage_chat.dart';
import '../models/spec_vision.dart';
import '../models/ux/ux_coherence_issue.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_forge_spec.dart';
import '../models/ux/ux_forge_stage.dart';
import '../models/ux/ux_journey_spec.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import 'brief_document_structure_extractor.dart';
import 'exporters/event_storming_dsl_codec.dart';
import 'spec_storage_slug.dart';
import 'spec_store_load_guard.dart';
import 'spec_workspace_store.dart';

/// Métadonnées légères d'un projet sauvegardé sur disque.
@immutable
class SpecProjectSummary {
  /// Construit un résumé de projet.
  const SpecProjectSummary({
    required this.id,
    required this.name,
    required this.initialIdea,
    required this.currentStage,
    this.createdAt,
    required this.updatedAt,
    required this.objectCount,
    required this.ruleCount,
    this.exampleMapCount = 0,
    this.journeyCount = 0,
    this.screenCount = 0,
    this.currentUxStage = UxForgeStage.userJourneys,
    this.featureCount = 0,
    this.tddCaseCount = 0,
    this.currentQaStage = QaForgeStage.testFixtures,
    this.wbsItemCount = 0,
    this.runItemCount = 0,
    this.currentCostStage = CostForgeStage.rateCardAssumptions,
    this.initiativeCount = 1,
    this.specFeatureCount = 1,
    this.activeFeatureName = SpecFeatureSpec.defaultFeatureName,
    this.impactedDomainIds = const <String>[],
    this.folderName,
    this.isClosed = false,
  });

  /// Identifiant unique du projet.
  final String id;

  /// Nom du projet.
  final String name;

  /// Idée initiale.
  final String initialIdea;

  /// Étape active lors de la dernière sauvegarde.
  final SpecForgeStage currentStage;

  /// Date de création du projet (optionnelle pour les anciens résumés).
  final DateTime? createdAt;

  /// Date de dernière modification.
  final DateTime updatedAt;

  /// Nombre d'objets métiers modélisés.
  final int objectCount;

  /// Nombre de règles de gestion formalisées.
  final int ruleCount;

  /// Nombre de tableaux d'Example Mapping formalisés.
  final int exampleMapCount;

  /// Nombre de parcours utilisateurs UX formalisés.
  final int journeyCount;

  /// Nombre d'écrans UX modélisés.
  final int screenCount;

  /// Étape UX active lors de la dernière sauvegarde.
  final UxForgeStage currentUxStage;

  /// Nombre de fonctionnalités Gherkin BDD formalisées.
  final int featureCount;

  /// Nombre total de cas de tests TDD cumulés.
  final int tddCaseCount;

  /// Étape QA active lors de la dernière sauvegarde.
  final QaForgeStage currentQaStage;

  /// Nombre de lots de travaux Build WBS chiffrés.
  final int wbsItemCount;

  /// Nombre de postes récurrents d'exploitation Run / OPEX.
  final int runItemCount;

  /// Étape Coûts active lors de la dernière sauvegarde.
  final CostForgeStage currentCostStage;

  /// Nombre d'initiatives définies dans le portefeuille du projet.
  final int initiativeCount;

  /// Nombre total de features de spécification dans le portefeuille du projet.
  final int specFeatureCount;

  /// Nom de la feature active du projet.
  final String activeFeatureName;

  /// Identifiants des domaines fonctionnels impactés ou synchronisés par ce projet.
  final List<String> impactedDomainIds;

  /// Nom du dossier stable sous `projects/`, si disponible sur disque.
  final String? folderName;

  /// Vrai si toutes les features du projet sont closes.
  final bool isClosed;
}

/// Magasin disque persistant les projets [SpecForgeProject] en fichiers JSON
/// modulaires et découpés par entité pour faciliter le suivi Git.
class SpecProjectStore {
  /// Crée un store ancré sur [rootDirectory] (ou `~/.super_spec_forge` par défaut).
  SpecProjectStore([Directory? rootDirectory])
    : rootDirectory = rootDirectory ?? defaultRootDirectory();

  /// Identifiant de format du manifeste projet (`project.json`).
  static const String manifestFormat = 'super_spec_forge.project_manifest';

  /// Identifiant de format historique d'un projet complet mono-fichier.
  static const String legacyProjectFormat = 'super_spec_forge.project';

  /// Identifiant de format d'un fichier objet métier unitaire.
  static const String businessObjectFormat = 'super_spec_forge.business_object';

  /// Identifiant de format d'un fichier tableau d'Example Mapping unitaire.
  static const String exampleMapFormat = 'super_spec_forge.example_map';

  /// Identifiant de format d'un fichier règle de gestion unitaire.
  static const String businessRuleFormat = 'super_spec_forge.business_rule';

  /// Identifiant de format de la navigation et de l'étape UX (`ux/navigation.json`).
  static const String uxNavigationFormat = 'super_spec_forge.ux_navigation';

  /// Identifiant de format des diagnostics de cohérence UX (`ux/coherence_issues.json`).
  static const String uxCoherenceIssuesFormat =
      'super_spec_forge.ux_coherence_issues';

  /// Identifiant de format d'un fichier parcours utilisateur UX unitaire (`ux/journeys/*.json`).
  static const String uxJourneyFormat = 'super_spec_forge.ux_journey';

  /// Identifiant de format d'un fichier écran UX unitaire (`ux/screens/*.json`).
  static const String uxScreenFormat = 'super_spec_forge.ux_screen';

  /// Identifiant de format d'un fichier document UX A4 unitaire (`ux/documents/*.json`).
  static const String uxDocumentFormat = 'super_spec_forge.ux_document';

  /// Identifiant de format d'un fichier de conversation d'étape UX (`chats/ux_*.json`).
  static const String uxStageChatFormat = 'super_spec_forge.ux_stage_chat';

  /// Identifiant de format des métadonnées QA (`qa/meta.json`).
  static const String qaMetaFormat = 'super_spec_forge.qa_meta';

  /// Identifiant de format des diagnostics de cohérence QA (`qa/coherence_issues.json`).
  static const String qaCoherenceIssuesFormat =
      'super_spec_forge.qa_coherence_issues';

  /// Identifiant de format du catalogue d'étapes BDD (`qa/step_catalog.json`).
  static const String qaStepCatalogFormat = 'super_spec_forge.qa_step_catalog';

  /// Identifiant de format des résultats de tests (`qa/test_runs.json`).
  static const String qaTestRunsFormat = 'super_spec_forge.qa_test_runs';

  /// Identifiant de format d'un fichier jeu d'essai QA unitaire (`qa/fixtures/*.json`).
  static const String qaFixtureFormat = 'super_spec_forge.qa_fixture';

  /// Identifiant de format d'un fichier fonctionnalité Gherkin unitaire (`qa/features/*.json`).
  static const String qaFeatureFormat = 'super_spec_forge.qa_feature';

  /// Identifiant de format d'un fichier suite TDD unitaire (`qa/tdd_suites/*.json`).
  static const String qaTddSuiteFormat = 'super_spec_forge.qa_tdd_suite';

  /// Identifiant de format d'un fichier de conversation d'étape QA (`chats/qa_*.json`).
  static const String qaStageChatFormat = 'super_spec_forge.qa_stage_chat';

  /// Identifiant de format des hypothèses et TJM Coûts (`cost/assumptions.json`).
  static const String costAssumptionsFormat =
      'super_spec_forge.cost_assumptions';

  /// Identifiant de format des diagnostics de cohérence Coûts (`cost/coherence_issues.json`).
  static const String costCoherenceIssuesFormat =
      'super_spec_forge.cost_coherence_issues';

  /// Identifiant de format d'un fichier lot Build WBS unitaire (`cost/wbs/*.json`).
  static const String costWbsItemFormat = 'super_spec_forge.cost_wbs_item';

  /// Identifiant de format d'un fichier poste Run / OPEX unitaire (`cost/run/*.json`).
  static const String costRunItemFormat = 'super_spec_forge.cost_run_item';

  /// Identifiant de format d'un fichier risque budgétaire unitaire (`cost/risks/*.json`).
  static const String costRiskItemFormat = 'super_spec_forge.cost_risk_item';

  /// Identifiant de format d'un fichier de conversation d'étape Coûts (`chats/cost_*.json`).
  static const String costStageChatFormat = 'super_spec_forge.cost_stage_chat';

  /// Identifiant de format d'un fichier d'initiative (`initiatives/<slug>/initiative.json`).
  static const String initiativeFormat = 'super_spec_forge.initiative';

  /// Identifiant de format d'un fichier de feature (`initiatives/<init>/features/<feat>/feature.json`).
  static const String specFeatureFormat = 'super_spec_forge.spec_feature';

  /// Identifiant de format des empreintes de synchronisation d'objets métiers (`spec/object_sync_baselines.json`).
  static const String objectSyncBaselinesFormat =
      'super_spec_forge.object_sync_baselines';

  /// Identifiant de format du chat IA de découpage produit (`chats/portfolio_chat.json`).
  static const String portfolioChatFormat = 'super_spec_forge.portfolio_chat';

  /// Identifiant de format du manifeste des documents de brief et de leur index (`spec/brief_documents.json`).
  static const String briefDocumentsFormat = 'super_spec_forge.brief_documents';

  /// Identifiant de format d'un fichier d'ordre `_order.json`.
  static const String orderFormat = 'super_spec_forge.order';

  /// Version courante du format par dossier.
  static const int storageVersion = 4;

  static final RegExp _safeStorageFileRegex = RegExp(r'^[A-Za-z0-9._-]+$');

  /// Dossier racine du workspace.
  final Directory rootDirectory;

  final Map<String, SpecForgeProject> _persistedSnapshots =
      <String, SpecForgeProject>{};
  final Map<String, Directory> _projectDirsById = <String, Directory>{};
  final Map<String, Directory> _pendingProjectDirs = <String, Directory>{};
  List<SpecStorageLoadFailure> _unreadableProjects =
      const <SpecStorageLoadFailure>[];

  /// Projets illisibles relevés par le dernier [listProjects].
  List<SpecStorageLoadFailure> get unreadableProjects => _unreadableProjects;

  /// Allocation de dossier en cours, ou `null`. Pas de futur déjà terminé par
  /// défaut : il resterait lié à la zone du constructeur et bloquerait un appel
  /// fait depuis une autre zone (`runAsync` d'un test de widget).
  Future<void>? _projectAllocationQueue;
  final Map<String, Future<void>> _writeQueues = <String, Future<void>>{};
  String? _cachedLastActiveProjectId;
  int _tmpCounter = 0;
  _SaveExecutionOptions? _activeSaveOptions;

  /// Seuil minimal de features au-delà duquel [saveProject] déporte
  /// l'encodage JSON et les écritures disque dans un [Isolate] dédié.
  static const int _isolateSaveFeatureThreshold = 3;

  /// Nombre maximal d'écritures de fichiers simultanées pendant une sauvegarde.
  static const int _fileWriteConcurrency = 16;

  /// Dossier par défaut sous le répertoire utilisateur (`~/.super_spec_forge`).
  static Directory defaultRootDirectory() =>
      SpecWorkspaceStore.defaultRootDirectory();

  Directory get _projectsDir =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}projects');

  Directory get _localStateDir =>
      Directory('${rootDirectory.path}${Platform.pathSeparator}.local');

  File get _localStateFile =>
      File('${_localStateDir.path}${Platform.pathSeparator}state.json');

  File _projectManifestFile(Directory projectDir) =>
      File('${projectDir.path}${Platform.pathSeparator}project.json');

  Directory _specDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}spec');

  Directory _eventStormingDir(Directory projectDir) => Directory(
    '${_specDir(projectDir).path}${Platform.pathSeparator}event_storming',
  );

  Directory _businessObjectsDir(Directory projectDir) => Directory(
    '${_specDir(projectDir).path}${Platform.pathSeparator}business_objects',
  );

  Directory _exampleMapsDir(Directory projectDir) => Directory(
    '${_specDir(projectDir).path}${Platform.pathSeparator}example_maps',
  );

  Directory _businessRulesDir(Directory projectDir) => Directory(
    '${_specDir(projectDir).path}${Platform.pathSeparator}business_rules',
  );

  Directory _uxDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}ux');

  File _uxNavigationFile(Directory projectDir) => File(
    '${_uxDir(projectDir).path}${Platform.pathSeparator}navigation.json',
  );

  File _uxCoherenceIssuesFile(Directory projectDir) => File(
    '${_uxDir(projectDir).path}${Platform.pathSeparator}coherence_issues.json',
  );

  Directory _uxJourneysDir(Directory projectDir) =>
      Directory('${_uxDir(projectDir).path}${Platform.pathSeparator}journeys');

  Directory _uxScreensDir(Directory projectDir) =>
      Directory('${_uxDir(projectDir).path}${Platform.pathSeparator}screens');

  Directory _uxDocumentsDir(Directory projectDir) =>
      Directory('${_uxDir(projectDir).path}${Platform.pathSeparator}documents');

  Directory _qaDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}qa');

  File _qaMetaFile(Directory projectDir) =>
      File('${_qaDir(projectDir).path}${Platform.pathSeparator}meta.json');

  File _qaCoherenceIssuesFile(Directory projectDir) => File(
    '${_qaDir(projectDir).path}${Platform.pathSeparator}coherence_issues.json',
  );

  File _qaStepCatalogFile(Directory projectDir) => File(
    '${_qaDir(projectDir).path}${Platform.pathSeparator}step_catalog.json',
  );

  File _qaTestRunsFile(Directory projectDir) => File(
    '${_qaDir(projectDir).path}${Platform.pathSeparator}test_runs.json',
  );

  Directory _qaFixturesDir(Directory projectDir) =>
      Directory('${_qaDir(projectDir).path}${Platform.pathSeparator}fixtures');

  Directory _qaFeaturesDir(Directory projectDir) =>
      Directory('${_qaDir(projectDir).path}${Platform.pathSeparator}features');

  Directory _qaTddSuitesDir(Directory projectDir) => Directory(
    '${_qaDir(projectDir).path}${Platform.pathSeparator}tdd_suites',
  );

  Directory _costDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}cost');

  File _costAssumptionsFile(Directory projectDir) => File(
    '${_costDir(projectDir).path}${Platform.pathSeparator}assumptions.json',
  );

  File _costCoherenceIssuesFile(Directory projectDir) => File(
    '${_costDir(projectDir).path}${Platform.pathSeparator}coherence_issues.json',
  );

  Directory _costWbsDir(Directory projectDir) =>
      Directory('${_costDir(projectDir).path}${Platform.pathSeparator}wbs');

  Directory _costRunDir(Directory projectDir) =>
      Directory('${_costDir(projectDir).path}${Platform.pathSeparator}run');

  Directory _costRisksDir(Directory projectDir) =>
      Directory('${_costDir(projectDir).path}${Platform.pathSeparator}risks');

  Directory _projectCostDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}project_cost');

  File _projectCostAssumptionsFile(Directory projectDir) => File(
    '${_projectCostDir(projectDir).path}${Platform.pathSeparator}assumptions.json',
  );

  File _projectCostCoherenceIssuesFile(Directory projectDir) => File(
    '${_projectCostDir(projectDir).path}${Platform.pathSeparator}coherence_issues.json',
  );

  Directory _projectCostWbsDir(Directory projectDir) => Directory(
    '${_projectCostDir(projectDir).path}${Platform.pathSeparator}wbs',
  );

  Directory _projectCostRunDir(Directory projectDir) => Directory(
    '${_projectCostDir(projectDir).path}${Platform.pathSeparator}run',
  );

  Directory _projectCostRisksDir(Directory projectDir) => Directory(
    '${_projectCostDir(projectDir).path}${Platform.pathSeparator}risks',
  );

  Directory _chatsDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}chats');

  Directory _attachmentsDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}attachments');

  File _lexiconFile(Directory projectDir) =>
      File('${_specDir(projectDir).path}${Platform.pathSeparator}lexicon.json');

  File _briefDocumentsFile(Directory projectDir) => File(
    '${_specDir(projectDir).path}${Platform.pathSeparator}brief_documents.json',
  );

  File _visionFile(Directory projectDir) =>
      File('${_specDir(projectDir).path}${Platform.pathSeparator}vision.json');

  File _cahierDesChargesFile(Directory projectDir) => File(
    '${_specDir(projectDir).path}${Platform.pathSeparator}cahier_des_charges.json',
  );

  File _impactAnalysisFile(Directory projectDir) => File(
    '${_specDir(projectDir).path}${Platform.pathSeparator}impact_analysis.json',
  );

  File _modelPreferencesFile(Directory projectDir) => File(
    '${_specDir(projectDir).path}${Platform.pathSeparator}model_preferences.json',
  );

  File _coherenceIssuesFile(Directory projectDir) => File(
    '${_specDir(projectDir).path}${Platform.pathSeparator}coherence_issues.json',
  );

  File _objectSyncBaselinesFile(Directory projectDir) => File(
    '${_specDir(projectDir).path}${Platform.pathSeparator}object_sync_baselines.json',
  );

  File _stageChatFile(Directory projectDir, SpecForgeStage stage) => File(
    '${_chatsDir(projectDir).path}${Platform.pathSeparator}stage_${stage.name}.json',
  );

  File _uxStageChatFile(Directory projectDir, UxForgeStage stage) => File(
    '${_chatsDir(projectDir).path}${Platform.pathSeparator}ux_${stage.name}.json',
  );

  File _qaStageChatFile(Directory projectDir, QaForgeStage stage) => File(
    '${_chatsDir(projectDir).path}${Platform.pathSeparator}qa_${stage.name}.json',
  );

  File _costStageChatFile(Directory projectDir, CostForgeStage stage) => File(
    '${_chatsDir(projectDir).path}${Platform.pathSeparator}cost_${stage.name}.json',
  );

  File _projectCostStageChatFile(Directory projectDir, CostForgeStage stage) =>
      File(
        '${_chatsDir(projectDir).path}${Platform.pathSeparator}project_cost_${stage.name}.json',
      );

  File _globalChatFile(Directory projectDir) => File(
    '${_chatsDir(projectDir).path}${Platform.pathSeparator}global_chat.json',
  );

  File _portfolioChatFile(Directory projectDir) => File(
    '${_chatsDir(projectDir).path}${Platform.pathSeparator}portfolio_chat.json',
  );

  Directory _initiativesDir(Directory projectDir) =>
      Directory('${projectDir.path}${Platform.pathSeparator}initiatives');

  File _initiativeMetaFile(Directory initDir) =>
      File('${initDir.path}${Platform.pathSeparator}initiative.json');

  Directory _initiativeFeaturesDir(Directory initDir) =>
      Directory('${initDir.path}${Platform.pathSeparator}features');

  File _featureMetaFile(Directory featDir) =>
      File('${featDir.path}${Platform.pathSeparator}feature.json');

  Future<T> _enqueueProjectOp<T>(
    String projectId,
    Future<T> Function() action,
  ) {
    final prev = _writeQueues[projectId] ?? Future<void>.value();
    final completer = Completer<void>();
    final next = prev.catchError((_) {}).then((_) => action());
    _writeQueues[projectId] = completer.future;
    return next.whenComplete(() {
      if (!completer.isCompleted) {
        completer.complete();
      }
      if (identical(_writeQueues[projectId], completer.future)) {
        _writeQueues.remove(projectId);
      }
    });
  }

  Future<Directory?> _findExistingProjectDir(String projectId) async {
    final cached = _projectDirsById[projectId];
    if (cached != null && await _projectManifestFile(cached).exists()) {
      try {
        final raw = jsonDecode(
          await _projectManifestFile(cached).readAsString(),
        );
        if (raw is Map && (raw['id'] as String?)?.trim() == projectId) {
          return cached;
        }
      } catch (_) {}
      _projectDirsById.remove(projectId);
    }
    if (!await _projectsDir.exists()) return null;
    final directDir = Directory(
      '${_projectsDir.path}${Platform.pathSeparator}${SpecStorageSlug.safeTechnicalFolderName(projectId)}',
    );
    final directManifest = _projectManifestFile(directDir);
    if (await directManifest.exists()) {
      try {
        final raw = jsonDecode(await directManifest.readAsString());
        if (raw is Map && (raw['id'] as String?)?.trim() == projectId) {
          _projectDirsById[projectId] = directDir;
          return directDir;
        }
      } catch (_) {}
    }
    await for (final entity in _projectsDir.list(followLinks: false)) {
      if (entity is! Directory) continue;
      final manifest = _projectManifestFile(entity);
      if (!await manifest.exists()) continue;
      try {
        final raw = jsonDecode(await manifest.readAsString());
        if (raw is Map && (raw['id'] as String?)?.trim() == projectId) {
          _projectDirsById[projectId] = entity;
          return entity;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<File?> _findLegacyProjectFile(String projectId) async {
    if (!await _projectsDir.exists()) return null;
    await for (final entity in _projectsDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.') || !name.toLowerCase().endsWith('.json')) {
        continue;
      }
      try {
        final raw = jsonDecode(await entity.readAsString());
        if (raw is Map && (raw['id'] as String?)?.trim() == projectId) {
          return entity;
        }
      } catch (_) {}
    }
    return null;
  }

  Future<Set<UxForgeStage>> _findExistingUxChatStages(
    Directory projectDir,
  ) async {
    final chatsDir = _chatsDir(projectDir);
    if (!await chatsDir.exists()) return const <UxForgeStage>{};
    final checks = await Future.wait<bool>([
      for (final stage in UxForgeStage.values)
        _uxStageChatFile(projectDir, stage).exists(),
    ]);
    return <UxForgeStage>{
      for (var i = 0; i < UxForgeStage.values.length; i++)
        if (checks[i]) UxForgeStage.values[i],
    };
  }

  Future<Set<QaForgeStage>> _findExistingQaChatStages(
    Directory projectDir,
  ) async {
    final chatsDir = _chatsDir(projectDir);
    if (!await chatsDir.exists()) return const <QaForgeStage>{};
    final checks = await Future.wait<bool>([
      for (final stage in QaForgeStage.values)
        _qaStageChatFile(projectDir, stage).exists(),
    ]);
    return <QaForgeStage>{
      for (var i = 0; i < QaForgeStage.values.length; i++)
        if (checks[i]) QaForgeStage.values[i],
    };
  }

  Future<Set<CostForgeStage>> _findExistingCostChatStages(
    Directory projectDir,
  ) async {
    final chatsDir = _chatsDir(projectDir);
    if (!await chatsDir.exists()) return const <CostForgeStage>{};
    final checks = await Future.wait<bool>([
      for (final stage in CostForgeStage.values)
        _costStageChatFile(projectDir, stage).exists(),
    ]);
    return <CostForgeStage>{
      for (var i = 0; i < CostForgeStage.values.length; i++)
        if (checks[i]) CostForgeStage.values[i],
    };
  }

  Future<Directory> _resolveOrAllocateProjectDir(
    SpecForgeProject project,
  ) async {
    final previous = _projectAllocationQueue;
    final done = Completer<void>();
    _projectAllocationQueue = done.future;
    if (previous != null) await previous;
    try {
      final paths = await SpecStoragePaths.folders(
        _projectsDir,
        'project.json',
        formats: const {manifestFormat, legacyProjectFormat},
        // Un autre projet abîmé ne doit pas bloquer celui-ci.
        canIgnoreUnreadable: (folder, content) =>
            _projectDirsById[project.id]?.path != folder.path &&
            !content.contains(project.id) &&
            !SpecStorageIo.fileNameOf(folder.path).endsWith(
              '--${SpecStorageSlug.shortSuffixFromId(project.id)}',
            ),
      );
      final names = paths.assign(
        [project],
        idFor: (p) => p.id,
        baseFor: (p) =>
            '${SpecStorageSlug.slugify(p.name, fallback: 'project')}'
            '--${SpecStorageSlug.shortSuffixFromId(p.id)}',
        reserved: _pendingProjectDirs.values.map(
          (dir) => SpecStorageIo.fileNameOf(dir.path),
        ),
      );
      final dir = Directory(
        '${_projectsDir.path}${Platform.pathSeparator}${names.keys.single}',
      );
      _projectDirsById[project.id] = dir;
      if (paths.existingName(project.id) == null) {
        _pendingProjectDirs[project.id] = dir;
      }
      return dir;
    } finally {
      if (identical(_projectAllocationQueue, done.future)) {
        _projectAllocationQueue = null;
      }
      done.complete();
    }
  }

  static bool _sameInitiativeRefs(
    List<SpecInitiative> a,
    List<SpecInitiative> b,
  ) {
    if (identical(a, b)) return true;
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }

  /// Sauvegarde incrémentalement et atomiquement les fichiers modifiés de [project],
  /// puis mémorise [project] comme dernier projet actif dans `.local/state.json`.
  Future<void> saveProject(SpecForgeProject project) {
    final prevSnapshot = _persistedSnapshots[project.id];
    final canSkipDeepValidation =
        prevSnapshot != null &&
        _sameInitiativeRefs(prevSnapshot.initiatives, project.initiatives) &&
        identical(prevSnapshot.lexicon, project.lexicon) &&
        identical(
          prevSnapshot.businessObjectModelPreferences,
          project.businessObjectModelPreferences,
        ) &&
        identical(prevSnapshot.projectAudit, project.projectAudit) &&
        identical(prevSnapshot.projectCostSpec, project.projectCostSpec);
    if (canSkipDeepValidation) {
      if (project.id.trim().isEmpty ||
          project.name.trim().isEmpty ||
          project.initialIdea.trim().isEmpty ||
          project.featureById(project.activeFeatureId) == null) {
        project.validate();
      }
    } else {
      project.validate();
    }
    return _enqueueProjectOp(project.id, () async {
      final projectDir = await _resolveOrAllocateProjectDir(project);
      try {
        await _saveResolvedProject(project, projectDir);
      } finally {
        _pendingProjectDirs.remove(project.id);
      }
    });
  }

  Future<void> _saveResolvedProject(
    SpecForgeProject project,
    Directory projectDir,
  ) async {
    final prev = _persistedSnapshots[project.id];

    final changedFeatures = _countChangedFeatures(prev, project);
    final useIsolate =
        project.totalFeatureCount >= _isolateSaveFeatureThreshold &&
        changedFeatures >= _isolateSaveFeatureThreshold;

    if (useIsolate) {
      await _saveProjectInIsolate(
        rootPath: rootDirectory.path,
        projectDirPath: projectDir.path,
        project: project,
        prev: prev,
        bulkMode: true,
      );
    } else {
      await _saveProjectToDir(
        projectDir: projectDir,
        project: project,
        prev: prev,
        bulkMode: changedFeatures >= _isolateSaveFeatureThreshold,
      );
    }

    if (prev == null) {
      final legacyFile = await _findLegacyProjectFile(project.id);
      if (legacyFile != null && await legacyFile.exists()) {
        await legacyFile.delete();
      }
    }
    _persistedSnapshots[project.id] = project;
    await setLastActiveProjectId(project.id);
  }

  static int _countChangedFeatures(
    SpecForgeProject? prev,
    SpecForgeProject project,
  ) {
    if (prev == null) return project.totalFeatureCount;
    var count = 0;
    for (final init in project.initiatives) {
      for (final feat in init.features) {
        final prevFeat = prev.featureById(feat.id);
        if (prevFeat == null || !identical(prevFeat, feat)) {
          count++;
        }
      }
    }
    return count;
  }

  static Future<void> _saveProjectInIsolate({
    required String rootPath,
    required String projectDirPath,
    required SpecForgeProject project,
    required SpecForgeProject? prev,
    required bool bulkMode,
  }) => Isolate.run(
    () => SpecProjectStore(Directory(rootPath))._saveProjectToDir(
      projectDir: Directory(projectDirPath),
      project: project,
      prev: prev,
      bulkMode: bulkMode,
    ),
  );

  Future<void> _saveProjectToDir({
    required Directory projectDir,
    required SpecForgeProject project,
    required SpecForgeProject? prev,
    required bool bulkMode,
  }) async {
    final projectDirExisted =
        prev != null || await _projectManifestFile(projectDir).exists();
    final saveCtx = _SaveExecutionOptions(
      flush: !bulkMode,
      assumeNewProjectDir: !projectDirExisted,
      maxConcurrentWrites: _fileWriteConcurrency,
    );
    _activeSaveOptions = saveCtx;
    try {
      final writes = <Future<void>>[];
      final attachmentsToWrite = <String, _PendingAttachmentWrite>{};
      var anyChatOrAttachmentDirty = false;

      final manifestChanged =
          prev == null ||
          prev.name != project.name ||
          prev.initialIdea != project.initialIdea ||
          prev.createdAt != project.createdAt ||
          prev.updatedAt != project.updatedAt ||
          prev.activeFeatureId != project.activeFeatureId ||
          prev.isClosed != project.isClosed ||
          prev.initiatives.length != project.initiatives.length ||
          prev.totalFeatureCount != project.totalFeatureCount ||
          prev.activeFeature.name != project.activeFeature.name ||
          prev.currentStage != project.currentStage ||
          !setEquals(
            prev.activeFeature.disabledSpecStages,
            project.activeFeature.disabledSpecStages,
          ) ||
          prev.businessObjects.length != project.businessObjects.length ||
          prev.businessRules.length != project.businessRules.length ||
          prev.exampleMappings.length != project.exampleMappings.length ||
          prev.uxSpec.currentStage != project.uxSpec.currentStage ||
          prev.uxSpec.journeys.length != project.uxSpec.journeys.length ||
          prev.uxSpec.screens.length != project.uxSpec.screens.length ||
          prev.qaSpec.currentStage != project.qaSpec.currentStage ||
          prev.qaSpec.features.length != project.qaSpec.features.length ||
          prev.qaSpec.totalTddCaseCount != project.qaSpec.totalTddCaseCount ||
          prev.costSpec.currentStage != project.costSpec.currentStage ||
          prev.costSpec.wbsItems.length != project.costSpec.wbsItems.length ||
          prev.costSpec.runItems.length != project.costSpec.runItems.length ||
          prev.projectCostSpec.currentStage !=
              project.projectCostSpec.currentStage ||
          prev.projectCostSpec.wbsItems.length !=
              project.projectCostSpec.wbsItems.length ||
          prev.projectCostSpec.runItems.length !=
              project.projectCostSpec.runItems.length ||
          prev.reverseSpecModeration != project.reverseSpecModeration ||
          prev.activeFeature.reverseSpecModeration !=
              project.activeFeature.reverseSpecModeration ||
          !mapEquals(prev.implementationStates, project.implementationStates) ||
          !mapEquals(
            prev.activeFeature.existingFingerprints,
            project.activeFeature.existingFingerprints,
          ) ||
          prev.reverseSpecAuditReport != project.reverseSpecAuditReport ||
          prev.projectAudit != project.projectAudit;
      final deferAtomicManifest = !projectDirExisted && bulkMode;
      if (manifestChanged && !deferAtomicManifest) {
        writes.add(
          _writeJson(
            _projectManifestFile(projectDir),
            _manifestToJson(project),
          ),
        );
      }

      if (prev == null || prev.lexicon != project.lexicon) {
        writes.add(
          _writeJson(_lexiconFile(projectDir), <String, Object?>{
            'format': 'super_spec_forge.lexicon',
            'version': storageVersion,
            'data': project.lexicon.toJson(),
          }),
        );
      }

      if (prev == null ||
          prev.businessObjectModelPreferences !=
              project.businessObjectModelPreferences) {
        writes.add(
          _writeJson(_modelPreferencesFile(projectDir), <String, Object?>{
            'format': 'super_spec_forge.model_preferences',
            'version': storageVersion,
            'data': project.businessObjectModelPreferences.toJson(),
          }),
        );
      }

      if (prev == null || prev.lexiconStageState != project.lexiconStageState) {
        anyChatOrAttachmentDirty = true;
        final state = project.lexiconStageState;
        final serializedMessages = <Map<String, Object?>>[
          for (final msg in state.messages)
            _serializeChatMessage(msg, attachmentsToWrite),
        ];
        writes.add(
          _writeJson(
            _stageChatFile(projectDir, SpecForgeStage.lexicon),
            <String, Object?>{
              'format': 'super_spec_forge.stage_chat',
              'version': storageVersion,
              'data': <String, Object?>{
                'stage': SpecForgeStage.lexicon.name,
                'status': state.status.name,
                'messages': serializedMessages,
                'stageSummary': state.stageSummary,
                'readyToAdvance': state.readyToAdvance,
              },
            },
          ),
        );
      }

      final briefDocsChanged =
          prev == null ||
          !listEquals(prev.briefDocuments, project.briefDocuments) ||
          prev.briefIndex != project.briefIndex;
      if (briefDocsChanged) {
        final briefDocsFile = _briefDocumentsFile(projectDir);
        if (project.briefDocuments.isNotEmpty || project.briefIndex.isNotEmpty) {
          anyChatOrAttachmentDirty = true;
          final serializedDocs = _serializeAttachments(
            project.briefDocuments,
            attachmentsToWrite,
            includeStructure: true,
          );
          writes.add(
            _writeJson(briefDocsFile, <String, Object?>{
              'format': briefDocumentsFormat,
              'version': storageVersion,
              'items': serializedDocs,
              if (project.briefIndex.isNotEmpty)
                'briefIndex': project.briefIndex.toJson(),
            }),
          );
        } else if (await briefDocsFile.exists()) {
          anyChatOrAttachmentDirty = true;
          writes.add(() async {
            await SpecStorageIo.deleteIfExists(briefDocsFile);
          }());
        }
      }

      final portfolioChatChanged =
          prev == null ||
          !listEquals(
            prev.portfolioChatMessages,
            project.portfolioChatMessages,
          );
      if (portfolioChatChanged) {
        final portfolioChatFile = _portfolioChatFile(projectDir);
        if (project.portfolioChatMessages.isNotEmpty) {
          anyChatOrAttachmentDirty = true;
          final serializedPortfolio = <Map<String, Object?>>[
            for (final msg in project.portfolioChatMessages)
              _serializeChatMessage(msg, attachmentsToWrite),
          ];
          writes.add(
            _writeJson(portfolioChatFile, <String, Object?>{
              'format': portfolioChatFormat,
              'version': storageVersion,
              'items': serializedPortfolio,
            }),
          );
        } else if (await portfolioChatFile.exists()) {
          anyChatOrAttachmentDirty = true;
          writes.add(() async {
            await SpecStorageIo.deleteIfExists(portfolioChatFile);
          }());
        }
      }

      final globalChatChanged =
          prev == null ||
          !listEquals(prev.globalChatMessages, project.globalChatMessages);
      if (globalChatChanged) {
        anyChatOrAttachmentDirty = true;
        final serializedGlobal = <Map<String, Object?>>[
          for (final msg in project.globalChatMessages)
            _serializeChatMessage(msg, attachmentsToWrite),
        ];
        writes.add(
          _writeJson(_globalChatFile(projectDir), <String, Object?>{
            'format': 'super_spec_forge.global_chat',
            'version': storageVersion,
            'items': serializedGlobal,
          }),
        );
      }

      final projectCostTouchedChats = await _planProjectCostWrites(
        projectDir: projectDir,
        costSpec: project.projectCostSpec,
        prev: prev?.projectCostSpec,
        assumeNew: !projectDirExisted,
        attachmentsToWrite: attachmentsToWrite,
        writes: writes,
      );
      if (projectCostTouchedChats) anyChatOrAttachmentDirty = true;

      final initiativesUnchanged =
          prev != null &&
          _sameInitiativeRefs(prev.initiatives, project.initiatives);

      if (!initiativesUnchanged) {
        if (project.hasSingleDefaultFeature) {
          final rootFeature = project.activeFeature;
          final prevRoot = prev?.featureById(SpecFeatureSpec.defaultFeatureId);
          final rootTouchedChats = await _planFeatureArtifactWrites(
            baseDir: projectDir,
            feature: rootFeature,
            prev: prevRoot,
            attachmentsToWrite: attachmentsToWrite,
            writes: writes,
          );
          if (rootTouchedChats) anyChatOrAttachmentDirty = true;

          final initDir = _initiativesDir(projectDir);
          if (await initDir.exists()) {
            anyChatOrAttachmentDirty = true;
            final paths = await SpecStoragePaths.folders(
              initDir,
              'initiative.json',
              formats: const {initiativeFormat},
            );
            final orderFile = File(
              '${initDir.path}${Platform.pathSeparator}_order.json',
            );
            writes.add(() async {
              await paths.prune({});
              if (await orderFile.exists()) await orderFile.delete();
              if (await initDir.list(followLinks: false).isEmpty) {
                await initDir.delete();
              }
            }());
          }
        } else {
          final rootFeature = project.featureById(
            SpecFeatureSpec.defaultFeatureId,
          );
          var pruneRootFeature = false;
          if (rootFeature != null) {
            final prevRoot = prev?.featureById(
              SpecFeatureSpec.defaultFeatureId,
            );
            if (!identical(prevRoot, rootFeature)) {
              final rootTouchedChats = await _planFeatureArtifactWrites(
                baseDir: projectDir,
                feature: rootFeature,
                prev: prevRoot,
                attachmentsToWrite: attachmentsToWrite,
                writes: writes,
              );
              if (rootTouchedChats) anyChatOrAttachmentDirty = true;
            }
          } else if (projectDirExisted &&
              (prev == null ||
                  prev.featureById(SpecFeatureSpec.defaultFeatureId) != null)) {
            anyChatOrAttachmentDirty = true;
            pruneRootFeature = true;
          }

          final portfolioTouchedChats = await _syncInitiativesPortfolio(
            projectDir: projectDir,
            project: project,
            prev: prev,
            attachmentsToWrite: attachmentsToWrite,
            writes: writes,
            pruneRootFeature: pruneRootFeature,
          );
          if (portfolioTouchedChats) anyChatOrAttachmentDirty = true;
        }
      }

      if (anyChatOrAttachmentDirty || attachmentsToWrite.isNotEmpty) {
        final attachmentsDir = _attachmentsDir(projectDir);
        for (final entry in attachmentsToWrite.entries) {
          final targetFile = File(
            '${attachmentsDir.path}${Platform.pathSeparator}${entry.key}',
          );
          writes.add(_writeAttachmentIfMissing(targetFile, entry.value));
        }

        if (projectDirExisted || attachmentsToWrite.isNotEmpty) {
          writes.add(
            _pruneOrphanAttachments(
              attachmentsDir,
              _collectAllAttachmentFileNames(project),
            ),
          );
        }
      }

      if (writes.isNotEmpty) {
        await Future.wait(writes);
      }
      if (manifestChanged && deferAtomicManifest) {
        await saveCtx.ensureDir(projectDir);
        await SpecStorageIo.writeJsonAtomicallyIfChanged(
          _projectManifestFile(projectDir),
          _manifestToJson(project),
          nextTmpId: () => _tmpCounter++,
          flush: true,
          skipExistsCheck: true,
          createParentDir: false,
        );
      }
    } finally {
      _activeSaveOptions = null;
    }
  }

  Future<void> _pruneRootFeatureOnlyArtifacts(Directory projectDir) async {
    final filesToDelete = <File>[
      _visionFile(projectDir),
      _cahierDesChargesFile(projectDir),
      _coherenceIssuesFile(projectDir),
      _objectSyncBaselinesFile(projectDir),
      for (final stage in SpecFeatureSpec.featureScopedStages)
        _stageChatFile(projectDir, stage),
      for (final stage in UxForgeStage.values)
        _uxStageChatFile(projectDir, stage),
      for (final stage in QaForgeStage.values)
        _qaStageChatFile(projectDir, stage),
      for (final stage in CostForgeStage.values)
        _costStageChatFile(projectDir, stage),
    ];
    final dirsToDelete = <Directory>[
      _eventStormingDir(projectDir),
      _businessObjectsDir(projectDir),
      _exampleMapsDir(projectDir),
      _businessRulesDir(projectDir),
      _uxDir(projectDir),
      _qaDir(projectDir),
      _costDir(projectDir),
    ];
    await Future.wait<void>([
      for (final f in filesToDelete)
        () async {
          if (await f.exists()) {
            await SpecStorageIo.deleteIfExists(f);
          }
        }(),
      for (final d in dirsToDelete)
        () async {
          if (await d.exists()) {
            await SpecStorageIo.deleteIfExists(d);
          }
        }(),
    ]);
  }

  Future<bool> _syncInitiativesPortfolio({
    required Directory projectDir,
    required SpecForgeProject project,
    required SpecForgeProject? prev,
    required Map<String, _PendingAttachmentWrite> attachmentsToWrite,
    required List<Future<void>> writes,
    required bool pruneRootFeature,
  }) async {
    var touchedChats = false;
    final sep = Platform.pathSeparator;
    final initiativesDir = _initiativesDir(projectDir);
    final initiativePaths = await SpecStoragePaths.folders(
      initiativesDir,
      'initiative.json',
      formats: const {initiativeFormat},
    );
    final initDirMap = initiativePaths.assign(
      project.initiatives,
      idFor: (i) => i.id,
      baseFor: (i) => SpecStorageSlug.slugify(
        i.code.trim().isNotEmpty ? '${i.code} ${i.name}' : i.name,
        fallback: 'initiative',
      ),
    );
    final featurePaths = <String, SpecStoragePaths>{};
    final featureSources = <String, ({String path, Directory parent})>{};
    for (final name in {
      ...initDirMap.keys,
      for (final entry in initiativePaths.entries)
        SpecStorageIo.fileNameOf(entry.value.path),
    }) {
      final paths = await SpecStoragePaths.folders(
        _initiativeFeaturesDir(Directory('${initiativesDir.path}$sep$name')),
        'feature.json',
        formats: const {specFeatureFormat},
      );
      featurePaths[name] = paths;
      for (final entry in paths.entries) {
        final previous = featureSources[entry.key];
        if (previous != null) {
          throw FormatException(
            'Feature ${entry.key} présente dans ${previous.path} et ${entry.value.path}.',
          );
        }
        featureSources[entry.key] = (path: entry.value.path, parent: paths.directory);
      }
    }
    final featureNames = {
      for (final entry in initDirMap.entries)
        entry.key: featurePaths[entry.key]!.assign(
          entry.value.features,
          idFor: (f) => f.id,
          baseFor: (f) {
            final source = featureSources[f.id];
            return source != null
                ? SpecStorageIo.fileNameOf(source.path)
                : SpecStorageSlug.slugify(
                    f.code.trim().isNotEmpty ? '${f.code} ${f.name}' : f.name,
                    fallback: 'feature',
                  );
          },
        ),
    };
    final movedSources = <String, Set<String>>{};
    for (final entry in featureNames.entries) {
      final destination = featurePaths[entry.key]!.directory;
      final initiative = initDirMap[entry.key]!;
      var hasManifest = initiativePaths.existingName(initiative.id) != null;
      for (final feature in entry.value.entries) {
        final source = featureSources[feature.value.id];
        if (source == null || source.parent.path == destination.path) continue;
        if (!hasManifest) {
          await _writeInitiativeMetadata(destination.parent, initiative);
          hasManifest = true;
        }
        await destination.create(recursive: true);
          // Renommage sur le même volume : la source reste intacte en cas d'échec.
        await Directory(source.path).rename('${destination.path}$sep${feature.key}');
        (movedSources[source.parent.path] ??= {}).add(
          SpecStorageIo.fileNameOf(source.path),
        );
      }
    }

    final portfolioWrites = <Future<void>>[];
    if (prev == null ||
        prev.hasSingleDefaultFeature ||
        !listEquals(
          [for (final i in prev.initiatives) i.id],
          [for (final i in project.initiatives) i.id],
        )) {
      portfolioWrites.add(
        _writeJson(
          File('${initiativesDir.path}${sep}_order.json'),
          <String, Object?>{
            'format': orderFormat,
            'version': storageVersion,
            'ids': [for (final i in project.initiatives) i.id],
          },
        ),
      );
    }

    for (final initEntry in initDirMap.entries) {
      final init = initEntry.value;
      final prevInit = prev?.initiativeById(init.id);
      final initExisted = initiativePaths.existingName(init.id) != null;
      if (prevInit != null &&
          identical(prevInit, init) &&
          initExisted) {
        // Initiative strictement identique en mémoire et au même chemin disque.
        continue;
      }

      final initDir = Directory('${initiativesDir.path}$sep${initEntry.key}');

      if (!initExisted || prevInit == null || !prevInit.hasSameMetadata(init)) {
        portfolioWrites.add(_writeInitiativeMetadata(initDir, init));
      }

      final paths = featurePaths[initEntry.key]!;
      final featuresDir = paths.directory;
      final featDirMap = featureNames[initEntry.key]!;
      if (!initExisted ||
          prevInit == null ||
          !listEquals(
            [for (final f in prevInit.features) f.id],
            [for (final f in init.features) f.id],
          )) {
        portfolioWrites.add(
          _writeJson(
            File('${featuresDir.path}${sep}_order.json'),
            <String, Object?>{
              'format': orderFormat,
              'version': storageVersion,
              'ids': [for (final f in init.features) f.id],
            },
          ),
        );
      }

      for (final featEntry in featDirMap.entries) {
        final feat = featEntry.value;
        final prevFeat = prev?.featureById(feat.id);
        final featMetaExisted = featureSources.containsKey(feat.id);
        if (prevFeat != null &&
            identical(prevFeat, feat) &&
            featMetaExisted) {
          continue;
        }

        final featDir = Directory('${featuresDir.path}$sep${featEntry.key}');

        if (!featMetaExisted ||
            prevFeat == null ||
            !prevFeat.hasSameMetadata(feat)) {
          portfolioWrites.add(
            _writeJson(_featureMetaFile(featDir), <String, Object?>{
              'format': specFeatureFormat,
              'version': storageVersion,
              'data': feat.toMetadataJson(),
            }),
          );
        }

        if (!feat.usesProjectRootStorage) {
          final featTouched = await _planFeatureArtifactWrites(
            baseDir: featDir,
            feature: feat,
            prev: featMetaExisted ? prevFeat : null,
            attachmentsToWrite: attachmentsToWrite,
            writes: portfolioWrites,
          );
          if (featTouched) touchedChats = true;
        }
      }
    }
    writes.add(() async {
      await Future.wait(portfolioWrites);
      for (final entry in featureNames.entries) {
        final paths = featurePaths[entry.key]!;
        await paths.prune({
          ...entry.value.keys,
          ...?movedSources[paths.directory.path],
        });
      }
      await initiativePaths.prune(initDirMap.keys.toSet());
      if (pruneRootFeature) await _pruneRootFeatureOnlyArtifacts(projectDir);
    }());
    if (prev != null && prev.totalFeatureCount != project.totalFeatureCount) {
      touchedChats = true;
    }
    return touchedChats;
  }

  Future<void> _writeInitiativeMetadata(
    Directory directory,
    SpecInitiative initiative,
  ) async {
    await _writeJson(_initiativeMetaFile(directory), <String, Object?>{
      'format': initiativeFormat,
      'version': storageVersion,
      'data': initiative.toMetadataJson(),
    });
  }

  Future<bool> _planFeatureArtifactWrites({
    required Directory baseDir,
    required SpecFeatureSpec feature,
    required SpecFeatureSpec? prev,
    required Map<String, _PendingAttachmentWrite> attachmentsToWrite,
    required List<Future<void>> writes,
  }) async {
    var touchedChats = false;
    final assumeNew = _activeSaveOptions?.assumeNewProjectDir ?? false;

    if (prev == null || prev.vision != feature.vision) {
      writes.add(
        _writeJson(_visionFile(baseDir), <String, Object?>{
          'format': 'super_spec_forge.vision',
          'version': storageVersion,
          'data': feature.vision.toJson(),
        }),
      );
    }

    if (prev == null || prev.cahierDesCharges != feature.cahierDesCharges) {
      writes.add(
        _writeJson(_cahierDesChargesFile(baseDir), <String, Object?>{
          'format': 'super_spec_forge.cahier_des_charges',
          'version': storageVersion,
          'data': feature.cahierDesCharges.toJson(),
        }),
      );
    }

    if (prev == null || prev.eventStorming != feature.eventStorming) {
      writes.add(_syncEventStorming(baseDir, feature.eventStorming));
    }

    if (prev == null || prev.impactAnalysis != feature.impactAnalysis) {
      final impactFile = _impactAnalysisFile(baseDir);
      if (feature.impactAnalysis.hasContent) {
        writes.add(
          _writeJson(impactFile, <String, Object?>{
            'format': 'super_spec_forge.impact_analysis',
            'version': storageVersion,
            'data': feature.impactAnalysis.toJson(),
          }),
        );
      } else if (!assumeNew && await impactFile.exists()) {
        writes.add(() async {
          await SpecStorageIo.deleteIfExists(impactFile);
        }());
      }
    }

    if (prev == null ||
        !listEquals(prev.businessObjects, feature.businessObjects)) {
      writes.add(_syncBusinessObjects(baseDir, feature.businessObjects));
    }

    if (prev == null ||
        !listEquals(prev.exampleMappings, feature.exampleMappings)) {
      writes.add(_syncExampleMaps(baseDir, feature.exampleMappings));
    }

    if (prev == null ||
        !listEquals(prev.businessRules, feature.businessRules)) {
      writes.add(_syncBusinessRules(baseDir, feature.businessRules));
    }

    if (prev == null ||
        !listEquals(prev.coherenceIssues, feature.coherenceIssues)) {
      writes.add(
        _writeJson(_coherenceIssuesFile(baseDir), <String, Object?>{
          'format': 'super_spec_forge.coherence_issues',
          'version': storageVersion,
          'items': [for (final i in feature.coherenceIssues) i.toJson()],
        }),
      );
    }

    if (prev == null ||
        !mapEquals(prev.objectSyncBaselines, feature.objectSyncBaselines)) {
      final syncBaselinesFile = _objectSyncBaselinesFile(baseDir);
      if (feature.objectSyncBaselines.isNotEmpty) {
        writes.add(
          _writeJson(syncBaselinesFile, <String, Object?>{
            'format': objectSyncBaselinesFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              for (final entry in feature.objectSyncBaselines.entries)
                entry.key: entry.value.toJson(),
            },
          }),
        );
      } else if (!assumeNew && await syncBaselinesFile.exists()) {
        writes.add(() async {
          await SpecStorageIo.deleteIfExists(syncBaselinesFile);
        }());
      }
    }

    final uxHasState =
        feature.uxSpec.hasContent || feature.uxSpec != UxForgeSpec.empty;
    final prevHadUxState =
        prev != null &&
        (prev.uxSpec.hasContent || prev.uxSpec != UxForgeSpec.empty);
    final uxDirExisted =
        prevHadUxState || (!assumeNew && await _uxDir(baseDir).exists());
    final existingUxChatStages = (!uxHasState && !uxDirExisted && !assumeNew)
        ? await _findExistingUxChatStages(baseDir)
        : const <UxForgeStage>{};
    final shouldPersistUx =
        uxHasState || uxDirExisted || existingUxChatStages.isNotEmpty;
    final forceInitUx =
        uxHasState && (prev == null || !prevHadUxState || !uxDirExisted);

    if (shouldPersistUx) {
      if (forceInitUx ||
          (uxDirExisted && prev == null) ||
          (prev != null &&
              (prev.uxSpec.currentStage != feature.uxSpec.currentStage ||
                  prev.uxSpec.navigation != feature.uxSpec.navigation))) {
        writes.add(
          _writeJson(_uxNavigationFile(baseDir), <String, Object?>{
            'format': uxNavigationFormat,
            'version': storageVersion,
            'currentStage': feature.uxSpec.currentStage.name,
            'navigation': feature.uxSpec.navigation.toJson(),
          }),
        );
      }

      if (forceInitUx ||
          (uxDirExisted && prev == null) ||
          (prev != null &&
              !listEquals(
                prev.uxSpec.coherenceIssues,
                feature.uxSpec.coherenceIssues,
              ))) {
        writes.add(
          _writeJson(_uxCoherenceIssuesFile(baseDir), <String, Object?>{
            'format': uxCoherenceIssuesFormat,
            'version': storageVersion,
            'items': [
              for (final i in feature.uxSpec.coherenceIssues) i.toJson(),
            ],
          }),
        );
      }

      if ((forceInitUx && feature.uxSpec.journeys.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.uxSpec.journeys, feature.uxSpec.journeys)) {
        writes.add(_syncUxJourneys(baseDir, feature.uxSpec.journeys));
      }

      if ((forceInitUx && feature.uxSpec.screens.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.uxSpec.screens, feature.uxSpec.screens)) {
        writes.add(_syncUxScreens(baseDir, feature.uxSpec.screens));
      }

      if ((forceInitUx && feature.uxSpec.documents.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.uxSpec.documents, feature.uxSpec.documents)) {
        writes.add(_syncUxDocuments(baseDir, feature.uxSpec.documents));
      }
    }

    final qaHasState =
        feature.qaSpec.hasContent || feature.qaSpec != QaForgeSpec.empty;
    final prevHadQaState =
        prev != null &&
        (prev.qaSpec.hasContent || prev.qaSpec != QaForgeSpec.empty);
    final qaDirExisted =
        prevHadQaState || (!assumeNew && await _qaDir(baseDir).exists());
    final existingQaChatStages = (!qaHasState && !qaDirExisted && !assumeNew)
        ? await _findExistingQaChatStages(baseDir)
        : const <QaForgeStage>{};
    final shouldPersistQa =
        qaHasState || qaDirExisted || existingQaChatStages.isNotEmpty;
    final forceInitQa =
        qaHasState && (prev == null || !prevHadQaState || !qaDirExisted);

    if (shouldPersistQa) {
      if (forceInitQa ||
          (qaDirExisted && prev == null) ||
          (prev != null &&
              (prev.qaSpec.currentStage != feature.qaSpec.currentStage ||
                  prev.qaSpec.gherkinLanguage !=
                      feature.qaSpec.gherkinLanguage))) {
        writes.add(
          _writeJson(_qaMetaFile(baseDir), <String, Object?>{
            'format': qaMetaFormat,
            'version': storageVersion,
            'currentStage': feature.qaSpec.currentStage.name,
            'gherkinLanguage': feature.qaSpec.gherkinLanguage.name,
          }),
        );
      }

      if (forceInitQa ||
          (qaDirExisted && prev == null) ||
          (prev != null &&
              !listEquals(
                prev.qaSpec.coherenceIssues,
                feature.qaSpec.coherenceIssues,
              ))) {
        writes.add(
          _writeJson(_qaCoherenceIssuesFile(baseDir), <String, Object?>{
            'format': qaCoherenceIssuesFormat,
            'version': storageVersion,
            'items': [
              for (final i in feature.qaSpec.coherenceIssues) i.toJson(),
            ],
          }),
        );
      }

      if ((forceInitQa && feature.qaSpec.stepCatalog.isNotEmpty) ||
          (prev == null && feature.qaSpec.stepCatalog.isNotEmpty) ||
          (prev != null &&
              !listEquals(
                prev.qaSpec.stepCatalog,
                feature.qaSpec.stepCatalog,
              ))) {
        writes.add(
          _writeJson(_qaStepCatalogFile(baseDir), <String, Object?>{
            'format': qaStepCatalogFormat,
            'version': storageVersion,
            'items': [
              for (final entry in feature.qaSpec.stepCatalog) entry.toJson(),
            ],
          }),
        );
      }

      if (((forceInitQa || prev == null) &&
              feature.qaSpec.testRuns.isNotEmpty) ||
          (prev != null &&
              !mapEquals(prev.qaSpec.testRuns, feature.qaSpec.testRuns))) {
        writes.add(
          _writeJson(_qaTestRunsFile(baseDir), <String, Object?>{
            'format': qaTestRunsFormat,
            'version': storageVersion,
            'items': <String, Object?>{
              for (final MapEntry(:key, :value)
                  in feature.qaSpec.testRuns.entries)
                key: value.toJson(),
            },
          }),
        );
      }

      if ((forceInitQa && feature.qaSpec.fixtures.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.qaSpec.fixtures, feature.qaSpec.fixtures)) {
        writes.add(_syncQaFixtures(baseDir, feature.qaSpec.fixtures));
      }

      if ((forceInitQa && feature.qaSpec.features.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.qaSpec.features, feature.qaSpec.features)) {
        writes.add(_syncQaFeatures(baseDir, feature.qaSpec.features));
      }

      if ((forceInitQa && feature.qaSpec.tddSuites.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.qaSpec.tddSuites, feature.qaSpec.tddSuites)) {
        writes.add(_syncQaTddSuites(baseDir, feature.qaSpec.tddSuites));
      }
    }

    final costHasState = feature.costSpec.hasContent;
    final prevHadCostState = prev != null && prev.costSpec.hasContent;
    final costDirExisted =
        prevHadCostState || (!assumeNew && await _costDir(baseDir).exists());
    final existingCostChatStages =
        (!costHasState && !costDirExisted && prev == null && !assumeNew)
        ? await _findExistingCostChatStages(baseDir)
        : const <CostForgeStage>{};
    final forceInitCost =
        costHasState &&
        (prev == null || !prevHadCostState || !costDirExisted);
    final shouldPruneEmptyCost =
        !costHasState &&
        (costDirExisted || existingCostChatStages.isNotEmpty);

    if (costHasState) {
      if (forceInitCost ||
          prev == null ||
          !_hasSameCostAssumptions(prev.costSpec, feature.costSpec)) {
        writes.add(
          _writeJson(
            _costAssumptionsFile(baseDir),
            _costAssumptionsToJson(feature.costSpec),
          ),
        );
      }

      if (forceInitCost ||
          prev == null ||
          !listEquals(
            prev.costSpec.coherenceIssues,
            feature.costSpec.coherenceIssues,
          )) {
        writes.add(
          _writeJson(_costCoherenceIssuesFile(baseDir), <String, Object?>{
            'format': costCoherenceIssuesFormat,
            'version': storageVersion,
            'items': [
              for (final i in feature.costSpec.coherenceIssues) i.toJson(),
            ],
          }),
        );
      }

      if ((forceInitCost && feature.costSpec.wbsItems.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.costSpec.wbsItems, feature.costSpec.wbsItems)) {
        writes.add(_syncCostWbs(baseDir, feature.costSpec.wbsItems));
      }

      if ((forceInitCost && feature.costSpec.runItems.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.costSpec.runItems, feature.costSpec.runItems)) {
        writes.add(_syncCostRun(baseDir, feature.costSpec.runItems));
      }

      if ((forceInitCost && feature.costSpec.riskItems.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.costSpec.riskItems, feature.costSpec.riskItems)) {
        writes.add(_syncCostRisks(baseDir, feature.costSpec.riskItems));
      }
    } else if (shouldPruneEmptyCost) {
      touchedChats = true;
      writes.add(_pruneEmptyCostArtifacts(baseDir));
    }

    final changedStages = <SpecForgeStage>[
      for (final stage in SpecFeatureSpec.featureScopedStages)
        if (prev != null
            ? prev.stageStateFor(stage) != feature.stageStateFor(stage)
            : (feature.usesProjectRootStorage ||
                  !_isUntouchedStageState(feature.stageStateFor(stage))))
          stage,
    ];
    final changedUxStages = !shouldPersistUx
        ? const <UxForgeStage>[]
        : (forceInitUx
              ? UxForgeStage.values
              : (prev == null
                    ? <UxForgeStage>[
                        for (final stage in UxForgeStage.values)
                          if (existingUxChatStages.contains(stage) ||
                              uxDirExisted)
                            stage,
                      ]
                    : <UxForgeStage>[
                        for (final stage in UxForgeStage.values)
                          if (prev.uxSpec.stageStateFor(stage) !=
                              feature.uxSpec.stageStateFor(stage))
                            stage,
                      ]));
    final changedQaStages = !shouldPersistQa
        ? const <QaForgeStage>[]
        : (forceInitQa
              ? QaForgeStage.values
              : (prev == null
                    ? <QaForgeStage>[
                        for (final stage in QaForgeStage.values)
                          if (existingQaChatStages.contains(stage) ||
                              qaDirExisted)
                            stage,
                      ]
                    : <QaForgeStage>[
                        for (final stage in QaForgeStage.values)
                          if (prev.qaSpec.stageStateFor(stage) !=
                              feature.qaSpec.stageStateFor(stage))
                            stage,
                      ]));
    final changedCostStages = !costHasState
        ? const <CostForgeStage>[]
        : ((forceInitCost || prev == null)
              ? CostForgeStage.values
              : <CostForgeStage>[
                  for (final stage in CostForgeStage.values)
                    if (prev.costSpec.stageStateFor(stage) !=
                        feature.costSpec.stageStateFor(stage))
                      stage,
                ]);

    if (changedStages.isNotEmpty ||
        changedUxStages.isNotEmpty ||
        changedQaStages.isNotEmpty ||
        changedCostStages.isNotEmpty) {
      touchedChats = true;
      for (final stage in changedStages) {
        final state = feature.stageStateFor(stage);
        final serializedMessages = <Map<String, Object?>>[
          for (final msg in state.messages)
            _serializeChatMessage(msg, attachmentsToWrite),
        ];
        writes.add(
          _writeJson(_stageChatFile(baseDir, stage), <String, Object?>{
            'format': 'super_spec_forge.stage_chat',
            'version': storageVersion,
            'data': <String, Object?>{
              'stage': state.stage.name,
              'status': state.status.name,
              'messages': serializedMessages,
              'stageSummary': state.stageSummary,
              'readyToAdvance': state.readyToAdvance,
            },
          }),
        );
      }

      for (final stage in changedUxStages) {
        final state = feature.uxSpec.stageStateFor(stage);
        final serializedMessages = <Map<String, Object?>>[
          for (final msg in state.messages)
            _serializeChatMessage(msg, attachmentsToWrite),
        ];
        writes.add(
          _writeJson(_uxStageChatFile(baseDir, stage), <String, Object?>{
            'format': uxStageChatFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              'stage': state.stage.name,
              'status': state.status.name,
              'messages': serializedMessages,
              'stageSummary': state.stageSummary,
              'readyToAdvance': state.readyToAdvance,
            },
          }),
        );
      }

      for (final stage in changedQaStages) {
        final state = feature.qaSpec.stageStateFor(stage);
        final serializedMessages = <Map<String, Object?>>[
          for (final msg in state.messages)
            _serializeChatMessage(msg, attachmentsToWrite),
        ];
        writes.add(
          _writeJson(_qaStageChatFile(baseDir, stage), <String, Object?>{
            'format': qaStageChatFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              'stage': state.stage.name,
              'status': state.status.name,
              'messages': serializedMessages,
              'stageSummary': state.stageSummary,
              'readyToAdvance': state.readyToAdvance,
            },
          }),
        );
      }

      for (final stage in changedCostStages) {
        final state = feature.costSpec.stageStateFor(stage);
        final serializedMessages = <Map<String, Object?>>[
          for (final msg in state.messages)
            _serializeChatMessage(msg, attachmentsToWrite),
        ];
        writes.add(
          _writeJson(_costStageChatFile(baseDir, stage), <String, Object?>{
            'format': costStageChatFormat,
            'version': storageVersion,
            'data': <String, Object?>{
              'stage': state.stage.name,
              'status': state.status.name,
              'messages': serializedMessages,
              'stageSummary': state.stageSummary,
              'readyToAdvance': state.readyToAdvance,
            },
          }),
        );
      }
    }

    return touchedChats;
  }

  Future<void> _syncEventStorming(
    Directory projectDir,
    EventStormingSpec spec,
  ) async {
    final dir = _eventStormingDir(projectDir);
    final sep = Platform.pathSeparator;
    final orderFile = File('${dir.path}${sep}_order.json');
    final schemaFile = File(
      '${dir.path}$sep${EventStormingDslCodec.schemaFileName}',
    );
    final paths = await SpecStoragePaths.files(
      dir,
      extension: '.es.yaml',
      readId: (text, name) => _readStoredEventStormDocument(text, name).id,
      assumeNew: _activeSaveOptions?.assumeNewProjectDir ?? false,
    );

    if (spec.documents.isEmpty) {
      await paths.prune({});
      if (await orderFile.exists()) await orderFile.delete();
      if (await schemaFile.exists()) await schemaFile.delete();
      return;
    }

    final fileMap = paths.assign(
      spec.documents,
      idFor: (doc) => doc.id,
      baseFor: (doc) => SpecStorageSlug.slugify(
        doc.id,
        fallback: 'bounded-context',
      ),
      extension: '.es.yaml',
    );

    final writes = <Future<bool>>[
      _writeText(
        schemaFile,
        SpecStorageIo.normalizeLf(EventStormingDslCodec.esDslSchemaJson),
      ),
      _writeJson(orderFile, <String, Object?>{
        'format': orderFormat,
        'version': storageVersion,
        'ids': [for (final doc in spec.documents) doc.id],
      }),
      for (final entry in fileMap.entries)
        _writeText(
          File('${dir.path}$sep${entry.key}'),
          SpecStorageIo.normalizeLf(
            _storedEventStormYaml(entry.value, entry.key),
          ),
        ),
    ];
    await Future.wait(writes);
    await paths.prune(fileMap.keys.toSet());
  }

  static EventStormDocument _readStoredEventStormDocument(
    String text,
    String name,
  ) {
    // Un commentaire préserve l'ID sans ajouter de clé au schéma YAML public.
    final idMatch = RegExp(r'^# specforge-id: (.+)$', multiLine: true)
        .firstMatch(text);
    final id = idMatch == null
        ? _eventStormIdFromName(name)
        : jsonDecode(idMatch.group(1)!);
    if (id is! String || id.trim().isEmpty) {
      throw const FormatException('Identifiant Event Storming invalide.');
    }
    return EventStormingDslCodec.fromYaml(text, idHint: id);
  }

  static String _eventStormIdFromName(String name) =>
      name.substring(0, name.length - '.es.yaml'.length);

  static String _storedEventStormYaml(EventStormDocument doc, String name) {
    final yaml = EventStormingDslCodec.toYaml(doc);
    return doc.id == _eventStormIdFromName(name)
        ? yaml
        : yaml.replaceFirst('\n', '\n# specforge-id: ${jsonEncode(doc.id)}\n');
  }

  Future<EventStormingSpec> _loadEventStorming(Directory projectDir) async {
    final dir = _eventStormingDir(projectDir);
    if (!await dir.exists()) return EventStormingSpec.empty;

    final yamlFiles = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.')) continue;
      if (name.toLowerCase().endsWith('.es.yaml')) {
        yamlFiles.add(entity);
      }
    }
    if (yamlFiles.isEmpty) return EventStormingSpec.empty;

    yamlFiles.sort(
      (a, b) => SpecStorageIo.fileNameOf(
        a.path,
      ).toLowerCase().compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );

    final docs = <EventStormDocument>[];
    final usedIds = <String>{};
    for (final file in yamlFiles) {
      final name = SpecStorageIo.fileNameOf(file.path);
      final rawText = await file.readAsString();
      final doc = _readStoredEventStormDocument(rawText, name);
      if (!usedIds.add(doc.id)) {
        throw FormatException('Document Event Storming ${doc.id} dupliqué : ${file.path}');
      }
      docs.add(doc);
    }

    final orderFile = File(
      '${dir.path}${Platform.pathSeparator}_order.json',
    );
    final orderMap = await _readOptionalJsonMap(orderFile);
    final orderIds = <String>[
      if (orderMap?['ids'] is List)
        for (final item in orderMap!['ids'] as List)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];
    if (orderIds.isNotEmpty) {
      final orderIndex = <String, int>{
        for (var i = 0; i < orderIds.length; i++) orderIds[i]: i,
      };
      docs.sort((a, b) {
        final ia = orderIndex[a.id] ?? 1 << 20;
        final ib = orderIndex[b.id] ?? 1 << 20;
        if (ia != ib) return ia.compareTo(ib);
        return a.id.compareTo(b.id);
      });
    }

    final spec = EventStormingSpec(documents: docs);
    spec.validate();
    return spec;
  }

  Future<void> _syncBusinessObjects(
    Directory projectDir,
    List<BusinessObjectSpec> objects,
  ) => _syncSplitEntities<BusinessObjectSpec>(
    _businessObjectsDir(projectDir),
    objects,
    format: businessObjectFormat,
    labelFor: (o) =>
        o.technicalName.trim().isNotEmpty ? o.technicalName : o.name,
    idFor: (o) => o.id,
    toJson: (o) => o.toJson(),
    fallback: 'object',
    separator: '_',
  );

  Future<void> _syncExampleMaps(
    Directory projectDir,
    List<ExampleMapStory> stories,
  ) => _syncSplitEntities<ExampleMapStory>(
    _exampleMapsDir(projectDir),
    stories,
    format: exampleMapFormat,
    labelFor: (s) =>
        s.code.trim().isNotEmpty ? '${s.code} ${s.title}' : s.title,
    idFor: (s) => s.id,
    toJson: (s) => s.toJson(),
    fallback: 'example-map',
    separator: '-',
  );

  Future<void> _syncBusinessRules(
    Directory projectDir,
    List<BusinessRuleSpec> rules,
  ) => _syncSplitEntities<BusinessRuleSpec>(
    _businessRulesDir(projectDir),
    rules,
    format: businessRuleFormat,
    labelFor: (r) =>
        r.code.trim().isNotEmpty ? '${r.code} ${r.title}' : r.title,
    idFor: (r) => r.id,
    toJson: (r) => r.toJson(),
    fallback: 'rule',
    separator: '-',
  );

  Future<void> _syncUxJourneys(
    Directory projectDir,
    List<UxJourneySpec> journeys,
  ) => _syncSplitEntities<UxJourneySpec>(
    _uxJourneysDir(projectDir),
    journeys,
    format: uxJourneyFormat,
    labelFor: (j) => j.code.trim().isNotEmpty ? '${j.code} ${j.name}' : j.name,
    idFor: (j) => j.id,
    toJson: (j) => j.toJson(),
    fallback: 'journey',
    separator: '-',
  );

  Future<void> _syncUxScreens(
    Directory projectDir,
    List<UxScreenSpec> screens,
  ) => _syncSplitEntities<UxScreenSpec>(
    _uxScreensDir(projectDir),
    screens,
    format: uxScreenFormat,
    labelFor: (s) => s.code.trim().isNotEmpty ? '${s.code} ${s.name}' : s.name,
    idFor: (s) => s.id,
    toJson: (s) => s.toJson(),
    fallback: 'screen',
    separator: '-',
  );

  Future<void> _syncUxDocuments(
    Directory projectDir,
    List<UxDocumentSpec> documents,
  ) => _syncSplitEntities<UxDocumentSpec>(
    _uxDocumentsDir(projectDir),
    documents,
    format: uxDocumentFormat,
    labelFor: (d) => d.code.trim().isNotEmpty ? '${d.code} ${d.name}' : d.name,
    idFor: (d) => d.id,
    toJson: (d) => d.toJson(),
    fallback: 'document',
    separator: '-',
  );

  Future<void> _syncQaFixtures(
    Directory projectDir,
    List<QaFixtureSpec> fixtures,
  ) => _syncSplitEntities<QaFixtureSpec>(
    _qaFixturesDir(projectDir),
    fixtures,
    format: qaFixtureFormat,
    labelFor: (f) => f.code.trim().isNotEmpty ? '${f.code} ${f.name}' : f.name,
    idFor: (f) => f.id,
    toJson: (f) => f.toJson(),
    fallback: 'fixture',
    separator: '-',
  );

  Future<void> _syncQaFeatures(
    Directory projectDir,
    List<GherkinFeatureSpec> features,
  ) => _syncSplitEntities<GherkinFeatureSpec>(
    _qaFeaturesDir(projectDir),
    features,
    format: qaFeatureFormat,
    labelFor: (f) =>
        f.code.trim().isNotEmpty ? '${f.code} ${f.title}' : f.title,
    idFor: (f) => f.id,
    toJson: (f) => f.toJson(),
    fallback: 'feature',
    separator: '-',
  );

  Future<void> _syncQaTddSuites(
    Directory projectDir,
    List<TddTestSuiteSpec> suites,
  ) => _syncSplitEntities<TddTestSuiteSpec>(
    _qaTddSuitesDir(projectDir),
    suites,
    format: qaTddSuiteFormat,
    labelFor: (s) => s.code.trim().isNotEmpty ? '${s.code} ${s.name}' : s.name,
    idFor: (s) => s.id,
    toJson: (s) => s.toJson(),
    fallback: 'tdd-suite',
    separator: '-',
  );

  Future<void> _syncCostWbs(
    Directory projectDir,
    List<CostWbsItemSpec> items,
  ) => _syncSplitEntities<CostWbsItemSpec>(
    _costWbsDir(projectDir),
    items,
    format: costWbsItemFormat,
    labelFor: (w) =>
        w.code.trim().isNotEmpty ? '${w.code} ${w.title}' : w.title,
    idFor: (w) => w.id,
    toJson: (w) => w.toJson(),
    fallback: 'wbs',
    separator: '-',
  );

  Future<void> _syncCostRun(
    Directory projectDir,
    List<CostRunItemSpec> items,
  ) => _syncSplitEntities<CostRunItemSpec>(
    _costRunDir(projectDir),
    items,
    format: costRunItemFormat,
    labelFor: (r) => r.code.trim().isNotEmpty ? '${r.code} ${r.name}' : r.name,
    idFor: (r) => r.id,
    toJson: (r) => r.toJson(),
    fallback: 'run',
    separator: '-',
  );

  Future<void> _syncCostRisks(
    Directory projectDir,
    List<CostRiskItemSpec> items,
  ) => _syncSplitEntities<CostRiskItemSpec>(
    _costRisksDir(projectDir),
    items,
    format: costRiskItemFormat,
    labelFor: (r) =>
        r.code.trim().isNotEmpty ? '${r.code} ${r.title}' : r.title,
    idFor: (r) => r.id,
    toJson: (r) => r.toJson(),
    fallback: 'risk',
    separator: '-',
  );

  Future<void> _pruneEmptyCostArtifacts(Directory projectDir) async {
    final costDir = _costDir(projectDir);
    if (await costDir.exists()) {
      await SpecStorageIo.deleteIfExists(costDir);
    }
    final chatsDir = _chatsDir(projectDir);
    if (await chatsDir.exists()) {
      await Future.wait<void>([
        for (final stage in CostForgeStage.values)
          () async {
            final chatFile = _costStageChatFile(projectDir, stage);
            if (await chatFile.exists()) {
              await SpecStorageIo.deleteIfExists(chatFile);
            }
          }(),
      ]);
    }
  }

  Future<bool> _planProjectCostWrites({
    required Directory projectDir,
    required CostForgeSpec costSpec,
    required CostForgeSpec? prev,
    required bool assumeNew,
    required Map<String, _PendingAttachmentWrite> attachmentsToWrite,
    required List<Future<void>> writes,
  }) async {
    if (prev != null && identical(prev, costSpec)) return false;

    var touchedChats = false;
    final hasState = costSpec.hasContent;
    final prevHadState = prev != null && prev.hasContent;
    final costDirExisted =
        prevHadState || (!assumeNew && await _projectCostDir(projectDir).exists());
    final forceInit = hasState && (prev == null || !prevHadState || !costDirExisted);

    if (hasState) {
      if (forceInit ||
          prev == null ||
          !_hasSameCostAssumptions(prev, costSpec)) {
        writes.add(
          _writeJson(
            _projectCostAssumptionsFile(projectDir),
            _costAssumptionsToJson(costSpec),
          ),
        );
      }

      if (forceInit ||
          prev == null ||
          !listEquals(prev.coherenceIssues, costSpec.coherenceIssues)) {
        writes.add(
          _writeJson(_projectCostCoherenceIssuesFile(projectDir), <String, Object?>{
            'format': costCoherenceIssuesFormat,
            'version': storageVersion,
            'items': [for (final i in costSpec.coherenceIssues) i.toJson()],
          }),
        );
      }

      if ((forceInit && costSpec.wbsItems.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.wbsItems, costSpec.wbsItems)) {
        writes.add(
          _syncSplitEntities<CostWbsItemSpec>(
            _projectCostWbsDir(projectDir),
            costSpec.wbsItems,
            format: costWbsItemFormat,
            labelFor: (w) =>
                w.code.trim().isNotEmpty ? '${w.code} ${w.title}' : w.title,
            idFor: (w) => w.id,
            toJson: (w) => w.toJson(),
            fallback: 'wbs',
            separator: '-',
          ),
        );
      }

      if ((forceInit && costSpec.runItems.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.runItems, costSpec.runItems)) {
        writes.add(
          _syncSplitEntities<CostRunItemSpec>(
            _projectCostRunDir(projectDir),
            costSpec.runItems,
            format: costRunItemFormat,
            labelFor: (r) =>
                r.code.trim().isNotEmpty ? '${r.code} ${r.name}' : r.name,
            idFor: (r) => r.id,
            toJson: (r) => r.toJson(),
            fallback: 'run',
            separator: '-',
          ),
        );
      }

      if ((forceInit && costSpec.riskItems.isNotEmpty) ||
          prev == null ||
          !listEquals(prev.riskItems, costSpec.riskItems)) {
        writes.add(
          _syncSplitEntities<CostRiskItemSpec>(
            _projectCostRisksDir(projectDir),
            costSpec.riskItems,
            format: costRiskItemFormat,
            labelFor: (r) =>
                r.code.trim().isNotEmpty ? '${r.code} ${r.title}' : r.title,
            idFor: (r) => r.id,
            toJson: (r) => r.toJson(),
            fallback: 'risk',
            separator: '-',
          ),
        );
      }

      final changedStages = <CostForgeStage>[
        for (final stage in CostForgeStage.values)
          if (forceInit ||
              prev == null ||
              prev.stageStateFor(stage) != costSpec.stageStateFor(stage))
            stage,
      ];
      if (changedStages.isNotEmpty) {
        touchedChats = true;
        for (final stage in changedStages) {
          final state = costSpec.stageStateFor(stage);
          final serializedMessages = <Map<String, Object?>>[
            for (final msg in state.messages)
              _serializeChatMessage(msg, attachmentsToWrite),
          ];
          writes.add(
            _writeJson(_projectCostStageChatFile(projectDir, stage), <String, Object?>{
              'format': costStageChatFormat,
              'version': storageVersion,
              'data': <String, Object?>{
                'stage': state.stage.name,
                'status': state.status.name,
                'messages': serializedMessages,
                'stageSummary': state.stageSummary,
                'readyToAdvance': state.readyToAdvance,
              },
            }),
          );
        }
      }
    } else if (costDirExisted || prevHadState) {
      touchedChats = true;
      writes.add(_pruneEmptyProjectCostArtifacts(projectDir));
    }

    return touchedChats;
  }

  Future<void> _pruneEmptyProjectCostArtifacts(Directory projectDir) async {
    final costDir = _projectCostDir(projectDir);
    if (await costDir.exists()) {
      await SpecStorageIo.deleteIfExists(costDir);
    }
    final chatsDir = _chatsDir(projectDir);
    if (await chatsDir.exists()) {
      await Future.wait<void>([
        for (final stage in CostForgeStage.values)
          () async {
            final chatFile = _projectCostStageChatFile(projectDir, stage);
            if (await chatFile.exists()) {
              await SpecStorageIo.deleteIfExists(chatFile);
            }
          }(),
      ]);
    }
  }

  Future<CostForgeSpec> _loadProjectCostSpec({
    required Directory projectDir,
    required Directory attachmentsDir,
    required Map<dynamic, dynamic> manifestFallback,
  }) async {
    final dirExists = await _projectCostDir(projectDir).exists();
    final assumptionsFuture = _readOptionalJsonMap(
      _projectCostAssumptionsFile(projectDir),
    );
    final issuesFuture = _readOptionalJsonValue(
      _projectCostCoherenceIssuesFile(projectDir),
    );
    final wbsFuture = _loadSplitEntities<CostWbsItemSpec>(
      _projectCostWbsDir(projectDir),
      parseItem: CostWbsItemSpec.fromJson,
      idOf: (w) => w.id,
    );
    final runFuture = _loadSplitEntities<CostRunItemSpec>(
      _projectCostRunDir(projectDir),
      parseItem: CostRunItemSpec.fromJson,
      idOf: (r) => r.id,
    );
    final risksFuture = _loadSplitEntities<CostRiskItemSpec>(
      _projectCostRisksDir(projectDir),
      parseItem: CostRiskItemSpec.fromJson,
      idOf: (r) => r.id,
    );
    final stageFutures = <CostForgeStage, Future<Map<dynamic, dynamic>?>>{
      for (final stage in CostForgeStage.values)
        stage: _readOptionalJsonMap(_projectCostStageChatFile(projectDir, stage)),
    };

    await Future.wait<Object?>([
      assumptionsFuture,
      issuesFuture,
      wbsFuture,
      runFuture,
      risksFuture,
      for (final stage in CostForgeStage.values) stageFutures[stage]!,
    ]);

    final assumptionsMap = await assumptionsFuture;
    final issuesRaw = await issuesFuture;
    final wbsItems = await wbsFuture;
    final runItems = await runFuture;
    final riskItems = await risksFuture;

    final stageStates = <CostForgeStage, CostStageState>{};
    final hydrationFutures = <Future<void>>[];
    for (final stage in CostForgeStage.values) {
      final rawWrapper = await stageFutures[stage]!;
      if (rawWrapper != null) {
        final rawData = rawWrapper['data'] is Map
            ? rawWrapper['data']
            : rawWrapper;
        hydrationFutures.add(
          _deserializeCostStageState(
            rawData,
            fallbackStage: stage,
            attachmentsDir: attachmentsDir,
          ).then((state) => stageStates[stage] = state),
        );
      }
    }
    if (hydrationFutures.isNotEmpty) {
      await Future.wait<void>(hydrationFutures);
    }

    final hasModular =
        dirExists ||
        assumptionsMap != null ||
        issuesRaw != null ||
        wbsItems.isNotEmpty ||
        runItems.isNotEmpty ||
        riskItems.isNotEmpty ||
        stageStates.isNotEmpty;

    if (hasModular) {
      final base = CostForgeSpec.fromJson(
        _extractCostAssumptionsPayload(assumptionsMap),
      );
      return base.copyWith(
        wbsItems: _deduplicateById(
          wbsItems,
          idOf: (w) => w.id,
          withId: (w, id) => w.copyWith(id: id),
        ),
        runItems: _deduplicateById(
          runItems,
          idOf: (r) => r.id,
          withId: (r, id) => r.copyWith(id: id),
        ),
        riskItems: _deduplicateById(
          riskItems,
          idOf: (r) => r.id,
          withId: (r, id) => r.copyWith(id: id),
        ),
        stageStates: stageStates,
        coherenceIssues: _parseCostCoherenceIssues(issuesRaw),
      );
    }
    if (manifestFallback['projectCostSpec'] != null) {
      return CostForgeSpec.fromJson(manifestFallback['projectCostSpec']);
    }
    return CostForgeSpec.empty;
  }

  Future<void> _syncSplitEntities<T>(
    Directory dir,
    List<T> items, {
    required String format,
    required String Function(T item) labelFor,
    required String Function(T item) idFor,
    required Map<String, Object?> Function(T item) toJson,
    required String fallback,
    String separator = '-',
  }) async {
    final paths = await SpecStoragePaths.files(
      dir,
      formats: {format},
      assumeNew: _activeSaveOptions?.assumeNewProjectDir ?? false,
    );
    if (items.isEmpty) {
      await paths.prune({});
      final orderFile = File('${dir.path}${Platform.pathSeparator}_order.json');
      if (await orderFile.exists()) await orderFile.delete();
      return;
    }

    final fileMap = paths.assign(
      items,
      idFor: idFor,
      baseFor: (item) => SpecStorageSlug.slugify(
        labelFor(item),
        fallback: fallback,
        separator: separator,
      ),
      extension: '.json',
    );

    final writes = <Future<void>>[];
    final orderFile = File('${dir.path}${Platform.pathSeparator}_order.json');
    writes.add(
      _writeJson(orderFile, <String, Object?>{
        'format': orderFormat,
        'version': storageVersion,
        'ids': [for (final item in items) idFor(item)],
      }),
    );

    for (final entry in fileMap.entries) {
      writes.add(
        _writeJson(
          File('${dir.path}${Platform.pathSeparator}${entry.key}'),
          <String, Object?>{
            'format': format,
            'version': storageVersion,
            'data': toJson(entry.value),
          },
        ),
      );
    }

    await Future.wait(writes);
    await paths.prune(fileMap.keys.toSet());
  }

  /// Seuil minimal de features au-delà duquel [loadProject] déporte les lectures
  /// et le décodage JSON/YAML dans un [Isolate] dédié.
  static const int _isolateLoadFeatureThreshold = 3;

  /// Concurrence maximale pour le chargement parallèle des features d'un projet.
  static const int _featureLoadConcurrency = 6;

  static Future<List<R>> _mapWithConcurrency<T, R>(
    List<T> items,
    int concurrency,
    Future<R> Function(T item) mapper,
  ) async {
    if (items.isEmpty) return <R>[];
    if (items.length == 1 || concurrency <= 1) {
      return <R>[for (final item in items) await mapper(item)];
    }
    final results = List<R?>.filled(items.length, null);
    var nextIndex = 0;
    final workerCount = items.length < concurrency ? items.length : concurrency;

    Future<void> runWorker() async {
      while (true) {
        final idx = nextIndex++;
        if (idx >= items.length) return;
        results[idx] = await mapper(items[idx]);
      }
    }

    await Future.wait<void>([
      for (var w = 0; w < workerCount; w++) runWorker(),
    ]);
    return <R>[for (final r in results) r as R];
  }

  /// Charge un projet depuis son [projectId], ou retourne `null` s'il est introuvable.
  Future<SpecForgeProject?> loadProject(String projectId) {
    return _enqueueProjectOp(projectId, () async {
      final projectDir = await _findExistingProjectDir(projectId);
      if (projectDir == null) {
        final legacyFile = await _findLegacyProjectFile(projectId);
        if (legacyFile == null || !await legacyFile.exists()) return null;
        final legacyRaw = jsonDecode(await legacyFile.readAsString());
        return SpecForgeProject.fromJson(legacyRaw);
      }
      final manifestFile = _projectManifestFile(projectDir);
      if (!await manifestFile.exists()) return null;

      final manifestRaw = await SpecStorageReader.readJson(manifestFile);
      if (manifestRaw is! Map) {
        throw const FormatException('project.json doit être un objet JSON.');
      }

      final specDirExists = await _specDir(projectDir).exists();
      final uxDirExists = await _uxDir(projectDir).exists();
      final qaDirExists = await _qaDir(projectDir).exists();
      final costDirExists = await _costDir(projectDir).exists();
      final initiativesDirExists = await _initiativesDir(projectDir).exists();
      if (!specDirExists &&
          !uxDirExists &&
          !qaDirExists &&
          !costDirExists &&
          !initiativesDirExists &&
          (manifestRaw['format'] == legacyProjectFormat ||
              manifestRaw.containsKey('lexicon') ||
              manifestRaw.containsKey('businessObjects'))) {
        return SpecForgeProject.fromJson(manifestRaw);
      }

      final declaredFeatures = _parseManifestCount(
        manifestRaw['specFeatureCount'],
      );
      final useIsolate =
          initiativesDirExists &&
          declaredFeatures >= _isolateLoadFeatureThreshold;

      final ({SpecForgeProject project, bool cacheSnapshot}) loaded;
      if (useIsolate) {
        loaded = await _loadProjectInIsolate(
          rootPath: rootDirectory.path,
          projectDirPath: projectDir.path,
          manifestRaw: manifestRaw,
          specDirExists: specDirExists,
          initiativesDirExists: initiativesDirExists,
        );
      } else {
        loaded = await _loadProjectFromDir(
          projectDir: projectDir,
          manifestRaw: manifestRaw,
          specDirExists: specDirExists,
          initiativesDirExists: initiativesDirExists,
        );
      }

      if (loaded.cacheSnapshot) {
        _persistedSnapshots[loaded.project.id] = loaded.project;
      }
      return loaded.project;
    });
  }

  static Future<({SpecForgeProject project, bool cacheSnapshot})>
  _loadProjectInIsolate({
    required String rootPath,
    required String projectDirPath,
    required Map<dynamic, dynamic> manifestRaw,
    required bool specDirExists,
    required bool initiativesDirExists,
  }) => Isolate.run(
    () => SpecProjectStore(Directory(rootPath))._loadProjectFromDir(
      projectDir: Directory(projectDirPath),
      manifestRaw: manifestRaw,
      specDirExists: specDirExists,
      initiativesDirExists: initiativesDirExists,
    ),
  );

  Future<({SpecForgeProject project, bool cacheSnapshot})> _loadProjectFromDir({
    required Directory projectDir,
    required Map<dynamic, dynamic> manifestRaw,
    required bool specDirExists,
    required bool initiativesDirExists,
  }) async {
    final id = (manifestRaw['id'] as String?)?.trim() ?? '';
    final name = (manifestRaw['name'] as String?)?.trim() ?? '';
    final initialIdea = (manifestRaw['initialIdea'] as String?)?.trim() ?? '';
    final now = DateTime.now().toUtc();
    final createdAt = _parseDateTime(manifestRaw['createdAt']) ?? now;
    final updatedAt = _parseDateTime(manifestRaw['updatedAt']) ?? createdAt;
    final currentStage = SpecForgeStage.fromJson(manifestRaw['currentStage']);

    final attachmentsDir = _attachmentsDir(projectDir);

    final lexiconFuture = _readOptionalJsonMap(_lexiconFile(projectDir));
    final briefDocsFuture = _readOptionalJsonMap(
      _briefDocumentsFile(projectDir),
    );
    final prefsFuture = _readOptionalJsonMap(
      _modelPreferencesFile(projectDir),
    );
    final lexiconChatFuture = _readOptionalJsonMap(
      _stageChatFile(projectDir, SpecForgeStage.lexicon),
    );
    final portfolioChatFuture = _readOptionalJsonMap(
      _portfolioChatFile(projectDir),
    );
    final globalChatFuture = _readOptionalJsonMap(
      _globalChatFile(projectDir),
    );
    final portfolioFuture = _loadInitiativesPortfolio(
      projectDir: projectDir,
      attachmentsDir: attachmentsDir,
      manifestFallback: manifestRaw,
    );
    final projectCostFuture = _loadProjectCostSpec(
      projectDir: projectDir,
      attachmentsDir: attachmentsDir,
      manifestFallback: manifestRaw,
    );

    await Future.wait<Object?>([
      lexiconFuture,
      briefDocsFuture,
      prefsFuture,
      lexiconChatFuture,
      portfolioChatFuture,
      globalChatFuture,
      portfolioFuture,
      projectCostFuture,
    ]);

    final lexiconMap = await lexiconFuture;
    final briefDocsMap = await briefDocsFuture;
    final prefsMap = await prefsFuture;
    final lexiconChatWrapper = await lexiconChatFuture;
    final portfolioChatMap = await portfolioChatFuture;
    final globalChatMap = await globalChatFuture;
    final loadedPortfolio = await portfolioFuture;
    final loadedProjectCostSpec = await projectCostFuture;

    late final SpecStageState lexiconStageState;
    late final List<SpecChatMessage> portfolioChatMessages;
    late final List<SpecChatMessage> globalChatMessages;
    late final List<VibeChatAttachment> briefDocuments;

    await Future.wait<void>([
      (() async {
        final rawData = lexiconChatWrapper?['data'];
        if (rawData != null) {
          lexiconStageState = await _deserializeStageState(
            rawData,
            fallbackStage: SpecForgeStage.lexicon,
            attachmentsDir: attachmentsDir,
          );
        } else {
          lexiconStageState = SpecStageState(stage: SpecForgeStage.lexicon);
        }
      })(),
      _deserializeChatMessages(
        portfolioChatMap?['items'],
        attachmentsDir: attachmentsDir,
      ).then((msgs) => portfolioChatMessages = msgs),
      _deserializeChatMessages(
        globalChatMap?['items'],
        attachmentsDir: attachmentsDir,
      ).then((msgs) => globalChatMessages = msgs),
      _deserializeAttachments(
        briefDocsMap?['items'] ?? manifestRaw['briefDocuments'],
        attachmentsDir: attachmentsDir,
      ).then((docs) => briefDocuments = docs),
    ]);
    final briefIndex = SpecBriefIndex.fromJson(
      briefDocsMap?['briefIndex'] ?? manifestRaw['briefIndex'],
    );

    final List<SpecInitiative> initiatives;
    final bool loadedFromLegacyInline;
    if (loadedPortfolio != null && loadedPortfolio.initiatives.isNotEmpty) {
      initiatives = loadedPortfolio.initiatives;
      loadedFromLegacyInline = loadedPortfolio.loadedFromLegacyInline;
    } else {
      // Migration automatique transparente des projets v1..v3 (sans dossier initiatives/).
      final rootLoaded = await _loadFeatureArtifacts(
        baseDir: projectDir,
        attachmentsDir: attachmentsDir,
        metadataSeed: SpecFeatureSpec.createDefault(
          currentStage: currentStage,
          disabledSpecStages: SpecFeatureSpec.parseDisabledSpecStages(
            manifestRaw['disabledSpecStages'],
          ),
        ),
        manifestFallback: manifestRaw,
      );
      initiatives = <SpecInitiative>[
        SpecInitiative.createDefault(
          feature: _withFeatureRegistries(
            rootLoaded.feature,
            manifestRaw,
            rawModeration: manifestRaw['featureReverseSpecModeration'],
          ),
        ),
      ];
      loadedFromLegacyInline = rootLoaded.loadedFromLegacyInline;
    }

    final project = SpecForgeProject(
      id: id,
      name: name,
      initialIdea: initialIdea,
      createdAt: createdAt,
      updatedAt: updatedAt,
      lexicon: SpecLexicon.fromJson(lexiconMap?['data']),
      lexiconStageState: lexiconStageState,
      businessObjectModelPreferences: BusinessObjectModelPreferences.fromJson(
        prefsMap?['data'],
      ),
      globalChatMessages: globalChatMessages,
      portfolioChatMessages: portfolioChatMessages,
      briefDocuments: briefDocuments,
      briefIndex: briefIndex,
      projectAudit: ProjectAuditSpec.fromJson(manifestRaw['projectAudit']),
      projectCostSpec: loadedProjectCostSpec,
      reverseSpecModeration: ReverseSpecModerationRegistry.fromJson(
        manifestRaw['reverseSpecModeration'],
      ),
      reverseSpecAuditReport: ReverseSpecAuditReport.fromJsonOrNull(
        manifestRaw['reverseSpecAuditReport'],
      ),
      initiatives: initiatives,
      activeFeatureId: (manifestRaw['activeFeatureId'] as String?)?.trim(),
    );
    project.validate();
    return (
      project: project,
      cacheSnapshot:
          (specDirExists || initiativesDirExists) && !loadedFromLegacyInline,
    );
  }

  Future<({List<SpecInitiative> initiatives, bool loadedFromLegacyInline})?>
  _loadInitiativesPortfolio({
    required Directory projectDir,
    required Directory attachmentsDir,
    required Map<dynamic, dynamic> manifestFallback,
  }) async {
    final initiativesDir = _initiativesDir(projectDir);
    if (!await initiativesDir.exists()) return null;

    final initSubdirs = <Directory>[];
    await for (final entity in initiativesDir.list(followLinks: false)) {
      if (entity is Directory && await _initiativeMetaFile(entity).exists()) {
        initSubdirs.add(entity);
      }
    }
    if (initSubdirs.isEmpty) return null;

    initSubdirs.sort(
      (a, b) => SpecStorageIo.fileNameOf(
        a.path,
      ).toLowerCase().compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );

    // 1. Découverte parallèle des métadonnées d'initiatives et de leurs dossiers features.
    final initDrafts = await _mapWithConcurrency<
      Directory,
      ({
        Map<dynamic, dynamic> rawInitData,
        Directory featuresDir,
        List<Directory> featSubdirs,
      })?
    >(initSubdirs, _featureLoadConcurrency, (initDir) async {
      final rawInitWrapper = await _readOptionalJsonMap(
        _initiativeMetaFile(initDir),
      );
      final rawInitData = rawInitWrapper?['data'] is Map
          ? rawInitWrapper!['data'] as Map
          : rawInitWrapper;
      if (rawInitData == null) return null;

      final featuresDir = _initiativeFeaturesDir(initDir);
      final featSubdirs = <Directory>[];
      if (await featuresDir.exists()) {
        await for (final entity in featuresDir.list(followLinks: false)) {
          if (entity is Directory && await _featureMetaFile(entity).exists()) {
            featSubdirs.add(entity);
          }
        }
      }
      featSubdirs.sort(
        (a, b) => SpecStorageIo.fileNameOf(a.path).toLowerCase().compareTo(
          SpecStorageIo.fileNameOf(b.path).toLowerCase(),
        ),
      );
      return (
        rawInitData: rawInitData,
        featuresDir: featuresDir,
        featSubdirs: featSubdirs,
      );
    });

    final validDrafts = [for (final d in initDrafts) ?d];
    if (validDrafts.isEmpty) return null;

    // 2. Chargement des features avec concurrence bornée globale sur tout le projet.
    final featureTasks = <({int initIdx, Directory featDir})>[
      for (var i = 0; i < validDrafts.length; i++)
        for (final featDir in validDrafts[i].featSubdirs)
          (initIdx: i, featDir: featDir),
    ];

    final loadedFeatureResults = await _mapWithConcurrency<
      ({int initIdx, Directory featDir}),
      ({int initIdx, SpecFeatureSpec feature, bool loadedFromLegacyInline})?
    >(featureTasks, _featureLoadConcurrency, (task) async {
      final rawFeatWrapper = await _readOptionalJsonMap(
        _featureMetaFile(task.featDir),
      );
      final rawFeatData = rawFeatWrapper?['data'] is Map
          ? rawFeatWrapper!['data'] as Map
          : rawFeatWrapper;
      if (rawFeatData == null) return null;
      final featId = (rawFeatData['id'] as String?)?.trim() ?? '';
      final featName = (rawFeatData['name'] as String?)?.trim() ?? '';
      if (featId.isEmpty || featName.isEmpty) return null;
      final seed = SpecFeatureSpec(
        id: featId,
        code: (rawFeatData['code'] as String?)?.trim() ?? '',
        name: featName,
        description: (rawFeatData['description'] as String?)?.trim() ?? '',
        targetRelease: (rawFeatData['targetRelease'] as String?)?.trim() ?? '',
        priority: RequirementPriority.fromJson(rawFeatData['priority']),
        status: SpecPortfolioStatus.fromJson(rawFeatData['status']),
        handoff: SpecFeatureHandoff.fromJson(rawFeatData['handoff']),
        screensScope: SpecScreensScope.fromJson(rawFeatData['screensScope']),
        currentStage: SpecForgeStage.fromJson(rawFeatData['currentStage']),
        disabledSpecStages: SpecFeatureSpec.parseDisabledSpecStages(
          rawFeatData['disabledSpecStages'],
        ),
      );
      final artifactsBaseDir = seed.usesProjectRootStorage
          ? projectDir
          : task.featDir;
      final loaded = await _loadFeatureArtifacts(
        baseDir: artifactsBaseDir,
        attachmentsDir: attachmentsDir,
        metadataSeed: seed,
        manifestFallback: seed.usesProjectRootStorage ? manifestFallback : null,
      );
      return (
        initIdx: task.initIdx,
        feature: _withFeatureRegistries(
          loaded.feature,
          rawFeatData,
          rawModeration: rawFeatData['reverseSpecModeration'],
        ),
        loadedFromLegacyInline: loaded.loadedFromLegacyInline,
      );
    });

    var anyLegacyInline = false;
    final featuresByInit = List<List<SpecFeatureSpec>>.generate(
      validDrafts.length,
      (_) => <SpecFeatureSpec>[],
    );
    for (final res in loadedFeatureResults) {
      if (res == null) continue;
      if (res.loadedFromLegacyInline) anyLegacyInline = true;
      featuresByInit[res.initIdx].add(res.feature);
    }

    final parsedInitiatives = <SpecInitiative>[];
    for (var i = 0; i < validDrafts.length; i++) {
      final orderedFeatures = await _orderByOrderJson<SpecFeatureSpec>(
        validDrafts[i].featuresDir,
        featuresByInit[i],
        idOf: (f) => f.id,
      );
      parsedInitiatives.add(
        SpecInitiative.fromMetadataJson(
          validDrafts[i].rawInitData,
          features: orderedFeatures,
        ),
      );
    }

    if (parsedInitiatives.isEmpty) return null;
    final orderedInitiatives = await _orderByOrderJson<SpecInitiative>(
      initiativesDir,
      parsedInitiatives,
      idOf: (i) => i.id,
    );
    return (
      initiatives: orderedInitiatives,
      loadedFromLegacyInline: anyLegacyInline,
    );
  }

  /// Restaure le registre de modération [rawModeration] de la feature et ses états
  /// de réalisation enregistrés dans [metadata] (déduits de l'audit Reverse pour
  /// une feature antérieure à leur apparition), ainsi que ses constats de clôture.
  static SpecFeatureSpec _withFeatureRegistries(
    SpecFeatureSpec loaded,
    Map<dynamic, dynamic> metadata, {
    required Object? rawModeration,
  }) {
    final feature = loaded.copyWith(
      reverseSpecModeration: ReverseSpecModerationRegistry.fromJson(
        rawModeration,
      ),
      existingFingerprints: SpecFeatureSpec.parseExistingFingerprints(
        metadata['existingFingerprints'],
      ),
      closures: FeatureClosureRecord.parseList(metadata['closures']),
    );
    final states = ImplementationState.tryParseMap(
      metadata['implementationStates'],
    );
    return states != null
        ? feature.copyWith(implementationStates: states)
        : feature.withInferredImplementationStates();
  }

  Future<List<T>> _orderByOrderJson<T>(
    Directory dir,
    List<T> items, {
    required String Function(T item) idOf,
  }) async {
    if (items.length <= 1 || !await dir.exists()) return items;
    final orderFile = File('${dir.path}${Platform.pathSeparator}_order.json');
    if (!await orderFile.exists()) return items;
    try {
      final rawOrder = jsonDecode(await orderFile.readAsString());
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return items;
      final byId = <String, T>{for (final item in items) idOf(item): item};
      final ordered = <T>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final item in items) {
        if (placed.add(idOf(item))) {
          ordered.add(item);
        }
      }
      return ordered;
    } catch (_) {
      return items;
    }
  }

  Future<({SpecFeatureSpec feature, bool loadedFromLegacyInline})>
  _loadFeatureArtifacts({
    required Directory baseDir,
    required Directory attachmentsDir,
    required SpecFeatureSpec metadataSeed,
    Map<dynamic, dynamic>? manifestFallback,
  }) async {
    final uxDirExists = await _uxDir(baseDir).exists();
    final qaDirExists = await _qaDir(baseDir).exists();
    final costDirExists = await _costDir(baseDir).exists();

    final visionFuture = _readOptionalJsonMap(_visionFile(baseDir));
    final cdcFuture = _readOptionalJsonMap(_cahierDesChargesFile(baseDir));
    final eventStormingFuture = _loadEventStorming(baseDir);
    final impactAnalysisFuture = _readOptionalJsonMap(
      _impactAnalysisFile(baseDir),
    );
    final objectsFuture = _loadSplitEntities<BusinessObjectSpec>(
      _businessObjectsDir(baseDir),
      parseItem: BusinessObjectSpec.fromJson,
      idOf: (o) => o.id,
    );
    final exampleMapsFuture = _loadSplitEntities<ExampleMapStory>(
      _exampleMapsDir(baseDir),
      parseItem: ExampleMapStory.fromJson,
      idOf: (s) => s.id,
    );
    final rulesFuture = _loadSplitEntities<BusinessRuleSpec>(
      _businessRulesDir(baseDir),
      parseItem: BusinessRuleSpec.fromJson,
      idOf: (r) => r.id,
    );
    final issuesFuture = _readOptionalJsonMap(_coherenceIssuesFile(baseDir));
    final syncBaselinesFuture = _readOptionalJsonMap(
      _objectSyncBaselinesFile(baseDir),
    );
    final stageFutures = <SpecForgeStage, Future<Map<dynamic, dynamic>?>>{
      for (final stage in SpecFeatureSpec.featureScopedStages)
        stage: _readOptionalJsonMap(_stageChatFile(baseDir, stage)),
    };

    final uxNavFuture = _readOptionalJsonMap(_uxNavigationFile(baseDir));
    final uxIssuesFuture = _readOptionalJsonValue(
      _uxCoherenceIssuesFile(baseDir),
    );
    final uxJourneysFuture = _loadSplitEntities<UxJourneySpec>(
      _uxJourneysDir(baseDir),
      parseItem: UxJourneySpec.fromJson,
      idOf: (j) => j.id,
    );
    final uxScreensFuture = _loadSplitEntities<UxScreenSpec>(
      _uxScreensDir(baseDir),
      parseItem: UxScreenSpec.fromJson,
      idOf: (s) => s.id,
    );
    final uxDocumentsFuture = _loadSplitEntities<UxDocumentSpec>(
      _uxDocumentsDir(baseDir),
      parseItem: UxDocumentSpec.fromJson,
      idOf: (d) => d.id,
    );
    final uxStageFutures = <UxForgeStage, Future<Map<dynamic, dynamic>?>>{
      for (final stage in UxForgeStage.values)
        stage: _readOptionalJsonMap(_uxStageChatFile(baseDir, stage)),
    };

    final qaMetaFuture = _readOptionalJsonMap(_qaMetaFile(baseDir));
    final qaIssuesFuture = _readOptionalJsonValue(
      _qaCoherenceIssuesFile(baseDir),
    );
    final qaStepCatalogFuture = _readOptionalJsonValue(
      _qaStepCatalogFile(baseDir),
    );
    final qaTestRunsFuture = _readOptionalJsonMap(_qaTestRunsFile(baseDir));
    final qaFixturesFuture = _loadSplitEntities<QaFixtureSpec>(
      _qaFixturesDir(baseDir),
      parseItem: QaFixtureSpec.fromJson,
      idOf: (f) => f.id,
    );
    final qaFeaturesFuture = _loadSplitEntities<GherkinFeatureSpec>(
      _qaFeaturesDir(baseDir),
      parseItem: GherkinFeatureSpec.fromJson,
      idOf: (f) => f.id,
    );
    final qaTddSuitesFuture = _loadSplitEntities<TddTestSuiteSpec>(
      _qaTddSuitesDir(baseDir),
      parseItem: TddTestSuiteSpec.fromJson,
      idOf: (s) => s.id,
    );
    final qaStageFutures = <QaForgeStage, Future<Map<dynamic, dynamic>?>>{
      for (final stage in QaForgeStage.values)
        stage: _readOptionalJsonMap(_qaStageChatFile(baseDir, stage)),
    };

    final costAssumptionsFuture = _readOptionalJsonMap(
      _costAssumptionsFile(baseDir),
    );
    final costIssuesFuture = _readOptionalJsonValue(
      _costCoherenceIssuesFile(baseDir),
    );
    final costWbsFuture = _loadSplitEntities<CostWbsItemSpec>(
      _costWbsDir(baseDir),
      parseItem: CostWbsItemSpec.fromJson,
      idOf: (w) => w.id,
    );
    final costRunFuture = _loadSplitEntities<CostRunItemSpec>(
      _costRunDir(baseDir),
      parseItem: CostRunItemSpec.fromJson,
      idOf: (r) => r.id,
    );
    final costRisksFuture = _loadSplitEntities<CostRiskItemSpec>(
      _costRisksDir(baseDir),
      parseItem: CostRiskItemSpec.fromJson,
      idOf: (r) => r.id,
    );
    final costStageFutures = <CostForgeStage, Future<Map<dynamic, dynamic>?>>{
      for (final stage in CostForgeStage.values)
        stage: _readOptionalJsonMap(_costStageChatFile(baseDir, stage)),
    };

    await Future.wait<Object?>([
      visionFuture,
      cdcFuture,
      eventStormingFuture,
      impactAnalysisFuture,
      objectsFuture,
      exampleMapsFuture,
      rulesFuture,
      issuesFuture,
      syncBaselinesFuture,
      uxNavFuture,
      uxIssuesFuture,
      uxJourneysFuture,
      uxScreensFuture,
      uxDocumentsFuture,
      qaMetaFuture,
      qaIssuesFuture,
      qaStepCatalogFuture,
      qaTestRunsFuture,
      qaFixturesFuture,
      qaFeaturesFuture,
      qaTddSuitesFuture,
      costAssumptionsFuture,
      costIssuesFuture,
      costWbsFuture,
      costRunFuture,
      costRisksFuture,
      for (final stage in SpecFeatureSpec.featureScopedStages)
        stageFutures[stage]!,
      for (final stage in UxForgeStage.values) uxStageFutures[stage]!,
      for (final stage in QaForgeStage.values) qaStageFutures[stage]!,
      for (final stage in CostForgeStage.values) costStageFutures[stage]!,
    ]);

    final visionMap = await visionFuture;
    final cdcMap = await cdcFuture;
    final eventStorming = await eventStormingFuture;
    final impactAnalysisMap = await impactAnalysisFuture;
    final businessObjects = BusinessObjectSpec.normalizeList(
      await objectsFuture,
    );
    final exampleMappings = await exampleMapsFuture;
    final businessRules = await rulesFuture;
    final issuesMap = await issuesFuture;
    final syncBaselinesMap = await syncBaselinesFuture;
    final uxNavMap = await uxNavFuture;
    final uxIssuesRaw = await uxIssuesFuture;
    final uxJourneys = await uxJourneysFuture;
    final uxScreens = await uxScreensFuture;
    final uxDocuments = await uxDocumentsFuture;
    final qaMetaMap = await qaMetaFuture;
    final qaIssuesRaw = await qaIssuesFuture;
    final qaStepCatalogRaw = await qaStepCatalogFuture;
    final qaTestRunsMap = await qaTestRunsFuture;
    final qaFixtures = await qaFixturesFuture;
    final qaFeatures = await qaFeaturesFuture;
    final qaTddSuites = await qaTddSuitesFuture;
    final costAssumptionsMap = await costAssumptionsFuture;
    final costIssuesRaw = await costIssuesFuture;
    final costWbsItems = await costWbsFuture;
    final costRunItems = await costRunFuture;
    final costRiskItems = await costRisksFuture;

    final stageStates = <SpecForgeStage, SpecStageState>{};
    final uxStageStates = <UxForgeStage, UxStageState>{};
    final qaStageStates = <QaForgeStage, QaStageState>{};
    final costStageStates = <CostForgeStage, CostStageState>{};
    final hydrationFutures = <Future<void>>[];

    for (final stage in SpecFeatureSpec.featureScopedStages) {
      final rawStageWrapper = await stageFutures[stage]!;
      final rawStageData = rawStageWrapper?['data'];
      if (rawStageData != null) {
        hydrationFutures.add(
          _deserializeStageState(
            rawStageData,
            fallbackStage: stage,
            attachmentsDir: attachmentsDir,
          ).then((state) => stageStates[stage] = state),
        );
      }
    }

    for (final stage in UxForgeStage.values) {
      final rawUxWrapper = await uxStageFutures[stage]!;
      if (rawUxWrapper != null) {
        final rawUxData = rawUxWrapper['data'] is Map
            ? rawUxWrapper['data']
            : rawUxWrapper;
        hydrationFutures.add(
          _deserializeUxStageState(
            rawUxData,
            fallbackStage: stage,
            attachmentsDir: attachmentsDir,
          ).then((state) => uxStageStates[stage] = state),
        );
      }
    }

    for (final stage in QaForgeStage.values) {
      final rawQaWrapper = await qaStageFutures[stage]!;
      if (rawQaWrapper != null) {
        final rawQaData = rawQaWrapper['data'] is Map
            ? rawQaWrapper['data']
            : rawQaWrapper;
        hydrationFutures.add(
          _deserializeQaStageState(
            rawQaData,
            fallbackStage: stage,
            attachmentsDir: attachmentsDir,
          ).then((state) => qaStageStates[stage] = state),
        );
      }
    }

    for (final stage in CostForgeStage.values) {
      final rawCostWrapper = await costStageFutures[stage]!;
      if (rawCostWrapper != null) {
        final rawCostData = rawCostWrapper['data'] is Map
            ? rawCostWrapper['data']
            : rawCostWrapper;
        hydrationFutures.add(
          _deserializeCostStageState(
            rawCostData,
            fallbackStage: stage,
            attachmentsDir: attachmentsDir,
          ).then((state) => costStageStates[stage] = state),
        );
      }
    }

    await Future.wait(hydrationFutures);

    final hasModularUx =
        uxDirExists ||
        uxNavMap != null ||
        uxIssuesRaw != null ||
        uxJourneys.isNotEmpty ||
        uxScreens.isNotEmpty ||
        uxDocuments.isNotEmpty ||
        uxStageStates.isNotEmpty;

    final UxForgeSpec uxSpec;
    var loadedFromLegacyInlineUx = false;
    if (hasModularUx) {
      final rawCurrentUxStage =
          uxNavMap?['currentStage'] ??
          (uxNavMap?['data'] is Map
              ? (uxNavMap!['data'] as Map)['currentStage']
              : null) ??
          manifestFallback?['currentUxStage'];
      uxSpec = UxForgeSpec(
        currentStage: UxForgeStage.fromJson(rawCurrentUxStage),
        journeys: uxJourneys,
        navigation: UxNavigationSpec.fromJson(
          _extractUxNavigationPayload(uxNavMap),
        ),
        screens: uxScreens,
        documents: uxDocuments,
        stageStates: uxStageStates,
        coherenceIssues: _parseUxCoherenceIssues(uxIssuesRaw),
      );
    } else if (manifestFallback?['uxSpec'] != null) {
      uxSpec = UxForgeSpec.fromJson(manifestFallback!['uxSpec']);
      loadedFromLegacyInlineUx = uxSpec != UxForgeSpec.empty;
    } else if (manifestFallback?['currentUxStage'] != null) {
      uxSpec = UxForgeSpec(
        currentStage: UxForgeStage.fromJson(
          manifestFallback!['currentUxStage'],
        ),
      );
      loadedFromLegacyInlineUx = uxSpec != UxForgeSpec.empty;
    } else {
      uxSpec = UxForgeSpec.empty;
    }

    final hasModularQa =
        qaDirExists ||
        qaMetaMap != null ||
        qaIssuesRaw != null ||
        qaStepCatalogRaw != null ||
        qaFixtures.isNotEmpty ||
        qaFeatures.isNotEmpty ||
        qaTddSuites.isNotEmpty ||
        qaStageStates.isNotEmpty;

    final QaForgeSpec qaSpec;
    var loadedFromLegacyInlineQa = false;
    if (hasModularQa) {
      final rawCurrentQaStage =
          qaMetaMap?['currentStage'] ??
          (qaMetaMap?['data'] is Map
              ? (qaMetaMap!['data'] as Map)['currentStage']
              : null) ??
          manifestFallback?['currentQaStage'];
      final rawGherkinLanguage =
          qaMetaMap?['gherkinLanguage'] ??
          (qaMetaMap?['data'] is Map
              ? (qaMetaMap!['data'] as Map)['gherkinLanguage']
              : null);
      qaSpec = QaForgeSpec(
        currentStage: QaForgeStage.fromJson(rawCurrentQaStage),
        gherkinLanguage: GherkinKeywordLanguage.fromJson(rawGherkinLanguage),
        fixtures: _deduplicateById(
          qaFixtures,
          idOf: (f) => f.id,
          withId: (f, id) => f.copyWith(id: id),
        ),
        features: _deduplicateById(
          qaFeatures,
          idOf: (f) => f.id,
          withId: (f, id) => f.copyWith(id: id),
        ),
        tddSuites: _deduplicateById(
          qaTddSuites,
          idOf: (s) => s.id,
          withId: (s, id) => s.copyWith(id: id),
        ),
        stepCatalog: _parseQaStepCatalog(qaStepCatalogRaw),
        testRuns: QaTestRun.mapFromJson(qaTestRunsMap?['items']),
        stageStates: qaStageStates,
        coherenceIssues: _parseQaCoherenceIssues(qaIssuesRaw),
      );
    } else if (manifestFallback?['qaSpec'] != null) {
      qaSpec = QaForgeSpec.fromJson(manifestFallback!['qaSpec']);
      loadedFromLegacyInlineQa = qaSpec != QaForgeSpec.empty;
    } else if (manifestFallback?['currentQaStage'] != null) {
      qaSpec = QaForgeSpec(
        currentStage: QaForgeStage.fromJson(
          manifestFallback!['currentQaStage'],
        ),
      );
      loadedFromLegacyInlineQa = qaSpec != QaForgeSpec.empty;
    } else {
      qaSpec = QaForgeSpec.empty;
    }

    final hasModularCost =
        costDirExists ||
        costAssumptionsMap != null ||
        costIssuesRaw != null ||
        costWbsItems.isNotEmpty ||
        costRunItems.isNotEmpty ||
        costRiskItems.isNotEmpty ||
        costStageStates.isNotEmpty;

    final CostForgeSpec costSpec;
    var loadedFromLegacyInlineCost = false;
    if (hasModularCost) {
      final baseCostSpec = CostForgeSpec.fromJson(
        _extractCostAssumptionsPayload(
          costAssumptionsMap,
          fallbackStage: manifestFallback?['currentCostStage'],
        ),
      );
      costSpec = baseCostSpec.copyWith(
        wbsItems: _deduplicateById(
          costWbsItems,
          idOf: (w) => w.id,
          withId: (w, id) => w.copyWith(id: id),
        ),
        runItems: _deduplicateById(
          costRunItems,
          idOf: (r) => r.id,
          withId: (r, id) => r.copyWith(id: id),
        ),
        riskItems: _deduplicateById(
          costRiskItems,
          idOf: (r) => r.id,
          withId: (r, id) => r.copyWith(id: id),
        ),
        stageStates: costStageStates,
        coherenceIssues: _parseCostCoherenceIssues(costIssuesRaw),
      );
    } else if (manifestFallback?['costSpec'] != null) {
      costSpec = CostForgeSpec.fromJson(manifestFallback!['costSpec']);
      loadedFromLegacyInlineCost = costSpec.hasContent;
    } else if (manifestFallback?['currentCostStage'] != null) {
      costSpec = CostForgeSpec(
        currentStage: CostForgeStage.fromJson(
          manifestFallback!['currentCostStage'],
        ),
      );
      loadedFromLegacyInlineCost = costSpec.hasContent;
    } else {
      costSpec = CostForgeSpec.empty;
    }

    final rawIssues = issuesMap?['items'];
    final rawSyncBaselines = syncBaselinesMap != null
        ? (syncBaselinesMap.containsKey('data')
              ? syncBaselinesMap['data']
              : syncBaselinesMap)
        : manifestFallback?['objectSyncBaselines'];
    final parsedSyncBaselines = SpecFeatureSpec.parseObjectSyncBaselines(
      rawSyncBaselines,
    );
    final loadedFromLegacyInlineSyncBaselines =
        syncBaselinesMap == null &&
        manifestFallback?['objectSyncBaselines'] != null &&
        parsedSyncBaselines.isNotEmpty;
    final feature = metadataSeed.copyWith(
      vision: SpecVision.fromJson(visionMap?['data']),
      cahierDesCharges: SpecCahierDesCharges.fromJson(cdcMap?['data']),
      eventStorming: eventStorming,
      impactAnalysis: ImpactAnalysisSpec.fromJson(
        impactAnalysisMap?['data'] ?? manifestFallback?['impactAnalysis'],
      ),
      businessObjects: businessObjects,
      objectSyncBaselines: parsedSyncBaselines,
      exampleMappings: exampleMappings,
      businessRules: businessRules,
      stageStates: stageStates,
      coherenceIssues: [
        if (rawIssues is List)
          for (final item in rawIssues) SpecCoherenceIssue.fromJson(item),
      ],
      uxSpec: uxSpec,
      qaSpec: qaSpec,
      costSpec: costSpec,
    );
    feature.validate();

    return (
      feature: feature,
      loadedFromLegacyInline:
          loadedFromLegacyInlineUx ||
          loadedFromLegacyInlineQa ||
          loadedFromLegacyInlineCost ||
          loadedFromLegacyInlineSyncBaselines,
    );
  }

  Future<List<T>> _loadSplitEntities<T>(
    Directory dir, {
    required T Function(Object? raw) parseItem,
    required String Function(T item) idOf,
  }) async {
    if (!await dir.exists()) return const [];
    final files = <File>[];
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.') || !name.toLowerCase().endsWith('.json')) {
        continue;
      }
      if (name == '_order.json') continue;
      files.add(entity);
    }
    files.sort(
      (a, b) =>
          SpecStorageIo.fileNameOf(a.path)
              .toLowerCase()
              .compareTo(SpecStorageIo.fileNameOf(b.path).toLowerCase()),
    );

    final parsedByFile = await Future.wait<T>(
      files.map((file) async {
        final decoded = await SpecStorageReader.readJson(file);
        final payload = (decoded is Map && decoded['data'] is Map)
            ? decoded['data']
            : decoded;
        return SpecStorageReader.parse(file, () => parseItem(payload));
      }),
    );

    final orderFile = File('${dir.path}${Platform.pathSeparator}_order.json');
    if (!await orderFile.exists()) {
      return parsedByFile;
    }
    try {
      final rawOrder = jsonDecode(await orderFile.readAsString());
      final ids = rawOrder is Map ? rawOrder['ids'] : null;
      if (ids is! List) return parsedByFile;

      final byId = <String, T>{
        for (final item in parsedByFile) idOf(item): item,
      };
      final ordered = <T>[];
      final placed = <String>{};
      for (final rawId in ids) {
        if (rawId is! String) continue;
        final item = byId[rawId];
        if (item != null && placed.add(rawId)) {
          ordered.add(item);
        }
      }
      for (final item in parsedByFile) {
        if (placed.add(idOf(item))) {
          ordered.add(item);
        }
      }
      return ordered;
    } catch (_) {
      return parsedByFile;
    }
  }

  /// Supprime définitivement un projet du disque.
  Future<void> deleteProject(String projectId) {
    return _enqueueProjectOp(projectId, () async {
      _persistedSnapshots.remove(projectId);
      final dir = await _findExistingProjectDir(projectId);
      _projectDirsById.remove(projectId);
      if (dir != null && await dir.exists()) {
        await dir.delete(recursive: true);
      }
      final legacyFile = await _findLegacyProjectFile(projectId);
      if (legacyFile != null && await legacyFile.exists()) {
        await legacyFile.delete();
      }
      final activeId = await getLastActiveProjectId();
      if (activeId == projectId) {
        await setLastActiveProjectId(null);
      }
    });
  }

  /// Liste tous les projets valides présents sur disque en lisant `project.json`
  /// et en comptant les fichiers sous `spec/`, `ux/`, `qa/` et `cost/` (avec repli sur le manifeste),
  /// triés du plus récent au plus ancien.
  ///
  /// Les manifestes illisibles sont écartés et consignés dans
  /// [unreadableProjects].
  Future<List<SpecProjectSummary>> listProjects() async {
    final unreadable = <SpecStorageLoadFailure>[];
    void report(Object error) => unreadable.add(
      SpecStorageLoadFailure.fromError(
        error,
        label: 'Projet',
        rootDirectory: rootDirectory,
      ),
    );
    if (!await _projectsDir.exists()) {
      _unreadableProjects = const <SpecStorageLoadFailure>[];
      return const <SpecProjectSummary>[];
    }
    final summaries = <SpecProjectSummary>[];
    final seenIds = <String>{};
    final legacyFiles = <File>[];
    await for (final entity in _projectsDir.list(followLinks: false)) {
      if (entity is File) {
        final fileName = SpecStorageIo.fileNameOf(entity.path);
        if (!fileName.contains('.tmp.') &&
            fileName.toLowerCase().endsWith('.json')) {
          legacyFiles.add(entity);
        }
        continue;
      }
      if (entity is! Directory) continue;
      final manifest = _projectManifestFile(entity);
      if (!await manifest.exists()) continue;
      try {
        final decoded = await SpecStorageReader.readJson(manifest);
        if (decoded is! Map) {
          throw SpecStorageReadException(manifest.path, 'objet JSON attendu');
        }
        final id = (decoded['id'] as String?)?.trim() ?? '';
        final name = (decoded['name'] as String?)?.trim() ?? '';
        final initialIdea = (decoded['initialIdea'] as String?)?.trim() ?? '';
        if (id.isEmpty || name.isEmpty || initialIdea.isEmpty) {
          throw SpecStorageReadException(
            manifest.path,
            'identifiant, nom ou idée initiale manquant',
          );
        }
        _projectDirsById[id] = entity;
        seenIds.add(id);

        final createdAt = _parseDateTime(decoded['createdAt']);
        final updatedAt =
            _parseDateTime(decoded['updatedAt']) ??
            createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
        final impactedDomainIds = _parseStringList(
          decoded['impactedDomainIds'],
        );
        final rawUxSpec = decoded['uxSpec'] is Map
            ? decoded['uxSpec'] as Map
            : null;
        final rawQaSpec = decoded['qaSpec'] is Map
            ? decoded['qaSpec'] as Map
            : null;
        final rawCostSpec = decoded['costSpec'] is Map
            ? decoded['costSpec'] as Map
            : null;
        final hasMultiFeatureCounts = decoded['specFeatureCount'] != null;
        final resolvedMeta = await Future.wait<Object>([
          hasMultiFeatureCounts
              ? Future<int>.value(_parseManifestCount(decoded['objectCount']))
              : _resolveSummaryCount(
                  _businessObjectsDir(entity),
                  decoded['objectCount'],
                  fallbackList: decoded['businessObjects'],
                ),
          hasMultiFeatureCounts
              ? Future<int>.value(_parseManifestCount(decoded['ruleCount']))
              : _resolveSummaryCount(
                  _businessRulesDir(entity),
                  decoded['ruleCount'],
                  fallbackList: decoded['businessRules'],
                ),
          _resolveSummaryCount(
            _uxJourneysDir(entity),
            decoded['journeyCount'],
            fallbackList: rawUxSpec?['journeys'],
          ),
          _resolveSummaryCount(
            _uxScreensDir(entity),
            decoded['screenCount'],
            fallbackList: rawUxSpec?['screens'],
          ),
          _resolveSummaryUxStage(entity, decoded),
          _resolveSummaryCount(
            _qaFeaturesDir(entity),
            decoded['featureCount'],
            fallbackList: rawQaSpec?['features'],
          ),
          _resolveSummaryTddCaseCount(
            entity,
            decoded,
            fallbackSuites: rawQaSpec?['tddSuites'],
          ),
          _resolveSummaryQaStage(entity, decoded),
          _resolveSummaryCount(
            _exampleMapsDir(entity),
            decoded['exampleMapCount'],
            fallbackList: decoded['exampleMappings'],
          ),
          _resolveSummaryCount(
            _costWbsDir(entity),
            decoded['wbsItemCount'],
            fallbackList: rawCostSpec?['wbsItems'],
          ),
          _resolveSummaryCount(
            _costRunDir(entity),
            decoded['runItemCount'],
            fallbackList: rawCostSpec?['runItems'],
          ),
          _resolveSummaryCostStage(entity, decoded),
        ]);
        summaries.add(
          SpecProjectSummary(
            id: id,
            name: name,
            initialIdea: initialIdea,
            currentStage: SpecForgeStage.fromJson(decoded['currentStage']),
            createdAt: createdAt,
            updatedAt: updatedAt,
            objectCount: resolvedMeta[0] as int,
            ruleCount: resolvedMeta[1] as int,
            exampleMapCount: resolvedMeta[8] as int,
            journeyCount: resolvedMeta[2] as int,
            screenCount: resolvedMeta[3] as int,
            currentUxStage: resolvedMeta[4] as UxForgeStage,
            featureCount: resolvedMeta[5] as int,
            tddCaseCount: resolvedMeta[6] as int,
            currentQaStage: resolvedMeta[7] as QaForgeStage,
            wbsItemCount: resolvedMeta[9] as int,
            runItemCount: resolvedMeta[10] as int,
            currentCostStage: resolvedMeta[11] as CostForgeStage,
            initiativeCount: _parseManifestCount(decoded['initiativeCount']) > 0
                ? _parseManifestCount(decoded['initiativeCount'])
                : 1,
            specFeatureCount:
                _parseManifestCount(decoded['specFeatureCount']) > 0
                ? _parseManifestCount(decoded['specFeatureCount'])
                : 1,
            activeFeatureName:
                (decoded['activeFeatureName'] as String?)?.trim().isNotEmpty ==
                    true
                ? (decoded['activeFeatureName'] as String).trim()
                : SpecFeatureSpec.defaultFeatureName,
            impactedDomainIds: impactedDomainIds,
            folderName: SpecStorageIo.fileNameOf(entity.path),
            isClosed: decoded['isClosed'] == true,
          ),
        );
      } catch (error) {
        // Écarte un manifeste corrompu sans bloquer les autres projets.
        report(
          error is SpecStorageReadException
              ? error
              : SpecStorageReadException(manifest.path, 'contenu invalide'),
        );
      }
    }

    for (final file in legacyFiles) {
      try {
        final decoded = await SpecStorageReader.readJson(file);
        if (decoded is! Map) continue;
        final id = (decoded['id'] as String?)?.trim() ?? '';
        final name = (decoded['name'] as String?)?.trim() ?? '';
        final initialIdea = (decoded['initialIdea'] as String?)?.trim() ?? '';
        if (id.isEmpty ||
            name.isEmpty ||
            initialIdea.isEmpty ||
            !seenIds.add(id)) {
          continue;
        }
        final createdAt = _parseDateTime(decoded['createdAt']);
        final updatedAt =
            _parseDateTime(decoded['updatedAt']) ??
            createdAt ??
            DateTime.fromMillisecondsSinceEpoch(0, isUtc: true);
        final impactedDomainIds = _parseStringList(
          decoded['impactedDomainIds'],
        );
        final rawUxSpec = decoded['uxSpec'] is Map
            ? decoded['uxSpec'] as Map
            : null;
        final rawQaSpec = decoded['qaSpec'] is Map
            ? decoded['qaSpec'] as Map
            : null;
        final rawCostSpec = decoded['costSpec'] is Map
            ? decoded['costSpec'] as Map
            : null;
        summaries.add(
          SpecProjectSummary(
            id: id,
            name: name,
            initialIdea: initialIdea,
            currentStage: SpecForgeStage.fromJson(decoded['currentStage']),
            createdAt: createdAt,
            updatedAt: updatedAt,
            impactedDomainIds: impactedDomainIds,
            objectCount: _parseManifestCount(
              decoded['objectCount'],
              fallbackList: decoded['businessObjects'],
            ),
            ruleCount: _parseManifestCount(
              decoded['ruleCount'],
              fallbackList: decoded['businessRules'],
            ),
            journeyCount: _parseManifestCount(
              decoded['journeyCount'],
              fallbackList: rawUxSpec?['journeys'],
            ),
            screenCount: _parseManifestCount(
              decoded['screenCount'],
              fallbackList: rawUxSpec?['screens'],
            ),
            currentUxStage: UxForgeStage.fromJson(
              decoded['currentUxStage'] ?? rawUxSpec?['currentStage'],
            ),
            featureCount: _parseManifestCount(
              decoded['featureCount'],
              fallbackList: rawQaSpec?['features'],
            ),
            tddCaseCount: _parseManifestTddCaseCount(
              decoded['tddCaseCount'],
              fallbackSuites: rawQaSpec?['tddSuites'],
            ),
            currentQaStage: QaForgeStage.fromJson(
              decoded['currentQaStage'] ?? rawQaSpec?['currentStage'],
            ),
            wbsItemCount: _parseManifestCount(
              decoded['wbsItemCount'],
              fallbackList: rawCostSpec?['wbsItems'],
            ),
            runItemCount: _parseManifestCount(
              decoded['runItemCount'],
              fallbackList: rawCostSpec?['runItems'],
            ),
            currentCostStage: CostForgeStage.fromJson(
              decoded['currentCostStage'] ?? rawCostSpec?['currentStage'],
            ),
          ),
        );
      } on SpecStorageReadException catch (error) {
        report(error);
      } catch (_) {}
    }

    _unreadableProjects = List<SpecStorageLoadFailure>.unmodifiable(unreadable);
    summaries.sort((a, b) => b.updatedAt.compareTo(a.updatedAt));
    return List<SpecProjectSummary>.unmodifiable(summaries);
  }

  static List<String> _parseStringList(Object? raw) {
    if (raw is! List) return const <String>[];
    final values = <String>{
      for (final item in raw)
        if (item is String && item.trim().isNotEmpty) item.trim(),
    }.toList()..sort();
    return List<String>.unmodifiable(values);
  }

  Future<int> _resolveSummaryCount(
    Directory dir,
    Object? manifestCount, {
    Object? fallbackList,
  }) async {
    if (await dir.exists()) {
      return _countJsonEntityFiles(dir);
    }
    return _parseManifestCount(manifestCount, fallbackList: fallbackList);
  }

  Future<UxForgeStage> _resolveSummaryUxStage(
    Directory projectDir,
    Map<dynamic, dynamic> manifest,
  ) async {
    final navFile = _uxNavigationFile(projectDir);
    if (await navFile.exists()) {
      try {
        final navRaw = jsonDecode(await navFile.readAsString());
        if (navRaw is Map) {
          final rawStage =
              navRaw['currentStage'] ??
              (navRaw['data'] is Map
                  ? (navRaw['data'] as Map)['currentStage']
                  : null);
          if (rawStage != null) {
            return UxForgeStage.fromJson(rawStage);
          }
        }
      } catch (_) {}
    }
    final rawUxSpec = manifest['uxSpec'] is Map
        ? manifest['uxSpec'] as Map
        : null;
    return UxForgeStage.fromJson(
      manifest['currentUxStage'] ?? rawUxSpec?['currentStage'],
    );
  }

  Future<QaForgeStage> _resolveSummaryQaStage(
    Directory projectDir,
    Map<dynamic, dynamic> manifest,
  ) async {
    final metaFile = _qaMetaFile(projectDir);
    if (await metaFile.exists()) {
      try {
        final metaRaw = jsonDecode(await metaFile.readAsString());
        if (metaRaw is Map) {
          final rawStage =
              metaRaw['currentStage'] ??
              (metaRaw['data'] is Map
                  ? (metaRaw['data'] as Map)['currentStage']
                  : null);
          if (rawStage != null) {
            return QaForgeStage.fromJson(rawStage);
          }
        }
      } catch (_) {}
    }
    final rawQaSpec = manifest['qaSpec'] is Map
        ? manifest['qaSpec'] as Map
        : null;
    return QaForgeStage.fromJson(
      manifest['currentQaStage'] ?? rawQaSpec?['currentStage'],
    );
  }

  Future<CostForgeStage> _resolveSummaryCostStage(
    Directory projectDir,
    Map<dynamic, dynamic> manifest,
  ) async {
    for (final assumptionsFile in <File>[
      _projectCostAssumptionsFile(projectDir),
      _costAssumptionsFile(projectDir),
    ]) {
      if (await assumptionsFile.exists()) {
        try {
          final assumptionsRaw = jsonDecode(await assumptionsFile.readAsString());
          if (assumptionsRaw is Map) {
            final rawStage =
                assumptionsRaw['currentStage'] ??
                (assumptionsRaw['data'] is Map
                    ? (assumptionsRaw['data'] as Map)['currentStage']
                    : null);
            if (rawStage != null) {
              return CostForgeStage.fromJson(rawStage);
            }
          }
        } catch (_) {}
      }
    }
    final rawCostSpec = manifest['costSpec'] is Map
        ? manifest['costSpec'] as Map
        : null;
    return CostForgeStage.fromJson(
      manifest['currentCostStage'] ?? rawCostSpec?['currentStage'],
    );
  }

  Future<int> _resolveSummaryTddCaseCount(
    Directory projectDir,
    Map<dynamic, dynamic> manifest, {
    Object? fallbackSuites,
  }) async {
    final rawCount = manifest['tddCaseCount'];
    final parsed = switch (rawCount) {
      final int v => v,
      final num v => v.toInt(),
      final String s => int.tryParse(s.trim()),
      _ => null,
    };
    if (parsed != null && parsed >= 0) return parsed;
    final tddSuitesDir = _qaTddSuitesDir(projectDir);
    if (await tddSuitesDir.exists()) {
      var total = 0;
      await for (final entity in tddSuitesDir.list(followLinks: false)) {
        if (entity is! File) continue;
        final name = SpecStorageIo.fileNameOf(entity.path);
        if (name == '_order.json' ||
            name.contains('.tmp.') ||
            !name.toLowerCase().endsWith('.json')) {
          continue;
        }
        try {
          final raw = jsonDecode(await entity.readAsString());
          final payload = (raw is Map && raw['data'] is Map)
              ? raw['data'] as Map
              : raw;
          if (payload is Map && payload['cases'] is List) {
            total += (payload['cases'] as List).length;
          }
        } catch (_) {}
      }
      return total;
    }
    return _countInlineTddCases(fallbackSuites);
  }

  static int _parseManifestTddCaseCount(
    Object? rawCount, {
    Object? fallbackSuites,
  }) {
    final parsed = switch (rawCount) {
      final int v => v,
      final num v => v.toInt(),
      final String s => int.tryParse(s.trim()),
      _ => null,
    };
    if (parsed != null && parsed >= 0) return parsed;
    return _countInlineTddCases(fallbackSuites);
  }

  static int _countInlineTddCases(Object? rawSuites) {
    if (rawSuites is! List) return 0;
    var total = 0;
    for (final suite in rawSuites) {
      if (suite is Map && suite['cases'] is List) {
        total += (suite['cases'] as List).length;
      }
    }
    return total;
  }

  static int _parseManifestCount(Object? raw, {Object? fallbackList}) {
    final parsed = switch (raw) {
      final int v => v,
      final num v => v.toInt(),
      final String s => int.tryParse(s.trim()),
      _ => null,
    };
    if (parsed != null && parsed >= 0) return parsed;
    if (fallbackList is List) return fallbackList.length;
    return 0;
  }

  Future<int> _countJsonEntityFiles(Directory dir) async {
    if (!await dir.exists()) return 0;
    var count = 0;
    await for (final entity in dir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name == '_order.json' ||
          name.contains('.tmp.') ||
          !name.toLowerCase().endsWith('.json')) {
        continue;
      }
      count++;
    }
    return count;
  }

  /// Lit l'identifiant du dernier projet ouvert depuis `.local/state.json`, ou `null`.
  Future<String?> getLastActiveProjectId() async {
    if (!await _localStateFile.exists()) return null;
    try {
      final decoded = jsonDecode(await _localStateFile.readAsString());
      if (decoded is Map && decoded['lastActiveProjectId'] is String) {
        final id = (decoded['lastActiveProjectId'] as String).trim();
        final resolved = id.isEmpty ? null : id;
        _cachedLastActiveProjectId = resolved;
        return resolved;
      }
    } catch (_) {}
    return null;
  }

  /// Mémorise l'identifiant du dernier projet actif dans `.local/state.json`.
  Future<void> setLastActiveProjectId(String? projectId) async {
    if (_cachedLastActiveProjectId == projectId &&
        await _localStateFile.exists()) {
      return;
    }
    final payload = <String, Object?>{'lastActiveProjectId': projectId};
    await _writeJson(_localStateFile, payload);
    _cachedLastActiveProjectId = projectId;
  }

  /// Construit en mémoire le [SpecProjectSummary] correspondant à [project]
  /// (évite un re-scan disque complet de `projects/` après une sauvegarde).
  SpecProjectSummary summaryForProject(SpecForgeProject project) {
    final allFeats = project.allFeatures;
    final totalObjects = project.hasSingleDefaultFeature
        ? project.businessObjects.length
        : allFeats.fold<int>(0, (sum, f) => sum + f.businessObjects.length);
    final totalRules = project.hasSingleDefaultFeature
        ? project.businessRules.length
        : allFeats.fold<int>(0, (sum, f) => sum + f.businessRules.length);
    final impactedDomains = <String>{
      for (final f in allFeats) ...[
        for (final baseline in f.objectSyncBaselines.values)
          if (baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
              baseline.sourceDomainId.trim().isNotEmpty)
            baseline.sourceDomainId.trim(),
        for (final finding in f.impactAnalysis.findings)
          if (finding.status != ImpactDecisionStatus.rejected &&
              finding.targetDomainId.trim().isNotEmpty)
            finding.targetDomainId.trim(),
      ],
    }.toList()..sort();
    final cachedDir = _projectDirsById[project.id];
    return SpecProjectSummary(
      id: project.id,
      name: project.name,
      initialIdea: project.initialIdea,
      currentStage: project.currentStage,
      createdAt: project.createdAt,
      updatedAt: project.updatedAt,
      objectCount: totalObjects,
      ruleCount: totalRules,
      exampleMapCount: project.exampleMappings.length,
      journeyCount: project.uxSpec.journeys.length,
      screenCount: project.uxSpec.screens.length,
      currentUxStage: project.uxSpec.currentStage,
      featureCount: project.qaSpec.features.length,
      tddCaseCount: project.qaSpec.totalTddCaseCount,
      currentQaStage: project.qaSpec.currentStage,
      wbsItemCount: project.hasProjectCostContent
          ? project.projectCostSpec.wbsItems.length
          : project.costSpec.wbsItems.length,
      runItemCount: project.hasProjectCostContent
          ? project.projectCostSpec.runItems.length
          : project.costSpec.runItems.length,
      currentCostStage: project.hasProjectCostContent
          ? project.projectCostSpec.currentStage
          : project.costSpec.currentStage,
      initiativeCount: project.hasSingleDefaultFeature
          ? 1
          : project.initiatives.length,
      specFeatureCount: project.hasSingleDefaultFeature
          ? 1
          : project.totalFeatureCount,
      activeFeatureName: project.hasSingleDefaultFeature
          ? SpecFeatureSpec.defaultFeatureName
          : project.activeFeature.name,
      impactedDomainIds: impactedDomains,
      folderName: cachedDir != null
          ? SpecStorageIo.fileNameOf(cachedDir.path)
          : null,
      isClosed: project.isClosed,
    );
  }

  Map<String, Object?> _manifestToJson(SpecForgeProject project) {
    final allFeats = project.allFeatures;
    final totalObjects = allFeats.fold<int>(
      0,
      (sum, f) => sum + f.businessObjects.length,
    );
    final totalRules = allFeats.fold<int>(
      0,
      (sum, f) => sum + f.businessRules.length,
    );
    final impactedDomains = <String>{
      for (final f in allFeats) ...[
        for (final baseline in f.objectSyncBaselines.values)
          if (baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
              baseline.sourceDomainId.trim().isNotEmpty)
            baseline.sourceDomainId.trim(),
        for (final finding in f.impactAnalysis.findings)
          if (finding.status != ImpactDecisionStatus.rejected &&
              finding.targetDomainId.trim().isNotEmpty)
            finding.targetDomainId.trim(),
      ],
    }.toList()..sort();
    return <String, Object?>{
      'format': manifestFormat,
      'version': storageVersion,
      'id': project.id,
      'name': project.name,
      'initialIdea': project.initialIdea,
      'createdAt': project.createdAt.toUtc().toIso8601String(),
      'updatedAt': project.updatedAt.toUtc().toIso8601String(),
      'currentStage': project.currentStage.name,
      if (project.isClosed) 'isClosed': true,
      if (project.reverseSpecModeration.isNotEmpty)
        'reverseSpecModeration': project.reverseSpecModeration.toJson(),
      if (project.reverseSpecAuditReport != null &&
          project.reverseSpecAuditReport!.hasContent)
        'reverseSpecAuditReport': project.reverseSpecAuditReport!.toJson(),
      if (project.projectAudit.hasContent)
        'projectAudit': project.projectAudit.toJson(),
      if (impactedDomains.isNotEmpty) 'impactedDomainIds': impactedDomains,
      if (project.hasSingleDefaultFeature &&
          project.activeFeature.disabledSpecStages.isNotEmpty)
        'disabledSpecStages': [
          for (final s in project.activeFeature.disabledSpecStages) s.name,
        ],
      if (project.hasSingleDefaultFeature &&
          project.activeFeature.reverseSpecModeration.isNotEmpty)
        'featureReverseSpecModeration': project
            .activeFeature
            .reverseSpecModeration
            .toJson(),
      if (project.hasSingleDefaultFeature &&
          project.implementationStates.isNotEmpty)
        'implementationStates': <String, Object?>{
          for (final entry in project.implementationStates.entries)
            entry.key: entry.value.name,
        },
      if (project.hasSingleDefaultFeature &&
          project.activeFeature.existingFingerprints.isNotEmpty)
        'existingFingerprints': project.activeFeature.existingFingerprints,
      if (!project.hasSingleDefaultFeature) ...<String, Object?>{
        'activeFeatureId': project.activeFeatureId,
        'activeFeatureName': project.activeFeature.name,
        'initiativeCount': project.initiatives.length,
        'specFeatureCount': project.totalFeatureCount,
        'objectCount': totalObjects,
        'ruleCount': totalRules,
      },
      'exampleMapCount': project.exampleMappings.length,
      'currentUxStage': project.uxSpec.currentStage.name,
      'journeyCount': project.uxSpec.journeys.length,
      'screenCount': project.uxSpec.screens.length,
      'currentQaStage': project.qaSpec.currentStage.name,
      'featureCount': project.qaSpec.features.length,
      'tddCaseCount': project.qaSpec.totalTddCaseCount,
      'currentCostStage': project.hasProjectCostContent
          ? project.projectCostSpec.currentStage.name
          : project.costSpec.currentStage.name,
      'wbsItemCount': project.hasProjectCostContent
          ? project.projectCostSpec.wbsItems.length
          : project.costSpec.wbsItems.length,
      'runItemCount': project.hasProjectCostContent
          ? project.projectCostSpec.runItems.length
          : project.costSpec.runItems.length,
    };
  }

  Map<String, Object?> _costAssumptionsToJson(CostForgeSpec costSpec) =>
      <String, Object?>{
        'format': costAssumptionsFormat,
        'version': storageVersion,
        'currentStage': costSpec.currentStage.name,
        'currency': costSpec.currency.name,
        'hoursPerDay': costSpec.hoursPerDay,
        'deliveryMode': costSpec.deliveryMode.name,
        'targetUsersCount': costSpec.targetUsersCount,
        'profiles': [for (final p in costSpec.profiles) p.toJson()],
        'tshirtPresets': [for (final t in costSpec.tshirtPresets) t.toJson()],
        'transverseRatios': costSpec.transverseRatios.toJson(),
        'aiProductivity': costSpec.aiProductivity.toJson(),
        'assumptionsNotes': costSpec.assumptionsNotes,
      };

  static bool _hasSameCostAssumptions(CostForgeSpec a, CostForgeSpec b) =>
      a.currentStage == b.currentStage &&
      a.currency == b.currency &&
      a.hoursPerDay == b.hoursPerDay &&
      a.deliveryMode == b.deliveryMode &&
      a.targetUsersCount == b.targetUsersCount &&
      listEquals(a.profiles, b.profiles) &&
      listEquals(a.tshirtPresets, b.tshirtPresets) &&
      a.transverseRatios == b.transverseRatios &&
      a.aiProductivity == b.aiProductivity &&
      a.assumptionsNotes == b.assumptionsNotes;

  static Map<String, Object?> _extractCostAssumptionsPayload(
    Map<dynamic, dynamic>? raw, {
    Object? fallbackStage,
  }) {
    if (raw == null) {
      return <String, Object?>{
        'currentStage': ?fallbackStage,
      };
    }
    final source = raw['data'] is Map ? raw['data'] as Map : raw;
    final resolvedStage =
        source['currentStage'] ?? raw['currentStage'] ?? fallbackStage;
    return <String, Object?>{
      for (final entry in source.entries)
        if (entry.key is String) entry.key as String: entry.value,
      'currentStage': ?resolvedStage,
    };
  }

  Future<Map<dynamic, dynamic>?> _readOptionalJsonMap(File file) async {
    final decoded = await _readOptionalJsonValue(file);
    if (decoded is Map) return decoded;
    return null;
  }

  Future<Object?> _readOptionalJsonValue(File file) async {
    if (!await file.exists()) return null;
    return jsonDecode(await file.readAsString());
  }

  static Object? _extractUxNavigationPayload(Map<dynamic, dynamic>? raw) {
    if (raw == null) return null;
    if (raw['navigation'] != null) return raw['navigation'];
    if (raw['data'] is Map) {
      final data = raw['data'] as Map;
      return data['navigation'] ?? data;
    }
    if (raw.containsKey('shellPattern') ||
        raw.containsKey('routes') ||
        raw.containsKey('visualTheme')) {
      return raw;
    }
    return null;
  }

  static List<UxCoherenceIssue> _parseUxCoherenceIssues(Object? raw) {
    final Object? items = switch (raw) {
      final List<dynamic> list => list,
      final Map<dynamic, dynamic> map =>
        map['items'] ?? map['coherenceIssues'] ?? map['data'],
      _ => null,
    };
    if (items is! List || items.isEmpty) {
      return const <UxCoherenceIssue>[];
    }
    final parsed = <UxCoherenceIssue>[];
    final seenIds = <String>{};
    for (final item in items) {
      var issue = UxCoherenceIssue.fromJson(item);
      if (!seenIds.add(issue.id)) {
        var suffix = 2;
        while (!seenIds.add('${issue.id}_$suffix')) {
          suffix++;
        }
        issue = issue.copyWith(id: '${issue.id}_$suffix');
      }
      parsed.add(issue);
    }
    return parsed;
  }

  static List<QaCoherenceIssue> _parseQaCoherenceIssues(Object? raw) {
    final Object? items = switch (raw) {
      final List<dynamic> list => list,
      final Map<dynamic, dynamic> map =>
        map['items'] ?? map['coherenceIssues'] ?? map['data'],
      _ => null,
    };
    if (items is! List || items.isEmpty) {
      return const <QaCoherenceIssue>[];
    }
    final parsed = <QaCoherenceIssue>[];
    final seenIds = <String>{};
    for (final item in items) {
      var issue = QaCoherenceIssue.fromJson(item);
      if (!seenIds.add(issue.id)) {
        var suffix = 2;
        while (!seenIds.add('${issue.id}_$suffix')) {
          suffix++;
        }
        issue = issue.copyWith(id: '${issue.id}_$suffix');
      }
      parsed.add(issue);
    }
    return parsed;
  }

  static List<BddStepCatalogEntry> _parseQaStepCatalog(Object? raw) {
    final Object? items = switch (raw) {
      final List<dynamic> list => list,
      final Map<dynamic, dynamic> map =>
        map['items'] ?? map['stepCatalog'] ?? map['steps'] ?? map['data'],
      _ => null,
    };
    if (items is! List || items.isEmpty) {
      return const <BddStepCatalogEntry>[];
    }
    final parsed = <BddStepCatalogEntry>[];
    final seenIds = <String>{};
    for (final item in items) {
      final entry = BddStepCatalogEntry.fromJson(item);
      if (seenIds.add(entry.id)) {
        parsed.add(entry);
      }
    }
    return parsed;
  }

  static List<CostCoherenceIssue> _parseCostCoherenceIssues(Object? raw) {
    final Object? items = switch (raw) {
      final List<dynamic> list => list,
      final Map<dynamic, dynamic> map =>
        map['items'] ?? map['coherenceIssues'] ?? map['data'],
      _ => null,
    };
    if (items is! List || items.isEmpty) {
      return const <CostCoherenceIssue>[];
    }
    final parsed = <CostCoherenceIssue>[];
    final seenIds = <String>{};
    for (final item in items) {
      var issue = CostCoherenceIssue.fromJson(item);
      if (!seenIds.add(issue.id)) {
        var suffix = 2;
        while (!seenIds.add('${issue.id}_$suffix')) {
          suffix++;
        }
        issue = issue.copyWith(id: '${issue.id}_$suffix');
      }
      parsed.add(issue);
    }
    return parsed;
  }

  static List<T> _deduplicateById<T>(
    List<T> items, {
    required String Function(T item) idOf,
    required T Function(T item, String newId) withId,
  }) {
    if (items.length <= 1) return items;
    final seenIds = <String>{};
    var hasDuplicates = false;
    for (final item in items) {
      if (!seenIds.add(idOf(item))) {
        hasDuplicates = true;
        break;
      }
    }
    if (!hasDuplicates) return items;
    seenIds.clear();
    final deduplicated = <T>[];
    for (final item in items) {
      final baseId = idOf(item);
      if (seenIds.add(baseId)) {
        deduplicated.add(item);
      } else {
        var suffix = 2;
        while (!seenIds.add('${baseId}_$suffix')) {
          suffix++;
        }
        deduplicated.add(withId(item, '${baseId}_$suffix'));
      }
    }
    return deduplicated;
  }

  List<Map<String, Object?>> _serializeAttachments(
    Iterable<VibeChatAttachment> attachments,
    Map<String, _PendingAttachmentWrite> attachmentsToWrite, {
    bool includeStructure = false,
  }) {
    final externalized = <Map<String, Object?>>[];
    for (final attachment in attachments) {
      final descriptor = _describeAttachment(attachment);
      if (descriptor.bytes.isNotEmpty || descriptor.isText) {
        attachmentsToWrite[descriptor.fileName] = descriptor;
      }
      externalized.add(<String, Object?>{
        'name': attachment.name,
        'mimeType': attachment.mimeType,
        if (attachment.path != null) 'path': attachment.path,
        'isText': descriptor.isText,
        if (!descriptor.isText && attachment.textContent != null)
          'textContent': attachment.textContent,
        if (descriptor.bytes.isNotEmpty || descriptor.isText)
          'storageFile': descriptor.fileName,
        if (includeStructure)
          'structure': BriefDocumentStructureExtractor.extract(
            attachment,
          ).toJson(),
      });
    }
    return externalized;
  }

  Map<String, Object?> _serializeChatMessage(
    SpecChatMessage message,
    Map<String, _PendingAttachmentWrite> attachmentsToWrite,
  ) {
    final json = message.toJson();
    if (message.attachments.isEmpty) return json;
    json['attachments'] = _serializeAttachments(
      message.attachments,
      attachmentsToWrite,
    );
    return json;
  }

  Future<SpecStageState> _deserializeStageState(
    Object? raw, {
    required SpecForgeStage fallbackStage,
    required Directory attachmentsDir,
  }) async {
    if (raw is! Map) {
      return SpecStageState(stage: fallbackStage);
    }
    final messages = await _deserializeChatMessages(
      raw['messages'],
      attachmentsDir: attachmentsDir,
    );
    return SpecStageState(
      stage: raw['stage'] != null
          ? SpecForgeStage.fromJson(raw['stage'])
          : fallbackStage,
      status: SpecStageStatus.fromJson(raw['status']),
      messages: messages,
      stageSummary: (raw['stageSummary'] as String?) ?? '',
      readyToAdvance: raw['readyToAdvance'] == true,
    );
  }

  Future<UxStageState> _deserializeUxStageState(
    Object? raw, {
    required UxForgeStage fallbackStage,
    required Directory attachmentsDir,
  }) async {
    if (raw is! Map) {
      return UxStageState(stage: fallbackStage);
    }
    final messages = await _deserializeChatMessages(
      raw['messages'],
      attachmentsDir: attachmentsDir,
    );
    final state = UxStageState(
      stage: raw['stage'] != null
          ? UxForgeStage.fromJson(raw['stage'])
          : fallbackStage,
      status: SpecStageStatus.fromJson(raw['status']),
      messages: messages,
      stageSummary: (raw['stageSummary'] as String?) ?? '',
      readyToAdvance: raw['readyToAdvance'] == true,
    );
    state.validate();
    return state;
  }

  Future<QaStageState> _deserializeQaStageState(
    Object? raw, {
    required QaForgeStage fallbackStage,
    required Directory attachmentsDir,
  }) async {
    if (raw is! Map) {
      return QaStageState(stage: fallbackStage);
    }
    final messages = await _deserializeChatMessages(
      raw['messages'],
      attachmentsDir: attachmentsDir,
    );
    final state = QaStageState(
      stage: raw['stage'] != null
          ? QaForgeStage.fromJson(raw['stage'])
          : fallbackStage,
      status: SpecStageStatus.fromJson(raw['status']),
      messages: messages,
      stageSummary: (raw['stageSummary'] as String?) ?? '',
      readyToAdvance: raw['readyToAdvance'] == true,
    );
    state.validate();
    return state;
  }

  Future<CostStageState> _deserializeCostStageState(
    Object? raw, {
    required CostForgeStage fallbackStage,
    required Directory attachmentsDir,
  }) async {
    if (raw is! Map) {
      return CostStageState(stage: fallbackStage);
    }
    final messages = await _deserializeChatMessages(
      raw['messages'],
      attachmentsDir: attachmentsDir,
    );
    final state = CostStageState(
      stage: raw['stage'] != null
          ? CostForgeStage.fromJson(raw['stage'])
          : fallbackStage,
      status: SpecStageStatus.fromJson(raw['status']),
      messages: messages,
      stageSummary: (raw['stageSummary'] as String?) ?? '',
      readyToAdvance: raw['readyToAdvance'] == true,
    );
    state.validate();
    return state;
  }

  Future<List<SpecChatMessage>> _deserializeChatMessages(
    Object? rawList, {
    required Directory attachmentsDir,
  }) async {
    if (rawList is! List || rawList.isEmpty) {
      return const <SpecChatMessage>[];
    }
    return Future.wait<SpecChatMessage>([
      for (final rawMsg in rawList)
        _deserializeChatMessage(rawMsg, attachmentsDir: attachmentsDir),
    ]);
  }

  Future<SpecChatMessage> _deserializeChatMessage(
    Object? raw, {
    required Directory attachmentsDir,
  }) async {
    if (raw is! Map) {
      throw const FormatException('SpecChatMessage doit être un objet JSON.');
    }
    final rawAttachments = raw['attachments'];
    if (rawAttachments is! List || rawAttachments.isEmpty) {
      return SpecChatMessage.fromJson(raw);
    }

    final strippedMap = <Object?, Object?>{
      for (final entry in raw.entries)
        if (entry.key != 'attachments') entry.key: entry.value,
    };
    final baseMessage = SpecChatMessage.fromJson(strippedMap);
    final hydratedAttachments = await _deserializeAttachments(
      rawAttachments,
      attachmentsDir: attachmentsDir,
    );
    return baseMessage.copyWith(attachments: hydratedAttachments);
  }

  Future<List<VibeChatAttachment>> _deserializeAttachments(
    Object? rawAttachments, {
    required Directory attachmentsDir,
  }) async {
    if (rawAttachments is! List || rawAttachments.isEmpty) {
      return const <VibeChatAttachment>[];
    }
    final hydratedAttachments = <VibeChatAttachment>[];

    for (final rawAtt in rawAttachments) {
      if (rawAtt is! Map) continue;
      final storageFile = rawAtt['storageFile'];
      if (storageFile is String &&
          storageFile.isNotEmpty &&
          _isSafeStorageFileName(storageFile)) {
        final name = rawAtt['name'];
        final mimeType = rawAtt['mimeType'];
        if (name is! String || name.isEmpty || mimeType is! String) continue;
        final path = rawAtt['path'] is String ? rawAtt['path'] as String : null;
        final isText = rawAtt['isText'] == true;
        final file = File(
          '${attachmentsDir.path}${Platform.pathSeparator}$storageFile',
        );
        if (await file.exists()) {
          if (isText) {
            final content = await file.readAsString();
            hydratedAttachments.add(
              VibeChatAttachment.text(
                name: name,
                content: content,
                mimeType: mimeType,
                path: path,
              ),
            );
          } else {
            final bytes = await file.readAsBytes();
            hydratedAttachments.add(
              VibeChatAttachment(
                name: name,
                mimeType: mimeType,
                bytes: Uint8List.fromList(bytes),
                textContent: rawAtt['textContent'] is String
                    ? rawAtt['textContent'] as String
                    : null,
                path: path,
              ),
            );
          }
        } else {
          hydratedAttachments.add(
            VibeChatAttachment(
              name: name,
              mimeType: mimeType,
              bytes: Uint8List(0),
              path: path,
            ),
          );
        }
      } else {
        final parsed = SpecChatMessage.attachmentFromJson(rawAtt);
        if (parsed != null) {
          hydratedAttachments.add(parsed);
        }
      }
    }

    return hydratedAttachments;
  }

  _PendingAttachmentWrite _describeAttachment(VibeChatAttachment attachment) {
    final text = attachment.textContent;
    final encodedText = text == null ? null : utf8.encode(text);
    final isText =
        text != null &&
        encodedText != null &&
        listEquals(attachment.bytes, encodedText);
    final bytes = isText ? Uint8List.fromList(encodedText) : attachment.bytes;
    final fileName = _attachmentFileName(bytes, isText: isText);
    return _PendingAttachmentWrite(
      fileName: fileName,
      isText: isText,
      textContent: isText ? text : null,
      bytes: bytes,
    );
  }

  Set<String> _collectAllAttachmentFileNames(SpecForgeProject project) {
    final files = <String>{};
    void collectFromAttachments(Iterable<VibeChatAttachment> attachments) {
      for (final att in attachments) {
        final desc = _describeAttachment(att);
        if (desc.bytes.isNotEmpty || desc.isText) {
          files.add(desc.fileName);
        }
      }
    }

    void collectFromMessages(Iterable<SpecChatMessage> messages) {
      for (final msg in messages) {
        collectFromAttachments(msg.attachments);
      }
    }

    collectFromAttachments(project.briefDocuments);
    collectFromMessages(project.lexiconStageState.messages);
    collectFromMessages(project.portfolioChatMessages);
    collectFromMessages(project.globalChatMessages);
    for (final costStageState in project.projectCostSpec.stageStates.values) {
      collectFromMessages(costStageState.messages);
    }
    for (final feature in project.allFeatures) {
      for (final stageState in feature.stageStates.values) {
        collectFromMessages(stageState.messages);
      }
      for (final uxStageState in feature.uxSpec.stageStates.values) {
        collectFromMessages(uxStageState.messages);
      }
      for (final qaStageState in feature.qaSpec.stageStates.values) {
        collectFromMessages(qaStageState.messages);
      }
      for (final costStageState in feature.costSpec.stageStates.values) {
        collectFromMessages(costStageState.messages);
      }
    }
    return files;
  }

  Future<void> _writeAttachmentIfMissing(
    File targetFile,
    _PendingAttachmentWrite pending,
  ) async {
    if (await targetFile.exists()) return;
    if (pending.isText && pending.textContent != null) {
      await SpecStorageIo.writeTextAtomicallyIfChanged(
        targetFile,
        SpecStorageIo.normalizeLf(pending.textContent!, trailingNewline: false),
        nextTmpId: () => _tmpCounter++,
      );
    } else {
      await SpecStorageIo.writeBytesAtomically(
        targetFile,
        pending.bytes,
        nextTmpId: () => _tmpCounter++,
      );
    }
  }

  Future<void> _pruneOrphanAttachments(
    Directory attachmentsDir,
    Set<String> referencedFiles,
  ) async {
    if (!await attachmentsDir.exists()) return;
    await for (final entity in attachmentsDir.list(followLinks: false)) {
      if (entity is! File) continue;
      final name = SpecStorageIo.fileNameOf(entity.path);
      if (name.contains('.tmp.')) continue;
      if (!referencedFiles.contains(name)) {
        try {
          await SpecStorageIo.deleteIfExists(entity);
        } on FileSystemException {
          // Sans effet visible : retenté à la prochaine sauvegarde du chat.
        }
      }
    }
  }

  static bool _isSafeStorageFileName(String name) =>
      _safeStorageFileRegex.hasMatch(name) && !name.contains('..');

  static String _attachmentFileName(Uint8List bytes, {required bool isText}) {
    var h0 = 0x811c9dc5;
    var h1 = 0x9e3779b9;
    var h2 = 0x85ebca6b;
    var h3 = 0xc2b2ae35;
    final tag = isText ? 1 : 0;
    h0 = ((h0 ^ tag) * 0x01000193) & 0xffffffff;
    h1 = ((h1 ^ (bytes.length & 0xff)) * 0x01000193) & 0xffffffff;
    for (var i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      h0 = ((h0 ^ b) * 0x01000193) & 0xffffffff;
      h1 = ((h1 + b + ((h0 >> 16) & 0xffff)) * 0x85ebca6b) & 0xffffffff;
      h2 = ((h2 ^ ((b << (i % 8)) ^ i)) * 0xc2b2ae35) & 0xffffffff;
      h3 = ((h3 + (h1 ^ h2 ^ b)) * 0x27d4eb2f) & 0xffffffff;
    }
    String hex32(int v) => v.toRadixString(16).padLeft(8, '0');
    final ext = isText ? 'txt' : 'bin';
    return 'att_${bytes.length}_${hex32(h0)}${hex32(h1)}${hex32(h2)}${hex32(h3)}.$ext';
  }

  static bool _isUntouchedStageState(SpecStageState state) =>
      state.status == SpecStageStatus.notStarted &&
      state.messages.isEmpty &&
      state.stageSummary.isEmpty &&
      !state.readyToAdvance;

  Future<bool> _writeText(File target, String content) {
    final ctx = _activeSaveOptions;
    if (ctx == null) {
      return SpecStorageIo.writeTextAtomicallyIfChanged(
        target,
        content,
        nextTmpId: () => _tmpCounter++,
      );
    }
    return ctx.semaphore.run(() async {
      await ctx.ensureDir(target.parent);
      return SpecStorageIo.writeTextAtomicallyIfChanged(
        target,
        content,
        nextTmpId: () => _tmpCounter++,
        flush: ctx.flush,
        skipExistsCheck: ctx.assumeNewProjectDir,
        createParentDir: false,
        directWrite: ctx.directWrite,
      );
    });
  }

  Future<bool> _writeJson(File target, Object? payload) {
    final ctx = _activeSaveOptions;
    if (ctx == null) {
      return SpecStorageIo.writeJsonAtomicallyIfChanged(
        target,
        payload,
        nextTmpId: () => _tmpCounter++,
      );
    }
    return ctx.semaphore.run(() async {
      await ctx.ensureDir(target.parent);
      return SpecStorageIo.writeJsonAtomicallyIfChanged(
        target,
        payload,
        nextTmpId: () => _tmpCounter++,
        flush: ctx.flush,
        skipExistsCheck: ctx.assumeNewProjectDir,
        createParentDir: false,
        directWrite: ctx.directWrite,
      );
    });
  }

  static DateTime? _parseDateTime(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return null;
    return DateTime.tryParse(raw)?.toUtc();
  }
}

class _SaveExecutionOptions {
  _SaveExecutionOptions({
    required this.flush,
    required this.assumeNewProjectDir,
    required int maxConcurrentWrites,
  }) : directWrite = assumeNewProjectDir && !flush,
       semaphore = _AsyncSemaphore(maxConcurrentWrites);

  final bool flush;
  final bool assumeNewProjectDir;
  final bool directWrite;
  final _AsyncSemaphore semaphore;
  final Map<String, Future<void>> _ensuredDirs = <String, Future<void>>{};

  Future<void> ensureDir(Directory dir) {
    final key = dir.path.toLowerCase();
    return _ensuredDirs.putIfAbsent(key, () => dir.create(recursive: true));
  }
}

class _AsyncSemaphore {
  _AsyncSemaphore(this.maxConcurrent);

  final int maxConcurrent;
  int _inFlight = 0;
  final Queue<Completer<void>> _waiters = Queue<Completer<void>>();

  Future<T> run<T>(Future<T> Function() action) async {
    if (_inFlight >= maxConcurrent) {
      final completer = Completer<void>();
      _waiters.addLast(completer);
      await completer.future;
    }
    _inFlight++;
    try {
      return await action();
    } finally {
      _inFlight--;
      if (_waiters.isNotEmpty) {
        _waiters.removeFirst().complete();
      }
    }
  }
}

class _PendingAttachmentWrite {
  const _PendingAttachmentWrite({
    required this.fileName,
    required this.isText,
    required this.textContent,
    required this.bytes,
  });

  final String fileName;
  final bool isText;
  final String? textContent;
  final Uint8List bytes;
}

/// Wizard guidé en 3 étapes (Stepper) **Reverse Design — API Backend** :
/// 1. Préparation et copie du prompt d'audit technique multi-fichiers,
/// 2. Chargement des 6 fichiers JSON (`index.json`, `value-objects.json`,
///    `models-contracts.json`, `outbound-mapping.json`,
///    `usecases-orchestration.json`, `inbound-endpoints.json`) et sélection des
///    assistants backend à pré-remplir,
/// 3. Choix du domaine applicatif cible (existant ou nouveau), portée service
///    et import dans les 5 assistants backend ([ReverseDesignBackendView]).
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        ApplicationSelectorDialog,
        DirectoryPickerCallback,
        VibeChatAttachment;

import '../../ai/reverse_design_backend_prompt.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/reverse_design_backend_bundle.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import '../../services/reverse_design_backend_bundle_loader.dart';
import '../../services/reverse_design_backend_importer.dart';
import '../../services/reverse_import_history_store.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/spec_mcp_server.dart';
import '../spec_wizard_stepper.dart' show WizardStepBadge;
import 'reverse_mcp_prompt_dialog.dart';
import 'reverse_mcp_workspace_panel.dart';

/// Callback invoquée lorsqu'un import Reverse Design Backend a réussi.
typedef ReverseDesignBackendImportCallback =
    void Function(
      ReverseDesignBackendImportResult result, {
      required String? openWizardId,
    });

/// Contexte complet (non tronqué) injecté dans le prompt Reverse Design Backend
/// à partir du [DomainCatalog] et du [SpecForgeProject] actif.
typedef ReverseDesignBackendPromptContext = ({
  List<String> existingValueObjects,
  List<String> existingSystems,
  List<String> existingBoundedContexts,
  List<String> existingApplicationFunctions,
  List<String> existingContracts,
  List<String> specBusinessObjects,
  List<String> specBusinessRules,
  List<String> specLexiconTerms,
});

/// Collecte les listes complètes (sans troncature) de contexte Design et Spec
/// à transmettre à [buildReverseDesignBackendPrompt].
///
/// Les règles de gestion (`specBusinessRules`) sont agrégées sur toutes les
/// features du projet sans écraser les codes homonymes issus de plusieurs
/// features : lorsqu'un même code `RG-xxx` porte plusieurs libellés distincts
/// selon les features, chaque entrée est préfixée par le code ou nom de sa
/// feature (`[FEAT-01] RG-001 : ...`), tandis que les règles strictement
/// identiques (`code` + `title`) ne sont émises qu'une fois.
ReverseDesignBackendPromptContext collectReverseDesignBackendPromptContext({
  required DomainCatalog catalog,
  FunctionalDomain? contextDomain,
  Microservice? contextService,
  SpecForgeProject? specProject,
}) {
  final seenVos = <String>{};
  final existingVos = <String>[];
  for (final vo in catalog.sharedValueObjects) {
    if (seenVos.add(vo.technicalName.trim().toLowerCase())) {
      existingVos.add(vo.technicalName);
    }
  }
  if (contextDomain != null) {
    for (final vo in contextDomain.valueObjects) {
      if (seenVos.add(vo.technicalName.trim().toLowerCase())) {
        existingVos.add(vo.technicalName);
      }
    }
  }

  final existingSystems = <String>[
    for (final svc in catalog.microservices)
      if (contextDomain == null ||
          svc.domainId == contextDomain.id ||
          svc.kind.isOffTheShelf)
        '${svc.serviceCode} | ${svc.name} | ${svc.kind.name}'
            '${svc.vendor.trim().isNotEmpty ? ' | vendor:${svc.vendor.trim()}' : ''}',
  ];

  final existingBcs = <String>[
    for (final bc in catalog.boundedContexts)
      if (contextDomain == null || bc.domainId == contextDomain.id)
        '${bc.code} (${bc.name})'
            '${bc.exposedApis.isNotEmpty ? ' [APIs: ${bc.exposedApis.map((a) => a.endpoint.isNotEmpty ? a.endpoint : a.name).join(', ')}]' : ''}'
            '${bc.publishedEvents.isNotEmpty ? ' [Events: ${bc.publishedEvents.map((e) => e.name).join(', ')}]' : ''}',
  ];

  final existingAppFunctions = <String>[];
  final targetFunctionServices = contextService != null
      ? <Microservice>[contextService]
      : <Microservice>[
          for (final svc in catalog.microservices)
            if (svc.isActive &&
                !svc.kind.isExternal &&
                (contextDomain == null || svc.domainId == contextDomain.id))
              svc,
        ];
  for (final svc in targetFunctionServices) {
    for (final cap in svc.capabilities) {
      if (!cap.isActive) continue;
      if (cap.subCapabilities.isEmpty) {
        existingAppFunctions.add('${svc.serviceCode}:${cap.code} (${cap.name})');
      } else {
        existingAppFunctions.add(
          '${svc.serviceCode}:${cap.code} (${cap.name}) [L1]',
        );
        for (final sub in cap.subCapabilities) {
          if (!sub.isActive) continue;
          existingAppFunctions.add(
            '${svc.serviceCode}:${cap.code}/${sub.code} (${sub.name}) [L2]',
          );
        }
      }
    }
  }

  final existingContracts = <String>[
    if (contextDomain?.contracts != null)
      for (final group in contextDomain!.contracts!.groups)
        for (final node in group.children)
          '${DomainContracts.technicalNameOf(node)} (${node.type})',
  ];

  final specObjects = <String>[];
  final specRules = <String>[];
  final specLexicon = <String>[];
  if (specProject != null) {
    final seenObj = <String>{};
    // Repérer les codes RG associés à plusieurs libellés distincts selon les features.
    final titlesByRuleCode = <String, Set<String>>{};
    for (final feat in specProject.allFeatures) {
      for (final rule in feat.businessRules) {
        final codeKey = rule.code.trim().toLowerCase();
        if (codeKey.isEmpty) continue;
        titlesByRuleCode
            .putIfAbsent(codeKey, () => <String>{})
            .add(rule.title.trim().toLowerCase());
      }
    }

    final seenRules = <String>{};
    for (final feat in specProject.allFeatures) {
      for (final obj in feat.businessObjects) {
        final key = obj.technicalName.trim().toLowerCase();
        if (key.isNotEmpty && seenObj.add(key)) {
          final attrs = obj.attributes.take(5).map((a) => a.name).join(', ');
          specObjects.add(
            '${obj.technicalName} (${obj.name})${attrs.isNotEmpty ? ' : $attrs' : ''}',
          );
        }
      }
      final featTag = feat.code.trim().isNotEmpty
          ? feat.code.trim()
          : feat.name.trim();
      for (final rule in feat.businessRules) {
        final codeKey = rule.code.trim().toLowerCase();
        if (codeKey.isEmpty) continue;
        final titleKey = rule.title.trim().toLowerCase();
        final hasCodeCollision = (titlesByRuleCode[codeKey]?.length ?? 0) > 1;
        final dedupKey = hasCodeCollision
            ? '$codeKey|$titleKey|${featTag.toLowerCase()}'
            : '$codeKey|$titleKey';
        if (!seenRules.add(dedupKey)) continue;
        if (hasCodeCollision && featTag.isNotEmpty) {
          specRules.add('[$featTag] ${rule.code} : ${rule.title}');
        } else {
          specRules.add('${rule.code} : ${rule.title}');
        }
      }
    }
    for (final term in specProject.lexicon.terms) {
      specLexicon.add(
        term.definition.trim().isNotEmpty
            ? '${term.term} — ${term.definition.trim()}'
            : term.term,
      );
    }
  }

  return (
    existingValueObjects: List<String>.unmodifiable(existingVos),
    existingSystems: List<String>.unmodifiable(existingSystems),
    existingBoundedContexts: List<String>.unmodifiable(existingBcs),
    existingApplicationFunctions: List<String>.unmodifiable(
      existingAppFunctions,
    ),
    existingContracts: List<String>.unmodifiable(existingContracts),
    specBusinessObjects: List<String>.unmodifiable(specObjects),
    specBusinessRules: List<String>.unmodifiable(specRules),
    specLexiconTerms: List<String>.unmodifiable(specLexicon),
  );
}

/// Étapes ordonnées du wizard Reverse Design — API Backend.
enum ReverseDesignBackendStep {
  /// Étape 1 : préparation et copie du prompt d'audit IA backend.
  prompt(
    stepNumber: 1,
    shortLabel: 'Prompt d’audit IA',
    subtitle: 'Périmètre, dossier de sortie & 6 contrats JSON',
    icon: Icons.manage_search_rounded,
  ),

  /// Étape 2 : chargement des JSON d'audit et aperçu des 5 assistants backend.
  importPreview(
    stepNumber: 2,
    shortLabel: 'Import & 5 assistants',
    subtitle: 'Charger les JSON et choisir les volets à pré-remplir',
    icon: Icons.folder_open_rounded,
  ),

  /// Étape 3 : sélection du domaine cible et pré-remplissage des wizards.
  targetImport(
    stepNumber: 3,
    shortLabel: 'Domaine cible & Import',
    subtitle: 'Pré-remplir Modèles, VO, Outbound, Use Cases & API',
    icon: Icons.rocket_launch_rounded,
  );

  const ReverseDesignBackendStep({
    required this.stepNumber,
    required this.shortLabel,
    required this.subtitle,
    required this.icon,
  });

  /// Numéro d'ordre affiché (1 à 3).
  final int stepNumber;

  /// Libellé court affiché dans le stepper.
  final String shortLabel;

  /// Sous-titre explicatif court.
  final String subtitle;

  /// Icône représentative.
  final IconData icon;
}

/// Page dédiée de l'atelier **Reverse Design — API Backend** : pilotage IA
/// MCP par défaut (audit backend, validation stricte, import dans les 5
/// assistants, rejeu, CRUD incrémental et modération) avec bascule secondaire
/// vers le mode manuel en 3 étapes (Prompt autonome → Import JSON → Domaine).
class ReverseDesignBackendView extends StatefulWidget {
  /// Crée la vue Reverse Design — API Backend.
  const ReverseDesignBackendView({
    this.controller,
    this.mcpController,
    this.onOpenMcpSettings,
    this.pickDirectory,
    this.pickAttachments,
    this.onImported,
    this.onOpenWizard,
    this.initialBundle,
    this.initialDomainId,
    this.initialServiceId,
    this.initialIncludedPaths,
    this.initialReverseSpecDirectory,
    this.initialMode,
    super.key,
  });

  /// Contrôleur principal (requis pour lire le catalogue et persister l'import).
  final SpecForgeController? controller;

  /// Contrôleur du serveur MCP local pour afficher l'état et les actions live.
  final SpecMcpServerController? mcpController;

  /// Callback ouvrant l'onglet MCP du shell.
  final VoidCallback? onOpenMcpSettings;

  /// Sélecteur natif de dossier (injectable en test).
  final DirectoryPickerCallback? pickDirectory;

  /// Sélecteur multi-fichiers JSON (injectable en test).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Callback appelée après persistance réussie de l'import.
  final ReverseDesignBackendImportCallback? onImported;

  /// Callback permettant d'ouvrir directement l'un des 5 assistants backend.
  final void Function(String wizardId, String domainId)? onOpenWizard;

  /// Bundle pré-chargé optionnel (utile en test ou ré-import).
  final ReverseDesignBackendBundle? initialBundle;

  /// Domaine applicatif pré-sélectionné (ex. depuis la passerelle Reverse Spec).
  final String? initialDomainId;

  /// Service backend pré-sélectionné.
  final String? initialServiceId;

  /// Chemins backend inclus pré-remplis (ex. extraits des preuves Reverse Spec).
  final String? initialIncludedPaths;

  /// Dossier `reverse-spec/` de référence pré-rempli.
  final String? initialReverseSpecDirectory;

  /// Mode d'ouverture explicite (`mcp` par défaut, ou `manual` si un bundle
  /// pré-chargé est fourni).
  final ReverseWorkflowMode? initialMode;

  @override
  State<ReverseDesignBackendView> createState() =>
      _ReverseDesignBackendViewState();
}

class _ReverseDesignBackendViewState extends State<ReverseDesignBackendView> {
  // Mode principal (MCP recommandé par défaut, sauf bundle pré-chargé)
  late ReverseWorkflowMode _workflowMode;

  // Navigation stepper (mode manuel)
  ReverseDesignBackendStep _currentStep = ReverseDesignBackendStep.prompt;

  // Étape 1 : Prompt IA & périmètre partagé
  final _formKey = GlobalKey<FormState>();
  final _mcpScopeFormKey = GlobalKey<FormState>();
  final _outputDirectory = TextEditingController(
    text: defaultReverseDesignBackendOutputDirectory,
  );
  final _includedPaths = TextEditingController();
  final _excludedPaths = TextEditingController(
    text:
        '.git\nnode_modules\nvendor\nbuild\ndist\n.dart_tool\ntarget\nbin\nobj\nreverse-spec',
  );
  final _instructions = TextEditingController();
  final _reverseSpecDirectory = TextEditingController();
  String? _promptContextDomainId;
  String? _promptContextServiceId;
  bool _includeSpecContext = true;
  bool _copying = false;
  bool _promptCopied = false;

  // Étape 2 : Import JSON & sélection des 5 assistants
  final _importPathController = TextEditingController();
  bool _loadingBundle = false;
  String? _loadError;
  ReverseDesignBackendBundle? _bundle;
  bool _showAllWarnings = false;
  bool _importModelsContracts = true;
  bool _importValueObjects = true;
  bool _importOutboundMappings = true;
  bool _importUseCaseOrchestration = true;
  bool _importInboundEndpoints = true;

  // Étape 3 : Domaine cible & exécution
  bool _createNewDomain = false;
  String? _targetDomainId;
  final _newDomainNameController = TextEditingController();
  final _newDomainCodeController = TextEditingController();
  String? _targetServiceId;
  ReverseDesignConflictStrategy _conflictStrategy =
      ReverseDesignConflictStrategy.smartMerge;
  bool _importDetectedServices = true;
  bool _syncOutboundDependencies = false;
  bool _linkSpecOriginBaselines = true;
  String? _openWizardAfterImport = 'models_contracts';
  bool _importing = false;
  ReverseDesignBackendImportResult? _lastImportResult;

  // Feedback
  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    _workflowMode =
        widget.initialMode ??
        (widget.initialBundle != null
            ? ReverseWorkflowMode.manual
            : ReverseWorkflowMode.mcp);
    final catalog = widget.controller?.domainCatalog;
    final requestedDomainId = widget.initialDomainId?.trim();
    final activeDomainId =
        (requestedDomainId != null &&
            requestedDomainId.isNotEmpty &&
            (catalog?.domains.any((d) => d.id == requestedDomainId) ?? false))
        ? requestedDomainId
        : (widget.controller?.activeDesignDomainId ??
              catalog?.domains.firstOrNull?.id);
    _promptContextDomainId = activeDomainId;
    if (activeDomainId != null) {
      _targetDomainId = activeDomainId;
      _createNewDomain = false;
    } else {
      _createNewDomain = true;
    }

    if (widget.initialServiceId != null &&
        widget.initialServiceId!.trim().isNotEmpty) {
      _promptContextServiceId = widget.initialServiceId!.trim();
      _targetServiceId = widget.initialServiceId!.trim();
    }
    if (widget.initialIncludedPaths != null &&
        widget.initialIncludedPaths!.trim().isNotEmpty) {
      _includedPaths.text = widget.initialIncludedPaths!.trim();
    }
    if (widget.initialReverseSpecDirectory != null &&
        widget.initialReverseSpecDirectory!.trim().isNotEmpty) {
      _reverseSpecDirectory.text = widget.initialReverseSpecDirectory!.trim();
    }

    final preloaded = widget.initialBundle;
    if (preloaded != null) {
      _applyLoadedBundle(preloaded);
    }
  }

  @override
  void dispose() {
    _outputDirectory.dispose();
    _includedPaths.dispose();
    _excludedPaths.dispose();
    _instructions.dispose();
    _reverseSpecDirectory.dispose();
    _importPathController.dispose();
    _newDomainNameController.dispose();
    _newDomainCodeController.dispose();
    super.dispose();
  }

  DomainCatalog get _catalog =>
      widget.controller?.domainCatalog ?? DomainCatalog.empty;

  SpecForgeProject? get _activeSpecProject => widget.controller?.project;

  FunctionalDomain? get _promptContextDomain {
    final id = _promptContextDomainId;
    if (id == null) return null;
    return _catalog.domains.where((d) => d.id == id).firstOrNull;
  }

  List<Microservice> get _promptDomainBackendServices {
    final ctxDomain = _promptContextDomain;
    if (ctxDomain == null) return const <Microservice>[];
    return _catalog.microservices
        .where((s) => s.domainId == ctxDomain.id && s.kind.isBackend)
        .toList(growable: false);
  }

  Microservice? get _promptContextService {
    final id = _promptContextServiceId;
    if (id == null) return null;
    return _promptDomainBackendServices.where((s) => s.id == id).firstOrNull;
  }

  String get _normalizedOutputDirectory =>
      normalizeReverseDesignBackendOutputDirectory(_outputDirectory.text);

  String? _validateOutputDirectory(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.replaceAll(r'\', '/');
    if (normalized.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) {
      return 'Utilisez un chemin relatif au dépôt (ex. reverse-design-backend).';
    }
    if (normalized.split('/').any((s) => s == '..')) {
      return 'Le dossier de sortie ne doit pas remonter hors du dépôt (..).';
    }
    return null;
  }

  String get _prompt {
    final ctxDomain = _promptContextDomain;
    final ctxService = _promptContextService;
    final ctx = collectReverseDesignBackendPromptContext(
      catalog: _catalog,
      contextDomain: ctxDomain,
      contextService: ctxService,
      specProject: _includeSpecContext ? _activeSpecProject : null,
    );

    return buildReverseDesignBackendPrompt(
      outputDirectory: _outputDirectory.text,
      includedPaths: _includedPaths.text,
      excludedPaths: _excludedPaths.text,
      instructions: _instructions.text,
      targetDomainName: ctxDomain?.name ?? '',
      targetDomainCode: ctxDomain?.domainCode ?? '',
      targetServiceName: ctxService?.name ?? '',
      targetServiceCode: ctxService?.serviceCode ?? '',
      reverseSpecDirectory: _reverseSpecDirectory.text,
      existingValueObjects: ctx.existingValueObjects,
      existingSystems: ctx.existingSystems,
      existingBoundedContexts: ctx.existingBoundedContexts,
      existingApplicationFunctions: ctx.existingApplicationFunctions,
      existingContracts: ctx.existingContracts,
      specBusinessObjects: ctx.specBusinessObjects,
      specBusinessRules: ctx.specBusinessRules,
      specLexiconTerms: ctx.specLexiconTerms,
    );
  }

  int get _selectedWizardsCount {
    final b = _bundle;
    if (b == null) return 0;
    var count = 0;
    if (_importModelsContracts && b.contracts.isNotEmpty) count++;
    if (_importValueObjects && b.valueObjects.isNotEmpty) count++;
    if (_importOutboundMappings && b.outboundCalls.isNotEmpty) count++;
    if (_importUseCaseOrchestration &&
        (b.orchestration.useCases.isNotEmpty ||
            b.orchestration.sagas.isNotEmpty ||
            b.orchestration.cartography.isNotEmpty)) {
      count++;
    }
    if (_importInboundEndpoints && b.inboundEndpoints.isNotEmpty) count++;
    return count;
  }

  int _itemCountForStep(ReverseDesignBackendStep step) => switch (step) {
    ReverseDesignBackendStep.prompt => _promptCopied ? 1 : 0,
    ReverseDesignBackendStep.importPreview => _selectedWizardsCount,
    ReverseDesignBackendStep.targetImport =>
      _lastImportResult?.stats.totalImported ?? (_bundle != null ? 1 : 0),
  };

  void _applyLoadedBundle(ReverseDesignBackendBundle loaded) {
    _bundle = loaded;
    _showAllWarnings = false;
    _importPathController.text = loaded.sourceLocation;
    _importModelsContracts = loaded.contracts.isNotEmpty;
    _importValueObjects = loaded.valueObjects.isNotEmpty;
    _importOutboundMappings = loaded.outboundCalls.isNotEmpty;
    _importUseCaseOrchestration =
        loaded.orchestration.useCases.isNotEmpty ||
        loaded.orchestration.sagas.isNotEmpty ||
        loaded.orchestration.cartography.isNotEmpty;
    _importInboundEndpoints = loaded.inboundEndpoints.isNotEmpty;

    if (_newDomainNameController.text.trim().isEmpty) {
      final suggestedName = loaded.audit.suggestedDomainName.trim().isNotEmpty
          ? loaded.audit.suggestedDomainName.trim()
          : (loaded.audit.repository.trim().isNotEmpty
                ? loaded.audit.repository.trim()
                : 'Backend API');
      _newDomainNameController.text = suggestedName;
      _newDomainCodeController.text =
          loaded.audit.suggestedDomainCode.trim().isNotEmpty
          ? loaded.audit.suggestedDomainCode.trim()
          : ReverseDesignBackendImporter.suggestDomainCode(
              suggestedName,
              existingCodes: _catalog.domains.map((d) => d.domainCode),
            );
    }

    if (_catalog.domains.isEmpty) {
      _createNewDomain = true;
      _targetDomainId = null;
    } else if (_targetDomainId == null ||
        !_catalog.domains.any((d) => d.id == _targetDomainId)) {
      _targetDomainId = _catalog.domains.first.id;
    }
  }

  void _selectStep(ReverseDesignBackendStep target) {
    if (target == ReverseDesignBackendStep.targetImport) {
      if (_bundle == null || _selectedWizardsCount == 0) {
        setState(() {
          _feedbackIsError = true;
          _feedback =
              'Chargez un bundle JSON et sélectionnez au moins un assistant à pré-remplir avant l’étape 3.';
        });
        return;
      }
    }
    setState(() {
      _currentStep = target;
      _feedback = null;
      _feedbackIsError = false;
    });
  }

  Future<void> _copyWarnings(List<String> warnings) async {
    if (warnings.isEmpty) return;
    final payload = [
      'Avertissements de chargement (${warnings.length}) :',
      for (var i = 0; i < warnings.length; i++) '${i + 1}. ${warnings[i]}',
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: payload));
      if (!mounted) return;
      setState(() {
        _feedbackIsError = false;
        _feedback =
            '${warnings.length} avertissement(s) copié(s) dans le presse-papiers.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Copie impossible : ${error.message ?? error.code}';
      });
    }
  }

  Future<void> _openMcpPromptsDialog() {
    final ctxDomain = _promptContextDomain;
    final ctxService = _promptContextService;
    return showReverseMcpPromptsDialog(
      context,
      fullAuditPrompt: _prompt,
      mode: ReverseMcpPromptMode.reverseDesignBackend,
      outputDirectory: _normalizedOutputDirectory,
      includedPaths: _includedPaths.text,
      excludedPaths: _excludedPaths.text,
      instructions: _instructions.text,
      domainName: ctxDomain?.name ?? '',
      domainCode: ctxDomain?.domainCode ?? '',
      serviceName: ctxService?.name ?? '',
      serviceCode: ctxService?.serviceCode ?? '',
      reverseSpecDirectory: _reverseSpecDirectory.text,
      reverseImportHistory: widget.controller?.reverseImportHistory,
    );
  }

  Future<void> _copyPrompt() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _copying = true;
      _feedback = null;
      _feedbackIsError = false;
    });
    try {
      await Clipboard.setData(ClipboardData(text: _prompt));
      if (!mounted) return;
      setState(() {
        _promptCopied = true;
        _feedbackIsError = false;
        _feedback = 'Prompt Reverse API Backend copié dans le presse-papiers.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Copie impossible : ${error.message ?? error.code}';
      });
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  Future<void> _browseDirectory() async {
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final picked = await picker(
      _importPathController.text.trim().isNotEmpty
          ? _importPathController.text.trim()
          : null,
    );
    if (!mounted || picked == null || picked.trim().isEmpty) return;
    _importPathController.text = picked.trim();
    await _loadBundleFromPath();
  }

  Future<void> _loadBundleFromPath() async {
    setState(() {
      _loadingBundle = true;
      _loadError = null;
      _feedback = null;
    });
    try {
      final loaded = await ReverseDesignBackendBundleLoader.loadFromPath(
        _importPathController.text,
      );
      if (!mounted) return;
      setState(() {
        _applyLoadedBundle(loaded);
        _feedbackIsError = false;
        _feedback =
            'Bundle chargé : ${loaded.totalArtifactsCount} artefact(s) détecté(s) sur les 5 assistants backend.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error is FormatException
            ? error.message
            : error.toString();
      });
    } finally {
      if (mounted) setState(() => _loadingBundle = false);
    }
  }

  Future<void> _pickJsonFiles() async {
    final picker = widget.pickAttachments ?? VibeChatAttachment.pickFiles;
    setState(() {
      _loadingBundle = true;
      _loadError = null;
      _feedback = null;
    });
    try {
      final files = await picker();
      if (!mounted) return;
      if (files.isEmpty) {
        setState(() => _loadingBundle = false);
        return;
      }
      final filesByRelPath = <String, String>{};
      for (final file in files) {
        if (!file.name.toLowerCase().endsWith('.json')) continue;
        final text = utf8.decode(file.bytes, allowMalformed: false);
        filesByRelPath[file.name] = text;
      }
      final loaded = ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(
        filesByRelPath,
        sourceLocation: '${filesByRelPath.length} fichier(s) JSON sélectionné(s)',
      );
      if (!mounted) return;
      setState(() {
        _applyLoadedBundle(loaded);
        _feedbackIsError = false;
        _feedback =
            'Bundle chargé : ${loaded.totalArtifactsCount} artefact(s) détecté(s) depuis les fichiers JSON.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _loadError = error is FormatException
            ? error.message
            : error.toString();
      });
    } finally {
      if (mounted) setState(() => _loadingBundle = false);
    }
  }

  ReverseDesignBackendImportOptions _buildImportOptions({
    String? targetServiceIdOverride,
  }) => ReverseDesignBackendImportOptions(
    targetDomainId: _createNewDomain ? null : _targetDomainId,
    newDomainName: _newDomainNameController.text.trim(),
    newDomainCode: _newDomainCodeController.text.trim(),
    targetServiceId: _createNewDomain
        ? null
        : (targetServiceIdOverride ?? _targetServiceId),
    importValueObjects: _importValueObjects,
    importModelsContracts: _importModelsContracts,
    importOutboundMappings: _importOutboundMappings,
    importUseCaseOrchestration: _importUseCaseOrchestration,
    importInboundEndpoints: _importInboundEndpoints,
    conflictStrategy: _conflictStrategy,
    importDetectedServices:
        _importDetectedServices && (_bundle?.services.isNotEmpty ?? false),
    syncOutboundDependencies:
        _syncOutboundDependencies &&
        (_bundle?.outboundCalls.isNotEmpty ?? false),
    linkSpecOriginBaselines: _linkSpecOriginBaselines,
  );

  Future<void> _copyValidationErrors(
    List<ReverseDesignValidationIssue> errors,
  ) async {
    if (errors.isEmpty) return;
    final payload = [
      'Erreurs bloquantes de validation (${errors.length}) :',
      for (var i = 0; i < errors.length; i++) '${i + 1}. ${errors[i].format()}',
    ].join('\n');
    try {
      await Clipboard.setData(ClipboardData(text: payload));
      if (!mounted) return;
      setState(() {
        _feedbackIsError = false;
        _feedback =
            '${errors.length} erreur(s) copiée(s) dans le presse-papiers.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Copie impossible : ${error.message ?? error.code}';
      });
    }
  }

  Widget _buildValidationErrorsCard(
    ThemeData theme,
    ColorScheme colors,
    List<ReverseDesignValidationIssue> errors,
  ) => Container(
    key: const ValueKey('reverse-design-backend-validation-errors'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colors.errorContainer.withValues(alpha: 0.45),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colors.error.withValues(alpha: 0.55)),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 6,
      children: [
        Row(
          children: [
            Icon(Icons.error_outline_rounded, size: 18, color: colors.error),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Validation avant enregistrement : ${errors.length} erreur(s) bloquante(s)',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onErrorContainer,
                ),
              ),
            ),
            TextButton.icon(
              key: const ValueKey('rev-be-copy-validation-errors'),
              onPressed: () => _copyValidationErrors(errors),
              icon: const Icon(Icons.copy_all_rounded, size: 15),
              label: const Text('Copier'),
            ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 260),
          child: SingleChildScrollView(
            child: SelectionArea(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  for (var i = 0; i < errors.length; i++)
                    Text(
                      '${i + 1}. ${errors[i].format()}',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                        fontFamily: 'monospace',
                      ),
                    ),
                ],
              ),
            ),
          ),
        ),
      ],
    ),
  );

  Future<void> _executeImport() async {
    final controller = widget.controller;
    final bundle = _bundle;
    if (controller == null || bundle == null) return;

    if (!_createNewDomain &&
        (_targetDomainId == null || _targetDomainId!.trim().isEmpty)) {
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Sélectionnez un domaine applicatif cible ou créez-en un.';
      });
      return;
    }

    final options = _buildImportOptions();
    final validation = ReverseDesignBackendImporter.validateForImport(
      existing: controller.domainCatalog,
      bundle: bundle,
      options: options,
      strictReferences: true,
    );
    if (validation.hasErrors) {
      setState(() {
        _feedbackIsError = true;
        _feedback =
            'Validation échouée : ${validation.errors.length} erreur(s) bloquante(s) à corriger avant enregistrement.';
      });
      return;
    }

    setState(() {
      _importing = true;
      _feedback = null;
      _feedbackIsError = false;
    });
    try {
      final result = ReverseDesignBackendImporter.mergeIntoCatalog(
        existing: controller.domainCatalog,
        bundle: bundle,
        options: options,
        referenceSpecProject: _linkSpecOriginBaselines
            ? controller.project
            : null,
        strictReferences: true,
      );

      await controller.updateDomainCatalog(result.catalog);
      controller.setActiveDesignDomainId(result.domainId);
      final effectiveServiceId =
          result.resolvedServiceId ?? options.targetServiceId;
      if (effectiveServiceId != null) {
        controller.setActiveDesignBackendServiceId(
          result.domainId,
          effectiveServiceId,
        );
      }

      final savedEntry = SavedReverseImportEntry.tryBuildFromDisk(
        kind: ReverseImportKind.reverseDesignBackend,
        sourceLocation: bundle.sourceLocation,
        label: result.domainName,
        projectId: controller.project?.id,
        projectName: controller.project?.name,
        domainId: result.domainId,
        domainName: result.domainName,
        serviceId: effectiveServiceId,
        lastOptions: <String, Object?>{
          'targetDomainId': result.domainId,
          'targetServiceId': ?effectiveServiceId,
          'conflictStrategy': options.effectiveConflictStrategy.name,
          'importValueObjects': options.importValueObjects,
          'importModelsContracts': options.importModelsContracts,
          'importOutboundMappings': options.importOutboundMappings,
          'importUseCaseOrchestration': options.importUseCaseOrchestration,
          'importInboundEndpoints': options.importInboundEndpoints,
          'importDetectedServices': options.importDetectedServices,
          'syncOutboundDependencies': options.syncOutboundDependencies,
          'linkSpecOriginBaselines': options.linkSpecOriginBaselines,
        },
      );
      if (savedEntry != null) {
        await controller.recordReverseImportPath(savedEntry);
      }

      if (!mounted) return;
      setState(() {
        _lastImportResult = result;
        _targetDomainId = result.domainId;
        _createNewDomain = false;
        _feedbackIsError = false;
        _feedback =
            'Domaine « ${result.domainName} » pré-rempli : '
            '${result.stats.formatCompactSummary()}.';
      });
      widget.onImported?.call(result, openWizardId: _openWizardAfterImport);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Import impossible : $error';
      });
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  static int _countNonEmptyLines(String raw) => raw
      .split(RegExp(r'\r?\n'))
      .map((line) => line.trim())
      .where((line) => line.isNotEmpty)
      .length;

  List<String> _buildScopeSummaryPills() {
    final includedCount = _countNonEmptyLines(_includedPaths.text);
    final excludedCount = _countNonEmptyLines(_excludedPaths.text);
    final refSpec = _reverseSpecDirectory.text.trim();
    return <String>[
      'Dossier : $_normalizedOutputDirectory',
      if (refSpec.isNotEmpty) 'Ref. Spec : $refSpec',
      includedCount == 0
          ? 'Périmètre : tout le dépôt'
          : 'Inclus : $includedCount chemin(s)',
      'Exclus : $excludedCount',
      if (_instructions.text.trim().isNotEmpty) 'Consignes personnalisées',
    ];
  }

  void _setWorkflowMode(
    ReverseWorkflowMode target, {
    ReverseDesignBackendStep? manualStep,
  }) {
    setState(() {
      _workflowMode = target;
      if (manualStep != null) {
        _currentStep = manualStep;
      }
      _feedback = null;
      _feedbackIsError = false;
    });
  }

  Widget _buildDomainAndServiceSelectors({required bool compact}) {
    final domains = _catalog.domains;
    if (domains.isEmpty) return const SizedBox.shrink();

    final domainDropdown = DropdownButtonFormField<String?>(
      key: const ValueKey('reverse-design-backend-context-domain'),
      initialValue: _promptContextDomainId,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Domaine applicatif cible (optionnel)',
        helperText: compact
            ? 'Transmis automatiquement au prompt MCP (`domainIdOrCode`).'
            : 'Injecte le nom du domaine, les Bounded Contexts, les contrats, les Value Objects et les applicatifs existants dans le prompt.',
      ),
      items: <DropdownMenuItem<String?>>[
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Auto-détection (aucun domaine pré-sélectionné)'),
        ),
        for (final domain in domains)
          DropdownMenuItem<String?>(
            value: domain.id,
            child: Text('${domain.name} (${domain.domainCode})'),
          ),
      ],
      onChanged: (value) => setState(() {
        _promptContextDomainId = value;
        _promptContextServiceId = null;
        if (value != null) {
          _targetDomainId = value;
          _targetServiceId = null;
          _createNewDomain = false;
        }
      }),
    );

    final services = _promptDomainBackendServices;
    if (services.isEmpty) {
      return domainDropdown;
    }

    final serviceDropdown = DropdownButtonFormField<String?>(
      key: const ValueKey('reverse-design-backend-context-service'),
      initialValue: services.any((s) => s.id == _promptContextServiceId)
          ? _promptContextServiceId
          : null,
      isExpanded: true,
      decoration: InputDecoration(
        labelText: 'Service backend ciblé (optionnel)',
        helperText: compact
            ? 'Cible un service précis (`serviceIdOrCode`) pour les gros dépôts.'
            : 'Concentre l’audit sur ce service et pré-sélectionne sa portée à l’étape 3.',
      ),
      items: <DropdownMenuItem<String?>>[
        const DropdownMenuItem<String?>(
          value: null,
          child: Text('Tout le domaine (aucun service spécifique)'),
        ),
        for (final svc in services)
          DropdownMenuItem<String?>(
            value: svc.id,
            child: Text('${svc.name} (${svc.serviceCode})'),
          ),
      ],
      onChanged: (value) => setState(() {
        _promptContextServiceId = value;
        _targetServiceId = value;
      }),
    );

    if (!compact) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [domainDropdown, serviceDropdown],
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        if (constraints.maxWidth >= 720) {
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: domainDropdown),
              const SizedBox(width: 16),
              Expanded(child: serviceDropdown),
            ],
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [domainDropdown, serviceDropdown],
        );
      },
    );
  }

  Widget _buildMcpContent(ThemeData theme, ColorScheme colors) {
    final ctxDomain = _promptContextDomain;
    final ctxService = _promptContextService;
    final savedEntries =
        widget.controller?.reverseImportHistory.entriesForKind(
          ReverseImportKind.reverseDesignBackend,
        ) ??
        const <SavedReverseImportEntry>[];

    return Column(
      key: const ValueKey('reverse-design-backend-mcp-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        ReverseMcpStatusBanner(
          mode: ReverseMcpPromptMode.reverseDesignBackend,
          mcpController: widget.mcpController,
          onOpenMcpSettings: widget.onOpenMcpSettings,
        ),
        if (_catalog.domains.isNotEmpty)
          _buildDomainAndServiceSelectors(compact: true),
        Form(
          key: _mcpScopeFormKey,
          onChanged: () => setState(() => _feedback = null),
          child: ReverseScopeSummaryTile(
            tileKey: const ValueKey('reverse-design-backend-mcp-scope-tile'),
            summaryPills: _buildScopeSummaryPills(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                TextFormField(
                  key: const ValueKey('reverse-design-backend-reverse-spec-dir'),
                  controller: _reverseSpecDirectory,
                  validator: _validateOutputDirectory,
                  decoration: const InputDecoration(
                    labelText: 'Dossier Reverse Spec existant (optionnel)',
                    hintText: 'reverse-spec',
                    helperText:
                        'Permet à l’IA de consulter reverse-spec/ comme grille de vocabulaire tout en gardant le code comme vérité.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey(
                    'reverse-design-backend-output-directory',
                  ),
                  controller: _outputDirectory,
                  validator: _validateOutputDirectory,
                  decoration: const InputDecoration(
                    labelText: 'Dossier de sortie des JSON',
                    helperText:
                        'Chemin relatif créé par l’IA (défaut : reverse-design-backend). Le reste du dépôt reste en lecture seule.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('reverse-design-backend-included-paths'),
                  controller: _includedPaths,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText:
                        'Chemins backend inclus (optionnel, un par ligne)',
                    helperText:
                        'Ex. src/modules/orders, services/billing-api. Vide = tout le dépôt hors exclusions.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('reverse-design-backend-excluded-paths'),
                  controller: _excludedPaths,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Chemins exclus (un par ligne)',
                    helperText:
                        'Les tests et specs OpenAPI/AsyncAPI restent inclus comme preuves.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('reverse-design-backend-instructions'),
                  controller: _instructions,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Contexte technique et consignes complémentaires',
                    hintText:
                        'Framework (NestJS, Spring, .NET…), préfixe d’API, conventions DTO, services externes prioritaires…',
                  ),
                ),
                Text(
                  'En mode MCP, l’outil `prepare_reverse_design_backend_audit` injecte automatiquement le catalogue Design, les Value Objects, les contrats et le contexte Spec actif.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        ReverseMcpWorkspacePanel(
          fullAuditPrompt: _prompt,
          mode: ReverseMcpPromptMode.reverseDesignBackend,
          outputDirectory: _normalizedOutputDirectory,
          includedPaths: _includedPaths.text,
          excludedPaths: _excludedPaths.text,
          instructions: _instructions.text,
          domainName: ctxDomain?.name ?? '',
          domainCode: ctxDomain?.domainCode ?? '',
          serviceName: ctxService?.name ?? '',
          serviceCode: ctxService?.serviceCode ?? '',
          reverseSpecDirectory: _reverseSpecDirectory.text,
          savedEntries: savedEntries,
          validateBeforeCopy: () =>
              _mcpScopeFormKey.currentState?.validate() ?? true,
          onPromptCopied: (tpl) {
            if (!mounted) return;
            setState(() {
              _promptCopied = true;
              _feedbackIsError = false;
              _feedback = 'Prompt MCP « ${tpl.title} » copié.';
            });
          },
          onSwitchToManualMode: () =>
              _setWorkflowMode(ReverseWorkflowMode.manual),
          onOpenSavedEntryInManual: (entry) {
            _importPathController.text = entry.effectiveDirectoryPath;
            _setWorkflowMode(
              ReverseWorkflowMode.manual,
              manualStep: ReverseDesignBackendStep.importPreview,
            );
            _loadBundleFromPath();
          },
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final busy = _copying || _loadingBundle || _importing;
    final isMcpMode = _workflowMode == ReverseWorkflowMode.mcp;

    final Widget stepContent = isMcpMode
        ? _buildMcpContent(theme, colors)
        : switch (_currentStep) {
            ReverseDesignBackendStep.prompt => _buildPromptStep(theme, colors),
            ReverseDesignBackendStep.importPreview => _buildImportPreviewStep(
              theme,
              colors,
            ),
            ReverseDesignBackendStep.targetImport => _buildTargetImportStep(
              theme,
              colors,
            ),
          };
    final footerActions = isMcpMode
        ? const <Widget>[]
        : _buildFooterActions(busy);

    return Column(
      key: const ValueKey('reverse-design-backend-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ReverseWorkflowModeBar(
          mode: _workflowMode,
          onModeChanged: (next) => _setWorkflowMode(next),
          keyPrefix: 'reverse-design-backend',
          disabled: busy,
          mcpController: widget.mcpController,
          onOpenMcpSettings: widget.onOpenMcpSettings,
        ),
        if (!isMcpMode)
          _ReverseDesignBackendStepper(
            currentStep: _currentStep,
            onSelectStep: _selectStep,
            itemCountForStep: _itemCountForStep,
            disabled: busy,
          ),
        Expanded(
          child: Align(
            alignment: Alignment.topCenter,
            child: SingleChildScrollView(
              padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 1120),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(14),
                          ),
                          child: Icon(
                            isMcpMode
                                ? Icons.hub_rounded
                                : Icons.manage_search_rounded,
                            color: colors.onPrimaryContainer,
                            size: 26,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                isMcpMode
                                    ? 'Reverse API Backend · Pilotage MCP'
                                    : 'Reverse Design · Reverse API Backend',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                isMcpMode
                                    ? 'Automatisez l’audit technique backend, la validation stricte et le pré-remplissage des 5 assistants via le serveur MCP'
                                    : 'Flux manuel : copier le prompt d’audit puis importer les 6 fichiers JSON dans les 5 assistants backend',
                                style: theme.textTheme.bodyMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 20),
                    Card(
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                        side: BorderSide(color: colors.outlineVariant),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            stepContent,
                            if (_feedback != null ||
                                footerActions.isNotEmpty) ...[
                              const SizedBox(height: 20),
                              Wrap(
                                alignment: WrapAlignment.end,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                spacing: 12,
                                runSpacing: 8,
                                children: [
                                  if (_feedback != null)
                                    Text(
                                      _feedback!,
                                      key: const ValueKey(
                                        'reverse-design-backend-feedback',
                                      ),
                                      style: TextStyle(
                                        color: _feedbackIsError
                                            ? colors.error
                                            : colors.primary,
                                        fontWeight: FontWeight.w500,
                                      ),
                                    ),
                                  ...footerActions,
                                ],
                              ),
                            ],
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildPromptStep(ThemeData theme, ColorScheme colors) {
    final outputDir = _normalizedOutputDirectory;
    final domains = _catalog.domains;

    return Form(
      key: _formKey,
      onChanged: () => setState(() => _feedback = null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.28),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
            ),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 8,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.hub_rounded, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Text(
                        'Mode manuel (sans MCP) : préférez le Pilotage MCP pour automatiser la préparation, la validation stricte et l’import dans les 5 assistants.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                TextButton.icon(
                  key: const ValueKey('reverse-design-backend-return-to-mcp'),
                  onPressed: () => _setWorkflowMode(ReverseWorkflowMode.mcp),
                  icon: const Icon(Icons.hub_outlined, size: 16),
                  label: const Text('Passer en mode MCP'),
                ),
              ],
            ),
          ),
          const Text(
            'Ce prompt guide une IA (Claude Code, Copilot, Cursor…) en lecture seule '
            'sur un dépôt backend pour extraire fidèlement l’implémentation réelle et '
            'générer 6 fichiers JSON prêts à pré-remplir les 5 assistants backend :',
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: const <Widget>[
              _WizardTargetPill(
                icon: Icons.data_object_rounded,
                label: 'Modèles & Contrats',
              ),
              _WizardTargetPill(
                icon: Icons.diamond_outlined,
                label: 'Catalogue des Value Objects',
              ),
              _WizardTargetPill(
                icon: Icons.map_outlined,
                label: 'Mapping sortant',
              ),
              _WizardTargetPill(
                icon: Icons.check_circle_outline_rounded,
                label: 'Cas d’usage & orchestration',
              ),
              _WizardTargetPill(
                icon: Icons.hub_outlined,
                label: 'Points d’entrée entrants',
              ),
            ],
          ),
          Container(
            key: const ValueKey('reverse-design-backend-output-tree'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: SelectableText(
              '$outputDir/\n'
              '├── index.json                  (manifeste, stack détectée, services, couverture & questions)\n'
              '├── value-objects.json          (Catalogue des Value Objects : Shared Kernel & domaine)\n'
              '├── models-contracts.json       (Modèles, DTO, Messages, Attributs, RG & Couche Domain)\n'
              '├── outbound-mapping.json       (Appels REST sortants, PUBLISH/SEND AsyncAPI, ACL & résilience)\n'
              '├── usecases-orchestration.json (Cartographie, Use Cases CQRS 10 sections & Sagas Mermaid)\n'
              '└── inbound-endpoints.json      (Routes REST OpenAPI 3.0.3 & consumers AsyncAPI SUBSCRIBE/RECEIVE)',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
          if (domains.isNotEmpty)
            DropdownButtonFormField<String?>(
              key: const ValueKey('reverse-design-backend-context-domain'),
              initialValue: _promptContextDomainId,
              decoration: const InputDecoration(
                labelText: 'Domaine applicatif de contexte (optionnel)',
                helperText:
                    'Injecte le nom du domaine, les Bounded Contexts, les contrats, les Value Objects et les applicatifs existants dans le prompt.',
              ),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Auto-détection (aucun domaine pré-sélectionné)'),
                ),
                for (final domain in domains)
                  DropdownMenuItem<String?>(
                    value: domain.id,
                    child: Text('${domain.name} (${domain.domainCode})'),
                  ),
              ],
              onChanged: (value) => setState(() {
                _promptContextDomainId = value;
                _promptContextServiceId = null;
                if (value != null) {
                  _targetDomainId = value;
                  _targetServiceId = null;
                  _createNewDomain = false;
                }
              }),
            ),
          if (_promptDomainBackendServices.isNotEmpty)
            DropdownButtonFormField<String?>(
              key: const ValueKey('reverse-design-backend-context-service'),
              initialValue: _promptDomainBackendServices.any(
                (s) => s.id == _promptContextServiceId,
              )
                  ? _promptContextServiceId
                  : null,
              decoration: const InputDecoration(
                labelText: 'Service backend ciblé (optionnel)',
                helperText:
                    'Concentre l’audit sur ce service et pré-sélectionne sa portée à l’étape 3.',
              ),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Tout le domaine (aucun service spécifique)'),
                ),
                for (final svc in _promptDomainBackendServices)
                  DropdownMenuItem<String?>(
                    value: svc.id,
                    child: Text('${svc.name} (${svc.serviceCode})'),
                  ),
              ],
              onChanged: (value) => setState(() {
                _promptContextServiceId = value;
                _targetServiceId = value;
              }),
            ),
          if (_activeSpecProject != null)
            SwitchListTile(
              key: const ValueKey('reverse-design-backend-include-spec-context'),
              contentPadding: EdgeInsets.zero,
              title: Text(
                'Injecter le contexte Spec actif (« ${_activeSpecProject!.name} »)',
              ),
              subtitle: const Text(
                'Fournit les objets métier, codes RG-xxx et termes du lexique Spec afin que l’IA réutilise les mêmes identifiants.',
              ),
              value: _includeSpecContext,
              onChanged: (v) => setState(() => _includeSpecContext = v),
            ),
          TextFormField(
            key: const ValueKey('reverse-design-backend-reverse-spec-dir'),
            controller: _reverseSpecDirectory,
            validator: _validateOutputDirectory,
            decoration: const InputDecoration(
              labelText: 'Dossier Reverse Spec existant (optionnel)',
              hintText: 'reverse-spec',
              helperText:
                  'Si renseigné, indique à l’IA qu’elle peut consulter reverse-spec/ comme grille de vocabulaire tout en gardant le code comme vérité.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-design-backend-output-directory'),
            controller: _outputDirectory,
            validator: _validateOutputDirectory,
            decoration: const InputDecoration(
              labelText: 'Dossier de sortie des JSON',
              helperText:
                  'Chemin relatif créé par l’IA (défaut : reverse-design-backend). Le reste du dépôt reste en lecture seule.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-design-backend-included-paths'),
            controller: _includedPaths,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Chemins backend inclus (optionnel, un par ligne)',
              helperText: 'Ex. src/modules/orders, services/billing-api. Vide = tout le dépôt hors exclusions.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-design-backend-excluded-paths'),
            controller: _excludedPaths,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Chemins exclus (un par ligne)',
              helperText: 'Les tests et specs OpenAPI/AsyncAPI restent inclus comme preuves.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-design-backend-instructions'),
            controller: _instructions,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Contexte technique et consignes complémentaires',
              hintText:
                  'Framework (NestJS, Spring, .NET…), préfixe d’API, conventions DTO, services externes prioritaires…',
            ),
          ),
          ExpansionTile(
            key: const ValueKey('reverse-design-backend-preview'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Aperçu du prompt et des 6 contrats JSON'),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  _prompt,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildImportPreviewStep(ThemeData theme, ColorScheme colors) {
    final bundle = _bundle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        const Text(
          'Pointez vers le dossier généré par l’IA (ex. reverse-design-backend) '
          'ou sélectionnez directement les fichiers JSON pour prévisualiser et '
          'choisir les assistants backend à pré-remplir.',
        ),
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('reverse-design-backend-import-path'),
                controller: _importPathController,
                decoration: const InputDecoration(
                  labelText: 'Chemin du dossier d’audit ou d’un fichier JSON',
                  hintText: r'C:\mon-repo\reverse-design-backend',
                ),
                onSubmitted: (_) => _loadBundleFromPath(),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                key: const ValueKey('reverse-design-backend-browse-dir'),
                onPressed: _loadingBundle ? null : _browseDirectory,
                icon: const Icon(Icons.folder_open_rounded, size: 18),
                label: const Text('Dossier…'),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: OutlinedButton.icon(
                key: const ValueKey('reverse-design-backend-pick-files'),
                onPressed: _loadingBundle ? null : _pickJsonFiles,
                icon: const Icon(Icons.upload_file_rounded, size: 18),
                label: const Text('Fichiers JSON…'),
              ),
            ),
            const SizedBox(width: 8),
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: FilledButton.tonalIcon(
                key: const ValueKey('reverse-design-backend-load-path'),
                onPressed: _loadingBundle ? null : _loadBundleFromPath,
                icon: _loadingBundle
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.refresh_rounded, size: 18),
                label: const Text('Charger'),
              ),
            ),
          ],
        ),
        if (_loadError != null)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.errorContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.error.withValues(alpha: 0.5)),
            ),
            child: Text(
              _loadError!,
              style: TextStyle(color: colors.onErrorContainer),
            ),
          ),
        if (bundle != null) ...[
          Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.4),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Icon(
                      Icons.verified_rounded,
                      size: 18,
                      color: colors.primary,
                    ),
                    Text(
                      bundle.audit.repository.isNotEmpty
                          ? bundle.audit.repository
                          : bundle.sourceLocation,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (bundle.audit.revision.isNotEmpty)
                      Chip(
                        label: Text(bundle.audit.revision),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (bundle.audit.detectedTechStack.isNotEmpty)
                      Chip(
                        label: Text(bundle.audit.detectedTechStack),
                        visualDensity: VisualDensity.compact,
                      ),
                    if (bundle.audit.detectedArchitecture.isNotEmpty)
                      Chip(
                        label: Text(bundle.audit.detectedArchitecture),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
                if (bundle.audit.summary.isNotEmpty)
                  Text(
                    bundle.audit.summary,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
          ),
          if (bundle.validationReport.hasErrors)
            _buildValidationErrorsCard(
              theme,
              colors,
              bundle.validationReport.errors,
            ),
          if (bundle.warnings.isNotEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.tertiaryContainer.withValues(alpha: 0.35),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: colors.tertiary.withValues(alpha: 0.4)),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Avertissements de chargement (${bundle.warnings.length})',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        key: const ValueKey('rev-be-copy-warnings'),
                        onPressed: () => _copyWarnings(bundle.warnings),
                        icon: const Icon(Icons.copy_all_rounded, size: 15),
                        label: const Text('Copier'),
                      ),
                      if (bundle.warnings.length > 8)
                        TextButton.icon(
                          key: const ValueKey('rev-be-toggle-warnings'),
                          onPressed: () => setState(
                            () => _showAllWarnings = !_showAllWarnings,
                          ),
                          icon: Icon(
                            _showAllWarnings
                                ? Icons.unfold_less_rounded
                                : Icons.unfold_more_rounded,
                            size: 16,
                          ),
                          label: Text(
                            _showAllWarnings
                                ? 'Réduire'
                                : 'Tout afficher (${bundle.warnings.length})',
                          ),
                        ),
                    ],
                  ),
                  if (_showAllWarnings)
                    ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 320),
                      child: SingleChildScrollView(
                        child: SelectionArea(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            spacing: 4,
                            children: [
                              for (var i = 0; i < bundle.warnings.length; i++)
                                Text(
                                  '${i + 1}. ${bundle.warnings[i]}',
                                  style: theme.textTheme.bodySmall,
                                ),
                            ],
                          ),
                        ),
                      ),
                    )
                  else ...[
                    SelectionArea(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          for (final warning in bundle.warnings.take(8))
                            Text(
                              '• $warning',
                              style: theme.textTheme.bodySmall,
                            ),
                        ],
                      ),
                    ),
                    if (bundle.warnings.length > 8)
                      Text(
                        '… +${bundle.warnings.length - 8} autre(s) avertissement(s) masqué(s). '
                        'Cliquez sur « Tout afficher » ou « Copier » pour la trace complète.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontStyle: FontStyle.italic,
                        ),
                      ),
                  ],
                ],
              ),
            ),
          Text(
            'Assistants backend détectés dans le bundle (cochez les volets à pré-remplir) :',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          _WizardImportCheckboxCard(
            checkboxKey: const ValueKey('rev-be-toggle-models-contracts'),
            icon: Icons.data_object_rounded,
            title: '1. Modèles & Contrats',
            subtitle:
                '${bundle.contracts.length} contrat(s) · '
                '${bundle.domainLayersCount} couche(s) Domain · '
                '${bundle.businessRulesCount} règle(s) de gestion',
            previewLabels: [
              for (final c in bundle.contracts.take(6))
                '${c.technicalName} (${c.contractType})',
            ],
            extraCount: bundle.contracts.length > 6
                ? bundle.contracts.length - 6
                : 0,
            enabled: bundle.contracts.isNotEmpty,
            value: _importModelsContracts && bundle.contracts.isNotEmpty,
            onChanged: (v) =>
                setState(() => _importModelsContracts = v ?? false),
          ),
          _WizardImportCheckboxCard(
            checkboxKey: const ValueKey('rev-be-toggle-value-objects'),
            icon: Icons.diamond_outlined,
            title: '2. Catalogue des Value Objects',
            subtitle:
                '${bundle.domainValueObjectsCount} domaine applicatif · '
                '${bundle.sharedValueObjectsCount} partagé(s) (Shared Kernel)',
            previewLabels: [
              for (final vo in bundle.valueObjects.take(6))
                '${vo.spec.technicalName} (${vo.scope == ValueObjectScope.shared ? 'Shared' : 'Domaine'})',
            ],
            extraCount: bundle.valueObjects.length > 6
                ? bundle.valueObjects.length - 6
                : 0,
            enabled: bundle.valueObjects.isNotEmpty,
            value: _importValueObjects && bundle.valueObjects.isNotEmpty,
            onChanged: (v) => setState(() => _importValueObjects = v ?? false),
          ),
          _WizardImportCheckboxCard(
            checkboxKey: const ValueKey('rev-be-toggle-outbound-mapping'),
            icon: Icons.map_outlined,
            title: '3. Mapping sortant',
            subtitle:
                '${bundle.outboundCalls.length} appel(s) sortant(s) · '
                '${bundle.outboundMappingsRulesCount} règle(s) ACL',
            previewLabels: [
              for (final call in bundle.outboundCalls.take(6))
                '${call.method} ${call.path}',
            ],
            extraCount: bundle.outboundCalls.length > 6
                ? bundle.outboundCalls.length - 6
                : 0,
            enabled: bundle.outboundCalls.isNotEmpty,
            value: _importOutboundMappings && bundle.outboundCalls.isNotEmpty,
            onChanged: (v) =>
                setState(() => _importOutboundMappings = v ?? false),
          ),
          _WizardImportCheckboxCard(
            checkboxKey: const ValueKey('rev-be-toggle-usecases'),
            icon: Icons.check_circle_outline_rounded,
            title: '4. Cas d’usage & orchestration',
            subtitle:
                '${bundle.orchestration.useCases.length} cas d’usage · '
                '${bundle.orchestration.sagas.length} saga(s) · '
                '${bundle.orchestration.cartography.length} contexte(s)',
            previewLabels: [
              for (final uc in bundle.orchestration.useCases.take(4))
                '${uc.code} ${uc.name}',
              for (final saga in bundle.orchestration.sagas.take(2))
                '${saga.code} ${saga.name}',
            ],
            extraCount:
                (bundle.orchestration.useCases.length +
                        bundle.orchestration.sagas.length) >
                    6
                ? (bundle.orchestration.useCases.length +
                          bundle.orchestration.sagas.length) -
                      6
                : 0,
            enabled:
                bundle.orchestration.useCases.isNotEmpty ||
                bundle.orchestration.sagas.isNotEmpty ||
                bundle.orchestration.cartography.isNotEmpty,
            value:
                _importUseCaseOrchestration &&
                (bundle.orchestration.useCases.isNotEmpty ||
                    bundle.orchestration.sagas.isNotEmpty ||
                    bundle.orchestration.cartography.isNotEmpty),
            onChanged: (v) =>
                setState(() => _importUseCaseOrchestration = v ?? false),
          ),
          _WizardImportCheckboxCard(
            checkboxKey: const ValueKey('rev-be-toggle-inbound-endpoints'),
            icon: Icons.hub_outlined,
            title: '5. Points d’entrée entrants',
            subtitle:
                '${bundle.inboundRestCount} REST · '
                '${bundle.inboundAsyncCount} canal(aux) AsyncAPI',
            previewLabels: [
              for (final ep in bundle.inboundEndpoints.take(6))
                '${ep.method} ${ep.path}',
            ],
            extraCount: bundle.inboundEndpoints.length > 6
                ? bundle.inboundEndpoints.length - 6
                : 0,
            enabled: bundle.inboundEndpoints.isNotEmpty,
            value: _importInboundEndpoints && bundle.inboundEndpoints.isNotEmpty,
            onChanged: (v) =>
                setState(() => _importInboundEndpoints = v ?? false),
          ),
          if (bundle.openQuestions.isNotEmpty)
            ExpansionTile(
              tilePadding: EdgeInsets.zero,
              title: Text(
                'Questions ouvertes remontées par l’audit (${bundle.openQuestions.length})',
              ),
              children: [
                for (final q in bundle.openQuestions)
                  ListTile(
                    dense: true,
                    leading: const Icon(Icons.help_outline_rounded, size: 18),
                    title: Text(q.question),
                    subtitle: q.impact.isNotEmpty || q.context.isNotEmpty
                        ? Text(
                            [
                              if (q.context.isNotEmpty) q.context,
                              if (q.impact.isNotEmpty) 'Impact : ${q.impact}',
                            ].join(' · '),
                          )
                        : null,
                  ),
              ],
            ),
        ],
      ],
    );
  }

  Widget _buildTargetImportStep(ThemeData theme, ColorScheme colors) {
    final domains = _catalog.domains;
    final selectedDomain = _createNewDomain
        ? null
        : domains.where((d) => d.id == _targetDomainId).firstOrNull;
    final domainBackendServices = selectedDomain == null
        ? const <Microservice>[]
        : _catalog.microservices
              .where(
                (s) => s.domainId == selectedDomain.id && s.kind.isBackend,
              )
              .toList(growable: false);
    final validServiceId =
        domainBackendServices.any((s) => s.id == _targetServiceId)
        ? _targetServiceId
        : null;
    final preview = _bundle == null
        ? null
        : ReverseDesignBackendImporter.previewMerge(
            existing: _catalog,
            bundle: _bundle!,
            options: ReverseDesignBackendImportOptions(
              targetDomainId: _createNewDomain ? null : _targetDomainId,
              newDomainName: _newDomainNameController.text.trim(),
              newDomainCode: _newDomainCodeController.text.trim(),
              targetServiceId: _createNewDomain ? null : validServiceId,
              importValueObjects: _importValueObjects,
              importModelsContracts: _importModelsContracts,
              importOutboundMappings: _importOutboundMappings,
              importUseCaseOrchestration: _importUseCaseOrchestration,
              importInboundEndpoints: _importInboundEndpoints,
              conflictStrategy: _conflictStrategy,
              importDetectedServices:
                  _importDetectedServices && _bundle!.services.isNotEmpty,
              syncOutboundDependencies:
                  _syncOutboundDependencies && _bundle!.outboundCalls.isNotEmpty,
              linkSpecOriginBaselines: _linkSpecOriginBaselines,
            ),
            referenceSpecProject: _linkSpecOriginBaselines
                ? _activeSpecProject
                : null,
          );

    final validationReport = _bundle == null
        ? null
        : ReverseDesignBackendImporter.validateForImport(
            existing: _catalog,
            bundle: _bundle!,
            options: _buildImportOptions(targetServiceIdOverride: validServiceId),
            strictReferences: true,
          );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        if (validationReport != null && validationReport.hasErrors)
          _buildValidationErrorsCard(
            theme,
            colors,
            validationReport.errors,
          ),
        const Text(
          'Choisissez le domaine applicatif Design à pré-remplir avec les artefacts '
          'sélectionnés (ou créez un nouveau domaine), puis lancez l’import.',
        ),
        SegmentedButton<bool>(
          key: const ValueKey('reverse-design-backend-domain-mode'),
          segments: <ButtonSegment<bool>>[
            ButtonSegment<bool>(
              value: false,
              enabled: domains.isNotEmpty,
              icon: const Icon(Icons.domain_rounded, size: 18),
              label: Text('Domaine existant (${domains.length})'),
            ),
            const ButtonSegment<bool>(
              value: true,
              icon: Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text('Nouveau domaine applicatif'),
            ),
          ],
          selected: <bool>{_createNewDomain},
          onSelectionChanged: (selection) => setState(() {
            _createNewDomain = selection.first;
            if (!_createNewDomain &&
                _targetDomainId == null &&
                domains.isNotEmpty) {
              _targetDomainId = domains.first.id;
            }
          }),
        ),
        if (!_createNewDomain && domains.isNotEmpty) ...[
          DropdownButtonFormField<String>(
            key: const ValueKey('reverse-design-backend-target-domain'),
            initialValue: selectedDomain?.id ?? domains.first.id,
            decoration: const InputDecoration(
              labelText: 'Domaine applicatif cible',
            ),
            items: [
              for (final d in domains)
                DropdownMenuItem<String>(
                  value: d.id,
                  child: Text('${d.name} (${d.domainCode})'),
                ),
            ],
            onChanged: (value) => setState(() {
              _targetDomainId = value;
              _targetServiceId = null;
            }),
          ),
          if (domainBackendServices.isNotEmpty)
            DropdownButtonFormField<String?>(
              key: const ValueKey('reverse-design-backend-target-service'),
              initialValue: validServiceId,
              decoration: const InputDecoration(
                labelText: 'Portée applicatif / service backend (optionnel)',
                helperText:
                    'Rattache les artefacts importés à un service précis ou les laisse partagés sur tout le domaine.',
              ),
              items: <DropdownMenuItem<String?>>[
                const DropdownMenuItem<String?>(
                  value: null,
                  child: Text('Domaine global (partagé)'),
                ),
                for (final svc in domainBackendServices)
                  DropdownMenuItem<String?>(
                    value: svc.id,
                    child: Text('${svc.name} (${svc.serviceCode})'),
                  ),
              ],
              onChanged: (value) => setState(() => _targetServiceId = value),
            ),
        ] else ...[
          Row(
            children: [
              Expanded(
                flex: 2,
                child: TextField(
                  key: const ValueKey('reverse-design-backend-new-domain-name'),
                  controller: _newDomainNameController,
                  decoration: const InputDecoration(
                    labelText: 'Nom du nouveau domaine applicatif',
                    hintText: 'Gestion des commandes',
                  ),
                  onChanged: (value) {
                    if (_newDomainCodeController.text.trim().isEmpty) {
                      _newDomainCodeController.text =
                          ReverseDesignBackendImporter.suggestDomainCode(
                            value,
                            existingCodes: domains.map((d) => d.domainCode),
                          );
                    }
                  },
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: TextField(
                  key: const ValueKey('reverse-design-backend-new-domain-code'),
                  controller: _newDomainCodeController,
                  decoration: const InputDecoration(
                    labelText: 'Code (kebab-case)',
                    hintText: 'order-management',
                  ),
                ),
              ),
            ],
          ),
        ],
        if (preview != null)
          Material(
            key: const ValueKey('reverse-design-backend-merge-preview'),
            color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: preview.totalConflicts > 0
                    ? colors.tertiary.withValues(alpha: 0.55)
                    : colors.outlineVariant,
              ),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 8,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Icon(
                        preview.totalConflicts > 0
                            ? Icons.compare_arrows_rounded
                            : Icons.check_circle_outline_rounded,
                        size: 18,
                        color: preview.totalConflicts > 0
                            ? colors.tertiary
                            : colors.primary,
                      ),
                      Text(
                        'Aperçu avant import : '
                        '+${preview.totalToAdd} nouvel(aux) artefact(s) · '
                        '${preview.totalConflicts} conflit(s) homonyme(s)'
                        '${preview.servicesToAdd > 0 ? ' · +${preview.servicesToAdd} service(s)' : ''}'
                        '${preview.specBaselinesMatchable > 0 ? ' · ${preview.specBaselinesMatchable} lien(s) Spec détecté(s)' : ''}',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (preview.conflicts.isNotEmpty)
                    ExpansionTile(
                      tilePadding: EdgeInsets.zero,
                      childrenPadding: const EdgeInsets.only(bottom: 4),
                      title: Text(
                        'Voir les ${preview.conflicts.length} artefact(s) déjà présent(s)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: [
                        for (final conflict in preview.conflicts.take(15))
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Padding(
                              padding: const EdgeInsets.symmetric(vertical: 2),
                              child: Text(
                                '• [${conflict.wizardLabel}] ${conflict.artifactName}'
                                '${conflict.detail.isNotEmpty ? ' (${conflict.detail})' : ''}',
                                style: theme.textTheme.bodySmall,
                              ),
                            ),
                          ),
                        if (preview.conflicts.length > 15)
                          Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '… et ${preview.conflicts.length - 15} autre(s).',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 8,
          children: [
            Text(
              'Stratégie de fusion en cas d’artefacts existants homonymes',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            SegmentedButton<ReverseDesignConflictStrategy>(
              key: const ValueKey('reverse-design-backend-conflict-strategy'),
              segments: const <ButtonSegment<ReverseDesignConflictStrategy>>[
                ButtonSegment<ReverseDesignConflictStrategy>(
                  value: ReverseDesignConflictStrategy.skipExisting,
                  icon: Icon(Icons.shield_outlined, size: 18),
                  label: Text('Ignorer existants'),
                ),
                ButtonSegment<ReverseDesignConflictStrategy>(
                  value: ReverseDesignConflictStrategy.smartMerge,
                  icon: Icon(Icons.merge_rounded, size: 18),
                  label: Text('Fusion intelligente'),
                ),
                ButtonSegment<ReverseDesignConflictStrategy>(
                  value: ReverseDesignConflictStrategy.overwriteExisting,
                  icon: Icon(Icons.sync_alt_rounded, size: 18),
                  label: Text('Remplacer existants'),
                ),
              ],
              selected: <ReverseDesignConflictStrategy>{_conflictStrategy},
              onSelectionChanged: (selection) =>
                  setState(() => _conflictStrategy = selection.first),
            ),
            Text(
              _conflictStrategy.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
        ),
        if (_bundle != null && _bundle!.services.isNotEmpty)
          SwitchListTile(
            key: const ValueKey('reverse-design-backend-import-services-switch'),
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Importer les ${_bundle!.services.length} service(s) détecté(s) dans le catalogue',
            ),
            subtitle: const Text(
              'Crée les applicatifs absents dans le domaine cible et rattache automatiquement les artefacts si un unique service est détecté.',
            ),
            value: _importDetectedServices,
            onChanged: (v) => setState(() => _importDetectedServices = v),
          ),
        if (_bundle != null &&
            _bundle!.outboundCalls.isNotEmpty &&
            _importOutboundMappings)
          SwitchListTile(
            key: const ValueKey(
              'reverse-design-backend-sync-outbound-deps-switch',
            ),
            contentPadding: EdgeInsets.zero,
            title: const Text(
              'Synchroniser les dépendances sortantes vers la Context Map',
            ),
            subtitle: const Text(
              'Recense les systèmes externes appelés et crée les dépendances techniques (ContextDependency) manquantes.',
            ),
            value: _syncOutboundDependencies,
            onChanged: (v) => setState(() => _syncOutboundDependencies = v),
          ),
        if (_activeSpecProject != null && _importModelsContracts)
          SwitchListTile(
            key: const ValueKey(
              'reverse-design-backend-link-spec-baselines-switch',
            ),
            contentPadding: EdgeInsets.zero,
            title: Text(
              'Rattacher automatiquement aux objets Spec (« ${_activeSpecProject!.name} »)',
            ),
            subtitle: const Text(
              'Initialise SpecOriginBaseline sur les modèles correspondants par technicalName pour activer l’analyse de dérive et la fusion 3-voies.',
            ),
            value: _linkSpecOriginBaselines,
            onChanged: (v) => setState(() => _linkSpecOriginBaselines = v),
          ),
        DropdownButtonFormField<String?>(
          key: const ValueKey('reverse-design-backend-open-after'),
          initialValue: _openWizardAfterImport,
          decoration: const InputDecoration(
            labelText: 'Ouvrir automatiquement après import',
          ),
          items: const <DropdownMenuItem<String?>>[
            DropdownMenuItem<String?>(
              value: 'models_contracts',
              child: Text('Modèles & Contrats'),
            ),
            DropdownMenuItem<String?>(
              value: 'value_objects',
              child: Text('Catalogue des Value Objects'),
            ),
            DropdownMenuItem<String?>(
              value: 'outbound_mapping',
              child: Text('Mapping sortant'),
            ),
            DropdownMenuItem<String?>(
              value: 'usecase_orchestration',
              child: Text('Cas d’usage & orchestration'),
            ),
            DropdownMenuItem<String?>(
              value: 'inbound_entry_points',
              child: Text('Points d’entrée entrants'),
            ),
            DropdownMenuItem<String?>(
              value: null,
              child: Text('Rester sur cette page (afficher le bilan)'),
            ),
          ],
          onChanged: (v) => setState(() => _openWizardAfterImport = v),
        ),
        if (_lastImportResult != null) ...[
          Material(
            color: colors.primaryContainer.withValues(alpha: 0.35),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.primary.withValues(alpha: 0.45)),
            ),
            clipBehavior: Clip.antiAlias,
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 10,
                children: [
                Text(
                  'Import terminé dans « ${_lastImportResult!.domainName} » — '
                  '${_lastImportResult!.stats.formatCompactSummary()}',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (_lastImportResult!.keptDifferences.isNotEmpty)
                  SelectableText(
                    [
                      '${_lastImportResult!.keptDifferences.length} valeur(s) '
                          'de l’audit non appliquée(s), car le Design en '
                          'contient déjà une autre :',
                      for (final d
                          in _lastImportResult!.keptDifferences.take(8))
                        '• ${d.artifactName} — ${d.field}',
                      if (_lastImportResult!.keptDifferences.length > 8) '• …',
                    ].join('\n'),
                    key: const ValueKey('rev-be-kept-differences'),
                    style: theme.textTheme.bodySmall,
                  ),
                if (widget.onOpenWizard != null)
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final entry in const <(String, String, IconData)>[
                        (
                          'models_contracts',
                          'Modèles & Contrats',
                          Icons.data_object_rounded,
                        ),
                        (
                          'value_objects',
                          'Value Objects',
                          Icons.diamond_outlined,
                        ),
                        ('outbound_mapping', 'Mapping sortant', Icons.map_outlined),
                        (
                          'usecase_orchestration',
                          'Cas d’usage',
                          Icons.check_circle_outline_rounded,
                        ),
                        (
                          'inbound_entry_points',
                          'Points d’entrée',
                          Icons.hub_outlined,
                        ),
                      ])
                        ActionChip(
                          avatar: Icon(entry.$3, size: 16),
                          label: Text(entry.$2),
                          onPressed: () => widget.onOpenWizard!(
                            entry.$1,
                            _lastImportResult!.domainId,
                          ),
                        ),
                    ],
                  ),
                if (_lastImportResult!.warnings.isNotEmpty)
                  ExpansionTile(
                    key: const ValueKey('reverse-design-backend-import-warnings'),
                    tilePadding: EdgeInsets.zero,
                    title: Text(
                      'Avertissements d’import (${_lastImportResult!.warnings.length})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.tertiary,
                      ),
                    ),
                    children: [
                      for (final w in _lastImportResult!.warnings)
                        Padding(
                          padding: const EdgeInsets.only(bottom: 4),
                          child: Align(
                            alignment: Alignment.centerLeft,
                            child: Text(
                              '• $w',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
            ),
          ),
        ],
      ],
    );
  }

  List<Widget> _buildFooterActions(bool busy) => switch (_currentStep) {
    ReverseDesignBackendStep.prompt => <Widget>[
      OutlinedButton.icon(
        key: const ValueKey('reverse-design-backend-mcp-prompts'),
        onPressed: busy ? null : _openMcpPromptsDialog,
        icon: const Icon(Icons.hub_outlined, size: 18),
        label: const Text('Prompt IA MCP'),
      ),
      FilledButton.icon(
        key: const ValueKey('reverse-design-backend-copy'),
        onPressed: busy ? null : _copyPrompt,
        icon: const Icon(Icons.copy_rounded, size: 18),
        label: const Text('Copier le prompt'),
      ),
      OutlinedButton.icon(
        key: const ValueKey('reverse-design-backend-next-to-import'),
        onPressed: busy
            ? null
            : () => _selectStep(ReverseDesignBackendStep.importPreview),
        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        label: const Text('Suivant : Importer les JSON'),
      ),
    ],
    ReverseDesignBackendStep.importPreview => <Widget>[
      OutlinedButton.icon(
        key: const ValueKey('reverse-design-backend-back-to-prompt'),
        onPressed: busy
            ? null
            : () => _selectStep(ReverseDesignBackendStep.prompt),
        icon: const Icon(Icons.arrow_back_rounded, size: 18),
        label: const Text('Précédent'),
      ),
      FilledButton.icon(
        key: const ValueKey('reverse-design-backend-next-to-target'),
        onPressed: busy || _bundle == null || _selectedWizardsCount == 0
            ? null
            : () => _selectStep(ReverseDesignBackendStep.targetImport),
        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        label: const Text('Suivant : Domaine cible'),
      ),
    ],
    ReverseDesignBackendStep.targetImport => <Widget>[
      OutlinedButton.icon(
        key: const ValueKey('reverse-design-backend-back-to-import'),
        onPressed: busy
            ? null
            : () => _selectStep(ReverseDesignBackendStep.importPreview),
        icon: const Icon(Icons.arrow_back_rounded, size: 18),
        label: const Text('Précédent'),
      ),
      FilledButton.icon(
        key: const ValueKey('reverse-design-backend-execute-import'),
        onPressed:
            busy ||
                widget.controller == null ||
                _bundle == null ||
                _selectedWizardsCount == 0
            ? null
            : _executeImport,
        icon: _importing
            ? const SizedBox(
                width: 16,
                height: 16,
                child: CircularProgressIndicator(strokeWidth: 2),
              )
            : const Icon(Icons.rocket_launch_rounded, size: 18),
        label: Text(
          _importing
              ? 'Pré-remplissage en cours…'
              : 'Importer et pré-remplir les wizards',
        ),
      ),
    ],
  };
}

class _WizardTargetPill extends StatelessWidget {
  const _WizardTargetPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: colors.secondaryContainer.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 15, color: colors.onSecondaryContainer),
          const SizedBox(width: 6),
          Text(
            label,
            style: Theme.of(context).textTheme.labelMedium?.copyWith(
              color: colors.onSecondaryContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _WizardImportCheckboxCard extends StatelessWidget {
  const _WizardImportCheckboxCard({
    required this.checkboxKey,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.previewLabels,
    required this.extraCount,
    required this.enabled,
    required this.value,
    required this.onChanged,
  });

  final Key checkboxKey;
  final IconData icon;
  final String title;
  final String subtitle;
  final List<String> previewLabels;
  final int extraCount;
  final bool enabled;
  final bool value;
  final ValueChanged<bool?> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Opacity(
      opacity: enabled ? 1.0 : 0.55,
      child: Material(
        color: value
            ? colors.primaryContainer.withValues(alpha: 0.22)
            : colors.surface,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: value
                ? colors.primary.withValues(alpha: 0.55)
                : colors.outlineVariant,
          ),
        ),
        clipBehavior: Clip.antiAlias,
        child: CheckboxListTile(
          key: checkboxKey,
          value: value,
          onChanged: enabled ? onChanged : null,
          controlAffinity: ListTileControlAffinity.leading,
          secondary: Icon(icon, color: value ? colors.primary : colors.onSurfaceVariant),
          title: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          subtitle: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              Text(subtitle),
              if (previewLabels.isNotEmpty)
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final label in previewLabels)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          label,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontFamily: 'monospace',
                          ),
                        ),
                      ),
                    if (extraCount > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          '+$extraCount autre(s)',
                          style: theme.textTheme.labelSmall,
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ReverseDesignBackendStepper extends StatelessWidget {
  const _ReverseDesignBackendStepper({
    required this.currentStep,
    required this.onSelectStep,
    required this.itemCountForStep,
    this.disabled = false,
  });

  final ReverseDesignBackendStep currentStep;
  final ValueChanged<ReverseDesignBackendStep> onSelectStep;
  final int Function(ReverseDesignBackendStep step) itemCountForStep;
  final bool disabled;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    const steps = ReverseDesignBackendStep.values;
    final isDark = theme.brightness == Brightness.dark;
    final populatedBorderColor = isDark
        ? Colors.green.shade400
        : Colors.green.shade600;

    return Container(
      key: const ValueKey('reverse-design-backend-stepper'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          for (var i = 0; i < steps.length; i++) ...[
            if (i > 0)
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ),
            Expanded(
              child: Builder(
                builder: (context) {
                  final step = steps[i];
                  final itemCount = itemCountForStep(step);
                  final isActive = currentStep == step;
                  final isPopulated = itemCount > 0;

                  final Color bgColor;
                  final Color borderColor;
                  final Color fgColor;
                  if (isActive) {
                    bgColor = colors.primaryContainer;
                    borderColor = isPopulated
                        ? populatedBorderColor
                        : colors.primary;
                    fgColor = colors.onPrimaryContainer;
                  } else if (isPopulated) {
                    bgColor = colors.secondaryContainer.withValues(alpha: 0.6);
                    borderColor = populatedBorderColor;
                    fgColor = colors.onSecondaryContainer;
                  } else {
                    bgColor = colors.surface;
                    borderColor = colors.outlineVariant;
                    fgColor = colors.onSurfaceVariant;
                  }

                  return WizardStepBadge(
                    badgeKey: ValueKey(
                      'reverse-design-backend-step-badge-${step.name}',
                    ),
                    count: itemCount,
                    isActive: isActive,
                    child: InkWell(
                      key: ValueKey(
                        'reverse-design-backend-step-tile-${step.name}',
                      ),
                      onTap: disabled ? null : () => onSelectStep(step),
                      borderRadius: BorderRadius.circular(10),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: bgColor,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(
                            color: borderColor,
                            width: isPopulated
                                ? (isActive ? 2.0 : 1.5)
                                : (isActive ? 1.5 : 1.0),
                          ),
                        ),
                        child: Row(
                          children: [
                            CircleAvatar(
                              radius: 12,
                              backgroundColor: isActive
                                  ? colors.primary
                                  : (isPopulated
                                        ? colors.secondary
                                        : colors.surfaceContainerHighest),
                              child: isPopulated
                                  ? Icon(
                                      Icons.check_rounded,
                                      size: 14,
                                      color: isActive
                                          ? colors.onPrimary
                                          : colors.onSecondary,
                                    )
                                  : Text(
                                      '${step.stepNumber}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: isActive
                                                ? colors.onPrimary
                                                : colors.onSurfaceVariant,
                                          ),
                                    ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Text(
                                    step.shortLabel,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: isActive
                                              ? FontWeight.w700
                                              : FontWeight.w600,
                                          color: fgColor,
                                        ),
                                  ),
                                  Text(
                                    step.subtitle,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 11,
                                      color: fgColor.withValues(alpha: 0.78),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          ],
        ],
      ),
    );
  }
}

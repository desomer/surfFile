/// Wizard guidé en 3 étapes (Stepper) de reverse engineering :
/// 1. Préparation et copie du prompt d'audit IA multi-fichiers,
/// 2. Chargement des JSON (`index.json`, `bounded-contexts/*.json`, `bdd/*.json`)
///    et sélection des Bounded Contexts,
/// 3. Structuration Projet / Initiatives / Features assistée par IA et import
///    dans les wizards d'initialisation du projet ([ReverseEngineeringView],
///    [showReverseEngineeringDialog]).
library;

import 'dart:convert';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show ApplicationSelectorDialog, DirectoryPickerCallback, VibeChatAttachment;

import '../../ai/reverse_engineering_prompt.dart';
import '../../models/company_glossary.dart';
import '../../models/domain_catalog.dart';
import '../../models/reverse_spec_bundle.dart';
import '../../models/spec_forge_project.dart';
import '../../services/reverse_import_history_store.dart';
import '../../services/reverse_spec_bundle_loader.dart';
import '../../services/reverse_spec_design_importer.dart';
import '../../services/reverse_spec_project_importer.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/spec_mcp_server.dart';
import '../spec_forge_prism_scope.dart';
import '../wizard_dialog_widgets.dart';
import 'reverse_engineering_import_steps.dart';
import 'reverse_mcp_prompt_dialog.dart';
import 'reverse_mcp_workspace_panel.dart';
import 'reverse_spec_import_report_panel.dart';

/// Contexte existant (référentiel SI, projet Spec actif et glossaire fusionné)
/// injecté dans le prompt Reverse Spec afin d'éviter doublons et renommages
/// lors d'un audit incrémental ou multi-dépôts.
typedef ReverseEngineeringPromptContext = ({
  List<String> existingDomains,
  List<String> existingCapabilities,
  List<String> existingBoundedContexts,
  List<String> existingSystems,
  List<String> existingInitiatives,
  List<String> existingFeatures,
  List<String> existingBusinessRules,
  List<String> companyGlossaryTerms,
});

/// Collecte les listes complètes (sans troncature) du référentiel SI, du projet
/// Spec actif (initiatives, features, règles RG avec code) et du glossaire
/// fusionné (glossaire d'entreprise + lexique du projet actif) à transmettre à
/// [buildReverseEngineeringPrompt].
ReverseEngineeringPromptContext collectReverseEngineeringPromptContext({
  required DomainCatalog catalog,
  required CompanyGlossary companyGlossary,
  SpecForgeProject? specProject,
}) {
  final existingDomains = <String>[
    for (final d in catalog.domains) '${d.domainCode} (${d.name})',
  ];
  final existingCapabilities = <String>[
    for (final cap in catalog.enterpriseCapabilities)
      '${cap.code} (${cap.name}, ${cap.strategicType.name})',
  ];
  final existingBoundedContexts = <String>[
    for (final bc in catalog.boundedContexts) '${bc.code} (${bc.name})',
  ];
  final existingSystems = <String>[
    for (final svc in catalog.microservices)
      '${svc.serviceCode} | ${svc.name} | ${svc.kind.name}'
          '${svc.vendor.trim().isNotEmpty ? ' | vendor:${svc.vendor.trim()}' : ''}',
  ];

  final existingInitiatives = <String>[];
  final existingFeatures = <String>[];
  final existingBusinessRules = <String>[];

  if (specProject != null) {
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
    for (final init in specProject.initiatives) {
      final initCode = init.code.trim();
      final initLabel = initCode.isNotEmpty
          ? '$initCode : ${init.name.trim()}'
          : init.name.trim();
      if (initLabel.isNotEmpty) {
        existingInitiatives.add(initLabel);
      }
      for (final feat in init.features) {
        final featCode = feat.code.trim();
        final featTag = featCode.isNotEmpty ? featCode : feat.name.trim();
        final featLabel = featCode.isNotEmpty
            ? '$featCode : ${feat.name.trim()}'
            : feat.name.trim();
        if (featLabel.isNotEmpty) {
          existingFeatures.add(
            initCode.isNotEmpty ? '$featLabel ($initCode)' : featLabel,
          );
        }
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
            existingBusinessRules.add(
              '[$featTag] ${rule.code} : ${rule.title}',
            );
          } else {
            existingBusinessRules.add('${rule.code} : ${rule.title}');
          }
        }
      }
    }
  }

  final seenGlossaryTerms = <String>{};
  final companyGlossaryTerms = <String>[];
  for (final term in companyGlossary.terms) {
    final key = term.term.trim().toLowerCase();
    if (key.isEmpty || !seenGlossaryTerms.add(key)) continue;
    companyGlossaryTerms.add(
      term.definition.trim().isNotEmpty
          ? '${term.term.trim()} — ${term.definition.trim()}'
          : term.term.trim(),
    );
  }
  if (specProject != null) {
    for (final term in specProject.lexicon.terms) {
      final key = term.term.trim().toLowerCase();
      if (key.isEmpty || !seenGlossaryTerms.add(key)) continue;
      final codeSuffix = term.codeTerm.trim().isNotEmpty
          ? ' (${term.codeTerm.trim()})'
          : '';
      companyGlossaryTerms.add(
        term.definition.trim().isNotEmpty
            ? '${term.term.trim()}$codeSuffix — ${term.definition.trim()}'
            : '${term.term.trim()}$codeSuffix',
      );
    }
  }

  return (
    existingDomains: List<String>.unmodifiable(existingDomains),
    existingCapabilities: List<String>.unmodifiable(existingCapabilities),
    existingBoundedContexts: List<String>.unmodifiable(existingBoundedContexts),
    existingSystems: List<String>.unmodifiable(existingSystems),
    existingInitiatives: List<String>.unmodifiable(existingInitiatives),
    existingFeatures: List<String>.unmodifiable(existingFeatures),
    existingBusinessRules: List<String>.unmodifiable(existingBusinessRules),
    companyGlossaryTerms: List<String>.unmodifiable(companyGlossaryTerms),
  );
}

const String _reverseEngineeringTitle =
    'Reverse engineering · Préparer un audit';
const String _reverseEngineeringMcpTitle = 'Reverse spec · Pilotage MCP';

/// Signature de callback invoquée lorsqu'un projet a été créé ou enrichi par
/// l'étape d'import du wizard Reverse Engineering.
typedef ReverseEngineeringImportCallback = void Function(
  ReverseSpecImportResult result, {
  required bool openInitiatives,
});

/// Paramètres de pré-remplissage transmis par la passerelle Reverse Spec →
/// Reverse Design Backend.
typedef ReverseDesignBackendBridgeCallback = void Function({
  String? domainId,
  String? includedPaths,
  String? reverseSpecDirectory,
});

/// Ouvre le wizard Reverse Engineering dans un dialogue modal.
Future<void> showReverseEngineeringDialog(
  BuildContext context, {
  SpecForgeController? controller,
  SpecMcpServerController? mcpController,
  VoidCallback? onOpenMcpSettings,
  DirectoryPickerCallback? pickDirectory,
  Future<List<VibeChatAttachment>> Function()? pickAttachments,
  ReverseEngineeringImportCallback? onProjectImported,
  ReverseDesignBackendBridgeCallback? onLaunchReverseDesignBackend,
  ReverseSpecBundle? initialBundle,
  ReverseWorkflowMode? initialMode,
}) => showDialog<void>(
  context: context,
  builder: (_) => _ReverseEngineeringDialog(
    controller: controller,
    mcpController: mcpController,
    onOpenMcpSettings: onOpenMcpSettings,
    pickDirectory: pickDirectory,
    pickAttachments: pickAttachments,
    onProjectImported: onProjectImported,
    onLaunchReverseDesignBackend: onLaunchReverseDesignBackend,
    initialBundle: initialBundle,
    initialMode: initialMode,
  ),
);

/// Page dédiée de l'atelier Reverse Spec : pilotage IA MCP par défaut (audit,
/// validation, import, rejeu, enrichissement et modération) avec bascule
/// secondaire vers le mode manuel en 3 étapes (Prompt autonome → Import JSON →
/// Projet & Initiatives).
class ReverseEngineeringView extends StatelessWidget {
  /// Crée la page de l'atelier Reverse Spec.
  const ReverseEngineeringView({
    this.controller,
    this.mcpController,
    this.onOpenMcpSettings,
    this.pickDirectory,
    this.pickAttachments,
    this.onProjectImported,
    this.onLaunchReverseDesignBackend,
    this.initialBundle,
    this.initialMode,
    super.key,
  });

  /// Contrôleur principal (requis pour l'assistance IA et la persistance projet).
  final SpecForgeController? controller;

  /// Contrôleur du serveur MCP local pour afficher l'état et les actions live.
  final SpecMcpServerController? mcpController;

  /// Callback ouvrant l'onglet MCP du shell.
  final VoidCallback? onOpenMcpSettings;

  /// Sélecteur natif de dossier (injectable en test).
  final DirectoryPickerCallback? pickDirectory;

  /// Sélecteur multi-fichiers JSON (injectable en test).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Callback appelée après création/enrichissement réussi du projet.
  final ReverseEngineeringImportCallback? onProjectImported;

  /// Passerelle optionnelle pour enchaîner directement sur Reverse Design Backend.
  final ReverseDesignBackendBridgeCallback? onLaunchReverseDesignBackend;

  /// Bundle pré-chargé optionnel (utile en test ou lors d'un ré-import).
  final ReverseSpecBundle? initialBundle;

  /// Mode d'ouverture explicite (`mcp` par défaut, ou `manual` si un bundle
  /// pré-chargé est fourni).
  final ReverseWorkflowMode? initialMode;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _ReverseEngineeringWizardHost(
      controller: controller,
      mcpController: mcpController,
      onOpenMcpSettings: onOpenMcpSettings,
      pickDirectory: pickDirectory,
      pickAttachments: pickAttachments,
      onProjectImported: onProjectImported,
      onLaunchReverseDesignBackend: onLaunchReverseDesignBackend,
      initialBundle: initialBundle,
      initialMode: initialMode,
      builder:
          (
            context,
            workflowMode,
            modeBar,
            steps,
            stepContent,
            feedback,
            footerActions,
          ) => Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              modeBar,
              if (steps != null)
                ReverseEngineeringWizardStepper(
                  currentStep: steps.current,
                  onSelectStep: steps.onSelect,
                  itemCountForStep: steps.itemCount,
                  disabled: steps.isBusy,
                ),
              Expanded(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 32,
                      vertical: 24,
                    ),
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
                                  workflowMode == ReverseWorkflowMode.mcp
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
                                      workflowMode == ReverseWorkflowMode.mcp
                                          ? _reverseEngineeringMcpTitle
                                          : _reverseEngineeringTitle,
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    Text(
                                      workflowMode == ReverseWorkflowMode.mcp
                                          ? 'Pilotez l’audit métier, la validation, l’import, le rejeu et la modération directement via le serveur MCP'
                                          : 'Flux manuel : copier le prompt autonome, charger les JSON d’audit puis initialiser le projet',
                                      style: theme.textTheme.bodyMedium
                                          ?.copyWith(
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
                                  if (feedback.text != null ||
                                      footerActions.isNotEmpty) ...[
                                    const SizedBox(height: 20),
                                    Wrap(
                                      alignment: WrapAlignment.end,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      spacing: 12,
                                      runSpacing: 8,
                                      children: [
                                        if (feedback.text case final text?)
                                          Text(
                                            text,
                                            key: const ValueKey(
                                              'reverse-engineering-feedback',
                                            ),
                                            style: TextStyle(
                                              color: feedback.isError
                                                  ? colors.error
                                                  : null,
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
          ),
    );
  }
}

class _ReverseEngineeringDialog extends StatelessWidget {
  const _ReverseEngineeringDialog({
    this.controller,
    this.mcpController,
    this.onOpenMcpSettings,
    this.pickDirectory,
    this.pickAttachments,
    this.onProjectImported,
    this.onLaunchReverseDesignBackend,
    this.initialBundle,
    this.initialMode,
  });

  final SpecForgeController? controller;
  final SpecMcpServerController? mcpController;
  final VoidCallback? onOpenMcpSettings;
  final DirectoryPickerCallback? pickDirectory;
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final ReverseEngineeringImportCallback? onProjectImported;
  final ReverseDesignBackendBridgeCallback? onLaunchReverseDesignBackend;
  final ReverseSpecBundle? initialBundle;
  final ReverseWorkflowMode? initialMode;

  @override
  Widget build(BuildContext context) => _ReverseEngineeringWizardHost(
    controller: controller,
    mcpController: mcpController,
    onOpenMcpSettings: onOpenMcpSettings,
    pickDirectory: pickDirectory,
    pickAttachments: pickAttachments,
    onProjectImported: (result, {required openInitiatives}) {
      Navigator.of(context).pop();
      onProjectImported?.call(result, openInitiatives: openInitiatives);
    },
    onLaunchReverseDesignBackend: onLaunchReverseDesignBackend == null
        ? null
        : ({domainId, includedPaths, reverseSpecDirectory}) {
            Navigator.of(context).pop();
            onLaunchReverseDesignBackend?.call(
              domainId: domainId,
              includedPaths: includedPaths,
              reverseSpecDirectory: reverseSpecDirectory,
            );
          },
    initialBundle: initialBundle,
    initialMode: initialMode,
    builder:
        (
          context,
          workflowMode,
          modeBar,
          steps,
          stepContent,
          feedback,
          footerActions,
        ) {
          final isMcp = workflowMode == ReverseWorkflowMode.mcp;
          final message =
              feedback.text ??
              (isMcp
                  ? 'L’IA lit votre dépôt sans le modifier.'
                  : 'Étape ${steps!.current.stepNumber} sur '
                        '${ReverseEngineeringWizardStep.values.length}');
          return WizardDialog(
            key: const ValueKey('reverse-engineering-dialog'),
            icon: isMcp ? Icons.hub_rounded : Icons.manage_search_rounded,
            title: switch (steps?.current) {
              null ||
              ReverseEngineeringWizardStep.prompt => 'Que faut-il auditer ?',
              ReverseEngineeringWizardStep.importSelection =>
                'Que reprenez-vous ?',
              ReverseEngineeringWizardStep.projectMapping =>
                'Prêt à importer ?',
            },
            subtitle: isMcp
                ? _reverseEngineeringMcpTitle
                : _reverseEngineeringTitle,
            onClose: steps?.isBusy ?? false
                ? null
                : () => Navigator.of(context).pop(),
            steps: [
              if (steps != null)
                for (final step in ReverseEngineeringWizardStep.values)
                  WizardStepTab(
                    key: ValueKey('reverse-engineering-step-tile-${step.name}'),
                    number: step.stepNumber,
                    label: switch (step) {
                      ReverseEngineeringWizardStep.prompt => 'Audit',
                      ReverseEngineeringWizardStep.importSelection =>
                        'Contextes',
                      ReverseEngineeringWizardStep.projectMapping => 'Projet',
                    },
                    isCurrent: step == steps.current,
                    isDone: step.stepNumber < steps.current.stepNumber,
                    onTap: steps.isBusy ? null : () => steps.onSelect(step),
                  ),
            ],
            bodyBuilder: (context, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                modeBar,
                Expanded(
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(24),
                    child: stepContent,
                  ),
                ),
              ],
            ),
            footer: WizardFooter(
              messageKey: const ValueKey('reverse-engineering-feedback'),
              errorKey: const ValueKey('reverse-engineering-feedback'),
              message: message,
              error: feedback.isError ? feedback.text : null,
              actions: footerActions,
            ),
          );
        },
  );
}

/// Étapes du mode manuel, affichées dans la page ou dans le bandeau.
typedef _ManualSteps = ({
  ReverseEngineeringWizardStep current,
  bool isBusy,
  ValueChanged<ReverseEngineeringWizardStep> onSelect,
  int Function(ReverseEngineeringWizardStep step) itemCount,
});

class _ReverseEngineeringWizardHost extends StatefulWidget {
  const _ReverseEngineeringWizardHost({
    required this.builder,
    this.controller,
    this.mcpController,
    this.onOpenMcpSettings,
    this.pickDirectory,
    this.pickAttachments,
    this.onProjectImported,
    this.onLaunchReverseDesignBackend,
    this.initialBundle,
    this.initialMode,
  });

  final SpecForgeController? controller;
  final SpecMcpServerController? mcpController;
  final VoidCallback? onOpenMcpSettings;
  final DirectoryPickerCallback? pickDirectory;
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;
  final ReverseEngineeringImportCallback? onProjectImported;
  final ReverseDesignBackendBridgeCallback? onLaunchReverseDesignBackend;
  final ReverseSpecBundle? initialBundle;
  final ReverseWorkflowMode? initialMode;

  final Widget Function(
    BuildContext context,
    ReverseWorkflowMode workflowMode,
    Widget modeBar,
    _ManualSteps? steps,
    Widget stepContent,
    ({String? text, bool isError}) feedback,
    List<Widget> footerActions,
  )
  builder;

  @override
  State<_ReverseEngineeringWizardHost> createState() =>
      _ReverseEngineeringWizardHostState();
}

class _ReverseEngineeringWizardHostState
    extends State<_ReverseEngineeringWizardHost> {
  // Mode principal (MCP recommandé par défaut, sauf bundle pré-chargé)
  late ReverseWorkflowMode _workflowMode;

  // Étape 1 : Prompt IA & périmètre partagé
  final _formKey = GlobalKey<FormState>();
  final _mcpScopeFormKey = GlobalKey<FormState>();
  final _outputDirectory = TextEditingController(
    text: defaultReverseEngineeringOutputDirectory,
  );
  final _includedPaths = TextEditingController();
  final _excludedPaths = TextEditingController(
    text: '.git\nnode_modules\nvendor\nbuild\ndist\n.dart_tool\nreverse-design-backend',
  );
  final _instructions = TextEditingController();
  bool _includeExistingCatalogContext = true;
  bool _copying = false;
  bool _promptCopied = false;
  String? _feedback;
  bool _feedbackIsError = false;

  // Navigation Stepper (mode manuel)
  ReverseEngineeringWizardStep _currentStep =
      ReverseEngineeringWizardStep.prompt;

  // Étape 2 : Import & sélection Bounded Contexts
  final _importPathController = TextEditingController();
  bool _loadingBundle = false;
  String? _loadError;
  ReverseSpecBundle? _bundle;
  Set<String> _selectedBcIds = <String>{};

  // Étape 3 : Plan Projet / Initiatives / Features + IA + Import
  ReverseSpecImportPlan? _plan;
  int _planVersion = 0;
  ReverseSpecImportOptions _options = const ReverseSpecImportOptions();
  final _aiGuidanceController = TextEditingController();
  bool _runningAi = false;
  String _aiLiveMessage = '';
  String? _aiError;
  bool _importing = false;
  String _importPhaseLabel = '';
  bool _openInitiativesAfterImport = true;
  int _blockingErrorsCount = 0;

  @override
  void initState() {
    super.initState();
    _workflowMode =
        widget.initialMode ??
        (widget.initialBundle != null
            ? ReverseWorkflowMode.manual
            : ReverseWorkflowMode.mcp);
    final preloaded = widget.initialBundle;
    if (preloaded != null) {
      _bundle = preloaded;
      _importPathController.text = preloaded.sourceLocation;
      _selectedBcIds = preloaded.boundedContexts.map((b) => b.id).toSet();
      _rebuildDefaultPlan(incrementVersion: true);
    }
  }

  @override
  void dispose() {
    _outputDirectory.dispose();
    _includedPaths.dispose();
    _excludedPaths.dispose();
    _instructions.dispose();
    _importPathController.dispose();
    _aiGuidanceController.dispose();
    super.dispose();
  }

  String get _normalizedOutputDirectory =>
      normalizeReverseEngineeringOutputDirectory(_outputDirectory.text);

  String? _validateOutputDirectory(String? value) {
    final trimmed = (value ?? '').trim();
    if (trimmed.isEmpty) return null;
    final normalized = trimmed.replaceAll(r'\', '/');
    if (normalized.startsWith('/') ||
        RegExp(r'^[a-zA-Z]:').hasMatch(normalized)) {
      return 'Utilisez un chemin relatif au dépôt (ex. reverse-spec).';
    }
    final segments = normalized.split('/');
    if (segments.any((segment) => segment == '..')) {
      return 'Le dossier de sortie ne doit pas remonter hors du dépôt (..).';
    }
    return null;
  }

  bool get _hasExistingSiOrGlossaryContext {
    final c = widget.controller;
    if (c == null) return false;
    final catalog = c.domainCatalog;
    final project = c.project;
    return catalog.domains.isNotEmpty ||
        catalog.enterpriseCapabilities.isNotEmpty ||
        catalog.boundedContexts.isNotEmpty ||
        catalog.microservices.isNotEmpty ||
        c.companyGlossary.terms.isNotEmpty ||
        (project != null &&
            (project.initiatives.isNotEmpty ||
                project.lexicon.terms.isNotEmpty ||
                project.allFeatures.any((f) => f.businessRules.isNotEmpty)));
  }

  String get _prompt {
    final c = widget.controller;
    final inject = _includeExistingCatalogContext && c != null;
    final ctx = inject
        ? collectReverseEngineeringPromptContext(
            catalog: c.domainCatalog,
            companyGlossary: c.companyGlossary,
            specProject: c.project,
          )
        : null;
    return buildReverseEngineeringPrompt(
      outputDirectory: _outputDirectory.text,
      includedPaths: _includedPaths.text,
      excludedPaths: _excludedPaths.text,
      instructions: _instructions.text,
      existingDomains: ctx?.existingDomains ?? const <String>[],
      existingCapabilities: ctx?.existingCapabilities ?? const <String>[],
      existingBoundedContexts: ctx?.existingBoundedContexts ?? const <String>[],
      existingSystems: ctx?.existingSystems ?? const <String>[],
      existingInitiatives: ctx?.existingInitiatives ?? const <String>[],
      existingFeatures: ctx?.existingFeatures ?? const <String>[],
      existingBusinessRules: ctx?.existingBusinessRules ?? const <String>[],
      companyGlossaryTerms: ctx?.companyGlossaryTerms ?? const <String>[],
    );
  }

  String _deriveSuggestedIncludedPathsForDesign() {
    final bundle = _bundle;
    if (bundle == null) return '';
    final prefixes = <String>{};
    for (final bcId in _selectedBcIds) {
      final ctxFile = bundle.contextFilesByBcId[bcId];
      if (ctxFile != null) {
        for (final ev in ctxFile.evidence) {
          final p = ev.path.trim().replaceAll(r'\', '/');
          if (p.isEmpty) continue;
          final parts = p.split('/').where((s) => s.isNotEmpty).toList();
          if (parts.length >= 2) {
            prefixes.add('${parts[0]}/${parts[1]}');
          } else if (parts.isNotEmpty) {
            prefixes.add(parts.first);
          }
          if (prefixes.length >= 8) break;
        }
      }
      if (prefixes.length >= 8) break;
    }
    return prefixes.join('\n');
  }

  String? _resolvePrimaryImportedDomainId() {
    final catalog = widget.controller?.domainCatalog;
    if (catalog == null || catalog.domains.isEmpty) return null;
    final bundle = _bundle;
    if (bundle != null) {
      for (final bc in bundle.boundedContexts) {
        if (!_selectedBcIds.contains(bc.id)) continue;
        final matchedBc = catalog.boundedContexts
            .where(
              (existing) =>
                  existing.id == bc.id ||
                  existing.code.toLowerCase() == bc.slug.toLowerCase() ||
                  existing.name.trim().toLowerCase() ==
                      bc.name.trim().toLowerCase(),
            )
            .firstOrNull;
        if (matchedBc != null) return matchedBc.domainId;
      }
    }
    // Ne jamais désigner un domaine sans rapport avec l'audit importé.
    return null;
  }

  int _itemCountForStep(ReverseEngineeringWizardStep step) => switch (step) {
    ReverseEngineeringWizardStep.prompt => _promptCopied ? 1 : 0,
    ReverseEngineeringWizardStep.importSelection => _selectedBcIds.length,
    ReverseEngineeringWizardStep.projectMapping =>
      _plan?.totalFeaturesCount ?? 0,
  };

  void _rebuildDefaultPlan({bool incrementVersion = true}) {
    final b = _bundle;
    if (b == null || _selectedBcIds.isEmpty) {
      _plan = null;
      return;
    }
    _plan = ReverseSpecProjectImporter.buildDefaultPlan(
      b,
      selectedBoundedContextIds: _selectedBcIds,
    );
    _aiLiveMessage = '';
    _aiError = null;
    if (incrementVersion) _planVersion++;
  }

  void _selectStep(ReverseEngineeringWizardStep target) {
    if (target == ReverseEngineeringWizardStep.projectMapping) {
      if (_bundle == null || _selectedBcIds.isEmpty) {
        setState(() {
          _feedbackIsError = true;
          _feedback = 'Chargez un audit et sélectionnez au moins un Bounded Context avant l’étape 3.';
        });
        return;
      }
      if (_plan == null ||
          !_setEquals(_plan!.selectedBoundedContextIds, _selectedBcIds)) {
        _rebuildDefaultPlan(incrementVersion: true);
      }
    }
    setState(() {
      _currentStep = target;
      _feedback = null;
      _feedbackIsError = false;
    });
  }

  Future<void> _openMcpPromptsDialog() => showReverseMcpPromptsDialog(
    context,
    fullAuditPrompt: _prompt,
    mode: ReverseMcpPromptMode.reverseSpec,
    outputDirectory: _normalizedOutputDirectory,
    includedPaths: _includedPaths.text,
    excludedPaths: _excludedPaths.text,
    instructions: _instructions.text,
    reverseImportHistory: widget.controller?.reverseImportHistory,
  );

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
        _feedback = 'Prompt copié dans le presse-papiers.';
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
      final loaded = await ReverseSpecBundleLoader.loadFromPath(
        _importPathController.text,
      );
      if (!mounted) return;
      setState(() {
        _bundle = loaded;
        _selectedBcIds = loaded.boundedContexts.map((b) => b.id).toSet();
        _rebuildDefaultPlan(incrementVersion: true);
        _feedbackIsError = false;
        _feedback =
            '${loaded.boundedContexts.length} Bounded Context(s) chargé(s).';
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
        final relKey = _inferRelativePathForPickedJson(file.name, text);
        filesByRelPath[relKey] = text;
      }
      final loaded = ReverseSpecBundleLoader.loadFromInMemoryFiles(
        filesByRelPath,
        sourceLocation:
            '${filesByRelPath.length} fichier(s) JSON sélectionné(s)',
      );
      if (!mounted) return;
      setState(() {
        _bundle = loaded;
        _selectedBcIds = loaded.boundedContexts.map((b) => b.id).toSet();
        _rebuildDefaultPlan(incrementVersion: true);
        _feedbackIsError = false;
        _feedback =
            '${loaded.boundedContexts.length} Bounded Context(s) chargé(s) depuis les fichiers JSON.';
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

  Future<void> _runAiStructuring() async {
    final controller = widget.controller;
    final bundle = _bundle;
    final currentPlan = _plan;
    if (controller == null || bundle == null || currentPlan == null) return;
    setState(() {
      _runningAi = true;
      _aiLiveMessage = '';
      _aiError = null;
      _feedback = null;
    });
    try {
      final result = await controller.refineReverseSpecImportWithAi(
        bundle: bundle,
        currentPlan: currentPlan,
        userInstruction: _aiGuidanceController.text,
        onStreamMessage: (msg) {
          if (mounted) setState(() => _aiLiveMessage = msg);
        },
      );
      if (!mounted) return;
      setState(() {
        _plan = result.plan;
        _planVersion++;
        _aiLiveMessage = result.message;
        _feedbackIsError = false;
        _feedback =
            'Proposition IA appliquée (${result.plan.initiatives.length} initiative(s), '
            '${result.plan.totalFeaturesCount} feature(s)).';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _aiError = 'Structuration IA impossible : $error';
      });
    } finally {
      if (mounted) setState(() => _runningAi = false);
    }
  }

  static Future<ReverseSpecImportResult> _buildProjectInIsolate({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecImportOptions options,
    required SpecForgeProject? existingProject,
  }) => Isolate.run(
    () => ReverseSpecProjectImporter.buildProject(
      bundle: bundle,
      plan: plan,
      options: options,
      existingProject: existingProject,
    ),
  );

  Future<void> _executeImport() async {
    final controller = widget.controller;
    final bundle = _bundle;
    final currentPlan = _plan;
    if (controller == null || bundle == null || currentPlan == null) return;

    final stopwatch = Stopwatch()..start();
    void updateImportPhase(String label) {
      debugPrint(
        '[ReverseSpecImport] $label (+${stopwatch.elapsedMilliseconds} ms)',
      );
      if (mounted) {
        setState(() {
          _importPhaseLabel = label;
          _feedbackIsError = false;
          _feedback = label;
        });
      }
    }

    setState(() {
      _importing = true;
      _importPhaseLabel = 'Construction du projet…';
      _feedback =
          'Construction du projet (${currentPlan.totalFeaturesCount} feature(s))…';
      _feedbackIsError = false;
    });
    debugPrint(
      '[ReverseSpecImport] Démarrage import : ${currentPlan.initiatives.length} initiative(s), '
      '${currentPlan.totalFeaturesCount} feature(s), '
      '${currentPlan.selectedBoundedContextIds.length} BC(s).',
    );
    try {
      final options = _options;
      final existingProject = options.createNewProject
          ? null
          : controller.project;
      final result = currentPlan.totalFeaturesCount >= 3
          ? await _buildProjectInIsolate(
              bundle: bundle,
              plan: currentPlan,
              options: options,
              existingProject: existingProject,
            )
          : ReverseSpecProjectImporter.buildProject(
              bundle: bundle,
              plan: currentPlan,
              options: options,
              existingProject: existingProject,
            );
      final buildMs = stopwatch.elapsedMilliseconds;
      debugPrint(
        '[ReverseSpecImport] Projet construit en $buildMs ms : '
        '${result.stats.initiativesCount} initiative(s), '
        '${result.stats.featuresCount} feature(s), '
        '${result.stats.businessObjectsCount} objet(s), '
        '${result.stats.businessRulesCount} RG, '
        '${result.stats.requirementsCount} exigence(s), '
        '${result.stats.gherkinScenariosCount} scénario(s) BDD.',
      );

      updateImportPhase('Sauvegarde du projet sur disque…');
      final persisted = await controller.importReverseSpecProject(
        result.project,
      );
      debugPrint(
        '[ReverseSpecImport] Projet « ${persisted.name} » sauvegardé '
        'en ${stopwatch.elapsedMilliseconds - buildMs} ms.',
      );

      var designAddedSummary = '';
      if (options.importDesignCatalog) {
        updateImportPhase('Mise à jour de l’urbanisme Design…');
        final designStart = stopwatch.elapsedMilliseconds;
        final designResult = ReverseSpecDesignImporter.mergeIntoCatalog(
          existing: controller.domainCatalog,
          bundle: bundle,
          selectedBoundedContextIds: currentPlan.selectedBoundedContextIds,
          importInboundEndpoints: options.importInboundEndpoints,
        );
        if (designResult.hasChanges) {
          await controller.importReverseSpecDesignCatalog(designResult.catalog);
          designAddedSummary =
              ' · Urbanisme Design : +${designResult.stats.capabilitiesAdded} Business Capability(s), '
              '+${designResult.stats.boundedContextsAdded} BC, '
              '+${designResult.stats.systemsAdded} applicatif(s)'
              '${designResult.stats.applicationFunctionsAdded > 0 ? ', +${designResult.stats.applicationFunctionsAdded} fonction(s) applicative(s)' : ''}'
              ', +${designResult.stats.c4ContainersAdded} conteneur(s) C4'
              '${designResult.stats.exposedApisAdded > 0 ? ', +${designResult.stats.exposedApisAdded} API' : ''}'
              '${designResult.stats.inboundEndpointsAdded > 0 ? ', +${designResult.stats.inboundEndpointsAdded} route(s) entrante(s)' : ''}';
        }
        debugPrint(
          '[ReverseSpecImport] Urbanisme Design traité (+${designResult.stats.totalAdded} actif(s)) '
          'en ${stopwatch.elapsedMilliseconds - designStart} ms.',
        );
      }

      debugPrint(
        '[ReverseSpecImport] Import terminé avec succès en ${stopwatch.elapsedMilliseconds} ms.',
      );
      final savedEntry = SavedReverseImportEntry.tryBuildFromDisk(
        kind: ReverseImportKind.reverseSpec,
        sourceLocation: bundle.sourceLocation,
        label: persisted.name,
        projectId: persisted.id,
        projectName: persisted.name,
        domainId: _resolvePrimaryImportedDomainId(),
        lastOptions: <String, Object?>{
          'selectedBoundedContextIds':
              currentPlan.selectedBoundedContextIds.toList()..sort(),
          ...options.toReplayOptions(),
        },
      );
      if (savedEntry != null) {
        await controller.recordReverseImportPath(savedEntry);
      }
      if (!mounted) return;
      final finalResult = ReverseSpecImportResult(
        project: persisted,
        stats: result.stats,
      );
      setState(() {
        _feedbackIsError = false;
        _feedback =
            'Projet « ${persisted.name} » initialisé : '
            '${result.stats.initiativesCount} initiative(s), '
            '${result.stats.featuresCount} feature(s), '
            '${result.stats.businessObjectsCount} objet(s), '
            '${result.stats.businessRulesCount} RG, '
            '${result.stats.openQuestionsCount} question(s), '
            '${result.stats.gherkinScenariosCount} scénario(s) BDD'
            '${result.stats.foldedObjects.isEmpty ? '' : ', ${result.stats.foldedObjects.length} objet(s) intégré(s) à leur parent'}'
            '$designAddedSummary.';
      });
      widget.onProjectImported?.call(
        finalResult,
        openInitiatives: _openInitiativesAfterImport,
      );
    } on Object catch (error, stackTrace) {
      debugPrint(
        '[ReverseSpecImport] ERREUR après ${stopwatch.elapsedMilliseconds} ms : $error\n$stackTrace',
      );
      if (!mounted) return;
      setState(() {
        _feedbackIsError = true;
        _feedback = 'Import impossible : $error';
      });
    } finally {
      if (mounted) {
        setState(() {
          _importing = false;
          _importPhaseLabel = '';
        });
      }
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
    return <String>[
      'Dossier : $_normalizedOutputDirectory',
      includedCount == 0
          ? 'Périmètre : tout le dépôt'
          : 'Inclus : $includedCount chemin(s)',
      'Exclus : $excludedCount',
      if (_instructions.text.trim().isNotEmpty) 'Consignes personnalisées',
    ];
  }

  void _setWorkflowMode(
    ReverseWorkflowMode target, {
    ReverseEngineeringWizardStep? manualStep,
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

  Widget _buildMcpContent(ThemeData theme, ColorScheme colors) {
    final savedEntries =
        widget.controller?.reverseImportHistory.entriesForKind(
          ReverseImportKind.reverseSpec,
        ) ??
        const <SavedReverseImportEntry>[];

    return Column(
      key: const ValueKey('reverse-engineering-mcp-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        ReverseMcpStatusBanner(
          mode: ReverseMcpPromptMode.reverseSpec,
          mcpController: widget.mcpController,
          onOpenMcpSettings: widget.onOpenMcpSettings,
        ),
        Form(
          key: _mcpScopeFormKey,
          onChanged: () => setState(() => _feedback = null),
          child: ReverseScopeSummaryTile(
            tileKey: const ValueKey('reverse-engineering-mcp-scope-tile'),
            summaryPills: _buildScopeSummaryPills(),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: [
                TextFormField(
                  key: const ValueKey('reverse-engineering-output-directory'),
                  controller: _outputDirectory,
                  validator: _validateOutputDirectory,
                  decoration: const InputDecoration(
                    labelText: 'Dossier de sortie des JSON',
                    helperText: 'Chemin relatif créé par l’IA (défaut : reverse-spec). Le reste du dépôt reste en lecture seule.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('reverse-engineering-included-paths'),
                  controller: _includedPaths,
                  minLines: 1,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Chemins inclus (optionnel, un par ligne)',
                    helperText: 'Vide : tout le dépôt, hors exclusions.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('reverse-engineering-excluded-paths'),
                  controller: _excludedPaths,
                  minLines: 2,
                  maxLines: 4,
                  decoration: const InputDecoration(
                    labelText: 'Chemins exclus (un par ligne)',
                    helperText: 'Les tests et migrations restent inclus.',
                  ),
                ),
                TextFormField(
                  key: const ValueKey('reverse-engineering-instructions'),
                  controller: _instructions,
                  minLines: 2,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    labelText: 'Contexte métier et consignes complémentaires',
                    hintText:
                        'Vocabulaire, parcours prioritaires, limites connues…',
                  ),
                ),
                Text(
                  'En mode MCP, l’outil `prepare_reverse_spec_audit` injecte automatiquement le référentiel SI, le projet cible, les règles RG et le glossaire à jour.',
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
          mode: ReverseMcpPromptMode.reverseSpec,
          outputDirectory: _normalizedOutputDirectory,
          includedPaths: _includedPaths.text,
          excludedPaths: _excludedPaths.text,
          instructions: _instructions.text,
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
              manualStep: ReverseEngineeringWizardStep.importSelection,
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
    final busy = _copying || _loadingBundle || _runningAi || _importing;
    final modeBar = ReverseWorkflowModeBar(
      mode: _workflowMode,
      onModeChanged: (next) => _setWorkflowMode(next),
      keyPrefix: 'reverse-engineering',
      disabled: busy,
      mcpController: widget.mcpController,
      onOpenMcpSettings: widget.onOpenMcpSettings,
    );

    final _ManualSteps? steps = _workflowMode == ReverseWorkflowMode.mcp
        ? null
        : (
            current: _currentStep,
            isBusy: _loadingBundle || _runningAi || _importing,
            onSelect: _selectStep,
            itemCount: _itemCountForStep,
          );

    final Widget stepContent = _workflowMode == ReverseWorkflowMode.mcp
        ? _buildMcpContent(theme, colors)
        : switch (_currentStep) {
            ReverseEngineeringWizardStep.prompt => _buildPromptStep(
              theme,
              colors,
            ),
            ReverseEngineeringWizardStep.importSelection =>
              ReverseEngineeringImportSelectionStep(
                pathController: _importPathController,
                loading: _loadingBundle,
                loadError: _loadError,
                bundle: _bundle,
                selectedBcIds: _selectedBcIds,
                onBrowseDirectory: _browseDirectory,
                onPickJsonFiles: _pickJsonFiles,
                onLoadFromPath: _loadBundleFromPath,
                onToggleBc: (id) {
                  setState(() {
                    final next = Set<String>.from(_selectedBcIds);
                    if (!next.remove(id)) next.add(id);
                    _selectedBcIds = next;
                    _feedback = null;
                  });
                },
                onSelectAll: () {
                  final b = _bundle;
                  if (b == null) return;
                  setState(() {
                    _selectedBcIds = b.boundedContexts.map((e) => e.id).toSet();
                  });
                },
                onClearSelection: () =>
                    setState(() => _selectedBcIds = <String>{}),
              ),
            ReverseEngineeringWizardStep.projectMapping =>
              _bundle != null && _plan != null
                  ? Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 20,
                      children: [
                        ReverseEngineeringProjectMappingStep(
                          bundle: _bundle!,
                          plan: _plan!,
                          planVersion: _planVersion,
                          options: _options,
                          activeProject: widget.controller?.project,
                          canUseAi: widget.controller != null,
                          canPersistImport:
                              widget.controller != null &&
                              SpecForgePrismScope.of(context).canEdit,
                          aiGuidanceController: _aiGuidanceController,
                          runningAi: _runningAi,
                          aiLiveMessage: _aiLiveMessage,
                          aiError: _aiError,
                          importing: _importing,
                          openInitiativesAfterImport:
                              _openInitiativesAfterImport,
                          onOptionsChanged: (next) =>
                              setState(() => _options = next),
                          onPlanChanged: (next) => setState(() => _plan = next),
                          onRunAiStructuring: _runAiStructuring,
                          onResetAutoPlan: () => setState(
                            () => _rebuildDefaultPlan(incrementVersion: true),
                          ),
                          onOpenInitiativesChanged: (v) =>
                              setState(() => _openInitiativesAfterImport = v),
                        ),
                        ReverseEngineeringImportSummary(
                          bundle: _bundle!,
                          plan: _plan!,
                          options: _options,
                          blockingErrorsCount: _blockingErrorsCount,
                        ),
                        ReverseSpecImportReportPanel(
                          bundle: _bundle!,
                          plan: _plan!,
                          options: _options,
                          existingProject: _options.createNewProject
                              ? null
                              : widget.controller?.project,
                          pickDirectory: widget.pickDirectory,
                          onOptionsChanged: (next) =>
                              setState(() => _options = next),
                          onErrorsCountChanged: (count) =>
                              setState(() => _blockingErrorsCount = count),
                        ),
                      ],
                    )
                  : const Text(
                      'Chargez un audit et sélectionnez au moins un Bounded Context à l’étape 2.',
                    ),
          };

    final footerActions = _workflowMode == ReverseWorkflowMode.mcp
        ? const <Widget>[]
        : _buildFooterActions();
    return widget.builder(context, _workflowMode, modeBar, steps, stepContent, (
      text: _feedback,
      isError: _feedbackIsError,
    ), footerActions);
  }

  Widget _buildPromptStep(ThemeData theme, ColorScheme colors) {
    final outputDir = _normalizedOutputDirectory;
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
                        'Mode manuel (sans MCP) : préférez le Pilotage MCP pour automatiser la préparation, la validation et l’import.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ],
                ),
                TextButton.icon(
                  key: const ValueKey('reverse-engineering-return-to-mcp'),
                  onPressed: () => _setWorkflowMode(ReverseWorkflowMode.mcp),
                  icon: const Icon(Icons.hub_outlined, size: 16),
                  label: const Text('Passer en mode MCP'),
                ),
              ],
            ),
          ),
          const Text(
            'Audit du dépôt entier, potentiellement multi-domaines : '
            'initiatives et features, personas et rôles, Capability Map, '
            'Bounded Contexts, Context Map DDD (Owner Team, Core/Supporting/Generic, '
            'API exposées, Events publiés, relations DDD, dépendances), Modèle C4, '
            'RG macro/micro, objets métier, parcours Event Storming légers '
            '(commande → événement(s)) et spécifications BDD (glossaire métier FR/EN, '
            'catalogue d’étapes réutilisables, exigences comportementales sans UI et '
            'scénarios GIVEN/WHEN/THEN), avec preuves source.\n'
            'L’IA travaille avec des sous-agents spécialisés (par Bounded Context, '
            'transverses, Glossaire & BDD et vérificateur) et crée les fichiers JSON '
            'uniquement dans le dossier de sortie configuré (le reste du dépôt reste '
            'en lecture seule). Passez ensuite à l’étape 2 pour importer les JSON.',
          ),
          Container(
            key: const ValueKey('reverse-engineering-output-tree'),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: SelectableText(
              '$outputDir/\n'
              '├── index.json                      (index global, manifeste, Context Map DDD & C4)\n'
              '├── bounded-contexts/<slug-bc>.json (1 fichier JSON détaillé par Bounded Context)\n'
              '└── bdd/\n'
              '    ├── glossary.json               (glossaire métier unique concepts + actions FR/EN)\n'
              '    ├── step-catalog.json           (catalogue d’étapes BDD réutilisables)\n'
              '    └── <slug-bc>.bdd.json          (capacités, exigences sans UI & scénarios GIVEN/WHEN/THEN)',
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
              ),
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-output-directory'),
            controller: _outputDirectory,
            validator: _validateOutputDirectory,
            decoration: const InputDecoration(
              labelText: 'Dossier de sortie des JSON',
              helperText: 'Chemin relatif créé par l’IA (défaut : reverse-spec). Le reste du dépôt reste en lecture seule.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-included-paths'),
            controller: _includedPaths,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Chemins inclus (optionnel, un par ligne)',
              helperText: 'Vide : tout le dépôt, hors exclusions.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-excluded-paths'),
            controller: _excludedPaths,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Chemins exclus (un par ligne)',
              helperText: 'Les tests et migrations restent inclus.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-instructions'),
            controller: _instructions,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Contexte métier et consignes complémentaires',
              hintText: 'Vocabulaire, parcours prioritaires, limites connues…',
            ),
          ),
          if (_hasExistingSiOrGlossaryContext)
            SwitchListTile(
              key: const ValueKey('reverse-engineering-include-si-context'),
              contentPadding: EdgeInsets.zero,
              title: const Text(
                'Injecter le référentiel SI, le projet actif & le glossaire existants',
              ),
              subtitle: const Text(
                'Réutilise les domaines, Capabilities, Bounded Contexts, applicatifs, initiatives, features, codes RG et termes canoniques déjà présents (recommandé en multi-dépôts ou ré-audit).',
              ),
              value: _includeExistingCatalogContext,
              onChanged: (v) =>
                  setState(() => _includeExistingCatalogContext = v),
            ),
          ExpansionTile(
            key: const ValueKey('reverse-engineering-preview'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Aperçu du prompt et des contrats JSON'),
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

  List<Widget> _buildFooterActions() {
    final busy = _copying || _loadingBundle || _runningAi || _importing;
    final canEdit = SpecForgePrismScope.of(context).canEdit;
    return switch (_currentStep) {
      ReverseEngineeringWizardStep.prompt => <Widget>[
        OutlinedButton.icon(
          key: const ValueKey('reverse-engineering-mcp-prompts'),
          onPressed: busy ? null : _openMcpPromptsDialog,
          icon: const Icon(Icons.hub_outlined, size: 18),
          label: const Text('Prompt IA MCP'),
        ),
        FilledButton.icon(
          key: const ValueKey('reverse-engineering-copy'),
          onPressed: busy ? null : _copyPrompt,
          icon: const Icon(Icons.copy_rounded, size: 18),
          label: const Text('Copier le prompt'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('reverse-engineering-next-to-import'),
          onPressed: busy
              ? null
              : () => _selectStep(ReverseEngineeringWizardStep.importSelection),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Suivant : Importer les JSON'),
        ),
      ],
      ReverseEngineeringWizardStep.importSelection => <Widget>[
        OutlinedButton.icon(
          key: const ValueKey('reverse-engineering-back-to-prompt'),
          onPressed: busy
              ? null
              : () => _selectStep(ReverseEngineeringWizardStep.prompt),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Précédent'),
        ),
        FilledButton.icon(
          key: const ValueKey('reverse-engineering-next-to-mapping'),
          onPressed: busy || _bundle == null || _selectedBcIds.isEmpty
              ? null
              : () => _selectStep(ReverseEngineeringWizardStep.projectMapping),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Suivant : Projet & Initiatives'),
        ),
      ],
      ReverseEngineeringWizardStep.projectMapping => <Widget>[
        OutlinedButton.icon(
          key: const ValueKey('reverse-engineering-back-to-import'),
          onPressed: busy
              ? null
              : () => _selectStep(ReverseEngineeringWizardStep.importSelection),
          icon: const Icon(Icons.arrow_back_rounded, size: 18),
          label: const Text('Précédent'),
        ),
        if (widget.onLaunchReverseDesignBackend != null)
          OutlinedButton.icon(
            key: const ValueKey('reverse-engineering-launch-reverse-design'),
            onPressed: busy || _bundle == null
                ? null
                : () => widget.onLaunchReverseDesignBackend?.call(
                    domainId: _resolvePrimaryImportedDomainId(),
                    includedPaths: _deriveSuggestedIncludedPathsForDesign(),
                    reverseSpecDirectory: _normalizedOutputDirectory,
                  ),
            icon: const Icon(Icons.hub_outlined, size: 18),
            label: const Text('Enchaîner : Reverse Design'),
          ),
        FilledButton.icon(
          key: const ValueKey('reverse-engineering-execute-import'),
          onPressed:
              !canEdit ||
                  busy ||
                  widget.controller == null ||
                  _bundle == null ||
                  _plan == null ||
                  _plan!.totalFeaturesCount == 0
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
                ? (_importPhaseLabel.isNotEmpty
                      ? _importPhaseLabel
                      : 'Import en cours…')
                : (_blockingErrorsCount > 0
                      ? 'Importer malgré $_blockingErrorsCount erreur(s)'
                      : 'Importer et initialiser le projet'),
          ),
        ),
      ],
    };
  }

  static String _inferRelativePathForPickedJson(String fileName, String raw) {
    final lower = fileName.trim().toLowerCase();
    if (lower == 'index.json') return 'index.json';
    if (lower == 'glossary.json') return 'bdd/glossary.json';
    if (lower == 'step-catalog.json') return 'bdd/step-catalog.json';
    if (lower.endsWith('.bdd.json')) return 'bdd/$fileName';
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        final fmt = (decoded['format'] as String?) ?? '';
        if (fmt == 'super_spec_forge.reverse_engineering.index' ||
            fmt == 'super_spec_forge.reverse_engineering') {
          return 'index.json';
        }
        if (fmt == 'super_spec_forge.reverse_engineering.bdd_glossary') {
          return 'bdd/glossary.json';
        }
        if (fmt == 'super_spec_forge.reverse_engineering.bdd_step_catalog') {
          return 'bdd/step-catalog.json';
        }
        if (fmt == 'super_spec_forge.reverse_engineering.bdd') {
          return 'bdd/$fileName';
        }
        if (fmt == 'super_spec_forge.reverse_engineering.context') {
          return 'bounded-contexts/$fileName';
        }
      }
    } on FormatException {
      // Laissera le chargeur remonter l'erreur JSON avec le nom exact.
    }
    return 'bounded-contexts/$fileName';
  }

  static bool _setEquals(Set<String> a, Set<String> b) =>
      a.length == b.length && a.containsAll(b);
}

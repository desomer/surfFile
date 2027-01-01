/// Atelier **Reverse Design — Front** : pilotage MCP par défaut, ou parcours
/// manuel en 3 étapes (audit, contrôle des écrans et de leurs appels API,
/// import dans la conception Frontend) ([ReverseDesignFrontView]).
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show
        ApplicationSelectorDialog,
        DirectoryPickerCallback,
        VibeChatAttachment;

import '../../ai/reverse_design_front_prompt.dart';
import '../../models/domain_catalog.dart';
import '../../models/frontend_design_spec.dart';
import '../../models/frontend_screen_api_call_spec.dart';
import '../../models/reverse_design_front_bundle.dart';
import '../../services/frontend_api_call_resolver.dart';
import '../../services/reverse_design_front_bundle_loader.dart';
import '../../services/reverse_design_front_importer.dart';
import '../../services/reverse_evidence_verifier.dart';
import '../../services/reverse_import_history_store.dart';
import '../../services/spec_forge_controller.dart';
import '../../services/spec_mcp_server.dart';
import '../spec_forge_prism_scope.dart';
import 'reverse_mcp_prompt_dialog.dart';
import 'reverse_mcp_workspace_panel.dart';
import 'reverse_wizard_widgets.dart';

/// Étapes du parcours manuel Reverse Front.
enum ReverseDesignFrontStep {
  /// Préparer et copier le prompt d'audit.
  prompt('Prompt d’audit IA', 'Technologie, périmètre & 3 contrats JSON'),

  /// Charger l'audit et choisir les volets.
  importPreview('Contrôle de l’audit', 'Écrans, appels API, preuves & volets'),

  /// Choisir la cible et importer.
  targetImport('Domaine cible & Import', 'Aperçu, écarts et liens vers le BFF');

  const ReverseDesignFrontStep(this.shortLabel, this.subtitle);

  /// Libellé court.
  final String shortLabel;

  /// Sous-titre.
  final String subtitle;
}

/// Page d'audit et d'import d'un front existant.
class ReverseDesignFrontView extends StatefulWidget {
  /// Crée la page.
  const ReverseDesignFrontView({
    required this.controller,
    this.mcpController,
    this.onOpenMcpSettings,
    this.pickDirectory,
    this.pickAttachments,
    this.initialDomainId,
    this.initialMode = ReverseWorkflowMode.mcp,
    this.initialBundle,
    this.onImported,
    this.onOpenWizard,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Serveur MCP local.
  final SpecMcpServerController? mcpController;

  /// Ouvre l'onglet MCP.
  final VoidCallback? onOpenMcpSettings;

  /// Sélecteur de dossier (injectable en test).
  final DirectoryPickerCallback? pickDirectory;

  /// Sélecteur de fichiers JSON (injectable en test).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Domaine présélectionné.
  final String? initialDomainId;

  /// Mode affiché à l'ouverture.
  final ReverseWorkflowMode initialMode;

  /// Audit préchargé.
  final ReverseDesignFrontBundle? initialBundle;

  /// Appelé après un import enregistré.
  final ValueChanged<ReverseDesignFrontImportResult>? onImported;

  /// Ouvre un atelier Design sur un domaine.
  final void Function(String wizardId, String domainId)? onOpenWizard;

  @override
  State<ReverseDesignFrontView> createState() => _ReverseDesignFrontViewState();
}

class _ReverseDesignFrontViewState extends State<ReverseDesignFrontView> {
  static const String _defaultExcludedPaths =
      '.git\nnode_modules\nbuild\ndist\n.dart_tool\n.nuxt\n.output\n.next\n.svelte-kit\ncoverage';

  late ReverseWorkflowMode _mode = widget.initialMode;
  ReverseDesignFrontStep _step = ReverseDesignFrontStep.prompt;

  // Audit
  final _formKey = GlobalKey<FormState>();
  final _output = TextEditingController(
    text: defaultReverseDesignFrontOutputDirectory,
  );
  final _included = TextEditingController();
  final _excluded = TextEditingController(text: _defaultExcludedPaths);
  final _instructions = TextEditingController();
  ReverseFrontFramework? _framework;
  bool _promptCopied = false;

  // Contrôle
  final _path = TextEditingController();
  final _repository = TextEditingController();
  final _screenFilter = TextEditingController();
  bool _onlyPending = false;
  bool _loading = false;
  String? _loadError;
  ReverseDesignFrontBundle? _bundle;
  ReverseEvidenceReport? _evidence;
  final Set<ReverseFrontSection> _sections = ReverseFrontSection.values.toSet();

  // Cible
  String? _domainId;
  String? _applicationId;
  bool _newDomain = false;
  final _newDomainName = TextEditingController();
  final _newDomainCode = TextEditingController();
  String? _openAfter;
  bool _importing = false;
  ReverseDesignFrontImportResult? _result;

  String? _feedback;
  bool _feedbackIsError = false;

  @override
  void initState() {
    super.initState();
    final domains = _catalog.domains;
    bool exists(String? id) => domains.any((d) => d.id == id);
    _domainId = [
      widget.initialDomainId,
      widget.controller.activeDesignDomainId,
      domains.firstOrNull?.id,
    ].where(exists).firstOrNull;
    _newDomain = domains.isEmpty;
    if (widget.initialBundle case final bundle?) _applyBundle(bundle, null);
  }

  @override
  void dispose() {
    for (final c in [
      _output,
      _included,
      _excluded,
      _instructions,
      _path,
      _repository,
      _screenFilter,
      _newDomainName,
      _newDomainCode,
    ]) {
      c.dispose();
    }
    super.dispose();
  }

  // --- Données dérivées ---------------------------------------------------

  DomainCatalog get _catalog => widget.controller.domainCatalog;

  bool get _busy => _loading || _importing;

  FunctionalDomain? get _domain =>
      _catalog.domains.where((d) => d.id == _domainId).firstOrNull;

  List<Microservice> get _fronts => _domain == null
      ? const <Microservice>[]
      : _catalog.frontendServicesForDomain(_domain!.id);

  Microservice? get _application =>
      _fronts.where((s) => s.id == _applicationId).firstOrNull;

  /// Volets retenus et réellement présents dans l'audit.
  Set<ReverseFrontSection> get _activeSections => {
    for (final section in _sections)
      if (_countOf(section) > 0) section,
  };

  int _countOf(ReverseFrontSection section) {
    final bundle = _bundle;
    if (bundle == null) return 0;
    return switch (section) {
      ReverseFrontSection.screens => bundle.screens.length,
      ReverseFrontSection.forms => bundle.screens.fold(
        0,
        (sum, s) => sum + s.spec.formFields.length,
      ),
      ReverseFrontSection.apiCalls => bundle.apiCallsCount,
      ReverseFrontSection.navigation =>
        bundle.routes.length + bundle.guards.length + bundle.shells.length,
    };
  }

  String _prompt(ReverseFrontFramework framework) =>
      buildReverseDesignFrontPrompt(
        framework: framework,
        outputDirectory: _output.text,
        includedPaths: _included.text,
        excludedPaths: _excluded.text,
        instructions: _instructions.text,
        domain: _domain,
        application: _application,
      );

  // --- Actions ------------------------------------------------------------

  void _say(String message, {bool isError = false}) => setState(() {
    _feedback = message;
    _feedbackIsError = isError;
  });

  static String _describe(Object error) =>
      error is FormatException ? error.message : '$error';

  void _setMode(ReverseWorkflowMode mode, {ReverseDesignFrontStep? step}) =>
      setState(() {
        _mode = mode;
        _step = step ?? _step;
        _feedback = null;
      });

  void _goTo(ReverseDesignFrontStep step) => setState(() {
    _step = step;
    _feedback = null;
  });

  Future<void> _copy(String text, String confirmation) async {
    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) _say(confirmation);
    } on PlatformException catch (error) {
      if (mounted) {
        _say('Copie impossible : ${error.message ?? error.code}', isError: true);
      }
    }
  }

  Future<void> _copyPrompt(ReverseFrontFramework framework) async {
    if (!(_formKey.currentState?.validate() ?? true)) return;
    _promptCopied = true;
    await _copy(
      _prompt(framework),
      'Prompt copié. Colle-le dans ton agent, à la racine du projet front.',
    );
  }

  Future<void> _browse(TextEditingController target) async {
    final pick =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final current = target.text.trim();
    final picked = await pick(current.isEmpty ? null : current);
    if (!mounted || picked == null || picked.trim().isEmpty) return;
    target.text = picked.trim();
    await _load();
  }

  Future<void> _load() => _loadWith(
    () => ReverseDesignFrontBundleLoader.loadFromPath(_path.text),
  );

  Future<void> _pickFiles() async {
    final files = await (widget.pickAttachments ?? VibeChatAttachment.pickFiles)
        .call();
    if (!mounted || files.isEmpty) return;
    await _loadWith(
      () async => ReverseDesignFrontBundleLoader.loadFromInMemoryFiles({
        for (final file in files)
          if (file.name.toLowerCase().endsWith('.json'))
            file.name: utf8.decode(file.bytes),
      }),
    );
  }

  Future<void> _loadWith(
    Future<ReverseDesignFrontBundle> Function() read,
  ) async {
    setState(() {
      _loading = true;
      _loadError = null;
      _feedback = null;
    });
    try {
      final bundle = await read();
      ReverseEvidenceReport? evidence;
      String? evidenceError;
      try {
        evidence = await ReverseEvidenceVerifier.verifyFront(
          bundle,
          repositoryDirectory: _repository.text,
        );
      } on FormatException catch (error) {
        evidenceError = error.message;
      }
      if (!mounted) return;
      setState(() => _applyBundle(bundle, evidence));
      if (evidenceError != null) _say(evidenceError, isError: true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _bundle = null;
        _evidence = null;
        _loadError = _describe(error);
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _applyBundle(
    ReverseDesignFrontBundle bundle,
    ReverseEvidenceReport? evidence,
  ) {
    _bundle = bundle;
    _evidence = evidence;
    _result = null;
    _step = _step == ReverseDesignFrontStep.prompt
        ? ReverseDesignFrontStep.importPreview
        : _step;
    if (_newDomainName.text.trim().isEmpty) {
      _newDomainName.text = bundle.application.name;
    }
  }

  /// Fusion simulée ou à enregistrer dans la cible choisie.
  ReverseDesignFrontImportResult _merge() {
    var catalog = _catalog;
    var domainId = _domainId;
    if (_newDomain) {
      (catalog, domainId) = ReverseDesignFrontImporter.addDomain(
        catalog,
        name: _newDomainName.text,
        code: _newDomainCode.text,
      );
    }
    if (domainId == null) {
      throw const FormatException('Choisis un domaine applicatif.');
    }
    return ReverseDesignFrontImporter.merge(
      catalog: catalog,
      bundle: _bundle!,
      domainId: domainId,
      applicationId: _newDomain ? null : _application?.id,
      sections: _activeSections,
    );
  }

  Future<void> _import() async {
    setState(() {
      _importing = true;
      _feedback = null;
    });
    try {
      final result = _merge();
      await widget.controller.updateDomainCatalog(result.catalog);
      widget.controller.setActiveDesignDomainId(result.domainId);
      final saved = ReverseDesignFrontImporter.historyEntry(
        _bundle!,
        result,
        sections: _activeSections,
      );
      if (saved != null) await widget.controller.recordReverseImportPath(saved);
      if (!mounted) return;
      setState(() {
        _result = result;
        _domainId = result.domainId;
        _applicationId = result.application.id;
        _newDomain = false;
      });
      widget.onImported?.call(result);
      if (_openAfter case final wizard?) {
        widget.onOpenWizard?.call(wizard, result.domainId);
      }
    } on Object catch (error) {
      if (mounted) {
        _say('Import impossible : ${_describe(error)}', isError: true);
      }
    } finally {
      if (mounted) setState(() => _importing = false);
    }
  }

  // --- Mise en page -------------------------------------------------------

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: widget.controller,
    builder: (context, _) {
      final theme = Theme.of(context);
      final colors = theme.colorScheme;
      final isMcp = _mode == ReverseWorkflowMode.mcp;
      final footer = isMcp ? const <Widget>[] : _footer();
      return Column(
        key: const ValueKey('reverse-design-front-view'),
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReverseWorkflowModeBar(
            mode: _mode,
            onModeChanged: _setMode,
            keyPrefix: 'reverse-design-front',
            disabled: _busy,
            mcpController: widget.mcpController,
            onOpenMcpSettings: widget.onOpenMcpSettings,
          ),
          if (!isMcp)
            ReverseWizardStepper(
              keyPrefix: 'reverse-design-front',
              steps: [
                for (final step in ReverseDesignFrontStep.values)
                  (
                    name: step.name,
                    stepNumber: step.index + 1,
                    shortLabel: step.shortLabel,
                    subtitle: step.subtitle,
                    itemCount: switch (step) {
                      ReverseDesignFrontStep.prompt => _promptCopied ? 1 : 0,
                      ReverseDesignFrontStep.importPreview =>
                        _bundle?.screens.length ?? 0,
                      ReverseDesignFrontStep.targetImport =>
                        _result == null
                            ? 0
                            : _result!.added + _result!.completed,
                    },
                  ),
              ],
              currentIndex: _step.index,
              onSelectStep: (i) => _goTo(ReverseDesignFrontStep.values[i]),
              disabled: _busy,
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
                    spacing: 20,
                    children: [
                      _header(theme, isMcp),
                      Card(
                        margin: EdgeInsets.zero,
                        elevation: 0,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(color: colors.outlineVariant),
                        ),
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 20,
                            children: [
                              if (isMcp)
                                _mcpContent()
                              else
                                switch (_step) {
                                  ReverseDesignFrontStep.prompt =>
                                    _promptStep(theme),
                                  ReverseDesignFrontStep.importPreview =>
                                    _previewStep(theme),
                                  ReverseDesignFrontStep.targetImport =>
                                    _targetStep(theme),
                                },
                              if (_feedback != null || footer.isNotEmpty)
                                Wrap(
                                  alignment: WrapAlignment.end,
                                  crossAxisAlignment: WrapCrossAlignment.center,
                                  spacing: 12,
                                  runSpacing: 8,
                                  children: [
                                    if (_feedback case final feedback?)
                                      Text(
                                        feedback,
                                        key: const ValueKey(
                                          'reverse-design-front-feedback',
                                        ),
                                        style: TextStyle(
                                          color: _feedbackIsError
                                              ? colors.error
                                              : colors.primary,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ...footer,
                                  ],
                                ),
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
    },
  );

  Widget _header(ThemeData theme, bool isMcp) {
    final colors = theme.colorScheme;
    return Row(
      spacing: 16,
      children: [
        Container(
          width: 48,
          height: 48,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(14),
          ),
          child: Icon(
            Icons.web_rounded,
            color: colors.onPrimaryContainer,
            size: 26,
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                isMcp
                    ? 'Reverse Front · Pilotage MCP'
                    : 'Reverse Design · Reverse Front',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                isMcp
                    ? 'Automatisez l’audit d’un front Web ou mobile, son contrôle et son import via le serveur MCP'
                    : 'Flux manuel : copier le prompt d’audit, contrôler les 3 fichiers JSON, puis les importer',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _footer() {
    Widget back(ReverseDesignFrontStep step) => OutlinedButton.icon(
      key: const ValueKey('reverse-design-front-back'),
      onPressed: _busy ? null : () => _goTo(step),
      icon: const Icon(Icons.arrow_back_rounded, size: 18),
      label: const Text('Précédent'),
    );
    final framework = _framework;
    final canImport =
        !_busy &&
        _bundle != null &&
        _bundle!.errors.isEmpty &&
        _activeSections.isNotEmpty;
    return switch (_step) {
      ReverseDesignFrontStep.prompt => [
        OutlinedButton.icon(
          key: const ValueKey('reverse-design-front-mcp-prompts'),
          onPressed: () => showReverseMcpPromptsDialog(
            context,
            fullAuditPrompt: _prompt(framework ?? ReverseFrontFramework.other),
            mode: ReverseMcpPromptMode.reverseDesignFront,
            outputDirectory: _output.text,
            includedPaths: _included.text,
            excludedPaths: _excluded.text,
            instructions: _instructions.text,
            domainName: _domain?.name ?? '',
            domainCode: _domain?.domainCode ?? '',
            serviceName: _application?.name ?? '',
            serviceCode: _application?.serviceCode ?? '',
            reverseImportHistory: widget.controller.reverseImportHistory,
            frontFramework: framework?.name ?? '',
          ),
          icon: const Icon(Icons.hub_outlined, size: 18),
          label: const Text('Prompt IA MCP'),
        ),
        Tooltip(
          message: framework == null ? 'Choisis d’abord la technologie' : '',
          child: FilledButton.icon(
            key: const ValueKey('reverse-front-copy-prompt'),
            onPressed: framework == null ? null : () => _copyPrompt(framework),
            icon: const Icon(Icons.copy_rounded, size: 18),
            label: const Text('Copier le prompt'),
          ),
        ),
        OutlinedButton.icon(
          key: const ValueKey('reverse-design-front-next-to-preview'),
          onPressed: () => _goTo(ReverseDesignFrontStep.importPreview),
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Suivant : Contrôler l’audit'),
        ),
      ],
      ReverseDesignFrontStep.importPreview => [
        back(ReverseDesignFrontStep.prompt),
        FilledButton.icon(
          key: const ValueKey('reverse-design-front-next-to-target'),
          onPressed: canImport
              ? () => _goTo(ReverseDesignFrontStep.targetImport)
              : null,
          icon: const Icon(Icons.arrow_forward_rounded, size: 18),
          label: const Text('Suivant : Domaine cible'),
        ),
      ],
      ReverseDesignFrontStep.targetImport => [
        back(ReverseDesignFrontStep.importPreview),
        FilledButton.icon(
          key: const ValueKey('reverse-front-import'),
          onPressed: canImport && SpecForgePrismScope.of(context).canEdit
              ? _import
              : null,
          icon: _importing
              ? const SizedBox.square(
                  dimension: 16,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.rocket_launch_rounded, size: 18),
          label: Text(
            _importing
                ? 'Import en cours…'
                : (_result == null ? 'Importer' : 'Importer à nouveau'),
          ),
        ),
      ],
    };
  }

  // --- Champs communs aux deux modes --------------------------------------

  Widget _frameworkField({required bool optional}) =>
      DropdownButtonFormField<ReverseFrontFramework?>(
        key: const ValueKey('reverse-front-framework'),
        initialValue: _framework,
        isExpanded: true,
        decoration: InputDecoration(
          labelText: 'Technologie du front',
          helperText: optional
              ? 'Détectée par l’agent si tu ne la précises pas.'
              : 'Adapte les consignes de lecture du code.',
        ),
        items: [
          if (optional)
            const DropdownMenuItem(child: Text('Détection par l’agent')),
          for (final f in ReverseFrontFramework.values)
            DropdownMenuItem(value: f, child: Text(f.label)),
        ],
        onChanged: (f) => setState(() => _framework = f),
      );

  Widget _domainField() => DropdownButtonFormField<String?>(
    key: ValueKey('reverse-front-domain-$_domainId'),
    initialValue: _domain?.id,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Domaine applicatif',
      helperText: 'Celui du BFF, pour relier écrans et endpoints.',
    ),
    items: [
      for (final d in _catalog.domains)
        DropdownMenuItem(
          value: d.id,
          child: Text('${d.name} (${d.domainCode})'),
        ),
    ],
    onChanged: (id) => setState(() {
      _domainId = id;
      _applicationId = null;
      _newDomain = false;
      _result = null;
    }),
  );

  Widget _applicationField() => DropdownButtonFormField<String?>(
    key: ValueKey('reverse-front-application-$_domainId-$_applicationId'),
    initialValue: _application?.id,
    isExpanded: true,
    decoration: const InputDecoration(
      labelText: 'Applicatif Front',
      helperText: 'Front Web ou App Mobile qui portera les écrans.',
    ),
    items: [
      const DropdownMenuItem(child: Text('Selon l’audit (créé si absent)')),
      for (final s in _fronts)
        DropdownMenuItem(
          value: s.id,
          child: Text('${s.name} (${s.serviceCode})'),
        ),
    ],
    onChanged: (id) => setState(() {
      _applicationId = id;
      _result = null;
    }),
  );

  /// Répartit [fields] sur une ligne si la largeur le permet.
  Widget _fieldRow(List<Widget> fields) => LayoutBuilder(
    builder: (context, constraints) => constraints.maxWidth >= 720
        ? Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 16,
            children: [for (final f in fields) Expanded(child: f)],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: fields,
          ),
  );

  List<Widget> _scopeFields() => [
    TextFormField(
      key: const ValueKey('reverse-front-output'),
      controller: _output,
      validator: (value) {
        final path = (value ?? '').trim();
        return path.isEmpty ||
                normalizeReverseDesignFrontOutputDirectory(path) ==
                    path.replaceAll(r'\', '/')
            ? null
            : 'Utilise un chemin relatif au projet, sans « .. ».';
      },
      decoration: const InputDecoration(
        labelText: 'Dossier de sortie des JSON',
        helperText: 'Le reste du projet reste en lecture seule.',
      ),
    ),
    TextFormField(
      key: const ValueKey('reverse-front-included'),
      controller: _included,
      minLines: 1,
      maxLines: 4,
      decoration: const InputDecoration(
        labelText: 'Dossiers à auditer (facultatif, un par ligne)',
        helperText:
            'Pense à inclure le routeur : sans lui, les chemins et les guards manquent.',
      ),
    ),
    TextFormField(
      controller: _excluded,
      minLines: 2,
      maxLines: 4,
      decoration: const InputDecoration(
        labelText: 'Dossiers exclus (un par ligne)',
      ),
    ),
    TextFormField(
      controller: _instructions,
      minLines: 2,
      maxLines: 5,
      decoration: const InputDecoration(
        labelText: 'Consignes complémentaires',
        hintText:
            'Client API maison, préfixe des routes, écrans à ignorer, conventions…',
      ),
    ),
  ];

  // --- Mode MCP -----------------------------------------------------------

  Widget _mcpContent() {
    int lines(TextEditingController c) =>
        c.text.split('\n').where((l) => l.trim().isNotEmpty).length;
    return Column(
      key: const ValueKey('reverse-design-front-mcp-view'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        ReverseMcpStatusBanner(
          mode: ReverseMcpPromptMode.reverseDesignFront,
          mcpController: widget.mcpController,
          onOpenMcpSettings: widget.onOpenMcpSettings,
        ),
        _fieldRow([
          _frameworkField(optional: true),
          if (_catalog.domains.isNotEmpty) _domainField(),
          if (_fronts.isNotEmpty) _applicationField(),
        ]),
        Form(
          key: _formKey,
          onChanged: () => setState(() => _feedback = null),
          child: ReverseScopeSummaryTile(
            tileKey: const ValueKey('reverse-design-front-mcp-scope-tile'),
            summaryPills: [
              'Sortie : ${normalizeReverseDesignFrontOutputDirectory(_output.text)}',
              lines(_included) == 0
                  ? 'Périmètre : tout le projet'
                  : 'Inclus : ${lines(_included)} dossier(s)',
              'Exclus : ${lines(_excluded)}',
              if (_instructions.text.trim().isNotEmpty)
                'Consignes personnalisées',
            ],
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 14,
              children: _scopeFields(),
            ),
          ),
        ),
        ReverseMcpWorkspacePanel(
          fullAuditPrompt: _prompt(_framework ?? ReverseFrontFramework.other),
          mode: ReverseMcpPromptMode.reverseDesignFront,
          frontFramework: _framework?.name ?? '',
          outputDirectory: normalizeReverseDesignFrontOutputDirectory(
            _output.text,
          ),
          includedPaths: _included.text,
          excludedPaths: _excluded.text,
          instructions: _instructions.text,
          domainName: _domain?.name ?? '',
          domainCode: _domain?.domainCode ?? '',
          serviceName: _application?.name ?? '',
          serviceCode: _application?.serviceCode ?? '',
          savedEntries: widget.controller.reverseImportHistory.entriesForKind(
            ReverseImportKind.reverseDesignFront,
          ),
          validateBeforeCopy: () => _formKey.currentState?.validate() ?? true,
          onPromptCopied: (template) => setState(() => _promptCopied = true),
          onSwitchToManualMode: () => _setMode(ReverseWorkflowMode.manual),
          onOpenSavedEntryInManual: (entry) {
            _path.text = entry.effectiveDirectoryPath;
            _setMode(
              ReverseWorkflowMode.manual,
              step: ReverseDesignFrontStep.importPreview,
            );
            _load();
          },
        ),
      ],
    );
  }

  // --- Étape 1 ------------------------------------------------------------

  Widget _promptStep(ThemeData theme) {
    final framework = _framework;
    final mono = theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace');
    return Form(
      key: _formKey,
      onChanged: () => setState(() => _feedback = null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Text(
            'Ce prompt guide un agent IA en lecture seule sur un front existant. '
            'Il relève ce qui est réellement codé et écrit 3 fichiers JSON pour '
            'pré-remplir la conception Frontend :',
          ),
          const Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              ReverseTargetPill(
                icon: Icons.dashboard_customize_outlined,
                label: 'Écrans & zones',
              ),
              ReverseTargetPill(
                icon: Icons.edit_note_rounded,
                label: 'Formulaires',
              ),
              ReverseTargetPill(
                icon: Icons.link_rounded,
                label: 'Appels API → BFF',
              ),
              ReverseTargetPill(
                icon: Icons.alt_route_rounded,
                label: 'Navigation & guards',
              ),
            ],
          ),
          _panel(
            theme,
            child: SelectableText(
              '${normalizeReverseDesignFrontOutputDirectory(_output.text)}/\n'
              '├── index.json       (application, couverture, routes serveur & questions)\n'
              '├── screens.json     (écrans, zones, formulaires, états & appels API)\n'
              '└── navigation.json  (shells, routes, paramètres & guards)',
              style: mono,
            ),
          ),
          _fieldRow([
            _frameworkField(optional: false),
            if (_catalog.domains.isNotEmpty) _domainField(),
            if (_fronts.isNotEmpty) _applicationField(),
          ]),
          ..._scopeFields(),
          if (framework != null)
            ExpansionTile(
              key: const ValueKey('reverse-design-front-prompt-preview'),
              tilePadding: EdgeInsets.zero,
              title: Text('Aperçu du prompt ${framework.label}'),
              expandedCrossAxisAlignment: CrossAxisAlignment.start,
              children: [SelectableText(_prompt(framework), style: mono)],
            ),
        ],
      ),
    );
  }

  // --- Étape 2 ------------------------------------------------------------

  Widget _previewStep(ThemeData theme) {
    final bundle = _bundle;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        const Text(
          'Charge le dossier écrit par l’agent, vérifie ce qu’il a trouvé, puis '
          'choisis les volets à importer.',
        ),
        Row(
          spacing: 8,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('reverse-front-path'),
                controller: _path,
                decoration: const InputDecoration(
                  labelText: 'Dossier de l’audit',
                  hintText: r'C:\mon-front\reverse-design-front',
                ),
                onSubmitted: (_) => _load(),
              ),
            ),
            OutlinedButton.icon(
              onPressed: _busy ? null : () => _browse(_path),
              icon: const Icon(Icons.folder_open_rounded, size: 18),
              label: const Text('Dossier…'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('reverse-front-pick-files'),
              onPressed: _busy ? null : _pickFiles,
              icon: const Icon(Icons.upload_file_rounded, size: 18),
              label: const Text('Fichiers JSON…'),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('reverse-front-load'),
              onPressed: _busy ? null : _load,
              icon: _loading
                  ? const SizedBox.square(
                      dimension: 16,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Charger'),
            ),
          ],
        ),
        if (_loadError case final error?)
          _notice(
            theme,
            color: theme.colorScheme.error,
            icon: Icons.error_outline_rounded,
            title: 'Chargement impossible',
            lines: [error],
          ),
        if (bundle != null) ...[
          _auditSummary(theme, bundle),
          if (bundle.errors.isNotEmpty)
            _notice(
              theme,
              color: theme.colorScheme.error,
              icon: Icons.error_outline_rounded,
              title: 'À corriger avant l’import (${bundle.errors.length})',
              lines: [for (final e in bundle.errors) e.format()],
            ),
          _evidenceNotice(theme),
          if (bundle.serverRoutes.isNotEmpty)
            _notice(
              theme,
              color: theme.colorScheme.primary,
              icon: Icons.mediation_rounded,
              title:
                  'Routes serveur : BFF probable (${bundle.serverRoutes.length})',
              lines: bundle.serverRoutes,
              action: widget.onOpenWizard == null || _domainId == null
                  ? null
                  : TextButton(
                      onPressed: () => widget.onOpenWizard!(
                        'reverse_design_backend_api',
                        _domainId!,
                      ),
                      child: const Text('Importer ce BFF'),
                    ),
            ),
          Text('Volets à importer', style: _sectionStyle(theme)),
          _fieldRow([
            _sectionCard(bundle, ReverseFrontSection.screens),
            _sectionCard(bundle, ReverseFrontSection.forms),
          ]),
          _fieldRow([
            _sectionCard(bundle, ReverseFrontSection.apiCalls),
            _sectionCard(bundle, ReverseFrontSection.navigation),
          ]),
          _screenList(theme, bundle),
          if (bundle.warnings.isNotEmpty)
            _notice(
              theme,
              color: theme.colorScheme.tertiary,
              icon: Icons.warning_amber_rounded,
              title: 'Avertissements (${bundle.warnings.length})',
              lines: [for (final w in bundle.warnings) w.format()],
            ),
          if (bundle.openQuestions.isNotEmpty)
            _notice(
              theme,
              color: theme.colorScheme.tertiary,
              icon: Icons.help_outline_rounded,
              title: 'Questions ouvertes (${bundle.openQuestions.length})',
              lines: bundle.openQuestions,
            ),
          if (bundle.uncoveredAreas.isNotEmpty)
            _notice(
              theme,
              color: theme.colorScheme.outline,
              icon: Icons.visibility_off_outlined,
              title: 'Zones non couvertes (${bundle.uncoveredAreas.length})',
              lines: bundle.uncoveredAreas,
            ),
        ],
      ],
    );
  }

  TextStyle? _sectionStyle(ThemeData theme) =>
      theme.textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700);

  Widget _auditSummary(ThemeData theme, ReverseDesignFrontBundle bundle) {
    final app = bundle.application;
    return _panel(
      theme,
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
                app.kind == DomainSystemKind.mobileApp
                    ? Icons.phone_android_rounded
                    : Icons.web_rounded,
                size: 18,
                color: theme.colorScheme.primary,
              ),
              Text(app.name, style: _sectionStyle(theme)),
              for (final label in [
                app.kind.shortLabel,
                app.framework,
                bundle.revision,
              ])
                if (label.isNotEmpty)
                  Chip(
                    label: Text(label),
                    visualDensity: VisualDensity.compact,
                  ),
            ],
          ),
          Text(
            '${bundle.screens.length} écran(s) · ${bundle.apiCallsCount} '
            'appel(s) API · ${bundle.routes.length} route(s) · '
            '${bundle.guards.length} guard(s) · ${bundle.shells.length} shell(s)',
          ),
          if (bundle.summary.isNotEmpty)
            Text(
              bundle.summary,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
        ],
      ),
    );
  }

  Widget _evidenceNotice(ThemeData theme) {
    final evidence = _evidence;
    if (evidence == null) return const SizedBox.shrink();
    if (evidence.checked) {
      final ok = evidence.issues.isEmpty;
      return _notice(
        theme,
        color: ok ? Colors.green.shade700 : theme.colorScheme.error,
        icon: ok ? Icons.verified_rounded : Icons.gpp_maybe_outlined,
        title:
            'Preuves vérifiées dans le code : ${evidence.verified}/${evidence.total}',
        lines: [
          for (final i in evidence.issues)
            '${i.evidence.compactRef} : ${i.message}',
        ],
      );
    }
    return _panel(
      theme,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Text('Preuves non vérifiées', style: _sectionStyle(theme)),
          Text(evidence.note, style: theme.textTheme.bodySmall),
          Row(
            spacing: 8,
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('reverse-front-repository'),
                  controller: _repository,
                  decoration: const InputDecoration(
                    labelText: 'Dossier du code source audité',
                  ),
                  onSubmitted: (_) => _load(),
                ),
              ),
              OutlinedButton(
                onPressed: _busy || _path.text.trim().isEmpty
                    ? null
                    : () => _browse(_repository),
                child: const Text('Choisir et vérifier'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _sectionCard(
    ReverseDesignFrontBundle bundle,
    ReverseFrontSection section,
  ) {
    const shown = 6;
    final screens = [for (final s in bundle.screens) s.spec];
    final (icon, subtitle, labels) = switch (section) {
      ReverseFrontSection.screens => (
        Icons.dashboard_customize_outlined,
        '${screens.length} écran(s) · '
            '${screens.fold(0, (n, s) => n + s.slots.length)} zone(s)',
        [for (final s in screens) s.technicalName],
      ),
      ReverseFrontSection.forms => (
        Icons.edit_note_rounded,
        '${_countOf(section)} champ(s) sur '
            '${screens.where((s) => s.formFields.isNotEmpty).length} écran(s)',
        [
          for (final s in screens)
            for (final f in s.formFields) '${s.technicalName}.${f.name}',
        ],
      ),
      ReverseFrontSection.apiCalls => (
        Icons.link_rounded,
        '${bundle.apiCallsCount} appel(s) sur '
            '${screens.where((s) => s.apiCalls.isNotEmpty).length} écran(s)',
        {
          for (final s in screens)
            for (final c in s.apiCalls) c.signature,
        }.toList(),
      ),
      ReverseFrontSection.navigation => (
        Icons.alt_route_rounded,
        '${bundle.routes.length} route(s) · ${bundle.guards.length} guard(s) · '
            '${bundle.shells.length} shell(s)',
        [
          for (final g in bundle.guards) g.spec.technicalName,
          for (final r in bundle.routes) r.spec.path,
        ],
      ),
    };
    final enabled = _countOf(section) > 0;
    return ReverseImportCheckboxCard(
      checkboxKey: ValueKey('reverse-front-section-${section.name}'),
      icon: icon,
      title: '${section.index + 1}. ${section.label}',
      subtitle: subtitle,
      previewLabels: labels.take(shown).toList(),
      extraCount: labels.length > shown ? labels.length - shown : 0,
      enabled: enabled,
      value: enabled && _sections.contains(section),
      onChanged: (checked) => setState(
        () => checked ?? false
            ? _sections.add(section)
            : _sections.remove(section),
      ),
    );
  }

  /// Écrans audités, avec le point d'entrée visé par chaque appel API.
  Widget _screenList(ThemeData theme, ReverseDesignFrontBundle bundle) {
    final domain = _newDomain ? null : _domain;
    FrontendApiCallMatch? match(FrontendScreenApiCallSpec call) =>
        domain == null
        ? null
        : FrontendApiCallResolver.resolve(domain, call, catalog: _catalog);
    final query = _screenFilter.text.trim().toLowerCase();
    final screens = [
      for (final item in bundle.screens)
        if ((query.isEmpty ||
                [
                  item.spec.technicalName,
                  item.spec.name,
                  item.spec.routePath,
                  for (final c in item.spec.apiCalls) c.signature,
                ].any((t) => t.toLowerCase().contains(query))) &&
            (!_onlyPending || item.spec.apiCalls.any((c) => match(c) == null)))
          item,
    ];
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Text(
          'Écrans audités (${screens.length}/${bundle.screens.length})',
          style: _sectionStyle(theme),
        ),
        Row(
          spacing: 12,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('reverse-front-screen-filter'),
                controller: _screenFilter,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  isDense: true,
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  hintText: 'Filtrer par écran, route ou appel',
                ),
              ),
            ),
            FilterChip(
              key: const ValueKey('reverse-front-only-pending'),
              label: const Text('Appels non reliés'),
              selected: _onlyPending,
              onSelected: (v) => setState(() => _onlyPending = v),
            ),
          ],
        ),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 420),
          child: Material(
            color: theme.colorScheme.surface,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: theme.colorScheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: screens.isEmpty
                ? const Padding(
                    padding: EdgeInsets.all(16),
                    child: Text('Aucun écran ne correspond.'),
                  )
                : ListView.builder(
                    shrinkWrap: true,
                    itemCount: screens.length,
                    itemBuilder: (context, i) =>
                        _screenTile(theme, screens[i], match),
                  ),
          ),
        ),
      ],
    );
  }

  Widget _screenTile(
    ThemeData theme,
    ReverseFrontItem<FrontendScreenDesignSpec> item,
    FrontendApiCallMatch? Function(FrontendScreenApiCallSpec) match,
  ) {
    final colors = theme.colorScheme;
    final screen = item.spec;
    final linked = screen.apiCalls.where((c) => match(c) != null).length;
    final total = screen.apiCalls.length;
    return ExpansionTile(
      key: ValueKey('reverse-front-screen-${screen.technicalName}'),
      shape: const Border(),
      title: Text(screen.name, style: _sectionStyle(theme)),
      subtitle: Text(
        '${screen.technicalName}'
        '${screen.routePath.isEmpty ? '' : ' · ${screen.routePath}'}',
        style: theme.textTheme.bodySmall,
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 8,
        children: [
          Text(
            total == 0 ? 'Aucun appel API' : '$linked/$total relié(s)',
            style: theme.textTheme.labelMedium?.copyWith(
              color: linked == total
                  ? colors.onSurfaceVariant
                  : colors.tertiary,
            ),
          ),
          const Icon(Icons.unfold_more_rounded, size: 18),
        ],
      ),
      childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
      expandedCrossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final call in screen.apiCalls)
          () {
            final found = match(call);
            return ListTile(
              dense: true,
              contentPadding: EdgeInsets.zero,
              leading: Icon(
                found == null ? Icons.link_off_rounded : Icons.link_rounded,
                size: 18,
                color: found == null ? colors.tertiary : colors.primary,
              ),
              title: Text(call.signature),
              subtitle: Text(
                [
                  call.trigger.label,
                  if (call.boundContractName.isNotEmpty) call.boundContractName,
                  if (call.purpose.isNotEmpty) call.purpose,
                  found == null
                      ? 'aucun endpoint connu'
                      : (found.exact
                            ? 'relié'
                            : 'relié, préfixe différent'),
                  if (call.sourceRef.isNotEmpty) call.sourceRef,
                ].join(' · '),
              ),
            );
          }(),
        for (final (label, value) in [
          (
            'Champs',
            screen.formFields
                .map((f) => '${f.name}${f.required ? ' *' : ''}')
                .join(', '),
          ),
          ('Chargement', screen.loadingState),
          ('Vide', screen.emptyState),
          ('Erreur', screen.errorState),
          ('Preuves', item.evidenceRefs.join(', ')),
        ])
          if (value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: SelectableText(
                '$label : $value',
                style: theme.textTheme.bodySmall,
              ),
            ),
      ],
    );
  }

  // --- Étape 3 ------------------------------------------------------------

  Widget _targetStep(ThemeData theme) {
    final result = _result;
    ReverseDesignFrontImportResult? preview;
    String? problem;
    if (_bundle == null) {
      problem = 'Charge d’abord un audit à l’étape 2.';
    } else if (result == null) {
      try {
        preview = _merge();
      } on FormatException catch (error) {
        problem = error.message;
      }
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 16,
      children: [
        const Text(
          'Choisis où ranger les écrans. L’import ajoute ce qui manque et '
          'complète les champs vides, sans jamais remplacer ce que tu as saisi.',
        ),
        SegmentedButton<bool>(
          key: const ValueKey('reverse-front-domain-mode'),
          segments: [
            ButtonSegment(
              value: false,
              enabled: _catalog.domains.isNotEmpty,
              icon: const Icon(Icons.domain_rounded, size: 18),
              label: Text('Domaine existant (${_catalog.domains.length})'),
            ),
            const ButtonSegment(
              value: true,
              icon: Icon(Icons.add_circle_outline_rounded, size: 18),
              label: Text('Nouveau domaine'),
            ),
          ],
          selected: {_newDomain},
          onSelectionChanged: (s) => setState(() {
            _newDomain = s.first;
            _result = null;
          }),
        ),
        if (_newDomain)
          _fieldRow([
            TextField(
              key: const ValueKey('reverse-front-new-domain-name'),
              controller: _newDomainName,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(labelText: 'Nom du domaine'),
            ),
            TextField(
              controller: _newDomainCode,
              onChanged: (_) => setState(() {}),
              decoration: const InputDecoration(
                labelText: 'Code (facultatif)',
                hintText: 'Déduit du nom',
              ),
            ),
          ])
        else
          _fieldRow([_domainField(), _applicationField()]),
        if (widget.onOpenWizard != null)
          DropdownButtonFormField<String?>(
            key: const ValueKey('reverse-front-open-after'),
            initialValue: _openAfter,
            decoration: const InputDecoration(labelText: 'Après l’import'),
            items: const [
              DropdownMenuItem(child: Text('Rester ici et afficher le bilan')),
              DropdownMenuItem(
                value: 'front_presentation',
                child: Text('Ouvrir Écrans, Vues & Formulaires'),
              ),
              DropdownMenuItem(
                value: 'front_navigation',
                child: Text('Ouvrir Navigation, Shell & Guards'),
              ),
            ],
            onChanged: (v) => setState(() => _openAfter = v),
          ),
        if (problem != null)
          _notice(
            theme,
            color: theme.colorScheme.error,
            icon: Icons.error_outline_rounded,
            title: 'Import impossible en l’état',
            lines: [problem],
          ),
        if (preview != null) ..._outcome(theme, preview, isPreview: true),
        if (result != null) ..._outcome(theme, result, isPreview: false),
      ],
    );
  }

  List<Widget> _outcome(
    ThemeData theme,
    ReverseDesignFrontImportResult result, {
    required bool isPreview,
  }) {
    final colors = theme.colorScheme;
    return [
      Material(
        key: ValueKey('reverse-front-${isPreview ? 'preview' : 'result'}'),
        color: (isPreview ? colors.surfaceContainerHighest : colors.primaryContainer)
            .withValues(alpha: 0.4),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(
            color: isPreview ? colors.outlineVariant : colors.primary,
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 10,
            children: [
              Text(
                isPreview
                    ? 'Aperçu avant import'
                    : 'Import terminé dans « ${_domain?.name ?? ''} »',
                style: _sectionStyle(theme),
              ),
              Wrap(
                spacing: 24,
                runSpacing: 8,
                children: [
                  for (final (value, label) in [
                    (result.added, 'ajouté(s)'),
                    (result.completed, 'complété(s)'),
                    (result.linkedCalls, 'appel(s) relié(s)'),
                    (result.pendingCalls.length, 'appel(s) en attente'),
                    (result.keptDifferences.length, 'écart(s) conservé(s)'),
                  ])
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.baseline,
                      textBaseline: TextBaseline.alphabetic,
                      spacing: 6,
                      children: [
                        Text(
                          '$value',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(label, style: theme.textTheme.bodySmall),
                      ],
                    ),
                ],
              ),
              Text(
                'Applicatif : ${result.application.name}'
                '${result.applicationCreated ? ' (créé)' : ''}',
                style: theme.textTheme.bodySmall,
              ),
              if (!isPreview && widget.onOpenWizard != null)
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final (id, label, icon) in const [
                      (
                        'front_presentation',
                        'Écrans, Vues & Formulaires',
                        Icons.dashboard_customize_outlined,
                      ),
                      (
                        'front_navigation',
                        'Navigation & Guards',
                        Icons.alt_route_rounded,
                      ),
                      (
                        'reverse_design_backend_api',
                        'Importer le BFF',
                        Icons.mediation_rounded,
                      ),
                    ])
                      ActionChip(
                        avatar: Icon(icon, size: 16),
                        label: Text(label),
                        onPressed: () =>
                            widget.onOpenWizard!(id, result.domainId),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
      if (result.keptDifferences.isNotEmpty)
        _notice(
          theme,
          color: colors.tertiary,
          icon: Icons.compare_arrows_rounded,
          title:
              'Valeurs du Design conservées (${result.keptDifferences.length})',
          lines: [for (final d in result.keptDifferences) d.format()],
        ),
      if (result.pendingCalls.isNotEmpty)
        _notice(
          theme,
          color: colors.tertiary,
          icon: Icons.link_off_rounded,
          title:
              'Appels en attente de leur BFF (${result.pendingCalls.length})',
          lines: result.pendingCalls,
        ),
    ];
  }

  // --- Petites briques ----------------------------------------------------

  Widget _panel(ThemeData theme, {required Widget child}) => Container(
    padding: const EdgeInsets.all(14),
    decoration: BoxDecoration(
      color: theme.colorScheme.surfaceContainerHighest.withValues(alpha: 0.4),
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: theme.colorScheme.outlineVariant),
    ),
    child: child,
  );

  /// Encart coloré : les 5 premières lignes, puis le reste à la demande.
  Widget _notice(
    ThemeData theme, {
    required Color color,
    required IconData icon,
    required String title,
    required List<String> lines,
    Widget? action,
  }) {
    const shown = 5;
    final style = theme.textTheme.bodySmall;
    String bullets(Iterable<String> items) => items.map((l) => '• $l').join('\n');
    return Material(
      color: color.withValues(alpha: 0.08),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: color.withValues(alpha: 0.4)),
      ),
      clipBehavior: Clip.antiAlias,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(14, 8, 8, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              spacing: 8,
              children: [
                Icon(icon, size: 18, color: color),
                Expanded(child: Text(title, style: _sectionStyle(theme))),
                ?action,
                if (lines.isNotEmpty)
                  IconButton(
                    tooltip: 'Copier la liste',
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.copy_all_rounded, size: 16),
                    onPressed: () => _copy(
                      '$title\n${bullets(lines)}',
                      'Liste copiée.',
                    ),
                  )
                else
                  const SizedBox(height: 32),
              ],
            ),
            if (lines.isNotEmpty)
              SelectableText(bullets(lines.take(shown)), style: style),
            if (lines.length > shown)
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                shape: const Border(),
                dense: true,
                title: Text('Voir les ${lines.length - shown} autres', style: style),
                expandedCrossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SelectableText(bullets(lines.skip(shown)), style: style),
                ],
              ),
          ],
        ),
      ),
    );
  }
}

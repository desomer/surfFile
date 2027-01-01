/// Page Design « Écrans, Vues & Formulaires » ([FrontendScreensViewsView]) :
/// fil d'Ariane par domaine, filtre d'applicatif Front, promotion depuis Spec UX,
/// chat IA Architecte Frontend et inspecteur maître-détail en 4 sous-onglets
/// (`Composition & Zones`, `Formulaires & Règles`, `4 États & Responsive`,
/// `Maquettes & Figma`).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../ai/frontend_design_ai.dart';
import '../../../models/contract_stage.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/domain_inbound_endpoints.dart';
import '../../../models/frontend_design_spec.dart';
import '../../../models/ux/ux_screen_spec.dart';
import '../../../services/figma_frame_reader.dart';
import '../../../services/figma_token_store.dart';
import '../../../services/frontend_api_call_resolver.dart';
import '../../../services/spec_forge_controller.dart';
import '../../spec_chat_focus.dart';
import '../../build/build_application_selector.dart'
    show iconForDomainSystemKind;
import '../../spec_split_handle.dart';
import '../contract_entry_view.dart'
    show ContractPhaseStatusStrip, contractStatusColor;
import '../design_domain_breadcrumb.dart';
import '../iteration_snapshot_dialogs.dart';
import 'figma_and_mockups_section.dart';
import 'figma_frame_preview.dart';
import 'frontend_design_chat_pane.dart';

typedef _FigmaFrameScope = ({
  String workspacePath,
  String domainId,
  String? applicationId,
  String screenId,
  String fileKey,
  String nodeId,
});

final RegExp _asciiScreenIdPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _semVerScreenPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
);

String _suggestScreenTechnicalName(String rawLabel) {
  final cleaned = rawLabel
      .replaceAll(RegExp(r'[àáâãäå]', caseSensitive: false), 'a')
      .replaceAll(RegExp(r'[èéêë]', caseSensitive: false), 'e')
      .replaceAll(RegExp(r'[ìíîï]', caseSensitive: false), 'i')
      .replaceAll(RegExp(r'[òóôõö]', caseSensitive: false), 'o')
      .replaceAll(RegExp(r'[ùúûü]', caseSensitive: false), 'u')
      .replaceAll(RegExp(r'[ç]', caseSensitive: false), 'c');
  final parts = cleaned
      .split(RegExp(r'[^A-Za-z0-9]+'))
      .where((p) => p.isNotEmpty)
      .toList(growable: false);
  if (parts.isEmpty) return 'MainViewScreen';
  var pascal = parts
      .map(
        (p) => p.length == 1
            ? p.toUpperCase()
            : '${p[0].toUpperCase()}${p.substring(1)}',
      )
      .join();
  if (RegExp(r'^[0-9]').hasMatch(pascal)) {
    pascal = 'View$pascal';
  }
  if (!pascal.toLowerCase().endsWith('screen') &&
      !pascal.toLowerCase().endsWith('view') &&
      !pascal.toLowerCase().endsWith('page')) {
    pascal = '${pascal}Screen';
  }
  return pascal;
}

const List<String> _standardFormControlTypes = <String>[
  'text',
  'number',
  'email',
  'password',
  'select',
  'multiselect',
  'date',
  'checkbox',
  'switch',
  'textarea',
  'file',
];

/// Atelier complet de conception technique des écrans, vues, zones de layout,
/// formulaires, 4 états visuels et maquettes Figma d'un domaine fonctionnel.
class FrontendScreensViewsView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const FrontendScreensViewsView({
    required this.controller,
    this.onBack,
    this.onManageDomains,
    this.initialDomainId,
    this.initialScreenId,
    this.onDomainChanged,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.urlLauncher,
    this.figmaFrameReader = const FigmaFrameReader(),
    super.key,
  });

  /// Contrôleur principal portant le catalogue des domaines et le projet actif.
  final SpecForgeController controller;

  /// Callback optionnel de retour à la rubrique du menu.
  final VoidCallback? onBack;

  /// Callback optionnel ouvrant la gestion des domaines.
  final VoidCallback? onManageDomains;

  /// Identifiant optionnel du domaine présélectionné à l'ouverture.
  final String? initialDomainId;

  /// Écran optionnel sélectionné à l'ouverture.
  final String? initialScreenId;

  /// Callback notifiant le parent d'un changement de domaine actif.
  final ValueChanged<String?>? onDomainChanged;

  /// Sélecteur optionnel de fichiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers injectable pour les tests.
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Prédicat optionnel indiquant la présence d'un média dans le presse-papiers.
  final bool Function()? hasClipboardMedia;

  /// Lecteur optionnel d'images du presse-papiers lors d'un `Ctrl+V`.
  final Future<List<VibeChatAttachment>> Function()? pasteClipboardMedia;

  /// Lanceur d'URL externe injectable pour tester l'ouverture des liens Figma.
  final ExternalUrlLauncher? urlLauncher;

  /// Lecteur de la frame liée, utilisé uniquement sur demande.
  final FigmaFrameReader figmaFrameReader;

  @override
  State<FrontendScreensViewsView> createState() =>
      _FrontendScreensViewsViewState();
}

class _FrontendScreensViewsViewState extends State<FrontendScreensViewsView>
    with SingleTickerProviderStateMixin {
  static const double _defaultChatFraction = 0.34;

  final GlobalKey _splitKey = GlobalKey();
  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;

  final GlobalKey _screenListSplitKey = GlobalKey();
  double? _screenListFraction;
  double _screenListDragOffset = SpecSplitHandle.width / 2;

  late final TabController _subTabController;

  String? _selectedDomainId;
  String? _targetApplicationId;
  String _searchQuery = '';
  String? _selectedScreenId;
  ({_FigmaFrameScope scope, VibeChatAttachment attachment})? _figmaDraft;

  // Contrôleurs de l'onglet « 4 États & Responsive » synchronisés sur l'écran sélectionné
  final TextEditingController _loadingStateCtrl = TextEditingController();
  final TextEditingController _emptyStateCtrl = TextEditingController();
  final TextEditingController _errorStateCtrl = TextEditingController();
  final TextEditingController _responsiveNotesCtrl = TextEditingController();
  String? _syncedScreenId;
  String? _syncedStatesSignature;

  @override
  void initState() {
    super.initState();
    _selectedDomainId =
        widget.initialDomainId ??
        widget.controller.activeDesignDomainId ??
        widget.controller.domainCatalog.domains.firstOrNull?.id;
    _selectedScreenId = widget.initialScreenId;
    _subTabController = TabController(length: 4, vsync: this);
  }

  @override
  void didUpdateWidget(FrontendScreensViewsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _selectedDomainId = widget.initialDomainId;
    }
  }

  @override
  void dispose() {
    _subTabController.dispose();
    _loadingStateCtrl.dispose();
    _emptyStateCtrl.dispose();
    _errorStateCtrl.dispose();
    _responsiveNotesCtrl.dispose();
    super.dispose();
  }

  FunctionalDomain? _resolveSelectedDomain(DomainCatalog catalog) {
    final domains = catalog.domains;
    if (domains.isEmpty) return null;
    final effectiveId =
        _selectedDomainId ?? widget.controller.activeDesignDomainId;
    return domains.where((d) => d.id == effectiveId).firstOrNull ??
        domains.first;
  }

  List<Microservice> _frontApplicationsFor(
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) => catalog.microservices
      .where((s) => s.domainId == domain.id && s.kind.isFrontend)
      .toList(growable: false);

  String? _effectiveTargetAppId(
    FunctionalDomain? domain,
    List<Microservice> frontApps,
  ) {
    final candidate =
        _targetApplicationId ??
        widget.controller.activeDesignFrontendServiceIdFor(domain?.id);
    return frontApps.any((a) => a.id == candidate) ? candidate : null;
  }

  void _syncStatesControllersIfNeeded(FrontendScreenDesignSpec? screen) {
    if (screen == null) {
      _syncedScreenId = null;
      _syncedStatesSignature = null;
      return;
    }
    final signature =
        '${screen.loadingState}\x00${screen.emptyState}\x00${screen.errorState}\x00${screen.responsiveNotes}';
    if (_syncedScreenId == screen.id && _syncedStatesSignature == signature) {
      return;
    }
    _syncedScreenId = screen.id;
    _syncedStatesSignature = signature;
    _loadingStateCtrl.text = screen.loadingState;
    _emptyStateCtrl.text = screen.emptyState;
    _errorStateCtrl.text = screen.errorState;
    _responsiveNotesCtrl.text = screen.responsiveNotes;
  }

  void _selectDomain(FunctionalDomain domain) {
    if (domain.id == _selectedDomainId &&
        widget.controller.activeDesignDomainId == domain.id) {
      return;
    }
    setState(() {
      _selectedDomainId = domain.id;
      _targetApplicationId = null;
      _selectedScreenId = null;
    });
    widget.controller.setActiveDesignDomainId(domain.id);
    widget.onDomainChanged?.call(domain.id);
  }

  Future<void> _promoteFromUx(
    FunctionalDomain domain,
    String? targetAppId,
  ) async {
    try {
      final result = await widget.controller.promoteActiveUxToFrontendDesign(
        domainId: domain.id,
        targetApplicationId: targetAppId,
      );
      if (result == null || !mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(result.summary),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Object catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              error is FormatException ? error.message : '$error',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  Future<void> _cycleScreenStage(
    String domainId,
    FrontendScreenDesignSpec screen,
    ContractStage stage,
  ) async {
    final nextStates = Map<ContractStage, ContractStatus>.from(screen.states)
      ..[stage] = nextContractStatus(screen.states[stage]);
    await widget.controller.upsertFrontendScreen(
      domainId,
      screen.copyWith(states: nextStates),
    );
  }

  Future<void> _saveStatesAndResponsive(
    String domainId,
    FrontendScreenDesignSpec screen,
  ) async {
    final updated = screen.copyWith(
      loadingState: _loadingStateCtrl.text.trim(),
      emptyState: _emptyStateCtrl.text.trim(),
      errorState: _errorStateCtrl.text.trim(),
      responsiveNotes: _responsiveNotesCtrl.text.trim(),
    );
    await widget.controller.upsertFrontendScreen(domainId, updated);
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        const SnackBar(
          content: Text('États visuels et notes responsive enregistrés.'),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openScreenMetadataDialog({
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    FrontendScreenDesignSpec? existing,
    String? defaultAppId,
  }) async {
    final nextNumber = spec.screens.length + 1;
    final defaultCode =
        'SCR-${nextNumber.toString().padLeft(3, '0')}';
    final codeCtrl = TextEditingController(
      text: existing?.code ?? defaultCode,
    );
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final techCtrl = TextEditingController(text: existing?.technicalName ?? '');
    final routeCtrl = TextEditingController(text: existing?.routePath ?? '/');
    final versionCtrl = TextEditingController(
      text: existing?.version ?? '0.1.0',
    );
    var pattern = existing?.pattern ?? UxScreenPattern.masterDetail;
    var appId = existing != null
        ? (frontApps.any((a) => a.id == existing.applicationId)
              ? existing.applicationId
              : null)
        : defaultAppId;
    var techManuallyEdited = existing != null;
    String? dialogError;

    final saved = await showDialog<FrontendScreenDesignSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          codeCtrl,
          nameCtrl,
          techCtrl,
          routeCtrl,
          versionCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
          title: Text(
            existing == null
                ? 'Nouvel écran Frontend'
                : 'Modifier ${existing.technicalName}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (dialogError != null)
                    Text(
                      dialogError!,
                      style: TextStyle(
                        color: Theme.of(dialogCtx).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Row(
                    spacing: 12,
                    children: [
                      SizedBox(
                        width: 130,
                        child: TextField(
                          key: const ValueKey('front-screen-dialog-code'),
                          controller: codeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Code écran',
                            hintText: 'SCR-001',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-dialog-name'),
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Intitulé métier *',
                            hintText: 'ex. Explorateur des commandes',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (value) {
                            if (!techManuallyEdited) {
                              techCtrl.text = _suggestScreenTechnicalName(
                                value,
                              );
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-dialog-tech-name'),
                          controller: techCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom technique (PascalCase) *',
                            hintText: 'ex. OrdersExplorerScreen',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          onChanged: (_) => techManuallyEdited = true,
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-dialog-route'),
                          controller: routeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Chemin de route (/…)',
                            hintText: '/orders',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<UxScreenPattern>(
                          key: const ValueKey('front-screen-dialog-pattern'),
                          isExpanded: true,
                          initialValue: pattern,
                          decoration: const InputDecoration(
                            labelText: 'Pattern spatial',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final item in UxScreenPattern.values)
                              DropdownMenuItem<UxScreenPattern>(
                                value: item,
                                child: Text(item.label),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setLocal(() => pattern = value);
                            }
                          },
                        ),
                      ),
                      SizedBox(
                        width: 140,
                        child: TextField(
                          key: const ValueKey('front-screen-dialog-version'),
                          controller: versionCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Version (x.y.z)',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (frontApps.isNotEmpty)
                    DropdownButtonFormField<String?>(
                      key: const ValueKey('front-screen-dialog-app-scope'),
                      isExpanded: true,
                      initialValue: appId,
                      decoration: const InputDecoration(
                        labelText: 'Applicatif Front cible',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Tous les fronts (Partagé)'),
                        ),
                        for (final app in frontApps)
                          DropdownMenuItem<String?>(
                            value: app.id,
                            child: Text('${app.name} (${app.kind.shortLabel})'),
                          ),
                      ],
                      onChanged: (value) => setLocal(() => appId = value),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('front-screen-dialog-save-btn'),
              onPressed: () {
                final cleanName = nameCtrl.text.trim();
                final cleanTech = techCtrl.text.trim();
                final cleanVer = versionCtrl.text.trim().isEmpty
                    ? '0.1.0'
                    : versionCtrl.text.trim();
                if (cleanName.isEmpty) {
                  setLocal(
                    () => dialogError = 'L’intitulé de l’écran est obligatoire.',
                  );
                  return;
                }
                if (!_asciiScreenIdPattern.hasMatch(cleanTech)) {
                  setLocal(
                    () => dialogError =
                        'Le nom technique doit être un identifiant ASCII valide (ex. OrdersScreen).',
                  );
                  return;
                }
                if (!_semVerScreenPattern.hasMatch(cleanVer)) {
                  setLocal(
                    () => dialogError =
                        'La version doit suivre le format sémantique x.y.z.',
                  );
                  return;
                }
                final duplicate = spec.screens.any(
                  (s) =>
                      s.id != existing?.id &&
                      s.applicationId == appId &&
                      s.technicalName.toLowerCase() == cleanTech.toLowerCase(),
                );
                if (duplicate) {
                  setLocal(
                    () => dialogError =
                        'Un écran « $cleanTech » existe déjà pour cette portée applicative.',
                  );
                  return;
                }
                final next = (existing ??
                        FrontendScreenDesignSpec(
                          id: 'fscr_${shortid.generate()}',
                          technicalName: cleanTech,
                          name: cleanName,
                        ))
                    .copyWith(
                      code: codeCtrl.text.trim(),
                      technicalName: cleanTech,
                      name: cleanName,
                      routePath: FrontendScreenDesignSpec.normalizeRoutePath(
                        routeCtrl.text,
                      ),
                      pattern: pattern,
                      applicationId: appId,
                      clearApplicationId: appId == null,
                      version: cleanVer,
                    );
                Navigator.of(dialogCtx).pop(next);
              },
              child: Text(existing == null ? 'Créer' : 'Enregistrer'),
            ),
          ],
        ),
        ),
      ),
    );

    if (saved == null || !mounted) return;
    await widget.controller.upsertFrontendScreen(domain.id, saved);
    if (mounted) {
      setState(() => _selectedScreenId = saved.id);
    }
  }

  Future<void> _openSlotEditorDialog({
    required String domainId,
    required FrontendDesignSpec spec,
    required FrontendScreenDesignSpec screen,
    FrontendScreenSlotSpec? existing,
  }) async {
    final availableComponents = spec.componentsForApplication(
      screen.applicationId,
    );
    final titleCtrl = TextEditingController(text: existing?.title ?? '');
    final contractCtrl = TextEditingController(
      text: existing?.boundContractName ?? '',
    );
    final testKeyCtrl = TextEditingController(text: existing?.testKey ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    var zone = existing?.zone ?? UxLayoutZoneName.center;
    var componentId =
        availableComponents.any((c) => c.id == existing?.componentId)
        ? existing?.componentId
        : null;
    String? dialogError;

    final saved = await showDialog<FrontendScreenSlotSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          titleCtrl,
          contractCtrl,
          testKeyCtrl,
          notesCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
          title: Text(
            existing == null
                ? 'Ajouter un emplacement (slot)'
                : 'Modifier le slot « ${existing.title} »',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (dialogError != null)
                    Text(
                      dialogError!,
                      style: TextStyle(
                        color: Theme.of(dialogCtx).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Row(
                    spacing: 12,
                    children: [
                      SizedBox(
                        width: 170,
                        child: DropdownButtonFormField<UxLayoutZoneName>(
                          key: const ValueKey('front-screen-slot-zone-field'),
                          isExpanded: true,
                          initialValue: zone,
                          decoration: const InputDecoration(
                            labelText: 'Zone de layout',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final z in UxLayoutZoneName.values)
                              DropdownMenuItem<UxLayoutZoneName>(
                                value: z,
                                child: Text('${z.label} (${z.name})'),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setLocal(() => zone = value);
                            }
                          },
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-slot-title-field'),
                          controller: titleCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Titre de la section *',
                            hintText: 'ex. Tableau filtrable des commandes',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('front-screen-slot-component-field'),
                    isExpanded: true,
                    initialValue: componentId,
                    decoration: const InputDecoration(
                      labelText: 'Composant UI lié (Design System)',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Aucun composant lié'),
                      ),
                      for (final comp in availableComponents)
                        DropdownMenuItem<String?>(
                          value: comp.id,
                          child: Text(
                            '${comp.technicalName} — ${comp.name} (${comp.atomicLevel.label})',
                          ),
                        ),
                    ],
                    onChanged: (value) => setLocal(() => componentId = value),
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey(
                            'front-screen-slot-contract-field',
                          ),
                          controller: contractCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Contrat / DTO / ReadModel lié',
                            hintText: 'ex. OrderSummaryViewModel',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey(
                            'front-screen-slot-testkey-field',
                          ),
                          controller: testKeyCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Clé de test (testKey)',
                            hintText: 'ex. orders-screen-table-slot',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    key: const ValueKey('front-screen-slot-notes-field'),
                    controller: notesCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Notes d’agencement & comportement',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('front-screen-slot-save-btn'),
              onPressed: () {
                final cleanTitle = titleCtrl.text.trim();
                if (cleanTitle.isEmpty) {
                  setLocal(
                    () => dialogError = 'Le titre du slot est obligatoire.',
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(
                  FrontendScreenSlotSpec(
                    id: existing?.id ?? 'fslot_${shortid.generate()}',
                    zone: zone,
                    title: cleanTitle,
                    componentId: componentId,
                    boundContractName: contractCtrl.text.trim(),
                    testKey: testKeyCtrl.text.trim(),
                    notes: notesCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
        ),
      ),
    );

    if (saved == null || !mounted) return;
    final nextSlots = List<FrontendScreenSlotSpec>.from(screen.slots);
    final idx = nextSlots.indexWhere((s) => s.id == saved.id);
    if (idx >= 0) {
      nextSlots[idx] = saved;
    } else {
      nextSlots.add(saved);
    }
    await widget.controller.upsertFrontendScreen(
      domainId,
      screen.copyWith(slots: nextSlots),
    );
  }

  Future<void> _openFormFieldEditorDialog({
    required String domainId,
    required DomainCatalog catalog,
    required FrontendScreenDesignSpec screen,
    FrontendFormFieldSpec? existing,
    int? editIndex,
  }) async {
    final availableVos = catalog.resolvedValueObjectsForDomain(domainId);
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final labelCtrl = TextEditingController(text: existing?.label ?? '');
    final ruleCtrl = TextEditingController(
      text: existing?.validationRule ?? '',
    );
    final ruleCodeCtrl = TextEditingController(
      text: existing?.linkedRuleCode ?? '',
    );
    final voCtrl = TextEditingController(
      text: existing?.linkedValueObjectName ?? '',
    );
    final initialControl = existing?.controlType ?? 'text';
    final controlOptions = <String>{
      ..._standardFormControlTypes,
      if (initialControl.trim().isNotEmpty) initialControl.trim(),
    }.toList(growable: false);
    var controlType = controlOptions.contains(initialControl)
        ? initialControl
        : 'text';
    var isRequired = existing?.required ?? false;
    String? dialogError;

    final saved = await showDialog<FrontendFormFieldSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          labelCtrl,
          ruleCtrl,
          ruleCodeCtrl,
          voCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
          title: Text(
            existing == null
                ? 'Ajouter un champ de formulaire'
                : 'Modifier le champ ${existing.name}',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  if (dialogError != null)
                    Text(
                      dialogError!,
                      style: TextStyle(
                        color: Theme.of(dialogCtx).colorScheme.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-field-name-input'),
                          controller: nameCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Nom technique *',
                            hintText: 'ex. customerEmail',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-field-label-input'),
                          controller: labelCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Libellé affiché *',
                            hintText: 'ex. Adresse e-mail client',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: DropdownButtonFormField<String>(
                          key: const ValueKey(
                            'front-screen-field-control-input',
                          ),
                          isExpanded: true,
                          initialValue: controlType,
                          decoration: const InputDecoration(
                            labelText: 'Type de contrôle',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                          items: [
                            for (final option in controlOptions)
                              DropdownMenuItem<String>(
                                value: option,
                                child: Text(option),
                              ),
                          ],
                          onChanged: (value) {
                            if (value != null) {
                              setLocal(() => controlType = value);
                            }
                          },
                        ),
                      ),
                      Expanded(
                        child: CheckboxListTile(
                          key: const ValueKey(
                            'front-screen-field-required-input',
                          ),
                          dense: true,
                          contentPadding: EdgeInsets.zero,
                          value: isRequired,
                          title: const Text('Champ obligatoire'),
                          onChanged: (v) =>
                              setLocal(() => isRequired = v == true),
                        ),
                      ),
                    ],
                  ),
                  TextField(
                    key: const ValueKey('front-screen-field-validation-input'),
                    controller: ruleCtrl,
                    maxLines: 2,
                    decoration: const InputDecoration(
                      labelText: 'Règle de validation côté client',
                      hintText:
                          'ex. Format RFC 5322, max 254 caractères, message immédiat au blur',
                      isDense: true,
                      border: OutlineInputBorder(),
                    ),
                  ),
                  Row(
                    spacing: 12,
                    children: [
                      Expanded(
                        child: TextField(
                          key: const ValueKey(
                            'front-screen-field-rulecode-input',
                          ),
                          controller: ruleCodeCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Code règle métier (RG-xxx)',
                            hintText: 'ex. RG-004',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                      Expanded(
                        child: TextField(
                          key: const ValueKey('front-screen-field-vo-input'),
                          controller: voCtrl,
                          decoration: const InputDecoration(
                            labelText: 'Value Object lié',
                            hintText: 'ex. EmailAddress',
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                  if (availableVos.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final vo in availableVos.take(8))
                          ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(vo.spec.technicalName),
                            onPressed: () => setLocal(
                              () => voCtrl.text = vo.spec.technicalName,
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('front-screen-field-save-btn'),
              onPressed: () {
                final cleanName = nameCtrl.text.trim();
                final cleanLabel = labelCtrl.text.trim();
                if (cleanName.isEmpty || cleanLabel.isEmpty) {
                  setLocal(
                    () => dialogError =
                        'Le nom technique et le libellé du champ sont obligatoires.',
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(
                  FrontendFormFieldSpec(
                    name: cleanName,
                    label: cleanLabel,
                    controlType: controlType,
                    required: isRequired,
                    validationRule: ruleCtrl.text.trim(),
                    linkedRuleCode: ruleCodeCtrl.text.trim(),
                    linkedValueObjectName: voCtrl.text.trim(),
                  ),
                );
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
        ),
      ),
    );

    if (saved == null || !mounted) return;
    final nextFields = List<FrontendFormFieldSpec>.from(screen.formFields);
    if (editIndex != null && editIndex >= 0 && editIndex < nextFields.length) {
      nextFields[editIndex] = saved;
    } else {
      nextFields.add(saved);
    }
    await widget.controller.upsertFrontendScreen(
      domainId,
      screen.copyWith(formFields: nextFields),
    );
  }

  Future<void> _confirmDeleteScreen(
    String domainId,
    FrontendScreenDesignSpec screen,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Supprimer ${screen.technicalName} ?'),
        content: Text(
          'L’écran « ${screen.name} » (${screen.routePath}) ainsi que ses slots et règles de formulaire seront retirés de la conception Frontend.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('front-screen-delete-confirm-btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteFrontendScreen(domainId, screen.id);
    if (mounted && _selectedScreenId == screen.id) {
      setState(() => _selectedScreenId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final catalog = widget.controller.domainCatalog;
        final domains = catalog.domains;
        final selectedDomain = _resolveSelectedDomain(catalog);
        final frontApps = selectedDomain == null
            ? const <Microservice>[]
            : _frontApplicationsFor(catalog, selectedDomain);
        final effectiveAppId = _effectiveTargetAppId(selectedDomain, frontApps);
        final selectedFrontApp = effectiveAppId == null
            ? null
            : frontApps.where((a) => a.id == effectiveAppId).firstOrNull;
        final canPromoteUx =
            selectedDomain != null &&
            widget.controller.project != null &&
            widget.controller.project!.uxSpec.hasContent;

        return Column(
          key: const ValueKey('frontend-screens-views-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            DesignDomainBreadcrumbBar(
              domains: domains,
              selectedDomain: selectedDomain,
              onDomainSelected: _selectDomain,
              segments: [
                if (selectedDomain != null && frontApps.isNotEmpty)
                  buildDesignServiceBreadcrumbSegment(
                    crumbKey: const ValueKey('frontend-app-scope-selector'),
                    optionKeyPrefix: 'frontend-app-scope-option',
                    services: frontApps,
                    selectedService: selectedFrontApp,
                    globalLabel: 'Tous les fronts',
                    globalTooltip:
                        'Afficher et rattacher les écrans partagés sur tous les fronts du domaine applicatif',
                    tooltip: 'Choisir l’applicatif Frontend associé',
                    onServiceSelected: (nextAppId) {
                      setState(() {
                        _targetApplicationId = nextAppId;
                        _selectedScreenId = null;
                      });
                      widget.controller.setActiveDesignFrontendServiceId(
                        selectedDomain.id,
                        nextAppId,
                      );
                    },
                  ),
                const DesignBreadcrumbSegment(
                  key: ValueKey('front-screens-crumb'),
                  label: 'Écrans, Vues & Formulaires',
                  icon: Icons.dashboard_customize_outlined,
                ),
              ],
              trailing: selectedDomain == null
                  ? null
                  : FilledButton.tonalIcon(
                      key: const ValueKey('front-screens-promote-ux-btn'),
                      style: FilledButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        minimumSize: const Size(0, 30),
                        tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      ),
                      onPressed: canPromoteUx
                          ? () => _promoteFromUx(selectedDomain, effectiveAppId)
                          : null,
                      icon: const Icon(Icons.auto_fix_high_outlined, size: 15),
                      label: const Text('Importer depuis Spec UX'),
                    ),
            ),
            if (selectedDomain != null)
              DomainIterationSnapshotBar(
                controller: widget.controller,
                domain: selectedDomain,
                compact: true,
              ),
            Expanded(
              child: selectedDomain == null
                  ? _buildEmptyDomainState(context)
                  : SpecChatFocusScope(
                      scopeId: (selectedDomain.id, effectiveAppId),
                      items: {
                        for (final screen in widget.controller
                            .frontendDesignForDomain(selectedDomain.id)
                            .screensForApplication(effectiveAppId))
                          screen.id: screen.code.isEmpty
                              ? screen.name
                              : '${screen.code} · ${screen.name}',
                      },
                      child: _buildSplitWorkspace(
                        context,
                        catalog: catalog,
                        domain: selectedDomain,
                        frontApps: frontApps,
                        effectiveAppId: effectiveAppId,
                      ),
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildEmptyDomainState(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          spacing: 12,
          children: [
            Text(
              'Ajoutez un domaine applicatif pour commencer.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium,
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('front-screens-manage-domains-btn'),
              onPressed: () => widget.onManageDomains?.call(),
              icon: const Icon(Icons.domain),
              label: const Text('Gestion des domaines applicatifs'),
            ),
          ],
        ),
      ),
    );
  }

  List<FrontendScreenDesignSpec> _filteredScreens(
    FrontendDesignSpec spec,
    String? effectiveAppId,
  ) {
    final normalizedQuery = _searchQuery.trim().toLowerCase();
    return spec.screens
        .where((screen) {
          if (!screen.matchesApplication(effectiveAppId)) return false;
          if (normalizedQuery.isEmpty) return true;
          return screen.code.toLowerCase().contains(normalizedQuery) ||
              screen.technicalName.toLowerCase().contains(normalizedQuery) ||
              screen.name.toLowerCase().contains(normalizedQuery) ||
              screen.routePath.toLowerCase().contains(normalizedQuery);
        })
        .toList(growable: false);
  }

  FrontendScreenDesignSpec? _resolveSelectedScreen(
    FrontendDesignSpec spec,
    String? effectiveAppId,
  ) {
    final filtered = _filteredScreens(spec, effectiveAppId);
    return filtered.where((s) => s.id == _selectedScreenId).firstOrNull ??
        filtered.firstOrNull;
  }

  _FigmaFrameScope? _figmaFrameScope(
    String domainId,
    String? applicationId,
    FrontendScreenDesignSpec? screen,
  ) {
    final reference = screen?.figmaRef;
    if (screen == null ||
        reference == null ||
        !FigmaFrameReader.hasNode(reference)) {
      return null;
    }
    return (
      workspacePath: widget.controller.workspaceDirectory.path,
      domainId: domainId,
      applicationId: applicationId,
      screenId: screen.id,
      fileKey: reference.fileKey,
      nodeId: reference.nodeId,
    );
  }

  Widget _buildSplitWorkspace(
    BuildContext context, {
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final colors = Theme.of(context).colorScheme;
    final spec = widget.controller.frontendDesignForDomain(domain.id);
    final focusedScreen = _resolveSelectedScreen(spec, effectiveAppId);
    final figmaDraft = _figmaDraft;
    final figmaAttachment =
        figmaDraft != null &&
            figmaDraft.scope ==
                _figmaFrameScope(domain.id, effectiveAppId, focusedScreen)
        ? figmaDraft.attachment
        : null;
    final chatPane = FrontendDesignChatPane(
      key: ValueKey('front-screens-chat-${domain.id}'),
      controller: widget.controller,
      domain: domain,
      mode: FrontendDesignWorkspaceMode.screensAndForms,
      targetApplicationId: effectiveAppId,
      focusedScreenId: focusedScreen?.id,
      draftAttachment: figmaAttachment,
      onClearDraftAttachment: () => setState(() => _figmaDraft = null),
      onCollapse: () => setState(() => _chatFraction = 0),
      pickAttachments: widget.pickAttachments,
      pasteAttachments: widget.pasteAttachments,
      hasClipboardMedia: widget.hasClipboardMedia,
      pasteClipboardMedia: widget.pasteClipboardMedia,
    );
    final rightPane = _buildMasterDetailScreensWorkspace(
      context,
      catalog: catalog,
      domain: domain,
      spec: spec,
      frontApps: frontApps,
      effectiveAppId: effectiveAppId,
    );

    if (_chatFraction <= 0) {
      return SpecChatSplitRow(
        children: [
          Container(
            key: const ValueKey('front-screens-chat-collapsed'),
            width: 38,
            color: colors.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              spacing: 8,
              children: [
                IconButton(
                  key: const ValueKey('front-screens-chat-expand'),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Afficher le chat IA',
                  onPressed: () =>
                      setState(() => _chatFraction = _defaultChatFraction),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                Icon(
                  Icons.dashboard_customize_outlined,
                  size: 16,
                  color: colors.onSurfaceVariant,
                ),
              ],
            ),
          ),
          const VerticalDivider(width: 1, thickness: 1),
          Expanded(child: rightPane),
        ],
      );
    }

    return LayoutBuilder(
      builder: (context, bounds) {
        final totalWidth = bounds.maxWidth;
        const minChat = 260.0;
        const minRight = 460.0;
        final usable = math.max(0.0, totalWidth - SpecSplitHandle.width);
        final chatWidth = (usable * _chatFraction)
            .clamp(
              math.min(minChat, usable),
              math.max(minChat, usable - minRight),
            )
            .toDouble();
        return SpecChatSplitRow(
          key: _splitKey,
          children: [
            SizedBox(width: chatWidth, child: chatPane),
            SpecSplitHandle(
              onHorizontalDragDown: (details) {
                final box =
                    _splitKey.currentContext?.findRenderObject() as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                _dragOffset = localX - chatWidth;
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitKey.currentContext?.findRenderObject() as RenderBox?;
                if (box == null || usable <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final next = ((localX - _dragOffset) / usable).clamp(
                  0.18,
                  0.55,
                );
                setState(() => _chatFraction = next);
              },
              onDoubleTap: () =>
                  setState(() => _chatFraction = _defaultChatFraction),
            ),
            Expanded(child: rightPane),
          ],
        );
      },
    );
  }

  Widget _buildMasterDetailScreensWorkspace(
    BuildContext context, {
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    final filtered = _filteredScreens(spec, effectiveAppId);

    final selectedScreen =
        filtered.where((s) => s.id == _selectedScreenId).firstOrNull ??
        filtered.firstOrNull;
    _syncStatesControllersIfNeeded(selectedScreen);

    return LayoutBuilder(
      builder: (context, bounds) {
        final usable = math.max(0.0, bounds.maxWidth - SpecSplitHandle.width);
        final minListWidth = math.min(220.0, usable * 0.30);
        final minInspectorWidth = math.min(460.0, usable * 0.65);
        final maxListWidth = usable - minInspectorWidth;
        final fraction = _screenListFraction;
        final preferredWidth = fraction == null
            ? math.min(300.0, usable * 0.33)
            : usable * fraction;
        final listWidth = preferredWidth
            .clamp(minListWidth, maxListWidth)
            .toDouble();
        return Row(
          key: _screenListSplitKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              width: listWidth,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 8,
                      children: [
                        FilledButton.icon(
                          key: const ValueKey('front-screens-add-btn'),
                          onPressed: () => _openScreenMetadataDialog(
                            domain: domain,
                            spec: spec,
                            frontApps: frontApps,
                            defaultAppId: effectiveAppId,
                          ),
                          icon: const Icon(Icons.add_rounded, size: 18),
                          label: const Text('Nouvel écran'),
                        ),
                        TextField(
                          key: const ValueKey('front-screens-search-field'),
                          onChanged: (value) =>
                              setState(() => _searchQuery = value),
                          decoration: const InputDecoration(
                            hintText: 'Filtrer (code, nom, route)…',
                            prefixIcon: Icon(Icons.search_rounded, size: 18),
                            isDense: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, thickness: 1),
                  Expanded(
                    child: filtered.isEmpty
                        ? Center(
                            child: Padding(
                              padding: const EdgeInsets.all(16),
                              child: Text(
                                spec.screens.isEmpty
                                    ? 'Aucun écran conçu.\nImportez la Spec UX ou créez un écran.'
                                    : 'Aucun écran ne correspond à la recherche.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ),
                          )
                        : ListView.separated(
                            padding: const EdgeInsets.all(10),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final screen = filtered[index];
                              final isSelected =
                                  screen.id == selectedScreen?.id;
                              return _buildScreenListTile(
                                context,
                                screen: screen,
                                selected: isSelected,
                                onTap: () => setState(
                                  () => _selectedScreenId = screen.id,
                                ),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            SpecSplitHandle(
              key: const ValueKey('front-screens-list-split-handle'),
              onHorizontalDragDown: (details) {
                final box =
                    _screenListSplitKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                _screenListDragOffset = localX - listWidth;
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _screenListSplitKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || usable <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final nextWidth = (localX - _screenListDragOffset).clamp(
                  minListWidth,
                  maxListWidth,
                );
                setState(() => _screenListFraction = nextWidth / usable);
              },
              onDoubleTap: () => setState(() => _screenListFraction = null),
            ),
            Expanded(
              child: selectedScreen == null
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 10,
                          children: [
                            Icon(
                              Icons.dashboard_customize_outlined,
                              size: 36,
                              color: colors.onSurfaceVariant,
                            ),
                            Text(
                              'Sélectionnez ou créez un écran pour configurer ses zones, formulaires, 4 états et maquettes.',
                              textAlign: TextAlign.center,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    )
                  : _buildScreenInspector(
                      context,
                      catalog: catalog,
                      domain: domain,
                      spec: spec,
                      screen: selectedScreen,
                      frontApps: frontApps,
                      effectiveAppId: effectiveAppId,
                    ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildScreenListTile(
    BuildContext context, {
    required FrontendScreenDesignSpec screen,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final figmaRef = screen.figmaRef;
    final readyForDev = screen.isReadyForDev;
    final readyColor = contractStatusColor(ContractStatus.done, colors);

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.55)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: readyForDev
            ? BorderSide(color: readyColor, width: 1.5)
            : BorderSide.none,
      ),
      child: InkWell(
        key: ValueKey('front-screen-item-${screen.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Row(
                spacing: 6,
                children: [
                  if (screen.code.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        screen.code,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                  Expanded(
                    child: Text(
                      screen.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  SpecChatFocusToggle(
                    key: ValueKey('front-screen-focus-${screen.id}'),
                    itemId: screen.id,
                  ),
                ],
              ),
              Text(
                screen.routePath.isEmpty ? '(sans route)' : screen.routePath,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.primary,
                  fontWeight: FontWeight.w500,
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  if (readyForDev)
                    Tooltip(
                      message:
                          'Prêt pour le développement (conception et validation terminées)',
                      child: Container(
                        key: ValueKey('front-screen-ready-badge-${screen.id}'),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: readyColor.withValues(alpha: 0.14),
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          spacing: 3,
                          children: [
                            Icon(
                              Icons.check_circle_rounded,
                              size: 11,
                              color: readyColor,
                            ),
                            Text(
                              'Prêt dev',
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                                color: readyColor,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  if (figmaRef != null && figmaRef.isNotEmpty)
                    Container(
                      key: ValueKey(
                        'front-screen-figma-badge-${screen.id}',
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: figmaSyncStatusColor(
                          figmaRef.status,
                          colors,
                        ).withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Text(
                        figmaRef.status.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w600,
                          color: figmaSyncStatusColor(figmaRef.status, colors),
                        ),
                      ),
                    ),
                  if (screen.mockups.isNotEmpty)
                    Container(
                      key: ValueKey(
                        'front-screen-mockup-badge-${screen.id}',
                      ),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 3,
                        children: [
                          Icon(
                            Icons.image_outlined,
                            size: 11,
                            color: colors.onSurfaceVariant,
                          ),
                          Text(
                            '${screen.mockups.length}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontSize: 10,
                              fontWeight: FontWeight.w700,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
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

  Widget _buildScreenInspector(
    BuildContext context, {
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required FrontendScreenDesignSpec screen,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final app = screen.applicationId == null
        ? null
        : frontApps.where((a) => a.id == screen.applicationId).firstOrNull;
    final mockupCount =
        screen.mockups.length + (screen.figmaRef?.isNotEmpty == true ? 1 : 0);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      if (screen.code.isNotEmpty)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(screen.code),
                        ),
                      Text(
                        screen.technicalName,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text('v${screen.version}'),
                      ),
                      Chip(
                        visualDensity: VisualDensity.compact,
                        label: Text(screen.pattern.label),
                      ),
                      if (app != null)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(
                            iconForDomainSystemKind(app.kind),
                            size: 14,
                          ),
                          label: Text(app.name),
                        ),
                    ],
                  ),
                  Text(
                    '${screen.name} · ${screen.routePath.isEmpty ? '(sans route)' : screen.routePath}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ContractPhaseStatusStrip(
                    keyPrefix: 'front-screen-stage-${screen.id}',
                    states: screen.states,
                    onStageTap: (stage) =>
                        _cycleScreenStage(domain.id, screen, stage),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('front-screen-edit-btn'),
                    onPressed: () => _openScreenMetadataDialog(
                      domain: domain,
                      spec: spec,
                      frontApps: frontApps,
                      existing: screen,
                    ),
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Métadonnées'),
                  ),
                  IconButton(
                    key: const ValueKey('front-screen-delete-btn'),
                    tooltip: 'Supprimer l’écran',
                    onPressed: () => _confirmDeleteScreen(domain.id, screen),
                    icon: Icon(
                      Icons.delete_outline_rounded,
                      color: colors.error,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
        Container(
          color: colors.surfaceContainerLow,
          child: TabBar(
            controller: _subTabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                key: const ValueKey('front-screen-tab-slots'),
                text: 'Composition & Zones (${screen.slots.length})',
              ),
              Tab(
                key: const ValueKey('front-screen-tab-forms'),
                text: 'Formulaires & Règles (${screen.formFields.length})',
              ),
              const Tab(
                key: ValueKey('front-screen-tab-states'),
                text: '4 États & Responsive',
              ),
              Tab(
                key: const ValueKey('front-screen-tab-mockups'),
                text: 'Maquettes & Figma ($mockupCount)',
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: TabBarView(
            controller: _subTabController,
            children: [
              _buildSlotsSubTab(
                context,
                domainId: domain.id,
                spec: spec,
                screen: screen,
              ),
              _buildFormsSubTab(
                context,
                domainId: domain.id,
                catalog: catalog,
                screen: screen,
              ),
              _buildStatesSubTab(
                context,
                domainId: domain.id,
                screen: screen,
              ),
              _buildMockupsSubTab(
                context,
                domain: domain,
                screen: screen,
                effectiveAppId: effectiveAppId,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSlotsSubTab(
    BuildContext context, {
    required String domainId,
    required FrontendDesignSpec spec,
    required FrontendScreenDesignSpec screen,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Icon(
                Icons.grid_view_rounded,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Emplacements par zone cardinale (${screen.slots.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('front-screen-add-slot-btn'),
                onPressed: () => _openSlotEditorDialog(
                  domainId: domainId,
                  spec: spec,
                  screen: screen,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Ajouter un slot'),
              ),
            ],
          ),
          if (screen.slots.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Aucun slot défini pour cet écran. Ajoutez des zones (Nord, Ouest, Centre, Est, Sud) pour relier vos composants UI et contrats BFF/DTO.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final zone in UxLayoutZoneName.values)
              for (final slot in screen.slots.where((s) => s.zone == zone))
                _buildSlotCard(
                  context,
                  domainId: domainId,
                  spec: spec,
                  screen: screen,
                  slot: slot,
                ),
          if (screen.apiCalls.isNotEmpty)
            ..._buildApiCalls(context, domainId: domainId, screen: screen),
        ],
      ),
    );
  }

  /// Appels API de l'écran, avec le point d'entrée du domaine qu'ils visent.
  List<Widget> _buildApiCalls(
    BuildContext context, {
    required String domainId,
    required FrontendScreenDesignSpec screen,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final catalog = widget.controller.domainCatalog;
    final domain = catalog.domains.where((d) => d.id == domainId).firstOrNull;
    return <Widget>[
      Text(
        'Appels API (${screen.apiCalls.length})',
        style: theme.textTheme.titleSmall?.copyWith(
          fontWeight: FontWeight.w700,
        ),
      ),
      for (final (index, call) in screen.apiCalls.indexed)
        () {
          final match = domain == null
              ? null
              : FrontendApiCallResolver.resolve(domain, call, catalog: catalog);
          final service = match == null
              ? null
              : catalog.serviceById(
                  domain!.inboundEndpoints!
                      .detailsFor(match.endpoint.id)
                      .serviceId,
                );
          final target = match == null
              ? 'Aucun point d’entrée correspondant dans ce domaine'
              : 'Relié à ${service?.name ?? 'un point d’entrée du domaine'}'
                    '${match.exact ? '' : ' (préfixe différent : ${DomainInboundEndpoints.openApiPathOf(match.endpoint)})'}';
          return ListTile(
            key: ValueKey('front-screen-api-call-$index'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              match == null ? Icons.link_off_rounded : Icons.link_rounded,
              color: match == null ? colors.error : colors.primary,
            ),
            title: Text(call.signature),
            subtitle: Text(
              [
                call.trigger.label,
                if (call.boundContractName.isNotEmpty) call.boundContractName,
                if (call.purpose.isNotEmpty) call.purpose,
                target,
              ].join(' · '),
            ),
            trailing: IconButton(
              tooltip: 'Retirer cet appel',
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color: colors.error,
              ),
              onPressed: () => unawaited(
                widget.controller.upsertFrontendScreen(
                  domainId,
                  screen.copyWith(
                    apiCalls: [
                      for (final (i, item) in screen.apiCalls.indexed)
                        if (i != index) item,
                    ],
                  ),
                ),
              ),
            ),
          );
        }(),
    ];
  }

  Widget _buildSlotCard(
    BuildContext context, {
    required String domainId,
    required FrontendDesignSpec spec,
    required FrontendScreenDesignSpec screen,
    required FrontendScreenSlotSpec slot,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final linkedComp = spec.componentById(slot.componentId);

    return Card(
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.primaryContainer,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                slot.zone.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 4,
                children: [
                  Text(
                    slot.title,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      if (linkedComp != null)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.widgets_outlined, size: 14),
                          label: Text(
                            '${linkedComp.technicalName} (${linkedComp.atomicLevel.label})',
                          ),
                        ),
                      if (slot.boundContractName.isNotEmpty)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.data_object_rounded, size: 14),
                          label: Text(slot.boundContractName),
                        ),
                      if (slot.testKey.isNotEmpty)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(Icons.key_rounded, size: 14),
                          label: Text(slot.testKey),
                        ),
                    ],
                  ),
                  if (slot.notes.isNotEmpty)
                    Text(
                      slot.notes,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            IconButton(
              key: ValueKey('front-screen-slot-edit-${slot.id}'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Modifier le slot',
              onPressed: () => _openSlotEditorDialog(
                domainId: domainId,
                spec: spec,
                screen: screen,
                existing: slot,
              ),
              icon: const Icon(Icons.edit_outlined, size: 17),
            ),
            IconButton(
              key: ValueKey('front-screen-slot-delete-${slot.id}'),
              visualDensity: VisualDensity.compact,
              tooltip: 'Supprimer le slot',
              onPressed: () {
                final nextSlots = <FrontendScreenSlotSpec>[
                  for (final item in screen.slots)
                    if (item.id != slot.id) item,
                ];
                unawaited(
                  widget.controller.upsertFrontendScreen(
                    domainId,
                    screen.copyWith(slots: nextSlots),
                  ),
                );
              },
              icon: Icon(
                Icons.delete_outline_rounded,
                size: 17,
                color: colors.error,
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildFormsSubTab(
    BuildContext context, {
    required String domainId,
    required DomainCatalog catalog,
    required FrontendScreenDesignSpec screen,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Row(
            children: [
              Icon(
                Icons.fact_check_outlined,
                size: 18,
                color: colors.primary,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Champs de saisie & Règles de validation (${screen.formFields.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('front-screen-add-field-btn'),
                onPressed: () => _openFormFieldEditorDialog(
                  domainId: domainId,
                  catalog: catalog,
                  screen: screen,
                ),
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Ajouter un champ'),
              ),
            ],
          ),
          if (screen.formFields.isEmpty)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'Aucun champ de formulaire déclaré sur cet écran.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final (index, field) in screen.formFields.indexed)
              Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Wrap(
                              spacing: 8,
                              runSpacing: 4,
                              crossAxisAlignment: WrapCrossAlignment.center,
                              children: [
                                Text(
                                  field.label,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  '(${field.name})',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.primary,
                                  ),
                                ),
                                Chip(
                                  visualDensity: VisualDensity.compact,
                                  label: Text(field.controlType),
                                ),
                                if (field.required)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 1,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.tertiaryContainer,
                                      borderRadius: BorderRadius.circular(4),
                                    ),
                                    child: Text(
                                      'Obligatoire',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            fontWeight: FontWeight.w700,
                                            color: colors.onTertiaryContainer,
                                          ),
                                    ),
                                  ),
                                if (field.linkedRuleCode.isNotEmpty)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    avatar: const Icon(
                                      Icons.rule_rounded,
                                      size: 14,
                                    ),
                                    label: Text(field.linkedRuleCode),
                                  ),
                                if (field.linkedValueObjectName.isNotEmpty)
                                  Chip(
                                    visualDensity: VisualDensity.compact,
                                    avatar: const Icon(
                                      Icons.diamond_outlined,
                                      size: 14,
                                    ),
                                    label: Text(field.linkedValueObjectName),
                                  ),
                              ],
                            ),
                            if (field.validationRule.isNotEmpty)
                              Text(
                                field.validationRule,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                          ],
                        ),
                      ),
                      IconButton(
                        key: ValueKey('front-screen-field-edit-$index'),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Modifier le champ',
                        onPressed: () => _openFormFieldEditorDialog(
                          domainId: domainId,
                          catalog: catalog,
                          screen: screen,
                          existing: field,
                          editIndex: index,
                        ),
                        icon: const Icon(Icons.edit_outlined, size: 17),
                      ),
                      IconButton(
                        key: ValueKey('front-screen-field-delete-$index'),
                        visualDensity: VisualDensity.compact,
                        tooltip: 'Supprimer le champ',
                        onPressed: () {
                          final nextFields = <FrontendFormFieldSpec>[
                            for (final (i, item) in screen.formFields.indexed)
                              if (i != index) item,
                          ];
                          unawaited(
                            widget.controller.upsertFrontendScreen(
                              domainId,
                              screen.copyWith(formFields: nextFields),
                            ),
                          );
                        },
                        icon: Icon(
                          Icons.delete_outline_rounded,
                          size: 17,
                          color: colors.error,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
        ],
      ),
    );
  }

  Widget _buildStatesSubTab(
    BuildContext context, {
    required String domainId,
    required FrontendScreenDesignSpec screen,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Card(
        elevation: 0,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(12),
          side: BorderSide(color: colors.outlineVariant),
        ),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              Row(
                children: [
                  Icon(
                    Icons.layers_outlined,
                    size: 18,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Couverture des 4 états UI & Adaptation Responsive',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'L’état nominal (data) est décrit par les slots ; précisez ici loading, empty, error et les points de rupture.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('front-screen-save-states-btn'),
                    onPressed: () =>
                        _saveStatesAndResponsive(domainId, screen),
                    icon: const Icon(Icons.save_outlined, size: 16),
                    label: const Text('Enregistrer'),
                  ),
                ],
              ),
              TextField(
                key: const ValueKey('front-screen-loading-state-field'),
                controller: _loadingStateCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'État Loading (chargement)',
                  hintText:
                      'ex. Squelettes (skeleton shimmer) sur 6 lignes sans saut de mise en page',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('front-screen-empty-state-field'),
                controller: _emptyStateCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'État Empty (aucune donnée)',
                  hintText:
                      'ex. Illustration sobre, message explicite et bouton CTA « Créer une commande »',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('front-screen-error-state-field'),
                controller: _errorStateCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'État Error (erreur technique ou métier)',
                  hintText:
                      'ex. Bannière non destructive conservant la saisie en cours + bouton Réessayer',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('front-screen-responsive-notes-field'),
                controller: _responsiveNotesCtrl,
                maxLines: 3,
                decoration: const InputDecoration(
                  labelText:
                      'Notes Responsive (Desktop >= 1200px, Tablette, Mobile)',
                  hintText:
                      'ex. Master-detail côte à côte sur Desktop ; bascule en navigation empilée < 900px',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildMockupsSubTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendScreenDesignSpec screen,
    required String? effectiveAppId,
  }) {
    final figmaScope = _figmaFrameScope(domain.id, effectiveAppId, screen);
    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          FigmaReferenceEditorCard(
            keyPrefix: 'front-screen',
            title: 'Frame Figma de l’écran',
            subtitle:
                'Associez la frame Figma correspondant à ${screen.name} (${screen.routePath}).',
            reference: screen.figmaRef,
            urlLauncher: widget.urlLauncher,
            preview: figmaScope == null
                ? const Text(
                    'Pour lire la maquette, enregistrez le lien d’une frame Figma (avec node-id).',
                  )
                : FigmaFramePreview(
                    key: ValueKey(figmaScope),
                    reference: screen.figmaRef!,
                    reader: widget.figmaFrameReader,
                    tokenStore: FigmaTokenStore(
                      widget.controller.workspaceDirectory,
                    ),
                    onAttach: (attachment) => setState(() {
                      _figmaDraft = (scope: figmaScope, attachment: attachment);
                      if (_chatFraction <= 0) {
                        _chatFraction = _defaultChatFraction;
                      }
                    }),
                  ),
            onSaved: (nextRef) => unawaited(
              widget.controller.upsertFrontendScreen(
                domain.id,
                nextRef == null
                    ? screen.copyWith(clearFigmaRef: true)
                    : screen.copyWith(figmaRef: nextRef),
              ),
            ),
          ),
          MockupSnapshotsGalleryCard(
            keyPrefix: 'front-screen',
            controller: widget.controller,
            mockups: screen.mockups,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            onMockupsChanged: (nextMockups) => unawaited(
              widget.controller.upsertFrontendScreen(
                domain.id,
                screen.copyWith(mockups: nextMockups),
              ),
            ),
            onAnalyzeWithAi: (mockups) {
              if (_chatFraction <= 0) {
                setState(() => _chatFraction = _defaultChatFraction);
              }
              unawaited(
                widget.controller.sendFrontendDesignMessage(
                  domainId: domain.id,
                  mode: FrontendDesignWorkspaceMode.screensAndForms,
                  targetApplicationId: effectiveAppId,
                  focusedScreenId: screen.id,
                  text:
                      'Analyse visuellement les maquettes de l’écran « ${screen.name} » (${screen.technicalName}) et complète sa composition par zones, ses champs de formulaire et validations, ses 4 états UI et ses notes responsive.',
                  referencedMockups: mockups,
                ),
              );
            },
          ),
        ],
      ),
    );
  }
}

/// Page Design « Design System & Composants UI » ([DesignSystemComponentsView]) :
/// fil d'Ariane par domaine, filtre d'applicatif Front, promotion depuis Spec UX,
/// chat IA Architecte Frontend et atelier à 2 onglets (`DESIGN.md, TOKENS.json & Figma`
/// et `Composants UI` Atomic Design).
library;

import 'dart:async';
import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../ai/frontend_design_ai.dart';
import '../../../models/contract_stage.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/frontend_design_spec.dart';
import '../../../services/spec_forge_controller.dart';
import '../../build/build_application_selector.dart'
    show iconForDomainSystemKind;
import '../../spec_chat_focus.dart';
import '../../spec_split_handle.dart';
import '../contract_entry_view.dart' show ContractPhaseStatusStrip;
import '../design_domain_breadcrumb.dart';
import '../iteration_snapshot_dialogs.dart';
import 'figma_and_mockups_section.dart';
import 'frontend_design_chat_pane.dart';

final RegExp _asciiTechIdPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _semVerStrictPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
);

Color _parseSwatchedHex(String rawHex, Color fallback) {
  final normalized = FrontendDesignTokensSpec.normalizeHexColor(
    rawHex,
    fallback: '',
  );
  if (normalized.length != 7 || !normalized.startsWith('#')) return fallback;
  final parsed = int.tryParse(normalized.substring(1), radix: 16);
  if (parsed == null) return fallback;
  return Color(0xFF000000 | parsed);
}

String _suggestPascalIdentifier(String rawLabel, {String fallback = 'UiWidget'}) {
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
  if (parts.isEmpty) return fallback;
  final pascal = parts
      .map(
        (p) => p.length == 1
            ? p.toUpperCase()
            : '${p[0].toUpperCase()}${p.substring(1)}',
      )
      .join();
  if (RegExp(r'^[0-9]').hasMatch(pascal)) {
    return 'Ui$pascal';
  }
  return pascal;
}

List<String> _splitCsvOrLines(String raw) => <String>[
  for (final token in raw.split(RegExp(r'[\r\n,]+')))
    if (token.trim().isNotEmpty) token.trim(),
];

enum _TokenJsonCategory {
  color('Couleur', 'ex. background, surface, error', '#F8FAFC'),
  spacing('Espacement', 'ex. xs, sm, md, lg, xl', '16px'),
  radius('Rayon (rounded)', 'ex. sm, md, lg, full', '14px'),
  typography('Typographie', 'ex. heading, body, caption', '14px / 400');

  const _TokenJsonCategory(this.label, this.keyHint, this.valueHint);

  final String label;
  final String keyHint;
  final String valueHint;
}

/// Atelier complet de conception du Design System (`DESIGN.md`, `TOKENS.json`,
/// source officielle Figma) et du catalogue de composants UI Atomic Design d'un domaine.
class DesignSystemComponentsView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const DesignSystemComponentsView({
    required this.controller,
    this.onBack,
    this.onManageDomains,
    this.initialDomainId,
    this.onDomainChanged,
    this.pickAttachments,
    this.pasteAttachments,
    this.hasClipboardMedia,
    this.pasteClipboardMedia,
    this.urlLauncher,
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

  @override
  State<DesignSystemComponentsView> createState() =>
      _DesignSystemComponentsViewState();
}

class _DesignSystemComponentsViewState extends State<DesignSystemComponentsView>
    with SingleTickerProviderStateMixin {
  static const double _defaultChatFraction = 0.34;

  final GlobalKey _splitKey = GlobalKey();
  double _chatFraction = _defaultChatFraction;
  double _dragOffset = SpecSplitHandle.width / 2;

  late final TabController _tabController;

  String? _selectedDomainId;
  String? _targetApplicationId;
  FrontendAtomicLevel? _atomicFilter;
  String _searchQuery = '';
  String? _selectedComponentId;

  // Contrôleurs d'édition de DESIGN.md (10 sections structurées + vue Markdown)
  final TextEditingController _overviewCtrl = TextEditingController();
  final TextEditingController _uxRulesCtrl = TextEditingController();
  final TextEditingController _a11yRulesCtrl = TextEditingController();
  final TextEditingController _responsiveConventionsCtrl =
      TextEditingController();
  final TextEditingController _layoutPrinciplesCtrl = TextEditingController();
  final TextEditingController _depthElevationCtrl = TextEditingController();
  final TextEditingController _interactionMotionCtrl = TextEditingController();
  final TextEditingController _dosAndDontsCtrl = TextEditingController();
  final TextEditingController _voiceMicrocopyCtrl = TextEditingController();
  final TextEditingController _knownGapsCtrl = TextEditingController();
  final TextEditingController _designMdRawCtrl = TextEditingController();
  bool _designMdRawMode = false;
  String? _designMdError;

  // Contrôleurs d'édition de TOKENS.json
  final TextEditingController _primaryHexCtrl = TextEditingController();
  final TextEditingController _secondaryHexCtrl = TextEditingController();
  final TextEditingController _neutralHexCtrl = TextEditingController();
  final TextEditingController _fontFamilyCtrl = TextEditingController();
  final TextEditingController _monoFontCtrl = TextEditingController();
  final TextEditingController _spacingCtrl = TextEditingController();
  final TextEditingController _radiusCtrl = TextEditingController();
  final TextEditingController _tokensJsonRawCtrl = TextEditingController();
  Map<String, String> _colorTokensDraft = <String, String>{};
  Map<String, String> _spacingTokensDraft = <String, String>{};
  Map<String, String> _radiusTokensDraft = <String, String>{};
  Map<String, String> _typographyTokensDraft = <String, String>{};
  bool _tokensRawMode = false;
  String? _tokensValidationError;

  String? _syncedTokensDomainId;
  FrontendDesignTokensSpec? _lastSyncedTokens;

  @override
  void initState() {
    super.initState();
    _selectedDomainId =
        widget.initialDomainId ??
        widget.controller.activeDesignDomainId ??
        widget.controller.domainCatalog.domains.firstOrNull?.id;
    _tabController = TabController(length: 2, vsync: this);
  }

  @override
  void didUpdateWidget(DesignSystemComponentsView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialDomainId != null &&
        widget.initialDomainId != oldWidget.initialDomainId) {
      _selectedDomainId = widget.initialDomainId;
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _overviewCtrl.dispose();
    _uxRulesCtrl.dispose();
    _a11yRulesCtrl.dispose();
    _responsiveConventionsCtrl.dispose();
    _layoutPrinciplesCtrl.dispose();
    _depthElevationCtrl.dispose();
    _interactionMotionCtrl.dispose();
    _dosAndDontsCtrl.dispose();
    _voiceMicrocopyCtrl.dispose();
    _knownGapsCtrl.dispose();
    _designMdRawCtrl.dispose();
    _primaryHexCtrl.dispose();
    _secondaryHexCtrl.dispose();
    _neutralHexCtrl.dispose();
    _fontFamilyCtrl.dispose();
    _monoFontCtrl.dispose();
    _spacingCtrl.dispose();
    _radiusCtrl.dispose();
    _tokensJsonRawCtrl.dispose();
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

  void _syncTokenControllersIfNeeded(
    FunctionalDomain domain,
    FrontendDesignTokensSpec tokens,
  ) {
    if (_syncedTokensDomainId == domain.id && _lastSyncedTokens == tokens) {
      return;
    }
    _syncedTokensDomainId = domain.id;
    _lastSyncedTokens = tokens;
    _applyTokensToControllers(domain, tokens);
    _designMdError = null;
    _tokensValidationError = null;
  }

  void _selectDomain(FunctionalDomain domain) {
    if (domain.id == _selectedDomainId &&
        widget.controller.activeDesignDomainId == domain.id) {
      return;
    }
    setState(() {
      _selectedDomainId = domain.id;
      _targetApplicationId = null;
      _selectedComponentId = null;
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

  FrontendDesignTokensSpec _applyDesignMdControllersTo(
    FrontendDesignTokensSpec base,
  ) => base.copyWith(
    visualThemeOverview: _overviewCtrl.text.trim(),
    uxRules: _uxRulesCtrl.text.trim(),
    accessibilityRules: _a11yRulesCtrl.text.trim(),
    responsiveConventions: _responsiveConventionsCtrl.text.trim(),
    layoutPrinciples: _layoutPrinciplesCtrl.text.trim(),
    depthAndElevation: _depthElevationCtrl.text.trim(),
    interactionStatesAndMotion: _interactionMotionCtrl.text.trim(),
    dosAndDonts: _dosAndDontsCtrl.text.trim(),
    voiceAndMicrocopy: _voiceMicrocopyCtrl.text.trim(),
    knownGaps: _knownGapsCtrl.text.trim(),
  );

  void _populateDesignMdControllersFromSections(
    DesignMarkdownSections sections,
  ) {
    _overviewCtrl.text = sections.visualThemeOverview;
    _uxRulesCtrl.text = sections.uxRules;
    _a11yRulesCtrl.text = sections.accessibilityRules;
    _responsiveConventionsCtrl.text = sections.responsiveConventions;
    _layoutPrinciplesCtrl.text = sections.layoutPrinciples;
    _depthElevationCtrl.text = sections.depthAndElevation;
    _interactionMotionCtrl.text = sections.interactionStatesAndMotion;
    _dosAndDontsCtrl.text = sections.dosAndDonts;
    _voiceMicrocopyCtrl.text = sections.voiceAndMicrocopy;
    _knownGapsCtrl.text = sections.knownGaps;
  }

  FrontendDesignTokensSpec _buildDraftTokens(FrontendDesignTokensSpec base) {
    final parsedSpacing =
        (int.tryParse(_spacingCtrl.text.trim()) ?? base.spacingUnitPx).clamp(
          2,
          16,
        );
    final parsedRadius =
        (double.tryParse(_radiusCtrl.text.trim()) ?? base.borderRadiusPx).clamp(
          0.0,
          32.0,
        );
    final font = _fontFamilyCtrl.text.trim();
    final mono = _monoFontCtrl.text.trim();

    var structuredDraft = base.copyWith(
      primaryHex: FrontendDesignTokensSpec.normalizeHexColor(
        _primaryHexCtrl.text,
        fallback: _primaryHexCtrl.text.trim(),
      ),
      secondaryHex: FrontendDesignTokensSpec.normalizeHexColor(
        _secondaryHexCtrl.text,
        fallback: _secondaryHexCtrl.text.trim(),
      ),
      neutralHex: FrontendDesignTokensSpec.normalizeHexColor(
        _neutralHexCtrl.text,
        fallback: _neutralHexCtrl.text.trim(),
      ),
      fontFamily: font.isEmpty ? base.fontFamily : font,
      monoFontFamily: mono.isEmpty ? base.monoFontFamily : mono,
      spacingUnitPx: parsedSpacing,
      borderRadiusPx: parsedRadius,
      colorTokens: _colorTokensDraft,
      spacingTokens: _spacingTokensDraft,
      radiusTokens: _radiusTokensDraft,
      typographyTokens: _typographyTokensDraft,
    );

    if (_designMdRawMode) {
      final parsed = FrontendDesignTokensSpec.parseDesignMarkdown(
        _designMdRawCtrl.text,
      );
      structuredDraft = structuredDraft.copyWith(
        visualThemeOverview: parsed.visualThemeOverview,
        uxRules: parsed.uxRules,
        accessibilityRules: parsed.accessibilityRules,
        responsiveConventions: parsed.responsiveConventions,
        layoutPrinciples: parsed.layoutPrinciples,
        depthAndElevation: parsed.depthAndElevation,
        interactionStatesAndMotion: parsed.interactionStatesAndMotion,
        dosAndDonts: parsed.dosAndDonts,
        voiceAndMicrocopy: parsed.voiceAndMicrocopy,
        knownGaps: parsed.knownGaps,
      );
    } else {
      structuredDraft = _applyDesignMdControllersTo(structuredDraft);
    }

    if (_tokensRawMode) {
      return structuredDraft.mergeTokensJsonString(_tokensJsonRawCtrl.text);
    }
    return structuredDraft;
  }

  void _applyTokensToControllers(
    FunctionalDomain domain,
    FrontendDesignTokensSpec candidate,
  ) {
    _overviewCtrl.text = candidate.visualThemeOverview;
    _uxRulesCtrl.text = candidate.uxRules;
    _a11yRulesCtrl.text = candidate.accessibilityRules;
    _responsiveConventionsCtrl.text = candidate.responsiveConventions;
    _layoutPrinciplesCtrl.text = candidate.layoutPrinciples;
    _depthElevationCtrl.text = candidate.depthAndElevation;
    _interactionMotionCtrl.text = candidate.interactionStatesAndMotion;
    _dosAndDontsCtrl.text = candidate.dosAndDonts;
    _voiceMicrocopyCtrl.text = candidate.voiceAndMicrocopy;
    _knownGapsCtrl.text = candidate.knownGaps;
    _designMdRawCtrl.text = candidate.toDesignMarkdown(title: domain.name);
    _primaryHexCtrl.text = candidate.primaryHex;
    _secondaryHexCtrl.text = candidate.secondaryHex;
    _neutralHexCtrl.text = candidate.neutralHex;
    _fontFamilyCtrl.text = candidate.fontFamily;
    _monoFontCtrl.text = candidate.monoFontFamily;
    _spacingCtrl.text = '${candidate.spacingUnitPx}';
    _radiusCtrl.text =
        candidate.borderRadiusPx == candidate.borderRadiusPx.roundToDouble()
        ? '${candidate.borderRadiusPx.round()}'
        : '${candidate.borderRadiusPx}';
    _colorTokensDraft = Map<String, String>.from(candidate.colorTokens);
    _spacingTokensDraft = Map<String, String>.from(candidate.spacingTokens);
    _radiusTokensDraft = Map<String, String>.from(candidate.radiusTokens);
    _typographyTokensDraft = Map<String, String>.from(
      candidate.typographyTokens,
    );
    _tokensJsonRawCtrl.text = candidate.toTokensJsonString();
  }

  Future<void> _saveDesignMd(
    FunctionalDomain domain,
    FrontendDesignTokensSpec currentTokens, {
    bool showConfirmation = true,
  }) async {
    try {
      final FrontendDesignTokensSpec candidate;
      if (_designMdRawMode) {
        final imported = currentTokens.importDesignMarkdown(
          _designMdRawCtrl.text,
        );
        // Si aucun token n'était présent dans un frontmatter YAML, préserve les champs
        // TOKENS.json en cours d'édition ; sinon applique l'import unifié.
        if (imported.importedTokensCount > 0) {
          candidate = imported.tokens;
        } else {
          final parsed = FrontendDesignTokensSpec.parseDesignMarkdown(
            _designMdRawCtrl.text,
          );
          _populateDesignMdControllersFromSections(parsed);
          candidate = _buildDraftTokens(currentTokens);
        }
      } else {
        candidate = _buildDraftTokens(currentTokens);
      }
      candidate.validate();
      await widget.controller.updateFrontendTokens(domain.id, candidate);
      if (!mounted) return;
      setState(() {
        _lastSyncedTokens = candidate;
        _designMdError = null;
        _tokensValidationError = null;
        _applyTokensToControllers(domain, candidate);
      });
      if (showConfirmation) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('DESIGN.md enregistré.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _designMdError = error.message);
      }
    }
  }

  Future<void> _saveTokens(
    FunctionalDomain domain,
    FrontendDesignTokensSpec currentTokens, {
    bool showConfirmation = true,
  }) async {
    try {
      final candidate = _buildDraftTokens(currentTokens);
      candidate.validate();
      await widget.controller.updateFrontendTokens(domain.id, candidate);
      if (!mounted) return;
      setState(() {
        _lastSyncedTokens = candidate;
        _tokensValidationError = null;
        _designMdError = null;
        _applyTokensToControllers(domain, candidate);
      });
      if (showConfirmation) {
        ScaffoldMessenger.maybeOf(context)
          ?..hideCurrentSnackBar()
          ..showSnackBar(
            const SnackBar(
              content: Text('TOKENS.json enregistré.'),
              behavior: SnackBarBehavior.floating,
            ),
          );
      }
    } on FormatException catch (error) {
      if (mounted) {
        setState(() => _tokensValidationError = error.message);
      }
    }
  }

  void _toggleDesignMdMode(
    FunctionalDomain domain,
    FrontendDesignTokensSpec currentTokens, {
    required bool rawMode,
  }) {
    if (rawMode == _designMdRawMode) return;
    setState(() {
      if (rawMode) {
        final preview = _applyDesignMdControllersTo(currentTokens);
        _designMdRawCtrl.text = preview.toDesignMarkdown(title: domain.name);
      } else {
        final parsed = FrontendDesignTokensSpec.parseDesignMarkdown(
          _designMdRawCtrl.text,
        );
        _populateDesignMdControllersFromSections(parsed);
      }
      _designMdRawMode = rawMode;
      _designMdError = null;
    });
  }

  void _toggleTokensRawMode(
    FrontendDesignTokensSpec currentTokens, {
    required bool rawMode,
  }) {
    if (rawMode == _tokensRawMode) return;
    try {
      if (rawMode) {
        final wasRaw = _tokensRawMode;
        _tokensRawMode = false;
        final draft = _buildDraftTokens(currentTokens);
        _tokensRawMode = wasRaw;
        setState(() {
          _tokensJsonRawCtrl.text = draft.toTokensJsonString();
          _tokensRawMode = true;
          _tokensValidationError = null;
        });
      } else {
        final parsed = _buildDraftTokens(
          currentTokens,
        ).mergeTokensJsonString(_tokensJsonRawCtrl.text);
        setState(() {
          _primaryHexCtrl.text = parsed.primaryHex;
          _secondaryHexCtrl.text = parsed.secondaryHex;
          _neutralHexCtrl.text = parsed.neutralHex;
          _fontFamilyCtrl.text = parsed.fontFamily;
          _monoFontCtrl.text = parsed.monoFontFamily;
          _spacingCtrl.text = '${parsed.spacingUnitPx}';
          _radiusCtrl.text =
              parsed.borderRadiusPx == parsed.borderRadiusPx.roundToDouble()
              ? '${parsed.borderRadiusPx.round()}'
              : '${parsed.borderRadiusPx}';
          _colorTokensDraft = Map<String, String>.from(parsed.colorTokens);
          _spacingTokensDraft = Map<String, String>.from(parsed.spacingTokens);
          _radiusTokensDraft = Map<String, String>.from(parsed.radiusTokens);
          _typographyTokensDraft = Map<String, String>.from(
            parsed.typographyTokens,
          );
          _tokensRawMode = false;
          _tokensValidationError = null;
        });
      }
    } on FormatException catch (error) {
      setState(() => _tokensValidationError = error.message);
    }
  }

  Future<void> _importDesignMdFile(
    FunctionalDomain domain,
    FrontendDesignTokensSpec currentTokens,
  ) async {
    try {
      final picker = widget.pickAttachments ?? VibeChatAttachment.pickFiles;
      final files = await picker();
      if (!mounted || files.isEmpty) return;
      final mdText = utf8.decode(files.first.bytes, allowMalformed: true);
      final base = _buildDraftTokens(currentTokens);
      final imported = base.importDesignMarkdown(mdText);
      final candidate = imported.tokens;
      await widget.controller.updateFrontendTokens(domain.id, candidate);
      if (!mounted) return;
      setState(() {
        _lastSyncedTokens = candidate;
        _designMdError = null;
        _tokensValidationError = null;
        _applyTokensToControllers(domain, candidate);
      });
      final details = <String>[
        if (imported.importedSectionsCount > 0)
          '${imported.importedSectionsCount} section(s) DESIGN.md',
        if (imported.importedTokensCount > 0)
          '${imported.importedTokensCount} token(s) TOKENS.json',
      ];
      final suffix = details.isEmpty ? '' : ' (${details.join(', ')})';
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'DESIGN.md importé depuis « ${files.first.name} »$suffix.',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _designMdError = error is FormatException
              ? error.message
              : 'Import DESIGN.md impossible : $error';
        });
      }
    }
  }

  Future<void> _importTokensJsonFile(
    FunctionalDomain domain,
    FrontendDesignTokensSpec currentTokens,
  ) async {
    try {
      final picker = widget.pickAttachments ?? VibeChatAttachment.pickFiles;
      final files = await picker();
      if (!mounted || files.isEmpty) return;
      final rawJson = utf8.decode(files.first.bytes, allowMalformed: true);
      final candidate = _buildDraftTokens(
        currentTokens,
      ).mergeTokensJsonString(rawJson);
      await widget.controller.updateFrontendTokens(domain.id, candidate);
      if (!mounted) return;
      setState(() {
        _lastSyncedTokens = candidate;
        _tokensValidationError = null;
        _applyTokensToControllers(domain, candidate);
      });
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text(
              'TOKENS.json importé depuis « ${files.first.name} ».',
            ),
            behavior: SnackBarBehavior.floating,
          ),
        );
    } on Object catch (error) {
      if (mounted) {
        setState(() {
          _tokensValidationError = error is FormatException
              ? error.message
              : 'Import TOKENS.json impossible : $error';
        });
      }
    }
  }

  Future<void> _copyToClipboard(String text, String confirmationMessage) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(confirmationMessage),
          behavior: SnackBarBehavior.floating,
        ),
      );
  }

  Future<void> _openAddTokenDialog({
    required FunctionalDomain domain,
    required FrontendDesignTokensSpec currentTokens,
    required _TokenJsonCategory category,
  }) async {
    final keyCtrl = TextEditingController();
    final valueCtrl = TextEditingController();
    String? dialogError;

    final result = await showDialog<({String key, String value})>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[keyCtrl, valueCtrl],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
            title: Text('Ajouter un token — ${category.label}'),
            content: SizedBox(
              width: double.maxFinite,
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
                  TextField(
                    key: const ValueKey('front-ds-token-dialog-key'),
                    controller: keyCtrl,
                    decoration: InputDecoration(
                      labelText: 'Nom du token *',
                      hintText: category.keyHint,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                  TextField(
                    key: const ValueKey('front-ds-token-dialog-value'),
                    controller: valueCtrl,
                    decoration: InputDecoration(
                      labelText: 'Valeur *',
                      hintText: category.valueHint,
                      isDense: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('front-ds-token-dialog-save-btn'),
                onPressed: () {
                  final k = keyCtrl.text.trim();
                  final v = valueCtrl.text.trim();
                  if (k.isEmpty || v.isEmpty) {
                    setLocal(
                      () => dialogError =
                          'Le nom et la valeur du token sont obligatoires.',
                    );
                    return;
                  }
                  Navigator.of(dialogCtx).pop((key: k, value: v));
                },
                child: const Text('Ajouter'),
              ),
            ],
          ),
        ),
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      switch (category) {
        case _TokenJsonCategory.color:
          final normalized = FrontendDesignTokensSpec.normalizeHexColor(
            result.value,
            fallback: result.value,
          );
          if (result.key.toLowerCase() == 'primary') {
            _primaryHexCtrl.text = normalized;
          } else if (result.key.toLowerCase() == 'secondary') {
            _secondaryHexCtrl.text = normalized;
          } else if (result.key.toLowerCase() == 'neutral') {
            _neutralHexCtrl.text = normalized;
          } else {
            _colorTokensDraft[result.key] = normalized;
          }
        case _TokenJsonCategory.spacing:
          _spacingTokensDraft[result.key] = result.value;
        case _TokenJsonCategory.radius:
          _radiusTokensDraft[result.key] = result.value;
        case _TokenJsonCategory.typography:
          _typographyTokensDraft[result.key] = result.value;
      }
    });
    await _saveTokens(domain, currentTokens, showConfirmation: false);
  }

  Future<void> _cycleComponentStage(
    String domainId,
    FrontendUiComponentSpec component,
    ContractStage stage,
  ) async {
    final nextStates = Map<ContractStage, ContractStatus>.from(component.states)
      ..[stage] = nextContractStatus(component.states[stage]);
    await widget.controller.upsertFrontendComponent(
      domainId,
      component.copyWith(states: nextStates),
    );
  }

  Future<void> _openComponentEditorDialog({
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    FrontendUiComponentSpec? existing,
    String? defaultAppId,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final techCtrl = TextEditingController(text: existing?.technicalName ?? '');
    final versionCtrl = TextEditingController(
      text: existing?.version ?? '0.1.0',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final variantsCtrl = TextEditingController(
      text: existing?.variants.join(', ') ?? '',
    );
    final eventsCtrl = TextEditingController(
      text: existing?.emittedEvents.join(', ') ?? '',
    );
    final testKeyCtrl = TextEditingController(
      text: existing?.testKeyPattern ?? '',
    );
    final a11yCtrl = TextEditingController(
      text: existing?.accessibilityNotes ?? '',
    );
    var atomicLevel = existing?.atomicLevel ?? FrontendAtomicLevel.molecule;
    var appId = existing != null
        ? (frontApps.any((a) => a.id == existing.applicationId)
              ? existing.applicationId
              : null)
        : defaultAppId;
    var techManuallyEdited = existing != null;
    String? dialogError;

    final saved = await showDialog<FrontendUiComponentSpec>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          techCtrl,
          versionCtrl,
          descCtrl,
          variantsCtrl,
          eventsCtrl,
          testKeyCtrl,
          a11yCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) {
          return AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouveau composant UI'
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
                        Expanded(
                          child: TextField(
                            key: const ValueKey('front-comp-dialog-name'),
                            controller: nameCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom fonctionnel *',
                              hintText: 'ex. Badge statut commande',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (value) {
                              if (!techManuallyEdited) {
                                techCtrl.text = _suggestPascalIdentifier(value);
                              }
                            },
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('front-comp-dialog-tech-name'),
                            controller: techCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Nom technique (PascalCase) *',
                              hintText: 'ex. OrderStatusBadge',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            onChanged: (_) => techManuallyEdited = true,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: DropdownButtonFormField<FrontendAtomicLevel>(
                            key: const ValueKey(
                              'front-comp-dialog-atomic-level',
                            ),
                            isExpanded: true,
                            initialValue: atomicLevel,
                            decoration: const InputDecoration(
                              labelText: 'Niveau Atomic Design',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                            items: [
                              for (final level in FrontendAtomicLevel.values)
                                DropdownMenuItem<FrontendAtomicLevel>(
                                  value: level,
                                  child: Text(level.label),
                                ),
                            ],
                            onChanged: (value) {
                              if (value != null) {
                                setLocal(() => atomicLevel = value);
                              }
                            },
                          ),
                        ),
                        SizedBox(
                          width: 140,
                          child: TextField(
                            key: const ValueKey('front-comp-dialog-version'),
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
                        key: const ValueKey('front-comp-dialog-app-scope'),
                        isExpanded: true,
                        initialValue: appId,
                        decoration: const InputDecoration(
                          labelText: 'Portée applicative Front',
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
                              child: Text(
                                '${app.name} (${app.kind.shortLabel})',
                              ),
                            ),
                        ],
                        onChanged: (value) => setLocal(() => appId = value),
                      ),
                    TextField(
                      key: const ValueKey('front-comp-dialog-description'),
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description & responsabilités UI',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    Row(
                      spacing: 12,
                      children: [
                        Expanded(
                          child: TextField(
                            key: const ValueKey('front-comp-dialog-variants'),
                            controller: variantsCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Variantes (séparées par virgules)',
                              hintText: 'primary, compact, outlined',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        Expanded(
                          child: TextField(
                            key: const ValueKey('front-comp-dialog-events'),
                            controller: eventsCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Événements émis',
                              hintText: 'onPressed, onSelected',
                              isDense: true,
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    TextField(
                      key: const ValueKey('front-comp-dialog-test-key'),
                      controller: testKeyCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Motif de clé de test (ValueKey / data-testid)',
                        hintText: 'ex. order-status-badge-{id}',
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                    TextField(
                      key: const ValueKey('front-comp-dialog-a11y'),
                      controller: a11yCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Exigences d’accessibilité WCAG / Clavier / ARIA',
                        hintText: 'Focus visible, Semantics label, contraste >= 4.5:1…',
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
                key: const ValueKey('front-comp-dialog-save-btn'),
                onPressed: () {
                  final cleanName = nameCtrl.text.trim();
                  final cleanTech = techCtrl.text.trim();
                  final cleanVer = versionCtrl.text.trim().isEmpty
                      ? '0.1.0'
                      : versionCtrl.text.trim();
                  if (cleanName.isEmpty) {
                    setLocal(
                      () => dialogError = 'Le nom fonctionnel est obligatoire.',
                    );
                    return;
                  }
                  if (!_asciiTechIdPattern.hasMatch(cleanTech)) {
                    setLocal(
                      () => dialogError =
                          'Le nom technique doit être un identifiant ASCII valide (ex. OrderCard).',
                    );
                    return;
                  }
                  if (!_semVerStrictPattern.hasMatch(cleanVer)) {
                    setLocal(
                      () => dialogError =
                          'La version doit suivre le format sémantique x.y.z (ex. 0.1.0).',
                    );
                    return;
                  }
                  final duplicate = spec.components.any(
                    (c) =>
                        c.id != existing?.id &&
                        c.applicationId == appId &&
                        c.technicalName.toLowerCase() ==
                            cleanTech.toLowerCase(),
                  );
                  if (duplicate) {
                    setLocal(
                      () => dialogError =
                          'Un composant « $cleanTech » existe déjà pour cette portée applicative.',
                    );
                    return;
                  }
                  final next = (existing ??
                          FrontendUiComponentSpec(
                            id: 'fcomp_${shortid.generate()}',
                            technicalName: cleanTech,
                            name: cleanName,
                          ))
                      .copyWith(
                        technicalName: cleanTech,
                        name: cleanName,
                        atomicLevel: atomicLevel,
                        applicationId: appId,
                        clearApplicationId: appId == null,
                        version: cleanVer,
                        description: descCtrl.text.trim(),
                        variants: _splitCsvOrLines(variantsCtrl.text),
                        emittedEvents: _splitCsvOrLines(eventsCtrl.text),
                        testKeyPattern: testKeyCtrl.text.trim(),
                        accessibilityNotes: a11yCtrl.text.trim(),
                      );
                  Navigator.of(dialogCtx).pop(next);
                },
                child: Text(existing == null ? 'Créer' : 'Enregistrer'),
              ),
            ],
          );
        },
        ),
      ),
    );

    if (saved == null || !mounted) return;
    await widget.controller.upsertFrontendComponent(domain.id, saved);
    if (mounted) {
      setState(() => _selectedComponentId = saved.id);
    }
  }

  Future<void> _openPropEditorDialog({
    required String domainId,
    required FrontendUiComponentSpec component,
    FrontendComponentProp? existing,
    int? editIndex,
  }) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final typeCtrl = TextEditingController(text: existing?.type ?? 'String');
    final defaultCtrl = TextEditingController(
      text: existing?.defaultValue ?? '',
    );
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    var isRequired = existing?.required ?? false;
    String? dialogError;

    final saved = await showDialog<FrontendComponentProp>(
      context: context,
      builder: (dialogCtx) => DialogControllersScope(
        controllers: <ChangeNotifier>[
          nameCtrl,
          typeCtrl,
          defaultCtrl,
          descCtrl,
        ],
        child: StatefulBuilder(
          builder: (dialogCtx, setLocal) => AlertDialog(
          title: Text(
            existing == null
                ? 'Ajouter une propriété (prop)'
                : 'Modifier la prop ${existing.name}',
          ),
          content: SizedBox(
            width: double.maxFinite,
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
                        key: const ValueKey('front-comp-prop-name-field'),
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Nom de la prop *',
                          hintText: 'ex. isLoading',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    Expanded(
                      child: TextField(
                        key: const ValueKey('front-comp-prop-type-field'),
                        controller: typeCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Type *',
                          hintText: 'ex. bool, String, Money',
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                CheckboxListTile(
                  key: const ValueKey('front-comp-prop-required-checkbox'),
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  value: isRequired,
                  title: const Text('Propriété obligatoire (required)'),
                  onChanged: (v) => setLocal(() => isRequired = v == true),
                ),
                TextField(
                  key: const ValueKey('front-comp-prop-default-field'),
                  controller: defaultCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Valeur par défaut',
                    hintText: 'ex. false',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
                TextField(
                  key: const ValueKey('front-comp-prop-desc-field'),
                  controller: descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Description',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('front-comp-prop-save-btn'),
              onPressed: () {
                final cleanName = nameCtrl.text.trim();
                final cleanType = typeCtrl.text.trim();
                if (cleanName.isEmpty || cleanType.isEmpty) {
                  setLocal(
                    () => dialogError =
                        'Le nom et le type de la propriété sont obligatoires.',
                  );
                  return;
                }
                Navigator.of(dialogCtx).pop(
                  FrontendComponentProp(
                    name: cleanName,
                    type: cleanType,
                    required: isRequired,
                    defaultValue: defaultCtrl.text.trim(),
                    description: descCtrl.text.trim(),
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
    final nextProps = List<FrontendComponentProp>.from(component.props);
    if (editIndex != null && editIndex >= 0 && editIndex < nextProps.length) {
      nextProps[editIndex] = saved;
    } else {
      nextProps.add(saved);
    }
    await widget.controller.upsertFrontendComponent(
      domainId,
      component.copyWith(props: nextProps),
    );
  }

  Future<void> _confirmDeleteComponent(
    String domainId,
    FrontendUiComponentSpec component,
  ) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Supprimer ${component.technicalName} ?'),
        content: Text(
          'Le composant UI « ${component.name} » (${component.technicalName}) sera supprimé du Design System et dissocié des slots d’écrans qui y faisaient référence.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('front-comp-delete-confirm-btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteFrontendComponent(domainId, component.id);
    if (mounted && _selectedComponentId == component.id) {
      setState(() => _selectedComponentId = null);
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

        if (selectedDomain != null) {
          final spec = widget.controller.frontendDesignForDomain(
            selectedDomain.id,
          );
          _syncTokenControllersIfNeeded(selectedDomain, spec.tokens);
        }

        return Column(
          key: const ValueKey('design-system-components-view'),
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
                        'Afficher et rattacher les composants partagés sur tous les fronts du domaine applicatif',
                    tooltip: 'Choisir l’applicatif Frontend associé',
                    onServiceSelected: (nextAppId) {
                      setState(() {
                        _targetApplicationId = nextAppId;
                        _selectedComponentId = null;
                      });
                      widget.controller.setActiveDesignFrontendServiceId(
                        selectedDomain.id,
                        nextAppId,
                      );
                    },
                  ),
                const DesignBreadcrumbSegment(
                  key: ValueKey('front-ds-crumb'),
                  label: 'Design System & Composants UI',
                  icon: Icons.palette_outlined,
                ),
              ],
              trailing: selectedDomain == null
                  ? null
                  : FilledButton.tonalIcon(
                      key: const ValueKey('front-ds-promote-ux-btn'),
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
                  : _buildSplitWorkspace(
                      context,
                      catalog: catalog,
                      domain: selectedDomain,
                      frontApps: frontApps,
                      effectiveAppId: effectiveAppId,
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
              key: const ValueKey('front-ds-manage-domains-btn'),
              onPressed: () => widget.onManageDomains?.call(),
              icon: const Icon(Icons.domain),
              label: const Text('Gestion des domaines applicatifs'),
            ),
          ],
        ),
      ),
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
    Widget withFocus(Widget child) => SpecChatFocusScope(
      scopeId: (domain.id, effectiveAppId),
      items: {
        for (final component in spec.componentsForApplication(effectiveAppId))
          component.id: component.technicalName,
      },
      child: child,
    );
    final chatPane = FrontendDesignChatPane(
      key: ValueKey('front-ds-chat-${domain.id}'),
      controller: widget.controller,
      domain: domain,
      mode: FrontendDesignWorkspaceMode.designSystem,
      targetApplicationId: effectiveAppId,
      onCollapse: () => setState(() => _chatFraction = 0),
      pickAttachments: widget.pickAttachments,
      pasteAttachments: widget.pasteAttachments,
      hasClipboardMedia: widget.hasClipboardMedia,
      pasteClipboardMedia: widget.pasteClipboardMedia,
    );
    final rightPane = _buildTabsWorkspace(
      context,
      domain: domain,
      spec: spec,
      frontApps: frontApps,
      effectiveAppId: effectiveAppId,
    );

    if (_chatFraction <= 0) {
      final split = SpecChatSplitRow(
        children: [
          Container(
            key: const ValueKey('front-ds-chat-collapsed'),
            width: 38,
            color: colors.surfaceContainerLow,
            padding: const EdgeInsets.symmetric(vertical: 8),
            child: Column(
              spacing: 8,
              children: [
                IconButton(
                  key: const ValueKey('front-ds-chat-expand'),
                  visualDensity: VisualDensity.compact,
                  tooltip: 'Afficher le chat IA',
                  onPressed: () =>
                      setState(() => _chatFraction = _defaultChatFraction),
                  icon: const Icon(Icons.chevron_right_rounded),
                ),
                Icon(
                  Icons.palette_outlined,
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
      return withFocus(split);
    }

    final split = LayoutBuilder(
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
    return withFocus(split);
  }

  Widget _buildTabsWorkspace(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final colors = Theme.of(context).colorScheme;
    final scopedComponentsCount = spec
        .componentsForApplication(effectiveAppId)
        .length;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLow,
          child: TabBar(
            controller: _tabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              const Tab(
                key: ValueKey('front-ds-tab-tokens'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(Icons.palette_outlined, size: 16),
                    Text('DESIGN.md, TOKENS.json & Figma'),
                  ],
                ),
              ),
              Tab(
                key: const ValueKey('front-ds-tab-components'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Icon(Icons.widgets_outlined, size: 16),
                    const Text('Composants UI'),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '$scopedComponentsCount',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: colors.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: TabBarView(
            controller: _tabController,
            children: [
              _buildTokensTab(context, domain: domain, tokens: spec.tokens),
              _buildComponentsTab(
                context,
                domain: domain,
                spec: spec,
                frontApps: frontApps,
                effectiveAppId: effectiveAppId,
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTokensTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignTokensSpec tokens,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          // 1. DESIGN.md — Règles UX, règles d'accessibilité, conventions responsive
          Card(
            key: const ValueKey('front-ds-design-md-card'),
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
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          Icon(
                            Icons.description_outlined,
                            size: 20,
                            color: colors.primary,
                          ),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'DESIGN.md (${domain.name})',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Identité visuelle, UX, accessibilité, responsive, mise en page, élévation, états/motion, Do’s & Don’ts, ton éditorial et limites connues (import getdesign.md synchronisé avec TOKENS.json).',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SegmentedButton<bool>(
                            key: const ValueKey('front-ds-design-md-mode-toggle'),
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: const [
                              ButtonSegment<bool>(
                                value: false,
                                label: Text('Structuré'),
                              ),
                              ButtonSegment<bool>(
                                value: true,
                                label: Text('Markdown'),
                              ),
                            ],
                            selected: <bool>{_designMdRawMode},
                            onSelectionChanged: (sel) {
                              if (sel.isNotEmpty) {
                                _toggleDesignMdMode(
                                  domain,
                                  tokens,
                                  rawMode: sel.first,
                                );
                              }
                            },
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('front-ds-design-md-import-btn'),
                            onPressed: () =>
                                _importDesignMdFile(domain, tokens),
                            icon: const Icon(Icons.upload_file_outlined, size: 16),
                            label: const Text('Importer .md'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('front-ds-design-md-copy-btn'),
                            onPressed: () {
                              final mdText = _designMdRawMode
                                  ? _designMdRawCtrl.text
                                  : _applyDesignMdControllersTo(
                                      tokens,
                                    ).toDesignMarkdown(title: domain.name);
                              unawaited(
                                _copyToClipboard(
                                  mdText,
                                  'DESIGN.md copié dans le presse-papiers.',
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_outlined, size: 16),
                            label: const Text('Copier'),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('front-ds-design-md-save-btn'),
                            onPressed: () => _saveDesignMd(domain, tokens),
                            icon: const Icon(Icons.save_outlined, size: 16),
                            label: const Text('Enregistrer'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_designMdError != null)
                    Text(
                      _designMdError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (_designMdRawMode)
                    TextField(
                      key: const ValueKey('front-ds-design-md-raw-field'),
                      controller: _designMdRawCtrl,
                      maxLines: 18,
                      style: const TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 12.5,
                      ),
                      decoration: const InputDecoration(
                        labelText:
                            'Contenu DESIGN.md (Markdown ou frontmatter getdesign.md)',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    )
                  else
                    _buildDesignMdFieldsGrid(context),
                ],
              ),
            ),
          ),

          // 2. TOKENS.json — Couleurs, espacements, typographie
          Card(
            key: const ValueKey('front-ds-tokens-json-card'),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 16,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 8,
                        children: [
                          Icon(
                            Icons.data_object_rounded,
                            size: 20,
                            color: colors.primary,
                          ),
                          Flexible(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'TOKENS.json (${domain.name})',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                Text(
                                  'Couleurs, espacements, rayons et typographie.',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          SegmentedButton<bool>(
                            key: const ValueKey('front-ds-tokens-mode-toggle'),
                            style: const ButtonStyle(
                              visualDensity: VisualDensity.compact,
                            ),
                            segments: const [
                              ButtonSegment<bool>(
                                value: false,
                                label: Text('Structuré'),
                              ),
                              ButtonSegment<bool>(
                                value: true,
                                label: Text('JSON brut'),
                              ),
                            ],
                            selected: <bool>{_tokensRawMode},
                            onSelectionChanged: (sel) {
                              if (sel.isNotEmpty) {
                                _toggleTokensRawMode(
                                  tokens,
                                  rawMode: sel.first,
                                );
                              }
                            },
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('front-ds-tokens-import-btn'),
                            onPressed: () =>
                                _importTokensJsonFile(domain, tokens),
                            icon: const Icon(Icons.upload_file_outlined, size: 16),
                            label: const Text('Importer .json'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('front-ds-tokens-copy-btn'),
                            onPressed: () {
                              try {
                                final jsonText = _tokensRawMode
                                    ? _tokensJsonRawCtrl.text
                                    : _buildDraftTokens(tokens)
                                          .toTokensJsonString();
                                unawaited(
                                  _copyToClipboard(
                                    jsonText,
                                    'TOKENS.json copié dans le presse-papiers.',
                                  ),
                                );
                              } on FormatException catch (error) {
                                setState(
                                  () => _tokensValidationError = error.message,
                                );
                              }
                            },
                            icon: const Icon(Icons.copy_outlined, size: 16),
                            label: const Text('Copier'),
                          ),
                          FilledButton.icon(
                            key: const ValueKey('front-ds-save-tokens-btn'),
                            onPressed: () => _saveTokens(domain, tokens),
                            icon: const Icon(Icons.save_outlined, size: 16),
                            label: const Text('Enregistrer'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (_tokensValidationError != null)
                    Text(
                      _tokensValidationError!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  if (_tokensRawMode)
                    TextField(
                      key: const ValueKey('front-ds-tokens-raw-json-field'),
                      controller: _tokensJsonRawCtrl,
                      maxLines: 16,
                      style: const TextStyle(
                        fontFamily: 'JetBrains Mono',
                        fontSize: 12.5,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Contenu TOKENS.json (colors, spacing, typography)',
                        alignLabelWithHint: true,
                        border: OutlineInputBorder(),
                      ),
                    )
                  else ...[
                    // Sous-section Couleurs
                    _buildTokenCategorySection(
                      context,
                      title: 'Couleurs',
                      icon: Icons.palette_outlined,
                      addButtonKey: const ValueKey(
                        'front-ds-add-color-token-btn',
                      ),
                      addLabel: 'Ajouter une couleur',
                      onAdd: () => _openAddTokenDialog(
                        domain: domain,
                        currentTokens: tokens,
                        category: _TokenJsonCategory.color,
                      ),
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              _buildHexSwatchField(
                                context,
                                fieldKey: const ValueKey(
                                  'front-ds-primary-hex-field',
                                ),
                                swatchKey: const ValueKey(
                                  'front-ds-primary-hex-swatch',
                                ),
                                label: 'primary (#RRGGBB)',
                                controller: _primaryHexCtrl,
                                fallback: const Color(0xFF3F51B5),
                              ),
                              _buildHexSwatchField(
                                context,
                                fieldKey: const ValueKey(
                                  'front-ds-secondary-hex-field',
                                ),
                                swatchKey: const ValueKey(
                                  'front-ds-secondary-hex-swatch',
                                ),
                                label: 'secondary (#RRGGBB)',
                                controller: _secondaryHexCtrl,
                                fallback: const Color(0xFF0F766E),
                              ),
                              _buildHexSwatchField(
                                context,
                                fieldKey: const ValueKey(
                                  'front-ds-neutral-hex-field',
                                ),
                                swatchKey: const ValueKey(
                                  'front-ds-neutral-hex-swatch',
                                ),
                                label: 'neutral (#RRGGBB)',
                                controller: _neutralHexCtrl,
                                fallback: const Color(0xFF64748B),
                              ),
                            ],
                          ),
                          if (_colorTokensDraft.isNotEmpty)
                            _buildCustomTokensChips(
                              context,
                              keyPrefix: 'front-ds-color-token',
                              entries: _colorTokensDraft,
                              showSwatch: true,
                              onDelete: (key) {
                                setState(() => _colorTokensDraft.remove(key));
                                unawaited(
                                  _saveTokens(
                                    domain,
                                    tokens,
                                    showConfirmation: false,
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                    // Sous-section Espacements & Rayons
                    _buildTokenCategorySection(
                      context,
                      title: 'Espacements & Rayons',
                      icon: Icons.space_bar_rounded,
                      addButtonKey: const ValueKey(
                        'front-ds-add-spacing-token-btn',
                      ),
                      addLabel: 'Ajouter un espacement',
                      onAdd: () => _openAddTokenDialog(
                        domain: domain,
                        currentTokens: tokens,
                        category: _TokenJsonCategory.spacing,
                      ),
                      extraAction: TextButton.icon(
                        key: const ValueKey('front-ds-add-radius-token-btn'),
                        onPressed: () => _openAddTokenDialog(
                          domain: domain,
                          currentTokens: tokens,
                          category: _TokenJsonCategory.radius,
                        ),
                        icon: const Icon(
                          Icons.rounded_corner_rounded,
                          size: 16,
                        ),
                        label: const Text('Ajouter un rayon'),
                      ),
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              SizedBox(
                                width: 210,
                                child: TextField(
                                  key: const ValueKey('front-ds-spacing-field'),
                                  controller: _spacingCtrl,
                                  keyboardType: TextInputType.number,
                                  decoration: const InputDecoration(
                                    labelText: 'Unité de grille (px, 2..16)',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 210,
                                child: TextField(
                                  key: const ValueKey('front-ds-radius-field'),
                                  controller: _radiusCtrl,
                                  keyboardType:
                                      const TextInputType.numberWithOptions(
                                        decimal: true,
                                      ),
                                  decoration: const InputDecoration(
                                    labelText: 'Rayon bordure (px, 0..32)',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_spacingTokensDraft.isNotEmpty)
                            _buildCustomTokensChips(
                              context,
                              keyPrefix: 'front-ds-spacing-token',
                              entries: _spacingTokensDraft,
                              onDelete: (key) {
                                setState(
                                  () => _spacingTokensDraft.remove(key),
                                );
                                unawaited(
                                  _saveTokens(
                                    domain,
                                    tokens,
                                    showConfirmation: false,
                                  ),
                                );
                              },
                            ),
                          if (_radiusTokensDraft.isNotEmpty) ...[
                            Text(
                              'Rayons (`rounded`)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            _buildCustomTokensChips(
                              context,
                              keyPrefix: 'front-ds-radius-token',
                              entries: _radiusTokensDraft,
                              onDelete: (key) {
                                setState(
                                  () => _radiusTokensDraft.remove(key),
                                );
                                unawaited(
                                  _saveTokens(
                                    domain,
                                    tokens,
                                    showConfirmation: false,
                                  ),
                                );
                              },
                            ),
                          ],
                        ],
                      ),
                    ),
                    // Sous-section Typographie
                    _buildTokenCategorySection(
                      context,
                      title: 'Typographie',
                      icon: Icons.text_fields_rounded,
                      addButtonKey: const ValueKey(
                        'front-ds-add-typography-token-btn',
                      ),
                      addLabel: 'Ajouter un style',
                      onAdd: () => _openAddTokenDialog(
                        domain: domain,
                        currentTokens: tokens,
                        category: _TokenJsonCategory.typography,
                      ),
                      content: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 10,
                        children: [
                          Wrap(
                            spacing: 12,
                            runSpacing: 12,
                            children: [
                              SizedBox(
                                width: 230,
                                child: TextField(
                                  key: const ValueKey(
                                    'front-ds-font-family-field',
                                  ),
                                  controller: _fontFamilyCtrl,
                                  decoration: const InputDecoration(
                                    labelText: 'Police principale (fontFamily)',
                                    hintText: 'Inter',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                              SizedBox(
                                width: 230,
                                child: TextField(
                                  key: const ValueKey(
                                    'front-ds-mono-font-field',
                                  ),
                                  controller: _monoFontCtrl,
                                  decoration: const InputDecoration(
                                    labelText:
                                        'Police chasse fixe (monoFontFamily)',
                                    hintText: 'JetBrains Mono',
                                    isDense: true,
                                    border: OutlineInputBorder(),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (_typographyTokensDraft.isNotEmpty)
                            _buildCustomTokensChips(
                              context,
                              keyPrefix: 'front-ds-typography-token',
                              entries: _typographyTokensDraft,
                              onDelete: (key) {
                                setState(
                                  () => _typographyTokensDraft.remove(key),
                                );
                                unawaited(
                                  _saveTokens(
                                    domain,
                                    tokens,
                                    showConfirmation: false,
                                  ),
                                );
                              },
                            ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),

          // 3. Figma — Source visuelle officielle
          FigmaReferenceEditorCard(
            keyPrefix: 'front-ds-library',
            title: 'Figma — Source visuelle officielle',
            subtitle:
                'Source visuelle officielle du Design System : associez le fichier ou la page Figma faisant foi (variables, styles et composants maîtres).',
            reference: tokens.figmaLibrary,
            urlLauncher: widget.urlLauncher,
            onSaved: (nextRef) => unawaited(
              widget.controller.updateFrontendTokens(
                domain.id,
                nextRef == null
                    ? tokens.copyWith(clearFigmaLibrary: true)
                    : tokens.copyWith(figmaLibrary: nextRef),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDesignMdFieldsGrid(BuildContext context) {
    final fields = <Widget>[
      TextField(
        key: const ValueKey('front-ds-design-md-overview-field'),
        controller: _overviewCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Identité visuelle & Atmosphère',
          hintText:
              'Direction esthétique, langage de formes, accent unique, politique clair/sombre…',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-ux-rules-field'),
        controller: _uxRulesCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Règles UX',
          hintText:
              '- Un seul CTA primaire par vue\n- États vides actionnables et confirmation avant suppression',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-a11y-rules-field'),
        controller: _a11yRulesCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Règles d’accessibilité',
          hintText:
              '- WCAG 2.2 AA (contraste >= 4.5:1)\n- Navigation clavier complète, focus visible 2px, labels ARIA / Semantics',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-responsive-field'),
        controller: _responsiveConventionsCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Conventions responsive (breakpoints, repli, cibles tactiles)',
          hintText:
              '- Mobile < 768px : 1 col., barre basse sticky, cibles >= 48x48px\n- Tablette 768–1199px : tiroir\n- Desktop >= 1200px : Master-Detail',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-layout-field'),
        controller: _layoutPrinciplesCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Principes de mise en page & Grille',
          hintText:
              '- Max-width 1280px, grilles de colonnes, padding >= spacing\n- Densité compacte Desktop, philosophie d’espaces blancs',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-elevation-field'),
        controller: _depthElevationCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Profondeur, Élévation & Surfaces',
          hintText:
              '- Surfaces plates + filets 1px ; 1 niveau d’ombre pour cartes flottantes/dropdowns\n- Scrim modal noir 50%',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-motion-field'),
        controller: _interactionMotionCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'États d’interaction & Motion',
          hintText:
              '- Hover/Active/Focus (bordure 2px)/Disabled + 4 états UI (loading/empty/error/data)\n- Transitions 150–200ms, prefers-reduced-motion',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-dos-donts-field'),
        controller: _dosAndDontsCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Do’s & Don’ts',
          hintText:
              '- Do : consommer uniquement TOKENS.json\n- Don’t : aucun hex en dur, pas de bouton primaire pleine largeur sur Desktop',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-voice-field'),
        controller: _voiceMicrocopyCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Ton éditorial & Micro-copie',
          hintText:
              '- Micro-copie directe orientée action\n- Montants et dates alignés à droite en police chasse fixe',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
      TextField(
        key: const ValueKey('front-ds-design-md-gaps-field'),
        controller: _knownGapsCtrl,
        maxLines: 3,
        decoration: const InputDecoration(
          labelText: 'Limites connues / Hors périmètre',
          hintText:
              '- Pas de mode sombre public en V1\n- Cartographie / sous-marques non couvertes par cette charte',
          alignLabelWithHint: true,
          isDense: true,
          border: OutlineInputBorder(),
        ),
      ),
    ];

    return LayoutBuilder(
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 740;
        if (!twoCols) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: fields,
          );
        }
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            for (var i = 0; i < fields.length; i += 2)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 12,
                children: [
                  Expanded(child: fields[i]),
                  if (i + 1 < fields.length)
                    Expanded(child: fields[i + 1])
                  else
                    const Expanded(child: SizedBox.shrink()),
                ],
              ),
          ],
        );
      },
    );
  }

  Widget _buildTokenCategorySection(
    BuildContext context, {
    required String title,
    required IconData icon,
    required Key addButtonKey,
    required String addLabel,
    required VoidCallback onAdd,
    Widget? extraAction,
    required Widget content,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(icon, size: 17, color: colors.primary),
                  const SizedBox(width: 6),
                  Text(
                    title,
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 4,
                children: [
                  ?extraAction,
                  TextButton.icon(
                    key: addButtonKey,
                    onPressed: onAdd,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: Text(addLabel),
                  ),
                ],
              ),
            ],
          ),
          content,
        ],
      ),
    );
  }

  Widget _buildCustomTokensChips(
    BuildContext context, {
    required String keyPrefix,
    required Map<String, String> entries,
    required ValueChanged<String> onDelete,
    bool showSwatch = false,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Wrap(
      spacing: 8,
      runSpacing: 6,
      children: [
        for (final entry in entries.entries)
          InputChip(
            key: ValueKey('$keyPrefix-${entry.key}'),
            avatar: showSwatch
                ? Container(
                    width: 14,
                    height: 14,
                    decoration: BoxDecoration(
                      color: _parseSwatchedHex(
                        entry.value,
                        colors.surfaceContainerHighest,
                      ),
                      shape: BoxShape.circle,
                      border: Border.all(color: colors.outlineVariant),
                    ),
                  )
                : null,
            label: Text('${entry.key}: ${entry.value}'),
            deleteIcon: const Icon(Icons.close_rounded, size: 15),
            deleteButtonTooltipMessage: 'Supprimer ${entry.key}',
            onDeleted: () => onDelete(entry.key),
          ),
      ],
    );
  }

  Widget _buildHexSwatchField(
    BuildContext context, {
    required Key fieldKey,
    required Key swatchKey,
    required String label,
    required TextEditingController controller,
    required Color fallback,
  }) {
    final colors = Theme.of(context).colorScheme;
    final swatchColor = _parseSwatchedHex(controller.text, fallback);
    return SizedBox(
      width: 240,
      child: TextField(
        key: fieldKey,
        controller: controller,
        onChanged: (_) => setState(() {}),
        decoration: InputDecoration(
          labelText: label,
          hintText: '#3F51B5',
          isDense: true,
          border: const OutlineInputBorder(),
          prefixIcon: Padding(
            padding: const EdgeInsets.all(8),
            child: Container(
              key: swatchKey,
              width: 20,
              height: 20,
              decoration: BoxDecoration(
                color: swatchColor,
                borderRadius: BorderRadius.circular(5),
                border: Border.all(color: colors.outlineVariant),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showAtomicDesignHelpDialog(BuildContext context) async {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    const entries =
        <({IconData icon, String title, String role, String examples})>[
          (
            icon: Icons.circle_outlined,
            title: 'Atome',
            role:
                'Brique UI élémentaire et indivisible qui ne contient aucun autre composant. Elle porte directement les tokens (couleurs, typographie, rayons) et l’accessibilité de base.',
            examples:
                'Bouton, badge de statut, champ texte simple, icône, étiquette de prix, avatar.',
          ),
          (
            icon: Icons.hub_outlined,
            title: 'Molécule',
            role:
                'Assemblage simple et réutilisable de quelques atomes qui collaborent pour accomplir une micro-fonction unique.',
            examples:
                'Champ de formulaire (label + saisie + message d’erreur), barre de recherche (champ + bouton), carte KPI.',
          ),
          (
            icon: Icons.view_quilt_outlined,
            title: 'Organisme',
            role:
                'Section d’interface autonome et structurée combinant atomes et molécules autour d’une responsabilité métier claire.',
            examples:
                'Barre de navigation complète, tableau filtrable de commandes, panneau détail latéral, carte de réservation.',
          ),
          (
            icon: Icons.dashboard_outlined,
            title: 'Template',
            role:
                'Squelette de mise en page réutilisable définissant l’agencement des zones et des slots entre plusieurs écrans, sans données métier figées.',
            examples:
                'Gabarit Master-Detail, mise en page de formulaire 2 colonnes, squelette de tableau de bord avec bandeau KPI.',
          ),
        ];

    await showDialog<void>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        key: const ValueKey('front-ds-atomic-help-dialog'),
        title: Row(
          spacing: 8,
          children: [
            Icon(Icons.help_outline_rounded, size: 22, color: colors.primary),
            const Expanded(
              child: Text('Atomic Design : Atome, Molécule, Organisme & Template'),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 10,
              children: [
                Text(
                  'Chaque niveau s’assemble dans le suivant : Atome → Molécule → Organisme → Template. Les écrans instancient ensuite un Template avec les vraies données, routes et états UI.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                for (final item in entries)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 4,
                      children: [
                        Row(
                          spacing: 6,
                          children: [
                            Icon(item.icon, size: 17, color: colors.primary),
                            Text(
                              item.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        Text(item.role, style: theme.textTheme.bodySmall),
                        Text(
                          'Exemples : ${item.examples}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ),
        actions: [
          FilledButton(
            key: const ValueKey('front-ds-atomic-help-close-btn'),
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Widget _buildComponentsTab(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final normalizedQuery = _searchQuery.trim().toLowerCase();

    final filtered = spec.components
        .where((component) {
          if (!component.matchesApplication(effectiveAppId)) return false;
          if (_atomicFilter != null && component.atomicLevel != _atomicFilter) {
            return false;
          }
          if (normalizedQuery.isEmpty) return true;
          return component.technicalName.toLowerCase().contains(
                normalizedQuery,
              ) ||
              component.name.toLowerCase().contains(normalizedQuery) ||
              component.description.toLowerCase().contains(normalizedQuery) ||
              component.testKeyPattern.toLowerCase().contains(normalizedQuery);
        })
        .toList(growable: false);

    final selectedComponent =
        filtered.where((c) => c.id == _selectedComponentId).firstOrNull ??
        filtered.firstOrNull;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: colors.surfaceContainerLow.withValues(alpha: 0.5),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  ChoiceChip(
                    key: const ValueKey('front-ds-filter-all'),
                    label: const Text('Tous'),
                    selected: _atomicFilter == null,
                    onSelected: (_) => setState(() => _atomicFilter = null),
                  ),
                  for (final level in FrontendAtomicLevel.values)
                    ChoiceChip(
                      key: ValueKey('front-ds-filter-${level.name}'),
                      label: Text(level.label),
                      selected: _atomicFilter == level,
                      onSelected: (selected) => setState(
                        () => _atomicFilter = selected ? level : null,
                      ),
                    ),
                  IconButton(
                    key: const ValueKey('front-ds-atomic-help-btn'),
                    visualDensity: VisualDensity.compact,
                    tooltip:
                        'Comprendre la différence entre Atome, Molécule, Organisme et Template',
                    onPressed: () => _showAtomicDesignHelpDialog(context),
                    icon: Icon(
                      Icons.help_outline_rounded,
                      size: 18,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  SizedBox(
                    width: 220,
                    child: TextField(
                      key: const ValueKey('front-ds-search-field'),
                      onChanged: (value) =>
                          setState(() => _searchQuery = value),
                      decoration: const InputDecoration(
                        hintText: 'Rechercher un composant…',
                        prefixIcon: Icon(Icons.search_rounded, size: 18),
                        isDense: true,
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('front-ds-add-component-btn'),
                    onPressed: () => _openComponentEditorDialog(
                      domain: domain,
                      spec: spec,
                      frontApps: frontApps,
                      defaultAppId: effectiveAppId,
                    ),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Nouveau composant'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: filtered.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 12,
                      children: [
                        Icon(
                          Icons.widgets_outlined,
                          size: 36,
                          color: colors.onSurfaceVariant,
                        ),
                        Text(
                          spec.components.isEmpty
                              ? 'Aucun composant UI défini pour « ${domain.name} ».'
                              : 'Aucun composant UI ne correspond aux filtres actifs.',
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                          textAlign: TextAlign.center,
                        ),
                      ],
                    ),
                  ),
                )
              : LayoutBuilder(
                  builder: (context, bounds) {
                    final listWidth = (bounds.maxWidth * 0.34).clamp(
                      210.0,
                      290.0,
                    );
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: listWidth,
                          child: ListView.separated(
                            padding: const EdgeInsets.all(10),
                            itemCount: filtered.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(height: 6),
                            itemBuilder: (context, index) {
                              final comp = filtered[index];
                              final isSelected =
                                  comp.id == selectedComponent?.id;
                              return _buildComponentListTile(
                                context,
                                component: comp,
                                frontApps: frontApps,
                                selected: isSelected,
                                onTap: () => setState(
                                  () => _selectedComponentId = comp.id,
                                ),
                              );
                            },
                          ),
                        ),
                        const VerticalDivider(width: 1, thickness: 1),
                        Expanded(
                          child: selectedComponent == null
                              ? const SizedBox.shrink()
                              : _buildComponentInspector(
                                  context,
                                  domain: domain,
                                  spec: spec,
                                  component: selectedComponent,
                                  frontApps: frontApps,
                                  effectiveAppId: effectiveAppId,
                                ),
                        ),
                      ],
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildComponentListTile(
    BuildContext context, {
    required FrontendUiComponentSpec component,
    required List<Microservice> frontApps,
    required bool selected,
    required VoidCallback onTap,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final app = component.applicationId == null
        ? null
        : frontApps.where((a) => a.id == component.applicationId).firstOrNull;
    final figmaRef = component.figmaRef;

    return Material(
      color: selected
          ? colors.primaryContainer.withValues(alpha: 0.55)
          : colors.surfaceContainerLow,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        key: ValueKey('front-comp-item-${component.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Row(
                children: [
                  SpecChatFocusToggle(itemId: component.id),
                  Expanded(
                    child: Text(
                      component.technicalName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Text(
                      component.atomicLevel.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: colors.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              Text(
                component.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              Wrap(
                spacing: 6,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    app == null ? 'Partagé' : app.name,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  if (figmaRef != null && figmaRef.isNotEmpty)
                    Container(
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
                  if (component.mockups.isNotEmpty)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 2,
                      children: [
                        Icon(
                          Icons.image_outlined,
                          size: 12,
                          color: colors.onSurfaceVariant,
                        ),
                        Text(
                          '${component.mockups.length}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildComponentInspector(
    BuildContext context, {
    required FunctionalDomain domain,
    required FrontendDesignSpec spec,
    required FrontendUiComponentSpec component,
    required List<Microservice> frontApps,
    required String? effectiveAppId,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final app = component.applicationId == null
        ? null
        : frontApps.where((a) => a.id == component.applicationId).firstOrNull;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 12,
                children: [
                  Wrap(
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
                              Text(
                                component.technicalName,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(component.atomicLevel.label),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text('v${component.version}'),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                avatar: Icon(
                                  app == null
                                      ? Icons.devices_rounded
                                      : iconForDomainSystemKind(app.kind),
                                  size: 14,
                                ),
                                label: Text(
                                  app == null
                                      ? 'Tous les fronts (Partagé)'
                                      : '${app.name} (${app.kind.shortLabel})',
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 2),
                          Text(
                            component.name,
                            style: theme.textTheme.bodyMedium?.copyWith(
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
                            keyPrefix: 'front-comp-stage-${component.id}',
                            states: component.states,
                            onStageTap: (stage) => _cycleComponentStage(
                              domain.id,
                              component,
                              stage,
                            ),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('front-comp-edit-btn'),
                            onPressed: () => _openComponentEditorDialog(
                              domain: domain,
                              spec: spec,
                              frontApps: frontApps,
                              existing: component,
                            ),
                            icon: const Icon(Icons.edit_outlined, size: 16),
                            label: const Text('Modifier'),
                          ),
                          IconButton(
                            key: const ValueKey('front-comp-delete-btn'),
                            tooltip: 'Supprimer le composant',
                            onPressed: () =>
                                _confirmDeleteComponent(domain.id, component),
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              color: colors.error,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (component.description.isNotEmpty)
                    Text(
                      component.description,
                      style: theme.textTheme.bodyMedium,
                    ),
                  if (component.variants.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Variantes :',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        for (final variant in component.variants)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            label: Text(variant),
                          ),
                      ],
                    ),
                  if (component.emittedEvents.isNotEmpty)
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Événements :',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        for (final event in component.emittedEvents)
                          Chip(
                            visualDensity: VisualDensity.compact,
                            avatar: const Icon(Icons.bolt_rounded, size: 14),
                            label: Text(event),
                          ),
                      ],
                    ),
                  if (component.testKeyPattern.isNotEmpty ||
                      component.accessibilityNotes.isNotEmpty)
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 4,
                        children: [
                          if (component.testKeyPattern.isNotEmpty)
                            Text(
                              'Clé de test : ${component.testKeyPattern}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          if (component.accessibilityNotes.isNotEmpty)
                            Text(
                              'Accessibilité : ${component.accessibilityNotes}',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ),
          ),
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: 10,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.tune_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Propriétés d’entrée (props) (${component.props.length})',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      OutlinedButton.icon(
                        key: const ValueKey('front-comp-add-prop-btn'),
                        onPressed: () => _openPropEditorDialog(
                          domainId: domain.id,
                          component: component,
                        ),
                        icon: const Icon(Icons.add_rounded, size: 16),
                        label: const Text('Ajouter une prop'),
                      ),
                    ],
                  ),
                  if (component.props.isEmpty)
                    Text(
                      'Aucune propriété déclarée pour ce composant.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    )
                  else
                    for (final (index, prop) in component.props.indexed)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 8,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLow,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Row(
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 2,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      Text(
                                        prop.name,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      Text(
                                        prop.type,
                                        style: theme.textTheme.labelMedium
                                            ?.copyWith(color: colors.primary),
                                      ),
                                      if (prop.required)
                                        Container(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 5,
                                            vertical: 1,
                                          ),
                                          decoration: BoxDecoration(
                                            color: colors.tertiaryContainer,
                                            borderRadius: BorderRadius.circular(
                                              4,
                                            ),
                                          ),
                                          child: Text(
                                            'required',
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  fontSize: 10,
                                                  fontWeight: FontWeight.w700,
                                                  color: colors
                                                      .onTertiaryContainer,
                                                ),
                                          ),
                                        )
                                      else if (prop.defaultValue.isNotEmpty)
                                        Text(
                                          '= ${prop.defaultValue}',
                                          style: theme.textTheme.labelSmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                    ],
                                  ),
                                  if (prop.description.isNotEmpty)
                                    Text(
                                      prop.description,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                            ),
                            IconButton(
                              key: ValueKey('front-comp-prop-edit-$index'),
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Modifier la prop',
                              onPressed: () => _openPropEditorDialog(
                                domainId: domain.id,
                                component: component,
                                existing: prop,
                                editIndex: index,
                              ),
                              icon: const Icon(Icons.edit_outlined, size: 16),
                            ),
                            IconButton(
                              key: ValueKey('front-comp-prop-delete-$index'),
                              visualDensity: VisualDensity.compact,
                              tooltip: 'Supprimer la prop',
                              onPressed: () {
                                final nextProps = <FrontendComponentProp>[
                                  for (final (i, item)
                                      in component.props.indexed)
                                    if (i != index) item,
                                ];
                                unawaited(
                                  widget.controller.upsertFrontendComponent(
                                    domain.id,
                                    component.copyWith(props: nextProps),
                                  ),
                                );
                              },
                              icon: Icon(
                                Icons.delete_outline_rounded,
                                size: 16,
                                color: colors.error,
                              ),
                            ),
                          ],
                        ),
                      ),
                ],
              ),
            ),
          ),
          FigmaReferenceEditorCard(
            keyPrefix: 'front-comp',
            title: 'Composant maître Figma (MCP)',
            subtitle:
                'Associez le nœud Figma correspondant à ${component.technicalName}.',
            reference: component.figmaRef,
            urlLauncher: widget.urlLauncher,
            onSaved: (nextRef) => unawaited(
              widget.controller.upsertFrontendComponent(
                domain.id,
                nextRef == null
                    ? component.copyWith(clearFigmaRef: true)
                    : component.copyWith(figmaRef: nextRef),
              ),
            ),
          ),
          MockupSnapshotsGalleryCard(
            keyPrefix: 'front-comp',
            controller: widget.controller,
            mockups: component.mockups,
            pickAttachments: widget.pickAttachments,
            pasteAttachments: widget.pasteAttachments,
            onMockupsChanged: (nextMockups) => unawaited(
              widget.controller.upsertFrontendComponent(
                domain.id,
                component.copyWith(mockups: nextMockups),
              ),
            ),
            onAnalyzeWithAi: (mockups) {
              if (_chatFraction <= 0) {
                setState(() => _chatFraction = _defaultChatFraction);
              }
              unawaited(
                widget.controller.sendFrontendDesignMessage(
                  domainId: domain.id,
                  mode: FrontendDesignWorkspaceMode.designSystem,
                  targetApplicationId: effectiveAppId,
                  text:
                      'Analyse visuellement les maquettes du composant UI « ${component.name} » (${component.technicalName}) et enrichis ses props typées, variantes, événements émis, accessibilité WCAG et tokens associés.',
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

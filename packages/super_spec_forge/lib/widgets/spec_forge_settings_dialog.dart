/// Fenêtre Paramètres de `super_spec_forge` ([SpecForgeSettingsDialog]) : un
/// menu de rubriques, avec la valeur actuelle de chacune, et la rubrique ouverte.
///
/// Rubriques, dans l'ordre (certaines dépendent de ce que l'hôte fournit) :
/// Workspace, IA et clés API, Questions du chat, Recherche, Index SQLite, Style
/// et Page en cours.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/hybrid_search_models.dart';
import '../models/spec_forge_page_visibility.dart';
import '../services/ai_provider_settings_controller.dart';
import '../services/gemini_fallback_api_key_controller.dart';
import '../services/search/embedding_provider.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_forge_page_visibility_controller.dart';
import '../services/spec_forge_prism_controller.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_page_visibility_tab.dart';
import 'spec_forge_sqlite_index_tab.dart';
import 'spec_workspace_selector_dialog.dart';
import 'wizard_dialog_widgets.dart';

/// Rubriques de la fenêtre, dans l'ordre du menu.
enum _SettingsSection {
  workspace(
    id: 'workspace',
    icon: Icons.folder_copy_outlined,
    label: 'Workspace',
    description: 'Le dossier Git où vos projets sont enregistrés.',
    footer: 'Changer de workspace ferme cette fenêtre.',
  ),
  provider(
    id: 'gemini',
    icon: Icons.vpn_key_outlined,
    label: 'IA et clés API',
    description: 'Le fournisseur qui répond à toutes vos demandes IA.',
    footer:
        'Le fournisseur change aussitôt. Ce que vous saisissez doit être '
        'enregistré.',
  ),
  chat(
    id: 'chat',
    icon: Icons.person_outline_rounded,
    label: 'Questions du chat',
    description:
        'Votre métier et votre niveau : tous les chats IA y adaptent leur '
        'vocabulaire et la profondeur de leurs questions.',
    footer: _immediate,
  ),
  search(
    id: 'search',
    icon: Icons.manage_search_rounded,
    label: 'Recherche',
    description:
        'La recherche par mots fonctionne toujours, sur ce poste. La recherche '
        'par le sens la complète : projets, impacts, briefs, doublons et '
        'serveur MCP.',
    footer: 'Ce que vous saisissez doit être appliqué.',
  ),
  sqlite(
    id: 'sqlite',
    icon: Icons.storage_outlined,
    label: 'Index SQLite',
    description: 'L’état de l’index de recherche, son entretien et un essai.',
    footer: 'L’index se reconstruit à partir de vos projets.',
  ),
  style(
    id: 'style',
    icon: Icons.palette_outlined,
    label: 'Style',
    description: 'Le thème et la couleur principale de l’application.',
    footer: _immediate,
  ),
  page(
    id: 'page-config',
    icon: Icons.tune_rounded,
    label: 'Page en cours',
    description: 'Ce que la page ouverte montre à chaque profil.',
    footer: _immediate,
  );

  const _SettingsSection({
    required this.id,
    required this.icon,
    required this.label,
    required this.description,
    required this.footer,
  });

  static const String _immediate = 'Chaque réglage s’applique aussitôt.';

  final String id;
  final IconData icon;
  final String label;
  final String description;

  /// Ce qui s'applique aussitôt et ce qui reste à enregistrer.
  final String footer;
}

/// Boîte de dialogue unifiée de paramètres ouverte depuis la molette de l'AppBar.
class SpecForgeSettingsDialog extends StatefulWidget {
  /// Crée la fenêtre Paramètres.
  const SpecForgeSettingsDialog({
    required this.geminiApiKeyController,
    this.themeSettingsListenable,
    this.defaultSeedColor = const Color(0xFF3F51B5),
    this.onThemeSettingsChanged,
    this.workspaceController,
    this.pickDirectory,
    this.openInFileExplorer,
    this.onWorkspaceChanged,
    this.aiProviderController,
    this.claudeApiKeyController,
    this.openAiApiKeyController,
    this.onAiProviderChanged,
    this.pageVisibilityDescriptor,
    this.pageVisibilityController,
    this.prismController,
    this.defaultThemeMode = ThemeMode.system,
    this.resolveEnvApiKey,
    this.resolveClaudeEnvApiKey,
    this.resolveOpenAiEnvApiKey,
    this.claudeCliClient,
    this.openAiClient,
    this.title = 'Que voulez-vous régler ?',
    super.key,
  });

  /// Contrôleur principal gérant le workspace actif (ajoute les rubriques
  /// Workspace et Index SQLite lorsqu'il est fourni).
  final SpecForgeController? workspaceController;

  /// Sélecteur de dossier injectable pour la rubrique Workspace.
  final DirectoryPickerCallback? pickDirectory;

  /// Lanceur injectable de l'explorateur OS pour la rubrique Workspace.
  final DirectoryExplorerLauncher? openInFileExplorer;

  /// Callback appelé après un changement ou une création de workspace.
  final VoidCallback? onWorkspaceChanged;

  /// Source réactive des paramètres de thème courants (ajoute la rubrique Style).
  final ValueListenable<AppThemeSettings>? themeSettingsListenable;

  /// Couleur seed par défaut pour la réinitialisation du style.
  final Color defaultSeedColor;

  /// Mode de thème par défaut (`ThemeMode.system`).
  final ThemeMode defaultThemeMode;

  /// Callback appelé immédiatement lors d'une modification de style.
  final ValueChanged<AppThemeSettings>? onThemeSettingsChanged;

  /// Contrôleur réactif de la clé API Gemini de repli.
  final GeminiFallbackApiKeyController geminiApiKeyController;

  /// Contrôleur réactif du fournisseur IA actif et du chemin CLI Claude.
  final SpecAiProviderSettingsController? aiProviderController;

  /// Contrôleur réactif de la clé API Anthropic (Claude).
  final ClaudeFallbackApiKeyController? claudeApiKeyController;

  /// Contrôleur réactif de la clé API OpenAI / serveur compatible.
  final OpenAiFallbackApiKeyController? openAiApiKeyController;

  /// Callback optionnel notifié lorsque le fournisseur actif change.
  final ValueChanged<SpecAiProvider>? onAiProviderChanged;

  /// Descripteur de la page active (ajoute la rubrique « Page en cours »).
  final SpecForgePageVisibilityDescriptor? pageVisibilityDescriptor;

  /// Contrôleur persistant des réglages de visibilité par page et par profil.
  final SpecForgePageVisibilityController? pageVisibilityController;

  /// Contrôleur du prisme actif (pré-sélectionne le profil actif dans la rubrique page).
  final SpecForgePrismController? prismController;

  /// Résolveur optionnel de la clé d'environnement Gemini (injectable pour les tests).
  final Future<String> Function()? resolveEnvApiKey;

  /// Résolveur optionnel de la clé d'environnement Anthropic (injectable pour les tests).
  final Future<String> Function()? resolveClaudeEnvApiKey;

  /// Résolveur optionnel de la clé d'environnement OpenAI (injectable pour les tests).
  final Future<String> Function()? resolveOpenAiEnvApiKey;

  /// Client CLI Claude optionnel pour le diagnostic de disponibilité (injectable pour les tests).
  final ClaudeCliClient? claudeCliClient;

  /// Client REST OpenAI / compatible optionnel pour le test de connexion (injectable pour les tests).
  final OpenAiRestClient? openAiClient;

  /// Titre de la boîte de dialogue.
  final String title;

  /// Ouvre la fenêtre Paramètres.
  static Future<void> show(
    BuildContext context, {
    required GeminiFallbackApiKeyController geminiApiKeyController,
    ValueListenable<AppThemeSettings>? settingsListenable,
    Color defaultSeedColor = const Color(0xFF3F51B5),
    ValueChanged<AppThemeSettings>? onThemeSettingsChanged,
    SpecForgeController? workspaceController,
    DirectoryPickerCallback? pickDirectory,
    DirectoryExplorerLauncher? openInFileExplorer,
    VoidCallback? onWorkspaceChanged,
    SpecAiProviderSettingsController? aiProviderController,
    ClaudeFallbackApiKeyController? claudeApiKeyController,
    OpenAiFallbackApiKeyController? openAiApiKeyController,
    ValueChanged<SpecAiProvider>? onAiProviderChanged,
    SpecForgePageVisibilityDescriptor? pageVisibilityDescriptor,
    SpecForgePageVisibilityController? pageVisibilityController,
    SpecForgePrismController? prismController,
    ThemeMode defaultThemeMode = ThemeMode.system,
    Future<String> Function()? resolveEnvApiKey,
    Future<String> Function()? resolveClaudeEnvApiKey,
    Future<String> Function()? resolveOpenAiEnvApiKey,
    ClaudeCliClient? claudeCliClient,
    OpenAiRestClient? openAiClient,
    String title = 'Que voulez-vous régler ?',
  }) => showDialog<void>(
    context: context,
    builder: (_) => SpecForgeSettingsDialog(
      themeSettingsListenable: settingsListenable,
      defaultSeedColor: defaultSeedColor,
      defaultThemeMode: defaultThemeMode,
      onThemeSettingsChanged: onThemeSettingsChanged,
      geminiApiKeyController: geminiApiKeyController,
      workspaceController: workspaceController,
      pickDirectory: pickDirectory,
      openInFileExplorer: openInFileExplorer,
      onWorkspaceChanged: onWorkspaceChanged,
      aiProviderController: aiProviderController,
      claudeApiKeyController: claudeApiKeyController,
      openAiApiKeyController: openAiApiKeyController,
      onAiProviderChanged: onAiProviderChanged,
      pageVisibilityDescriptor: pageVisibilityDescriptor,
      pageVisibilityController: pageVisibilityController,
      prismController: prismController,
      resolveEnvApiKey: resolveEnvApiKey,
      resolveClaudeEnvApiKey: resolveClaudeEnvApiKey,
      resolveOpenAiEnvApiKey: resolveOpenAiEnvApiKey,
      claudeCliClient: claudeCliClient,
      openAiClient: openAiClient,
      title: title,
    ),
  );

  @override
  State<SpecForgeSettingsDialog> createState() =>
      _SpecForgeSettingsDialogState();
}

class _SpecForgeSettingsDialogState extends State<SpecForgeSettingsDialog> {
  late _SettingsSection _section = _sections.first;
  late final TextEditingController _keyController;
  late final TextEditingController _geminiModelController;
  late final TextEditingController _claudeKeyController;
  late final TextEditingController _claudeCliPathController;
  late final TextEditingController _openAiBaseUrlController;
  late final TextEditingController _openAiModelController;
  late final TextEditingController _openAiKeyController;
  late final TextEditingController _embeddingGeminiModelController;
  late final TextEditingController _embeddingOpenAiUrlController;
  late final TextEditingController _embeddingOpenAiModelController;

  SpecAiProviderSettingsController? _ownedAiProviderController;
  ClaudeFallbackApiKeyController? _ownedClaudeKeyController;
  OpenAiFallbackApiKeyController? _ownedOpenAiKeyController;

  bool _obscureKey = true;
  bool _obscureClaudeKey = true;
  bool _obscureOpenAiKey = true;
  String _envApiKey = '';
  String _claudeEnvApiKey = '';
  String _openAiEnvApiKey = '';
  String? _feedbackMessage;
  String? _geminiModelFeedback;
  String? _claudeFeedback;
  String? _cliPathFeedback;
  String? _openAiFeedback;
  bool _checkingCli = false;
  ClaudeCliAvailability? _cliAvailability;
  bool _checkingOpenAi = false;
  OpenAiConnectionStatus? _openAiStatus;
  bool _checkingEmbedding = false;
  EmbeddingConnectionStatus? _embeddingStatus;
  bool _rebuildingIndex = false;

  SpecAiProviderSettingsController get _effectiveAiProviderController =>
      widget.aiProviderController ??
      (_ownedAiProviderController ??= SpecAiProviderSettingsController(
        persist: false,
      ));

  ClaudeFallbackApiKeyController get _effectiveClaudeKeyController =>
      widget.claudeApiKeyController ??
      (_ownedClaudeKeyController ??= ClaudeFallbackApiKeyController(
        persist: false,
      ));

  OpenAiFallbackApiKeyController get _effectiveOpenAiKeyController =>
      widget.openAiApiKeyController ??
      (_ownedOpenAiKeyController ??= OpenAiFallbackApiKeyController(
        persist: false,
      ));

  bool _isAvailable(_SettingsSection section) => switch (section) {
    _SettingsSection.workspace ||
    _SettingsSection.sqlite => widget.workspaceController != null,
    _SettingsSection.style =>
      widget.themeSettingsListenable != null &&
          widget.onThemeSettingsChanged != null,
    _SettingsSection.page =>
      widget.pageVisibilityDescriptor != null &&
          widget.pageVisibilityController != null,
    _SettingsSection.provider ||
    _SettingsSection.chat ||
    _SettingsSection.search => true,
  };

  List<_SettingsSection> get _sections =>
      _SettingsSection.values.where(_isAvailable).toList(growable: false);

  @override
  void initState() {
    super.initState();
    _keyController = TextEditingController(
      text: widget.geminiApiKeyController.value,
    );
    _geminiModelController = TextEditingController(
      text: _effectiveAiProviderController.value.geminiModel,
    );
    _claudeKeyController = TextEditingController(
      text: _effectiveClaudeKeyController.value,
    );
    _claudeCliPathController = TextEditingController(
      text: _effectiveAiProviderController.value.claudeCliPath,
    );
    _openAiBaseUrlController = TextEditingController(
      text: _effectiveAiProviderController.value.openAiBaseUrl,
    );
    _openAiModelController = TextEditingController(
      text: _effectiveAiProviderController.value.openAiModel,
    );
    _openAiKeyController = TextEditingController(
      text: _effectiveOpenAiKeyController.value,
    );
    final emb = _effectiveAiProviderController.value.embeddingSettings;
    _embeddingGeminiModelController = TextEditingController(
      text: emb.geminiModel,
    );
    _embeddingOpenAiUrlController = TextEditingController(
      text: emb.openAiBaseUrl,
    );
    _embeddingOpenAiModelController = TextEditingController(
      text: emb.openAiModel,
    );
    _envApiKey = _readSyncEnvKey('GEMINI_API_KEY', widget.resolveEnvApiKey);
    _claudeEnvApiKey = _readSyncEnvKey(
      'ANTHROPIC_API_KEY',
      widget.resolveClaudeEnvApiKey,
    );
    _openAiEnvApiKey = _readSyncEnvKey(
      'OPENAI_API_KEY',
      widget.resolveOpenAiEnvApiKey,
    );
    if (_envApiKey.isEmpty || widget.resolveEnvApiKey != null) {
      unawaited(_refreshEnvKey());
    }
    if (_claudeEnvApiKey.isEmpty || widget.resolveClaudeEnvApiKey != null) {
      unawaited(_refreshClaudeEnvKey());
    }
    if (_openAiEnvApiKey.isEmpty || widget.resolveOpenAiEnvApiKey != null) {
      unawaited(_refreshOpenAiEnvKey());
    }
    if (_effectiveAiProviderController.value.provider ==
        SpecAiProvider.claudeCli) {
      unawaited(_checkClaudeCliAvailability());
    }
  }

  String _readSyncEnvKey(
    String name,
    Future<String> Function()? customResolver,
  ) {
    if (customResolver != null) return '';
    if (!dotenv.isInitialized) return '';
    return (dotenv.env[name] ?? '').trim();
  }

  Future<void> _refreshEnvKey() async {
    try {
      final resolved =
          (await (widget.resolveEnvApiKey ?? resolveGeminiApiKey)()).trim();
      if (!mounted) return;
      if (resolved != _envApiKey) {
        setState(() => _envApiKey = resolved);
      }
    } catch (_) {
      // Ignore les erreurs de résolution en environnement restreint.
    }
  }

  Future<void> _refreshClaudeEnvKey() async {
    try {
      final resolved =
          (await (widget.resolveClaudeEnvApiKey ?? resolveClaudeApiKey)())
              .trim();
      if (!mounted) return;
      if (resolved != _claudeEnvApiKey) {
        setState(() => _claudeEnvApiKey = resolved);
      }
    } catch (_) {}
  }

  Future<void> _refreshOpenAiEnvKey() async {
    try {
      final resolved =
          (await (widget.resolveOpenAiEnvApiKey ?? resolveOpenAiApiKey)())
              .trim();
      if (!mounted) return;
      if (resolved != _openAiEnvApiKey) {
        setState(() => _openAiEnvApiKey = resolved);
      }
    } catch (_) {}
  }

  Future<void> _testOpenAiConnection() async {
    if (_checkingOpenAi) return;
    setState(() => _checkingOpenAi = true);
    try {
      final client = widget.openAiClient ?? OpenAiRestClient.instance;
      final baseUrl = _openAiBaseUrlController.text.trim();
      final typedKey = _openAiKeyController.text.trim();
      final effectiveBaseUrl = OpenAiRestClient.normalizeBaseUrl(baseUrl);
      final isOfficial = OpenAiRestClient.isOfficialOpenAiEndpoint(
        effectiveBaseUrl,
      );
      final String? explicitKey;
      if (typedKey.isNotEmpty) {
        explicitKey = typedKey;
      } else if (!isOfficial) {
        explicitKey = '';
      } else {
        explicitKey = null;
      }
      final result = await client.testConnection(
        baseUrlOverride: baseUrl.isEmpty
            ? OpenAiRestClient.defaultBaseUrl
            : baseUrl,
        apiKey: explicitKey,
      );
      if (!mounted) return;
      setState(() => _openAiStatus = result);
    } finally {
      if (mounted) {
        setState(() => _checkingOpenAi = false);
      }
    }
  }

  Future<void> _checkClaudeCliAvailability() async {
    if (_checkingCli) return;
    setState(() => _checkingCli = true);
    try {
      final client = widget.claudeCliClient ?? ClaudeCliClient.instance;
      final customPath = _claudeCliPathController.text.trim();
      final result = await client.detectAvailability(
        executableOverride: customPath.isEmpty ? null : customPath,
      );
      if (!mounted) return;
      setState(() => _cliAvailability = result);
    } finally {
      if (mounted) {
        setState(() => _checkingCli = false);
      }
    }
  }

  @override
  void dispose() {
    _ownedAiProviderController?.dispose();
    _ownedClaudeKeyController?.dispose();
    _ownedOpenAiKeyController?.dispose();
    _keyController.dispose();
    _geminiModelController.dispose();
    _claudeKeyController.dispose();
    _claudeCliPathController.dispose();
    _openAiBaseUrlController.dispose();
    _openAiModelController.dispose();
    _openAiKeyController.dispose();
    _embeddingGeminiModelController.dispose();
    _embeddingOpenAiUrlController.dispose();
    _embeddingOpenAiModelController.dispose();
    super.dispose();
  }

  void _saveFallbackKey() {
    final next = _keyController.text.trim();
    widget.geminiApiKeyController.setApiKey(next);
    setState(() {
      _keyController.text = next;
      _feedbackMessage = next.isEmpty
          ? 'Clé de repli supprimée.'
          : 'Clé de repli enregistrée.';
    });
  }

  void _clearFallbackKey() {
    widget.geminiApiKeyController.clear();
    setState(() {
      _keyController.clear();
      _feedbackMessage = 'Clé de repli supprimée.';
    });
  }

  void _saveGeminiModel() {
    final next = _geminiModelController.text.trim();
    _effectiveAiProviderController.setGeminiModel(next);
    setState(() {
      _geminiModelController.text = next;
      _geminiModelFeedback = next.isEmpty
          ? 'Sélection automatique restaurée.'
          : 'Modèle « $next » enregistré.';
    });
  }

  void _applyGeminiModelPreset({required String model, required String label}) {
    final trimmed = model.trim();
    _effectiveAiProviderController.setGeminiModel(trimmed);
    setState(() {
      _geminiModelController.text = trimmed;
      _geminiModelFeedback = trimmed.isEmpty
          ? 'Sélection automatique restaurée.'
          : 'Modèle « $label » sélectionné.';
    });
  }

  void _saveClaudeKey() {
    final next = _claudeKeyController.text.trim();
    _effectiveClaudeKeyController.setApiKey(next);
    setState(() {
      _claudeKeyController.text = next;
      _claudeFeedback = next.isEmpty
          ? 'Clé Anthropic supprimée.'
          : 'Clé Anthropic enregistrée.';
    });
  }

  void _clearClaudeKey() {
    _effectiveClaudeKeyController.clear();
    setState(() {
      _claudeKeyController.clear();
      _claudeFeedback = 'Clé Anthropic supprimée.';
    });
  }

  void _saveClaudeCliPath() {
    final next = _claudeCliPathController.text.trim();
    _effectiveAiProviderController.setClaudeCliPath(next);
    setState(() {
      _claudeCliPathController.text = next;
      _cliPathFeedback = next.isEmpty
          ? 'Chemin par défaut (`claude`) restauré.'
          : 'Chemin CLI enregistré.';
    });
    unawaited(_checkClaudeCliAvailability());
  }

  void _clearClaudeCliPath() {
    _effectiveAiProviderController.setClaudeCliPath('');
    setState(() {
      _claudeCliPathController.clear();
      _cliPathFeedback = 'Chemin par défaut (`claude`) restauré.';
    });
    unawaited(_checkClaudeCliAvailability());
  }

  void _saveOpenAiSettings() {
    final nextBaseUrl = _openAiBaseUrlController.text.trim();
    final nextModel = _openAiModelController.text.trim();
    final nextKey = _openAiKeyController.text.trim();
    _effectiveAiProviderController.setOpenAiConfig(
      baseUrl: nextBaseUrl,
      model: nextModel,
    );
    _effectiveOpenAiKeyController.setApiKey(nextKey);
    setState(() {
      _openAiBaseUrlController.text = nextBaseUrl;
      _openAiModelController.text = nextModel;
      _openAiKeyController.text = nextKey;
      _openAiFeedback = 'Configuration OpenAI / compatible enregistrée.';
    });
  }

  void _applyOpenAiPreset({
    required String baseUrl,
    required String label,
    String? model,
  }) {
    final trimmed = baseUrl.trim();
    final currentModel = _openAiModelController.text.trim();
    final String? nextModel;
    if (model != null) {
      nextModel = model.trim();
    } else if (currentModel == 'strata') {
      nextModel = '';
    } else {
      nextModel = null;
    }
    _effectiveAiProviderController.setOpenAiConfig(
      baseUrl: trimmed,
      model: nextModel,
    );
    setState(() {
      _openAiBaseUrlController.text = trimmed;
      if (nextModel != null) {
        _openAiModelController.text = nextModel;
      }
      _openAiStatus = null;
      _openAiFeedback = 'Préset $label appliqué.';
    });
  }

  void _clearOpenAiKey() {
    _effectiveOpenAiKeyController.clear();
    setState(() {
      _openAiKeyController.clear();
      _openAiFeedback = 'Clé OpenAI supprimée.';
    });
  }

  void _resetOpenAiEndpoint() {
    _effectiveAiProviderController.setOpenAiConfig(baseUrl: '', model: '');
    setState(() {
      _openAiBaseUrlController.clear();
      _openAiModelController.clear();
      _openAiStatus = null;
      _openAiFeedback = 'Endpoint officiel OpenAI restauré.';
    });
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([
      widget.themeSettingsListenable,
      _effectiveAiProviderController,
    ]),
    builder: (context, _) {
      final themeDefaults = AppThemeSettings(
        themeMode: widget.defaultThemeMode,
        seedColor: widget.defaultSeedColor.withValues(alpha: 1),
      );
      return WizardDialog(
        key: const ValueKey('theme-settings-dialog'),
        icon: Icons.settings_outlined,
        title: widget.title,
        subtitle: 'Paramètres de SuperSpecForge',
        onClose: () => Navigator.of(context).pop(),
        bodyBuilder: _buildBody,
        footer: WizardFooter(
          message: _section.footer,
          actions: [
            if (_section == _SettingsSection.style)
              TextButton(
                key: const ValueKey('theme-settings-reset-btn'),
                onPressed: widget.themeSettingsListenable!.value == themeDefaults
                    ? null
                    : () => widget.onThemeSettingsChanged!(themeDefaults),
                child: const Text('Réinitialiser'),
              ),
            FilledButton(
              key: const ValueKey('theme-settings-close-btn'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
    },
  );

  Widget _buildBody(BuildContext context, bool wide) {
    final colors = Theme.of(context).colorScheme;
    final entries = [
      for (final section in _sections)
        _SettingsMenuEntry(
          key: ValueKey('spec-forge-settings-tab-${section.id}'),
          section: section,
          value: wide ? _currentValue(section) : null,
          isSelected: section == _section,
          onTap: () => setState(() => _section = section),
        ),
    ];
    final content = SingleChildScrollView(
      // Une clé par rubrique : chacune s'ouvre en haut.
      key: ValueKey('spec-forge-settings-content-${_section.id}'),
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _buildSectionHeader(context),
          const SizedBox(height: 18),
          _buildSectionContent(context),
        ],
      ),
    );
    if (!wide) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            key: const ValueKey('spec-forge-settings-menu'),
            color: SpecForgeGlass.fill(colors),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Wrap(spacing: 4, runSpacing: 4, children: entries),
          ),
          Expanded(child: content),
        ],
      );
    }
    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: const ValueKey('spec-forge-settings-menu'),
          width: 264,
          decoration: BoxDecoration(
            color: SpecForgeGlass.fill(colors),
            border: Border(right: BorderSide(color: colors.outlineVariant)),
          ),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 4,
              children: entries,
            ),
          ),
        ),
        Expanded(child: content),
      ],
    );
  }

  /// Réglage en vigueur, rappelé sous le nom de la rubrique.
  String _currentValue(_SettingsSection section) {
    final ai = _effectiveAiProviderController.value;
    return switch (section) {
      _SettingsSection.workspace =>
        widget.workspaceController!.workspaceMetadata?.name ??
            'Dossier de vos projets',
      _SettingsSection.provider => 'Avec ${ai.provider.shortLabel}',
      _SettingsSection.chat => '${ai.chatRole.label} · ${ai.chatLevel.label}',
      _SettingsSection.search => switch (ai.embeddingSettings.mode) {
        EmbeddingProviderMode.auto => 'Selon le fournisseur IA',
        EmbeddingProviderMode.disabled => 'Par mots seulement',
        EmbeddingProviderMode.gemini => 'Par le sens, avec Gemini',
        EmbeddingProviderMode.openAiCompatible =>
          'Par le sens, OpenAI ou local',
      },
      _SettingsSection.sqlite => 'État et entretien',
      _SettingsSection.style => switch (widget
          .themeSettingsListenable!
          .value
          .themeMode) {
        ThemeMode.light => 'Thème clair',
        ThemeMode.dark => 'Thème sombre',
        ThemeMode.system => 'Thème du système',
      },
      _SettingsSection.page => 'Affichage par profil',
    };
  }

  Widget _buildSectionHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          _section.label,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          _section.description,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }

  Widget _buildSectionContent(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final ai = _effectiveAiProviderController.value;
    return switch (_section) {
      _SettingsSection.workspace => SpecWorkspaceSelectorContent(
        controller: widget.workspaceController!,
        pickDirectory: widget.pickDirectory,
        openInFileExplorer: widget.openInFileExplorer,
        onWorkspaceChanged: () {
          widget.onWorkspaceChanged?.call();
          if (mounted) Navigator.of(this.context).pop();
        },
      ),
      _SettingsSection.provider => _buildProviderSection(
        context,
        theme,
        colors,
        ai,
      ),
      _SettingsSection.chat => _buildChatAudienceSection(theme, colors, ai),
      _SettingsSection.search => _buildHybridSearchSection(theme, colors, ai),
      _SettingsSection.sqlite => SpecForgeSqliteIndexTab(
        controller: widget.workspaceController!,
        openInFileExplorer: widget.openInFileExplorer,
      ),
      _SettingsSection.style => ThemeSettingsContent(
        settingsListenable: widget.themeSettingsListenable!,
        defaultSeedColor: widget.defaultSeedColor,
        onChanged: widget.onThemeSettingsChanged!,
      ),
      _SettingsSection.page => SpecForgePageVisibilityTab(
        descriptor: widget.pageVisibilityDescriptor!,
        visibilityController: widget.pageVisibilityController!,
        prismController: widget.prismController,
      ),
    };
  }

  void _selectProvider(SpecAiProvider next) {
    if (next == _effectiveAiProviderController.value.provider) return;
    _effectiveAiProviderController.setProvider(next);
    widget.onAiProviderChanged?.call(next);
    if (next == SpecAiProvider.claudeCli && _cliAvailability == null) {
      unawaited(_checkClaudeCliAvailability());
    }
  }

  Widget _buildProviderSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    SpecAiProviderSettings aiSettings,
  ) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      WizardCardGrid(
        key: const ValueKey('spec-forge-provider-selector'),
        minCardWidth: 180,
        maxColumns: 4,
        children: [
          for (final provider in SpecAiProvider.values)
            Semantics(
              selected: provider == aiSettings.provider,
              button: true,
              child: WizardCard(
                isSelected: provider == aiSettings.provider,
                onTap: () => _selectProvider(provider),
                child: _ProviderCardContent(
                  provider: provider,
                  isSelected: provider == aiSettings.provider,
                ),
              ),
            ),
        ],
      ),
      const SizedBox(height: 18),
      switch (aiSettings.provider) {
        SpecAiProvider.gemini => _buildGeminiApiKeyTab(
          context,
          theme,
          scheme,
          aiSettings,
        ),
        SpecAiProvider.claudeApi => _buildClaudeApiSection(theme, scheme),
        SpecAiProvider.claudeCli => _buildClaudeCliSection(theme, scheme),
        SpecAiProvider.openAi => _buildOpenAiSection(theme, scheme, aiSettings),
      },
    ],
  );

  Widget _buildChatAudienceSection(
    ThemeData theme,
    ColorScheme scheme,
    SpecAiProviderSettings aiSettings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text('Métier / Rôle', style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        Wrap(
          key: const ValueKey('spec-forge-chat-role-selector'),
          spacing: 6,
          runSpacing: 6,
          children: [
            for (final role in SpecAiChatRole.values)
              ChoiceChip(
                key: ValueKey('spec-forge-chat-role-${role.id}'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                label: Text(role.label, style: const TextStyle(fontSize: 12)),
                tooltip: role.description,
                selected: aiSettings.chatRole == role,
                onSelected: (selected) {
                  if (!selected) return;
                  _effectiveAiProviderController.setChatRole(role);
                },
              ),
          ],
        ),
        const SizedBox(height: 12),
        Text('Niveau d’expertise', style: theme.textTheme.labelMedium),
        const SizedBox(height: 6),
        SegmentedButton<SpecAiChatLevel>(
          key: const ValueKey('spec-forge-chat-level-selector'),
          showSelectedIcon: false,
          segments: [
            for (final level in SpecAiChatLevel.values)
              ButtonSegment<SpecAiChatLevel>(
                value: level,
                label: Text(level.label),
                tooltip: level.description,
              ),
          ],
          selected: <SpecAiChatLevel>{aiSettings.chatLevel},
          onSelectionChanged: (selection) {
            if (selection.isEmpty) return;
            _effectiveAiProviderController.setChatLevel(selection.single);
          },
        ),
        const SizedBox(height: 8),
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(8),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Text(
            '${aiSettings.chatRole.label} (${aiSettings.chatLevel.label}) : '
            '${aiSettings.chatRole.description} — ${aiSettings.chatLevel.description}.',
            key: const ValueKey('spec-forge-chat-audience-summary'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }

  void _applyEmbeddingSettings(EmbeddingSettings next) {
    _effectiveAiProviderController.setEmbeddingSettings(next);
    widget.workspaceController?.setAiProviderSettings(
      _effectiveAiProviderController.value,
    );
  }

  Future<void> _testEmbeddingConnection() async {
    if (_checkingEmbedding) return;
    setState(() {
      _checkingEmbedding = true;
      _embeddingStatus = null;
    });
    try {
      final controller = widget.workspaceController;
      final status = controller != null
          ? await controller.testEmbeddingConnection()
          : await RoutingEmbeddingProvider(
              settingsReader: () => _effectiveAiProviderController.value,
            ).testConnection();
      if (!mounted) return;
      setState(() => _embeddingStatus = status);
    } finally {
      if (mounted) setState(() => _checkingEmbedding = false);
    }
  }

  Future<void> _rebuildWorkspaceIndex({required bool forceReembed}) async {
    final controller = widget.workspaceController;
    if (controller == null || _rebuildingIndex) return;
    setState(() => _rebuildingIndex = true);
    try {
      await controller.rebuildSearchIndex(forceReembed: forceReembed);
    } finally {
      if (mounted) setState(() => _rebuildingIndex = false);
    }
  }

  Widget _buildHybridSearchSection(
    ThemeData theme,
    ColorScheme scheme,
    SpecAiProviderSettings aiSettings,
  ) {
    final emb = aiSettings.embeddingSettings;
    final workspaceController = widget.workspaceController;

    return Column(
      key: const ValueKey('spec-forge-hybrid-search-section'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        SegmentedButton<EmbeddingProviderMode>(
          key: const ValueKey('spec-forge-embedding-mode-selector'),
          segments: <ButtonSegment<EmbeddingProviderMode>>[
            for (final mode in EmbeddingProviderMode.values)
              ButtonSegment<EmbeddingProviderMode>(
                value: mode,
                label: Text(
                  switch (mode) {
                    EmbeddingProviderMode.auto => 'Auto',
                    EmbeddingProviderMode.disabled => 'Mots seuls',
                    EmbeddingProviderMode.gemini => 'Gemini',
                    EmbeddingProviderMode.openAiCompatible => 'OpenAI / Local',
                  },
                ),
                tooltip: mode.description,
              ),
          ],
          selected: <EmbeddingProviderMode>{emb.mode},
          onSelectionChanged: (selection) {
            if (selection.isEmpty) return;
            _applyEmbeddingSettings(emb.copyWith(mode: selection.single));
          },
        ),
        const SizedBox(height: 8),
        Text(
          emb.mode.description,
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        if (emb.mode == EmbeddingProviderMode.gemini ||
            (emb.mode == EmbeddingProviderMode.auto &&
                aiSettings.provider == SpecAiProvider.gemini)) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: TextField(
                  key: const ValueKey('spec-forge-embedding-gemini-model'),
                  controller: _embeddingGeminiModelController,
                  decoration: const InputDecoration(
                    labelText: 'Modèle Gemini Embeddings',
                    hintText: EmbeddingSettings.defaultGeminiModel,
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () {
                  final val = _embeddingGeminiModelController.text.trim();
                  _applyEmbeddingSettings(
                    emb.copyWith(
                      geminiModel: val.isEmpty
                          ? EmbeddingSettings.defaultGeminiModel
                          : val,
                    ),
                  );
                },
                child: const Text('Appliquer'),
              ),
            ],
          ),
        ],
        if (emb.mode == EmbeddingProviderMode.openAiCompatible ||
            (emb.mode == EmbeddingProviderMode.auto &&
                aiSettings.provider == SpecAiProvider.openAi)) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                flex: 3,
                child: TextField(
                  key: const ValueKey('spec-forge-embedding-openai-url'),
                  controller: _embeddingOpenAiUrlController,
                  decoration: const InputDecoration(
                    labelText: 'URL endpoint /v1/embeddings (optionnel)',
                    hintText: 'http://127.0.0.1:11434/v1',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                flex: 2,
                child: TextField(
                  key: const ValueKey('spec-forge-embedding-openai-model'),
                  controller: _embeddingOpenAiModelController,
                  decoration: const InputDecoration(
                    labelText: 'Modèle d’embeddings',
                    hintText: 'nomic-embed-text',
                    isDense: true,
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.tonal(
                onPressed: () {
                  _applyEmbeddingSettings(
                    emb.copyWith(
                      openAiBaseUrl: _embeddingOpenAiUrlController.text.trim(),
                      openAiModel: _embeddingOpenAiModelController.text.trim(),
                    ),
                  );
                },
                child: const Text('Appliquer'),
              ),
            ],
          ),
        ],
        const SizedBox(height: 10),
        if (workspaceController != null)
          ValueListenableBuilder<WorkspaceIndexStatus>(
            valueListenable: workspaceController.searchIndexStatus,
            builder: (context, idxStatus, _) {
              return Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.surfaceContainerHighest.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: scheme.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Icon(
                          idxStatus.vectorsActive
                              ? Icons.bolt_rounded
                              : Icons.manage_search_rounded,
                          size: 16,
                          color: idxStatus.vectorsActive
                              ? scheme.primary
                              : scheme.onSurfaceVariant,
                        ),
                        Text(
                          '${idxStatus.providerLabel} · ${idxStatus.phase.label}',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          '(${idxStatus.totalDocs} fragments · ${idxStatus.vectorizedDocs} vecteurs)',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                    if (idxStatus.lastError != null &&
                        idxStatus.lastError!.trim().isNotEmpty) ...[
                      const SizedBox(height: 6),
                      Text(
                        idxStatus.lastError!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.error,
                        ),
                      ),
                    ],
                    const SizedBox(height: 8),
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      children: [
                        OutlinedButton.icon(
                          key: const ValueKey('spec-forge-test-embedding-btn'),
                          onPressed: _checkingEmbedding
                              ? null
                              : _testEmbeddingConnection,
                          icon: Icon(
                            _checkingEmbedding
                                ? Icons.hourglass_top_rounded
                                : Icons.network_check_rounded,
                            size: 16,
                          ),
                          label: Text(
                            _checkingEmbedding
                                ? 'Test en cours…'
                                : 'Tester les embeddings',
                          ),
                        ),
                        OutlinedButton.icon(
                          key: const ValueKey('spec-forge-reindex-btn'),
                          onPressed: _rebuildingIndex
                              ? null
                              : () => _rebuildWorkspaceIndex(
                                  forceReembed: false,
                                ),
                          icon: const Icon(Icons.sync_rounded, size: 16),
                          label: const Text('Réindexer'),
                        ),
                        TextButton.icon(
                          onPressed: _rebuildingIndex
                              ? null
                              : () => _rebuildWorkspaceIndex(
                                  forceReembed: true,
                                ),
                          icon: const Icon(Icons.refresh_rounded, size: 16),
                          label: const Text('Tout re-vectoriser'),
                        ),
                      ],
                    ),
                  ],
                ),
              );
            },
          ),
        if (_embeddingStatus != null) ...[
          const SizedBox(height: 6),
          Text(
            _embeddingStatus!.message,
            key: const ValueKey('spec-forge-embedding-test-result'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: _embeddingStatus!.isAvailable
                  ? scheme.primary
                  : scheme.error,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildClaudeApiSection(ThemeData theme, ColorScheme scheme) {
    return ValueListenableBuilder<String>(
      valueListenable: _effectiveClaudeKeyController,
      builder: (context, storedClaudeKey, _) {
        final hasEnvKey = _claudeEnvApiKey.isNotEmpty;
        final isEnvFailed =
            hasEnvKey &&
            ClaudeRestClient.instance.isApiKeyMarkedFailed(_claudeEnvApiKey);
        final hasStoredKey = storedClaudeKey.trim().isNotEmpty;
        final currentInput = _claudeKeyController.text.trim();
        final isDirty = currentInput != storedClaudeKey.trim();

        final ({
          IconData icon,
          Color containerColor,
          Color foregroundColor,
          String title,
          String subtitle,
        }) statusInfo;

        if (hasEnvKey && !isEnvFailed) {
          statusInfo = (
            icon: Icons.check_circle_outline_rounded,
            containerColor: scheme.primaryContainer.withValues(alpha: 0.45),
            foregroundColor: scheme.onPrimaryContainer,
            title:
                'Variable d’environnement ANTHROPIC_API_KEY détectée '
                '(${GeminiFallbackApiKeyController.maskApiKey(_claudeEnvApiKey)})',
            subtitle: hasStoredKey
                ? 'La clé saisie ci-dessous reste enregistrée en repli si la variable d’environnement échoue.'
                : 'Optionnel : saisissez une clé de repli ci-dessous si besoin.',
          );
        } else if (hasEnvKey && isEnvFailed) {
          statusInfo = (
            icon: hasStoredKey
                ? Icons.swap_horiz_rounded
                : Icons.warning_amber_rounded,
            containerColor: hasStoredKey
                ? scheme.tertiaryContainer.withValues(alpha: 0.55)
                : scheme.errorContainer.withValues(alpha: 0.65),
            foregroundColor: hasStoredKey
                ? scheme.onTertiaryContainer
                : scheme.onErrorContainer,
            title:
                'Variable ANTHROPIC_API_KEY en échec '
                '(${GeminiFallbackApiKeyController.maskApiKey(_claudeEnvApiKey)})',
            subtitle: hasStoredKey
                ? 'La clé de repli (${GeminiFallbackApiKeyController.maskApiKey(storedClaudeKey)}) est active.'
                : 'Saisissez une clé API Anthropic valide ci-dessous.',
          );
        } else {
          statusInfo = (
            icon: hasStoredKey
                ? Icons.vpn_key_rounded
                : Icons.info_outline_rounded,
            containerColor: hasStoredKey
                ? scheme.secondaryContainer.withValues(alpha: 0.55)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
            foregroundColor: hasStoredKey
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
            title: 'Variable d’environnement ANTHROPIC_API_KEY absente',
            subtitle: hasStoredKey
                ? 'La clé saisie (${GeminiFallbackApiKeyController.maskApiKey(storedClaudeKey)}) est utilisée pour appeler Claude.'
                : 'Saisissez une clé API Anthropic (sk-ant-...) pour utiliser les modèles Claude via API REST.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _SettingsStatusCard(
              cardKey: const ValueKey('claude-env-key-status-card'),
              icon: statusInfo.icon,
              containerColor: statusInfo.containerColor,
              foregroundColor: statusInfo.foregroundColor,
              title: statusInfo.title,
              subtitle: statusInfo.subtitle,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('claude-fallback-api-key-field'),
              controller: _claudeKeyController,
              obscureText: _obscureClaudeKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Clé API Anthropic (Claude)',
                hintText: 'sk-ant-api03-...',
                helperText:
                    'Stockée dans le coffre sécurisé et utilisée directement (ou en repli si ANTHROPIC_API_KEY échoue).',
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.key_outlined),
                suffixIcon: IconButton(
                  key: const ValueKey('claude-fallback-api-key-visibility-btn'),
                  tooltip: _obscureClaudeKey
                      ? 'Afficher la clé'
                      : 'Masquer la clé',
                  icon: Icon(
                    _obscureClaudeKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureClaudeKey = !_obscureClaudeKey),
                ),
              ),
              onChanged: (_) => setState(() => _claudeFeedback = null),
              onSubmitted: (_) => _saveClaudeKey(),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('claude-fallback-api-key-save-btn'),
                  onPressed: isDirty ? _saveClaudeKey : null,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Enregistrer'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('claude-fallback-api-key-clear-btn'),
                  onPressed: (hasStoredKey || currentInput.isNotEmpty)
                      ? _clearClaudeKey
                      : null,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Effacer'),
                ),
                if (_claudeFeedback != null)
                  Text(
                    _claudeFeedback!,
                    key: const ValueKey('claude-fallback-api-key-feedback'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildClaudeCliSection(ThemeData theme, ColorScheme scheme) {
    final availability = _cliAvailability;
    final storedPath = _effectiveAiProviderController.value.claudeCliPath;
    final currentInput = _claudeCliPathController.text.trim();
    final isDirty = currentInput != storedPath.trim();

    final ({
      IconData icon,
      Color containerColor,
      Color foregroundColor,
      String title,
      String subtitle,
    }) statusInfo;

    if (_checkingCli) {
      statusInfo = (
        icon: Icons.hourglass_top_rounded,
        containerColor: scheme.surfaceContainerHighest.withValues(alpha: 0.7),
        foregroundColor: scheme.onSurfaceVariant,
        title: 'Détection de la CLI Claude Code…',
        subtitle: 'Exécution de `claude --version` en cours.',
      );
    } else if (availability != null && availability.isAvailable) {
      statusInfo = (
        icon: Icons.check_circle_outline_rounded,
        containerColor: scheme.primaryContainer.withValues(alpha: 0.45),
        foregroundColor: scheme.onPrimaryContainer,
        title: 'CLI Claude Code disponible (${availability.version})',
        subtitle:
            'Commande : ${availability.executable}. Utilise votre session locale Claude Code (abonnement Pro/Max) sans clé API REST.',
      );
    } else {
      statusInfo = (
        icon: Icons.terminal_rounded,
        containerColor: scheme.errorContainer.withValues(alpha: 0.55),
        foregroundColor: scheme.onErrorContainer,
        title: 'CLI Claude Code non détectée',
        subtitle: availability?.errorMessage.isNotEmpty == true
            ? 'Détail : ${availability!.errorMessage}. Installez Claude Code ou indiquez le chemin de l’exécutable ci-dessous.'
            : 'Vérifiez que la commande `claude` est installée et connectée (`claude login`), ou indiquez son chemin ci-dessous.',
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        _SettingsStatusCard(
          cardKey: const ValueKey('claude-cli-status-card'),
          icon: statusInfo.icon,
          containerColor: statusInfo.containerColor,
          foregroundColor: statusInfo.foregroundColor,
          title: statusInfo.title,
          subtitle: statusInfo.subtitle,
        ),
        const SizedBox(height: 16),
        TextField(
          key: const ValueKey('claude-cli-path-field'),
          controller: _claudeCliPathController,
          autocorrect: false,
          enableSuggestions: false,
          decoration: const InputDecoration(
            labelText: 'Chemin vers la CLI `claude` (optionnel)',
            hintText: 'claude (ou C:\\...\\claude.cmd)',
            helperText:
                'Laissez vide pour utiliser la commande `claude` présente dans le PATH système.',
            helperMaxLines: 2,
            border: OutlineInputBorder(),
            prefixIcon: Icon(Icons.terminal_rounded),
          ),
          onChanged: (_) => setState(() => _cliPathFeedback = null),
          onSubmitted: (_) => _saveClaudeCliPath(),
        ),
        const SizedBox(height: 14),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            FilledButton.icon(
              key: const ValueKey('claude-cli-path-save-btn'),
              onPressed: isDirty ? _saveClaudeCliPath : null,
              icon: const Icon(Icons.save_outlined, size: 18),
              label: const Text('Enregistrer'),
            ),
            OutlinedButton.icon(
              key: const ValueKey('claude-cli-recheck-btn'),
              onPressed: _checkingCli ? null : _checkClaudeCliAvailability,
              icon: const Icon(Icons.refresh_rounded, size: 18),
              label: const Text('Tester la CLI'),
            ),
            if (storedPath.isNotEmpty || currentInput.isNotEmpty)
              TextButton(
                key: const ValueKey('claude-cli-path-clear-btn'),
                onPressed: _clearClaudeCliPath,
                child: const Text('Réinitialiser'),
              ),
            if (_cliPathFeedback != null)
              Text(
                _cliPathFeedback!,
                key: const ValueKey('claude-cli-path-feedback'),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.primary,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildOpenAiSection(
    ThemeData theme,
    ColorScheme scheme,
    SpecAiProviderSettings aiSettings,
  ) {
    return ValueListenableBuilder<String>(
      valueListenable: _effectiveOpenAiKeyController,
      builder: (context, storedOpenAiKey, _) {
        final currentBaseUrl = _openAiBaseUrlController.text.trim();
        final currentModel = _openAiModelController.text.trim();
        final currentKey = _openAiKeyController.text.trim();
        final normalizedBaseUrl = OpenAiRestClient.normalizeBaseUrl(
          currentBaseUrl,
        );
        final isOfficial = OpenAiRestClient.isOfficialOpenAiEndpoint(
          normalizedBaseUrl,
        );
        final hasEnvKey = _openAiEnvApiKey.isNotEmpty;
        final isEnvFailed =
            hasEnvKey &&
            OpenAiRestClient.instance.isApiKeyMarkedFailed(_openAiEnvApiKey);
        final hasStoredKey = storedOpenAiKey.trim().isNotEmpty;
        final isDirty =
            currentBaseUrl != aiSettings.openAiBaseUrl.trim() ||
            currentModel != aiSettings.openAiModel.trim() ||
            currentKey != storedOpenAiKey.trim();

        final ({
          IconData icon,
          Color containerColor,
          Color foregroundColor,
          String title,
          String subtitle,
        }) statusInfo;

        final connStatus = _openAiStatus;
        if (_checkingOpenAi) {
          statusInfo = (
            icon: Icons.hourglass_top_rounded,
            containerColor: scheme.surfaceContainerHighest.withValues(
              alpha: 0.7,
            ),
            foregroundColor: scheme.onSurfaceVariant,
            title: 'Test de connexion en cours ($normalizedBaseUrl)…',
            subtitle: 'Interrogation de GET /models sur l’endpoint configuré.',
          );
        } else if (connStatus != null && connStatus.isAvailable) {
          final count = connStatus.models.length;
          statusInfo = (
            icon: Icons.check_circle_outline_rounded,
            containerColor: scheme.primaryContainer.withValues(alpha: 0.45),
            foregroundColor: scheme.onPrimaryContainer,
            title:
                'Endpoint accessible (${connStatus.baseUrl}, ${connStatus.latencyMs} ms)',
            subtitle: count > 0
                ? '$count modèle(s) détecté(s). Cliquez sur un modèle ci-dessous ou laissez vide pour la sélection automatique.'
                : 'Serveur joignable (aucun modèle listé par /models).',
          );
        } else if (connStatus != null && !connStatus.isAvailable) {
          statusInfo = (
            icon: Icons.warning_amber_rounded,
            containerColor: scheme.errorContainer.withValues(alpha: 0.65),
            foregroundColor: scheme.onErrorContainer,
            title: 'Endpoint inaccessible (${connStatus.baseUrl})',
            subtitle: connStatus.errorMessage.isNotEmpty
                ? 'Détail : ${connStatus.errorMessage}'
                : 'Vérifiez que le serveur (ex. llama-server, Ollama, LM Studio) est démarré et l’URL correcte.',
          );
        } else if (!isOfficial) {
          statusInfo = (
            icon: Icons.dns_outlined,
            containerColor: scheme.secondaryContainer.withValues(alpha: 0.55),
            foregroundColor: scheme.onSecondaryContainer,
            title: 'Serveur compatible OpenAI ($normalizedBaseUrl)',
            subtitle: hasStoredKey
                ? 'Clé API enregistrée (${GeminiFallbackApiKeyController.maskApiKey(storedOpenAiKey)}). Testez la connexion pour détecter les modèles disponibles.'
                : 'La clé API est optionnelle pour les serveurs locaux (llama.cpp, Ollama, LM Studio). Cliquez sur « Tester / Modèles » pour vérifier.',
          );
        } else if (hasEnvKey && !isEnvFailed) {
          statusInfo = (
            icon: Icons.check_circle_outline_rounded,
            containerColor: scheme.primaryContainer.withValues(alpha: 0.45),
            foregroundColor: scheme.onPrimaryContainer,
            title:
                'Variable d’environnement OPENAI_API_KEY détectée '
                '(${GeminiFallbackApiKeyController.maskApiKey(_openAiEnvApiKey)})',
            subtitle: hasStoredKey
                ? 'La clé saisie ci-dessous reste enregistrée en repli si la variable d’environnement échoue.'
                : 'Optionnel : saisissez une clé de repli ci-dessous ou basculez vers un serveur local (llama.cpp, Ollama…).',
          );
        } else if (hasEnvKey && isEnvFailed) {
          statusInfo = (
            icon: hasStoredKey
                ? Icons.swap_horiz_rounded
                : Icons.warning_amber_rounded,
            containerColor: hasStoredKey
                ? scheme.tertiaryContainer.withValues(alpha: 0.55)
                : scheme.errorContainer.withValues(alpha: 0.65),
            foregroundColor: hasStoredKey
                ? scheme.onTertiaryContainer
                : scheme.onErrorContainer,
            title:
                'Variable OPENAI_API_KEY en échec '
                '(${GeminiFallbackApiKeyController.maskApiKey(_openAiEnvApiKey)})',
            subtitle: hasStoredKey
                ? 'La clé de repli (${GeminiFallbackApiKeyController.maskApiKey(storedOpenAiKey)}) est active.'
                : 'Saisissez une clé API OpenAI valide ci-dessous.',
          );
        } else {
          statusInfo = (
            icon: hasStoredKey
                ? Icons.vpn_key_rounded
                : Icons.info_outline_rounded,
            containerColor: hasStoredKey
                ? scheme.secondaryContainer.withValues(alpha: 0.55)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
            foregroundColor: hasStoredKey
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
            title: 'Variable d’environnement OPENAI_API_KEY absente',
            subtitle: hasStoredKey
                ? 'La clé saisie (${GeminiFallbackApiKeyController.maskApiKey(storedOpenAiKey)}) est utilisée pour appeler OpenAI.'
                : 'Saisissez une clé API OpenAI (sk-...) ou choisissez un serveur local compatible (llama.cpp, Ollama, LM Studio).',
          );
        }

        const presets =
            <({String id, String label, String baseUrl, String? model})>[
              (id: 'openai', label: 'OpenAI', baseUrl: '', model: null),
              (
                id: 'llamacpp',
                label: 'llama.cpp',
                baseUrl: OpenAiRestClient.defaultLlamaCppBaseUrl,
                model: null,
              ),
              (
                id: 'strata',
                label: 'Strata',
                baseUrl: OpenAiRestClient.defaultLlamaCppBaseUrl,
                model: 'strata',
              ),
              (
                id: 'ollama',
                label: 'Ollama',
                baseUrl: OpenAiRestClient.defaultOllamaBaseUrl,
                model: null,
              ),
              (
                id: 'lmstudio',
                label: 'LM Studio',
                baseUrl: OpenAiRestClient.defaultLmStudioBaseUrl,
                model: null,
              ),
            ];

        final discoveredModels = connStatus?.models ?? const <String>[];

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _SettingsStatusCard(
              cardKey: const ValueKey('openai-status-card'),
              icon: statusInfo.icon,
              containerColor: statusInfo.containerColor,
              foregroundColor: statusInfo.foregroundColor,
              title: statusInfo.title,
              subtitle: statusInfo.subtitle,
            ),
            const SizedBox(height: 12),
            Text('Présets rapides', style: theme.textTheme.labelMedium),
            const SizedBox(height: 6),
            Wrap(
              key: const ValueKey('openai-endpoint-presets'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in presets)
                  ChoiceChip(
                    key: ValueKey('openai-preset-${preset.id}'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    label: Text(
                      preset.label,
                      style: const TextStyle(fontSize: 12),
                    ),
                    selected: preset.model != null
                        ? OpenAiRestClient.normalizeBaseUrl(currentBaseUrl) ==
                                  preset.baseUrl &&
                              currentModel == preset.model
                        : (preset.baseUrl.isEmpty
                              ? currentBaseUrl.isEmpty || isOfficial
                              : OpenAiRestClient.normalizeBaseUrl(
                                          currentBaseUrl,
                                        ) ==
                                        preset.baseUrl &&
                                    currentModel != 'strata'),
                    onSelected: (selected) {
                      if (!selected) return;
                      _applyOpenAiPreset(
                        baseUrl: preset.baseUrl,
                        label: preset.label,
                        model: preset.model,
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('openai-base-url-field'),
              controller: _openAiBaseUrlController,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'URL de base de l’API (Endpoint)',
                hintText:
                    'https://api.openai.com/v1 (ou http://127.0.0.1:8080/v1)',
                helperText:
                    'Laissez vide pour l’API officielle OpenAI, ou saisissez l’URL d’un serveur compatible (llama.cpp, Ollama, LM Studio, vLLM, OpenRouter…).',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.link_rounded),
              ),
              onChanged: (_) => setState(() {
                _openAiFeedback = null;
                _openAiStatus = null;
              }),
              onSubmitted: (_) => _saveOpenAiSettings(),
            ),
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('openai-model-field'),
              controller: _openAiModelController,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Modèle (optionnel)',
                hintText: 'Auto (gpt-4.1 / o4-mini) ou ex. qwen2.5-coder',
                helperText:
                    'Laissez vide pour utiliser le modèle par défaut (OpenAI) ou celui détecté via /v1/models (llama.cpp).',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.memory_rounded),
              ),
              onChanged: (_) => setState(() => _openAiFeedback = null),
              onSubmitted: (_) => _saveOpenAiSettings(),
            ),
            if (discoveredModels.isNotEmpty) ...[
              const SizedBox(height: 8),
              Wrap(
                key: const ValueKey('openai-discovered-models'),
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final modelId in discoveredModels.take(12))
                    ChoiceChip(
                      key: ValueKey('openai-model-chip-$modelId'),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        modelId,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: currentModel == modelId,
                      onSelected: (selected) {
                        if (!selected) return;
                        _effectiveAiProviderController.setOpenAiModel(modelId);
                        setState(() {
                          _openAiModelController.text = modelId;
                          _openAiFeedback = 'Modèle « $modelId » sélectionné.';
                        });
                      },
                    ),
                ],
              ),
            ],
            const SizedBox(height: 12),
            TextField(
              key: const ValueKey('openai-fallback-api-key-field'),
              controller: _openAiKeyController,
              obscureText: _obscureOpenAiKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: isOfficial
                    ? 'Clé API OpenAI'
                    : 'Clé API (optionnelle en local)',
                hintText: isOfficial
                    ? 'sk-proj-...'
                    : 'Optionnel (--api-key llama-server / token Bearer)',
                helperText: isOfficial
                    ? 'Stockée dans le coffre sécurisé et utilisée directement (ou en repli si OPENAI_API_KEY échoue).'
                    : 'Laissez vide si votre serveur local (llama.cpp, Ollama, LM Studio) n’exige pas d’authentification.',
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.key_outlined),
                suffixIcon: IconButton(
                  key: const ValueKey('openai-fallback-api-key-visibility-btn'),
                  tooltip: _obscureOpenAiKey
                      ? 'Afficher la clé'
                      : 'Masquer la clé',
                  icon: Icon(
                    _obscureOpenAiKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () =>
                      setState(() => _obscureOpenAiKey = !_obscureOpenAiKey),
                ),
              ),
              onChanged: (_) => setState(() => _openAiFeedback = null),
              onSubmitted: (_) => _saveOpenAiSettings(),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('openai-settings-save-btn'),
                  onPressed: isDirty ? _saveOpenAiSettings : null,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Enregistrer'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('openai-test-connection-btn'),
                  onPressed: _checkingOpenAi ? null : _testOpenAiConnection,
                  icon: const Icon(Icons.wifi_tethering_rounded, size: 18),
                  label: const Text('Tester / Modèles'),
                ),
                if (hasStoredKey || currentKey.isNotEmpty)
                  OutlinedButton.icon(
                    key: const ValueKey('openai-fallback-api-key-clear-btn'),
                    onPressed: _clearOpenAiKey,
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    label: const Text('Effacer la clé'),
                  ),
                if (currentBaseUrl.isNotEmpty ||
                    currentModel.isNotEmpty ||
                    aiSettings.openAiBaseUrl.isNotEmpty ||
                    aiSettings.openAiModel.isNotEmpty)
                  TextButton(
                    key: const ValueKey('openai-settings-reset-btn'),
                    onPressed: _resetOpenAiEndpoint,
                    child: const Text('Réinitialiser'),
                  ),
                if (_openAiFeedback != null)
                  Text(
                    _openAiFeedback!,
                    key: const ValueKey('openai-settings-feedback'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }

  Widget _buildGeminiApiKeyTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    SpecAiProviderSettings aiSettings,
  ) {
    return ValueListenableBuilder<String>(
      valueListenable: widget.geminiApiKeyController,
      builder: (context, storedFallbackKey, _) {
        final hasEnvKey = _envApiKey.isNotEmpty;
        final isEnvFailed =
            hasEnvKey && GeminiRestClient.instance.isApiKeyMarkedFailed(_envApiKey);
        final hasStoredFallback = storedFallbackKey.trim().isNotEmpty;
        final currentInput = _keyController.text.trim();
        final isDirty = currentInput != storedFallbackKey.trim();
        final currentModelInput = _geminiModelController.text.trim();
        final isModelDirty = currentModelInput != aiSettings.geminiModel.trim();

        const geminiPresets = <({String model, String label, String tooltip})>[
          (
            model: '',
            label: 'Auto',
            tooltip:
                'Sélection automatique selon le Niveau IA (ou GEMINI_MODEL)',
          ),
          (
            model: 'gemini-4-hydrogen',
            label: 'Gemini 4 Hydrogen',
            tooltip:
                'gemini-4-hydrogen — rapide et agentique (thinkingLevel : low/medium/high/xhigh)',
          ),
          (
            model: 'gemini-4-neon',
            label: 'Gemini 4 Neon',
            tooltip:
                'gemini-4-neon — frontière rapide (thinkingLevel : low/medium/high/xhigh)',
          ),
          (
            model: 'gemini-4-carbon',
            label: 'Gemini 4 Carbon',
            tooltip:
                'gemini-4-carbon — raisonnement maximal (thinkingLevel : low/medium/high)',
          ),
          (
            model: 'gemini-3.8-flash',
            label: 'Gemini 3.8 Flash',
            tooltip:
                'gemini-3.8-flash — génération précédente (thinkingLevel : low/medium/high)',
          ),
        ];

        final ({
          IconData icon,
          Color containerColor,
          Color foregroundColor,
          String title,
          String subtitle,
        }) statusInfo;

        if (hasEnvKey && !isEnvFailed) {
          statusInfo = (
            icon: Icons.check_circle_outline_rounded,
            containerColor: scheme.primaryContainer.withValues(alpha: 0.45),
            foregroundColor: scheme.onPrimaryContainer,
            title:
                'Variable d’environnement GEMINI_API_KEY détectée '
                '(${GeminiFallbackApiKeyController.maskApiKey(_envApiKey)})',
            subtitle: hasStoredFallback
                ? 'La clé saisie ci-dessous reste en réserve et prendra automatiquement le relais si la clé d’environnement échoue.'
                : 'Saisissez une clé ci-dessous pour disposer d’un repli automatique si la variable d’environnement ne fonctionne pas.',
          );
        } else if (hasEnvKey && isEnvFailed) {
          statusInfo = (
            icon: hasStoredFallback
                ? Icons.swap_horiz_rounded
                : Icons.warning_amber_rounded,
            containerColor: hasStoredFallback
                ? scheme.tertiaryContainer.withValues(alpha: 0.55)
                : scheme.errorContainer.withValues(alpha: 0.65),
            foregroundColor: hasStoredFallback
                ? scheme.onTertiaryContainer
                : scheme.onErrorContainer,
            title:
                'Variable GEMINI_API_KEY en échec '
                '(${GeminiFallbackApiKeyController.maskApiKey(_envApiKey)})',
            subtitle: hasStoredFallback
                ? 'La clé de repli (${GeminiFallbackApiKeyController.maskApiKey(storedFallbackKey)}) est actuellement utilisée.'
                : 'La clé d’environnement a échoué. Saisissez une clé de repli ci-dessous.',
          );
        } else {
          statusInfo = (
            icon: hasStoredFallback
                ? Icons.vpn_key_rounded
                : Icons.info_outline_rounded,
            containerColor: hasStoredFallback
                ? scheme.secondaryContainer.withValues(alpha: 0.55)
                : scheme.surfaceContainerHighest.withValues(alpha: 0.7),
            foregroundColor: hasStoredFallback
                ? scheme.onSecondaryContainer
                : scheme.onSurfaceVariant,
            title: 'Variable d’environnement GEMINI_API_KEY absente',
            subtitle: hasStoredFallback
                ? 'La clé de repli (${GeminiFallbackApiKeyController.maskApiKey(storedFallbackKey)}) est utilisée par défaut.'
                : 'Aucune clé d’environnement détectée. Saisissez une clé API Gemini ci-dessous pour utiliser l’assistant IA.',
          );
        }

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            _SettingsStatusCard(
              cardKey: const ValueKey('gemini-env-key-status-card'),
              icon: statusInfo.icon,
              containerColor: statusInfo.containerColor,
              foregroundColor: statusInfo.foregroundColor,
              title: statusInfo.title,
              subtitle: statusInfo.subtitle,
            ),
            const SizedBox(height: 16),
            TextField(
              key: const ValueKey('gemini-fallback-api-key-field'),
              controller: _keyController,
              obscureText: _obscureKey,
              autocorrect: false,
              enableSuggestions: false,
              decoration: InputDecoration(
                labelText: 'Clé API Gemini de repli',
                hintText: 'AIza...',
                helperText:
                    'Utilisée automatiquement en repli si GEMINI_API_KEY est absente, invalide, expirée ou à quota dépassé.',
                helperMaxLines: 2,
                border: const OutlineInputBorder(),
                prefixIcon: const Icon(Icons.key_outlined),
                suffixIcon: IconButton(
                  key: const ValueKey('gemini-fallback-api-key-visibility-btn'),
                  tooltip: _obscureKey ? 'Afficher la clé' : 'Masquer la clé',
                  icon: Icon(
                    _obscureKey
                        ? Icons.visibility_outlined
                        : Icons.visibility_off_outlined,
                  ),
                  onPressed: () => setState(() => _obscureKey = !_obscureKey),
                ),
              ),
              onChanged: (_) => setState(() => _feedbackMessage = null),
              onSubmitted: (_) => _saveFallbackKey(),
            ),
            const SizedBox(height: 14),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('gemini-fallback-api-key-save-btn'),
                  onPressed: isDirty ? _saveFallbackKey : null,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Enregistrer'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('gemini-fallback-api-key-clear-btn'),
                  onPressed: (hasStoredFallback || currentInput.isNotEmpty)
                      ? _clearFallbackKey
                      : null,
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                  label: const Text('Effacer le repli'),
                ),
                if (_feedbackMessage != null)
                  Text(
                    _feedbackMessage!,
                    key: const ValueKey('gemini-fallback-api-key-feedback'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 18),
            const Divider(height: 1),
            const SizedBox(height: 14),
            Text('Modèle Gemini', style: theme.textTheme.labelMedium),
            const SizedBox(height: 6),
            Wrap(
              key: const ValueKey('gemini-model-presets'),
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final preset in geminiPresets)
                  Tooltip(
                    message: preset.tooltip,
                    child: ChoiceChip(
                      key: ValueKey(
                        'gemini-model-chip-${preset.model.isEmpty ? 'auto' : preset.model}',
                      ),
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: Text(
                        preset.label,
                        style: const TextStyle(fontSize: 12),
                      ),
                      selected: currentModelInput == preset.model,
                      onSelected: (selected) {
                        if (!selected) return;
                        _applyGeminiModelPreset(
                          model: preset.model,
                          label: preset.label,
                        );
                      },
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('gemini-model-field'),
              controller: _geminiModelController,
              autocorrect: false,
              enableSuggestions: false,
              decoration: const InputDecoration(
                labelText: 'Modèle Gemini (optionnel)',
                hintText: 'Auto (gemini-flash-latest) ou ex. gemini-4-hydrogen',
                helperText:
                    'Laissez vide pour la sélection automatique selon le Niveau IA (ou GEMINI_MODEL).',
                helperMaxLines: 2,
                border: OutlineInputBorder(),
                prefixIcon: Icon(Icons.memory_rounded),
              ),
              onChanged: (_) => setState(() => _geminiModelFeedback = null),
              onSubmitted: (_) => _saveGeminiModel(),
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                FilledButton.icon(
                  key: const ValueKey('gemini-model-save-btn'),
                  onPressed: isModelDirty ? _saveGeminiModel : null,
                  icon: const Icon(Icons.save_outlined, size: 18),
                  label: const Text('Appliquer modèle'),
                ),
                if (currentModelInput.isNotEmpty ||
                    aiSettings.geminiModel.isNotEmpty)
                  TextButton(
                    key: const ValueKey('gemini-model-reset-btn'),
                    onPressed: () =>
                        _applyGeminiModelPreset(model: '', label: 'Auto'),
                    child: const Text('Réinitialiser (Auto)'),
                  ),
                if (_geminiModelFeedback != null)
                  Text(
                    _geminiModelFeedback!,
                    key: const ValueKey('gemini-model-feedback'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: scheme.primary,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
              ],
            ),
          ],
        );
      },
    );
  }
}

/// Entrée du menu : rubrique et, si la place le permet, son réglage actuel.
class _SettingsMenuEntry extends StatelessWidget {
  const _SettingsMenuEntry({
    required this.section,
    required this.value,
    required this.isSelected,
    required this.onTap,
    super.key,
  });

  final _SettingsSection section;
  final String? value;
  final bool isSelected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = isSelected
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    final label = Text(
      section.label,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.labelLarge?.copyWith(
        color: isSelected ? colors.onPrimaryContainer : colors.onSurface,
        fontWeight: isSelected ? FontWeight.w700 : FontWeight.w500,
      ),
    );
    return Semantics(
      button: true,
      selected: isSelected,
      child: Material(
        color: isSelected ? colors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            child: Row(
              mainAxisSize: value == null ? MainAxisSize.min : MainAxisSize.max,
              children: [
                Icon(section.icon, size: 20, color: foreground),
                SizedBox(width: value == null ? 8 : 12),
                if (value case final value?)
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        label,
                        Text(
                          value,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: foreground,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  label,
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Contenu de la carte d'un fournisseur IA.
class _ProviderCardContent extends StatelessWidget {
  const _ProviderCardContent({
    required this.provider,
    required this.isSelected,
  });

  final SpecAiProvider provider;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final (icon, hint) = switch (provider) {
      SpecAiProvider.gemini => (
        Icons.auto_awesome_outlined,
        'L’API de Google, avec une clé.',
      ),
      SpecAiProvider.claudeApi => (
        Icons.vpn_key_outlined,
        'L’API d’Anthropic, avec une clé.',
      ),
      SpecAiProvider.claudeCli => (
        Icons.terminal_rounded,
        'Claude Code sur ce poste, avec votre abonnement.',
      ),
      SpecAiProvider.openAi => (
        Icons.hub_outlined,
        'OpenAI ou un serveur compatible, même local.',
      ),
    };
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          spacing: 8,
          children: [
            Icon(icon, size: 20, color: colors.primary),
            Expanded(
              child: Text(
                provider.shortLabel,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            if (isSelected)
              Icon(Icons.check_circle_rounded, size: 18, color: colors.primary),
          ],
        ),
        const SizedBox(height: 6),
        Text(
          hint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

class _SettingsStatusCard extends StatelessWidget {
  const _SettingsStatusCard({
    required this.cardKey,
    required this.icon,
    required this.containerColor,
    required this.foregroundColor,
    required this.title,
    required this.subtitle,
  });

  final Key cardKey;
  final IconData icon;
  final Color containerColor;
  final Color foregroundColor;
  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: containerColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: theme.colorScheme.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(icon, size: 20, color: foregroundColor),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: foregroundColor,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: foregroundColor,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

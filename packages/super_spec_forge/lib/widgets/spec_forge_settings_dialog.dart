/// Boîte de dialogue Paramètres à onglets de `super_spec_forge`
/// ([SpecForgeSettingsDialog]) :
/// 1. Workspace (sélection / création du dossier Workspace Git via
///    [SpecWorkspaceSelectorContent], affiché en premier si [workspaceController]
///    est fourni) ;
/// 2. IA & Clés API (choix du fournisseur Gemini / Claude API / Claude Code CLI
///    et saisie sécurisée des clés API / chemin CLI) ;
/// 3. Style (thème clair/sombre/système et couleur seed via [ThemeSettingsContent]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/spec_forge_page_visibility.dart';
import '../services/ai_provider_settings_controller.dart';
import '../services/gemini_fallback_api_key_controller.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_forge_page_visibility_controller.dart';
import '../services/spec_forge_prism_controller.dart';
import 'spec_forge_page_visibility_tab.dart';
import 'spec_workspace_selector_dialog.dart';

/// Boîte de dialogue unifiée de paramètres ouverte depuis la molette de l'AppBar.
class SpecForgeSettingsDialog extends StatefulWidget {
  /// Crée la boîte de dialogue Paramètres à onglets.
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
    this.onAiProviderChanged,
    this.pageVisibilityDescriptor,
    this.pageVisibilityController,
    this.prismController,
    this.defaultThemeMode = ThemeMode.system,
    this.resolveEnvApiKey,
    this.resolveClaudeEnvApiKey,
    this.claudeCliClient,
    this.title = 'Paramètres',
    super.key,
  });

  /// Contrôleur principal gérant le workspace actif (active l'onglet Workspace
  /// en première position lorsqu'il est fourni).
  final SpecForgeController? workspaceController;

  /// Sélecteur de dossier injectable pour l'onglet Workspace.
  final DirectoryPickerCallback? pickDirectory;

  /// Lanceur injectable de l'explorateur OS pour l'onglet Workspace.
  final DirectoryExplorerLauncher? openInFileExplorer;

  /// Callback appelé après un changement ou une création de workspace.
  final VoidCallback? onWorkspaceChanged;

  /// Source réactive des paramètres de thème courants (active l'onglet Style).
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

  /// Callback optionnel notifié lorsque le fournisseur actif change.
  final ValueChanged<SpecAiProvider>? onAiProviderChanged;

  /// Descripteur de la page active (ajoute l'onglet « Configuration Page en cours »).
  final SpecForgePageVisibilityDescriptor? pageVisibilityDescriptor;

  /// Contrôleur persistant des réglages de visibilité par page et par profil.
  final SpecForgePageVisibilityController? pageVisibilityController;

  /// Contrôleur du prisme actif (pré-sélectionne le profil actif dans l'onglet page).
  final SpecForgePrismController? prismController;

  /// Résolveur optionnel de la clé d'environnement Gemini (injectable pour les tests).
  final Future<String> Function()? resolveEnvApiKey;

  /// Résolveur optionnel de la clé d'environnement Anthropic (injectable pour les tests).
  final Future<String> Function()? resolveClaudeEnvApiKey;

  /// Client CLI Claude optionnel pour le diagnostic de disponibilité (injectable pour les tests).
  final ClaudeCliClient? claudeCliClient;

  /// Titre de la boîte de dialogue.
  final String title;

  /// Ouvre la boîte de dialogue Paramètres à onglets.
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
    ValueChanged<SpecAiProvider>? onAiProviderChanged,
    SpecForgePageVisibilityDescriptor? pageVisibilityDescriptor,
    SpecForgePageVisibilityController? pageVisibilityController,
    SpecForgePrismController? prismController,
    ThemeMode defaultThemeMode = ThemeMode.system,
    Future<String> Function()? resolveEnvApiKey,
    Future<String> Function()? resolveClaudeEnvApiKey,
    ClaudeCliClient? claudeCliClient,
    String title = 'Paramètres',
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
      onAiProviderChanged: onAiProviderChanged,
      pageVisibilityDescriptor: pageVisibilityDescriptor,
      pageVisibilityController: pageVisibilityController,
      prismController: prismController,
      resolveEnvApiKey: resolveEnvApiKey,
      resolveClaudeEnvApiKey: resolveClaudeEnvApiKey,
      claudeCliClient: claudeCliClient,
      title: title,
    ),
  );

  @override
  State<SpecForgeSettingsDialog> createState() =>
      _SpecForgeSettingsDialogState();
}

class _SpecForgeSettingsDialogState extends State<SpecForgeSettingsDialog>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  late final TextEditingController _keyController;
  late final TextEditingController _claudeKeyController;
  late final TextEditingController _claudeCliPathController;

  SpecAiProviderSettingsController? _ownedAiProviderController;
  ClaudeFallbackApiKeyController? _ownedClaudeKeyController;

  bool _obscureKey = true;
  bool _obscureClaudeKey = true;
  String _envApiKey = '';
  String _claudeEnvApiKey = '';
  String? _feedbackMessage;
  String? _claudeFeedback;
  String? _cliPathFeedback;
  bool _checkingCli = false;
  ClaudeCliAvailability? _cliAvailability;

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

  bool get _hasWorkspaceTab => widget.workspaceController != null;

  bool get _hasStyleTab =>
      widget.themeSettingsListenable != null &&
      widget.onThemeSettingsChanged != null;

  bool get _hasPageConfigTab =>
      widget.pageVisibilityDescriptor != null &&
      widget.pageVisibilityController != null;

  int get _styleTabIndex => _hasWorkspaceTab ? 2 : 1;

  int get _pageConfigTabIndex =>
      1 + (_hasWorkspaceTab ? 1 : 0) + (_hasStyleTab ? 1 : 0);

  @override
  void initState() {
    super.initState();
    final tabCount =
        1 +
        (_hasWorkspaceTab ? 1 : 0) +
        (_hasStyleTab ? 1 : 0) +
        (_hasPageConfigTab ? 1 : 0);
    _tabController = TabController(
      length: tabCount,
      vsync: this,
    )
      ..addListener(() {
        if (mounted) setState(() {});
      });
    _keyController = TextEditingController(
      text: widget.geminiApiKeyController.value,
    );
    _claudeKeyController = TextEditingController(
      text: _effectiveClaudeKeyController.value,
    );
    _claudeCliPathController = TextEditingController(
      text: _effectiveAiProviderController.value.claudeCliPath,
    );
    _envApiKey = _readSyncEnvKey('GEMINI_API_KEY', widget.resolveEnvApiKey);
    _claudeEnvApiKey = _readSyncEnvKey(
      'ANTHROPIC_API_KEY',
      widget.resolveClaudeEnvApiKey,
    );
    if (_envApiKey.isEmpty || widget.resolveEnvApiKey != null) {
      unawaited(_refreshEnvKey());
    }
    if (_claudeEnvApiKey.isEmpty || widget.resolveClaudeEnvApiKey != null) {
      unawaited(_refreshClaudeEnvKey());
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
    _tabController.dispose();
    _keyController.dispose();
    _claudeKeyController.dispose();
    _claudeCliPathController.dispose();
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

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final themeListenable = widget.themeSettingsListenable;
    if (themeListenable == null) {
      return _buildDialog(context, theme, scheme, null);
    }
    return ValueListenableBuilder<AppThemeSettings>(
      valueListenable: themeListenable,
      builder: (context, themeSettings, _) =>
          _buildDialog(context, theme, scheme, themeSettings),
    );
  }

  Widget _buildDialog(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
    AppThemeSettings? themeSettings,
  ) {
    final opaqueDefaultSeed = widget.defaultSeedColor.withValues(alpha: 1.0);
    final themeDefaults = AppThemeSettings(
      themeMode: widget.defaultThemeMode,
      seedColor: opaqueDefaultSeed,
    );
    final isThemeDefault = themeSettings == themeDefaults;
    final isWorkspaceTab = _hasWorkspaceTab && _tabController.index == 0;
    final isStyleTab = _hasStyleTab && _tabController.index == _styleTabIndex;
    final isPageConfigTab =
        _hasPageConfigTab && _tabController.index == _pageConfigTabIndex;

    return AlertDialog(
      key: const ValueKey('theme-settings-dialog'),
      title: Row(
        children: [
          Icon(Icons.settings_outlined, color: scheme.primary, size: 22),
          const SizedBox(width: 10),
          Text(widget.title),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TabBar(
              key: const ValueKey('spec-forge-settings-tabbar'),
              controller: _tabController,
              isScrollable: _hasPageConfigTab,
              tabAlignment: _hasPageConfigTab
                  ? TabAlignment.start
                  : TabAlignment.fill,
              tabs: [
                if (_hasWorkspaceTab)
                  const Tab(
                    key: ValueKey('spec-forge-settings-tab-workspace'),
                    icon: Icon(Icons.folder_copy_outlined, size: 18),
                    text: 'Workspace',
                  ),
                const Tab(
                  key: ValueKey('spec-forge-settings-tab-gemini'),
                  icon: Icon(Icons.vpn_key_outlined, size: 18),
                  text: 'IA & Clés API',
                ),
                if (_hasStyleTab)
                  const Tab(
                    key: ValueKey('spec-forge-settings-tab-style'),
                    icon: Icon(Icons.palette_outlined, size: 18),
                    text: 'Style',
                  ),
                if (_hasPageConfigTab)
                  const Tab(
                    key: ValueKey('spec-forge-settings-tab-page-config'),
                    icon: Icon(Icons.tune_rounded, size: 18),
                    text: 'Configuration Page en cours',
                  ),
              ],
            ),
            const SizedBox(height: 16),
            Flexible(
              child: SingleChildScrollView(
                child: isWorkspaceTab
                    ? SpecWorkspaceSelectorContent(
                        controller: widget.workspaceController!,
                        pickDirectory: widget.pickDirectory,
                        openInFileExplorer: widget.openInFileExplorer,
                        onWorkspaceChanged: () {
                          widget.onWorkspaceChanged?.call();
                          if (mounted) {
                            Navigator.of(context).pop();
                          }
                        },
                      )
                    : isStyleTab
                    ? ThemeSettingsContent(
                        settingsListenable: widget.themeSettingsListenable!,
                        defaultSeedColor: widget.defaultSeedColor,
                        onChanged: widget.onThemeSettingsChanged!,
                      )
                    : isPageConfigTab
                    ? SpecForgePageVisibilityTab(
                        descriptor: widget.pageVisibilityDescriptor!,
                        visibilityController: widget.pageVisibilityController!,
                        prismController: widget.prismController,
                      )
                    : _buildAiProviderTab(context, theme, scheme),
              ),
            ),
          ],
        ),
      ),
      actions: [
        if (isStyleTab)
          TextButton(
            key: const ValueKey('theme-settings-reset-btn'),
            onPressed: isThemeDefault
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
    );
  }

  Widget _buildAiProviderTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
  ) {
    return ValueListenableBuilder<SpecAiProviderSettings>(
      valueListenable: _effectiveAiProviderController,
      builder: (context, aiSettings, _) {
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Fournisseur IA actif', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<SpecAiProvider>(
              key: const ValueKey('spec-forge-provider-selector'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<SpecAiProvider>(
                  value: SpecAiProvider.gemini,
                  icon: Icon(Icons.auto_awesome_outlined, size: 17),
                  label: Text('Gemini'),
                  tooltip: 'Google Gemini REST',
                ),
                ButtonSegment<SpecAiProvider>(
                  value: SpecAiProvider.claudeApi,
                  icon: Icon(Icons.vpn_key_outlined, size: 17),
                  label: Text('Claude API'),
                  tooltip: 'API REST Anthropic (ANTHROPIC_API_KEY)',
                ),
                ButtonSegment<SpecAiProvider>(
                  value: SpecAiProvider.claudeCli,
                  icon: Icon(Icons.terminal_rounded, size: 17),
                  label: Text('Claude CLI'),
                  tooltip: 'CLI locale Claude Code (abonnement Pro/Max)',
                ),
              ],
              selected: <SpecAiProvider>{aiSettings.provider},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                final next = selection.single;
                _effectiveAiProviderController.setProvider(next);
                widget.onAiProviderChanged?.call(next);
                if (next == SpecAiProvider.claudeCli &&
                    _cliAvailability == null) {
                  unawaited(_checkClaudeCliAvailability());
                }
              },
            ),
            const SizedBox(height: 16),
            switch (aiSettings.provider) {
              SpecAiProvider.gemini =>
                _buildGeminiApiKeyTab(context, theme, scheme),
              SpecAiProvider.claudeApi => _buildClaudeApiSection(theme, scheme),
              SpecAiProvider.claudeCli => _buildClaudeCliSection(theme, scheme),
            },
            const SizedBox(height: 18),
            const Divider(height: 1),
            const SizedBox(height: 14),
            _buildChatAudienceSection(theme, scheme, aiSettings),
          ],
        );
      },
    );
  }

  Widget _buildChatAudienceSection(
    ThemeData theme,
    ColorScheme scheme,
    SpecAiProviderSettings aiSettings,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            Icon(Icons.person_outline_rounded, size: 18, color: scheme.primary),
            const SizedBox(width: 6),
            Text(
              'Questions du Chat IA (métier & niveau)',
              style: theme.textTheme.labelLarge,
            ),
          ],
        ),
        const SizedBox(height: 4),
        Text(
          'Adapte automatiquement le vocabulaire, l’angle et la profondeur des '
          'questions posées par tous les chats IA.',
          style: theme.textTheme.bodySmall?.copyWith(
            color: scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 10),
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

  Widget _buildGeminiApiKeyTab(
    BuildContext context,
    ThemeData theme,
    ColorScheme scheme,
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
          ],
        );
      },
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

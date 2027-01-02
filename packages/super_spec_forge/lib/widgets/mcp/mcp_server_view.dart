/// Page de gestion du serveur MCP local exposant les outils IA de
/// `super_spec_forge` aux clients IA externes ([McpServerView]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/spec_forge_controller.dart';
import '../../services/spec_mcp_server.dart';
import '../spec_forge_glass.dart';

enum _McpRightTab { tools, logs }

/// Atelier MCP intégré au `NavigationRail` permettant de démarrer un serveur
/// MCP local (Streamable HTTP + SSE), configurer la sécurité/permissions des
/// outils IA, copier les snippets clients et suivre/tester les appels en direct.
class McpServerView extends StatefulWidget {
  /// Crée la vue MCP connectée aux contrôleurs [controller] et [mcpController].
  const McpServerView({
    required this.controller,
    required this.mcpController,
    super.key,
  });

  /// Contrôleur principal de `super_spec_forge`.
  final SpecForgeController controller;

  /// Contrôleur réactif du serveur MCP local.
  final SpecMcpServerController mcpController;

  @override
  State<McpServerView> createState() => _McpServerViewState();
}

class _McpServerViewState extends State<McpServerView> {
  late final TextEditingController _portController;
  final TextEditingController _searchController = TextEditingController();

  _McpRightTab _activeTab = _McpRightTab.tools;
  SpecMcpClientSnippetKind _snippetKind = SpecMcpClientSnippetKind.vsCode;
  SpecMcpToolCategory? _selectedCategory;
  bool _showAuthToken = false;
  String _searchQuery = '';
  String? _portError;

  @override
  void initState() {
    super.initState();
    _portController = TextEditingController(
      text: '${widget.mcpController.config.port}',
    );
  }

  @override
  void didUpdateWidget(covariant McpServerView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.mcpController != widget.mcpController) {
      _portController.text = '${widget.mcpController.config.port}';
    }
  }

  @override
  void dispose() {
    _portController.dispose();
    _searchController.dispose();
    super.dispose();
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
          duration: const Duration(seconds: 2),
        ),
      );
  }

  Future<void> _applyPort() async {
    final parsed = int.tryParse(_portController.text.trim());
    if (parsed == null || parsed < 1024 || parsed > 65535) {
      setState(() {
        _portError = 'Port invalide (1024 à 65535).';
      });
      return;
    }
    setState(() => _portError = null);
    await widget.mcpController.updatePort(parsed);
  }

  Future<void> _openToolTestDialog(SpecMcpToolDescriptor descriptor) async {
    await showDialog<void>(
      context: context,
      builder: (ctx) => _McpToolPlaygroundDialog(
        descriptor: descriptor,
        mcpController: widget.mcpController,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([widget.controller, widget.mcpController]),
      builder: (context, _) {
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final mcp = widget.mcpController;
        final isRunning = mcp.isRunning;
        final allTools = mcp.allToolDescriptors;
        final enabledTools = mcp.enabledToolDescriptors;

        return Column(
          key: const ValueKey('spec-forge-mcp-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, colors, theme, mcp, isRunning),
            const Divider(height: 1, thickness: 1),
            if (mcp.lastError != null)
              Container(
                color: colors.errorContainer,
                padding: const EdgeInsets.symmetric(
                  horizontal: 20,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: colors.onErrorContainer,
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        mcp.lastError!,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onErrorContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final wide = constraints.maxWidth >= 980;
                  if (wide) {
                    return Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        SizedBox(
                          width: 430,
                          child: SingleChildScrollView(
                            padding: const EdgeInsets.all(16),
                            child: _buildLeftColumn(context, colors, theme, mcp),
                          ),
                        ),
                        const VerticalDivider(width: 1, thickness: 1),
                        Expanded(
                          child: _buildRightPanel(
                            context,
                            colors,
                            theme,
                            mcp,
                            allTools,
                            enabledTools,
                          ),
                        ),
                      ],
                    );
                  }
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _buildLeftColumn(context, colors, theme, mcp),
                        const SizedBox(height: 16),
                        SizedBox(
                          height: 620,
                          child: Card(
                            margin: EdgeInsets.zero,
                            child: _buildRightPanel(
                              context,
                              colors,
                              theme,
                              mcp,
                              allTools,
                              enabledTools,
                            ),
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(
    BuildContext context,
    ColorScheme colors,
    ThemeData theme,
    SpecMcpServerController mcp,
    bool isRunning,
  ) {
    final wsName = widget.controller.workspaceMetadata?.name;
    final project = widget.controller.project;
    final domainCount = widget.controller.domainCatalog.domains.length;

    final subtitleParts = <String>[
      if (wsName != null && wsName.isNotEmpty) 'Workspace : $wsName',
      if (project != null)
        'Projet actif : ${project.name}'
      else
        'Aucun projet actif (outils Workspace, Design, ADR & Run prêts)',
      '$domainCount domaine(s) Design',
    ];

    final statusColor = isRunning ? const Color(0xFF22C55E) : colors.outline;

    return Container(
      color: SpecForgeGlass.fill(colors),
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
      child: Wrap(
        spacing: 16,
        runSpacing: 12,
        crossAxisAlignment: WrapCrossAlignment.center,
        alignment: WrapAlignment.spaceBetween,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.hub_rounded,
                  color: colors.onPrimaryContainer,
                  size: 22,
                ),
              ),
              const SizedBox(width: 14),
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 640),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 10,
                      runSpacing: 6,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          'Serveur MCP · Accès Outils IA',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Container(
                          key: const ValueKey('mcp-status-pill'),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: isRunning
                                ? statusColor.withValues(alpha: 0.16)
                                : colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: statusColor.withValues(alpha: 0.45),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 8,
                                height: 8,
                                decoration: BoxDecoration(
                                  color: statusColor,
                                  shape: BoxShape.circle,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                isRunning
                                    ? 'Actif · :${mcp.activePort}'
                                    : 'Arrêté',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: isRunning
                                      ? statusColor
                                      : colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      subtitleParts.join(' · '),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              OutlinedButton.icon(
                key: const ValueKey('mcp-copy-url-btn'),
                onPressed: () => _copyToClipboard(
                  mcp.mcpEndpointUrl,
                  'URL MCP copiée : ${mcp.mcpEndpointUrl}',
                ),
                icon: const Icon(Icons.link_rounded, size: 18),
                label: Text(mcp.mcpEndpointUrl),
              ),
              const SizedBox(width: 10),
              FilledButton.icon(
                key: const ValueKey('mcp-toggle-server-btn'),
                style: isRunning
                    ? FilledButton.styleFrom(
                        backgroundColor: colors.error,
                        foregroundColor: colors.onError,
                      )
                    : null,
                onPressed: mcp.isStarting
                    ? null
                    : () {
                        if (isRunning) {
                          unawaited(mcp.stop());
                        } else {
                          unawaited(mcp.start());
                        }
                      },
                icon: mcp.isStarting
                    ? const SizedBox(
                        width: 16,
                        height: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : Icon(
                        isRunning
                            ? Icons.stop_circle_outlined
                            : Icons.play_arrow_rounded,
                        size: 20,
                      ),
                label: Text(
                  isRunning ? 'Arrêter le serveur' : 'Démarrer le serveur',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildLeftColumn(
    BuildContext context,
    ColorScheme colors,
    ThemeData theme,
    SpecMcpServerController mcp,
  ) {
    final config = mcp.config;
    final sessions = mcp.activeSessions;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(Icons.tune_rounded, size: 18, color: colors.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Configuration & Sécurité',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'Écoute strictement locale sur 127.0.0.1 (loopback) avec '
                  'protection contre le DNS rebinding.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      child: TextField(
                        key: const ValueKey('mcp-port-field'),
                        controller: _portController,
                        keyboardType: TextInputType.number,
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(5),
                        ],
                        decoration: InputDecoration(
                          labelText: 'Port local (127.0.0.1)',
                          isDense: true,
                          border: const OutlineInputBorder(),
                          errorText: _portError,
                        ),
                        onSubmitted: (_) => unawaited(_applyPort()),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: OutlinedButton(
                        key: const ValueKey('mcp-apply-port-btn'),
                        onPressed: () => unawaited(_applyPort()),
                        child: const Text('Appliquer'),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                _buildEndpointRow(
                  theme,
                  colors,
                  label: 'Streamable HTTP (recommandé)',
                  url: mcp.mcpEndpointUrl,
                ),
                const SizedBox(height: 6),
                _buildEndpointRow(
                  theme,
                  colors,
                  label: 'SSE hérité (2024-11-05)',
                  url: mcp.sseEndpointUrl,
                ),
                const Divider(height: 24),
                SwitchListTile(
                  key: const ValueKey('mcp-readonly-switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Mode lecture seule (recommandé)'),
                  subtitle: Text(
                    config.allowMutatingTools
                        ? 'Les outils de modification et de pilotage UI sont autorisés.'
                        : 'Seuls les outils d’inspection, recherche et audit sont exposés.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: !config.allowMutatingTools,
                  onChanged: (readOnly) =>
                      unawaited(mcp.setAllowMutatingTools(!readOnly)),
                ),
                SwitchListTile(
                  key: const ValueKey('mcp-reverse-automation-switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Automatisation Reverse Spec & Backend'),
                  subtitle: Text(
                    config.allowReverseAutomationTools
                        ? 'Imports Reverse Spec/Backend, rejeu, sync disque, modération et CRUD Design Backend autorisés.'
                        : 'Bloqué : seuls les outils de préparation/validation/preview Reverse sont exposés.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: config.allowReverseAutomationTools,
                  onChanged: (v) =>
                      unawaited(mcp.setAllowReverseAutomationTools(v)),
                ),
                SwitchListTile(
                  key: const ValueKey('mcp-confirm-reverse-imports-switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Confirmer les imports Reverse Spec'),
                  subtitle: Text(
                    config.confirmReverseImports
                        ? 'SpecForge affiche le contrôle et attend votre accord avant d’enregistrer.'
                        : 'L’IA importe sans vous demander : à réserver aux imports sans surveillance.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: config.confirmReverseImports,
                  onChanged: config.allowReverseAutomationTools
                      ? (v) => unawaited(mcp.setConfirmReverseImports(v))
                      : null,
                ),
                SwitchListTile(
                  key: const ValueKey('mcp-autostart-switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Démarrage automatique'),
                  subtitle: Text(
                    'Démarre le serveur MCP dès l’ouverture de SpecForge.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: config.autoStart,
                  onChanged: (v) => unawaited(mcp.setAutoStart(v)),
                ),
                SwitchListTile(
                  key: const ValueKey('mcp-auth-switch'),
                  contentPadding: EdgeInsets.zero,
                  dense: true,
                  title: const Text('Protection par jeton Bearer'),
                  subtitle: Text(
                    'Exige un en-tête Authorization: Bearer <token>.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  value: config.requireAuth,
                  onChanged: (v) => unawaited(mcp.setRequireAuth(v)),
                ),
                if (config.requireAuth) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: 0.6,
                      ),
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                        color: colors.outlineVariant.withValues(alpha: 0.7),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: SelectableText(
                            _showAuthToken
                                ? config.authToken
                                : '•' * config.authToken.length.clamp(12, 24),
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                        IconButton(
                          tooltip: _showAuthToken ? 'Masquer' : 'Afficher',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: Icon(
                            _showAuthToken
                                ? Icons.visibility_off_outlined
                                : Icons.visibility_outlined,
                          ),
                          onPressed: () =>
                              setState(() => _showAuthToken = !_showAuthToken),
                        ),
                        IconButton(
                          key: const ValueKey('mcp-copy-token-btn'),
                          tooltip: 'Copier le jeton',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: const Icon(Icons.copy_rounded),
                          onPressed: () => _copyToClipboard(
                            config.authToken,
                            'Jeton Bearer copié dans le presse-papiers.',
                          ),
                        ),
                        IconButton(
                          key: const ValueKey('mcp-regen-token-btn'),
                          tooltip: 'Régénérer un nouveau jeton',
                          visualDensity: VisualDensity.compact,
                          iconSize: 18,
                          icon: const Icon(Icons.refresh_rounded),
                          onPressed: () => unawaited(mcp.regenerateAuthToken()),
                        ),
                      ],
                    ),
                  ),
                ],
                const Divider(height: 24),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _StatChip(
                      icon: Icons.devices_outlined,
                      label: '${sessions.length} client(s)',
                    ),
                    _StatChip(
                      icon: Icons.swap_horiz_rounded,
                      label: '${mcp.totalRequestsCount} req.',
                    ),
                    _StatChip(
                      icon: Icons.build_circle_outlined,
                      label: '${mcp.totalToolCallsCount} appel(s) outil',
                    ),
                  ],
                ),
                if (sessions.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final s in sessions)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          avatar: const Icon(
                            Icons.smart_toy_outlined,
                            size: 14,
                          ),
                          label: Text(
                            '${s.displayLabel} (${s.protocolVersion})',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: 14),
        Card(
          margin: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Icon(
                      Icons.integration_instructions_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'Connexion rapide (Clients IA)',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final kind in SpecMcpClientSnippetKind.values)
                      ChoiceChip(
                        key: ValueKey('mcp-snippet-${kind.name}'),
                        visualDensity: VisualDensity.compact,
                        label: Text(kind.label),
                        selected: _snippetKind == kind,
                        onSelected: (_) => setState(() => _snippetKind = kind),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _snippetHint(_snippetKind, mcp),
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.55,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: SelectableText(
                    mcp.buildClientConfigSnippet(_snippetKind),
                    key: const ValueKey('mcp-snippet-code'),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                      height: 1.4,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                Align(
                  alignment: Alignment.centerRight,
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.end,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('mcp-copy-agent-instructions-btn'),
                        onPressed: () => _copyToClipboard(
                          mcp.buildAgentSyncInstructionsSnippet(),
                          'Consignes AGENTS.md / CLAUDE.md copiées.',
                        ),
                        icon: const Icon(Icons.description_outlined, size: 16),
                        label: const Text('Consignes IA (AGENTS / CLAUDE.md)'),
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('mcp-copy-snippet-btn'),
                        onPressed: () => _copyToClipboard(
                          mcp.buildClientConfigSnippet(_snippetKind),
                          'Configuration ${_snippetKind.label} copiée.',
                        ),
                        icon: const Icon(Icons.copy_rounded, size: 16),
                        label: const Text('Copier la configuration'),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildEndpointRow(
    ThemeData theme,
    ColorScheme colors, {
    required String label,
    required String url,
  }) {
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              SelectableText(
                url,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Copier $url',
          visualDensity: VisualDensity.compact,
          iconSize: 16,
          icon: const Icon(Icons.copy_outlined),
          onPressed: () => _copyToClipboard(url, 'URL copiée : $url'),
        ),
      ],
    );
  }

  String _snippetHint(
    SpecMcpClientSnippetKind kind,
    SpecMcpServerController mcp,
  ) => switch (kind) {
    SpecMcpClientSnippetKind.vsCode =>
      'Ajoutez ce bloc dans .vscode/mcp.json ou vos paramètres utilisateur VS Code.',
    SpecMcpClientSnippetKind.claudeCode =>
      'Exécutez cette commande dans votre terminal pour enregistrer SpecForge dans Claude Code.',
    SpecMcpClientSnippetKind.openCode =>
      'Ajoutez ce bloc dans opencode.json (ou exécutez : opencode mcp add specforge --url ${mcp.mcpEndpointUrl}).',
    SpecMcpClientSnippetKind.cursor =>
      'Ajoutez ce bloc dans .cursor/mcp.json (ou ~/.cursor/mcp.json).',
    SpecMcpClientSnippetKind.genericJson =>
      'Configuration compatible avec Windsurf et les clients MCP Streamable HTTP / SSE.',
    SpecMcpClientSnippetKind.curl =>
      'Testez immédiatement la découverte des outils (tools/list) en ligne de commande.',
  };

  Widget _buildRightPanel(
    BuildContext context,
    ColorScheme colors,
    ThemeData theme,
    SpecMcpServerController mcp,
    List<SpecMcpToolDescriptor> allTools,
    List<SpecMcpToolDescriptor> enabledTools,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          color: SpecForgeGlass.fill(colors),
          child: Row(
            children: [
              SegmentedButton<_McpRightTab>(
                segments: [
                  ButtonSegment<_McpRightTab>(
                    value: _McpRightTab.tools,
                    icon: const Icon(Icons.handyman_outlined, size: 16),
                    label: Text(
                      'Outils IA (${enabledTools.length}/${allTools.length})',
                    ),
                  ),
                  ButtonSegment<_McpRightTab>(
                    value: _McpRightTab.logs,
                    icon: const Icon(Icons.receipt_long_outlined, size: 16),
                    label: Text('Journal (${mcp.callLog.length})'),
                  ),
                ],
                selected: <_McpRightTab>{_activeTab},
                onSelectionChanged: (selection) {
                  setState(() => _activeTab = selection.first);
                },
              ),
              const Spacer(),
              if (_activeTab == _McpRightTab.tools &&
                  mcp.config.disabledToolNames.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('mcp-enable-all-tools-btn'),
                  onPressed: () => unawaited(mcp.enableAllTools()),
                  icon: const Icon(Icons.done_all_rounded, size: 16),
                  label: const Text('Tout réactiver'),
                ),
              if (_activeTab == _McpRightTab.logs && mcp.callLog.isNotEmpty)
                TextButton.icon(
                  key: const ValueKey('mcp-clear-logs-btn'),
                  onPressed: mcp.clearCallLog,
                  icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                  label: const Text('Effacer le journal'),
                ),
            ],
          ),
        ),
        const Divider(height: 1, thickness: 1),
        Expanded(
          child: _activeTab == _McpRightTab.tools
              ? _buildToolsTab(context, colors, theme, mcp, allTools)
              : _buildLogsTab(context, colors, theme, mcp),
        ),
      ],
    );
  }

  Widget _buildToolsTab(
    BuildContext context,
    ColorScheme colors,
    ThemeData theme,
    SpecMcpServerController mcp,
    List<SpecMcpToolDescriptor> allTools,
  ) {
    final presentCategories = <SpecMcpToolCategory>[
      for (final cat in SpecMcpToolCategory.values)
        if (allTools.any((t) => t.category == cat)) cat,
    ];

    final query = _searchQuery.trim().toLowerCase();
    final filtered = allTools.where((tool) {
      if (_selectedCategory != null && tool.category != _selectedCategory) {
        return false;
      }
      if (query.isEmpty) return true;
      return tool.name.toLowerCase().contains(query) ||
          tool.description.toLowerCase().contains(query) ||
          tool.category.label.toLowerCase().contains(query);
    }).toList();

    final hasActiveProject = widget.controller.project != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              TextField(
                key: const ValueKey('mcp-tools-search-field'),
                controller: _searchController,
                decoration: InputDecoration(
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText:
                      'Filtrer les outils IA (nom, domaine, description)…',
                  isDense: true,
                  border: const OutlineInputBorder(),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                ),
                onChanged: (v) => setState(() => _searchQuery = v),
              ),
              const SizedBox(height: 10),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(right: 6),
                      child: FilterChip(
                        visualDensity: VisualDensity.compact,
                        label: Text('Tous (${allTools.length})'),
                        selected: _selectedCategory == null,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = null),
                      ),
                    ),
                    for (final cat in presentCategories)
                      Padding(
                        padding: const EdgeInsets.only(right: 6),
                        child: FilterChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '${cat.label} (${allTools.where((t) => t.category == cat).length})',
                          ),
                          selected: _selectedCategory == cat,
                          onSelected: (_) => setState(
                            () => _selectedCategory = _selectedCategory == cat
                                ? null
                                : cat,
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
          child: filtered.isEmpty
              ? Center(
                  child: Text(
                    'Aucun outil IA ne correspond à ce filtre.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(12),
                  itemCount: filtered.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final tool = filtered[index];
                    final enabled = mcp.isToolEnabled(tool.name);
                    final blockedByReverse =
                        tool.requiresReverseAutomation &&
                        !mcp.config.allowReverseAutomationTools;
                    final blockedByReadOnly =
                        !tool.isReadOnly &&
                        !tool.requiresReverseAutomation &&
                        !mcp.config.allowMutatingTools;
                    final blockedByPolicy =
                        blockedByReverse || blockedByReadOnly;
                    final missingProject =
                        tool.requiresActiveProject && !hasActiveProject;

                    return Card(
                      margin: EdgeInsets.zero,
                      color: enabled
                          ? SpecForgeGlass.fill(colors)
                          : SpecForgeGlass.fill(colors),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      SelectableText(
                                        tool.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w700,
                                              color: enabled
                                                  ? colors.onSurface
                                                  : colors.onSurfaceVariant,
                                            ),
                                      ),
                                      _BadgeTag(
                                        label: tool.category.label,
                                        background:
                                            colors.secondaryContainer,
                                        foreground:
                                            colors.onSecondaryContainer,
                                      ),
                                      _BadgeTag(
                                        label: tool.isReadOnly
                                            ? 'Lecture seule'
                                            : (tool.isDestructive
                                                  ? 'Écriture'
                                                  : 'Pilotage UI'),
                                        background: tool.isReadOnly
                                            ? const Color(
                                                0xFF14B8A6,
                                              ).withValues(alpha: 0.16)
                                            : const Color(
                                                0xFFF59E0B,
                                              ).withValues(alpha: 0.18),
                                        foreground: tool.isReadOnly
                                            ? SpecForgeGlass.tone(const Color(0xFF0F766E), colors)
                                            : SpecForgeGlass.tone(const Color(0xFFB45309), colors),
                                      ),
                                      if (missingProject)
                                        _BadgeTag(
                                          label: 'Projet requis',
                                          background: colors.tertiaryContainer,
                                          foreground:
                                              colors.onTertiaryContainer,
                                        ),
                                    ],
                                  ),
                                  const SizedBox(height: 6),
                                  Text(
                                    tool.description,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(width: 12),
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Tooltip(
                                  message: blockedByReverse
                                      ? 'Activez « Automatisation Reverse Spec & Backend » pour autoriser cet outil'
                                      : (blockedByReadOnly
                                            ? 'Désactivez « Mode lecture seule » pour autoriser cet outil'
                                            : (enabled
                                                  ? 'Désactiver cet outil en MCP'
                                                  : 'Activer cet outil en MCP')),
                                  child: Switch(
                                    key: ValueKey('mcp-tool-switch-${tool.name}'),
                                    value: enabled,
                                    onChanged: blockedByPolicy
                                        ? null
                                        : (v) => unawaited(
                                            mcp.setToolEnabled(tool.name, v),
                                          ),
                                  ),
                                ),
                                OutlinedButton.icon(
                                  key: ValueKey('mcp-test-tool-${tool.name}'),
                                  style: OutlinedButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 4,
                                    ),
                                  ),
                                  onPressed: () =>
                                      unawaited(_openToolTestDialog(tool)),
                                  icon: const Icon(
                                    Icons.play_arrow_outlined,
                                    size: 16,
                                  ),
                                  label: const Text('Tester'),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildLogsTab(
    BuildContext context,
    ColorScheme colors,
    ThemeData theme,
    SpecMcpServerController mcp,
  ) {
    final logs = mcp.callLog;
    if (logs.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.receipt_long_outlined,
                size: 40,
                color: colors.onSurfaceVariant.withValues(alpha: 0.6),
              ),
              const SizedBox(height: 10),
              Text(
                'Aucun appel MCP enregistré',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Démarrez le serveur MCP et connectez votre assistant IA '
                '(VS Code, Claude Code, Cursor…), ou cliquez sur « Tester » '
                'sur un outil pour observer les échanges ici.',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return ListView.separated(
      padding: const EdgeInsets.all(12),
      itemCount: logs.length,
      separatorBuilder: (_, _) => const SizedBox(height: 8),
      itemBuilder: (context, index) {
        final entry = logs[index];
        final localTs = entry.timestamp.toLocal();
        final timeText =
            '${localTs.hour.toString().padLeft(2, '0')}:'
            '${localTs.minute.toString().padLeft(2, '0')}:'
            '${localTs.second.toString().padLeft(2, '0')}';

        return Card(
          margin: EdgeInsets.zero,
          child: ExpansionTile(
            tilePadding: const EdgeInsets.symmetric(
              horizontal: 14,
              vertical: 2,
            ),
            childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 12),
            leading: Icon(
              entry.isError
                  ? Icons.error_outline_rounded
                  : Icons.check_circle_outline_rounded,
              color: entry.isError ? colors.error : const Color(0xFF22C55E),
              size: 20,
            ),
            title: Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  entry.toolName ?? entry.method,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (entry.clientLabel != null)
                  _BadgeTag(
                    label: entry.clientLabel!,
                    background: colors.secondaryContainer,
                    foreground: colors.onSecondaryContainer,
                  ),
                Text(
                  '$timeText · ${entry.durationMs} ms',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            subtitle: Text(
              entry.summary,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            children: [
              if (entry.arguments.isNotEmpty) ...[
                Align(
                  alignment: Alignment.centerLeft,
                  child: Text(
                    'Arguments :',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                const SizedBox(height: 4),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SelectableText(
                    const JsonEncoder.withIndent('  ').convert(entry.arguments),
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
                const SizedBox(height: 8),
              ],
              if (entry.resultPreview != null) ...[
                Row(
                  children: [
                    Text(
                      'Résultat JSON :',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _copyToClipboard(
                        entry.resultPreview!,
                        'Résultat JSON copié.',
                      ),
                      icon: const Icon(Icons.copy_rounded, size: 14),
                      label: const Text('Copier'),
                    ),
                  ],
                ),
                Container(
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 260),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.5,
                    ),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      entry.resultPreview!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _StatChip extends StatelessWidget {
  const _StatChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: colors.onSurfaceVariant),
          const SizedBox(width: 6),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _BadgeTag extends StatelessWidget {
  const _BadgeTag({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: foreground,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

class _McpToolPlaygroundDialog extends StatefulWidget {
  const _McpToolPlaygroundDialog({
    required this.descriptor,
    required this.mcpController,
  });

  final SpecMcpToolDescriptor descriptor;
  final SpecMcpServerController mcpController;

  @override
  State<_McpToolPlaygroundDialog> createState() =>
      _McpToolPlaygroundDialogState();
}

class _McpToolPlaygroundDialogState extends State<_McpToolPlaygroundDialog> {
  final TextEditingController _argsController = TextEditingController(
    text: '{}',
  );
  bool _running = false;
  String? _argsError;
  String? _resultJson;
  bool _resultIsError = false;
  int? _durationMs;

  @override
  void dispose() {
    _argsController.dispose();
    super.dispose();
  }

  Future<void> _execute() async {
    final raw = _argsController.text.trim();
    Map<String, Object?> args = const <String, Object?>{};
    if (raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is! Map) {
          setState(() => _argsError = 'Les arguments doivent être un objet JSON.');
          return;
        }
        args = Map<String, Object?>.from(
          decoded.map((k, v) => MapEntry(k.toString(), v)),
        );
      } catch (e) {
        setState(() => _argsError = 'JSON invalide : $e');
        return;
      }
    }

    setState(() {
      _argsError = null;
      _running = true;
    });

    final result = await widget.mcpController.invokeTool(
      widget.descriptor.name,
      arguments: args,
      bypassEnabledCheck: true,
    );
    if (!mounted) return;
    setState(() {
      _running = false;
      _resultIsError = result.isError;
      _durationMs = result.durationMs;
      _resultJson = const JsonEncoder.withIndent('  ').convert(result.data);
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final schemaJson = const JsonEncoder.withIndent(
      '  ',
    ).convert(widget.descriptor.declaration.parametersSchema);

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.play_circle_outline_rounded, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: SelectableText(
              widget.descriptor.name,
              style: theme.textTheme.titleMedium?.copyWith(
                fontFamily: 'monospace',
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                widget.descriptor.description,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              ExpansionTile(
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Schéma des paramètres (JSON Schema)',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                children: [
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 180),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest.withValues(
                        alpha: 0.5,
                      ),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        schemaJson,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('mcp-playground-args-field'),
                controller: _argsController,
                maxLines: 4,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
                decoration: InputDecoration(
                  labelText: 'Arguments JSON',
                  border: const OutlineInputBorder(),
                  errorText: _argsError,
                ),
              ),
              if (_resultJson != null) ...[
                const SizedBox(height: 14),
                Row(
                  children: [
                    Icon(
                      _resultIsError
                          ? Icons.error_outline_rounded
                          : Icons.check_circle_outline_rounded,
                      size: 16,
                      color: _resultIsError
                          ? colors.error
                          : const Color(0xFF22C55E),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      _resultIsError ? 'Erreur' : 'Résultat MCP',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (_durationMs != null) ...[
                      const SizedBox(width: 8),
                      Text(
                        '($_durationMs ms)',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 6),
                Container(
                  key: const ValueKey('mcp-playground-result'),
                  width: double.infinity,
                  constraints: const BoxConstraints(maxHeight: 260),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.55,
                    ),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: _resultIsError
                          ? colors.error.withValues(alpha: 0.5)
                          : colors.outlineVariant,
                    ),
                  ),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      _resultJson!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
        FilledButton.icon(
          key: const ValueKey('mcp-playground-run-btn'),
          onPressed: _running ? null : () => unawaited(_execute()),
          icon: _running
              ? const SizedBox(
                  width: 14,
                  height: 14,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.play_arrow_rounded, size: 18),
          label: const Text('Exécuter l’outil'),
        ),
      ],
    );
  }
}

/// Composants partagés de l'expérience **Pilotage MCP** pour les ateliers
/// `Spec > Reverse spec` et `Design > Reverse API Backend` :
/// - [ReverseWorkflowMode] et [ReverseWorkflowModeBar] (bascule Pilotage MCP / Mode manuel),
/// - [ReverseMcpStatusBanner] (état temps réel du serveur MCP et actions directes),
/// - [ReverseScopeSummaryTile] (section pliable de périmètre avec résumé compact),
/// - [ReverseMcpWorkspacePanel] (sélecteur maître/détail des scénarios MCP, copie et historique).
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/reverse_import_history_store.dart';
import '../../services/spec_mcp_server.dart';
import '../spec_forge_prism_scope.dart';
import 'reverse_mcp_prompt_dialog.dart';

/// Mode d'exécution affiché dans les ateliers Reverse Spec et Reverse API Backend.
enum ReverseWorkflowMode {
  /// Parcours recommandé piloté par un client IA connecté au serveur MCP local.
  mcp,

  /// Parcours manuel historique : copie du prompt autonome puis import de dossier JSON.
  manual,
}

/// Barre supérieure compacte permettant de basculer entre **Pilotage MCP**
/// (par défaut) et **Mode manuel (Prompt & import JSON)**.
class ReverseWorkflowModeBar extends StatelessWidget {
  /// Crée la barre de sélection de mode.
  const ReverseWorkflowModeBar({
    required this.mode,
    required this.onModeChanged,
    this.keyPrefix = 'reverse',
    this.disabled = false,
    this.mcpController,
    this.onOpenMcpSettings,
    super.key,
  });

  /// Mode actuellement actif.
  final ReverseWorkflowMode mode;

  /// Callback de changement de mode.
  final ValueChanged<ReverseWorkflowMode> onModeChanged;

  /// Préfixe de clés stables pour les tests widget.
  final String keyPrefix;

  /// Désactive le changement de mode pendant un traitement bloquant.
  final bool disabled;

  /// Contrôleur MCP optionnel pour afficher une pastille de statut dans la barre.
  final SpecMcpServerController? mcpController;

  /// Ouvre l'onglet MCP du shell.
  final VoidCallback? onOpenMcpSettings;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mcp = mcpController;

    Widget buildTrailing() {
      if (mcp == null) {
        return const SizedBox.shrink();
      }
      return ListenableBuilder(
        listenable: mcp,
        builder: (context, _) {
          final isReady =
              mcp.isRunning && mcp.config.allowReverseAutomationTools;
          final dotColor = isReady
              ? const Color(0xFF22C55E)
              : (mcp.isRunning ? Colors.amber.shade700 : colors.outline);
          final label = isReady
              ? 'MCP prêt · :${mcp.activePort}'
              : (mcp.isRunning ? 'MCP actif · Reverse off' : 'MCP arrêté');
          return InkWell(
            key: ValueKey('$keyPrefix-mode-bar-mcp-pill'),
            onTap: onOpenMcpSettings,
            borderRadius: BorderRadius.circular(999),
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: dotColor,
                      shape: BoxShape.circle,
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    label,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          );
        },
      );
    }

    return Container(
      key: ValueKey('$keyPrefix-workflow-mode-bar'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 580;
          return Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              SegmentedButton<ReverseWorkflowMode>(
                key: ValueKey('$keyPrefix-workflow-mode-toggle'),
                showSelectedIcon: false,
                segments: <ButtonSegment<ReverseWorkflowMode>>[
                  ButtonSegment<ReverseWorkflowMode>(
                    value: ReverseWorkflowMode.mcp,
                    icon: const Icon(Icons.hub_rounded, size: 16),
                    label: compact
                        ? Text(
                            'MCP',
                            key: ValueKey('$keyPrefix-mode-mcp'),
                            overflow: TextOverflow.ellipsis,
                          )
                        : Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                'Pilotage MCP',
                                key: ValueKey('$keyPrefix-mode-mcp'),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: mode == ReverseWorkflowMode.mcp
                                      ? colors.primary.withValues(alpha: 0.16)
                                      : colors.secondaryContainer,
                                  borderRadius: BorderRadius.circular(999),
                                ),
                                child: Text(
                                  'Recommandé',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: mode == ReverseWorkflowMode.mcp
                                        ? colors.primary
                                        : colors.onSecondaryContainer,
                                  ),
                                ),
                              ),
                            ],
                          ),
                  ),
                  ButtonSegment<ReverseWorkflowMode>(
                    value: ReverseWorkflowMode.manual,
                    icon: const Icon(Icons.folder_open_rounded, size: 16),
                    label: Text(
                      compact ? 'Manuel' : 'Mode manuel (Prompt & JSON)',
                      key: ValueKey('$keyPrefix-mode-manual'),
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
                selected: <ReverseWorkflowMode>{mode},
                onSelectionChanged: disabled
                    ? null
                    : (selection) {
                        if (selection.isNotEmpty) {
                          onModeChanged(selection.first);
                        }
                      },
              ),
              if (mcp != null) buildTrailing(),
            ],
          );
        },
      ),
    );
  }
}

/// Bandeau de statut et d'actions rapides en direct pour le serveur MCP local.
class ReverseMcpStatusBanner extends StatelessWidget {
  /// Crée le bandeau de statut MCP.
  const ReverseMcpStatusBanner({
    required this.mode,
    this.mcpController,
    this.onOpenMcpSettings,
    super.key,
  });

  /// Atelier concerné (`reverseSpec` ou `reverseDesignBackend`).
  final ReverseMcpPromptMode mode;

  /// Contrôleur réactif du serveur MCP (si null, affiche un guide statique).
  final SpecMcpServerController? mcpController;

  /// Callback ouvrant l'onglet MCP du shell.
  final VoidCallback? onOpenMcpSettings;

  @override
  Widget build(BuildContext context) {
    final mcp = mcpController;
    if (mcp == null) {
      return _buildFallbackBanner(context);
    }
    return ListenableBuilder(
      listenable: mcp,
      builder: (context, _) => _buildLiveBanner(context, mcp),
    );
  }

  Widget _buildFallbackBanner(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      key: const ValueKey('reverse-mcp-status-banner'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: 0.25),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.primary.withValues(alpha: 0.35)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.hub_outlined, size: 18, color: colors.primary),
              const SizedBox(width: 10),
              Flexible(
                child: Text(
                  'Connectez Claude Code, VS Code Copilot, OpenCode ou Cursor au serveur MCP local `specforge` et activez « Automatisation Reverse Spec & Backend » dans Outils › Connexion aux agents IA.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          if (onOpenMcpSettings != null)
            OutlinedButton.icon(
              key: const ValueKey('reverse-mcp-open-settings-btn'),
              onPressed: onOpenMcpSettings,
              icon: const Icon(Icons.tune_rounded, size: 16),
              label: const Text('Configurer MCP'),
            ),
        ],
      ),
    );
  }

  Widget _buildLiveBanner(BuildContext context, SpecMcpServerController mcp) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final isRunning = mcp.isRunning;
    final isStarting = mcp.isStarting;
    final reverseEnabled = mcp.config.allowReverseAutomationTools;
    final confirmImports = mcp.config.confirmReverseImports;
    final isReady = isRunning && reverseEnabled;
    final sessionsCount = mcp.activeSessions.length;

    final Color accentColor;
    final Color bgColor;
    final IconData statusIcon;
    final String title;
    final String subtitle;

    if (isReady) {
      accentColor = isDark ? const Color(0xFF4ADE80) : const Color(0xFF15803D);
      bgColor = accentColor.withValues(alpha: isDark ? 0.12 : 0.08);
      statusIcon = Icons.check_circle_rounded;
      title = 'Serveur MCP prêt pour l’automatisation Reverse';
      subtitle =
          'Endpoint ${mcp.mcpEndpointUrl}'
          '${sessionsCount > 0 ? ' · $sessionsCount client(s) connecté(s)' : ' · en attente d’un client IA (Claude Code, Copilot, OpenCode, Cursor)'}';
    } else if (!isRunning && !reverseEnabled) {
      accentColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      bgColor = accentColor.withValues(alpha: isDark ? 0.12 : 0.09);
      statusIcon = Icons.hub_outlined;
      title = 'Serveur MCP arrêté · Automatisation Reverse désactivée';
      subtitle =
          'Démarrez le serveur MCP local et activez l’automatisation Reverse pour que votre client IA prépare, valide et importe sans manipulation de dossier.';
    } else if (!isRunning) {
      accentColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      bgColor = accentColor.withValues(alpha: isDark ? 0.12 : 0.09);
      statusIcon = Icons.play_circle_outline_rounded;
      title = 'Serveur MCP arrêté';
      subtitle =
          'L’automatisation Reverse est déjà autorisée : démarrez le serveur MCP local pour lancer les workflows ci-dessous.';
    } else {
      accentColor = isDark ? const Color(0xFFFBBF24) : const Color(0xFFB45309);
      bgColor = accentColor.withValues(alpha: isDark ? 0.12 : 0.09);
      statusIcon = Icons.lock_outline_rounded;
      title = 'Serveur MCP actif · Automatisation Reverse désactivée';
      subtitle =
          'Endpoint ${mcp.mcpEndpointUrl} actif en lecture seule : activez l’automatisation Reverse pour autoriser import, rejeu, enrichissement et modération.';
    }

    return Container(
      key: const ValueKey('reverse-mcp-status-banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: accentColor.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Padding(
                padding: const EdgeInsets.only(top: 1),
                child: Icon(statusIcon, size: 20, color: accentColor),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 3,
                  children: [
                    Text(
                      title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    if (mcp.lastError != null &&
                        mcp.lastError!.trim().isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 4),
                        child: Text(
                          mcp.lastError!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              if (!isRunning && SpecForgePrismScope.of(context).canEdit)
                FilledButton.icon(
                  key: const ValueKey('reverse-mcp-start-server-btn'),
                  onPressed: isStarting ? null : () => mcp.start(),
                  icon: isStarting
                      ? const SizedBox(
                          width: 15,
                          height: 15,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.play_arrow_rounded, size: 18),
                  label: Text(
                    isStarting ? 'Démarrage…' : 'Démarrer le serveur MCP',
                  ),
                ),
              if (!reverseEnabled && SpecForgePrismScope.of(context).canEdit)
                FilledButton.tonalIcon(
                  key: const ValueKey('reverse-mcp-enable-automation-btn'),
                  onPressed: () => mcp.setAllowReverseAutomationTools(true),
                  icon: const Icon(Icons.bolt_rounded, size: 17),
                  label: const Text('Activer l’automatisation Reverse'),
                ),
              if (mode == ReverseMcpPromptMode.reverseSpec && reverseEnabled)
                FilterChip(
                  key: const ValueKey('reverse-mcp-confirm-imports-chip'),
                  selected: confirmImports,
                  showCheckmark: true,
                  visualDensity: VisualDensity.compact,
                  label: const Text('Validation dans SpecForge avant import'),
                  onSelected: SpecForgePrismScope.of(context).canEdit
                      ? (v) => mcp.setConfirmReverseImports(v)
                      : null,
                ),
              if (onOpenMcpSettings != null)
                OutlinedButton.icon(
                  key: const ValueKey('reverse-mcp-open-settings-btn'),
                  onPressed: onOpenMcpSettings,
                  icon: const Icon(Icons.tune_rounded, size: 16),
                  label: const Text('Configurer MCP'),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Panneau pliable réutilisable affichant un résumé en pastilles des paramètres
/// de périmètre lorsqu'il est replié, et les champs du formulaire lorsqu'il est
/// déplié.
class ReverseScopeSummaryTile extends StatelessWidget {
  /// Crée la section pliable de périmètre.
  const ReverseScopeSummaryTile({
    required this.tileKey,
    required this.summaryPills,
    required this.child,
    this.title = 'Périmètre & options d’audit (optionnel)',
    this.subtitle =
        'Ces réglages sont injectés automatiquement dans les prompts MCP et synchronisés avec le mode manuel.',
    this.initiallyExpanded = false,
    super.key,
  });

  /// Clé stable pour l'[ExpansionTile].
  final Key tileKey;

  /// Pastilles courtes résumant la configuration courante.
  final List<String> summaryPills;

  /// Contenu déplié (champs de formulaire).
  final Widget child;

  /// Titre principal du panneau.
  final String title;

  /// Sous-titre explicatif.
  final String subtitle;

  /// État d'ouverture initial.
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Theme(
        data: theme.copyWith(dividerColor: Colors.transparent),
        child: ExpansionTile(
          key: tileKey,
          initiallyExpanded: initiallyExpanded,
          tilePadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
          childrenPadding: const EdgeInsets.fromLTRB(14, 0, 14, 14),
          leading: Icon(Icons.tune_rounded, size: 20, color: colors.primary),
          title: Text(
            title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          subtitle: Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 6,
              children: [
                Text(
                  subtitle,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                if (summaryPills.isNotEmpty)
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: [
                      for (final pill in summaryPills)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(999),
                            border: Border.all(
                              color: colors.outlineVariant.withValues(
                                alpha: 0.7,
                              ),
                            ),
                          ),
                          child: Text(
                            pill,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                    ],
                  ),
              ],
            ),
          ),
          children: [
            const Divider(height: 16),
            child,
          ],
        ),
      ),
    );
  }
}

/// Espace complet de sélection, prévisualisation et copie des scénarios IA MCP.
///
/// Utilisé directement plein-cadre dans `ReverseEngineeringView` et
/// `ReverseDesignBackendView` (`embedded: true`), ainsi que dans la boîte de
/// dialogue [showReverseMcpPromptsDialog] (`embedded: false`).
class ReverseMcpWorkspacePanel extends StatefulWidget {
  /// Crée le panneau de scénarios MCP.
  const ReverseMcpWorkspacePanel({
    required this.fullAuditPrompt,
    required this.mode,
    required this.outputDirectory,
    this.includedPaths = '',
    this.excludedPaths = '',
    this.instructions = '',
    this.domainName = '',
    this.domainCode = '',
    this.serviceName = '',
    this.serviceCode = '',
    this.reverseSpecDirectory = '',
    this.lastSavedDirectoryPath,
    this.savedEntries = const <SavedReverseImportEntry>[],
    this.embedded = true,
    this.validateBeforeCopy,
    this.onPromptCopied,
    this.onSwitchToManualMode,
    this.onOpenSavedEntryInManual,
    this.frontFramework = '',
    this.bffAuditPrompt = '',
    this.serviceIsBff = false,
    super.key,
  });

  /// Consignes complètes générées pour l'audit (aperçu secondaire).
  final String fullAuditPrompt;

  /// Atelier ciblé (`reverseSpec` ou `reverseDesignBackend`).
  final ReverseMcpPromptMode mode;

  /// Dossier de sortie relatif configuré.
  final String outputDirectory;

  /// Chemins inclus (un par ligne).
  final String includedPaths;

  /// Chemins exclus (un par ligne).
  final String excludedPaths;

  /// Consignes métier/techniques complémentaires.
  final String instructions;

  /// Nom du domaine cible (Backend).
  final String domainName;

  /// Code du domaine cible (Backend).
  final String domainCode;

  /// Nom du service cible (Backend).
  final String serviceName;

  /// Code du service cible (Backend).
  final String serviceCode;

  /// Dossier `reverse-spec/` existant (Backend).
  final String reverseSpecDirectory;

  /// Dernier chemin mémorisé pour le scénario Rejouer.
  final String? lastSavedDirectoryPath;

  /// Historique des dossiers mémorisés pour cette catégorie.
  final List<SavedReverseImportEntry> savedEntries;

  /// `true` pour un affichage intégré dans une page scrollable ; `false` pour
  /// un dialogue à hauteur fixe.
  final bool embedded;

  /// Validation optionnelle appelée avant de copier le prompt.
  final bool Function()? validateBeforeCopy;

  /// Callback appelée après copie réussie d'un prompt MCP.
  final ValueChanged<ReverseMcpPromptTemplate>? onPromptCopied;

  /// Callback permettant de basculer vers le mode manuel (Prompt & JSON).
  final VoidCallback? onSwitchToManualMode;

  /// Callback ouvrant un dossier mémorisé dans l'import manuel.
  final ValueChanged<SavedReverseImportEntry>? onOpenSavedEntryInManual;

  /// Technologie du front audité (Reverse Front), vide si à détecter.
  final String frontFramework;

  /// Consignes complètes du scénario BFF (Backend) ; vide si indisponibles.
  final String bffAuditPrompt;

  /// Le service cible est un BFF (Backend).
  final bool serviceIsBff;

  @override
  State<ReverseMcpWorkspacePanel> createState() =>
      _ReverseMcpWorkspacePanelState();
}

class _ReverseMcpWorkspacePanelState extends State<ReverseMcpWorkspacePanel> {
  String _selectedId = 'full_e2e';
  bool _pauseAfterPreviews = true;
  String? _copiedId;
  bool _showFullPrompt = false;

  String? get _effectiveLastSavedPath {
    final explicit = widget.lastSavedDirectoryPath?.trim() ?? '';
    if (explicit.isNotEmpty) return explicit;
    return widget.savedEntries.firstOrNull?.effectiveDirectoryPath;
  }

  List<ReverseMcpPromptTemplate> get _templates => buildReverseMcpPromptTemplates(
    mode: widget.mode,
    outputDirectory: widget.outputDirectory,
    includedPaths: widget.includedPaths,
    excludedPaths: widget.excludedPaths,
    instructions: widget.instructions,
    domainName: widget.domainName,
    domainCode: widget.domainCode,
    serviceName: widget.serviceName,
    serviceCode: widget.serviceCode,
    reverseSpecDirectory: widget.reverseSpecDirectory,
    lastSavedDirectoryPath: _effectiveLastSavedPath,
    pauseAfterPreviews: _pauseAfterPreviews,
    frontFramework: widget.frontFramework,
    serviceIsBff: widget.serviceIsBff,
  );

  Future<void> _copyTemplate(ReverseMcpPromptTemplate tpl) async {
    if (widget.validateBeforeCopy != null && !widget.validateBeforeCopy!()) {
      return;
    }
    try {
      await Clipboard.setData(ClipboardData(text: tpl.promptText));
      if (!mounted) return;
      setState(() => _copiedId = tpl.id);
      widget.onPromptCopied?.call(tpl);
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Prompt MCP « ${tpl.title} » copié.'),
            behavior: SnackBarBehavior.floating,
            duration: const Duration(seconds: 2),
          ),
        );
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)
        ?..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Copie impossible : ${error.message ?? error.code}'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final templates = _templates;
    final selected =
        templates.where((t) => t.id == _selectedId).firstOrNull ??
        templates.first;
    final prepareTool = widget.mode.prepareToolName;
    final usesFullPrompt = selected.promptText.contains(prepareTool);
    final showFullPrompt = usesFullPrompt && _showFullPrompt;
    final fullPrompt =
        selected.id == reverseBffAuditTemplateId &&
            widget.bffAuditPrompt.isNotEmpty
        ? widget.bffAuditPrompt
        : widget.fullAuditPrompt;

    final pauseSwitch = SwitchListTile(
      key: const ValueKey('reverse-mcp-pause-switch'),
      contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 0),
      dense: true,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.outlineVariant),
      ),
      tileColor: colors.surfaceContainerLow,
      title: const Text(
        'Pause de validation humaine après chaque prévisualisation (recommandé au 1er passage)',
      ),
      subtitle: Text(
        _pauseAfterPreviews
            ? 'L’IA s’arrête après validate_and_preview_* pour confirmer le découpage avant import.'
            : 'L’IA enchaîne directement validation et import sans pause intermédiaire.',
        style: theme.textTheme.bodySmall?.copyWith(
          color: colors.onSurfaceVariant,
        ),
      ),
      value: _pauseAfterPreviews,
      onChanged: (v) => setState(() => _pauseAfterPreviews = v),
    );

    Widget buildScenarioCard(ReverseMcpPromptTemplate tpl) {
      final isSelected = tpl.id == selected.id;
      final isCopied = _copiedId == tpl.id;
      return InkWell(
        key: ValueKey('reverse-mcp-prompt-item-${tpl.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedId = tpl.id),
        child: Container(
          padding: const EdgeInsets.all(11),
          decoration: BoxDecoration(
            color: isSelected
                ? colors.primaryContainer.withValues(alpha: 0.55)
                : colors.surfaceContainerLow,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected ? colors.primary : colors.outlineVariant,
              width: isSelected ? 1.5 : 1,
            ),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 5,
            children: [
              Row(
                children: [
                  Icon(
                    tpl.icon,
                    size: 16,
                    color: isSelected
                        ? colors.primary
                        : colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      tpl.title,
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      tpl.badge,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (isCopied) ...[
                    const SizedBox(width: 6),
                    Icon(
                      Icons.check_circle_rounded,
                      size: 14,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 3),
                    Text(
                      'Copié',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.primary,
                      ),
                    ),
                  ],
                ],
              ),
              Text(
                tpl.subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }

    Widget buildDetailPane({required bool fillHeight}) {
      final previewBox = Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.45),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: colors.outlineVariant),
        ),
        child: SingleChildScrollView(
          key: ValueKey('${selected.id}-$showFullPrompt'),
          child: SelectableText(
            showFullPrompt ? fullPrompt : selected.promptText,
            key: const ValueKey('reverse-mcp-prompt-preview'),
            style: theme.textTheme.bodySmall?.copyWith(
              fontFamily: 'monospace',
              height: 1.45,
            ),
          ),
        ),
      );

      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 420),
                child: Text(
                  selected.title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.icon(
                key: const ValueKey('reverse-mcp-prompt-copy-btn'),
                onPressed: () => _copyTemplate(selected),
                icon: Icon(
                  _copiedId == selected.id
                      ? Icons.check_rounded
                      : Icons.copy_rounded,
                  size: 18,
                ),
                label: Text(
                  _copiedId == selected.id ? 'Copié !' : 'Copier ce prompt',
                ),
              ),
            ],
          ),
          if (usesFullPrompt) ...[
            const SizedBox(height: 10),
            Align(
              alignment: Alignment.centerLeft,
              child: SegmentedButton<bool>(
                key: const ValueKey('reverse-mcp-prompt-view'),
                showSelectedIcon: false,
                segments: const [
                  ButtonSegment(value: false, label: Text('Prompt à coller')),
                  ButtonSegment(
                    value: true,
                    label: Text('Consignes complètes'),
                  ),
                ],
                selected: {showFullPrompt},
                onSelectionChanged: (value) =>
                    setState(() => _showFullPrompt = value.first),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              showFullPrompt
                  ? 'Rien à coller ici : l’outil `$prepareTool` renvoie ces consignes à l’IA, en plusieurs parties, avec le référentiel à jour du projet cible.'
                  : 'Prompt court volontairement : l’IA reçoit les consignes complètes via l’outil `$prepareTool`.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ],
          const SizedBox(height: 12),
          if (fillHeight)
            Expanded(child: previewBox)
          else
            ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 240, maxHeight: 440),
              child: previewBox,
            ),
        ],
      );
    }

    if (!widget.embedded) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: pauseSwitch,
          ),
          const Divider(height: 1),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                SizedBox(
                  width: 340,
                  child: ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: templates.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (_, index) =>
                        buildScenarioCard(templates[index]),
                  ),
                ),
                const VerticalDivider(width: 1),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: buildDetailPane(fillHeight: true),
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    final latestSaved = widget.savedEntries.firstOrNull;
    return Column(
      key: const ValueKey('reverse-mcp-workspace-panel'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 14,
      children: [
        pauseSwitch,
        if (latestSaved != null)
          Container(
            key: const ValueKey('reverse-mcp-saved-history-strip'),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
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
                    Icon(
                      latestSaved.existsOnDisk
                          ? Icons.history_rounded
                          : Icons.folder_off_outlined,
                      size: 17,
                      color: latestSaved.existsOnDisk
                          ? colors.primary
                          : colors.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Dernier dossier d’audit mémorisé'
                            '${widget.savedEntries.length > 1 ? ' (${widget.savedEntries.length} au total)' : ''}',
                            style: theme.textTheme.labelMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            latestSaved.effectiveDirectoryPath,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    TextButton.icon(
                      key: const ValueKey('reverse-mcp-select-replay-btn'),
                      onPressed: () => setState(() => _selectedId = 'replay'),
                      icon: const Icon(Icons.replay_rounded, size: 16),
                      label: const Text('Rejouer via MCP'),
                    ),
                    if (widget.onOpenSavedEntryInManual != null)
                      TextButton.icon(
                        key: const ValueKey('reverse-mcp-open-saved-manual-btn'),
                        onPressed: () =>
                            widget.onOpenSavedEntryInManual?.call(latestSaved),
                        icon: const Icon(Icons.folder_open_rounded, size: 16),
                        label: const Text('Ouvrir en import manuel'),
                      ),
                  ],
                ),
              ],
            ),
          ),
        LayoutBuilder(
          builder: (context, constraints) {
            final wide = constraints.maxWidth >= 780;
            if (wide) {
              return Container(
                height: 580,
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 340,
                      child: ListView.separated(
                        padding: const EdgeInsets.all(10),
                        itemCount: templates.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 6),
                        itemBuilder: (_, index) =>
                            buildScenarioCard(templates[index]),
                      ),
                    ),
                    const VerticalDivider(width: 1),
                    Expanded(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: buildDetailPane(fillHeight: true),
                      ),
                    ),
                  ],
                ),
              );
            }
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 12,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 6,
                  children: [
                    for (final tpl in templates) buildScenarioCard(tpl),
                  ],
                ),
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: buildDetailPane(fillHeight: false),
                ),
              ],
            );
          },
        ),
        if (widget.onSwitchToManualMode != null)
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              key: const ValueKey('reverse-mcp-switch-to-manual-btn'),
              onPressed: widget.onSwitchToManualMode,
              icon: const Icon(Icons.folder_open_rounded, size: 16),
              label: const Text(
                'Sans client MCP ? Passer au mode manuel (Prompt & import JSON)',
              ),
            ),
          ),
      ],
    );
  }
}

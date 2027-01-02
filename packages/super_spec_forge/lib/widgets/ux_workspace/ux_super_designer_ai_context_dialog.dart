/// Modale lecture seule d'inspection du contexte IA généré par `SuperSpecForge`
/// et injecté dans l'instance embarquée de `SuperDesigner`
/// ([showUxSuperDesignerAiContextDialog], [UxSuperDesignerAiContextDialog]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_designer/super_designer.dart';

import '../../services/ux_super_designer_preview_service.dart';
import '../spec_forge_glass.dart';

/// Ouvre la fenêtre modale en lecture seule affichant le contexte IA généré par
/// `SuperSpecForge` et effectivement utilisé par `SuperDesigner` pour [session].
Future<void> showUxSuperDesignerAiContextDialog(
  BuildContext context, {
  required UxSuperDesignerPreviewSession session,
  SuperDesignerSessionController? sessionController,
}) => showDialog<void>(
  context: context,
  builder: (_) => UxSuperDesignerAiContextDialog(
    session: session,
    sessionController: sessionController,
  ),
);

enum _DesignerContextTab {
  full,
  activePageSpec,
  designGuide,
  projectPrompt,
  repositories,
}

/// Dialogue lecture seule présentant toutes les couches de contexte IA générées
/// par `SuperSpecForge` pour `SuperDesigner` :
/// 1. Contexte de page active `SpecBridge` (`pageSpecContext` injecté à chaque tour Vibe IA) ;
/// 2. Charte `DESIGN.md` transmise via `SuperDesignerApp.customDesignGuide` ;
/// 3. Prompt projet complet `prompt_super_designer.md` (`UxSuperDesignerPromptExporter`) ;
/// 4. Repositories JSON provisionnés (IDs 32 hex, liaisons et schémas JSON).
class UxSuperDesignerAiContextDialog extends StatefulWidget {
  /// Crée la modale d'inspection du contexte IA pour [session].
  const UxSuperDesignerAiContextDialog({
    required this.session,
    this.sessionController,
    super.key,
  });

  /// Session de prévisualisation active.
  final UxSuperDesignerPreviewSession session;

  /// Contrôleur optionnel de la session `SuperDesignerApp` montée pour lire la
  /// route et le contexte `SpecBridge` en direct.
  final SuperDesignerSessionController? sessionController;

  @override
  State<UxSuperDesignerAiContextDialog> createState() =>
      _UxSuperDesignerAiContextDialogState();
}

class _UxSuperDesignerAiContextDialogState
    extends State<UxSuperDesignerAiContextDialog> {
  _DesignerContextTab _selectedTab = _DesignerContextTab.full;
  final TextEditingController _searchController = TextEditingController();
  final ScrollController _scrollController = ScrollController();
  String _searchQuery = '';
  String? _copiedFeedback;
  Timer? _copiedTimer;
  String? _selectedPageId;

  late final String _activeLocation;

  @override
  void initState() {
    super.initState();
    _activeLocation =
        widget.sessionController?.currentLocation ??
        widget.session.initialLocation;
    final resolvedActive = _resolveInitialActivePage();
    _selectedPageId = resolvedActive?.pageId;
  }

  @override
  void dispose() {
    _copiedTimer?.cancel();
    _searchController.dispose();
    _scrollController.dispose();
    super.dispose();
  }

  SpecBridgePageSpec? _resolveInitialActivePage() {
    final live = widget.sessionController?.resolveActiveSpecBridgePage();
    if (live != null) return live;
    final bundle = widget.session.specBridgeBundle;
    return bundle.findPage(routePath: _activeLocation) ??
        bundle.pages.firstOrNull;
  }

  SpecBridgePageSpec? get _selectedPage {
    final pages = widget.session.specBridgeBundle.pages;
    if (pages.isEmpty) return null;
    if (_selectedPageId != null) {
      for (final page in pages) {
        if (page.pageId == _selectedPageId) return page;
      }
    }
    return _resolveInitialActivePage();
  }

  String _buildVibeContextForPage(SpecBridgePageSpec? page) {
    if (page == null) {
      return '(Aucune fiche d’écran SpecBridge définie pour ce projet UX)';
    }
    final liveController = widget.sessionController?.specBridgeController;
    if (liveController != null && liveController.hasBundle) {
      final liveMatch = liveController.bundle?.findPage(
        pageId: page.pageId,
        routePath: page.routePath,
      );
      if (liveMatch != null) {
        return liveController.buildVibeContextForPage(liveMatch);
      }
    }
    return _formatPageContextFallback(page);
  }

  String _formatPageContextFallback(SpecBridgePageSpec page) {
    final bundle = widget.session.specBridgeBundle;
    final aliasToId = widget.session.aliasToRepositoryId;
    final buf = StringBuffer()
      ..writeln(
        'SPÉCIFICATION DE LA PAGE COURANTE (SuperSpecForge — ${bundle.manifest.domainName}) :',
      )
      ..writeln(
        '- Page : ${page.code.isNotEmpty ? '${page.code} — ' : ''}${page.name} (`${page.technicalName}`)',
      )
      ..writeln(
        '- Route : `${page.routePath}` · Type : `${page.pageType.name}`'
        '${page.pattern.isNotEmpty ? ' · Pattern : `${page.pattern}`' : ''}'
        '${page.shellId != null ? ' · Shell : `${page.shellId}`' : ''}',
      );
    if (page.shellId != null) {
      final shellEntry = bundle.manifest.shells
          .where((s) => s.id == page.shellId)
          .firstOrNull;
      if (shellEntry != null) {
        buf.writeln(
          '- Cadre applicatif (Shell) : **${shellEntry.name}** (`${shellEntry.id}`). '
          'Cette page est montée dans le slot `scaffold:outlet` du shell : ne duplique pas de `Scaffold`, d’`AppBar` ni de menu latéral dans `components["${page.pageId}"]` (utilise directement `"type": "layout"`).',
        );
      }
    }
    if (page.linkedRepositories.isNotEmpty) {
      buf.writeln('- Repositories liés à utiliser prioritairement :');
      for (final link in page.linkedRepositories) {
        final actualId = aliasToId[link.alias];
        final idInfo = actualId != null ? ' (id technique: `$actualId`)' : '';
        buf.writeln(
          '  - `${link.alias}`$idInfo [${link.role.label}] — collection: `${link.alias}.${link.collectionKey}`, binding ligne: `${actualId ?? link.alias}:${link.collectionKey}[?].<champ>`',
        );
      }
    }
    if (page.specMarkdown.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln(page.specMarkdown.trim());
    }
    return buf.toString().trim();
  }

  ({
    List<SpecBridgeRepositorySpec> used,
    List<SpecBridgeRepositorySpec> omitted,
  })
  _partitionRepositoriesForPage(SpecBridgePageSpec? page) {
    final allRepos = widget.session.specBridgeBundle.repositories;
    if (allRepos.isEmpty) {
      return (
        used: const <SpecBridgeRepositorySpec>[],
        omitted: const <SpecBridgeRepositorySpec>[],
      );
    }
    if (page == null) {
      return (
        used: allRepos.values.toList(),
        omitted: const <SpecBridgeRepositorySpec>[],
      );
    }
    final linkedAliases = <String>{
      for (final link in page.linkedRepositories) link.alias.toLowerCase(),
    };
    final used = <SpecBridgeRepositorySpec>[];
    final omitted = <SpecBridgeRepositorySpec>[];
    for (final repo in allRepos.values) {
      if (linkedAliases.contains(repo.alias.toLowerCase())) {
        used.add(repo);
      } else {
        omitted.add(repo);
      }
    }
    return (used: used, omitted: omitted);
  }

  String _buildRepositoriesTextForPage(SpecBridgePageSpec? page) {
    final partitioned = _partitionRepositoriesForPage(page);
    if (partitioned.used.isEmpty && partitioned.omitted.isEmpty) {
      return '(Aucun repository JSON métier provisionné dans ce bac à sable)';
    }
    const prettyJson = JsonEncoder.withIndent('  ');
    final buf = StringBuffer();
    if (partitioned.used.isEmpty) {
      buf.writeln(
        '(Aucun repository métier n’est directement utilisé par cet écran.)',
      );
    } else {
      for (final repo in partitioned.used) {
        final actualId = widget.session.aliasToRepositoryId[repo.alias];
        buf
          ..writeln(
            '### Repository `${repo.alias}` — ${repo.title} (`${repo.technicalName}`)',
          )
          ..writeln(
            '- ID technique dans le sandbox : `${actualId ?? '(non résolu)'}`',
          )
          ..writeln('- Liaison collection : `${repo.collectionBinding}`')
          ..writeln(
            '- Liaison ligne : `${actualId ?? repo.alias}:${repo.collectionKey}[?].<champ>`',
          );
        if (repo.fieldPaths.isNotEmpty) {
          buf.writeln(
            '- Attributs : ${repo.fieldPaths.map((f) => '`$f`').join(', ')}',
          );
        }
        if (repo.description.trim().isNotEmpty) {
          buf.writeln('- Description : ${repo.description.trim()}');
        }
        buf
          ..writeln('- JSON Schema Draft 2020-12 :')
          ..writeln('```json')
          ..writeln(prettyJson.convert(repo.jsonSchema))
          ..writeln('```')
          ..writeln();
      }
    }
    if (partitioned.omitted.isNotEmpty) {
      const maxNames = 12;
      final names = partitioned.omitted
          .take(maxNames)
          .map((r) => '`${r.alias}`')
          .join(', ');
      final extra = partitioned.omitted.length > maxNames
          ? ', … (+${partitioned.omitted.length - maxNames})'
          : '';
      buf.writeln(
        '_Repositories du projet non utilisés par cet écran (omis pour alléger le prompt : ${partitioned.omitted.length}) : $names$extra._',
      );
    }
    return buf.toString().trimRight();
  }

  String _screenPromptForPage(SpecBridgePageSpec? page) {
    if (page != null) {
      final scoped = widget.session.screenPromptsByPageId[page.pageId];
      if (scoped != null && scoped.trim().isNotEmpty) {
        return scoped.trim();
      }
    }
    final fallback = widget.session.superDesignerPrompt.trim();
    return fallback.isEmpty ? '(Prompt SuperDesigner vide)' : fallback;
  }

  String _buildFullText() {
    final page = _selectedPage;
    final pageContext = _buildVibeContextForPage(page);
    final designGuide = widget.session.customDesignGuide.trim();
    final reposText = _buildRepositoriesTextForPage(page);
    final partitioned = _partitionRepositoriesForPage(page);
    final totalReposCount = widget.session.specBridgeBundle.repositories.length;
    final totalChars =
        pageContext.length + designGuide.length + reposText.length;
    final estimatedTokens = totalChars == 0 ? 0 : (totalChars / 4).ceil();

    final buf = StringBuffer()
      ..writeln('================================================================')
      ..writeln(
        'CONTEXTE IA SUPERSPECFORGE → SUPERDESIGNER — ${widget.session.projectName}',
      )
      ..writeln('Route active : $_activeLocation')
      ..writeln(
        'Page SpecBridge inspectée : ${page != null ? '${page.code.isNotEmpty ? '${page.code} — ' : ''}${page.name} (${page.routePath})' : 'aucune'}',
      )
      ..writeln(
        'Dossier SpecBridge lié : ${widget.session.specBridgeDirectory.path}',
      )
      ..writeln(
        'Repositories injectés pour cet écran : ${partitioned.used.length} / $totalReposCount'
        '${partitioned.omitted.isNotEmpty ? ' (${partitioned.omitted.length} non utilisés omis)' : ''}',
      )
      ..writeln(
        'Volume injecté : $totalChars car. (~$estimatedTokens tokens) — '
        'Page active: ${pageContext.length} | Guide Design: ${designGuide.length} | '
        'Repositories utiles (${partitioned.used.length}): ${reposText.length}',
      )
      ..writeln('================================================================')
      ..writeln()
      ..writeln(
        '=== 1. CONTEXTE PAGE ACTIVE INJECTÉ DANS VIBE IA (SpecBridge · pageSpecContext) ===',
      )
      ..writeln(pageContext)
      ..writeln()
      ..writeln(
        '=== 2. CHARTE DESIGN INJECTÉE DANS LE GUIDE SYSTÈME (customDesignGuide · DESIGN.md) ===',
      )
      ..writeln(designGuide.isEmpty ? '(vide)' : designGuide)
      ..writeln()
      ..writeln(
        '=== 3. REPOSITORIES UTILES À CET ÉCRAN (${partitioned.used.length} / $totalReposCount) ===',
      )
      ..writeln(reposText);
    return buf.toString();
  }

  String _textForTab(_DesignerContextTab tab) => switch (tab) {
    _DesignerContextTab.full => _buildFullText(),
    _DesignerContextTab.activePageSpec =>
      _buildVibeContextForPage(_selectedPage),
    _DesignerContextTab.designGuide =>
      widget.session.customDesignGuide.trim().isEmpty
          ? '(Aucune charte DESIGN.md générée)'
          : widget.session.customDesignGuide.trim(),
    _DesignerContextTab.projectPrompt => _screenPromptForPage(_selectedPage),
    _DesignerContextTab.repositories =>
      _buildRepositoriesTextForPage(_selectedPage),
  };

  String _labelForTab(_DesignerContextTab tab) {
    final page = _selectedPage;
    final pageCtxLen = _buildVibeContextForPage(page).length;
    final designLen = widget.session.customDesignGuide.trim().length;
    final promptLen = _screenPromptForPage(page).length;
    final partitioned = _partitionRepositoriesForPage(page);
    final totalRepos = widget.session.specBridgeBundle.repositories.length;
    final repoCountLabel = partitioned.omitted.isNotEmpty
        ? '${partitioned.used.length}/$totalRepos'
        : '${partitioned.used.length}';
    return switch (tab) {
      _DesignerContextTab.full => 'Complet',
      _DesignerContextTab.activePageSpec =>
        'Page active · SpecBridge (${_formatCompactCount(pageCtxLen)})',
      _DesignerContextTab.designGuide =>
        'Guide Design (${_formatCompactCount(designLen)})',
      _DesignerContextTab.projectPrompt =>
        'Prompt écran (${_formatCompactCount(promptLen)})',
      _DesignerContextTab.repositories => 'Repositories ($repoCountLabel)',
    };
  }

  String _tabKeySuffix(_DesignerContextTab tab) => switch (tab) {
    _DesignerContextTab.full => 'full',
    _DesignerContextTab.activePageSpec => 'page-spec',
    _DesignerContextTab.designGuide => 'design-guide',
    _DesignerContextTab.projectPrompt => 'project-prompt',
    _DesignerContextTab.repositories => 'repositories',
  };

  void _selectTab(_DesignerContextTab tab) {
    if (_selectedTab == tab) return;
    setState(() => _selectedTab = tab);
    if (_scrollController.hasClients) {
      _scrollController.jumpTo(0);
    }
  }

  Future<void> _copyText(String text, String feedback) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!mounted) return;
    _copiedTimer?.cancel();
    setState(() => _copiedFeedback = feedback);
    _copiedTimer = Timer(const Duration(seconds: 2), () {
      if (mounted) {
        setState(() => _copiedFeedback = null);
      }
    });
  }

  ({TextSpan span, int matchCount}) _buildHighlightedSpan(
    String content,
    String query,
    TextStyle baseStyle,
    Color highlightBg,
    Color highlightFg,
  ) {
    final needle = query.trim().toLowerCase();
    if (needle.isEmpty) {
      return (span: TextSpan(text: content, style: baseStyle), matchCount: 0);
    }
    final lower = content.toLowerCase();
    final spans = <InlineSpan>[];
    var count = 0;
    var cursor = 0;
    const maxHighlightedSpans = 400;

    while (true) {
      final index = lower.indexOf(needle, cursor);
      if (index < 0) break;
      count++;
      if (count <= maxHighlightedSpans) {
        if (index > cursor) {
          spans.add(TextSpan(text: content.substring(cursor, index)));
        }
        spans.add(
          TextSpan(
            text: content.substring(index, index + needle.length),
            style: baseStyle.copyWith(
              backgroundColor: highlightBg,
              color: highlightFg,
              fontWeight: FontWeight.w700,
            ),
          ),
        );
      }
      cursor = index + needle.length;
    }

    if (count == 0) {
      return (span: TextSpan(text: content, style: baseStyle), matchCount: 0);
    }
    if (count <= maxHighlightedSpans && cursor < content.length) {
      spans.add(TextSpan(text: content.substring(cursor)));
    } else if (count > maxHighlightedSpans) {
      var nthEnd = 0;
      for (var i = 0; i < maxHighlightedSpans; i++) {
        final idx = lower.indexOf(needle, nthEnd);
        if (idx < 0) {
          nthEnd = lower.length;
          break;
        }
        nthEnd = idx + needle.length;
      }
      if (nthEnd < content.length) {
        spans.add(TextSpan(text: content.substring(nthEnd)));
      }
    }
    return (span: TextSpan(style: baseStyle, children: spans), matchCount: count);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth = (screenSize.width * 0.92).clamp(480.0, 1140.0);
    final dialogHeight = (screenSize.height * 0.90).clamp(360.0, 840.0);

    final activeText = _textForTab(_selectedTab);
    final monoStyle = TextStyle(
      fontFamily: 'Consolas',
      fontFamilyFallback: const ['Cascadia Mono', 'Courier New', 'monospace'],
      fontSize: 12.5,
      height: 1.45,
      color: colors.onSurface,
    );
    final highlighted = _buildHighlightedSpan(
      activeText,
      _searchQuery,
      monoStyle,
      colors.tertiaryContainer,
      colors.onTertiaryContainer,
    );

    final page = _selectedPage;
    final allPages = widget.session.specBridgeBundle.pages;
    final liveBound =
        widget.sessionController?.specBridgeController?.hasBundle ?? false;
    final activeTextChars = activeText.length;
    final activeEstimatedTokens =
        activeTextChars == 0 ? 0 : (activeTextChars / 4).ceil();

    return Dialog(
      key: const ValueKey('ux-preview-ai-context-dialog'),
      insetPadding: const EdgeInsets.all(16),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // En-tête
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: SpecForgeGlass.fill(colors),
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 15,
                    backgroundColor: colors.primaryContainer,
                    child: Icon(
                      Icons.data_object_rounded,
                      size: 17,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                'Contexte IA SuperDesigner · ${widget.session.projectName}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    Icons.lock_outline_rounded,
                                    size: 12,
                                    color: colors.onSecondaryContainer,
                                  ),
                                  const SizedBox(width: 4),
                                  Text(
                                    'Lecture seule',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSecondaryContainer,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Contexte généré par SuperSpecForge (SpecBridge + DESIGN.md + Prompt projet) et injecté dans le Vibe IA de SuperDesigner',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (_copiedFeedback != null) ...[
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: colors.tertiaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        _copiedFeedback!,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onTertiaryContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                  ],
                  IconButton(
                    key: const ValueKey('ux-preview-ai-context-close-btn'),
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),

            // Bandeaux supérieurs bornés pour éviter tout débordement
            ConstrainedBox(
              constraints: BoxConstraints(maxHeight: dialogHeight * 0.36),
              child: SingleChildScrollView(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    // Barre de sélection de page + recherche + copie
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: SpecForgeGlass.fill(colors),
                        border: Border(
                          bottom: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 6,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        alignment: WrapAlignment.spaceBetween,
                        children: [
                          if (allPages.length > 1 && page != null)
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  'Page inspectée :',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: colors.onSurfaceVariant,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                DropdownButton<String>(
                                  key: const ValueKey(
                                    'ux-preview-ai-context-page-selector',
                                  ),
                                  isDense: true,
                                  value: page.pageId,
                                  items: [
                                    for (final p in allPages)
                                      DropdownMenuItem<String>(
                                        value: p.pageId,
                                        child: Text(
                                          '${p.code.isNotEmpty ? '${p.code} — ' : ''}${p.name} (${p.routePath})',
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                  ],
                                  onChanged: (nextId) {
                                    if (nextId == null) return;
                                    setState(() => _selectedPageId = nextId);
                                  },
                                ),
                              ],
                            )
                          else
                            const SizedBox.shrink(),
                          Wrap(
                            spacing: 8,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              SizedBox(
                                width: 220,
                                child: TextField(
                                  key: const ValueKey(
                                    'ux-preview-ai-context-search',
                                  ),
                                  controller: _searchController,
                                  onChanged: (value) =>
                                      setState(() => _searchQuery = value),
                                  decoration: InputDecoration(
                                    isDense: true,
                                    hintText: 'Rechercher dans l’onglet…',
                                    prefixIcon: const Icon(
                                      Icons.search_rounded,
                                      size: 16,
                                    ),
                                    suffixIcon: _searchQuery.isEmpty
                                        ? null
                                        : IconButton(
                                            tooltip: 'Effacer la recherche',
                                            iconSize: 16,
                                            onPressed: () {
                                              _searchController.clear();
                                              setState(() => _searchQuery = '');
                                            },
                                            icon: const Icon(
                                              Icons.clear_rounded,
                                            ),
                                          ),
                                    border: const OutlineInputBorder(),
                                    contentPadding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 6,
                                    ),
                                  ),
                                ),
                              ),
                              if (_searchQuery.trim().isNotEmpty)
                                Text(
                                  '${highlighted.matchCount} occ.',
                                  key: const ValueKey(
                                    'ux-preview-ai-context-search-count',
                                  ),
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: highlighted.matchCount > 0
                                        ? colors.primary
                                        : colors.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              OutlinedButton.icon(
                                key: const ValueKey(
                                  'ux-preview-ai-context-copy-tab-btn',
                                ),
                                style: OutlinedButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () =>
                                    _copyText(activeText, 'Onglet copié'),
                                icon: const Icon(Icons.copy_rounded, size: 15),
                                label: const Text('Copier onglet'),
                              ),
                              FilledButton.tonalIcon(
                                key: const ValueKey(
                                  'ux-preview-ai-context-copy-all-btn',
                                ),
                                style: FilledButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _copyText(
                                  _buildFullText(),
                                  'Contexte copié',
                                ),
                                icon: const Icon(
                                  Icons.content_copy_rounded,
                                  size: 15,
                                ),
                                label: const Text('Copier tout'),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),

                    // Bandeau de métadonnées
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: SpecForgeGlass.fill(colors),
                        border: Border(
                          bottom: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          _MetaPill(
                            icon: Icons.route_rounded,
                            label: 'Route : $_activeLocation',
                            colors: colors,
                            theme: theme,
                          ),
                          if (page != null)
                            _MetaPill(
                              icon: Icons.article_outlined,
                              label:
                                  'SpecBridge : ${page.code.isNotEmpty ? page.code : page.name}',
                              colors: colors,
                              theme: theme,
                            ),
                          _MetaPill(
                            icon: liveBound
                                ? Icons.link_rounded
                                : Icons.hub_outlined,
                            label: liveBound
                                ? 'Actif dans Vibe IA'
                                : 'Lié au sandbox',
                            colors: colors,
                            theme: theme,
                            highlighted: liveBound,
                          ),
                          _MetaPill(
                            icon: Icons.storage_rounded,
                            label: () {
                              final p = _partitionRepositoriesForPage(page);
                              final total = widget
                                  .session
                                  .specBridgeBundle
                                  .repositories
                                  .length;
                              final repoPart = p.omitted.isNotEmpty
                                  ? '${p.used.length}/$total repo(s) utiles'
                                  : '${p.used.length} repo(s)';
                              return '$repoPart · ${allPages.length} page(s)';
                            }(),
                            colors: colors,
                            theme: theme,
                          ),
                          _MetaPill(
                            icon: Icons.straighten_rounded,
                            label:
                                '${_formatCompactCount(activeTextChars)} car. (~${_formatCompactCount(activeEstimatedTokens)} tokens)',
                            colors: colors,
                            theme: theme,
                          ),
                        ],
                      ),
                    ),

                    // Onglets
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: SpecForgeGlass.fill(colors),
                        border: Border(
                          bottom: BorderSide(color: colors.outlineVariant),
                        ),
                      ),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final tab in _DesignerContextTab.values)
                            ChoiceChip(
                              key: ValueKey(
                                'ux-preview-ai-context-tab-${_tabKeySuffix(tab)}',
                              ),
                              label: Text(_labelForTab(tab)),
                              selected: _selectedTab == tab,
                              visualDensity: VisualDensity.compact,
                              onSelected: (_) => _selectTab(tab),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Contenu lecture seule sélectionnable
            Expanded(
              child: Container(
                color: SpecForgeGlass.fill(colors),
                child: Scrollbar(
                  controller: _scrollController,
                  thumbVisibility: true,
                  child: SingleChildScrollView(
                    controller: _scrollController,
                    padding: const EdgeInsets.all(16),
                    child: SizedBox(
                      width: double.infinity,
                      child: SelectableText.rich(
                        highlighted.span,
                        key: const ValueKey('ux-preview-ai-context-content'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MetaPill extends StatelessWidget {
  const _MetaPill({
    required this.icon,
    required this.label,
    required this.colors,
    required this.theme,
    this.highlighted = false,
  });

  final IconData icon;
  final String label;
  final ColorScheme colors;
  final ThemeData theme;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    final bg = highlighted
        ? colors.primaryContainer
        : colors.surfaceContainerHigh;
    final fg = highlighted
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: fg),
          const SizedBox(width: 4),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: fg,
              fontWeight: highlighted ? FontWeight.w700 : FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

String _formatCompactCount(int value) {
  if (value >= 1000000) {
    return '${(value / 1000000).toStringAsFixed(1)}M';
  }
  if (value >= 10000) {
    return '${(value / 1000).toStringAsFixed(1)}k';
  }
  if (value >= 1000) {
    return '${(value / 1000).toStringAsFixed(2)}k';
  }
  return '$value';
}

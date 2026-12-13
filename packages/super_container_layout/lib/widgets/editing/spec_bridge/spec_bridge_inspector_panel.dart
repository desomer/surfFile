/// Panneau de consultation des spécifications de la page active chargé depuis
/// SuperSpecForge ([SpecBridgeInspectorPanel]).
///
/// Permet de consulter les objectifs, slots, champs de formulaire, règles de
/// gestion, repositories liés (avec copie rapide de bindings et ouverture dans
/// [JsonRepositoryManager]), maquettes, de naviguer entre les pages du manifeste,
/// de resynchroniser le dossier ou de basculer vers Vibe IA.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../models/spec_bridge/spec_bridge_models.dart';
import '../../../services/pages/editor_page_router.dart';
import '../../../services/repositories/json_repository_store.dart';
import '../../../services/spec_bridge/spec_bridge_session_controller.dart';
import '../../../theme/appearance.dart';
import '../../appearance/state_machine_scope.dart';
import '../../appearance/application_selector_dialog.dart';
import '../dialogs/editor_dialog.dart';
import '../dialogs/editor_dialog_header.dart';
import '../repositories/json_repository_manager.dart';
import 'spec_bridge_sync_dialog.dart';

/// Boîte de dialogue / panneau d'inspection du dossier de specs chargé.
class SpecBridgeInspectorPanel extends StatefulWidget {
  /// Crée le panneau d'inspection SpecBridge.
  const SpecBridgeInspectorPanel({
    required this.sessionController,
    required this.appearance,
    required this.repositoryStore,
    this.pageRouting,
    this.pickDirectory,
    this.onOpenVibeWithPage,
    super.key,
  });

  /// Contrôleur de session portant le bundle actif.
  final SpecBridgeSessionController sessionController;

  /// Contrôleur d'apparence actif.
  final ValueNotifier<Appearance> appearance;

  /// Store de repositories actif.
  final JsonRepositoryStore repositoryStore;

  /// Routeur de pages actif pour synchroniser/naviguer vers une page.
  final EditorPageRouter? pageRouting;

  /// Sélecteur de dossier injectable.
  final DirectoryPickerCallback? pickDirectory;

  /// Callback optionnelle ouvrant Vibe IA avec la spec de la page sélectionnée.
  final ValueChanged<SpecBridgePageSpec>? onOpenVibeWithPage;

  /// Ouvre le panneau d'inspection dans un [showEditorDialog].
  static Future<void> show(
    BuildContext context, {
    required SpecBridgeSessionController sessionController,
    required ValueNotifier<Appearance> appearance,
    required JsonRepositoryStore repositoryStore,
    EditorPageRouter? pageRouting,
    DirectoryPickerCallback? pickDirectory,
    ValueChanged<SpecBridgePageSpec>? onOpenVibeWithPage,
  }) => showEditorDialog<void>(
    context: context,
    preferredWidth: const AlwaysStoppedAnimation<double>(920),
    barrierDismissible: true,
    builder: (_) => SpecBridgeInspectorPanel(
      sessionController: sessionController,
      appearance: appearance,
      repositoryStore: repositoryStore,
      pageRouting: pageRouting,
      pickDirectory: pickDirectory,
      onOpenVibeWithPage: onOpenVibeWithPage,
    ),
  );

  @override
  State<SpecBridgeInspectorPanel> createState() =>
      _SpecBridgeInspectorPanelState();
}

class _SpecBridgeInspectorPanelState extends State<SpecBridgeInspectorPanel> {
  String? _selectedPageId;

  @override
  void initState() {
    super.initState();
    final active = widget.sessionController.resolveActivePage(
      pageRouting: widget.pageRouting,
      pageCatalog: widget.appearance.value.pageCatalog,
    );
    _selectedPageId = active?.pageId;
    widget.sessionController.checkForDiskUpdates();
  }

  Future<void> _openSyncDialog({required bool reloadCurrent}) async {
    final result = await SpecBridgeSyncDialog.show(
      context,
      appearance: widget.appearance,
      repositoryStore: widget.repositoryStore,
      sessionController: widget.sessionController,
      pageRouting: widget.pageRouting,
      initialDirectory: reloadCurrent
          ? widget.sessionController.directory
          : null,
      autoAnalyzeInitial: reloadCurrent,
      pickDirectory: widget.pickDirectory,
    );
    if (result != null && mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(result.toSummaryMessage()),
          duration: const Duration(seconds: 3),
        ),
      );
      setState(() {});
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.sessionController,
      builder: (context, _) {
        final bundle = widget.sessionController.bundle;
        final theme = Theme.of(context);
        final colors = theme.colorScheme;

        if (bundle == null) {
          return AlertDialog(
            titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
            title: EditorDialogHeader(
              label: 'Specs SuperSpecForge',
              actions: [
                IconButton(
                  tooltip: 'Fermer',
                  icon: const Icon(Icons.close, size: 18),
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            content: const SizedBox(
              width: 480,
              child: Text(
                'Charge un dossier initié depuis SuperSpecForge › Build › Front NoCode pour synchroniser les repositories, JSON Schemas et fiches par page.',
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Fermer'),
              ),
              FilledButton.icon(
                key: const ValueKey('spec-bridge-inspector-load-btn'),
                onPressed: () => _openSyncDialog(reloadCurrent: false),
                icon: const Icon(Icons.folder_open_rounded, size: 16),
                label: const Text('Charger un dossier…'),
              ),
            ],
          );
        }

        final pages = bundle.pages;
        SpecBridgePageSpec? selectedPage;
        if (pages.isNotEmpty) {
          selectedPage = pages
              .where((p) => p.pageId == _selectedPageId)
              .firstOrNull;
          selectedPage ??=
              widget.sessionController.resolveActivePage(
                pageRouting: widget.pageRouting,
                pageCatalog: widget.appearance.value.pageCatalog,
              ) ??
              pages.first;
        }

        return AlertDialog(
          titlePadding: const EdgeInsets.fromLTRB(20, 16, 12, 8),
          contentPadding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
          title: EditorDialogHeader(
            label: 'Specs SuperSpecForge — ${bundle.manifest.domainName}',
            actions: [
              IconButton(
                tooltip: 'Fermer',
                icon: const Icon(Icons.close, size: 18),
                onPressed: () => Navigator.of(context).pop(),
              ),
            ],
          ),
          content: SizedBox(
            width: 880,
            height: 580,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    FilledButton.tonalIcon(
                      key: const ValueKey('spec-bridge-inspector-resync-btn'),
                      onPressed: () => _openSyncDialog(reloadCurrent: true),
                      icon: const Icon(Icons.sync_rounded, size: 16),
                      label: Text(
                        widget.sessionController.hasDiskUpdates
                            ? 'Resynchroniser (mise à jour détectée)'
                            : 'Resynchroniser',
                      ),
                    ),
                    OutlinedButton.icon(
                      key: const ValueKey('spec-bridge-inspector-change-dir'),
                      onPressed: () => _openSyncDialog(reloadCurrent: false),
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('Changer de dossier'),
                    ),
                    if (selectedPage != null &&
                        widget.onOpenVibeWithPage != null)
                      FilledButton.icon(
                        key: const ValueKey('spec-bridge-inspector-vibe-btn'),
                        onPressed: () {
                          final page = selectedPage!;
                          Navigator.of(context).pop();
                          widget.onOpenVibeWithPage!(page);
                        },
                        icon: const Icon(Icons.auto_awesome_outlined, size: 16),
                        label: const Text('Construire avec Vibe IA'),
                      ),
                  ],
                ),
                const SizedBox(height: 10),
                Expanded(
                  child: pages.isEmpty
                      ? const Center(
                          child: Text('Ce dossier ne contient aucune page.'),
                        )
                      : Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            SizedBox(
                              width: 240,
                              child: ListView.separated(
                                itemCount: pages.length,
                                separatorBuilder: (_, _) =>
                                    const SizedBox(height: 4),
                                itemBuilder: (context, index) {
                                  final page = pages[index];
                                  final isSelected =
                                      page.pageId == selectedPage?.pageId;
                                  return ListTile(
                                    key: ValueKey(
                                      'spec-bridge-inspector-page-${page.pageId}',
                                    ),
                                    dense: true,
                                    selected: isSelected,
                                    shape: RoundedRectangleBorder(
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    title: Text(
                                      page.name,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    subtitle: Text(
                                      page.routePath,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                    ),
                                    trailing: widget.pageRouting != null
                                        ? IconButton(
                                            tooltip: 'Aller sur ${page.routePath}',
                                            icon: const Icon(
                                              Icons.open_in_new_rounded,
                                              size: 15,
                                            ),
                                            onPressed: () {
                                              widget.pageRouting!
                                                  .openLocationGuarded(
                                                    page.routePath,
                                                    coordinator:
                                                        AppStateMachineScope
                                                            .coordinatorReadOf(
                                                              context,
                                                            ),
                                                    origin:
                                                        'Inspecteur SpecBridge (${page.routePath})',
                                                  );
                                              setState(
                                                () =>
                                                    _selectedPageId = page.pageId,
                                              );
                                            },
                                          )
                                        : null,
                                    onTap: () => setState(
                                      () => _selectedPageId = page.pageId,
                                    ),
                                  );
                                },
                              ),
                            ),
                            VerticalDivider(
                              width: 16,
                              color: colors.outlineVariant,
                            ),
                            Expanded(
                              child: _buildPageContent(
                                context,
                                bundle: bundle,
                                page: selectedPage!,
                                theme: theme,
                                colors: colors,
                              ),
                            ),
                          ],
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildPageContent(
    BuildContext context, {
    required SpecBridgeBundle bundle,
    required SpecBridgePageSpec page,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    return DefaultTabController(
      length: 2,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            page.code.isNotEmpty ? '${page.code} — ${page.name}' : page.name,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${page.routePath} · ${page.pageType.label}'
            '${page.pattern.isNotEmpty ? ' · ${page.pattern}' : ''}'
            ' · pages/${page.slug}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(text: 'Synthèse & Bindings'),
              Tab(text: 'Fiche Markdown'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                SingleChildScrollView(
                  padding: const EdgeInsets.only(top: 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _sectionTitle(
                        theme,
                        'Repositories liés (${page.linkedRepositories.length})',
                      ),
                      if (page.linkedRepositories.isEmpty)
                        Text(
                          'Aucun repository lié à cette page.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        )
                      else
                        for (final link in page.linkedRepositories)
                          _buildRepoLinkCard(
                            context,
                            bundle: bundle,
                            link: link,
                            theme: theme,
                            colors: colors,
                          ),
                      if (page.slots.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _sectionTitle(
                          theme,
                          'Slots & Composants (${page.slots.length})',
                        ),
                        for (final slot in page.slots)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• [${slot.zone}] ${slot.title}'
                              '${slot.componentName.isNotEmpty ? ' · ${slot.componentName}' : ''}'
                              '${slot.linkedRepoAlias.isNotEmpty ? ' · repo: ${slot.linkedRepoAlias}' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                      if (page.formFields.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _sectionTitle(
                          theme,
                          'Champs de formulaire (${page.formFields.length})',
                        ),
                        for (final f in page.formFields)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• ${f.label} (${f.name}, ${f.controlType}${f.required ? ', requis' : ''})'
                              '${f.validationRule.isNotEmpty ? ' — ${f.validationRule}' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                      if (page.businessRules.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _sectionTitle(
                          theme,
                          'Règles de gestion (${page.businessRules.length})',
                        ),
                        for (final r in page.businessRules)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 4),
                            child: Text(
                              '• ${r.code.isNotEmpty ? '${r.code} — ' : ''}${r.title}'
                              '${r.effect.isNotEmpty ? ' : ${r.effect}' : ''}',
                              style: theme.textTheme.bodySmall,
                            ),
                          ),
                      ],
                      if (page.mockupRelativePaths.isNotEmpty) ...[
                        const SizedBox(height: 12),
                        _sectionTitle(
                          theme,
                          'Maquettes (${page.mockupRelativePaths.length})',
                        ),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final rel in page.mockupRelativePaths)
                              _buildMockupPreview(bundle, page, rel, colors),
                          ],
                        ),
                      ],
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(top: 10),
                  child: SingleChildScrollView(
                    child: SelectableText(
                      page.specMarkdown.isEmpty
                          ? '_Aucune fiche Markdown._'
                          : page.specMarkdown,
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRepoLinkCard(
    BuildContext context, {
    required SpecBridgeBundle bundle,
    required SpecBridgePageRepositoryLink link,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    final repo = bundle.repositories[link.alias];
    final actualId = widget.sessionController.aliasToRepositoryId[link.alias];
    final bindingPrefix = '${actualId ?? link.alias}:${link.collectionKey}[?]';

    return Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  '${link.alias} [${link.role.label}] — ${repo?.title ?? link.contractName}',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              if (actualId != null)
                TextButton.icon(
                  onPressed: () {
                    JsonRepositoryManager.show(
                      context,
                      initialRepositoryId: actualId,
                    );
                  },
                  icon: const Icon(Icons.storage_outlined, size: 14),
                  label: const Text('Ouvrir repo'),
                ),
            ],
          ),
          if (repo != null && repo.fieldPaths.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final field in repo.fieldPaths.take(16))
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    label: Text(
                      field,
                      style: const TextStyle(fontSize: 11),
                    ),
                    tooltip: 'Copier $bindingPrefix.$field',
                    onPressed: () {
                      final expr = '$bindingPrefix.$field';
                      Clipboard.setData(ClipboardData(text: expr));
                      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                        SnackBar(
                          content: Text('Binding copié : $expr'),
                          duration: const Duration(seconds: 2),
                        ),
                      );
                    },
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildMockupPreview(
    SpecBridgeBundle bundle,
    SpecBridgePageSpec page,
    String relativePath,
    ColorScheme colors,
  ) {
    final file = bundle.resolveMockupFile(page, relativePath);
    if (file == null || !file.existsSync()) {
      return Chip(label: Text(relativePath));
    }
    return Container(
      width: 140,
      height: 96,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Image.file(file, fit: BoxFit.cover),
    );
  }

  Widget _sectionTitle(ThemeData theme, String title) => Padding(
    padding: const EdgeInsets.only(bottom: 6),
    child: Text(
      title,
      style: theme.textTheme.labelLarge?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

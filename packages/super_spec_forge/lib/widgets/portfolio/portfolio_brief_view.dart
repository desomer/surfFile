/// Stepper 3 étapes et espace de travail « Brief » du wizard Initiatives & Features
/// ([SpecPortfolioWizardStep], [PortfolioWizardStepper], [PortfolioBriefWorkspace]).
library;

import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/spec_forge_page_visibility.dart';
import '../../models/spec_forge_project.dart';
import '../../services/brief_document_structure_extractor.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';

/// Étapes du wizard de la page `Spec › Initiatives & Features`.
enum SpecPortfolioWizardStep {
  /// Étape 1 : Import des documents de brief et questions de cadrage via le Chat IA.
  brief,

  /// Étape 2 : Gestion des Initiatives & Features et lancement des Wizards.
  initiatives,

  /// Étape 3 : Objets métiers partagés entre features.
  sharing,
}

/// Barre de navigation horizontale des 3 étapes du wizard `Initiatives & Features`.
class PortfolioWizardStepper extends StatelessWidget {
  /// Crée le stepper pour [project] et l'étape active [currentStep].
  const PortfolioWizardStepper({
    required this.project,
    required this.currentStep,
    required this.onSelectStep,
    this.showBriefStep = true,
    this.showInitiativesStep = true,
    this.showSharingStep = true,
    this.sharedObjectCount,
    super.key,
  });

  /// Projet actif.
  final SpecForgeProject project;

  /// Étape actuellement sélectionnée.
  final SpecPortfolioWizardStep currentStep;

  /// Callback appelé lors du clic sur une étape.
  final ValueChanged<SpecPortfolioWizardStep> onSelectStep;

  /// Affiche l'étape 1 (Brief) selon le prisme / configuration de la page.
  final bool showBriefStep;

  /// Affiche l'étape 2 (Initiatives & Features) selon le prisme / configuration.
  final bool showInitiativesStep;

  /// Affiche l'étape 3 (Partages) selon la configuration.
  final bool showSharingStep;

  /// Nombre d'objets partagés, ou `null` tant qu'il n'est pas connu.
  final int? sharedObjectCount;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final briefCount = project.briefDocuments.length;
    final featureCount = project.totalFeatureCount;

    return Container(
      key: const ValueKey('portfolio-wizard-stepper'),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          if (showBriefStep)
            Expanded(
              child: _PortfolioStepTile(
                key: const ValueKey('portfolio-wizard-step-brief'),
                stepNumber: 1,
                icon: Icons.upload_file_rounded,
                title: 'Brief',
                subtitle: 'Documents de brief & questions via Chat',
                badgeLabel: briefCount == 0
                    ? null
                    : '$briefCount doc${briefCount > 1 ? 's' : ''}',
                isActive: currentStep == SpecPortfolioWizardStep.brief,
                isCompleted:
                    currentStep != SpecPortfolioWizardStep.brief &&
                    (briefCount > 0 || project.portfolioChatMessages.isNotEmpty),
                onTap: () => onSelectStep(SpecPortfolioWizardStep.brief),
              ),
            ),
          if (showBriefStep && showInitiativesStep)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
            ),
          if (showInitiativesStep)
            Expanded(
              child: _PortfolioStepTile(
                key: const ValueKey('portfolio-wizard-step-initiatives'),
                stepNumber: 2,
                icon: Icons.account_tree_rounded,
                title: 'Initiatives & Features',
                subtitle: 'Découpage produit & ouverture des Wizards',
                badgeLabel:
                    '$featureCount feature${featureCount > 1 ? 's' : ''}',
                isActive: currentStep == SpecPortfolioWizardStep.initiatives,
                isCompleted: !project.hasSingleDefaultFeature,
                onTap: () => onSelectStep(SpecPortfolioWizardStep.initiatives),
              ),
            ),
          if (showSharingStep && (showBriefStep || showInitiativesStep))
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Icon(
                Icons.chevron_right_rounded,
                size: 20,
                color: colors.onSurfaceVariant,
              ),
            ),
          if (showSharingStep)
            Expanded(
              child: _PortfolioStepTile(
                key: const ValueKey('portfolio-wizard-step-sharing'),
                stepNumber: 3,
                icon: Icons.hub_outlined,
                title: 'Partages',
                subtitle: 'Objets métiers communs à plusieurs features',
                badgeLabel: switch (sharedObjectCount) {
                  null || 0 => null,
                  1 => '1 objet',
                  final count => '$count objets',
                },
                isActive: currentStep == SpecPortfolioWizardStep.sharing,
                isCompleted: false,
                onTap: () => onSelectStep(SpecPortfolioWizardStep.sharing),
              ),
            ),
        ],
      ),
    );
  }
}

class _PortfolioStepTile extends StatelessWidget {
  const _PortfolioStepTile({
    required this.stepNumber,
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.isActive,
    required this.isCompleted,
    required this.onTap,
    this.badgeLabel,
    super.key,
  });

  final int stepNumber;
  final IconData icon;
  final String title;
  final String subtitle;
  final String? badgeLabel;
  final bool isActive;
  final bool isCompleted;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bg = isActive
        ? colors.primaryContainer.withValues(alpha: 0.75)
        : colors.surface;
    final borderColor = isActive ? colors.primary : colors.outlineVariant;
    final accent = isActive ? colors.primary : colors.onSurfaceVariant;

    return Material(
      color: bg,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: borderColor,
              width: isActive ? 1.5 : 1,
            ),
          ),
          child: Row(
            children: [
              CircleAvatar(
                radius: 13,
                backgroundColor: isActive
                    ? colors.primary
                    : (isCompleted
                          ? colors.tertiaryContainer
                          : colors.surfaceContainerHighest),
                child: isCompleted && !isActive
                    ? Icon(
                        Icons.check_rounded,
                        size: 15,
                        color: colors.onTertiaryContainer,
                      )
                    : Text(
                        '$stepNumber',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: isActive
                              ? colors.onPrimary
                              : colors.onSurfaceVariant,
                        ),
                      ),
              ),
              const SizedBox(width: 10),
              Icon(icon, size: 18, color: accent),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isActive
                            ? colors.onPrimaryContainer
                            : colors.onSurface,
                      ),
                    ),
                    Text(
                      subtitle,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (badgeLabel != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: isActive
                        ? colors.primary.withValues(alpha: 0.14)
                        : colors.surfaceContainerHigh,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    badgeLabel!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      color: isActive ? colors.primary : colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Espace de travail de l'étape 1 (**Brief**) : édition du brief initial,
/// import/gestion des documents de brief et actions rapides vers le Chat IA.
class PortfolioBriefWorkspace extends StatefulWidget {
  /// Crée la vue Brief connectée au [controller].
  const PortfolioBriefWorkspace({
    required this.controller,
    required this.onGoToInitiatives,
    required this.onEnsureChatVisible,
    this.pickAttachments,
    this.pasteAttachments,
    this.pickDirectory,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Passe à l'étape 2 (**Initiatives & Features**).
  final VoidCallback onGoToInitiatives;

  /// Ouvre le panneau de chat IA à gauche s'il était replié.
  final VoidCallback onEnsureChatVisible;

  /// Sélecteur optionnel de fichiers (remplace [VibeChatAttachment.pickFiles] en test).
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Lecteur optionnel du presse-papiers (remplace [VibeChatAttachment.fromClipboard] en test).
  final Future<List<VibeChatAttachment>> Function()? pasteAttachments;

  /// Sélecteur optionnel de dossier (remplace [ApplicationSelectorDialog.pickDirectoryNative] en test).
  final DirectoryPickerCallback? pickDirectory;

  @override
  State<PortfolioBriefWorkspace> createState() =>
      _PortfolioBriefWorkspaceState();
}

class _PortfolioBriefWorkspaceState extends State<PortfolioBriefWorkspace> {
  late final TextEditingController _briefController;
  String? _lastProjectId;
  String _lastSyncedBrief = '';
  String? _lastPickedDirectory;
  String? _importError;
  String? _importNotice;
  bool _importing = false;

  @override
  void initState() {
    super.initState();
    final project = widget.controller.project;
    _lastProjectId = project?.id;
    _lastSyncedBrief = project?.initialIdea ?? '';
    _briefController = TextEditingController(text: _lastSyncedBrief);
  }

  @override
  void didUpdateWidget(covariant PortfolioBriefWorkspace oldWidget) {
    super.didUpdateWidget(oldWidget);
    final project = widget.controller.project;
    if (project != null &&
        (project.id != _lastProjectId ||
            project.initialIdea != _lastSyncedBrief)) {
      _lastProjectId = project.id;
      _lastSyncedBrief = project.initialIdea;
      if (_briefController.text != project.initialIdea) {
        _briefController.text = project.initialIdea;
      }
    }
  }

  @override
  void dispose() {
    _briefController.dispose();
    super.dispose();
  }

  Future<void> _saveBriefText() async {
    final text = _briefController.text.trim();
    _lastSyncedBrief = text;
    await widget.controller.updateProjectBriefText(text);
  }

  Future<void> _importFrom(
    Future<List<VibeChatAttachment>> Function() loader, {
    required String failurePrefix,
    String? emptyMessage,
  }) async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _importError = null;
      _importNotice = null;
    });
    try {
      final picked = await loader();
      if (!mounted) return;
      if (picked.isEmpty) {
        if (emptyMessage != null) {
          setState(() => _importError = emptyMessage);
        }
        return;
      }
      await widget.controller.addBriefDocuments(picked);
    } catch (error) {
      if (mounted) {
        setState(() => _importError = '$failurePrefix : $error');
      }
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  Future<void> _importFolder() async {
    if (_importing) return;
    setState(() {
      _importing = true;
      _importError = null;
      _importNotice = null;
    });
    try {
      final chosenPath = widget.pickDirectory != null
          ? await widget.pickDirectory!(_lastPickedDirectory)
          : await ApplicationSelectorDialog.pickDirectoryNative(
              _lastPickedDirectory,
              description: 'Sélectionner un dossier de documents de brief',
            );
      if (!mounted) return;
      final trimmedPath = chosenPath?.trim() ?? '';
      if (trimmedPath.isEmpty) return;

      _lastPickedDirectory = trimmedPath;
      final result = await VibeChatAttachment.fromDirectory(
        Directory(trimmedPath),
      );
      if (!mounted) return;

      if (result.attachments.isEmpty) {
        final skipped = result.skippedPaths.length;
        setState(() {
          _importError = skipped > 0
              ? 'Aucun fichier compatible trouvé dans ce dossier ($skipped fichier${skipped > 1 ? 's' : ''} ignoré${skipped > 1 ? 's' : ''}).'
              : 'Le dossier sélectionné ne contient aucun fichier à importer.';
        });
        return;
      }

      final beforeCount = widget.controller.project?.briefDocuments.length ?? 0;
      await widget.controller.addBriefDocuments(result.attachments);
      if (!mounted) return;
      final afterCount = widget.controller.project?.briefDocuments.length ?? 0;
      final addedCount = afterCount - beforeCount;
      final duplicateCount = result.attachments.length - addedCount;
      final folderLabel = _folderLabel(trimmedPath);

      final parts = <String>[
        if (addedCount > 0)
          '$addedCount fichier${addedCount > 1 ? 's' : ''} importé${addedCount > 1 ? 's' : ''} depuis « $folderLabel »'
        else
          'Tous les fichiers compatibles de « $folderLabel » sont déjà présents dans le brief',
        if (addedCount > 0 && duplicateCount > 0)
          '$duplicateCount déjà présent${duplicateCount > 1 ? 's' : ''}',
        if (result.skippedPaths.isNotEmpty)
          '${result.skippedPaths.length} ignoré${result.skippedPaths.length > 1 ? 's' : ''} (format non pris en charge ou > 20 Mo)',
        if (result.truncated)
          'limite de ${VibeChatAttachment.defaultMaxDirectoryFiles} fichiers / 50 Mo atteinte',
      ];
      setState(() => _importNotice = '${parts.join(' · ')}.');
    } catch (error) {
      if (mounted) {
        setState(
          () => _importError = 'Impossible d’importer le dossier : $error',
        );
      }
    } finally {
      if (mounted) {
        setState(() => _importing = false);
      }
    }
  }

  static String _folderLabel(String path) {
    final segments = path
        .replaceAll('\\', '/')
        .split('/')
        .where((s) => s.isNotEmpty)
        .toList();
    return segments.isEmpty ? path : segments.last;
  }

  Future<void> _summarizeBriefWithAi({bool forceRegenerate = false}) async {
    if (_importing || widget.controller.isSending) return;
    setState(() {
      _importError = null;
      _importNotice = null;
    });
    final outcome = await widget.controller.summarizeBriefDocumentsWithAi(
      forceRegenerate: forceRegenerate,
    );
    if (!mounted) return;
    if (outcome.error != null) {
      setState(
        () => _importError = 'Impossible de résumer le brief : ${outcome.error}',
      );
      return;
    }
    if (outcome.summarizedCount == 0 && !outcome.updatedOverview) {
      setState(
        () => _importNotice =
            'L’index sémantique IA du brief est déjà à jour pour tous les documents.',
      );
    } else {
      final parts = <String>[
        if (outcome.summarizedCount > 0)
          '${outcome.summarizedCount} document${outcome.summarizedCount > 1 ? 's' : ''} résumé${outcome.summarizedCount > 1 ? 's' : ''} par l’IA',
        if (outcome.updatedOverview) 'synthèse globale mise à jour',
      ];
      setState(() => _importNotice = '${parts.join(' · ')}.');
    }
  }

  Future<void> _askQuestionsFromBrief() async {
    final prism = SpecForgePrismScope.of(context);
    await _saveBriefText();
    widget.onEnsureChatVisible();
    await widget.controller.sendPortfolioMessage(
      'Analyse le brief du projet et les documents importés, puis pose-moi les questions clés de cadrage avant de découper en Initiatives et Features.',
      requestsMoreQuestions: true,
      prism: prism,
    );
  }

  Future<void> _generateInitiativesFromBrief() async {
    final prism = SpecForgePrismScope.of(context);
    await _saveBriefText();
    widget.onEnsureChatVisible();
    await widget.controller.sendPortfolioMessage(
      'Analyse le brief du projet et tous les documents de brief importés, puis propose un découpage structuré en Initiatives (INIT-xx) et Features fonctionnelles verticales (FEAT-xx) avec priorités MoSCoW et lot MVP.',
      prism: prism,
    );
  }

  static String _formatSize(int bytes) {
    if (bytes < 1024) return '$bytes o';
    if (bytes < 1024 * 1024) {
      return '${(bytes / 1024).toStringAsFixed(1)} Ko';
    }
    return '${(bytes / (1024 * 1024)).toStringAsFixed(1)} Mo';
  }

  static IconData _iconForDocument(VibeChatAttachment doc) {
    if (doc.isImage) return Icons.image_outlined;
    final lower = doc.name.toLowerCase();
    if (lower.endsWith('.pdf') || doc.mimeType == 'application/pdf') {
      return Icons.picture_as_pdf_outlined;
    }
    if (lower.endsWith('.md') || lower.endsWith('.txt')) {
      return Icons.description_outlined;
    }
    if (lower.endsWith('.json') ||
        lower.endsWith('.yaml') ||
        lower.endsWith('.yml')) {
      return Icons.data_object_rounded;
    }
    return Icons.insert_drive_file_outlined;
  }

  @override
  Widget build(BuildContext context) {
    final project = widget.controller.project;
    if (project == null) return const SizedBox.shrink();

    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sending = widget.controller.isSending;
    final summarizingBrief = widget.controller.isSummarizingBrief;
    final docs = project.briefDocuments;
    final structures = [
      for (final doc in docs) BriefDocumentStructureExtractor.extract(doc),
    ];
    final summarizedDocsCount = structures
        .where(
          (s) =>
              project.briefIndex.summaryForFingerprint(s.contentFingerprint) !=
              null,
        )
        .length;
    final collectionFp = BriefDocumentStructureExtractor.collectionFingerprint(
      docs,
    );
    final briefAiUpToDate =
        docs.isNotEmpty &&
        summarizedDocsCount == docs.length &&
        project.briefIndex.globalOverview.trim().isNotEmpty &&
        project.briefIndex.globalOverviewFingerprint == collectionFp;
    final briefDirty = _briefController.text.trim() != project.initialIdea;
    final showQuickAiActions =
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.initiatives,
          notionId: InitiativesPageNotions.aiChatPane,
        ) &&
        SpecForgePageVisibilityScope.isNotionVisible(
          context,
          descriptor: SpecForgePageVisibilityCatalog.initiatives,
          notionId: InitiativesPageNotions.briefQuickAiActions,
        );

    return SingleChildScrollView(
      key: const ValueKey('portfolio-brief-workspace'),
      padding: const EdgeInsets.all(20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Étape 1 · Brief & cadrage initial',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Importez vos documents de brief (cahier des charges, notes, PDF, captures…) et échangez avec le Chat IA à gauche pour lever les ambiguïtés avant le découpage.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 12),
              FilledButton.icon(
                key: const ValueKey('portfolio-brief-next-step-btn'),
                onPressed: () async {
                  await _saveBriefText();
                  widget.onGoToInitiatives();
                },
                icon: const Icon(Icons.arrow_forward_rounded, size: 18),
                label: const Text('Étape 2 : Initiatives & Features'),
              ),
            ],
          ),
          const SizedBox(height: 16),
          // 1. Documents de brief importés
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.folder_open_rounded,
                            size: 20,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Documents de brief (${docs.length})',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: [
                          if (docs.isNotEmpty)
                            OutlinedButton.icon(
                              key: const ValueKey(
                                'portfolio-brief-summarize-ai-btn',
                              ),
                              onPressed: (_importing || sending)
                                  ? null
                                  : () => _summarizeBriefWithAi(
                                      forceRegenerate: briefAiUpToDate,
                                    ),
                              icon: Icon(
                                briefAiUpToDate
                                    ? Icons.verified_outlined
                                    : Icons.auto_awesome_outlined,
                                size: 18,
                              ),
                              label: Text(
                                briefAiUpToDate
                                    ? 'Index IA à jour (${docs.length}/${docs.length})'
                                    : summarizedDocsCount > 0
                                    ? 'Résumer par IA ($summarizedDocsCount/${docs.length})'
                                    : 'Résumer par IA',
                              ),
                            ),
                          FilledButton.tonalIcon(
                            key: const ValueKey(
                              'portfolio-brief-import-folder-btn',
                            ),
                            onPressed: _importing ? null : _importFolder,
                            icon: const Icon(
                              Icons.drive_folder_upload_rounded,
                              size: 18,
                            ),
                            label: const Text('Importer un dossier'),
                          ),
                          FilledButton.tonalIcon(
                            key: const ValueKey('portfolio-brief-import-btn'),
                            onPressed: _importing
                                ? null
                                : () => _importFrom(
                                    widget.pickAttachments ??
                                        VibeChatAttachment.pickFiles,
                                    failurePrefix:
                                        'Impossible d’importer le document',
                                  ),
                            icon: const Icon(
                              Icons.upload_file_rounded,
                              size: 18,
                            ),
                            label: const Text('Importer des documents'),
                          ),
                          OutlinedButton.icon(
                            key: const ValueKey('portfolio-brief-paste-btn'),
                            onPressed: _importing
                                ? null
                                : () => _importFrom(
                                    widget.pasteAttachments ??
                                        VibeChatAttachment.fromClipboard,
                                    failurePrefix:
                                        'Impossible de coller depuis le presse-papiers',
                                    emptyMessage:
                                        'Aucun fichier, image ou texte détecté dans le presse-papiers.',
                                  ),
                            icon: const Icon(
                              Icons.content_paste_go_rounded,
                              size: 18,
                            ),
                            label: const Text('Coller'),
                          ),
                        ],
                      ),
                    ],
                  ),
                  if (summarizingBrief) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('portfolio-brief-summarizing-banner'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(alpha: 0.6),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              widget.controller.briefSummaryStatus.isNotEmpty
                                  ? widget.controller.briefSummaryStatus
                                  : 'Résumé IA du brief en cours…',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onPrimaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          TextButton.icon(
                            onPressed: widget.controller.stopAiGeneration,
                            icon: const Icon(
                              Icons.stop_circle_outlined,
                              size: 16,
                            ),
                            label: const Text('Arrêter'),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_importNotice != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      key: const ValueKey('portfolio-brief-import-notice'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.info_outline_rounded,
                            size: 16,
                            color: colors.onSecondaryContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _importNotice!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSecondaryContainer,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            onPressed: () =>
                                setState(() => _importNotice = null),
                            icon: Icon(
                              Icons.close_rounded,
                              color: colors.onSecondaryContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  if (_importError != null) ...[
                    const SizedBox(height: 10),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.errorContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            Icons.error_outline_rounded,
                            size: 16,
                            color: colors.onErrorContainer,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _importError!,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onErrorContainer,
                              ),
                            ),
                          ),
                          IconButton(
                            visualDensity: VisualDensity.compact,
                            iconSize: 16,
                            onPressed: () =>
                                setState(() => _importError = null),
                            icon: Icon(
                              Icons.close_rounded,
                              color: colors.onErrorContainer,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (docs.isEmpty)
                    Container(
                      key: const ValueKey('portfolio-brief-docs-empty'),
                      padding: const EdgeInsets.all(20),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        children: [
                          Icon(
                            Icons.cloud_upload_outlined,
                            size: 32,
                            color: colors.onSurfaceVariant,
                          ),
                          const SizedBox(height: 8),
                          Text(
                            'Aucun document de brief importé pour l’instant',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Ajoutez vos cahiers des charges, comptes-rendus d’atelier, fichiers Markdown, TXT, JSON, PDF ou captures d’écran. Ils seront automatiquement transmis au Chat IA.',
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        if (project.briefIndex.globalOverview.trim().isNotEmpty)
                          Container(
                            key: const ValueKey(
                              'portfolio-brief-global-overview',
                            ),
                            margin: const EdgeInsets.only(bottom: 10),
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: colors.primaryContainer.withValues(
                                alpha: 0.35,
                              ),
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: colors.primary.withValues(alpha: 0.3),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      Icons.auto_awesome_rounded,
                                      size: 16,
                                      color: colors.primary,
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      'Synthèse IA du dossier de brief',
                                      style: theme.textTheme.labelMedium
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                            color: colors.primary,
                                          ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 6),
                                Text(
                                  project.briefIndex.globalOverview.trim(),
                                  style: theme.textTheme.bodySmall,
                                ),
                              ],
                            ),
                          ),
                        for (var i = 0; i < docs.length; i++) ...[
                          Builder(
                            builder: (context) {
                              final doc = docs[i];
                              final structure = structures[i];
                              final aiSummary = project.briefIndex
                                  .summaryForFingerprint(
                                    structure.contentFingerprint,
                                  );
                              final metaParts = <String>[
                                doc.mimeType,
                                _formatSize(
                                  doc.textContent?.length ?? doc.bytes.length,
                                ),
                                if (structure.lineCount > 0)
                                  '${structure.lineCount} lignes',
                                if (structure.sections.isNotEmpty)
                                  '${structure.sections.length} section${structure.sections.length > 1 ? 's' : ''}',
                                if (structure.detectedCodes.isNotEmpty)
                                  structure.detectedCodes.take(4).join(', '),
                              ];
                              return Container(
                                key: ValueKey('portfolio-brief-doc-$i'),
                                margin: EdgeInsets.only(
                                  bottom: i < docs.length - 1 ? 8 : 0,
                                ),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                decoration: BoxDecoration(
                                  color: colors.surface,
                                  borderRadius: BorderRadius.circular(10),
                                  border: Border.all(
                                    color: colors.outlineVariant,
                                  ),
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Padding(
                                      padding: const EdgeInsets.only(top: 2),
                                      child: Icon(
                                        _iconForDocument(doc),
                                        size: 20,
                                        color: colors.primary,
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            doc.name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.bodyMedium
                                                ?.copyWith(
                                                  fontWeight: FontWeight.w600,
                                                ),
                                          ),
                                          Text(
                                            metaParts.join(' · '),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: theme.textTheme.labelSmall
                                                ?.copyWith(
                                                  color:
                                                      colors.onSurfaceVariant,
                                                ),
                                          ),
                                          if (aiSummary != null) ...[
                                            const SizedBox(height: 4),
                                            Text(
                                              aiSummary.summary,
                                              style: theme.textTheme.bodySmall
                                                  ?.copyWith(
                                                    color: colors.onSurface,
                                                  ),
                                            ),
                                          ],
                                        ],
                                      ),
                                    ),
                                    Tooltip(
                                      message: 'Retirer ce document du brief',
                                      child: IconButton(
                                        key: ValueKey(
                                          'portfolio-brief-doc-remove-$i',
                                        ),
                                        visualDensity: VisualDensity.compact,
                                        iconSize: 18,
                                        onPressed: () => widget.controller
                                            .removeBriefDocumentAt(i),
                                        icon: const Icon(
                                          Icons.delete_outline_rounded,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ],
                      ],
                    ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          // 2. Texte du brief / contexte projet
          Card(
            margin: EdgeInsets.zero,
            elevation: 0,
            color: colors.surfaceContainerLow,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(16),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.notes_rounded,
                        size: 20,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Contexte & notes de brief',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                      if (briefDirty)
                        FilledButton.tonalIcon(
                          key: const ValueKey('portfolio-brief-save-text-btn'),
                          onPressed: _saveBriefText,
                          icon: const Icon(Icons.save_outlined, size: 16),
                          label: const Text('Enregistrer'),
                        ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  TextField(
                    key: const ValueKey('portfolio-brief-text-field'),
                    controller: _briefController,
                    minLines: 4,
                    maxLines: 8,
                    onChanged: (_) => setState(() {}),
                    onEditingComplete: _saveBriefText,
                    decoration: const InputDecoration(
                      hintText:
                          'Décrivez les objectifs métier, utilisateurs cibles, contraintes clés ou collez un extrait de brief…',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (showQuickAiActions) ...[
            const SizedBox(height: 16),
            // 3. Actions rapides vers le Chat IA
            Card(
              margin: EdgeInsets.zero,
              elevation: 0,
              color: colors.primaryContainer.withValues(alpha: 0.35),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(
                  color: colors.primary.withValues(alpha: 0.35),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.quiz_outlined,
                          size: 20,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'Questions de cadrage & découpage IA',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      'Utilisez le Chat IA à gauche pour affiner le brief par questions-réponses, puis générez vos Initiatives & Features.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 10,
                      runSpacing: 8,
                      children: [
                        FilledButton.tonalIcon(
                          key: const ValueKey(
                            'portfolio-brief-ask-questions-btn',
                          ),
                          onPressed: sending ? null : _askQuestionsFromBrief,
                          icon: const Icon(
                            Icons.help_outline_rounded,
                            size: 18,
                          ),
                          label: const Text(
                            'Analyser le brief & poser des questions',
                          ),
                        ),
                        FilledButton.icon(
                          key: const ValueKey('portfolio-brief-generate-btn'),
                          onPressed: sending
                              ? null
                              : _generateInitiativesFromBrief,
                          icon: const Icon(
                            Icons.auto_awesome_rounded,
                            size: 18,
                          ),
                          label: const Text('Générer Initiatives & Features'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Boîte de dialogue d'export des Agent Skills à la norme **Claude** pour un
/// profil de stack technique ([showBuildTechStackSkillExportDialog],
/// [BuildTechStackSkillExportDialog]).
library;

import 'dart:async';
import 'dart:io';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show ApplicationSelectorDialog, DirectoryPickerCallback;

import '../../models/build_tech_stack_profile.dart';
import '../../services/exporters/build_tech_stack_claude_skill_exporter.dart';
import '../workspace/markdown_viewer_dialog.dart';

/// Ouvre la boîte de dialogue d'export des skills Claude pour [profile].
///
/// Retourne le [BuildTechStackClaudeSkillExportResult] en cas d'export réussi,
/// ou `null` si l'utilisateur annule.
Future<BuildTechStackClaudeSkillExportResult?>
showBuildTechStackSkillExportDialog(
  BuildContext context, {
  required BuildTechStackProfile profile,
  String? initialDirectory,
  DirectoryPickerCallback? pickDirectory,
}) => showDialog<BuildTechStackClaudeSkillExportResult>(
  context: context,
  builder: (_) => BuildTechStackSkillExportDialog(
    profile: profile,
    initialDirectory: initialDirectory,
    pickDirectory: pickDirectory,
  ),
);

/// Dialogue permettant de choisir un dossier d'export, configurer les options
/// (`.claude/skills/`, code domaine optionnel), prévisualiser l'arborescence
/// des skills Claude générés et les écrire sur disque.
class BuildTechStackSkillExportDialog extends StatefulWidget {
  /// Crée la boîte de dialogue d'export des skills Claude.
  const BuildTechStackSkillExportDialog({
    required this.profile,
    this.initialDirectory,
    this.pickDirectory,
    super.key,
  });

  /// Profil de stack technique à exporter en skills Claude.
  final BuildTechStackProfile profile;

  /// Dossier pré-rempli optionnel (ex. dernier dossier utilisé).
  final String? initialDirectory;

  /// Sélecteur de dossier injectable (natif Windows par défaut).
  final DirectoryPickerCallback? pickDirectory;

  @override
  State<BuildTechStackSkillExportDialog> createState() =>
      _BuildTechStackSkillExportDialogState();
}

class _BuildTechStackSkillExportDialogState
    extends State<BuildTechStackSkillExportDialog> {
  late final TextEditingController _pathController;
  late final TextEditingController _domainController;
  late bool _useClaudeSkillsSubfolder;
  bool _exporting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final initialDir = widget.initialDirectory?.trim() ?? '';
    _pathController = TextEditingController(text: initialDir);
    _domainController = TextEditingController();
    _useClaudeSkillsSubfolder =
        !BuildTechStackClaudeSkillExporter.looksLikeSkillsDirectory(initialDir);
  }

  @override
  void dispose() {
    _pathController.dispose();
    _domainController.dispose();
    super.dispose();
  }

  Future<void> _browse() async {
    if (_exporting) return;
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final current = _pathController.text.trim();
    final picked = await picker(current.isEmpty ? null : current);
    if (!mounted || picked == null || picked.trim().isEmpty) return;
    final trimmed = picked.trim();
    setState(() {
      _pathController.text = trimmed;
      _useClaudeSkillsSubfolder =
          !BuildTechStackClaudeSkillExporter.looksLikeSkillsDirectory(trimmed);
      _error = null;
    });
  }

  Future<void> _export() async {
    if (_exporting) return;
    final rawPath = _pathController.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _error = 'Veuillez choisir ou saisir un dossier d’export.';
      });
      return;
    }

    setState(() {
      _exporting = true;
      _error = null;
    });
    try {
      final result = await BuildTechStackClaudeSkillExporter.exportToDirectory(
        profile: widget.profile,
        baseDirectory: Directory(rawPath),
        useClaudeSkillsSubfolder: _useClaudeSkillsSubfolder,
        domainCode: _domainController.text.trim(),
      );
      if (!mounted) return;
      Navigator.of(context).pop(result);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _exporting = false;
        _error = 'Échec de l’export : $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final rawPath = _pathController.text.trim();
    final effectiveTargetPath = rawPath.isEmpty
        ? null
        : BuildTechStackClaudeSkillExporter.resolveTargetDirectory(
            rawPath,
            useClaudeSkillsSubfolder: _useClaudeSkillsSubfolder,
          ).path;
    final plan = BuildTechStackClaudeSkillExporter.plan(
      widget.profile,
      domainCode: _domainController.text.trim(),
    );
    final totalFiles = plan.allFiles.length;
    final listHeight = (plan.skills.length * 64.0).clamp(110.0, 270.0);

    return AlertDialog(
      key: const ValueKey('tech-stack-skill-export-dialog'),
      title: Row(
        children: [
          Icon(Icons.auto_awesome_outlined, color: colors.primary),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Exporter les skills Claude'),
                Text(
                  '${widget.profile.name} · ${widget.profile.code}',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Génère un dossier de skill Claude (SKILL.md + references/ si détaillé) '
                'pour la vue d’ensemble et pour chaque couche configurée de la stack.',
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
                      key: const ValueKey('tech-stack-skill-export-dir-field'),
                      controller: _pathController,
                      enabled: !_exporting,
                      onChanged: (_) => setState(() => _error = null),
                      onSubmitted: (_) => unawaited(_export()),
                      decoration: InputDecoration(
                        labelText: 'Dossier d’export *',
                        hintText:
                            'Racine du dépôt projet ou dossier skills…',
                        border: const OutlineInputBorder(),
                        isDense: true,
                        errorText: _error,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Padding(
                    padding: const EdgeInsets.only(top: 2),
                    child: OutlinedButton.icon(
                      key: const ValueKey(
                        'tech-stack-skill-export-browse-btn',
                      ),
                      onPressed: _exporting ? null : () => unawaited(_browse()),
                      icon: const Icon(Icons.folder_open_rounded, size: 16),
                      label: const Text('Parcourir…'),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const ValueKey(
                  'tech-stack-skill-export-claude-subfolder-checkbox',
                ),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _useClaudeSkillsSubfolder,
                onChanged: _exporting
                    ? null
                    : (value) {
                        if (value == null) return;
                        setState(() => _useClaudeSkillsSubfolder = value);
                      },
                title: const Text('Créer dans le sous-dossier .claude/skills/'),
                subtitle: Text(
                  effectiveTargetPath != null
                      ? 'Destination : $effectiveTargetPath'
                      : 'Recommandé si vous sélectionnez la racine d’un projet '
                            '(ignoré automatiquement si le dossier finit déjà par skills).',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: effectiveTargetPath != null ? 'monospace' : null,
                    fontSize: effectiveTargetPath != null ? 11.5 : null,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('tech-stack-skill-export-domain-field'),
                controller: _domainController,
                enabled: !_exporting,
                onChanged: (_) => setState(() {}),
                decoration: const InputDecoration(
                  labelText: 'Code domaine / module (optionnel)',
                  hintText:
                      'Vide = conserver {{domain}} générique (ex. billing, orders)',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 16),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      'Aperçu — ${plan.skills.length} skill(s) · $totalFiles fichier(s)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: colors.secondaryContainer,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      'Norme Claude (SKILL.md)',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSecondaryContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Container(
                height: listHeight,
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: ListView.separated(
                  key: const ValueKey('tech-stack-skill-export-preview-list'),
                  padding: const EdgeInsets.all(8),
                  itemCount: plan.skills.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final skill = plan.skills[index];
                    final filesSummary = skill.files
                        .map((f) => f.skillRelativePath)
                        .join(' · ');
                    return Container(
                      key: ValueKey('tech-stack-skill-row-${skill.name}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: colors.surface,
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: colors.outlineVariant.withValues(alpha: 0.7),
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            skill.isOverview
                                ? Icons.layers_rounded
                                : Icons.extension_outlined,
                            size: 18,
                            color: skill.isOverview
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.primaryContainer,
                                        borderRadius: BorderRadius.circular(5),
                                      ),
                                      child: Text(
                                        skill.name,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w700,
                                              color: colors.onPrimaryContainer,
                                            ),
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        skill.title,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  filesSummary,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFamily: 'monospace',
                                    fontSize: 11,
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Tooltip(
                            message: 'Prévisualiser ${skill.name}/SKILL.md',
                            child: IconButton(
                              key: ValueKey(
                                'tech-stack-skill-preview-${skill.name}',
                              ),
                              visualDensity: VisualDensity.compact,
                              onPressed: () => unawaited(
                                showSpecMarkdownViewerDialog(
                                  context,
                                  markdown: skill.skillMarkdownFile.content,
                                  title: '${skill.name}/SKILL.md',
                                  filenameStem: '${skill.name}_SKILL',
                                ),
                              ),
                              icon: const Icon(
                                Icons.visibility_outlined,
                                size: 18,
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
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('tech-stack-skill-export-cancel-btn'),
          onPressed: _exporting ? null : () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          key: const ValueKey('tech-stack-skill-export-confirm-btn'),
          onPressed: _exporting ? null : () => unawaited(_export()),
          icon: _exporting
              ? const SizedBox(
                  width: 15,
                  height: 15,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : const Icon(Icons.drive_file_move_outlined, size: 17),
          label: Text(
            _exporting ? 'Export en cours…' : 'Exporter (${plan.skills.length})',
          ),
        ),
      ],
    );
  }
}

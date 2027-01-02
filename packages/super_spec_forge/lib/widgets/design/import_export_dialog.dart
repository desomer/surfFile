/// Fenêtre commune d'import et d'export d'un référentiel d'entreprise
/// ([ImportExportDialog]) : glossaire, dictionnaire technique, grille TJM.
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../spec_forge_glass.dart';
import '../wizard_dialog_widgets.dart';

/// Format d'export proposé par une [ImportExportDialog].
@immutable
class CatalogExportFormat {
  /// Crée le format.
  const CatalogExportFormat({
    required this.label,
    required this.hint,
    required this.icon,
    required this.extension,
    required this.content,
  });

  /// Nom affiché.
  final String label;

  /// Ce à quoi sert ce format.
  final String hint;

  /// Pictogramme.
  final IconData icon;

  /// Extension du fichier, sans point.
  final String extension;

  /// Produit le contenu exporté.
  final String Function() content;
}

/// Contenu lu avant un import : ce qu'il apporte et comment l'appliquer.
@immutable
class ImportReview {
  /// Crée le relevé.
  const ImportReview({required this.metrics, required this.apply});

  /// Chiffres clés affichés sous le contenu.
  final List<({int value, String label})> metrics;

  /// Enregistre l'import.
  final Future<void> Function() apply;
}

/// Fenêtre « Exporter / Importer » d'un référentiel.
class ImportExportDialog extends StatefulWidget {
  /// Crée la fenêtre.
  const ImportExportDialog({
    required this.subject,
    required this.icon,
    required this.formats,
    required this.exportBasePath,
    required this.importLabel,
    required this.importHint,
    required this.importEffect,
    required this.readImport,
    this.replaceAllLabel,
    this.canImport = true,
    this.pickAttachments,
    this.exportPathKey,
    this.exportCopyKey,
    this.exportSaveKey,
    this.importPickKey,
    this.importTextKey,
    this.importApplyKey,
    super.key,
  });

  /// Ce que l'on échange, avec son article (« le glossaire d'entreprise »).
  final String subject;

  /// Pictogramme du bandeau.
  final IconData icon;

  /// Formats d'export, le premier étant choisi d'office.
  final List<CatalogExportFormat> formats;

  /// Chemin proposé, sans extension.
  final String exportBasePath;

  /// Libellé du choix « Importer ».
  final String importLabel;

  /// Invite de la zone de collage.
  final String importHint;

  /// Ce que fera l'import, selon que tout est remplacé ou non.
  final String Function(bool replaceAll) importEffect;

  /// Lit le texte collé ; lève une exception s'il est illisible.
  final ImportReview Function(String raw, bool replaceAll) readImport;

  /// Libellé de la case « tout remplacer » ; `null` pour ne pas la proposer.
  final String? replaceAllLabel;

  /// Faux si le profil ne peut que consulter.
  final bool canImport;

  /// Sélecteur de fichiers injectable.
  final Future<List<VibeChatAttachment>> Function()? pickAttachments;

  /// Clé du chemin d'export.
  final Key? exportPathKey;

  /// Clé du bouton « Copier ».
  final Key? exportCopyKey;

  /// Clé du bouton « Enregistrer ».
  final Key? exportSaveKey;

  /// Clé du bouton de choix de fichier.
  final Key? importPickKey;

  /// Clé de la zone de collage.
  final Key? importTextKey;

  /// Clé du bouton d'import.
  final Key? importApplyKey;

  @override
  State<ImportExportDialog> createState() => _ImportExportDialogState();
}

class _ImportExportDialogState extends State<ImportExportDialog> {
  late CatalogExportFormat _format = widget.formats.first;
  late final _pathCtrl = TextEditingController(text: _defaultPath);
  final _importCtrl = TextEditingController();
  bool _importing = false;
  bool _replaceAll = false;
  bool _busy = false;
  ImportReview? _review;
  String? _status;
  String? _error;

  String get _defaultPath => '${widget.exportBasePath}.${_format.extension}';

  @override
  void dispose() {
    _pathCtrl.dispose();
    _importCtrl.dispose();
    super.dispose();
  }

  static String _messageOf(Object error) => switch (error) {
    FormatException(:final message) => message,
    FileSystemException(:final message) => message,
    _ => '$error',
  };

  void _selectMode(bool importing) => setState(() {
    _importing = importing;
    _status = null;
    _error = null;
    if (importing) _readImport();
  });

  void _selectFormat(CatalogExportFormat format) => setState(() {
    _format = format;
    _pathCtrl.text = _defaultPath;
    _status = null;
    _error = null;
  });

  /// Met à jour le relevé depuis le texte collé ; appelé dans un `setState`.
  void _readImport() {
    _review = null;
    _error = null;
    final raw = _importCtrl.text.trim();
    if (raw.isEmpty) return;
    try {
      _review = widget.readImport(raw, _replaceAll);
    } on Object catch (error) {
      _error = 'Contenu illisible : ${_messageOf(error)}';
    }
  }

  Future<void> _copy(String content) async {
    await Clipboard.setData(ClipboardData(text: content));
    if (!mounted) return;
    setState(() {
      _error = null;
      _status = 'Contenu copié.';
    });
  }

  Future<void> _save(String content) async {
    try {
      final file = File(_pathCtrl.text.trim());
      await file.parent.create(recursive: true);
      await file.writeAsString(content);
      if (!mounted) return;
      setState(() {
        _error = null;
        _status = 'Fichier enregistré : ${file.path}';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(
        () => _error = 'Enregistrement impossible : ${_messageOf(error)}',
      );
    }
  }

  Future<void> _pickFile() async {
    try {
      final picked =
          await (widget.pickAttachments ?? VibeChatAttachment.pickFiles)();
      if (!mounted || picked.isEmpty) return;
      final text = picked.first.textContent;
      setState(() {
        if (text == null || text.trim().isEmpty) {
          _error = 'Ce fichier ne contient pas de texte lisible.';
          return;
        }
        _importCtrl.text = text;
        _readImport();
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() => _error = 'Lecture impossible : ${_messageOf(error)}');
    }
  }

  Future<void> _apply(ImportReview review) async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await review.apply();
      if (mounted) Navigator.pop(context);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _busy = false;
        _error = 'Import impossible : ${_messageOf(error)}';
      });
    }
  }

  String get _importMessage {
    if (!widget.canImport) return 'Votre profil peut consulter, pas importer.';
    if (_busy) return 'Import en cours…';
    if (_review == null) return 'Choisissez un fichier ou collez son contenu.';
    return widget.importEffect(_replaceAll);
  }

  @override
  Widget build(BuildContext context) {
    final content = _importing ? '' : _format.content();
    final review = _review;
    return WizardDialog(
      icon: widget.icon,
      title: _importing
          ? 'Que voulez-vous importer ?'
          : 'Sous quelle forme exporter ?',
      subtitle: 'Échanger ${widget.subject}',
      onClose: _busy ? null : () => Navigator.pop(context),
      maxWidth: 920,
      maxHeight: 720,
      bodyBuilder: (context, _) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 18, 24, 18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            SegmentedButton<bool>(
              showSelectedIcon: false,
              segments: [
                const ButtonSegment(
                  value: false,
                  icon: Icon(Icons.file_upload_outlined, size: 18),
                  label: Text('Exporter'),
                ),
                ButtonSegment(
                  value: true,
                  icon: const Icon(Icons.file_download_outlined, size: 18),
                  label: Text(widget.importLabel),
                ),
              ],
              selected: {_importing},
              onSelectionChanged: _busy
                  ? null
                  : (selection) => _selectMode(selection.first),
            ),
            ...(_importing
                ? _buildImport(context)
                : _buildExport(context, content)),
          ],
        ),
      ),
      footer: WizardFooter(
        message: _importing
            ? _importMessage
            : _status ?? 'L’export ne modifie rien dans SuperSpecForge.',
        error: _error,
        actions: _importing
            ? [
                FilledButton.icon(
                  key: widget.importApplyKey,
                  onPressed: !widget.canImport || _busy || review == null
                      ? null
                      : () => _apply(review),
                  icon: const Icon(Icons.check_rounded, size: 16),
                  label: const Text('Appliquer l’import'),
                ),
              ]
            : [
                OutlinedButton.icon(
                  key: widget.exportCopyKey,
                  onPressed: () => _copy(content),
                  icon: const Icon(Icons.copy_rounded, size: 16),
                  label: const Text('Copier'),
                ),
                FilledButton.icon(
                  key: widget.exportSaveKey,
                  onPressed: () => _save(content),
                  icon: const Icon(Icons.save_alt_rounded, size: 16),
                  label: const Text('Enregistrer'),
                ),
              ],
      ),
    );
  }

  List<Widget> _buildExport(BuildContext context, String content) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return [
      if (widget.formats.length > 1)
        WizardCardGrid(
          minCardWidth: 180,
          maxColumns: widget.formats.length,
          children: [
            for (final format in widget.formats)
              WizardCard(
                isSelected: format == _format,
                onTap: () => _selectFormat(format),
                child: Row(
                  spacing: 10,
                  children: [
                    Icon(format.icon, size: 20, color: colors.primary),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(format.label, style: theme.textTheme.titleSmall),
                          Text(
                            format.hint,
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
          ],
        ),
      Expanded(
        child: Container(
          decoration: SpecForgeGlass.panel(colors),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(14),
            child: SelectableText(
              content,
              style: const TextStyle(fontFamily: 'monospace', fontSize: 12),
            ),
          ),
        ),
      ),
      TextField(
        key: widget.exportPathKey,
        controller: _pathCtrl,
        decoration: const InputDecoration(
          labelText: 'Enregistrer dans',
          border: OutlineInputBorder(),
          isDense: true,
        ),
      ),
    ];
  }

  List<Widget> _buildImport(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    final replaceAllLabel = widget.replaceAllLabel;
    return [
      Wrap(
        spacing: 12,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          OutlinedButton.icon(
            key: widget.importPickKey,
            onPressed: _busy ? null : _pickFile,
            icon: const Icon(Icons.upload_file_rounded, size: 16),
            label: const Text('Choisir un fichier…'),
          ),
          if (replaceAllLabel != null)
            FilterChip(
              selected: _replaceAll,
              label: Text(replaceAllLabel),
              onSelected: _busy
                  ? null
                  : (selected) => setState(() {
                      _replaceAll = selected;
                      _readImport();
                    }),
            ),
        ],
      ),
      Expanded(
        child: TextField(
          key: widget.importTextKey,
          controller: _importCtrl,
          enabled: !_busy,
          maxLines: null,
          expands: true,
          textAlignVertical: TextAlignVertical.top,
          decoration: InputDecoration(
            hintText: widget.importHint,
            border: const OutlineInputBorder(),
          ),
          onChanged: (_) => setState(_readImport),
        ),
      ),
      if (_review case final review?)
        Row(
          spacing: 10,
          children: [
            for (final metric in review.metrics)
              Expanded(
                child: WizardMetric(
                  value: metric.value,
                  label: metric.label,
                  color: colors.primary,
                ),
              ),
          ],
        ),
    ];
  }
}

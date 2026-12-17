/// Boîte de dialogue de paramétrage d'un résumé IA pour un document Markdown
/// (sélection des parties, prisme, niveau de détail, style, longueur, consignes
/// et copie directe du prompt) ([showMarkdownSummaryConfigDialog]).
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/markdown_summary_ai.dart';
import '../../models/spec_forge_prism.dart';

/// Ouvre la boîte de dialogue de configuration du résumé pour [markdown].
///
/// Retourne les [MarkdownSummaryOptions] validées si l'utilisateur clique sur
/// le bouton de génération, ou `null` s'il annule.
Future<MarkdownSummaryOptions?> showMarkdownSummaryConfigDialog(
  BuildContext context, {
  required String title,
  required String markdown,
  required MarkdownSummaryOptions initialOptions,
  String dialogTitle = 'Résumer le document',
  String generateButtonLabel = 'Générer le résumé',
  String? systemInstructionOverride,
}) => showDialog<MarkdownSummaryOptions>(
  context: context,
  builder: (_) => _MarkdownSummaryConfigDialog(
    title: title,
    markdown: markdown,
    initialOptions: initialOptions,
    dialogTitle: dialogTitle,
    generateButtonLabel: generateButtonLabel,
    systemInstructionOverride: systemInstructionOverride,
  ),
);

class _MarkdownSummaryConfigDialog extends StatefulWidget {
  const _MarkdownSummaryConfigDialog({
    required this.title,
    required this.markdown,
    required this.initialOptions,
    required this.dialogTitle,
    required this.generateButtonLabel,
    this.systemInstructionOverride,
  });

  final String title;
  final String markdown;
  final MarkdownSummaryOptions initialOptions;
  final String dialogTitle;
  final String generateButtonLabel;
  final String? systemInstructionOverride;

  @override
  State<_MarkdownSummaryConfigDialog> createState() =>
      _MarkdownSummaryConfigDialogState();
}

class _MarkdownSummaryConfigDialogState
    extends State<_MarkdownSummaryConfigDialog> {
  late final List<MarkdownDocumentSection> _sections =
      MarkdownSummaryAi.extractSections(widget.markdown);
  late MarkdownSummaryStyle _style = widget.initialOptions.style;
  late MarkdownSummaryLength _length = widget.initialOptions.length;
  late MarkdownSummaryPrism _prism = widget.initialOptions.prism;
  late SpecForgeInfoLevel _detailLevel = widget.initialOptions.detailLevel;
  late bool _includeMermaid = widget.initialOptions.includeMermaid;
  late bool _customScope =
      widget.initialOptions.selectedSectionIds.isNotEmpty &&
      _sections.isNotEmpty;
  late Set<String> _selectedSectionIds = Set<String>.from(
    widget.initialOptions.selectedSectionIds.where(
      (id) => _sections.any((s) => s.id == id),
    ),
  );
  late final TextEditingController _instructionsController =
      TextEditingController(text: widget.initialOptions.customInstructions);

  bool _copying = false;
  String? _copyFeedback;
  bool _copyFailed = false;

  @override
  void dispose() {
    _instructionsController.dispose();
    super.dispose();
  }

  bool get _hasValidScope => !_customScope || _selectedSectionIds.isNotEmpty;

  MarkdownSummaryOptions _buildOptions() => MarkdownSummaryOptions(
    style: _style,
    length: _length,
    prism: _prism,
    detailLevel: _detailLevel,
    includeMermaid: _includeMermaid,
    selectedSectionIds: _customScope
        ? _selectedSectionIds
        : const <String>{},
    customInstructions: _instructionsController.text.trim(),
  );

  Future<void> _copyPrompt() async {
    if (!_hasValidScope) return;
    setState(() {
      _copying = true;
      _copyFeedback = null;
    });
    final prompt = MarkdownSummaryAi.buildCopyablePrompt(
      title: widget.title,
      markdown: widget.markdown,
      options: _buildOptions(),
      systemInstructionOverride: widget.systemInstructionOverride,
    );
    try {
      await Clipboard.setData(ClipboardData(text: prompt));
      if (!mounted) return;
      setState(() {
        _copyFailed = false;
        _copyFeedback = 'Prompt copié dans le presse-papiers.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _copyFailed = true;
        _copyFeedback = 'Copie impossible : ${error.message ?? error.code}';
      });
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  void _selectAllSections() {
    setState(() {
      _selectedSectionIds = _sections.map((s) => s.id).toSet();
      _copyFeedback = null;
    });
  }

  void _clearSelectedSections() {
    setState(() {
      _selectedSectionIds = <String>{};
      _copyFeedback = null;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final options = _buildOptions();

    return AlertDialog(
      key: const ValueKey('spec-md-summary-config-dialog'),
      title: Row(
        children: [
          Icon(Icons.auto_awesome_outlined, color: colors.primary, size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(widget.dialogTitle),
                Text(
                  widget.title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _SectionHeading(
                title: '1. Parties à résumer',
                subtitle: _sections.isEmpty
                    ? 'Aucune sous-section détectée — tout le document sera résumé.'
                    : _customScope
                    ? '${_selectedSectionIds.length} / ${_sections.length} section(s) sélectionnée(s)'
                    : 'Tout le document (${_sections.length} sections)',
              ),
              if (_sections.isNotEmpty) ...[
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    ChoiceChip(
                      key: const ValueKey('spec-md-summary-scope-all'),
                      label: const Text('Tout le document'),
                      selected: !_customScope,
                      onSelected: (_) => setState(() {
                        _customScope = false;
                        _copyFeedback = null;
                      }),
                    ),
                    ChoiceChip(
                      key: const ValueKey('spec-md-summary-scope-custom'),
                      label: const Text('Sections choisies'),
                      selected: _customScope,
                      onSelected: (_) => setState(() {
                        _customScope = true;
                        if (_selectedSectionIds.isEmpty) {
                          _selectedSectionIds = _sections
                              .map((s) => s.id)
                              .toSet();
                        }
                        _copyFeedback = null;
                      }),
                    ),
                    if (_customScope) ...[
                      TextButton(
                        key: const ValueKey('spec-md-summary-sections-all'),
                        onPressed: _selectAllSections,
                        child: const Text('Tout cocher'),
                      ),
                      TextButton(
                        key: const ValueKey('spec-md-summary-sections-clear'),
                        onPressed: _clearSelectedSections,
                        child: const Text('Effacer'),
                      ),
                    ],
                  ],
                ),
                if (_customScope) ...[
                  const SizedBox(height: 8),
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _hasValidScope
                            ? colors.outlineVariant
                            : colors.error,
                      ),
                    ),
                    child: Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final section in _sections)
                          FilterChip(
                            key: ValueKey(
                              'spec-md-summary-section-${section.id}',
                            ),
                            label: Text(
                              section.title,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            selected: _selectedSectionIds.contains(section.id),
                            visualDensity: VisualDensity.compact,
                            onSelected: (selected) {
                              setState(() {
                                if (selected) {
                                  _selectedSectionIds.add(section.id);
                                } else {
                                  _selectedSectionIds.remove(section.id);
                                }
                                _copyFeedback = null;
                              });
                            },
                          ),
                      ],
                    ),
                  ),
                  if (!_hasValidScope) ...[
                    const SizedBox(height: 4),
                    Text(
                      'Sélectionnez au moins une section ou revenez sur « Tout le document ».',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.error,
                      ),
                    ),
                  ],
                ],
              ],
              const SizedBox(height: 18),
              _SectionHeading(
                title: '2. Prisme (audience) & niveau de détail',
                subtitle: _prism.description,
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final prism in MarkdownSummaryPrism.values)
                    ChoiceChip(
                      key: ValueKey('spec-md-summary-prism-${prism.id}'),
                      label: Text(prism.label),
                      selected: _prism == prism,
                      onSelected: (_) => setState(() {
                        _prism = prism;
                        _copyFeedback = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Niveau :',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final level in SpecForgeInfoLevel.values)
                    ChoiceChip(
                      key: ValueKey('spec-md-summary-detail-${level.id}'),
                      label: Text(level.label),
                      selected: _detailLevel == level,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() {
                        _detailLevel = level;
                        _copyFeedback = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 18),
              _SectionHeading(
                title: '3. Style & longueur du résumé',
                subtitle: '${_style.description} · ${_length.description}',
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  for (final style in MarkdownSummaryStyle.values)
                    ChoiceChip(
                      key: ValueKey('spec-md-summary-style-${style.id}'),
                      label: Text(style.label),
                      selected: _style == style,
                      onSelected: (_) => setState(() {
                        _style = style;
                        _copyFeedback = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    'Longueur :',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  for (final length in MarkdownSummaryLength.values)
                    ChoiceChip(
                      key: ValueKey('spec-md-summary-length-${length.id}'),
                      label: Text(length.label),
                      selected: _length == length,
                      visualDensity: VisualDensity.compact,
                      onSelected: (_) => setState(() {
                        _length = length;
                        _copyFeedback = null;
                      }),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              CheckboxListTile(
                key: const ValueKey('spec-md-summary-mermaid'),
                contentPadding: EdgeInsets.zero,
                controlAffinity: ListTileControlAffinity.leading,
                dense: true,
                value: _includeMermaid,
                onChanged: (value) => setState(() {
                  _includeMermaid = value ?? false;
                  _copyFeedback = null;
                }),
                title: const Text(
                  'Inclure un diagramme Mermaid de synthèse si pertinent',
                ),
              ),
              const SizedBox(height: 10),
              TextField(
                key: const ValueKey('spec-md-summary-instructions'),
                controller: _instructionsController,
                minLines: 2,
                maxLines: 4,
                onChanged: (_) => setState(() => _copyFeedback = null),
                decoration: const InputDecoration(
                  labelText: 'Consignes complémentaires (optionnel)',
                  hintText:
                      'Ex. : Insister sur les risques, les dépendances externes, le budget ou un acteur précis…',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 8),
              ExpansionTile(
                key: const ValueKey('spec-md-summary-prompt-preview'),
                tilePadding: EdgeInsets.zero,
                title: Text(
                  'Aperçu du prompt IA',
                  style: theme.textTheme.labelLarge,
                ),
                children: [
                  Container(
                    width: double.infinity,
                    constraints: const BoxConstraints(maxHeight: 220),
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: colors.outlineVariant),
                    ),
                    child: SingleChildScrollView(
                      child: SelectableText(
                        MarkdownSummaryAi.buildCopyablePrompt(
                          title: widget.title,
                          markdown: widget.markdown,
                          options: options,
                          systemInstructionOverride:
                              widget.systemInstructionOverride,
                        ),
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      actions: [
        if (_copyFeedback != null)
          Text(
            _copyFeedback!,
            key: const ValueKey('spec-md-summary-copy-feedback'),
            style: theme.textTheme.bodySmall?.copyWith(
              color: _copyFailed ? colors.error : colors.primary,
            ),
          ),
        TextButton(
          key: const ValueKey('spec-md-summary-cancel'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        OutlinedButton.icon(
          key: const ValueKey('spec-md-summary-copy-prompt'),
          onPressed: (_copying || !_hasValidScope) ? null : _copyPrompt,
          icon: const Icon(Icons.copy_rounded, size: 16),
          label: const Text('Copier le prompt'),
        ),
        FilledButton.icon(
          key: const ValueKey('spec-md-summary-generate'),
          onPressed: _hasValidScope
              ? () => Navigator.of(context).pop(options)
              : null,
          icon: const Icon(Icons.auto_awesome_rounded, size: 16),
          label: Text(widget.generateButtonLabel),
        ),
      ],
    );
  }
}

class _SectionHeading extends StatelessWidget {
  const _SectionHeading({required this.title, required this.subtitle});

  final String title;
  final String subtitle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          title,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 2),
        Text(
          subtitle,
          style: theme.textTheme.bodySmall?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      ],
    );
  }
}

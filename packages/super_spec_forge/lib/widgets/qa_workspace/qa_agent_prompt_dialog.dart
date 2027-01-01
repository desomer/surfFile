/// Dialogue présentant le prompt IA qui écrit les tests BDD et TDD de la
/// feature active ([showQaAgentPromptDialog]).
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_project.dart';
import '../../services/exporters/qa_agent_prompt_builder.dart';

/// Affiche le prompt de [project]. Retourne `true` si l'utilisateur demande
/// plutôt l'export des fichiers.
Future<bool> showQaAgentPromptDialog(
  BuildContext context, {
  required SpecForgeProject project,
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _QaAgentPromptDialog(project: project),
    ) ??
    false;

class _QaAgentPromptDialog extends StatefulWidget {
  const _QaAgentPromptDialog({required this.project});

  final SpecForgeProject project;

  @override
  State<_QaAgentPromptDialog> createState() => _QaAgentPromptDialogState();
}

class _QaAgentPromptDialogState extends State<_QaAgentPromptDialog> {
  late QaAgentPromptMode _mode = QaAgentPromptMode.suggestedFor(widget.project);
  bool _copied = false;

  Future<void> _copy(String prompt) async {
    await Clipboard.setData(ClipboardData(text: prompt));
    if (mounted) setState(() => _copied = true);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prompt = QaAgentPromptBuilder.build(widget.project, _mode);
    final note = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return AlertDialog(
      key: const ValueKey('qa-agent-prompt-dialog'),
      title: const Text('Prompt IA : écrire les tests BDD / TDD'),
      content: SizedBox(
        width: 760,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Text(
                'Collez ce prompt dans Claude Code, Copilot ou Cursor, ouvert dans le dépôt du code.',
                style: theme.textTheme.bodyMedium,
              ),
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<QaAgentPromptMode>(
                  key: const ValueKey('qa-agent-prompt-mode'),
                  segments: [
                    for (final mode in QaAgentPromptMode.values)
                      ButtonSegment(value: mode, label: Text(mode.label)),
                  ],
                  selected: {_mode},
                  onSelectionChanged: (selection) => setState(() {
                    _mode = selection.single;
                    _copied = false;
                  }),
                ),
              ),
              Text(_mode.description, style: note),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLowest,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: SelectableText(
                  prompt,
                  key: const ValueKey('qa-agent-prompt-text'),
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.5),
                ),
              ),
              Text(
                'SpecForge doit rester ouvert sur ce projet, avec le serveur MCP démarré. Pour que l’agent transmette les résultats, activez aussi l’écriture dans Outils › Connexion aux agents IA.',
                style: note,
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton.icon(
          key: const ValueKey('qa-agent-prompt-export-files'),
          onPressed: () => Navigator.pop(context, true),
          icon: const Icon(Icons.save_alt_rounded, size: 16),
          label: const Text('Exporter les fichiers…'),
        ),
        TextButton(
          onPressed: () => Navigator.pop(context, false),
          child: const Text('Fermer'),
        ),
        FilledButton.icon(
          key: const ValueKey('qa-agent-prompt-copy'),
          onPressed: () => _copy(prompt),
          icon: Icon(
            _copied ? Icons.check_rounded : Icons.copy_rounded,
            size: 16,
          ),
          label: Text(_copied ? 'Prompt copié' : 'Copier le prompt'),
        ),
      ],
    );
  }
}

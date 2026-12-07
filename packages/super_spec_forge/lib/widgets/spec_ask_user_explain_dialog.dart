/// Boîte de dialogue d'aide contextuelle pour mieux comprendre une question
/// [VibeAskUserQuestion] posée par le chat IA et l'impact concret de chaque
/// réponse possible sur la suite de la spécification ou de la conception.
library;

import 'dart:async';

import 'package:markdown_widget/markdown_widget.dart' as mdw;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../ai/spec_ai_service.dart';
import '../models/spec_forge_stage.dart';

/// Ouvre la boîte de dialogue d'explication et d'analyse d'impacts pour
/// [question].
Future<void> showSpecAskUserExplainDialog(
  BuildContext context, {
  required VibeAskUserQuestion question,
  String? assistantMessage,
  SpecAiService? aiService,
  SpecForgeStage stage = SpecForgeStage.vision,
}) {
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => SpecAskUserExplainDialog(
      question: question,
      assistantMessage: assistantMessage,
      aiService: aiService,
      stage: stage,
    ),
  );
}

/// Dialogue affichant les détails d'une [VibeAskUserQuestion] et une analyse
/// IA en streaming expliquant la question ainsi que l'impact de chaque réponse.
class SpecAskUserExplainDialog extends StatefulWidget {
  /// Crée le dialogue d'explication pour [question].
  const SpecAskUserExplainDialog({
    required this.question,
    this.assistantMessage,
    this.aiService,
    this.stage = SpecForgeStage.vision,
    super.key,
  });

  /// Question de clarification à expliquer.
  final VibeAskUserQuestion question;

  /// Message d'accompagnement de l'assistant IA, si disponible.
  final String? assistantMessage;

  /// Service IA utilisé pour générer l'explication et les impacts.
  final SpecAiService? aiService;

  /// Étape courante transmise au service IA.
  final SpecForgeStage stage;

  @override
  State<SpecAskUserExplainDialog> createState() =>
      _SpecAskUserExplainDialogState();
}

class _SpecAskUserExplainDialogState extends State<SpecAskUserExplainDialog> {
  StreamSubscription<GeminiStreamEvent>? _subscription;
  String _explanation = '';
  bool _loading = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _loadExplanation();
  }

  @override
  void dispose() {
    unawaited(_subscription?.cancel());
    super.dispose();
  }

  String _fieldTypeLabel(VibeAskUserFieldType type) {
    return switch (type) {
      VibeAskUserFieldType.single => 'Choix unique',
      VibeAskUserFieldType.multi => 'Choix multiple',
      VibeAskUserFieldType.boolean => 'Oui / Non',
      VibeAskUserFieldType.text => 'Texte libre',
    };
  }

  String _formatDefaultValue(VibeAskUserQuestion q) {
    final value = q.effectiveInitialAnswer();
    if (value is bool) return value ? 'Oui' : 'Non';
    if (value is List) {
      final items = value.map((e) => e.toString().trim()).where((s) => s.isNotEmpty).toList();
      return items.isEmpty ? 'Aucune sélection par défaut' : items.join(', ');
    }
    final text = value.toString().trim();
    return text.isEmpty ? 'Aucune valeur par défaut' : text;
  }

  String _buildPrompt() {
    final q = widget.question;
    final buffer = StringBuffer()
      ..writeln(
        'Explique clairement cette question posée à l’utilisateur dans un atelier '
        'de spécification / conception logicielle, ainsi que l’impact concret de '
        'chaque réponse possible.',
      )
      ..writeln()
      ..writeln('Question : ${q.title}');
    final desc = q.description?.trim() ?? '';
    if (desc.isNotEmpty) {
      buffer.writeln('Précision initiale : $desc');
    }
    buffer.writeln('Type de réponse : ${_fieldTypeLabel(q.type)}');
    if (q.options.isNotEmpty) {
      buffer.writeln('Options proposées :');
      for (final opt in q.options) {
        buffer.writeln('- $opt');
      }
    }
    buffer.writeln('Valeur par défaut proposée : ${_formatDefaultValue(q)}');
    if (q.allowOther && q.type != VibeAskUserFieldType.text) {
      buffer.writeln('Une réponse personnalisée (« Autre… ») est autorisée.');
    }
    final contextMsg = widget.assistantMessage?.trim() ?? '';
    if (contextMsg.isNotEmpty) {
      final excerpt = contextMsg.length > 600
          ? '${contextMsg.substring(0, 600)}…'
          : contextMsg;
      buffer
        ..writeln()
        ..writeln('Contexte du message de l’assistant :')
        ..writeln(excerpt);
    }
    buffer
      ..writeln()
      ..writeln('Réponds en français de façon concise, structurée et actionnable en 3 sections courtes :')
      ..writeln('1. Ce que signifie la question (en termes simples, pourquoi l’IA la pose).')
      ..writeln(
        '2. Impact de chaque réponse possible (option par option, ou Oui vs Non, '
        'ou exemples concrets si texte libre) sur la spécification, l’architecture ou l’UX.',
      )
      ..writeln('3. Conseil de choix (quand garder la valeur par défaut vs choisir une alternative).');
    return buffer.toString();
  }

  void _loadExplanation() {
    unawaited(_subscription?.cancel());
    setState(() {
      _loading = true;
      _error = null;
      _explanation = '';
    });

    final service = widget.aiService ?? const GeminiSpecAiService();
    const systemInstruction =
        'Tu es un coach produit et architecte logiciel pédagogue. '
        'Tu aides un utilisateur à comprendre une question de clarification '
        'et les conséquences concrètes de chaque réponse possible. '
        'Sois clair, concret, concis et réponds en français en Markdown structuré (sans JSON).';

    final stream = service.streamTurn(
      stage: widget.stage,
      prompt: _buildPrompt(),
      speedMode: VibeAiSpeedMode.fast,
      enforceJsonResponse: false,
      systemInstructionOverride: systemInstruction,
      staticGuideOverride: '',
    );

    _subscription = stream.listen(
      (event) {
        if (!mounted) return;
        setState(() {
          if (event.accumulatedText.isNotEmpty) {
            _explanation = event.accumulatedText;
          } else if (event.deltaText.isNotEmpty) {
            _explanation += event.deltaText;
          }
        });
      },
      onError: (Object error) {
        if (!mounted) return;
        setState(() {
          _loading = false;
          _error = 'Impossible de charger l’analyse IA : $error';
        });
      },
      onDone: () {
        if (!mounted) return;
        setState(() {
          _loading = false;
        });
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final screenSize = MediaQuery.sizeOf(context);
    final dialogWidth = screenSize.width * 0.8;
    final dialogHeight = screenSize.height * 0.8;
    final mdBase = dark
        ? mdw.MarkdownConfig.darkConfig
        : mdw.MarkdownConfig.defaultConfig;
    final mdConfig = mdBase.copy(
      configs: [
        if (dark) mdw.PreConfig.darkConfig,
      ],
    );
    final q = widget.question;
    final defaultDisplay = _formatDefaultValue(q);
    final description = q.description?.trim() ?? '';
    final explanationText = _explanation.trim();

    return Dialog(
      key: const ValueKey('spec-ask-user-explain-dialog'),
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(
                  bottom: BorderSide(color: colors.outlineVariant),
                ),
              ),
              child: Row(
                children: [
                  Icon(
                    Icons.help_outline_rounded,
                    size: 20,
                    color: colors.primary,
                  ),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Comprendre la question & impacts',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.only(right: 8),
                      child: SizedBox.square(
                        dimension: 16,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      ),
                    )
                  else
                    TextButton.icon(
                      key: const ValueKey('spec-ask-user-explain-refresh'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _loadExplanation,
                      icon: const Icon(Icons.refresh_rounded, size: 15),
                      label: const Text('Régénérer'),
                    ),
                ],
              ),
            ),
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerHighest.withValues(
                          alpha: 0.55,
                        ),
                        borderRadius: BorderRadius.circular(10),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: SelectableText(
                                  q.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                label: Text(
                                  _fieldTypeLabel(q.type),
                                  style: const TextStyle(fontSize: 11),
                                ),
                              ),
                            ],
                          ),
                          if (description.isNotEmpty) ...[
                            const SizedBox(height: 6),
                            SelectableText(
                              description,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 8),
                          Text(
                            'Valeur par défaut : $defaultDisplay',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (q.options.isNotEmpty ||
                              (q.allowOther &&
                                  q.type == VibeAskUserFieldType.boolean)) ...[
                            const SizedBox(height: 8),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: [
                                if (q.type == VibeAskUserFieldType.boolean)
                                  for (final opt in const <String>['Oui', 'Non'])
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: colors.outlineVariant,
                                        ),
                                      ),
                                      child: Text(
                                        opt,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    )
                                else
                                  for (final opt in q.options)
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.surface,
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: colors.outlineVariant,
                                        ),
                                      ),
                                      child: Text(
                                        opt,
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ),
                                if (q.allowOther)
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 4,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colors.surface,
                                      borderRadius: BorderRadius.circular(8),
                                      border: Border.all(
                                        color: colors.outlineVariant,
                                      ),
                                    ),
                                    child: Text(
                                      'Autre… (réponse libre)',
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontStyle: FontStyle.italic,
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                    const SizedBox(height: 16),
                    Row(
                      children: [
                        Icon(
                          Icons.auto_awesome_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            'Analyse & impact des réponses',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    if (_error != null)
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(10),
                        decoration: BoxDecoration(
                          color: colors.errorContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _error!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                          ),
                        ),
                      )
                    else if (explanationText.isEmpty && _loading)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 16),
                        child: Row(
                          children: [
                            const SizedBox.square(
                              dimension: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 10),
                            Text(
                              'Analyse de la question et des impacts en cours…',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      )
                    else if (explanationText.isEmpty)
                      Text(
                        'Aucune explication générée.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      )
                    else
                      Container(
                        width: double.infinity,
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: colors.outlineVariant),
                        ),
                        child: SelectionArea(
                          child: mdw.MarkdownBlock(
                            key: const ValueKey('spec-ask-user-explain-body'),
                            data: explanationText,
                            config: mdConfig,
                            selectable: false,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              decoration: BoxDecoration(
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton(
                    key: const ValueKey('spec-ask-user-explain-close'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Fermer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Panneau latéral ancré de Chat IA (« Layout & Vue IA ») pour le visualiseur
/// [ArchitecturePlanView] : dialogue multi-tours avec l'architecte IA,
/// questionnaires interactifs [VibeAskUserCard], benchmark comparatif en direct
/// des 5 algorithmes de disposition ([PlanLayoutAlgorithm]) et application
/// instantanée sur le canevas avec historique d'annulation.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../../ai/architecture_plan_ai.dart';
import '../../../ai/spec_ai_service.dart';
import '../../../models/architecture_plan_graph.dart';
import '../../../services/architecture_plan_auto_layout.dart';
import '../../spec_ask_user_explain_dialog.dart';
import 'plan_nl_lens_dialog.dart' show PlanNlQueryResult;

/// Callback d'exécution d'un tour conversationnel de [PlanAiChatPanel].
typedef PlanAiChatTurnCallback =
    Future<PlanAiLensTurnResult> Function({
      required String prompt,
      required VibeQuestioningLevel questioningLevel,
      required bool afterAskUserReply,
      required bool forceFollowUpQuestions,
      required List<({String role, String text})> history,
      required void Function(String status, List<VibeToolTrace> traces)
      onProgress,
    });

/// Entrée immuable du fil de discussion du panneau [PlanAiChatPanel].
@immutable
class PlanAiChatEntry {
  /// Crée un message utilisateur ou assistant.
  PlanAiChatEntry({
    required this.isUser,
    required this.text,
    this.proposal,
    this.askUser,
    this.askUserAnswered = false,
    List<PlanAlgorithmBenchmark> benchmarks =
        const <PlanAlgorithmBenchmark>[],
    List<VibeToolTrace> toolTraces = const <VibeToolTrace>[],
    this.error,
  }) : benchmarks = List<PlanAlgorithmBenchmark>.unmodifiable(benchmarks),
       toolTraces = List<VibeToolTrace>.unmodifiable(toolTraces);

  /// Vrai s'il s'agit d'un message ou d'une réponse utilisateur.
  final bool isUser;

  /// Contenu textuel affiché dans la bulle.
  final String text;

  /// Proposition de vue / mise en page produite durant ce tour, le cas échéant.
  final PlanAiViewProposal? proposal;

  /// Questionnaire interactif posé par l'assistant, le cas échéant.
  final VibeAskUserRequest? askUser;

  /// Vrai lorsque le questionnaire [askUser] a déjà reçu une réponse.
  final bool askUserAnswered;

  /// Benchmark comparatif des 5 algorithmes mesuré durant ce tour.
  final List<PlanAlgorithmBenchmark> benchmarks;

  /// Traces des outils exécutés durant ce tour.
  final List<VibeToolTrace> toolTraces;

  /// Erreur éventuelle rencontrée pendant le tour.
  final String? error;

  /// Retourne une copie marquant le questionnaire comme répondu.
  PlanAiChatEntry markAnswered() => PlanAiChatEntry(
    isUser: isUser,
    text: text,
    proposal: proposal,
    askUser: askUser,
    askUserAnswered: true,
    benchmarks: benchmarks,
    toolTraces: toolTraces,
    error: error,
  );
}

/// Panneau latéral droit de Chat Layout & Vue IA avec aperçu live du graphe.
class PlanAiChatPanel extends StatefulWidget {
  /// Crée le panneau latéral de Chat Layout IA.
  const PlanAiChatPanel({
    required this.currentAlgorithm,
    required this.onRunTurn,
    required this.onApplyResult,
    required this.onSelectAlgorithm,
    required this.onClose,
    this.aiService,
    this.autoStartAuditPrompt,
    this.autoStartToken = 0,
    super.key,
  });

  /// Algorithme actuellement actif sur le canevas.
  final PlanLayoutAlgorithm currentAlgorithm;

  /// Exécute un tour LLM + Tools auprès du contrôleur.
  final PlanAiChatTurnCallback onRunTurn;

  /// Applique une proposition de vue / layout sur le canevas en direct.
  final ValueChanged<PlanNlQueryResult> onApplyResult;

  /// Bascule directement l'algorithme actif sur le canevas en 1 clic.
  final ValueChanged<PlanLayoutAlgorithm> onSelectAlgorithm;

  /// Ferme le panneau latéral.
  final VoidCallback onClose;

  /// Service IA optionnel pour l'aide contextuelle `?` des questions `VibeAskUserCard`.
  final SpecAiService? aiService;

  /// Requête initiale lancée automatiquement à l'ouverture si fournie.
  final String? autoStartAuditPrompt;

  /// Jeton monotone permettant de déclencher un nouvel audit automatique.
  final int autoStartToken;

  @override
  State<PlanAiChatPanel> createState() => _PlanAiChatPanelState();
}

class _PlanAiChatPanelState extends State<PlanAiChatPanel> {
  final TextEditingController _inputCtrl = TextEditingController();
  final ScrollController _scrollCtrl = ScrollController();
  final List<PlanAiChatEntry> _entries = <PlanAiChatEntry>[];

  VibeQuestioningLevel _questioningLevel = VibeQuestioningLevel.balanced;
  bool _autoApplyLive = true;
  bool _isSending = false;
  String _liveStatus = '';
  List<VibeToolTrace> _liveTraces = const <VibeToolTrace>[];
  int _lastHandledAutoToken = 0;

  @override
  void initState() {
    super.initState();
    _maybeRunAutoStart();
  }

  @override
  void didUpdateWidget(PlanAiChatPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.autoStartToken != oldWidget.autoStartToken) {
      _maybeRunAutoStart();
    }
  }

  void _maybeRunAutoStart() {
    final prompt = widget.autoStartAuditPrompt?.trim() ?? '';
    if (prompt.isEmpty || widget.autoStartToken == _lastHandledAutoToken) {
      return;
    }
    _lastHandledAutoToken = widget.autoStartToken;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && !_isSending) {
        _sendTurn(prompt);
      }
    });
  }

  @override
  void dispose() {
    _inputCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || !_scrollCtrl.hasClients) return;
      _scrollCtrl.animateTo(
        _scrollCtrl.position.maxScrollExtent,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOut,
      );
    });
  }

  List<({String role, String text})> _buildHistory() => [
    for (final e in _entries)
      (role: e.isUser ? 'user' : 'assistant', text: e.text),
  ];

  Future<void> _sendTurn(
    String rawPrompt, {
    VibeQuestioningLevel? levelOverride,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
    int? answeredEntryIndex,
  }) async {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty || _isSending) return;

    final historySnapshot = _buildHistory();
    setState(() {
      if (answeredEntryIndex != null &&
          answeredEntryIndex >= 0 &&
          answeredEntryIndex < _entries.length) {
        _entries[answeredEntryIndex] =
            _entries[answeredEntryIndex].markAnswered();
      }
      _entries.add(PlanAiChatEntry(isUser: true, text: prompt));
      _isSending = true;
      _liveStatus = 'Audit du graphe et benchmark des 5 algorithmes…';
      _liveTraces = const <VibeToolTrace>[];
    });
    _scrollToBottom();

    final result = await widget.onRunTurn(
      prompt: prompt,
      questioningLevel: levelOverride ?? _questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      history: historySnapshot,
      onProgress: (status, traces) {
        if (!mounted) return;
        setState(() {
          _liveStatus = status;
          _liveTraces = traces;
        });
      },
    );

    if (!mounted) return;
    final hasAskUser = result.askUser != null;
    setState(() {
      _isSending = false;
      _liveStatus = '';
      _liveTraces = const <VibeToolTrace>[];
      _entries.add(
        PlanAiChatEntry(
          isUser: false,
          text: result.message.trim().isNotEmpty
              ? result.message.trim()
              : (result.error != null
                    ? 'Échec du tour IA : ${result.error}'
                    : 'Mise en page analysée.'),
          proposal: result.proposal,
          askUser: result.askUser,
          benchmarks: result.algorithmBenchmarks,
          toolTraces: result.toolTraces,
          error: result.error,
        ),
      );
    });
    if (!hasAskUser || _entries.length > 2) {
      _scrollToBottom();
    }

    // Application automatique en direct sur le canevas dès qu'une proposition est prête
    // (hors tour intermédiaire de questionnaire en attente).
    if (_autoApplyLive && result.proposal != null && result.askUser == null) {
      widget.onApplyResult(
        PlanNlQueryResult.fromAiProposal(
          result.proposal!,
          aiMessage: result.message,
        ),
      );
    }
  }

  void _handleSubmitInput() {
    final text = _inputCtrl.text.trim();
    if (text.isEmpty || _isSending) return;
    _inputCtrl.clear();
    _sendTurn(text);
  }

  int _latestProposalIndex() {
    for (var i = _entries.length - 1; i >= 0; i--) {
      if (_entries[i].proposal != null) return i;
    }
    return -1;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final latestPropIdx = _latestProposalIndex();

    return Container(
      key: const ValueKey('plan-ai-chat-panel'),
      width: 404,
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: colors.outlineVariant)),
      ),
      child: Material(
        color: colors.surfaceContainerLow,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(theme, colors),
            const Divider(height: 1),
            _buildQuestioningToolbar(theme, colors),
            const Divider(height: 1),
            Expanded(
              child: _entries.isEmpty && !_isSending
                  ? _buildWelcomeState(theme, colors)
                  : ListView.builder(
                      key: const ValueKey('plan-ai-chat-list'),
                      primary: false,
                      controller: _scrollCtrl,
                      padding: const EdgeInsets.all(12),
                      itemCount: _entries.length + (_isSending ? 1 : 0),
                      itemBuilder: (context, index) {
                        if (index >= _entries.length) {
                          return _buildStreamingTile(theme, colors);
                        }
                        return _buildEntryTile(
                          context: context,
                          entry: _entries[index],
                          index: index,
                          isLatestProposal: index == latestPropIdx,
                          theme: theme,
                          colors: colors,
                        );
                      },
                    ),
            ),
            const Divider(height: 1),
            _buildQuickPromptsBar(colors),
            _buildInputComposer(theme, colors),
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 8, 6, 8),
      child: Row(
        children: [
          Icon(
            Icons.auto_fix_high_rounded,
            size: 17,
            color: colors.primary,
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Chat Layout & Vue IA',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Algo actif : ${widget.currentAlgorithm.shortLabel}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          Tooltip(
            message: _autoApplyLive
                ? 'Aperçu live activé : applique automatiquement chaque layout proposé'
                : 'Aperçu manuel : cliquer sur Appliquer pour mettre à jour le graphe',
            child: FilterChip(
              key: const ValueKey('plan-ai-chat-live-toggle'),
              label: const Text('Live'),
              selected: _autoApplyLive,
              visualDensity: VisualDensity.compact,
              onSelected: (v) => setState(() => _autoApplyLive = v),
            ),
          ),
          const SizedBox(width: 2),
          IconButton(
            key: const ValueKey('plan-ai-chat-clear-btn'),
            tooltip: 'Nouvelle discussion',
            visualDensity: VisualDensity.compact,
            iconSize: 17,
            onPressed: _isSending || _entries.isEmpty
                ? null
                : () => setState(_entries.clear),
            icon: const Icon(Icons.refresh_rounded),
          ),
          IconButton(
            key: const ValueKey('plan-ai-chat-close-btn'),
            tooltip: 'Fermer le Chat Layout IA',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: widget.onClose,
            icon: const Icon(Icons.close_rounded),
          ),
        ],
      ),
    );
  }

  Widget _buildQuestioningToolbar(ThemeData theme, ColorScheme colors) {
    const levels = <VibeQuestioningLevel>[
      VibeQuestioningLevel.none,
      VibeQuestioningLevel.light,
      VibeQuestioningLevel.balanced,
      VibeQuestioningLevel.thorough,
    ];
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      child: Row(
        children: [
          Icon(
            Icons.quiz_outlined,
            size: 14,
            color: colors.onSurfaceVariant,
          ),
          const SizedBox(width: 6),
          Text(
            'Questions :',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(width: 6),
          Expanded(
            child: SingleChildScrollView(
              primary: false,
              scrollDirection: Axis.horizontal,
              child: Row(
                children: [
                  for (final lvl in levels)
                    Padding(
                      padding: const EdgeInsets.only(right: 4),
                      child: Tooltip(
                        message: lvl.tooltip,
                        child: ChoiceChip(
                          key: ValueKey('plan-ai-qlevel-${lvl.name}'),
                          label: Text(
                            lvl == VibeQuestioningLevel.none
                                ? 'Direct'
                                : lvl.label,
                            style: const TextStyle(fontSize: 11),
                          ),
                          selected: _questioningLevel == lvl,
                          visualDensity: VisualDensity.compact,
                          onSelected: _isSending
                              ? null
                              : (sel) {
                                  if (sel) {
                                    setState(() => _questioningLevel = lvl);
                                  }
                                },
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildWelcomeState(ThemeData theme, ColorScheme colors) {
    return SingleChildScrollView(
      primary: false,
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(alpha: 0.35),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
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
                    Expanded(
                      child: Text(
                        'Architecte de mise en page multi-algorithmes',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                Text(
                  'L’assistant audite la vue courante, compare en direct les 5 moteurs '
                  '(ELK+TALA, Radial, Organique, Bento 16:9, Planaire 90°), vous pose '
                  'quelques questions rapides si besoin, puis applique la disposition.',
                  style: theme.textTheme.bodySmall?.copyWith(height: 1.35),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Tester un algorithme en 1 clic :',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final algo in PlanLayoutAlgorithm.values)
                Tooltip(
                  message: algo.description,
                  child: ChoiceChip(
                    key: ValueKey('plan-ai-welcome-algo-${algo.name}'),
                    label: Text(algo.shortLabel),
                    selected: widget.currentAlgorithm == algo,
                    visualDensity: VisualDensity.compact,
                    onSelected: (_) => widget.onSelectAlgorithm(algo),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            key: const ValueKey('plan-ai-start-guided-btn'),
            onPressed: _isSending
                ? null
                : () => _sendTurn(
                    'Audite la lisibilité et compare les 5 algorithmes sur cette vue, puis pose-moi les questions clés pour choisir la meilleure mise en page.',
                    levelOverride: _questioningLevel == VibeQuestioningLevel.none
                        ? VibeQuestioningLevel.balanced
                        : _questioningLevel,
                  ),
            icon: const Icon(Icons.quiz_rounded, size: 16),
            label: const Text('Lancer l’audit guidé (avec questions)'),
          ),
          const SizedBox(height: 8),
          OutlinedButton.icon(
            key: const ValueKey('plan-ai-start-direct-btn'),
            onPressed: _isSending
                ? null
                : () => _sendTurn(
                    'Audite la vue, choisis automatiquement le meilleur algorithme parmi les 5 (autoBest), configure les Rails Hubs 4 bords si pertinent et optimise la mise en page.',
                    levelOverride: VibeQuestioningLevel.none,
                  ),
            icon: const Icon(Icons.bolt_rounded, size: 16),
            label: const Text('Auto-optimiser directement (sans question)'),
          ),
        ],
      ),
    );
  }

  Widget _buildStreamingTile(ThemeData theme, ColorScheme colors) {
    return Container(
      key: const ValueKey('plan-ai-chat-streaming'),
      margin: const EdgeInsets.only(bottom: 12),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const SizedBox(
                width: 14,
                height: 14,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  _liveStatus.isNotEmpty ? _liveStatus : 'Analyse en cours…',
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          if (_liveTraces.isNotEmpty) ...[
            const SizedBox(height: 8),
            _buildToolTracesList(_liveTraces, theme, colors),
          ],
        ],
      ),
    );
  }

  Widget _buildEntryTile({
    required BuildContext context,
    required PlanAiChatEntry entry,
    required int index,
    required bool isLatestProposal,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    if (entry.isUser) {
      return Align(
        alignment: Alignment.centerRight,
        child: Container(
          margin: const EdgeInsets.only(bottom: 10, left: 28),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            entry.text,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onPrimaryContainer,
              height: 1.35,
            ),
          ),
        ),
      );
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: entry.error != null
                  ? colors.errorContainer
                  : colors.surfaceContainerHighest,
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (entry.toolTraces.isNotEmpty) ...[
                  _buildToolTracesList(entry.toolTraces, theme, colors),
                  const SizedBox(height: 8),
                ],
                Text(
                  entry.text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: entry.error != null
                        ? colors.onErrorContainer
                        : colors.onSurface,
                    height: 1.4,
                  ),
                ),
                if (entry.benchmarks.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  _buildBenchmarkCard(entry.benchmarks, theme, colors),
                ],
                if (entry.proposal != null) ...[
                  const SizedBox(height: 10),
                  _buildProposalCard(
                    proposal: entry.proposal!,
                    message: entry.text,
                    index: index,
                    isLatestProposal: isLatestProposal,
                    theme: theme,
                    colors: colors,
                  ),
                ],
              ],
            ),
          ),
          if (entry.askUser != null && !entry.askUserAnswered) ...[
            const SizedBox(height: 8),
            VibeAskUserCard(
              key: ValueKey('plan-ai-ask-user-card-$index'),
              request: entry.askUser!,
              sending: _isSending,
              allowRejectQuestion: true,
              onExplainQuestion: (question) {
                showSpecAskUserExplainDialog(
                  context,
                  question: question,
                  assistantMessage: entry.text,
                  aiService: widget.aiService,
                );
              },
              onSubmit: (answers) {
                final summary = entry.askUser!.formatDisplaySummary(answers);
                _sendTurn(
                  'Voici mes choix validés :\n$summary\nApplique maintenant la vue et la mise en page correspondantes.',
                  afterAskUserReply: true,
                  answeredEntryIndex: index,
                );
              },
              onSkip: () {
                final defaults = entry.askUser!.defaultAnswers();
                final summary = entry.askUser!.formatDisplaySummary(
                  defaults,
                  usedDefaults: true,
                );
                _sendTurn(
                  'Applique directement tes recommandations par défaut :\n$summary',
                  afterAskUserReply: true,
                  answeredEntryIndex: index,
                );
              },
              onAskMore: (answers) {
                final summary = entry.askUser!.formatDisplaySummary(answers);
                _sendTurn(
                  'Premières réponses :\n$summary\nPose-moi 2 à 4 questions complémentaires pour affiner la mise en page avant d’appliquer.',
                  forceFollowUpQuestions: true,
                  answeredEntryIndex: index,
                );
              },
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildToolTracesList(
    List<VibeToolTrace> traces,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        for (final t in traces)
          Padding(
            padding: const EdgeInsets.only(bottom: 3),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  t.isError
                      ? Icons.error_outline_rounded
                      : Icons.check_circle_outline_rounded,
                  size: 13,
                  color: t.isError ? colors.error : colors.primary,
                ),
                const SizedBox(width: 5),
                Expanded(
                  child: Text(
                    '${t.name} · ${t.summary}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10.5,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          ),
      ],
    );
  }

  Widget _buildBenchmarkCard(
    List<PlanAlgorithmBenchmark> benchmarks,
    ThemeData theme,
    ColorScheme colors,
  ) {
    return Material(
      key: const ValueKey('plan-ai-benchmark-card'),
      color: colors.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(9),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
          Text(
            'Benchmark des 5 algorithmes (cliquer pour tester)',
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w700,
              color: colors.primary,
            ),
          ),
          const SizedBox(height: 6),
          for (var i = 0; i < benchmarks.length; i++)
            () {
              final b = benchmarks[i];
              final isCurrent = b.algorithm == widget.currentAlgorithm;
              return InkWell(
                key: ValueKey('plan-ai-bench-row-${b.algorithm.name}'),
                borderRadius: BorderRadius.circular(6),
                onTap: () => widget.onSelectAlgorithm(b.algorithm),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 4,
                    vertical: 3,
                  ),
                  child: Row(
                    children: [
                      Icon(
                        i == 0
                            ? Icons.emoji_events_rounded
                            : (isCurrent
                                  ? Icons.radio_button_checked_rounded
                                  : Icons.radio_button_unchecked_rounded),
                        size: 13,
                        color: i == 0
                            ? Colors.amber.shade700
                            : (isCurrent
                                  ? colors.primary
                                  : colors.onSurfaceVariant),
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          b.algorithm.shortLabel,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontWeight: (i == 0 || isCurrent)
                                ? FontWeight.w700
                                : FontWeight.w500,
                          ),
                        ),
                      ),
                      Text(
                        '${b.crossingCount} crois. · ${b.boxOverlapCount} surv. · ${b.aspectRatio.toStringAsFixed(1)}:1',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontSize: 10.5,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              );
            }(),
          ],
        ),
      ),
    );
  }

  Widget _buildProposalCard({
    required PlanAiViewProposal proposal,
    required String message,
    required int index,
    required bool isLatestProposal,
    required ThemeData theme,
    required ColorScheme colors,
  }) {
    final algo = proposal.layoutPlan?.algorithm ?? PlanLayoutAlgorithm.elkTala;
    return Container(
      key: ValueKey('plan-ai-proposal-card-$index'),
      padding: const EdgeInsets.all(9),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(9),
        border: Border.all(color: colors.primary.withValues(alpha: 0.4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.space_dashboard_rounded,
                size: 14,
                color: colors.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Disposition : ${algo.label}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              FilledButton.tonal(
                key: isLatestProposal
                    ? const ValueKey('plan-nl-apply-btn')
                    : ValueKey('plan-ai-reapply-$index'),
                style: FilledButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                ),
                onPressed: () => widget.onApplyResult(
                  PlanNlQueryResult.fromAiProposal(
                    proposal,
                    aiMessage: message,
                  ),
                ),
                child: Text(
                  _autoApplyLive && isLatestProposal
                      ? ' Appliqué · Recentrer '
                      : 'Appliquer',
                  style: const TextStyle(fontSize: 11),
                ),
              ),
            ],
          ),
          if (proposal.summaryPoints.isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(
              spacing: 4,
              runSpacing: 4,
              children: [
                for (final pt in proposal.summaryPoints.take(6))
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.primaryContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(5),
                    ),
                    child: Text(
                      pt,
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w600,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildQuickPromptsBar(ColorScheme colors) {
    const quickChips = <({String label, String prompt, VibeQuestioningLevel? lvl})>[
      (
        label: 'Questions & Audit',
        prompt:
            'Audite cette vue, compare les 5 algorithmes et pose-moi 2 à 3 questions pour affiner la mise en page.',
        lvl: VibeQuestioningLevel.balanced,
      ),
      (
        label: 'Vue COMEX 16:9',
        prompt:
            'Organise ce graphe en pavés Bento / POS 16:9 propres par affinité métier pour une présentation COMEX.',
        lvl: null,
      ),
      (
        label: 'Radial Étoile',
        prompt:
            'Dispose cette vue en anneaux concentriques (algorithme radial) autour du hub ou pivot principal.',
        lvl: null,
      ),
      (
        label: 'Clusters maillés',
        prompt:
            'Utilise l’algorithme forceOrganic pour faire ressortir les clusters fortement couplés sans chevauchement.',
        lvl: null,
      ),
    ];

    return SingleChildScrollView(
      primary: false,
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 2),
      child: Row(
        children: [
          for (final qc in quickChips)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: ActionChip(
                label: Text(qc.label, style: const TextStyle(fontSize: 11)),
                visualDensity: VisualDensity.compact,
                onPressed: _isSending
                    ? null
                    : () => _sendTurn(qc.prompt, levelOverride: qc.lvl),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildInputComposer(ThemeData theme, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 6, 10, 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(
            child: Focus(
              onKeyEvent: (_, event) {
                if (event is KeyDownEvent &&
                    event.logicalKey == LogicalKeyboardKey.enter &&
                    !HardwareKeyboard.instance.isShiftPressed) {
                  _handleSubmitInput();
                  return KeyEventResult.handled;
                }
                return KeyEventResult.ignored;
              },
              child: TextField(
                key: const ValueKey('plan-ai-chat-input'),
                controller: _inputCtrl,
                enabled: !_isSending,
                minLines: 1,
                maxLines: 3,
                style: theme.textTheme.bodySmall,
                decoration: InputDecoration(
                  hintText:
                      'Ex. Mets IAM à gauche, essaie en radial, écarte les colonnes…',
                  isDense: true,
                  contentPadding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 9,
                  ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                ),
              ),
            ),
          ),
          const SizedBox(width: 6),
          IconButton.filled(
            key: const ValueKey('plan-ai-chat-send-btn'),
            tooltip: 'Envoyer (Entrée)',
            onPressed: _isSending ? null : _handleSubmitInput,
            icon: const Icon(Icons.send_rounded, size: 17),
          ),
        ],
      ),
    );
  }
}

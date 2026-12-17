/// Widgets réutilisables affichant les quasi-doublons potentiels (Run, RG, ADR)
/// et les candidats synonymes cachés (Gouvernance Glossaire) détectés par le
/// moteur hybride ([SimilarWorkspaceItemsBanner], [HiddenSynonymCandidatesCard]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/hybrid_search_models.dart';
import '../../services/search/workspace_similarity_analyzer.dart';

/// Bandeau compact non intrusif affichant les artefacts similaires (quasi-doublons
/// potentiels) détectés par [loader]. Ne rend rien tant qu'aucun résultat n'existe.
class SimilarWorkspaceItemsBanner extends StatefulWidget {
  /// Crée un bandeau de quasi-doublons pour un artefact identifié par [itemKey].
  const SimilarWorkspaceItemsBanner({
    required this.itemKey,
    required this.title,
    required this.loader,
    this.onSelectCandidate,
    this.keyPrefix = 'similar-items',
    super.key,
  });

  /// Clé stable déclenchant un rechargement uniquement lorsque l'élément sélectionné change.
  final String itemKey;

  /// Titre affiché dans l'en-tête (ex. `Demandes similaires potentielles`).
  final String title;

  /// Chargeur asynchrone retournant les quasi-doublons détectés.
  final Future<List<WorkspaceDuplicateCandidate>> Function() loader;

  /// Callback optionnel lors d'un clic sur un candidat similaire.
  final ValueChanged<WorkspaceDuplicateCandidate>? onSelectCandidate;

  /// Préfixe des [ValueKey] pour les tests.
  final String keyPrefix;

  @override
  State<SimilarWorkspaceItemsBanner> createState() =>
      _SimilarWorkspaceItemsBannerState();
}

class _SimilarWorkspaceItemsBannerState
    extends State<SimilarWorkspaceItemsBanner> {
  List<WorkspaceDuplicateCandidate> _candidates =
      const <WorkspaceDuplicateCandidate>[];
  bool _expanded = false;
  int _loadGen = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(SimilarWorkspaceItemsBanner oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.itemKey != widget.itemKey) {
      _expanded = false;
      _load();
    }
  }

  Future<void> _load() async {
    final gen = ++_loadGen;
    try {
      final list = await widget.loader();
      if (!mounted || gen != _loadGen) return;
      setState(() => _candidates = list);
    } catch (_) {
      if (!mounted || gen != _loadGen) return;
      setState(() => _candidates = const <WorkspaceDuplicateCandidate>[]);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (_candidates.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Card(
      key: ValueKey('${widget.keyPrefix}-banner'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      color: colors.tertiaryContainer.withValues(alpha: 0.32),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(color: colors.tertiary.withValues(alpha: 0.45)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          InkWell(
            key: ValueKey('${widget.keyPrefix}-toggle'),
            borderRadius: BorderRadius.circular(10),
            onTap: () => setState(() => _expanded = !_expanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.compare_arrows_rounded,
                    size: 17,
                    color: colors.tertiary,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${widget.title} (${_candidates.length})',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ),
                  Icon(
                    _expanded
                        ? Icons.expand_less_rounded
                        : Icons.expand_more_rounded,
                    size: 18,
                    color: colors.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_expanded) ...[
            Divider(
              height: 1,
              color: colors.tertiary.withValues(alpha: 0.25),
            ),
            Padding(
              padding: const EdgeInsets.all(10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final c in _candidates)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: InkWell(
                        borderRadius: BorderRadius.circular(8),
                        onTap: widget.onSelectCandidate == null
                            ? null
                            : () => widget.onSelectCandidate!(c),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 7,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Wrap(
                                spacing: 6,
                                runSpacing: 4,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  Text(
                                    c.displayLabel,
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                  _MatchBadge(
                                    label:
                                        '${c.matchKind.label} · ${c.similarityScore.round()}%',
                                    semantic:
                                        c.matchKind != HybridMatchKind.lexical,
                                  ),
                                  if (c.locationLabel.isNotEmpty)
                                    Text(
                                      c.locationLabel,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                ],
                              ),
                              if (c.snippet.trim().isNotEmpty) ...[
                                const SizedBox(height: 3),
                                Text(
                                  c.snippet,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Carte dépliable pour la Gouvernance Glossaire affichant les candidats
/// synonymes cachés détectés par le moteur hybride et permettant de les
/// promouvoir en 1 clic vers une règle morphologique déterministe.
class HiddenSynonymCandidatesCard extends StatefulWidget {
  /// Crée la carte de découverte de synonymes cachés.
  const HiddenSynonymCandidatesCard({
    required this.onScan,
    required this.onPromoteCandidate,
    super.key,
  });

  /// Lance la détection asynchrone des candidats synonymes.
  final Future<List<HiddenSynonymCandidate>> Function() onScan;

  /// Promeut un candidat en règle morphologique déterministe.
  final Future<void> Function(HiddenSynonymCandidate candidate)
  onPromoteCandidate;

  @override
  State<HiddenSynonymCandidatesCard> createState() =>
      _HiddenSynonymCandidatesCardState();
}

class _HiddenSynonymCandidatesCardState
    extends State<HiddenSynonymCandidatesCard> {
  List<HiddenSynonymCandidate>? _candidates;
  bool _scanning = false;
  final Set<String> _promotedKeys = <String>{};

  Future<void> _runScan() async {
    if (_scanning) return;
    setState(() => _scanning = true);
    try {
      final result = await widget.onScan();
      if (!mounted) return;
      setState(() => _candidates = result);
    } finally {
      if (mounted) setState(() => _scanning = false);
    }
  }

  Future<void> _promote(HiddenSynonymCandidate candidate) async {
    final key = '${candidate.canonicalTerm}|${candidate.candidateTerm}';
    await widget.onPromoteCandidate(candidate);
    if (!mounted) return;
    setState(() => _promotedKeys.add(key));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final candidates = _candidates;

    return Card(
      key: const ValueKey('glossary-hidden-synonyms-card'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              spacing: 10,
              runSpacing: 8,
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.auto_awesome_outlined,
                      size: 18,
                      color: colors.primary,
                    ),
                    const SizedBox(width: 8),
                    Text(
                      'Découverte de synonymes cachés (Moteur hybride)',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('glossary-scan-hidden-synonyms-btn'),
                  onPressed: _scanning ? null : _runScan,
                  icon: _scanning
                      ? const SizedBox(
                          width: 14,
                          height: 14,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.hub_outlined, size: 16),
                  label: Text(
                    _scanning ? 'Analyse…' : 'Détecter les synonymes cachés',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Compare par proximité vectorielle/FTS5 votre glossaire d’entreprise '
              'avec les objets métiers, contrats DSL et Value Objects non encore couverts '
              'par une règle morphologique. Les règles bloquantes restent 100 % déterministes.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            if (candidates != null) ...[
              const SizedBox(height: 10),
              if (candidates.isEmpty)
                Text(
                  'Aucun nouveau candidat synonyme caché détecté au-dessus du seuil.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    for (final c in candidates)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 6),
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 8,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surface,
                            borderRadius: BorderRadius.circular(8),
                            border: Border.all(color: colors.outlineVariant),
                          ),
                          child: Row(
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Wrap(
                                      spacing: 6,
                                      runSpacing: 4,
                                      crossAxisAlignment:
                                          WrapCrossAlignment.center,
                                      children: [
                                        Text(
                                          '« ${c.candidateTerm} » → « ${c.canonicalTerm} »',
                                          style: theme.textTheme.labelMedium
                                              ?.copyWith(
                                                fontWeight: FontWeight.w700,
                                              ),
                                        ),
                                        _MatchBadge(
                                          label:
                                              '${c.matchKind.label} · ${c.similarityScore.round()}%',
                                          semantic:
                                              c.matchKind !=
                                              HybridMatchKind.lexical,
                                        ),
                                        Text(
                                          c.sourceLocation,
                                          style: theme.textTheme.bodySmall
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      ],
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      c.rationale,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            color: colors.onSurfaceVariant,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Builder(
                                builder: (context) {
                                  final promoted = _promotedKeys.contains(
                                    '${c.canonicalTerm}|${c.candidateTerm}',
                                  );
                                  return OutlinedButton.icon(
                                    onPressed: promoted
                                        ? null
                                        : () => _promote(c),
                                    icon: Icon(
                                      promoted
                                          ? Icons.check_rounded
                                          : Icons.add_moderator_outlined,
                                      size: 15,
                                    ),
                                    label: Text(
                                      promoted
                                          ? 'Règle ajoutée'
                                          : 'Promouvoir en règle',
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ],
        ),
      ),
    );
  }
}

class _MatchBadge extends StatelessWidget {
  const _MatchBadge({required this.label, required this.semantic});

  final String label;
  final bool semantic;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: semantic
            ? colors.primaryContainer.withValues(alpha: 0.7)
            : colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        label,
        style: Theme.of(context).textTheme.labelSmall?.copyWith(
          color: semantic ? colors.onPrimaryContainer : colors.onSurfaceVariant,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }
}

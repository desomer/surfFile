/// Panneau d'édition du Catalogue d'étapes BDD réutilisables
/// ([QaBddStepCatalogPane]) et barre de synthèse de couverture `spec-practice`
/// ([BddCoverageSummaryBar]) pour le wizard QA Gherkin.
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../models/qa/bdd_step_catalog_entry.dart';
import '../../models/qa/gherkin_feature_spec.dart';
import '../../models/qa/qa_forge_spec.dart';
import '../../models/spec_forge_project.dart';
import '../../models/spec_lexicon.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_prism_scope.dart';

/// Barre synthétique affichant la couverture `spec-practice` d'une feature
/// Gherkin (Nominal, Vide, Limite, Refus, Erreur) et le taux de réutilisation
/// du catalogue d'étapes.
class BddCoverageSummaryBar extends StatelessWidget {
  /// Crée la barre de couverture pour [feature] et [qaSpec].
  const BddCoverageSummaryBar({
    required this.feature,
    required this.qaSpec,
    super.key,
  });

  /// Feature Gherkin inspectée.
  final GherkinFeatureSpec feature;

  /// Spécification QA portant le catalogue d'étapes.
  final QaForgeSpec qaSpec;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    var nominal = 0;
    var empty = 0;
    var edge = 0;
    var refusal = 0;
    var error = 0;
    var totalSteps = 0;
    var catalogLinkedSteps = 0;

    for (final scn in feature.scenarios) {
      final tags = scn.tags.map((t) => t.toLowerCase()).toSet();
      final lowerTitle = scn.title.toLowerCase();
      if (tags.contains('@empty') || lowerTitle.contains('vide')) {
        empty++;
      } else if (tags.contains('@refusal') ||
          lowerTitle.contains('refus') ||
          lowerTitle.contains('rejet')) {
        refusal++;
      } else if (tags.contains('@error') ||
          tags.contains('@invalid') ||
          lowerTitle.contains('erreur') ||
          lowerTitle.contains('invalide')) {
        error++;
      } else if (tags.contains('@edge') ||
          tags.contains('@edge-case') ||
          lowerTitle.contains('limite') ||
          lowerTitle.contains('borne')) {
        edge++;
      } else {
        nominal++;
      }
      for (final step in scn.steps) {
        totalSteps++;
        if (step.stepCatalogId.isNotEmpty) catalogLinkedSteps++;
      }
    }

    final catalogPct = totalSteps == 0
        ? 0
        : ((catalogLinkedSteps * 100) / totalSteps).round();

    Widget badge(String label, int count, {required bool highlight}) {
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
        decoration: BoxDecoration(
          color: highlight
              ? colors.primaryContainer.withValues(alpha: 0.55)
              : colors.surfaceContainerHighest.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: highlight ? colors.primary : colors.outlineVariant,
          ),
        ),
        child: Text(
          '$label : $count',
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: highlight ? FontWeight.w700 : FontWeight.w500,
          ),
        ),
      );
    }

    return Container(
      key: ValueKey('qa-bdd-coverage-bar-${feature.id}'),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Wrap(
        spacing: 6,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            'Couverture BDD :',
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          badge('Nominal', nominal, highlight: nominal > 0),
          badge('Vide', empty, highlight: empty > 0),
          badge('Limite', edge, highlight: edge > 0),
          badge('Refus', refusal, highlight: refusal > 0),
          badge('Erreur', error, highlight: error > 0),
          if (qaSpec.stepCatalog.isNotEmpty || catalogLinkedSteps > 0)
            badge(
              'Catalogue ($catalogPct%)',
              catalogLinkedSteps,
              highlight: catalogLinkedSteps > 0,
            ),
        ],
      ),
    );
  }
}

/// Onglet complet d'édition et d'extraction automatique du Catalogue d'étapes
/// BDD (`QaForgeSpec.stepCatalog`).
class QaBddStepCatalogPane extends StatefulWidget {
  /// Crée le panneau de gestion du catalogue d'étapes BDD.
  const QaBddStepCatalogPane({
    required this.controller,
    required this.project,
    super.key,
  });

  /// Contrôleur principal de `super_spec_forge`.
  final SpecForgeController controller;

  /// Projet actif.
  final SpecForgeProject project;

  @override
  State<QaBddStepCatalogPane> createState() => _QaBddStepCatalogPaneState();
}

class _QaBddStepCatalogPaneState extends State<QaBddStepCatalogPane> {
  String _search = '';
  GherkinStepKeyword? _keywordFilter;

  Future<void> _saveCatalog(List<BddStepCatalogEntry> nextCatalog) async {
    final fresh = widget.controller.project ?? widget.project;
    await widget.controller.updateQaSpec(
      fresh.qaSpec.copyWith(stepCatalog: nextCatalog),
    );
  }

  /// Extrait et paramétrise automatiquement les étapes non liées des scénarios
  /// Gherkin existants, les ajoute au catalogue et lie chaque étape via `stepCatalogId`.
  Future<void> _extractFromScenarios(BuildContext context) async {
    final fresh = widget.controller.project ?? widget.project;
    final qa = fresh.qaSpec;
    final catalog = List<BddStepCatalogEntry>.from(qa.stepCatalog);
    var addedEntries = 0;
    var linkedSteps = 0;

    GherkinStepKeyword resolveCanonical(
      GherkinStepKeyword kw,
      GherkinStepKeyword currentPhase,
    ) => switch (kw) {
      GherkinStepKeyword.given ||
      GherkinStepKeyword.when ||
      GherkinStepKeyword.then => kw,
      GherkinStepKeyword.and || GherkinStepKeyword.but => currentPhase,
    };

    String ensureCatalogEntry(GherkinStepKeyword canonicalKw, String text) {
      for (final existing in catalog) {
        if (existing.keyword == canonicalKw && existing.matchesStepText(text)) {
          return existing.id;
        }
      }
      final derived = BddStepCatalogEntry.derivePatternFromStepText(text);
      for (final existing in catalog) {
        if (existing.keyword == canonicalKw &&
            existing.pattern.trim().toLowerCase() ==
                derived.trim().toLowerCase()) {
          return existing.id;
        }
      }
      final newId =
          'step_${canonicalKw.name}_${shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}';
      catalog.add(
        BddStepCatalogEntry(
          id: newId,
          keyword: canonicalKw,
          pattern: derived.isEmpty ? text.trim() : derived,
        ),
      );
      addedEntries++;
      return newId;
    }

    List<GherkinStep> linkSteps(List<GherkinStep> steps) {
      var phase = GherkinStepKeyword.given;
      return [
        for (final step in steps)
          () {
            phase = resolveCanonical(step.keyword, phase);
            if (step.stepCatalogId.isNotEmpty &&
                catalog.any((e) => e.id == step.stepCatalogId)) {
              return step;
            }
            final matchedId = ensureCatalogEntry(phase, step.text);
            linkedSteps++;
            return step.copyWith(stepCatalogId: matchedId);
          }(),
      ];
    }

    final nextFeatures = <GherkinFeatureSpec>[
      for (final feat in qa.features)
        feat.copyWith(
          backgroundSteps: linkSteps(feat.backgroundSteps),
          scenarios: [
            for (final scn in feat.scenarios)
              scn.copyWith(steps: linkSteps(scn.steps)),
          ],
        ),
    ];

    await widget.controller.updateQaSpec(
      qa.copyWith(stepCatalog: catalog, features: nextFeatures),
    );
    if (!context.mounted) return;
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          behavior: SnackBarBehavior.floating,
          content: Text(
            addedEntries > 0 || linkedSteps > 0
                ? '$addedEntries nouvelle(s) phrase(s) ajoutée(s) et $linkedSteps étape(s) liée(s) au catalogue.'
                : 'Toutes les étapes sont déjà liées au catalogue.',
          ),
        ),
      );
  }

  Future<void> _openEntryDialog(
    BuildContext context, {
    BddStepCatalogEntry? existing,
  }) async {
    final fresh = widget.controller.project ?? widget.project;
    var keyword = existing?.keyword ?? GherkinStepKeyword.given;
    final patternCtrl = TextEditingController(text: existing?.pattern ?? '');
    final notesCtrl = TextEditingController(text: existing?.notes ?? '');
    final selectedTermIds = Set<String>.from(
      existing?.glossaryTermIds ?? const <String>[],
    );

    final saved = await showDialog<BddStepCatalogEntry>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) {
          final previewParams = BddStepCatalogEntry(
            id: 'preview',
            keyword: keyword,
            pattern: patternCtrl.text.trim().isEmpty
                ? 'x'
                : patternCtrl.text.trim(),
          ).parameterNames;

          return AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouvelle étape du catalogue BDD'
                  : 'Modifier l’étape du catalogue',
            ),
            content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 12,
                  children: [
                    SegmentedButton<GherkinStepKeyword>(
                      segments: const [
                        ButtonSegment(
                          value: GherkinStepKeyword.given,
                          label: Text('GIVEN'),
                        ),
                        ButtonSegment(
                          value: GherkinStepKeyword.when,
                          label: Text('WHEN'),
                        ),
                        ButtonSegment(
                          value: GherkinStepKeyword.then,
                          label: Text('THEN'),
                        ),
                      ],
                      selected: <GherkinStepKeyword>{keyword},
                      onSelectionChanged: (sel) =>
                          setDialogState(() => keyword = sel.first),
                    ),
                    TextField(
                      key: const ValueKey('qa-step-catalog-pattern-input'),
                      controller: patternCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Phrase paramétrée réutilisable *',
                        hintText:
                            'Ex. la commande "{orderId}" a le statut "{status}"',
                        helperText:
                            'Placez les chaînes variables entre guillemets "{nom}" et les nombres en {montant}.',
                        border: OutlineInputBorder(),
                      ),
                      onChanged: (_) => setDialogState(() {}),
                    ),
                    if (previewParams.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          const Text('Paramètres détectés :'),
                          for (final p in previewParams)
                            Chip(
                              label: Text('{$p}'),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                    TextField(
                      controller: notesCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes (geste métier / observable)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    if (fresh.lexicon.terms.isNotEmpty) ...[
                      Text(
                        'Termes du lexique employés :',
                        style: Theme.of(ctx).textTheme.labelMedium,
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final term in fresh.lexicon.terms)
                            FilterChip(
                              label: Text(
                                term.codeTerm.isNotEmpty
                                    ? '${term.term} (${term.codeTerm})'
                                    : term.term,
                              ),
                              selected: selectedTermIds.contains(term.id),
                              onSelected: (sel) {
                                setDialogState(() {
                                  if (sel) {
                                    selectedTermIds.add(term.id);
                                  } else {
                                    selectedTermIds.remove(term.id);
                                  }
                                });
                              },
                            ),
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('qa-step-catalog-save-btn'),
                onPressed: () {
                  final pattern = patternCtrl.text.trim();
                  if (pattern.isEmpty) return;
                  Navigator.of(ctx).pop(
                    BddStepCatalogEntry(
                      id:
                          existing?.id ??
                          'step_${keyword.name}_${shortid.generate().replaceAll(RegExp(r'[^A-Za-z0-9_-]'), '')}',
                      keyword: keyword,
                      pattern: pattern,
                      glossaryTermIds: selectedTermIds.toList(growable: false),
                      consideredExistingStepIds:
                          existing?.consideredExistingStepIds ??
                          const <String>[],
                      notes: notesCtrl.text.trim(),
                    ),
                  );
                },
                child: Text(existing == null ? 'Ajouter' : 'Enregistrer'),
              ),
            ],
          );
        },
      ),
    );

    patternCtrl.dispose();
    notesCtrl.dispose();

    if (saved == null) return;
    final nextCatalog = List<BddStepCatalogEntry>.from(fresh.qaSpec.stepCatalog);
    final idx = nextCatalog.indexWhere((e) => e.id == saved.id);
    if (idx >= 0) {
      nextCatalog[idx] = saved;
    } else {
      nextCatalog.add(saved);
    }
    await _saveCatalog(nextCatalog);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final canEdit = prism.canEdit;
    final isExpert = prism.infoLevel.isExpert;
    final qa = widget.project.qaSpec;
    final lexiconById = <String, LexiconTerm>{
      for (final t in widget.project.lexicon.terms) t.id: t,
    };
    final query = _search.trim().toLowerCase();
    final filtered = qa.stepCatalog.where((entry) {
      if (_keywordFilter != null && entry.keyword != _keywordFilter) {
        return false;
      }
      if (query.isEmpty) return true;
      return entry.pattern.toLowerCase().contains(query) ||
          entry.notes.toLowerCase().contains(query) ||
          entry.id.toLowerCase().contains(query);
    }).toList(growable: false);

    return ListView(
      key: const ValueKey('qa-step-catalog-pane'),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 8,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Catalogue d’étapes BDD réutilisables (${qa.stepCatalog.length})',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Chaque phrase d’étape est liée au code une seule fois puis réutilisée mot pour mot.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (canEdit)
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  OutlinedButton.icon(
                    key: const ValueKey('qa-step-catalog-extract-btn'),
                    onPressed: qa.features.isEmpty
                        ? null
                        : () => _extractFromScenarios(context),
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 17),
                    label: const Text('Extraire depuis les scénarios'),
                  ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('qa-step-catalog-add-btn'),
                    onPressed: () => _openEntryDialog(context),
                    icon: const Icon(Icons.add_rounded, size: 18),
                    label: const Text('Nouvelle étape'),
                  ),
                ],
              ),
          ],
        ),
        const SizedBox(height: 12),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SizedBox(
              width: 280,
              child: TextField(
                decoration: const InputDecoration(
                  prefixIcon: Icon(Icons.search_rounded, size: 18),
                  hintText: 'Filtrer le catalogue d’étapes…',
                  isDense: true,
                  border: OutlineInputBorder(),
                ),
                onChanged: (v) => setState(() => _search = v),
              ),
            ),
            ChoiceChip(
              label: const Text('Tous'),
              selected: _keywordFilter == null,
              onSelected: (_) => setState(() => _keywordFilter = null),
            ),
            for (final kw in const [
              GherkinStepKeyword.given,
              GherkinStepKeyword.when,
              GherkinStepKeyword.then,
            ])
              ChoiceChip(
                label: Text(kw.name.toUpperCase()),
                selected: _keywordFilter == kw,
                onSelected: (_) => setState(() => _keywordFilter = kw),
              ),
          ],
        ),
        const SizedBox(height: 12),
        if (filtered.isEmpty)
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Text(
              qa.stepCatalog.isEmpty
                  ? 'Aucune étape dans le catalogue. Cliquez sur « Extraire depuis les scénarios » ou « Nouvelle étape ».'
                  : 'Aucune étape ne correspond au filtre courant.',
              textAlign: TextAlign.center,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          )
        else
          for (final entry in filtered) ...[
            Card(
              key: ValueKey('qa-step-catalog-card-${entry.id}'),
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 8),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(10),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Row(
                      children: [
                        Chip(
                          label: Text(entry.keyword.name.toUpperCase()),
                          visualDensity: VisualDensity.compact,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: SelectableText(
                            entry.pattern,
                            style: theme.textTheme.bodyMedium?.copyWith(
                              fontFamily: 'monospace',
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Chip(
                          label: Text(
                            'Utilisée ${qa.usageCountForStepCatalog(entry)}×',
                          ),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (canEdit) ...[
                          IconButton(
                            tooltip: 'Modifier',
                            icon: const Icon(Icons.edit_outlined, size: 18),
                            onPressed: () =>
                                _openEntryDialog(context, existing: entry),
                          ),
                          IconButton(
                            tooltip: 'Supprimer',
                            icon: Icon(
                              Icons.delete_outline_rounded,
                              size: 18,
                              color: colors.error,
                            ),
                            onPressed: () async {
                              final next = qa.stepCatalog
                                  .where((e) => e.id != entry.id)
                                  .toList();
                              await _saveCatalog(next);
                            },
                          ),
                        ],
                      ],
                    ),
                    if (isExpert)
                      Text(
                        'id: ${entry.id}',
                        key: ValueKey('qa-step-catalog-expert-id-${entry.id}'),
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    if (entry.notes.isNotEmpty)
                      Text(
                        entry.notes,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    if (entry.glossaryTermIds.isNotEmpty)
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          for (final tid in entry.glossaryTermIds)
                            Chip(
                              label: Text(
                                lexiconById[tid] != null
                                    ? '${lexiconById[tid]!.term}'
                                          '${lexiconById[tid]!.codeTerm.isNotEmpty ? ' (${lexiconById[tid]!.codeTerm})' : ''}'
                                    : tid,
                              ),
                              visualDensity: VisualDensity.compact,
                            ),
                        ],
                      ),
                  ],
                ),
              ),
            ),
          ],
      ],
    );
  }
}

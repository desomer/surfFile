/// Contrôle affiché avant un import Reverse Spec : validation, preuves
/// vérifiées dans le code et effets de l'import
/// ([ReverseSpecImportReportPanel]).
library;

import 'dart:async';
import 'dart:isolate';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show ApplicationSelectorDialog, DirectoryPickerCallback;

import '../../models/reverse_spec_bundle.dart';
import '../../models/spec_forge_project.dart';
import '../../services/reverse_consistency_analyzer.dart';
import '../../services/reverse_evidence_verifier.dart';
import '../../services/reverse_spec_bundle_validator.dart';
import '../../services/reverse_spec_feature_merger.dart';
import '../../services/reverse_spec_import_preview.dart';
import '../../services/reverse_spec_project_importer.dart';
import 'reverse_rule_arbitration_dialog.dart';

/// Panneau « Contrôle avant import » de l'étape 3 du wizard Reverse Spec.
class ReverseSpecImportReportPanel extends StatefulWidget {
  /// Crée le panneau pour l'import décrit par [plan] et [options].
  const ReverseSpecImportReportPanel({
    required this.bundle,
    required this.plan,
    required this.options,
    this.existingProject,
    this.pickDirectory,
    this.onErrorsCountChanged,
    this.onOptionsChanged,
    super.key,
  });

  /// Audit à importer.
  final ReverseSpecBundle bundle;

  /// Plan d'import courant.
  final ReverseSpecImportPlan plan;

  /// Options d'import courantes.
  final ReverseSpecImportOptions options;

  /// Projet enrichi, ou `null` pour un nouveau projet.
  final SpecForgeProject? existingProject;

  /// Sélecteur natif de dossier (injectable en test).
  final DirectoryPickerCallback? pickDirectory;

  /// Appelée avec le nombre d'erreurs bloquantes de la validation.
  final ValueChanged<int>? onErrorsCountChanged;

  /// Appelée quand l'utilisateur arbitre des règles divergentes ; `null`
  /// masque l'arbitrage.
  final ValueChanged<ReverseSpecImportOptions>? onOptionsChanged;

  @override
  State<ReverseSpecImportReportPanel> createState() =>
      _ReverseSpecImportReportPanelState();
}

class _ReverseSpecImportReportPanelState
    extends State<ReverseSpecImportReportPanel> {
  ReverseSpecValidationReport? _validation;
  ReverseSpecImportPreview? _preview;
  List<ReverseInconsistency> _inconsistencies = const <ReverseInconsistency>[];
  String? _previewError;
  ReverseEvidenceReport? _evidence;
  String? _evidenceError;
  String _repositoryDirectory = '';
  bool _copied = false;
  Timer? _debounce;
  int _previewRun = 0;
  int _evidenceRun = 0;

  @override
  void initState() {
    super.initState();
    _debounce = Timer(Duration.zero, _refresh);
    _checkEvidence();
  }

  @override
  void didUpdateWidget(ReverseSpecImportReportPanel oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.bundle, widget.bundle)) {
      _repositoryDirectory = '';
      _checkEvidence();
    }
    if (!identical(oldWidget.bundle, widget.bundle) ||
        !identical(oldWidget.plan, widget.plan) ||
        !identical(oldWidget.options, widget.options) ||
        !identical(oldWidget.existingProject, widget.existingProject)) {
      // L'aperçu affiché ne correspond plus : attendre la fin de la saisie.
      _previewRun++;
      _debounce?.cancel();
      _debounce = Timer(const Duration(milliseconds: 500), _refresh);
    }
  }

  @override
  void dispose() {
    _debounce?.cancel();
    super.dispose();
  }

  static Future<ReverseSpecImportPreview> _simulateInIsolate({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecImportOptions options,
    required SpecForgeProject? existingProject,
  }) => Isolate.run(
    () => ReverseSpecImportPreview.simulate(
      bundle: bundle,
      plan: plan,
      options: options,
      existingProject: existingProject,
    ),
  );

  Future<void> _refresh() async {
    final run = ++_previewRun;
    final validation = ReverseSpecBundleValidator.validate(
      widget.bundle,
      selectedBoundedContextIds: widget.plan.selectedBoundedContextIds.toSet(),
    );
    final backend = widget.bundle.backend;
    final inconsistencies = backend == null
        ? const <ReverseInconsistency>[]
        : ReverseConsistencyAnalyzer.compare(widget.bundle, backend);
    setState(() {
      _validation = validation;
      _inconsistencies = inconsistencies;
      _preview = null;
      _previewError = null;
      _copied = false;
    });
    widget.onErrorsCountChanged?.call(validation.errors.length);
    ReverseSpecImportPreview? preview;
    String? error;
    try {
      preview = widget.plan.totalFeaturesCount >= 3
          ? await _simulateInIsolate(
              bundle: widget.bundle,
              plan: widget.plan,
              options: widget.options,
              existingProject: widget.existingProject,
            )
          : ReverseSpecImportPreview.simulate(
              bundle: widget.bundle,
              plan: widget.plan,
              options: widget.options,
              existingProject: widget.existingProject,
            );
    } on Object catch (e) {
      error = e is FormatException ? e.message : '$e';
    }
    if (!mounted || run != _previewRun) return;
    setState(() {
      _preview = preview;
      _previewError = error;
    });
  }

  Future<void> _checkEvidence() async {
    final run = ++_evidenceRun;
    _evidence = null;
    _evidenceError = null;
    ReverseEvidenceReport? report;
    String? error;
    try {
      report = await ReverseEvidenceVerifier.verifySpec(
        widget.bundle,
        repositoryDirectory: _repositoryDirectory,
      );
    } on Object catch (e) {
      error = e is FormatException ? e.message : '$e';
    }
    if (!mounted || run != _evidenceRun) return;
    setState(() {
      _evidence = report;
      _evidenceError = error;
      _copied = false;
    });
  }

  Future<void> _chooseRepository() async {
    final picker =
        widget.pickDirectory ?? ApplicationSelectorDialog.pickDirectoryNative;
    final picked = await picker(
      _repositoryDirectory.isEmpty ? null : _repositoryDirectory,
    );
    if (!mounted || picked == null || picked.trim().isEmpty) return;
    setState(() {
      _repositoryDirectory = picked.trim();
      _checkEvidence();
    });
  }

  Future<void> _arbitrate(List<ReverseSpecRuleDivergence> divergences) async {
    final accepted = await showReverseRuleArbitrationDialog(
      context,
      divergences: divergences,
    );
    if (accepted == null || !mounted) return;
    widget.onOptionsChanged?.call(
      widget.options.copyWith(acceptedAuditRuleKeys: accepted),
    );
  }

  Future<void> _copyReport() async {
    try {
      await Clipboard.setData(
        ClipboardData(
          text: buildReverseSpecCorrectionReport(
            widget.bundle,
            validation: _validation,
            evidence: _evidence,
            inconsistencies: _inconsistencies,
          ),
        ),
      );
      if (mounted) setState(() => _copied = true);
    } on PlatformException catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text('Copie impossible : ${error.message ?? error.code}'),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final validation = _validation;
    final evidence = _evidence;
    final errors = validation?.errors ?? const <ReverseSpecValidationIssue>[];
    final warnings =
        validation?.warnings ?? const <ReverseSpecValidationIssue>[];
    final evidenceIssues = evidence?.issues ?? const <ReverseEvidenceIssue>[];
    final hasIssues =
        errors.isNotEmpty ||
        warnings.isNotEmpty ||
        evidenceIssues.isNotEmpty ||
        _inconsistencies.isNotEmpty;

    return Container(
      key: const ValueKey('reverse-spec-import-report'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: errors.isNotEmpty ? colors.error : colors.outlineVariant,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 12,
            runSpacing: 8,
            children: [
              Text(
                'Contrôle avant import',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (hasIssues)
                TextButton.icon(
                  key: const ValueKey('reverse-spec-report-copy'),
                  onPressed: _copyReport,
                  icon: Icon(
                    _copied ? Icons.check_rounded : Icons.copy_rounded,
                    size: 16,
                  ),
                  label: Text(
                    _copied
                        ? 'Rapport copié'
                        : 'Copier pour correction par l’IA',
                  ),
                ),
            ],
          ),
          if (validation == null)
            const Text('Validation en cours…')
          else ...[
            _ReportSection(
              id: 'errors',
              icon: errors.isEmpty
                  ? Icons.check_circle_outline_rounded
                  : Icons.error_outline_rounded,
              color: errors.isEmpty ? colors.primary : colors.error,
              title: errors.isEmpty
                  ? 'Aucune erreur bloquante'
                  : '${errors.length} erreur(s) bloquante(s) : des données seraient perdues ou mal rattachées',
              lines: [for (final e in errors) '${e.path} : ${e.message}'],
              initiallyExpanded: errors.isNotEmpty,
            ),
            if (warnings.isNotEmpty)
              _ReportSection(
                id: 'warnings',
                icon: Icons.warning_amber_rounded,
                color: colors.tertiary,
                title: '${warnings.length} avertissement(s)',
                lines: [for (final w in warnings) '${w.path} : ${w.message}'],
              ),
          ],
          _buildEvidence(colors),
          if (_inconsistencies.isNotEmpty)
            _ReportSection(
              id: 'inconsistencies',
              icon: Icons.difference_outlined,
              color: colors.tertiary,
              title:
                  '${_inconsistencies.length} écart(s) avec l’audit Backend, à vérifier dans le code',
              lines: [
                for (final i in _inconsistencies)
                  '${i.subject} — ${i.kind.label} : ${i.message}',
              ],
            ),
          ..._buildPreview(colors),
        ],
      ),
    );
  }

  Widget _buildEvidence(ColorScheme colors) {
    final evidence = _evidence;
    final error = _evidenceError;
    final chooseButton = Align(
      alignment: Alignment.centerLeft,
      child: TextButton.icon(
        key: const ValueKey('reverse-spec-report-pick-repository'),
        onPressed: _chooseRepository,
        icon: const Icon(Icons.folder_open_outlined, size: 16),
        label: const Text('Choisir le dossier du code source'),
      ),
    );
    if (evidence == null && error == null) {
      return const Text('Vérification des preuves dans le code…');
    }
    if (evidence == null || !evidence.checked) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _ReportSection(
            id: 'evidence',
            icon: Icons.help_outline_rounded,
            color: colors.tertiary,
            title: evidence?.total == 0
                ? 'Aucune preuve citée par l’audit'
                : 'Preuves non vérifiées : code source introuvable',
            lines: [?error],
            initiallyExpanded: error != null,
          ),
          if (evidence?.total != 0) chooseButton,
        ],
      );
    }
    final allFound = evidence.issues.isEmpty;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _ReportSection(
          id: 'evidence',
          icon: allFound
              ? Icons.fact_check_outlined
              : Icons.find_in_page_outlined,
          color: allFound ? colors.primary : colors.tertiary,
          title:
              '${evidence.verified}/${evidence.total} preuve(s) retrouvée(s) dans ${evidence.repositoryDirectory}',
          lines: [
            for (final issue in evidence.issues)
              '${issue.problem.label} — ${issue.message}'
                  '${issue.usedBy.isEmpty ? '' : ' Utilisée par : ${issue.usedBy.join(', ')}.'}',
          ],
        ),
        if (!allFound) chooseButton,
      ],
    );
  }

  List<Widget> _buildPreview(ColorScheme colors) {
    final preview = _preview;
    if (_previewError case final error?) {
      return [
        _ReportSection(
          id: 'preview-error',
          icon: Icons.error_outline_rounded,
          color: colors.error,
          title: 'Aperçu de l’import impossible',
          lines: [error],
          initiallyExpanded: true,
        ),
      ];
    }
    if (preview == null) return const [Text('Simulation de l’import…')];
    final stats = preview.stats;
    final added = preview.objectChanges.where((c) => c.isNew).toList();
    final enriched = preview.objectChanges.where((c) => !c.isNew).toList();
    Widget section(
      String id,
      IconData icon,
      String title,
      List<String> lines, {
      Color? color,
    }) => _ReportSection(
      id: id,
      icon: icon,
      color: color ?? colors.onSurfaceVariant,
      title: title,
      lines: lines,
    );
    return [
      Text(
        '${stats.featuresCount - stats.mergedFeaturesCount} feature(s) ajoutée(s), '
        '${stats.mergedFeaturesCount} complétée(s), '
        '${stats.businessRulesCount} règle(s) et '
        '${stats.gherkinScenariosCount} scénario(s) BDD dans l’audit.'
        '${stats.tddExistingCasesCount + stats.tddMissingCasesCount == 0 ? '' : ' Tests unitaires : ${stats.tddExistingCasesCount} existant(s), ${stats.tddMissingCasesCount} à écrire.'}'
        '${stats.qaFixturesSkippedCount == 0 ? '' : ' ${stats.qaFixturesSkippedCount} jeu(x) d’essai partiel(s) non repris : limite de ${ReverseSpecProjectImporter.maxScenarioFixturesPerFeature} par feature.'}',
        key: const ValueKey('reverse-spec-report-summary'),
      ),
      if (added.isNotEmpty)
        section(
          'added',
          Icons.add_box_outlined,
          '${added.length} objet(s) métier ajouté(s)',
          [
            for (final c in added)
              '${c.object} (${c.technicalName}) · ${c.feature} · ${c.summary}',
          ],
        ),
      if (enriched.isNotEmpty)
        section(
          'enriched',
          Icons.auto_fix_high_outlined,
          '${enriched.length} objet(s) métier complété(s)',
          [
            for (final c in enriched)
              '${c.object} (${c.technicalName}) · ${c.feature}${c.summary.isEmpty ? '' : ' · ${c.summary}'}',
          ],
        ),
      if (stats.foldedObjects.isNotEmpty)
        section(
          'folded',
          Icons.account_tree_outlined,
          '${stats.foldedObjects.length} objet(s) intégré(s) à leur parent',
          [
            for (final entry in stats.foldedObjects.entries)
              '${entry.key} → ${entry.value}',
          ],
        ),
      if (stats.keptFoldableObjects.isNotEmpty)
        section(
          'kept',
          Icons.push_pin_outlined,
          '${stats.keptFoldableObjects.length} objet(s) laissé(s) nommé(s)',
          [
            for (final entry in stats.keptFoldableObjects.entries)
              '${entry.key} : ${entry.value}',
          ],
        ),
      if (stats.ruleDivergences.isNotEmpty) ...[
        section(
          'divergent',
          Icons.compare_arrows_rounded,
          '${stats.ruleDivergences.length} règle(s) décrite(s) autrement par l’audit : '
              '${stats.divergentRuleCodes.length} gardée(s), '
              '${stats.ruleDivergences.where((d) => d.accepted).length} remplacée(s)',
          [
            for (final d in stats.ruleDivergences)
              '${d.current.code} : ${d.accepted ? 'version de l’audit' : 'votre version'} — ${d.accepted ? d.audited.title : d.current.title}',
          ],
          color: colors.tertiary,
        ),
        if (widget.onOptionsChanged != null)
          Align(
            alignment: Alignment.centerLeft,
            child: TextButton.icon(
              key: const ValueKey('reverse-spec-report-arbitrate'),
              onPressed: () => _arbitrate(stats.ruleDivergences),
              icon: const Icon(Icons.rule_rounded, size: 16),
              label: const Text('Comparer et choisir'),
            ),
          ),
      ],
      if (stats.keptDifferences.isNotEmpty)
        section(
          'kept-differences',
          Icons.difference_outlined,
          '${stats.keptDifferences.length} valeur(s) de l’audit non appliquée(s) : le projet en contient déjà une autre',
          [
            for (final d in stats.keptDifferences)
              '${d.artifactName} — ${d.field} : ${d.auditValue}',
          ],
        ),
      if (stats.absentFromAudit.isNotEmpty)
        section(
          'absent',
          Icons.link_off_rounded,
          '${stats.absentFromAudit.values.fold<int>(0, (sum, l) => sum + l.length)} élément(s) absent(s) du dernier audit : conservé(s), à vérifier',
          [
            for (final entry in const {
              'features': 'Feature',
              'objects': 'Objet',
              'rules': 'Règle',
            }.entries)
              for (final name
                  in stats.absentFromAudit[entry.key] ?? const <String>[])
                '${entry.value} — $name',
          ],
          color: colors.tertiary,
        ),
    ];
  }
}

/// Ligne de synthèse, dépliable si elle a des détails.
class _ReportSection extends StatelessWidget {
  const _ReportSection({
    required this.id,
    required this.icon,
    required this.color,
    required this.title,
    required this.lines,
    this.initiallyExpanded = false,
  });

  final String id;
  final IconData icon;
  final Color color;
  final String title;
  final List<String> lines;
  final bool initiallyExpanded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final heading = Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 8,
      children: [
        Icon(icon, size: 18, color: color),
        Expanded(child: Text(title, style: theme.textTheme.bodyMedium)),
      ],
    );
    if (lines.isEmpty) {
      return Padding(
        key: ValueKey('reverse-spec-report-$id'),
        padding: const EdgeInsets.symmetric(vertical: 4),
        child: heading,
      );
    }
    return ExpansionTile(
      key: ValueKey('reverse-spec-report-$id'),
      dense: true,
      tilePadding: EdgeInsets.zero,
      initiallyExpanded: initiallyExpanded,
      title: heading,
      children: [
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 240),
          child: ListView.builder(
            shrinkWrap: true,
            primary: false,
            itemCount: lines.length,
            itemBuilder: (context, index) => Padding(
              padding: const EdgeInsets.only(left: 26, bottom: 6, right: 8),
              child: SelectableText(
                lines[index],
                style: theme.textTheme.bodySmall,
              ),
            ),
          ),
        ),
      ],
    );
  }
}

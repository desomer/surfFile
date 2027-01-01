/// Règles de gestion d'une fiche modèle/contrat dans Concevoir › Modèles et contrats
/// (première section de l'onglet « Utilisé par » et onglet « RG » de la couche Domain) :
/// consultation, filtrage, création/édition des règles de gestion (`RG-xxx`)
/// du contrat, synchronisation depuis la Spec et vers les invariants de la
/// couche Domain ([ContractBusinessRulesTab]).
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:markdown_widget/markdown_widget.dart' as mdw;
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/business_object_spec.dart';
import '../../models/business_rule_spec.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_layer_spec.dart';
import '../../models/spec_initiative.dart';
import '../../models/spec_origin_baseline.dart';
import '../../services/spec_design_promoter.dart';
import '../../services/spec_forge_controller.dart';
import '../workspace/business_rule_detail_dialog.dart';

/// Onglet de gestion des règles de gestion (`RG-xxx`) d'un modèle ou contrat
/// côté Design ([ContractEntryView]).
class ContractBusinessRulesTab extends StatefulWidget {
  /// Crée l'onglet « RG » connecté au [controller] pour [entry] dans [domainId].
  const ContractBusinessRulesTab({
    required this.controller,
    required this.domainId,
    required this.document,
    required this.entry,
    required this.object,
    this.showSyncToDomainButton = true,
    this.subtitle,
    this.embedded = false,
    super.key,
  });

  /// Contrôleur principal persistant le catalogue de domaines.
  final SpecForgeController controller;

  /// Identifiant du domaine propriétaire du contrat.
  final String domainId;

  /// Document [DomainContracts] courant.
  final DomainContracts document;

  /// Entrée DSL ciblée.
  final JsonNode entry;

  /// Objet métier associé à [entry].
  final BusinessObjectSpec object;

  /// Affiche le bouton « Sync → Couche Domain » (masqué dans la vue Couche Domain).
  final bool showSyncToDomainButton;

  /// Sous-titre explicatif optionnel affiché sous l'en-tête.
  final String? subtitle;

  /// Affiche toutes les règles à la suite, sans défilement propre, pour les
  /// insérer dans une page qui défile déjà.
  final bool embedded;

  @override
  State<ContractBusinessRulesTab> createState() =>
      _ContractBusinessRulesTabState();
}

class _ContractBusinessRulesTabState extends State<ContractBusinessRulesTab> {
  final TextEditingController _filterCtrl = TextEditingController();
  String _query = '';
  BusinessRuleCategory? _categoryFilter;
  bool _activeOnly = false;

  @override
  void dispose() {
    _filterCtrl.dispose();
    super.dispose();
  }

  List<BusinessRuleSpec> get _designRules =>
      widget.document.businessRulesFor(widget.entry);

  ({
    SpecFeatureSpec? sourceFeature,
    BusinessObjectSpec? specObject,
    List<BusinessRuleSpec> linkedRules,
  })
  _resolveSpecContext() {
    final project = widget.controller.project;
    if (project == null) {
      return (
        sourceFeature: null,
        specObject: null,
        linkedRules: const <BusinessRuleSpec>[],
      );
    }

    final origin = widget.document.details[widget.entry.id]?.specOrigin;
    final techLower = DomainContracts.technicalNameOf(
      widget.entry,
    ).trim().toLowerCase();

    SpecFeatureSpec? sourceFeature;
    BusinessObjectSpec? specObj;

    if (origin != null && origin.projectId == project.id) {
      final preferred = origin.featureId.isNotEmpty
          ? project.featureById(origin.featureId)
          : project.activeFeature;
      if (preferred != null) {
        specObj = preferred.businessObjects
            .where((o) => o.id == origin.specObjectId)
            .firstOrNull;
        if (specObj != null) sourceFeature = preferred;
      }
      if (specObj == null) {
        for (final feat in project.allFeatures) {
          final hit = feat.businessObjects
              .where((o) => o.id == origin.specObjectId)
              .firstOrNull;
          if (hit != null) {
            specObj = hit;
            sourceFeature = feat;
            break;
          }
        }
      }
    }

    if (specObj == null) {
      final fallback = project.businessObjects
          .where((o) => o.technicalName.toLowerCase() == techLower)
          .firstOrNull;
      if (fallback != null) {
        specObj = fallback;
        sourceFeature = project.activeFeature;
      }
    }

    if (specObj == null) {
      return (
        sourceFeature: null,
        specObject: null,
        linkedRules: const <BusinessRuleSpec>[],
      );
    }

    final pool = (sourceFeature ?? project.activeFeature).businessRules;
    final linked = <BusinessRuleSpec>[
      for (final rule in pool)
        if (SpecDesignPromoter.isRuleLinkedToSpecObject(rule, specObj)) rule,
    ];
    return (
      sourceFeature: sourceFeature ?? project.activeFeature,
      specObject: specObj,
      linkedRules: linked,
    );
  }

  List<BusinessRuleSpec> _pendingSpecUpdates(
    List<BusinessRuleSpec> specLinkedRules,
    List<BusinessRuleSpec> designRules,
  ) {
    if (specLinkedRules.isEmpty) return const <BusinessRuleSpec>[];
    final designById = {for (final r in designRules) r.id: r};
    final designByCodeLower = {
      for (final r in designRules)
        if (r.code.trim().isNotEmpty) r.code.trim().toLowerCase(): r,
    };
    final pending = <BusinessRuleSpec>[];
    for (final specRule in specLinkedRules) {
      final codeLower = specRule.code.trim().toLowerCase();
      final match =
          designById[specRule.id] ??
          (codeLower.isEmpty ? null : designByCodeLower[codeLower]);
      if (match == null) {
        pending.add(specRule);
      } else {
        final specFp = SpecOriginBaseline.computeRuleFingerprint(specRule);
        final designFp = SpecOriginBaseline.computeRuleFingerprint(match);
        if (specFp != designFp) {
          pending.add(specRule);
        }
      }
    }
    return pending;
  }

  Future<void> _saveRules(List<BusinessRuleSpec> next) async {
    try {
      await widget.controller.updateDomainModelBusinessRules(
        widget.domainId,
        widget.entry.id,
        next,
      );
    } on Object catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(content: Text(e is FormatException ? e.message : '$e')),
      );
    }
  }

  Future<void> _syncFromSpec(
    List<BusinessRuleSpec> specLinkedRules,
    List<BusinessRuleSpec> allFeatureRules,
  ) async {
    final merged = SpecDesignPromoter.mergeLinkedRulesIntoContractRules(
      existingRules: _designRules,
      linkedRules: specLinkedRules,
      allProjectRules: allFeatureRules,
    );
    if (listEquals(merged, _designRules)) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Les règles du modèle sont déjà synchronisées avec la Spec.'),
          ),
        );
      }
      return;
    }
    await _saveRules(merged);
    if (mounted) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            '${specLinkedRules.length} règle(s) synchronisée(s) depuis la Spec.',
          ),
        ),
      );
    }
  }

  Future<void> _syncToDomainLayer() async {
    final currentLayer = widget.document.domainLayerFor(widget.entry);
    final nextLayer = SpecDesignPromoter.syncRulesIntoDomainLayer(
      currentLayer: currentLayer,
      specObject: widget.object,
      linkedRules: _designRules,
    );
    if (nextLayer == currentLayer) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(context)?.showSnackBar(
          const SnackBar(
            content: Text('Les invariants de la Couche Domain sont déjà à jour.'),
          ),
        );
      }
      return;
    }
    await widget.controller.updateDomainModelLayer(
      widget.domainId,
      widget.entry.id,
      nextLayer,
    );
    if (mounted) {
      final activeCount = _designRules.where((r) => r.active).length;
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            '$activeCount règle(s) active(s) synchronisée(s) vers les invariants de la Couche Domain.',
          ),
        ),
      );
    }
  }

  String _nextRuleCode(List<BusinessRuleSpec> existing) {
    var maxNum = 0;
    final pattern = RegExp(r'^RG-(\d+)$', caseSensitive: false);
    for (final rule in existing) {
      final match = pattern.firstMatch(rule.code.trim());
      if (match != null) {
        final n = int.tryParse(match.group(1)!) ?? 0;
        if (n > maxNum) maxNum = n;
      }
    }
    final next = math.max(maxNum + 1, existing.length + 1);
    return 'RG-${next.toString().padLeft(3, '0')}';
  }

  Future<void> _editRuleDialog({BusinessRuleSpec? existing}) async {
    final rules = _designRules;
    final nextCode = _nextRuleCode(rules);
    final rule = await showDialog<BusinessRuleSpec>(
      context: context,
      builder: (_) => _ContractRuleEditDialog(
        entryId: widget.entry.id,
        entryName: widget.entry.name,
        object: widget.object,
        nextCode: nextCode,
        existing: existing,
      ),
    );
    if (rule == null || !mounted) return;

    final nextList = existing == null
        ? <BusinessRuleSpec>[...rules, rule]
        : <BusinessRuleSpec>[
            for (final r in rules)
              if (r.id == existing.id) rule else r,
          ];
    await _saveRules(nextList);
  }

  Future<void> _openRuleDetail(BusinessRuleSpec rule) async {
    if (widget.controller.businessRuleById(rule.id) != null) {
      await showBusinessRuleDetailDialog(
        context,
        controller: widget.controller,
        ruleId: rule.id,
      );
      return;
    }
    final nextMarkdown = await showDialog<String>(
      context: context,
      builder: (_) => _DesignRuleDetailDialog(rule: rule),
    );
    if (nextMarkdown == null || !mounted || nextMarkdown == rule.detailedSpec) {
      return;
    }
    final nextList = <BusinessRuleSpec>[
      for (final r in _designRules)
        if (r.id == rule.id) r.copyWith(detailedSpec: nextMarkdown) else r,
    ];
    await _saveRules(nextList);
  }

  Future<void> _toggleActive(BusinessRuleSpec rule) async {
    final nextList = <BusinessRuleSpec>[
      for (final r in _designRules)
        if (r.id == rule.id) r.copyWith(active: !r.active) else r,
    ];
    await _saveRules(nextList);
  }

  Future<void> _deleteRule(BusinessRuleSpec rule) async {
    final nextList = <BusinessRuleSpec>[
      for (final r in _designRules)
        if (r.id != rule.id) r,
    ];
    await _saveRules(nextList);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final designRules = _designRules;
    final specContext = _resolveSpecContext();
    final pendingSpec = _pendingSpecUpdates(
      specContext.linkedRules,
      designRules,
    );
    final queryLower = _query.trim().toLowerCase();

    final filtered = designRules.where((rule) {
      if (_categoryFilter != null && rule.category != _categoryFilter) {
        return false;
      }
      if (_activeOnly && !rule.active) return false;
      if (queryLower.isEmpty) return true;
      return rule.code.toLowerCase().contains(queryLower) ||
          rule.title.toLowerCase().contains(queryLower) ||
          rule.description.toLowerCase().contains(queryLower) ||
          rule.trigger.toLowerCase().contains(queryLower) ||
          rule.condition.toLowerCase().contains(queryLower) ||
          rule.effect.toLowerCase().contains(queryLower) ||
          rule.targetAttributes.any(
            (a) => a.toLowerCase().contains(queryLower),
          );
    }).toList();

    final isDomainLayerEligible = HexagonalDomainLayerSpec.isEligibleType(
      widget.entry.type,
    );
    final hasActiveRules = designRules.any((r) => r.active);
    final emptyState = Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      designRules.isEmpty
                          ? 'Aucune règle de gestion définie pour ${widget.entry.name}.\n'
                                'Ajoutez une règle manuellement, demandez à l’assistant IA à gauche\n'
                                'ou importez les règles liées depuis la Spec.'
                          : 'Aucune règle de gestion ne correspond aux filtres sélectionnés.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                );
    Widget ruleCard(BusinessRuleSpec rule) => _ContractRuleCard(
                    rule: rule,
                    onToggleActive: () => unawaited(
                      _toggleActive(rule),
                    ),
                    onOpenDetail: () => unawaited(
                      _openRuleDetail(rule),
                    ),
                    onEdit: () => unawaited(
                      _editRuleDialog(existing: rule),
                    ),
                    onDelete: () => unawaited(_deleteRule(rule)),
                  );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 2,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 8,
                    children: [
                      Icon(
                        Icons.gavel_rounded,
                        size: 18,
                        color: colors.primary,
                      ),
                      Text(
                        'Règles de gestion (${filtered.length}/${designRules.length})',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  if (widget.subtitle != null &&
                      widget.subtitle!.trim().isNotEmpty)
                    Text(
                      widget.subtitle!,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  if (specContext.linkedRules.isNotEmpty)
                    OutlinedButton.icon(
                      key: const ValueKey('contract-model-rg-sync-spec-btn'),
                      onPressed: () => unawaited(
                        _syncFromSpec(
                          specContext.linkedRules,
                          specContext.sourceFeature?.businessRules ??
                              const <BusinessRuleSpec>[],
                        ),
                      ),
                      icon: const Icon(Icons.sync_rounded, size: 16),
                      label: Text(
                        pendingSpec.isNotEmpty
                            ? 'Synchroniser Spec (${pendingSpec.length})'
                            : 'Synchroniser Spec',
                      ),
                    ),
                  if (widget.showSyncToDomainButton &&
                      isDomainLayerEligible &&
                      hasActiveRules)
                    OutlinedButton.icon(
                      key: const ValueKey('contract-model-rg-sync-domain-btn'),
                      onPressed: () => unawaited(_syncToDomainLayer()),
                      icon: const Icon(Icons.hexagon_outlined, size: 16),
                      label: const Text('Sync → Couche Domain'),
                    ),
                  FilledButton.tonalIcon(
                    key: const ValueKey('contract-model-rg-add-btn'),
                    onPressed: () => unawaited(_editRuleDialog()),
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('Nouvelle règle'),
                  ),
                ],
              ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SizedBox(
                width: 240,
                child: TextField(
                  key: const ValueKey('contract-model-rg-filter-field'),
                  controller: _filterCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  style: theme.textTheme.bodySmall,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                    prefixIcon: const Icon(Icons.search_rounded, size: 16),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            key: const ValueKey(
                              'contract-model-rg-filter-clear',
                            ),
                            tooltip: 'Effacer le filtre',
                            iconSize: 16,
                            onPressed: () {
                              _filterCtrl.clear();
                              setState(() => _query = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                    hintText: 'Filtrer code, titre, clause, attribut…',
                    border: const OutlineInputBorder(),
                  ),
                ),
              ),
              FilterChip(
                label: const Text('Toutes'),
                selected: _categoryFilter == null,
                onSelected: (_) => setState(() => _categoryFilter = null),
              ),
              for (final cat in BusinessRuleCategory.values)
                FilterChip(
                  label: Text(cat.label),
                  selected: _categoryFilter == cat,
                  onSelected: (_) => setState(
                    () => _categoryFilter = _categoryFilter == cat ? null : cat,
                  ),
                ),
              FilterChip(
                key: const ValueKey('contract-model-rg-active-only-chip'),
                label: const Text('Actives'),
                selected: _activeOnly,
                onSelected: (v) => setState(() => _activeOnly = v),
              ),
            ],
          ),
        ),
        if (pendingSpec.isNotEmpty)
          Container(
            key: const ValueKey('contract-model-rg-spec-banner'),
            margin: const EdgeInsets.fromLTRB(16, 0, 16, 10),
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: colors.secondaryContainer.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              spacing: 10,
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: colors.onSecondaryContainer,
                ),
                Expanded(
                  child: Text(
                    '${pendingSpec.length} règle(s) liée(s) dans la Spec '
                    '(${pendingSpec.map((r) => r.code).join(', ')}) '
                    '${designRules.isEmpty ? 'à importer dans ce contrat.' : 'nouvelle(s) ou modifiée(s) côté Spec.'}',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSecondaryContainer,
                    ),
                  ),
                ),
                TextButton.icon(
                  onPressed: () => unawaited(
                    _syncFromSpec(
                      specContext.linkedRules,
                      specContext.sourceFeature?.businessRules ??
                          const <BusinessRuleSpec>[],
                    ),
                  ),
                  icon: const Icon(Icons.download_rounded, size: 16),
                  label: const Text('Importer'),
                ),
              ],
            ),
          ),
        const Divider(height: 1),
        if (widget.embedded)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: filtered.isEmpty
                  ? [emptyState]
                  : [for (final rule in filtered) ruleCard(rule)],
            ),
          )
        else
          Expanded(
            child: filtered.isEmpty
                ? emptyState
                : ListView.builder(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    itemBuilder: (context, index) => ruleCard(filtered[index]),
                  ),
          ),
      ],
    );
  }
}

class _ContractRuleCard extends StatelessWidget {
  const _ContractRuleCard({
    required this.rule,
    required this.onToggleActive,
    required this.onOpenDetail,
    required this.onEdit,
    required this.onDelete,
  });

  final BusinessRuleSpec rule;
  final VoidCallback onToggleActive;
  final VoidCallback onOpenDetail;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      key: ValueKey('contract-model-rg-card-${rule.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: Opacity(
        opacity: rule.active ? 1.0 : 0.65,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Chip(
                    label: Text(rule.code),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 6),
                  Chip(
                    label: Text(rule.category.label),
                    visualDensity: VisualDensity.compact,
                  ),
                  const SizedBox(width: 6),
                  Chip(
                    label: Text(rule.priority.label),
                    visualDensity: VisualDensity.compact,
                  ),
                  if (!rule.active) ...[
                    const SizedBox(width: 6),
                    const Chip(
                      label: Text('Inactive'),
                      visualDensity: VisualDensity.compact,
                    ),
                  ],
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      rule.title,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  Tooltip(
                    message: rule.active
                        ? 'Désactiver la règle'
                        : 'Activer la règle',
                    child: Switch(
                      key: ValueKey('contract-model-rg-toggle-${rule.id}'),
                      value: rule.active,
                      onChanged: (_) => onToggleActive(),
                    ),
                  ),
                  TextButton.icon(
                    key: ValueKey('contract-model-rg-detail-${rule.id}'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: onOpenDetail,
                    icon: Icon(
                      rule.hasDetail
                          ? Icons.article_rounded
                          : Icons.article_outlined,
                      size: 16,
                    ),
                    label: Text(
                      rule.hasDetail ? 'Règle détaillée •' : 'Règle détaillée',
                    ),
                  ),
                  IconButton(
                    key: ValueKey('contract-model-rg-edit-${rule.id}'),
                    tooltip: 'Modifier ${rule.code}',
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    onPressed: onEdit,
                  ),
                  IconButton(
                    key: ValueKey('contract-model-rg-delete-${rule.id}'),
                    tooltip: 'Supprimer ${rule.code}',
                    icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    onPressed: onDelete,
                  ),
                ],
              ),
              if (rule.description.isNotEmpty) ...[
                const SizedBox(height: 6),
                Text(rule.description),
              ],
              if (rule.targetAttributes.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final attr in rule.targetAttributes)
                      Chip(
                        avatar: const Icon(Icons.tune_rounded, size: 14),
                        label: Text(attr),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
              if (rule.trigger.isNotEmpty ||
                  rule.condition.isNotEmpty ||
                  rule.effect.isNotEmpty ||
                  rule.errorMessage.isNotEmpty) ...[
                const SizedBox(height: 6),
                if (rule.trigger.isNotEmpty)
                  _RuleClauseRow(label: 'Quand', value: rule.trigger),
                if (rule.condition.isNotEmpty)
                  _RuleClauseRow(label: 'Si', value: rule.condition),
                if (rule.effect.isNotEmpty)
                  _RuleClauseRow(label: 'Alors', value: rule.effect),
                if (rule.errorMessage.isNotEmpty)
                  _RuleClauseRow(label: 'Message', value: rule.errorMessage),
              ],
              if (rule.examples.isNotEmpty) ...[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final ex in rule.examples)
                      Chip(
                        label: Text(ex),
                        visualDensity: VisualDensity.compact,
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _RuleClauseRow extends StatelessWidget {
  const _RuleClauseRow({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 3),
      child: RichText(
        text: TextSpan(
          style: theme.textTheme.bodySmall,
          children: [
            TextSpan(
              text: '$label : ',
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: theme.colorScheme.primary,
              ),
            ),
            TextSpan(text: value),
          ],
        ),
      ),
    );
  }
}

class _DesignRuleDetailDialog extends StatefulWidget {
  const _DesignRuleDetailDialog({required this.rule});

  final BusinessRuleSpec rule;

  @override
  State<_DesignRuleDetailDialog> createState() =>
      _DesignRuleDetailDialogState();
}

class _DesignRuleDetailDialogState extends State<_DesignRuleDetailDialog> {
  late final TextEditingController _ctrl = TextEditingController(
    text: widget.rule.detailedSpec,
  );
  bool _showPreview = true;

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final mdConfig =
        (dark ? mdw.MarkdownConfig.darkConfig : mdw.MarkdownConfig.defaultConfig)
            .copy(configs: [if (dark) mdw.PreConfig.darkConfig]);

    return AlertDialog(
      key: const ValueKey('contract-model-rg-detail-dialog'),
      title: Row(
        children: [
          Expanded(
            child: Text(
              'Règle détaillée — ${widget.rule.code} : ${widget.rule.title}',
              overflow: TextOverflow.ellipsis,
            ),
          ),
          IconButton(
            tooltip: _showPreview ? 'Masquer l’aperçu' : 'Afficher l’aperçu',
            onPressed: () => setState(() => _showPreview = !_showPreview),
            icon: Icon(
              _showPreview
                  ? Icons.visibility_outlined
                  : Icons.visibility_off_outlined,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 960,
        height: 540,
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 12,
          children: [
            Expanded(
              child: TextField(
                key: const ValueKey('contract-model-rg-detail-editor'),
                controller: _ctrl,
                expands: true,
                maxLines: null,
                minLines: null,
                textAlignVertical: TextAlignVertical.top,
                onChanged: (_) => setState(() {}),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
                decoration: const InputDecoration(
                  hintText: 'Spécification Markdown détaillée (tableaux, cas limites, formules…)',
                  border: OutlineInputBorder(),
                ),
              ),
            ),
            if (_showPreview)
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    border: Border.all(color: colors.outlineVariant),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: _ctrl.text.trim().isEmpty
                      ? Center(
                          child: Text(
                            'Aperçu Markdown vide.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        )
                      : SingleChildScrollView(
                          child: mdw.MarkdownBlock(
                            data: _ctrl.text,
                            config: mdConfig,
                            selectable: false,
                          ),
                        ),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
        FilledButton(
          key: const ValueKey('contract-model-rg-detail-save-btn'),
          onPressed: () => Navigator.pop(context, _ctrl.text),
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

class _ContractRuleEditDialog extends StatefulWidget {
  const _ContractRuleEditDialog({
    required this.entryId,
    required this.entryName,
    required this.object,
    required this.nextCode,
    this.existing,
  });

  final String entryId;
  final String entryName;
  final BusinessObjectSpec object;
  final String nextCode;
  final BusinessRuleSpec? existing;

  @override
  State<_ContractRuleEditDialog> createState() =>
      _ContractRuleEditDialogState();
}

class _ContractRuleEditDialogState extends State<_ContractRuleEditDialog> {
  late final TextEditingController _codeCtrl = TextEditingController(
    text: widget.existing?.code ?? widget.nextCode,
  );
  late final TextEditingController _titleCtrl = TextEditingController(
    text: widget.existing?.title ?? '',
  );
  late final TextEditingController _descCtrl = TextEditingController(
    text: widget.existing?.description ?? '',
  );
  late final TextEditingController _triggerCtrl = TextEditingController(
    text: widget.existing?.trigger ?? '',
  );
  late final TextEditingController _condCtrl = TextEditingController(
    text: widget.existing?.condition ?? '',
  );
  late final TextEditingController _effectCtrl = TextEditingController(
    text: widget.existing?.effect ?? '',
  );
  late final TextEditingController _errCtrl = TextEditingController(
    text: widget.existing?.errorMessage ?? '',
  );
  late final TextEditingController _examplesCtrl = TextEditingController(
    text: (widget.existing?.examples ?? const <String>[]).join('\n'),
  );

  late BusinessRuleCategory _category =
      widget.existing?.category ?? BusinessRuleCategory.validation;
  late BusinessRulePriority _priority =
      widget.existing?.priority ?? BusinessRulePriority.high;
  late bool _active = widget.existing?.active ?? true;
  late final Set<String> _selectedAttrs = Set<String>.from(
    widget.existing?.targetAttributes ?? const <String>[],
  );
  String _validationError = '';

  @override
  void dispose() {
    _codeCtrl.dispose();
    _titleCtrl.dispose();
    _descCtrl.dispose();
    _triggerCtrl.dispose();
    _condCtrl.dispose();
    _effectCtrl.dispose();
    _errCtrl.dispose();
    _examplesCtrl.dispose();
    super.dispose();
  }

  void _submit() {
    final nextTitle = _titleCtrl.text.trim();
    if (nextTitle.isEmpty) {
      setState(() => _validationError = 'L’intitulé est requis.');
      return;
    }
    final existing = widget.existing;
    final nextCodeVal = _codeCtrl.text.trim().isEmpty
        ? widget.nextCode
        : _codeCtrl.text.trim();
    final nextExamples = [
      for (final line in _examplesCtrl.text.split(RegExp(r'\r?\n')))
        if (line.trim().isNotEmpty) line.trim(),
    ];
    Navigator.pop(
      context,
      BusinessRuleSpec(
        id: existing?.id ?? 'rule_${shortid.generate()}',
        code: nextCodeVal,
        title: nextTitle,
        category: _category,
        priority: _priority,
        description: _descCtrl.text.trim(),
        targetObjectIds: existing == null || existing.targetObjectIds.isEmpty
            ? <String>[widget.entryId]
            : existing.targetObjectIds,
        targetAttributes: _selectedAttrs.toList(),
        trigger: _triggerCtrl.text.trim(),
        condition: _condCtrl.text.trim(),
        effect: _effectCtrl.text.trim(),
        errorMessage: _errCtrl.text.trim(),
        examples: nextExamples,
        active: _active,
        detailedSpec: existing?.detailedSpec ?? '',
        detailAttachments: existing?.detailAttachments ?? const [],
        detailChatMessages: existing?.detailChatMessages ?? const [],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final existing = widget.existing;
    final availableAttrs = widget.object.attributes;
    return AlertDialog(
      key: const ValueKey('contract-model-rg-edit-dialog'),
      title: Text(
        existing == null
            ? 'Nouvelle règle de gestion — ${widget.entryName}'
            : 'Modifier ${existing.code}',
      ),
      content: SizedBox(
        width: 680,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 10,
            children: [
              Row(
                spacing: 10,
                children: [
                  SizedBox(
                    width: 120,
                    child: TextField(
                      key: const ValueKey('contract-model-rg-code-field'),
                      controller: _codeCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<BusinessRuleCategory>(
                      key: const ValueKey('contract-model-rg-category-field'),
                      initialValue: _category,
                      decoration: const InputDecoration(
                        labelText: 'Catégorie',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final c in BusinessRuleCategory.values)
                          DropdownMenuItem(value: c, child: Text(c.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    ),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<BusinessRulePriority>(
                      key: const ValueKey('contract-model-rg-priority-field'),
                      initialValue: _priority,
                      decoration: const InputDecoration(
                        labelText: 'Criticité',
                        border: OutlineInputBorder(),
                      ),
                      items: [
                        for (final p in BusinessRulePriority.values)
                          DropdownMenuItem(value: p, child: Text(p.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _priority = v);
                      },
                    ),
                  ),
                ],
              ),
              TextField(
                key: const ValueKey('contract-model-rg-title-field'),
                controller: _titleCtrl,
                autofocus: true,
                onChanged: (_) {
                  if (_validationError.isNotEmpty) {
                    setState(() => _validationError = '');
                  }
                },
                decoration: InputDecoration(
                  labelText: 'Intitulé *',
                  errorText: _validationError.isEmpty ? null : _validationError,
                  border: const OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('contract-model-rg-desc-field'),
                controller: _descCtrl,
                minLines: 2,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Description',
                  border: OutlineInputBorder(),
                ),
              ),
              if (availableAttrs.isNotEmpty) ...[
                Text(
                  'Attributs concernés :',
                  style: Theme.of(context).textTheme.labelMedium,
                ),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final attr in availableAttrs)
                      FilterChip(
                        label: Text(attr.name),
                        selected:
                            _selectedAttrs.contains(attr.name) ||
                            _selectedAttrs.contains(
                              '${widget.object.technicalName}.${attr.name}',
                            ),
                        onSelected: (sel) => setState(() {
                          _selectedAttrs.remove(
                            '${widget.object.technicalName}.${attr.name}',
                          );
                          if (sel) {
                            _selectedAttrs.add(attr.name);
                          } else {
                            _selectedAttrs.remove(attr.name);
                          }
                        }),
                      ),
                  ],
                ),
              ],
              TextField(
                key: const ValueKey('contract-model-rg-trigger-field'),
                controller: _triggerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Quand (déclencheur)',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('contract-model-rg-condition-field'),
                controller: _condCtrl,
                decoration: const InputDecoration(
                  labelText: 'Si (condition)',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('contract-model-rg-effect-field'),
                controller: _effectCtrl,
                decoration: const InputDecoration(
                  labelText: 'Alors (effet / calcul / action)',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('contract-model-rg-error-field'),
                controller: _errCtrl,
                decoration: const InputDecoration(
                  labelText: 'Message d’erreur utilisateur',
                  border: OutlineInputBorder(),
                ),
              ),
              TextField(
                key: const ValueKey('contract-model-rg-examples-field'),
                controller: _examplesCtrl,
                minLines: 1,
                maxLines: 4,
                decoration: const InputDecoration(
                  labelText: 'Exemples / cas limites (1 par ligne)',
                  border: OutlineInputBorder(),
                ),
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Règle active'),
                value: _active,
                onChanged: (v) => setState(() => _active = v),
              ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('contract-model-rg-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

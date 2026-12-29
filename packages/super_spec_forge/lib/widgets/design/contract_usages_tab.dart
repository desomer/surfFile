/// Onglet « Utilisé par » d'une fiche modèle/contrat : règles de gestion, cas
/// d'usage, objets parents et objets liés ([ContractUsagesTab]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_contracts.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/usecase_orchestration_spec.dart';
import '../../services/contract_usage_resolver.dart';
import '../../services/spec_forge_controller.dart';
import 'contract_business_rules_tab.dart';

/// Rassemble sur une page tout ce qui utilise un objet du catalogue Design.
class ContractUsagesTab extends StatefulWidget {
  /// Crée l'onglet pour [entry] dans [domainId].
  const ContractUsagesTab({
    required this.controller,
    required this.domainId,
    required this.document,
    required this.entry,
    this.onOpenEntry,
    this.onOpenUseCase,
    super.key,
  });

  /// Contrôleur portant le catalogue des domaines.
  final SpecForgeController controller;

  /// Domaine propriétaire de l'objet.
  final String domainId;

  /// Document courant du domaine.
  final DomainContracts document;

  /// Objet consulté.
  final JsonNode entry;

  /// Ouvre la fiche d'un autre objet du domaine.
  final ValueChanged<String>? onOpenEntry;

  /// Ouvre un cas d'usage du domaine.
  final ValueChanged<String>? onOpenUseCase;

  @override
  State<ContractUsagesTab> createState() => _ContractUsagesTabState();
}

class _ContractUsagesTabState extends State<ContractUsagesTab> {
  final _rulesKey = GlobalKey();
  final _useCasesKey = GlobalKey();
  final _parentsKey = GlobalKey();
  final _linkedKey = GlobalKey();

  ContractUsageSummary _summary = ContractUsageSummary();
  (DomainContracts, String, UseCaseOrchestrationSpec?, DomainInboundEndpoints?)?
  _resolvedFor;

  /// Le calcul parcourt tout le catalogue : il n'est refait que si une de ses
  /// sources change.
  ContractUsageSummary _resolve() {
    final domain = widget.controller.domainCatalog.domains
        .where((d) => d.id == widget.domainId)
        .firstOrNull;
    final orchestration = domain?.useCaseOrchestration;
    final inbound = domain?.inboundEndpoints;
    final last = _resolvedFor;
    if (last == null ||
        !identical(last.$1, widget.document) ||
        last.$2 != widget.entry.id ||
        !identical(last.$3, orchestration) ||
        !identical(last.$4, inbound)) {
      _resolvedFor = (
        widget.document,
        widget.entry.id,
        orchestration,
        inbound,
      );
      _summary = ContractUsageResolver.resolve(
        document: widget.document,
        entry: widget.entry,
        orchestration: orchestration,
        inboundEndpoints: inbound,
      );
    }
    return _summary;
  }

  void _scrollTo(GlobalKey key) {
    final target = key.currentContext;
    if (target == null) return;
    unawaited(
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 250),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final summary = _resolve();
    final entry = widget.entry;
    final name = DomainContracts.technicalNameOf(entry);
    final rulesCount = widget.document.businessRulesFor(entry).length;
    final openEntry = widget.onOpenEntry;
    final openUseCase = widget.onOpenUseCase;

    Widget summaryChip(String id, IconData icon, String label, GlobalKey key) =>
        ActionChip(
          key: ValueKey('contract-usages-summary-$id'),
          avatar: Icon(icon, size: 16),
          label: Text(label),
          onPressed: () => _scrollTo(key),
        );

    Widget objectRow(ContractObjectUsage usage) => _UsageRow(
      key: ValueKey('contract-usage-${usage.kind.name}-${usage.entry.id}'),
      icon: Icons.data_object,
      code: DomainContracts.technicalNameOf(usage.entry),
      title: usage.title,
      tags: [usage.entry.type, usage.kind.label, ...usage.paths],
      onTap: openEntry == null ? null : () => openEntry(usage.entry.id),
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
          child: Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              summaryChip(
                'rules',
                Icons.gavel_rounded,
                'Règles de gestion ($rulesCount)',
                _rulesKey,
              ),
              summaryChip(
                'usecases',
                Icons.account_tree_outlined,
                'Cas d’usage (${summary.useCases.length})',
                _useCasesKey,
              ),
              summaryChip(
                'parents',
                Icons.move_up_rounded,
                'Objets parents (${summary.parents.length})',
                _parentsKey,
              ),
              summaryChip(
                'linked',
                Icons.link_rounded,
                'Objets liés (${summary.linkedObjects.length})',
                _linkedKey,
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                KeyedSubtree(
                  key: _rulesKey,
                  child: ContractBusinessRulesTab(
                    key: const ValueKey('contract-model-rg-pane'),
                    controller: widget.controller,
                    domainId: widget.domainId,
                    document: widget.document,
                    entry: entry,
                    object: widget.document.effectiveObjectFor(entry),
                    embedded: true,
                  ),
                ),
                _UsageSection(
                  key: _useCasesKey,
                  icon: Icons.account_tree_outlined,
                  title: 'Cas d’usage (${summary.useCases.length})',
                  emptyText: 'Aucun cas d’usage ne manipule $name.',
                  children: [
                    for (final usage in summary.useCases)
                      _UsageRow(
                        key: ValueKey(
                          'contract-usage-usecase-${usage.useCase.id}',
                        ),
                        icon: Icons.play_circle_outline_rounded,
                        code: usage.useCase.code,
                        title: usage.useCase.title,
                        tags: [
                          usage.useCase.cqrsType.label,
                          ...usage.reasons,
                          if (!usage.isDirect)
                            'Via ${usage.viaObjects.take(3).join(', ')}'
                                '${usage.viaObjects.length > 3 ? '…' : ''}',
                        ],
                        onTap: openUseCase == null
                            ? null
                            : () => openUseCase(usage.useCase.id),
                      ),
                  ],
                ),
                _UsageSection(
                  key: _parentsKey,
                  icon: Icons.move_up_rounded,
                  title: 'Objets parents (${summary.parents.length})',
                  emptyText: 'Aucun objet ne contient $name.',
                  children: [for (final p in summary.parents) objectRow(p)],
                ),
                _UsageSection(
                  key: _linkedKey,
                  icon: Icons.link_rounded,
                  title: 'Objets liés (${summary.linkedObjects.length})',
                  emptyText: 'Aucun autre objet n’est lié à $name.',
                  children: [
                    for (final linked in summary.linkedObjects)
                      objectRow(linked),
                  ],
                ),
                const SizedBox(height: 16),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _UsageSection extends StatelessWidget {
  const _UsageSection({
    required this.icon,
    required this.title,
    required this.emptyText,
    required this.children,
    super.key,
  });

  final IconData icon;
  final String title;
  final String emptyText;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(icon, size: 18, color: colors.primary),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          if (children.isEmpty)
            Text(
              emptyText,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
          ...children,
        ],
      ),
    );
  }
}

class _UsageRow extends StatelessWidget {
  const _UsageRow({
    required this.icon,
    required this.code,
    required this.title,
    required this.tags,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String code;
  final String title;
  final List<String> tags;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      color: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            spacing: 12,
            children: [
              Icon(icon, size: 18, color: colors.onSurfaceVariant),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Text.rich(
                      TextSpan(
                        text: code,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                        children: [
                          if (title.isNotEmpty && title != code)
                            TextSpan(
                              text: '  $title',
                              style: const TextStyle(
                                fontWeight: FontWeight.w400,
                              ),
                            ),
                        ],
                      ),
                    ),
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        for (final tag in tags)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              tag,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
              if (onTap != null)
                Icon(
                  Icons.chevron_right_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
            ],
          ),
        ),
      ),
    );
  }
}

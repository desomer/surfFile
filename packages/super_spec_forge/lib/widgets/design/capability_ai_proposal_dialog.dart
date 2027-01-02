/// Modale de découverte et proposition IA sélectionnable de Capabilities et
/// Sous-capabilities ([CapabilityAiProposalDialog]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/domain_catalog.dart';
import '../../models/system_capability.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_glass.dart';
import '../wizard_dialog_widgets.dart';

/// Retourne une couleur sémantique adaptée au type stratégique DDD.
Color capabilityStrategicColor(
  CapabilityStrategicType type,
  ColorScheme colors,
) => switch (type) {
  CapabilityStrategicType.core => colors.primary,
  CapabilityStrategicType.supporting => colors.tertiary,
  CapabilityStrategicType.generic => colors.secondary,
};

/// Retourne une couleur sémantique adaptée au niveau de maturité.
Color capabilityMaturityColor(
  CapabilityMaturity maturity,
  ColorScheme colors,
) => switch (maturity) {
  CapabilityMaturity.target => colors.primary,
  CapabilityMaturity.existing => const Color(0xFF2E7D32),
  CapabilityMaturity.evolving => const Color(0xFFEF6C00),
  CapabilityMaturity.decommissioning => colors.error,
};

/// Affiche le dialogue de découverte / proposition IA pour un système [service]
/// (ou pour les sous-capabilities d'une [parentCapability] donnée) et renvoie
/// la liste des [CapabilityProposal] cochées par l'utilisateur, ou `null` en
/// cas d'annulation.
Future<List<CapabilityProposal>?> showCapabilityAiProposalDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required FunctionalDomain domain,
  required Microservice service,
  SystemCapability? parentCapability,
}) => showDialog<List<CapabilityProposal>>(
  context: context,
  barrierDismissible: false,
  builder: (ctx) => CapabilityAiProposalDialog(
    controller: controller,
    domain: domain,
    service: service,
    parentCapability: parentCapability,
  ),
);

/// Dialogue interactif présentant les propositions IA de Capabilities et
/// Sous-capabilities avec cases à cocher granulaires avant insertion.
class CapabilityAiProposalDialog extends StatefulWidget {
  /// Crée le dialogue de propositions IA.
  const CapabilityAiProposalDialog({
    required this.controller,
    required this.domain,
    required this.service,
    this.parentCapability,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Domaine propriétaire.
  final FunctionalDomain domain;

  /// Système / service cible.
  final Microservice service;

  /// Capability parente si la découverte porte uniquement sur des sous-capabilities.
  final SystemCapability? parentCapability;

  @override
  State<CapabilityAiProposalDialog> createState() =>
      _CapabilityAiProposalDialogState();
}

class _CapabilityAiProposalDialogState
    extends State<CapabilityAiProposalDialog> {
  final TextEditingController _guidanceCtrl = TextEditingController();
  final Set<String> _selectedCapCodes = <String>{};
  final Set<String> _selectedSubKeys = <String>{};

  bool _loading = false;
  String _statusText = '';
  String? _error;
  CapabilityDiscoveryResult? _result;

  static String _subKey(String capCode, String subCode) => '$capCode::$subCode';

  @override
  void initState() {
    super.initState();
    unawaited(_runDiscovery());
  }

  @override
  void dispose() {
    _guidanceCtrl.dispose();
    super.dispose();
  }

  Future<void> _runDiscovery() async {
    setState(() {
      _loading = true;
      _error = null;
      _statusText = widget.parentCapability == null
          ? 'Découverte IA des fonctions applicatives pour « ${widget.service.name} »…'
          : 'Découverte IA des sous-fonctions applicatives pour « ${widget.parentCapability!.name} »…';
    });

    try {
      final result = await widget.controller
          .discoverSystemCapabilitiesProposals(
            widget.domain.id,
            widget.service.id,
            parentCapabilityId: widget.parentCapability?.id,
            userGuidance: _guidanceCtrl.text.trim(),
            onStatus: (status) {
              if (!mounted) return;
              setState(() => _statusText = status);
            },
          );
      if (!mounted) return;
      final nextCapCodes = <String>{};
      final nextSubKeys = <String>{};
      for (final p in result.proposals) {
        nextCapCodes.add(p.capability.code);
        for (final sub in p.subCapabilityProposals) {
          nextSubKeys.add(_subKey(p.capability.code, sub.subCapability.code));
        }
      }
      setState(() {
        _result = result;
        _selectedCapCodes
          ..clear()
          ..addAll(nextCapCodes);
        _selectedSubKeys
          ..clear()
          ..addAll(nextSubKeys);
        _loading = false;
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error is FormatException ? error.message : '$error';
        _loading = false;
      });
    }
  }

  void _toggleCapability(CapabilityProposal proposal, bool selected) {
    setState(() {
      final capCode = proposal.capability.code;
      if (selected) {
        _selectedCapCodes.add(capCode);
        for (final sub in proposal.subCapabilityProposals) {
          _selectedSubKeys.add(_subKey(capCode, sub.subCapability.code));
        }
      } else {
        _selectedCapCodes.remove(capCode);
        for (final sub in proposal.subCapabilityProposals) {
          _selectedSubKeys.remove(_subKey(capCode, sub.subCapability.code));
        }
      }
    });
  }

  void _toggleSubCapability(
    CapabilityProposal proposal,
    SubCapabilityProposal subProposal,
    bool selected,
  ) {
    setState(() {
      final capCode = proposal.capability.code;
      final key = _subKey(capCode, subProposal.subCapability.code);
      if (selected) {
        _selectedSubKeys.add(key);
        _selectedCapCodes.add(capCode);
      } else {
        _selectedSubKeys.remove(key);
        if (widget.parentCapability != null) {
          final hasAnySub = proposal.subCapabilityProposals.any(
            (s) => _selectedSubKeys.contains(
              _subKey(capCode, s.subCapability.code),
            ),
          );
          if (!hasAnySub) {
            _selectedCapCodes.remove(capCode);
          }
        }
      }
    });
  }

  void _selectAll() {
    final result = _result;
    if (result == null) return;
    setState(() {
      for (final p in result.proposals) {
        _selectedCapCodes.add(p.capability.code);
        for (final sub in p.subCapabilityProposals) {
          _selectedSubKeys.add(
            _subKey(p.capability.code, sub.subCapability.code),
          );
        }
      }
    });
  }

  void _clearAll() {
    setState(() {
      _selectedCapCodes.clear();
      _selectedSubKeys.clear();
    });
  }

  List<CapabilityProposal> _buildSelectedProposals() {
    final result = _result;
    if (result == null) return const <CapabilityProposal>[];
    final selected = <CapabilityProposal>[];
    for (final p in result.proposals) {
      final capCode = p.capability.code;
      final keptSubs = p.subCapabilityProposals
          .where(
            (s) => _selectedSubKeys.contains(
              _subKey(capCode, s.subCapability.code),
            ),
          )
          .toList();
      final capChecked = _selectedCapCodes.contains(capCode);
      if (widget.parentCapability != null) {
        if (keptSubs.isEmpty) continue;
      } else if (!capChecked && keptSubs.isEmpty) {
        continue;
      }
      selected.add(
        CapabilityProposal(
          capability: p.capability.copyWith(
            subCapabilities: [for (final s in keptSubs) s.subCapability],
          ),
          action: p.action,
          rationale: p.rationale,
          subCapabilityProposals: keptSubs,
        ),
      );
    }
    return selected;
  }

  @override
  Widget build(BuildContext context) {
    final siblingById = <String, Microservice>{
      for (final s in widget.controller.domainCatalog.microservices)
        if (s.domainId == widget.domain.id) s.id: s,
    };
    final selectedProposals = _buildSelectedProposals();
    final selectedCapCount = selectedProposals.length;
    final selectedSubCount = selectedProposals.fold<int>(
      0,
      (sum, p) => sum + p.subCapabilityProposals.length,
    );
    final canApply =
        !_loading &&
        (widget.parentCapability != null
            ? selectedSubCount > 0
            : selectedCapCount > 0);

    final isSubMode = widget.parentCapability != null;
    final selectedCount = isSubMode ? selectedSubCount : selectedCapCount;
    final result = _result;
    final hasProposals =
        !_loading && _error == null && (result?.proposals.isNotEmpty ?? false);

    return WizardDialog(
      key: const ValueKey('capability-ai-proposal-dialog'),
      icon: Icons.auto_awesome_rounded,
      title: 'Que retenez-vous ?',
      subtitle: isSubMode
          ? 'Propositions de l’IA · sous-fonctions de « ${widget.parentCapability!.name} »'
          : 'Propositions de l’IA · fonctions applicatives de « ${widget.service.name} »',
      closeKey: const ValueKey('capability-ai-proposal-cancel-btn'),
      closeTooltip: 'Fermer sans ajouter',
      onClose: () => Navigator.of(context).pop(),
      bodyBuilder: (context, wide) {
        final browser = Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildGuidance(),
            Expanded(
              child: hasProposals
                  ? _buildProposals(context, result!, siblingById)
                  : _buildStatus(context),
            ),
          ],
        );
        if (!wide || !hasProposals) return browser;
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: browser),
            _buildSelection(
              context,
              selectedProposals,
              capCount: selectedCapCount,
              subCount: selectedSubCount,
            ),
          ],
        );
      },
      footer: WizardFooter(
        message: _loading
            ? 'L’IA prépare ses propositions…'
            : !hasProposals
            ? 'Rien n’est ajouté sans votre accord.'
            : selectedCount == 0
            ? 'Choisissez au moins une proposition.'
            : isSubMode
            ? _count(
                selectedSubCount,
                'sous-fonction retenue',
                'sous-fonctions retenues',
              )
            : '${_count(selectedCapCount, 'fonction', 'fonctions')} et '
                  '${_count(selectedSubCount, 'sous-fonction', 'sous-fonctions')}',
        actions: [
          FilledButton.icon(
            key: const ValueKey('capability-ai-proposal-apply-btn'),
            onPressed: canApply
                ? () => Navigator.of(context).pop(selectedProposals)
                : null,
            icon: const Icon(Icons.check_rounded, size: 18),
            label: Text(
              selectedCount == 0 ? 'Ajouter' : 'Ajouter ($selectedCount)',
            ),
          ),
        ],
      ),
    );
  }

  static String _count(int count, String one, String many) =>
      '$count ${count <= 1 ? one : many}';

  Widget _buildGuidance() => Padding(
    padding: const EdgeInsets.fromLTRB(24, 18, 24, 10),
    child: Row(
      spacing: 12,
      children: [
        Expanded(
          child: TextField(
            key: const ValueKey('capability-ai-proposal-guidance'),
            controller: _guidanceCtrl,
            enabled: !_loading,
            decoration: InputDecoration(
              isDense: true,
              filled: true,
              hintText: 'Orienter l’IA : paiement, facturation, fraude…',
              prefixIcon: const Icon(Icons.chat_outlined, size: 20),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(14),
                borderSide: BorderSide.none,
              ),
            ),
            onSubmitted: (_) {
              if (!_loading) unawaited(_runDiscovery());
            },
          ),
        ),
        FilledButton.tonalIcon(
          key: const ValueKey('capability-ai-proposal-regenerate-btn'),
          onPressed: _loading ? null : _runDiscovery,
          icon: const Icon(Icons.refresh_rounded, size: 18),
          label: const Text('Relancer'),
        ),
      ],
    ),
  );

  /// Attente, erreur ou absence de proposition.
  Widget _buildStatus(BuildContext context) {
    if (_loading) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            spacing: 14,
            children: [
              const CircularProgressIndicator(),
              Text(
                _statusText,
                textAlign: TextAlign.center,
                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      );
    }
    if (_error case final error?) {
      return WizardEmptyState(
        icon: Icons.error_outline_rounded,
        title: 'L’IA n’a pas répondu',
        message: '$error\nVous pouvez relancer.',
      );
    }
    final message = _result?.message.trim() ?? '';
    return WizardEmptyState(
      icon: Icons.lightbulb_outline_rounded,
      title: 'Aucune proposition',
      message: message.isEmpty
          ? 'Ajoutez une orientation, puis relancez.'
          : message,
    );
  }

  Widget _buildProposals(
    BuildContext context,
    CapabilityDiscoveryResult result,
    Map<String, Microservice> siblingById,
  ) {
    final message = result.message.trim();
    return ListView.separated(
      key: const ValueKey('capability-ai-proposal-list'),
      padding: const EdgeInsets.fromLTRB(24, 4, 24, 20),
      itemCount: result.proposals.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: 12),
      itemBuilder: (context, index) => index > 0
          ? _buildProposalCard(
              context,
              result.proposals[index - 1],
              siblingById,
            )
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (message.isNotEmpty)
                  Text(
                    message,
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                Wrap(
                  spacing: 8,
                  children: [
                    TextButton(
                      key: const ValueKey('capability-ai-proposal-select-all'),
                      onPressed: _selectAll,
                      child: const Text('Tout choisir'),
                    ),
                    TextButton(
                      key: const ValueKey('capability-ai-proposal-clear-all'),
                      onPressed: _clearAll,
                      child: const Text('Tout retirer'),
                    ),
                  ],
                ),
              ],
            ),
    );
  }

  Widget _buildSelection(
    BuildContext context,
    List<CapabilityProposal> selected, {
    required int capCount,
    required int subCount,
  }) {
    final colors = Theme.of(context).colorScheme;
    final isSubMode = widget.parentCapability != null;
    return WizardSelectionPanel(
      emptyMessage: 'Touchez les propositions à ajouter.',
      metrics: [
        if (!isSubMode)
          WizardMetric(
            value: capCount,
            label: capCount <= 1 ? 'fonction' : 'fonctions',
            color: colors.primary,
          ),
        WizardMetric(
          value: subCount,
          label: subCount <= 1 ? 'sous-fonction' : 'sous-fonctions',
          color: colors.tertiary,
        ),
      ],
      children: [
        for (final proposal in selected)
          if (isSubMode)
            for (final sub in proposal.subCapabilityProposals)
              _SelectedRow(
                name: sub.subCapability.name,
                onRemove: () => _toggleSubCapability(proposal, sub, false),
              )
          else
            _SelectedRow(
              name: proposal.capability.name,
              detail: proposal.subCapabilityProposals.isEmpty
                  ? ''
                  : _count(
                      proposal.subCapabilityProposals.length,
                      'sous-fonction',
                      'sous-fonctions',
                    ),
              onRemove: () => _removeProposal(proposal),
            ),
      ],
    );
  }

  /// Retire une proposition entière : [proposal] vient de la sélection et ne
  /// porte que les sous-fonctions retenues.
  void _removeProposal(CapabilityProposal proposal) =>
      _toggleCapability(proposal, false);

  Widget _buildProposalCard(
    BuildContext context,
    CapabilityProposal proposal,
    Map<String, Microservice> siblingById,
  ) {
    final colors = Theme.of(context).colorScheme;
    final cap = proposal.capability;
    final isChecked = _selectedCapCodes.contains(cap.code);
    return Semantics(
      button: true,
      selected: isChecked,
      child: WizardCard(
        key: ValueKey('capability-ai-proposal-check-${cap.code}'),
        isSelected: isChecked,
        onTap: () => _toggleCapability(proposal, !isChecked),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 12,
          children: [
            WizardIconBadge(
              icon: isChecked ? Icons.check_rounded : Icons.extension_outlined,
              background: isChecked
                  ? colors.primary
                  : colors.secondaryContainer,
              foreground: isChecked
                  ? colors.onPrimary
                  : colors.onSecondaryContainer,
            ),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildDescription(
                    context,
                    name: cap.name,
                    code: cap.code,
                    description: cap.description,
                    rationale: proposal.rationale,
                    badges: [
                      _actionBadge(context, proposal.action),
                      _strategicBadge(context, cap.strategicType),
                      _maturityBadge(context, cap.maturity),
                      if (cap.owner.isNotEmpty)
                        _badge(
                          context,
                          cap.owner,
                          bg: colors.surfaceContainerHighest,
                          fg: colors.onSurfaceVariant,
                        ),
                      ..._linkBadges(
                        context,
                        siblingById,
                        systemIds: cap.linkedSystemIds,
                        ruleCount: cap.linkedBusinessRuleIds.length,
                        useCaseCount: cap.linkedUseCaseIds.length,
                      ),
                    ],
                  ),
                  for (final sub in proposal.subCapabilityProposals)
                    Padding(
                      padding: const EdgeInsets.only(top: 10),
                      child: _buildSubProposal(
                        context,
                        proposal,
                        sub,
                        siblingById,
                      ),
                    ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubProposal(
    BuildContext context,
    CapabilityProposal parent,
    SubCapabilityProposal proposal,
    Map<String, Microservice> siblingById,
  ) {
    final colors = Theme.of(context).colorScheme;
    final sub = proposal.subCapability;
    final isChecked = _selectedSubKeys.contains(
      _subKey(parent.capability.code, sub.code),
    );
    void toggle() => _toggleSubCapability(parent, proposal, !isChecked);
    return Material(
      color: SpecForgeGlass.fill(colors),
      clipBehavior: Clip.antiAlias,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        onTap: toggle,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(4, 6, 12, 10),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 4,
            children: [
              Checkbox(
                key: ValueKey(
                  'capability-ai-proposal-subcheck-${parent.capability.code}-${sub.code}',
                ),
                visualDensity: VisualDensity.compact,
                value: isChecked,
                onChanged: (_) => toggle(),
              ),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.only(top: 6),
                  child: _buildDescription(
                    context,
                    name: sub.name,
                    code: sub.code,
                    description: sub.description,
                    rationale: proposal.rationale,
                    badges: [
                      _actionBadge(context, proposal.action),
                      _strategicBadge(context, sub.strategicType),
                      _maturityBadge(context, sub.maturity),
                      ..._linkBadges(
                        context,
                        siblingById,
                        systemIds: sub.linkedSystemIds,
                        ruleCount: sub.linkedBusinessRuleIds.length,
                        useCaseCount: sub.linkedUseCaseIds.length,
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDescription(
    BuildContext context, {
    required String name,
    required String code,
    required String description,
    required String rationale,
    required List<Widget> badges,
  }) {
    final theme = Theme.of(context);
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: theme.colorScheme.onSurfaceVariant,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 4,
      children: [
        Tooltip(
          message: code,
          child: Text(
            name,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
        if (description.isNotEmpty) Text(description, style: muted),
        if (rationale.isNotEmpty)
          Text(
            'Pourquoi : $rationale',
            style: muted?.copyWith(fontStyle: FontStyle.italic),
          ),
        Wrap(spacing: 6, runSpacing: 4, children: badges),
      ],
    );
  }

  Widget _actionBadge(BuildContext context, CapabilityProposalAction action) {
    final colors = Theme.of(context).colorScheme;
    final color = action == CapabilityProposalAction.create
        ? colors.primary
        : colors.tertiary;
    return _badge(
      context,
      action.label,
      bg: color.withValues(alpha: 0.14),
      fg: color,
    );
  }

  Widget _strategicBadge(BuildContext context, CapabilityStrategicType type) {
    final color = capabilityStrategicColor(type, Theme.of(context).colorScheme);
    return _badge(
      context,
      type.label,
      bg: color.withValues(alpha: 0.14),
      fg: color,
    );
  }

  Widget _maturityBadge(BuildContext context, CapabilityMaturity maturity) {
    final color = capabilityMaturityColor(
      maturity,
      Theme.of(context).colorScheme,
    );
    return _badge(
      context,
      maturity.shortLabel,
      bg: color.withValues(alpha: 0.14),
      fg: color,
    );
  }

  List<Widget> _linkBadges(
    BuildContext context,
    Map<String, Microservice> siblingById, {
    required Iterable<String> systemIds,
    required int ruleCount,
    required int useCaseCount,
  }) {
    final colors = Theme.of(context).colorScheme;
    Widget badge(String text) => _badge(
      context,
      text,
      bg: colors.surfaceContainerHighest,
      fg: colors.onSurfaceVariant,
    );
    return [
      for (final id in systemIds)
        if (siblingById[id] case final system?) badge('Liée à ${system.name}'),
      if (ruleCount > 0) badge(_count(ruleCount, 'règle', 'règles')),
      if (useCaseCount > 0)
        badge(_count(useCaseCount, 'cas d’utilisation', 'cas d’utilisation')),
    ];
  }

  Widget _badge(
    BuildContext context,
    String text, {
    required Color bg,
    required Color fg,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall
          ?.copyWith(color: fg, fontWeight: FontWeight.w600),
    ),
  );
}

/// Élément retenu, avec de quoi le retirer.
class _SelectedRow extends StatelessWidget {
  const _SelectedRow({
    required this.name,
    required this.onRemove,
    this.detail = '',
  });

  final String name;
  final String detail;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(name, maxLines: 2, overflow: TextOverflow.ellipsis),
              if (detail.isNotEmpty)
                Text(
                  detail,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Retirer de la sélection',
          visualDensity: VisualDensity.compact,
          iconSize: 18,
          onPressed: onRemove,
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    );
  }
}

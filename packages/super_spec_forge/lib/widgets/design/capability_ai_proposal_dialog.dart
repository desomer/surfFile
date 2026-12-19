/// Modale de découverte et proposition IA sélectionnable de Capabilities et
/// Sous-capabilities ([CapabilityAiProposalDialog]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/domain_catalog.dart';
import '../../models/system_capability.dart';
import '../../services/spec_forge_controller.dart';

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
          _selectedSubKeys.add(_subKey(p.capability.code, sub.subCapability.code));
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
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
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

    return AlertDialog(
      key: const ValueKey('capability-ai-proposal-dialog'),
      title: Row(
        spacing: 8,
        children: [
          Icon(Icons.auto_awesome_rounded, color: colors.primary),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.parentCapability == null
                      ? 'Propositions IA · Fonctions applicatives de « ${widget.service.name} »'
                      : 'Propositions IA · Sous-fonctions de « ${widget.parentCapability!.name} »',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  'Sélectionnez les propositions à ajouter ou enrichir avant validation.',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: 540,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 10,
          children: [
            Row(
              spacing: 8,
              children: [
                Expanded(
                  child: TextField(
                    key: const ValueKey('capability-ai-proposal-guidance'),
                    controller: _guidanceCtrl,
                    enabled: !_loading,
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Orientation optionnelle pour l’IA',
                      hintText:
                          'Ex. Concentre-toi sur le paiement, la facturation et la fraude…',
                    ),
                    onSubmitted: (_) {
                      if (!_loading) unawaited(_runDiscovery());
                    },
                  ),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('capability-ai-proposal-regenerate-btn'),
                  onPressed: _loading ? null : _runDiscovery,
                  icon: const Icon(Icons.refresh_rounded, size: 17),
                  label: const Text('Relancer'),
                ),
              ],
            ),
            if (_loading)
              Expanded(
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 12,
                    children: [
                      const CircularProgressIndicator(),
                      Text(
                        _statusText,
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              )
            else if (_error != null)
              Expanded(
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(16),
                    decoration: BoxDecoration(
                      color: colors.errorContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: colors.error),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 8,
                      children: [
                        Icon(Icons.error_outline_rounded, color: colors.error),
                        Text(
                          _error!,
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.error,
                          ),
                        ),
                        FilledButton.tonal(
                          onPressed: _runDiscovery,
                          child: const Text('Réessayer'),
                        ),
                      ],
                    ),
                  ),
                ),
              )
            else if (_result == null || _result!.proposals.isEmpty)
              Expanded(
                child: Center(
                  child: Text(
                    _result?.message ??
                        'Aucune proposition retournée par l’IA. Ajoutez une orientation puis relancez.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 8,
                ),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: colors.outlineVariant.withValues(alpha: 0.6),
                  ),
                ),
                child: Row(
                  spacing: 8,
                  children: [
                    Expanded(
                      child: Text(
                        _result!.message,
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                    TextButton(
                      key: const ValueKey('capability-ai-proposal-select-all'),
                      onPressed: _selectAll,
                      child: const Text('Tout cocher'),
                    ),
                    TextButton(
                      key: const ValueKey('capability-ai-proposal-clear-all'),
                      onPressed: _clearAll,
                      child: const Text('Tout décocher'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView.separated(
                  key: const ValueKey('capability-ai-proposal-list'),
                  itemCount: _result!.proposals.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 10),
                  itemBuilder: (context, index) => _buildProposalCard(
                    context,
                    _result!.proposals[index],
                    siblingById,
                  ),
                ),
              ),
            ],
          ],
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('capability-ai-proposal-cancel-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton.icon(
          key: const ValueKey('capability-ai-proposal-apply-btn'),
          onPressed: canApply
              ? () => Navigator.of(context).pop(selectedProposals)
              : null,
          icon: const Icon(Icons.check_rounded, size: 17),
          label: Text(
            widget.parentCapability != null
                ? 'Ajouter la sélection ($selectedSubCount sous-cap.)'
                : 'Ajouter la sélection ($selectedCapCount cap., $selectedSubCount sous-cap.)',
          ),
        ),
      ],
    );
  }

  Widget _buildProposalCard(
    BuildContext context,
    CapabilityProposal proposal,
    Map<String, Microservice> siblingById,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final cap = proposal.capability;
    final isParentChecked = _selectedCapCodes.contains(cap.code);
    final isCreate = proposal.action == CapabilityProposalAction.create;
    final stratColor = capabilityStrategicColor(cap.strategicType, colors);
    final matColor = capabilityMaturityColor(cap.maturity, colors);

    return Card(
      key: ValueKey('capability-ai-proposal-card-${cap.code}'),
      elevation: 0,
      margin: EdgeInsets.zero,
      color: colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isParentChecked
              ? colors.primary.withValues(alpha: 0.65)
              : colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          spacing: 6,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  key: ValueKey('capability-ai-proposal-check-${cap.code}'),
                  value: isParentChecked,
                  onChanged: (val) => _toggleCapability(proposal, val ?? false),
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            cap.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          _badge(
                            context,
                            cap.code,
                            bg: colors.surfaceContainerHighest,
                            fg: colors.onSurface,
                            mono: true,
                          ),
                          _badge(
                            context,
                            proposal.action.label,
                            bg: (isCreate ? colors.primary : colors.tertiary)
                                .withValues(alpha: 0.14),
                            fg: isCreate ? colors.primary : colors.tertiary,
                            bold: true,
                          ),
                          _badge(
                            context,
                            cap.strategicType.label,
                            bg: stratColor.withValues(alpha: 0.14),
                            fg: stratColor,
                            bold: true,
                          ),
                          _badge(
                            context,
                            cap.maturity.label,
                            bg: matColor.withValues(alpha: 0.14),
                            fg: matColor,
                          ),
                          if (cap.owner.isNotEmpty)
                            _badge(
                              context,
                              cap.owner,
                              bg: colors.surfaceContainerHighest,
                              fg: colors.onSurfaceVariant,
                            ),
                        ],
                      ),
                      if (cap.description.isNotEmpty)
                        Text(
                          cap.description,
                          style: theme.textTheme.bodySmall,
                        ),
                      if (proposal.rationale.isNotEmpty)
                        Text(
                          'Pourquoi : ${proposal.rationale}',
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.primary,
                            fontStyle: FontStyle.italic,
                          ),
                        ),
                      if (cap.linkedSystemIds.isNotEmpty ||
                          cap.linkedBusinessRuleIds.isNotEmpty ||
                          cap.linkedUseCaseIds.isNotEmpty)
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          children: [
                            for (final linkedId in cap.linkedSystemIds)
                              if (siblingById[linkedId] != null)
                                _badge(
                                  context,
                                  '⇄ ${siblingById[linkedId]!.name}',
                                  bg: colors.secondaryContainer.withValues(
                                    alpha: 0.6,
                                  ),
                                  fg: colors.onSecondaryContainer,
                                ),
                            if (cap.linkedBusinessRuleIds.isNotEmpty)
                              _badge(
                                context,
                                '${cap.linkedBusinessRuleIds.length} RG',
                                bg: colors.tertiary.withValues(alpha: 0.14),
                                fg: colors.tertiary,
                                bold: true,
                              ),
                            if (cap.linkedUseCaseIds.isNotEmpty)
                              _badge(
                                context,
                                '${cap.linkedUseCaseIds.length} UC',
                                bg: colors.primary.withValues(alpha: 0.14),
                                fg: colors.primary,
                                bold: true,
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],
            ),
            if (proposal.subCapabilityProposals.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(left: 28),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 4,
                  children: [
                    for (final subProp in proposal.subCapabilityProposals)
                      _buildSubProposalRow(
                        context,
                        proposal,
                        subProp,
                        siblingById,
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildSubProposalRow(
    BuildContext context,
    CapabilityProposal parent,
    SubCapabilityProposal subProposal,
    Map<String, Microservice> siblingById,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final sub = subProposal.subCapability;
    final key = _subKey(parent.capability.code, sub.code);
    final checked = _selectedSubKeys.contains(key);
    final isCreate = subProposal.action == CapabilityProposalAction.create;
    final stratColor = capabilityStrategicColor(sub.strategicType, colors);
    final matColor = capabilityMaturityColor(sub.maturity, colors);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      decoration: BoxDecoration(
        color: colors.surface,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(
          color: checked
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Checkbox(
            key: ValueKey(
              'capability-ai-proposal-subcheck-${parent.capability.code}-${sub.code}',
            ),
            visualDensity: VisualDensity.compact,
            value: checked,
            onChanged: (val) =>
                _toggleSubCapability(parent, subProposal, val ?? false),
          ),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Wrap(
                  spacing: 5,
                  runSpacing: 3,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      sub.name,
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    _badge(
                      context,
                      sub.code,
                      bg: colors.surfaceContainerHighest,
                      fg: colors.onSurface,
                      mono: true,
                    ),
                    _badge(
                      context,
                      subProposal.action.label,
                      bg: (isCreate ? colors.primary : colors.tertiary)
                          .withValues(alpha: 0.14),
                      fg: isCreate ? colors.primary : colors.tertiary,
                      bold: true,
                    ),
                    _badge(
                      context,
                      sub.strategicType.label,
                      bg: stratColor.withValues(alpha: 0.14),
                      fg: stratColor,
                    ),
                    _badge(
                      context,
                      sub.maturity.shortLabel,
                      bg: matColor.withValues(alpha: 0.14),
                      fg: matColor,
                    ),
                  ],
                ),
                if (sub.description.isNotEmpty)
                  Text(
                    sub.description,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                if (subProposal.rationale.isNotEmpty)
                  Text(
                    'Pourquoi : ${subProposal.rationale}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontStyle: FontStyle.italic,
                    ),
                  ),
                if (sub.linkedSystemIds.isNotEmpty ||
                    sub.linkedBusinessRuleIds.isNotEmpty ||
                    sub.linkedUseCaseIds.isNotEmpty)
                  Wrap(
                    spacing: 4,
                    runSpacing: 4,
                    children: [
                      for (final linkedId in sub.linkedSystemIds)
                        if (siblingById[linkedId] != null)
                          _badge(
                            context,
                            '⇄ ${siblingById[linkedId]!.name}',
                            bg: colors.secondaryContainer.withValues(
                              alpha: 0.6,
                            ),
                            fg: colors.onSecondaryContainer,
                          ),
                      if (sub.linkedBusinessRuleIds.isNotEmpty)
                        _badge(
                          context,
                          '${sub.linkedBusinessRuleIds.length} RG',
                          bg: colors.tertiary.withValues(alpha: 0.14),
                          fg: colors.tertiary,
                          bold: true,
                        ),
                      if (sub.linkedUseCaseIds.isNotEmpty)
                        _badge(
                          context,
                          '${sub.linkedUseCaseIds.length} UC',
                          bg: colors.primary.withValues(alpha: 0.14),
                          fg: colors.primary,
                          bold: true,
                        ),
                    ],
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _badge(
    BuildContext context,
    String text, {
    required Color bg,
    required Color fg,
    bool mono = false,
    bool bold = false,
  }) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: bg,
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      text,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        fontFamily: mono ? 'monospace' : null,
        fontWeight: bold ? FontWeight.w700 : null,
        color: fg,
      ),
    ),
  );
}

/// Interface de gouvernance des domaines, environnements, applicatifs et
/// configurations du workspace ([DomainManagementView]).
library;

import 'dart:io';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../ai/systems_services_ai.dart';
import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_iteration_snapshot.dart';
import '../../services/domain_env_exporter.dart';
import '../../services/domain_secret_cipher.dart';
import '../../services/event_storming_operations.dart';
import '../../services/exporters/adr_markdown_exporter.dart';
import '../../services/exporters/domain_design_spec_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_anomaly_dialog.dart';
import '../workspace/event_storming/event_storming_step_column.dart'
    show EventStormPostItColors;
import '../workspace/markdown_viewer_dialog.dart';
import 'adr_management_view.dart';

/// Vue de gestion des domaines fonctionnels depuis le menu Design.
class DomainManagementView extends StatefulWidget {
  /// Crée la vue connectée au [controller].
  const DomainManagementView({
    required this.controller,
    this.onDomainSelected,
    this.onOpenAdrWorkspace,
    this.onOpenSystemsServices,
    this.onOpenContextMap,
    super.key,
  });

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Signale au shell le domaine affiché dans le panneau de détail.
  final ValueChanged<String?>? onDomainSelected;

  /// Ouvre l'atelier complet ADR filtré sur [domainId].
  final ValueChanged<String>? onOpenAdrWorkspace;

  /// Ouvre la vue « Systèmes & Services » contextualisée sur [domainId].
  final ValueChanged<String>? onOpenSystemsServices;

  /// Ouvre l'atelier « Context Map, Capabilities & C4 » filtré sur [domainId].
  final ValueChanged<String>? onOpenContextMap;

  @override
  State<DomainManagementView> createState() => _DomainManagementViewState();
}

class _DomainManagementViewState extends State<DomainManagementView> {
  String? _selectedDomainId;
  DomainSystemKind? _selectedApplicatifKind;
  int _domainAdrPage = 0;
  int _workspaceAdrPage = 0;
  final DomainSecretCipher _cipher = DomainSecretCipher();

  void _selectDomain(String? id) {
    setState(() {
      _selectedDomainId = id;
      _selectedApplicatifKind = null;
      _domainAdrPage = 0;
      _workspaceAdrPage = 0;
    });
    widget.controller.setActiveDesignDomainId(id);
    widget.onDomainSelected?.call(id);
  }

  Future<void> _saveCatalog(DomainCatalog next) async {
    try {
      await widget.controller.updateDomainCatalog(next);
    } on Exception catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(
          SnackBar(
            content: Text('Impossible d’enregistrer le catalogue : $error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
    }
  }

  AuditLogEntry _audit(
    String domainId, {
    required DomainAuditAction action,
    String? environmentId,
    String? targetKey,
    bool isSecret = false,
    required String details,
  }) => AuditLogEntry(
    id: 'audit_${shortid.generate()}',
    recordedAt: DateTime.now().toUtc(),
    actorUsername: 'local-user',
    domainId: domainId,
    environmentId: environmentId,
    actionType: action,
    targetKey: targetKey,
    isSecret: isSecret,
    details: details,
  );

  DomainCatalog _withAudit(DomainCatalog catalog, AuditLogEntry event) =>
      catalog.copyWith(
        auditLog: [...catalog.auditLog, event],
        updatedAt: event.recordedAt,
      );

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      key: const ValueKey('domain-management-view'),
      listenable: widget.controller,
      builder: (context, _) {
        final catalog = widget.controller.domainCatalog;
        final selected = catalog.domains
            .where((domain) => domain.id == _selectedDomainId)
            .firstOrNull;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context, catalog),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 390,
                    child: _buildDomainList(context, catalog, selected),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: selected == null
                        ? _buildEmptySelection(context, catalog)
                        : _buildDomainDetails(context, catalog, selected),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildHeader(BuildContext context, DomainCatalog catalog) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      color: colors.surfaceContainerLow,
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.domain_rounded, size: 22, color: colors.primary),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Gestion des domaines applicatifs',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '${catalog.domains.length} domaine(s) applicatif(s) · '
                    '${catalog.environments.length} environnement(s) · '
                    '${catalog.microservices.length} applicatif(s)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          Text(
            'Catalogue local au workspace',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDomainList(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain? selected,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Container(
      color: colors.surfaceContainerLow.withValues(alpha: 0.55),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 10, 8),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    'Domaines applicatifs',
                    style: Theme.of(context).textTheme.titleSmall,
                  ),
                ),
                IconButton(
                  key: const ValueKey('domain-management-add-domain-btn'),
                  tooltip: 'Nouveau domaine applicatif',
                  onPressed: () => _editDomain(context),
                  icon: const Icon(Icons.add_rounded),
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: catalog.domains.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Text(
                        'Aucun domaine applicatif déclaré.\nAjoutez votre premier domaine applicatif.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodySmall
                            ?.copyWith(color: colors.onSurfaceVariant),
                      ),
                    ),
                  )
                : ListView(
                    padding: const EdgeInsets.all(8),
                    children: [
                      for (final domain in catalog.domains)
                        _domainListTile(context, catalog, domain, selected),
                    ],
                  ),
          ),
          Padding(
            padding: const EdgeInsets.all(12),
            child: OutlinedButton.icon(
              key: const ValueKey('domain-management-add-domain-wide-btn'),
              onPressed: () => _editDomain(context),
              icon: const Icon(Icons.add_rounded, size: 17),
              label: const Text('Nouveau domaine applicatif'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _domainListTile(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    FunctionalDomain? selected,
  ) {
    final environmentCount = catalog.environments
        .where((item) => item.domainId == domain.id)
        .length;
    final serviceCount = catalog.microservices
        .where((item) => item.domainId == domain.id)
        .length;
    final active = selected?.id == domain.id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        color: Colors.transparent,
        child: ListTile(
          key: ValueKey('domain-item-${domain.id}'),
          selected: active,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          onTap: () => _selectDomain(domain.id),
          title: Text(
            domain.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
          subtitle: Text(
            '${domain.domainCode} · $environmentCount env. · $serviceCount app.'
            '${domain.isActive ? '' : ' · inactif'}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
          ),
          leading: Icon(
            domain.isActive
                ? Icons.domain_rounded
                : Icons.domain_disabled_rounded,
            size: 20,
          ),
          trailing: IconButton(
            tooltip: 'Modifier ${domain.name}',
            onPressed: () => _editDomain(context, existing: domain),
            icon: const Icon(Icons.edit_outlined, size: 18),
          ),
        ),
      ),
    );
  }

  Widget _buildEmptySelection(BuildContext context, DomainCatalog catalog) {
    final colors = Theme.of(context).colorScheme;
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.hub_outlined, size: 42, color: colors.outline),
          const SizedBox(height: 12),
          Text(
            catalog.domains.isEmpty
                ? 'Créez un domaine applicatif pour commencer.'
                : 'Sélectionnez un domaine applicatif pour gérer ses environnements et applicatifs.',
            style: Theme.of(context).textTheme.bodyLarge,
            textAlign: TextAlign.center,
          ),
        ],
      ),
    );
  }

  Widget _buildDomainDetails(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final colors = Theme.of(context).colorScheme;
    final environmentCount = catalog.environments
        .where((item) => item.domainId == domain.id)
        .length;
    final serviceCount = catalog.microservices
        .where((item) => item.domainId == domain.id)
        .length;
    final techStack = catalog.techStackForDomain(domain);
    final adrCount = widget.controller.adrCatalog.forDomain(domain.id).length;
    return DefaultTabController(
      length: 4,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(20, 14, 16, 10),
            child: Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 16,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      domain.name,
                      style: Theme.of(context).textTheme.titleLarge
                          ?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    Text(
                      '${domain.domainCode} · $environmentCount environnement(s) · '
                      '$serviceCount applicatif(s) · $adrCount ADR'
                      '${techStack == null ? '' : ' · Stack : ${techStack.name}'}',
                      style: Theme.of(context).textTheme.bodySmall
                          ?.copyWith(color: colors.onSurfaceVariant),
                    ),
                    if (domain.description.isNotEmpty)
                      Padding(
                        padding: const EdgeInsets.only(top: 5),
                        child: Text(domain.description),
                      ),
                  ],
                ),
                Wrap(
                  spacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    if (widget.onOpenContextMap != null)
                      OutlinedButton.icon(
                        key: const ValueKey('domain-open-context-map-btn'),
                        onPressed: () => widget.onOpenContextMap!(domain.id),
                        icon: const Icon(Icons.account_tree_rounded, size: 17),
                        label: Text(
                          'Context Map (${catalog.boundedContextsForDomain(domain.id).length} BC)',
                        ),
                      ),
                    OutlinedButton.icon(
                      key: const ValueKey('domain-export-design-spec-btn'),
                      onPressed: () => _showDesignSpecExportDialog(
                        context,
                        catalog,
                        domain,
                      ),
                      icon: const Icon(Icons.file_download_outlined, size: 17),
                      label: const Text('Exporter Spec Design'),
                    ),
                    FilterChip(
                      key: const ValueKey('domain-management-active-chip'),
                      label: Text(domain.isActive ? 'Actif' : 'Inactif'),
                      selected: domain.isActive,
                      onSelected: (active) => _updateDomain(
                        catalog,
                        domain.copyWith(isActive: active),
                        DomainAuditAction.update,
                      ),
                    ),
                    IconButton(
                      tooltip: 'Modifier le domaine applicatif',
                      onPressed: () => _editDomain(context, existing: domain),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Supprimer le domaine applicatif',
                      onPressed: () => _deleteDomain(context, catalog, domain),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const TabBar(
            tabs: [
              Tab(
                key: ValueKey('domain-tab-environments'),
                text: 'Environnements',
              ),
              Tab(key: ValueKey('domain-tab-services'), text: 'Applicatifs'),
              Tab(key: ValueKey('domain-tab-audit'), text: 'Audit'),
              Tab(key: ValueKey('domain-tab-adr'), text: 'ADR'),
            ],
          ),
          Expanded(
            child: TabBarView(
              children: [
                _buildEnvironments(context, catalog, domain),
                _buildApplicatifs(context, catalog, domain),
                _buildAudit(context, catalog, domain),
                _buildAdrs(context, catalog, domain),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildEnvironments(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final environments =
        catalog.environments
            .where((item) => item.domainId == domain.id)
            .toList()
          ..sort((a, b) => a.environmentCode.compareTo(b.environmentCode));
    return ListView(
      key: const ValueKey('domain-environments-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Align(
          alignment: Alignment.centerRight,
          child: FilledButton.icon(
            key: const ValueKey('domain-add-environment-btn'),
            onPressed: () => _editEnvironment(context, catalog, domain),
            icon: const Icon(Icons.add_rounded, size: 17),
            label: const Text('Créer un environnement'),
          ),
        ),
        const SizedBox(height: 10),
        if (environments.isEmpty)
          const _DomainEmptyCard(
            message: 'Aucun environnement. Créez dev, recette, prod ou un environnement éphémère.',
          ),
        for (final environment in environments)
          _environmentCard(context, catalog, domain, environment),
      ],
    );
  }

  Widget _environmentCard(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    LogicalEnvironment environment,
  ) {
    final entries =
        catalog.configurationEntries
            .where((entry) => entry.environmentId == environment.id)
            .toList()
          ..sort((a, b) => a.configKey.compareTo(b.configKey));
    final services = catalog.microservices
        .where((service) => service.domainId == domain.id)
        .toList();
    final archived = environment.status == LogicalEnvironmentStatus.archived;
    final uninitialized = entries
        .where(
          (entry) =>
              entry.entryType == ConfigurationEntryType.secret &&
              !entry.isInitialized,
        )
        .length;
    return Card(
      key: ValueKey('domain-environment-${environment.id}'),
      margin: const EdgeInsets.only(bottom: 12),
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: Theme.of(context).colorScheme.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.center,
              spacing: 10,
              runSpacing: 6,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      archived ? Icons.archive_outlined : Icons.layers_outlined,
                      size: 20,
                    ),
                    const SizedBox(width: 8),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          environment.name,
                          style: Theme.of(context).textTheme.titleSmall
                              ?.copyWith(fontWeight: FontWeight.w700),
                        ),
                        Text(
                          '${environment.environmentCode} · ${environment.status.name}'
                          '${environment.isCloned ? ' · cloné' : ''}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ],
                ),
                Wrap(
                  spacing: 2,
                  children: [
                    IconButton(
                      tooltip: 'Ajouter une variable ou un secret',
                      onPressed: archived
                          ? null
                          : () => _editConfiguration(
                              context,
                              catalog,
                              domain,
                              environment,
                              services,
                            ),
                      icon: const Icon(Icons.add_circle_outline_rounded),
                    ),
                    IconButton(
                      tooltip: 'Cloner cet environnement',
                      onPressed: () => _cloneEnvironment(
                        context,
                        catalog,
                        domain,
                        environment,
                      ),
                      icon: const Icon(Icons.copy_all_outlined),
                    ),
                    IconButton(
                      tooltip: 'Exporter .env',
                      onPressed: () =>
                          _showEnvExport(context, entries, environment),
                      icon: const Icon(Icons.download_outlined),
                    ),
                    IconButton(
                      tooltip: 'Modifier l’environnement',
                      onPressed: archived
                          ? null
                          : () => _editEnvironment(
                              context,
                              catalog,
                              domain,
                              existing: environment,
                            ),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      tooltip: 'Supprimer l’environnement',
                      onPressed: () => _deleteEnvironment(
                        context,
                        catalog,
                        domain,
                        environment,
                        entries.length,
                      ),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
              ],
            ),
            if (environment.description.isNotEmpty)
              Padding(
                padding: const EdgeInsets.only(top: 6),
                child: Text(environment.description),
              ),
            if (uninitialized > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    key: ValueKey(
                      'domain-env-uninit-secrets-badge-${environment.id}',
                    ),
                    avatar: const Icon(Icons.warning_amber_rounded, size: 17),
                    label: Text('$uninitialized secret(s) à initialiser'),
                    tooltip:
                        'Cliquer pour lister les secrets non initialisés de ${environment.name}',
                    visualDensity: VisualDensity.compact,
                    onPressed: () {
                      final missingSecrets = entries
                          .where(
                            (e) =>
                                e.entryType == ConfigurationEntryType.secret &&
                                !e.isInitialized,
                          )
                          .toList();
                      showSpecAnomalyDialog(
                        context,
                        title:
                            'Secrets à initialiser — ${environment.name} ($uninitialized)',
                        subtitle:
                            '${domain.name} · ${environment.environmentCode}',
                        items: <SpecAnomalyCauseItem>[
                          for (final s in missingSecrets)
                            SpecAnomalyCauseItem(
                              code: s.configKey,
                              title: 'Secret « ${s.configKey} » non initialisé',
                              description:
                                  'La variable secrète « ${s.configKey} » de l’environnement « ${environment.name} » '
                                  'ne possède encore aucune valeur chiffrée dans le coffre local.'
                                  '${s.description.isNotEmpty ? '\nUsage : ${s.description}' : ''}',
                              suggestion:
                                  'Cliquez sur l’icône de clé en face de « ${s.configKey} » pour enregistrer sa valeur secrète.',
                            ),
                        ],
                      );
                    },
                  ),
                ),
              ),
            const Divider(height: 20),
            if (entries.isEmpty)
              Text(
                'Aucune variable de configuration.',
                style: Theme.of(context).textTheme.bodySmall,
              )
            else
              for (final entry in entries)
                _configurationTile(
                  context,
                  catalog,
                  domain,
                  environment,
                  entry,
                  services,
                  readOnly: archived,
                ),
          ],
        ),
      ),
    );
  }

  Widget _configurationTile(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    LogicalEnvironment environment,
    ConfigurationEntry entry,
    List<Microservice> services, {
    required bool readOnly,
  }) {
    final scopedService = services
        .where((service) => service.id == entry.microserviceId)
        .firstOrNull;
    final isSecret = entry.entryType == ConfigurationEntryType.secret;
    return ListTile(
      key: ValueKey('domain-config-${entry.id}'),
      dense: true,
      contentPadding: EdgeInsets.zero,
      leading: Icon(
        isSecret ? Icons.key_outlined : Icons.tune_rounded,
        size: 19,
      ),
      title: Text(entry.configKey),
      subtitle: Text(
        '${isSecret ? (entry.isInitialized ? '••••••••' : 'À initialiser') : entry.plainValue}'
        '${scopedService != null ? ' · ${scopedService.serviceCode}' : ''}'
        '${entry.description.isNotEmpty ? ' · ${entry.description}' : ''}',
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
      ),
      trailing: readOnly
          ? null
          : Wrap(
              spacing: 0,
              children: [
                IconButton(
                  tooltip: 'Modifier ${entry.configKey}',
                  onPressed: () => _editConfiguration(
                    context,
                    catalog,
                    domain,
                    environment,
                    services,
                    existing: entry,
                  ),
                  icon: const Icon(Icons.edit_outlined, size: 18),
                ),
                IconButton(
                  tooltip: 'Supprimer ${entry.configKey}',
                  onPressed: () => _deleteConfiguration(
                    context,
                    catalog,
                    domain,
                    environment,
                    entry,
                  ),
                  icon: const Icon(Icons.delete_outline_rounded, size: 18),
                ),
              ],
            ),
    );
  }

  IconData _iconForApplicatifKind(DomainSystemKind kind) => switch (kind) {
    DomainSystemKind.externalApp => Icons.public_rounded,
    DomainSystemKind.openSourceTool => Icons.handyman_rounded,
    DomainSystemKind.webFront => Icons.web_rounded,
    DomainSystemKind.mobileApp => Icons.smartphone_rounded,
    DomainSystemKind.bff => Icons.mediation_rounded,
    DomainSystemKind.microservice => Icons.dns_outlined,
    DomainSystemKind.monolith => Icons.apartment_rounded,
  };

  Color _accentForApplicatifKind(
    DomainSystemKind kind,
    ColorScheme colors,
    bool isDark,
  ) => switch (kind) {
    DomainSystemKind.externalApp =>
      EventStormPostItColors.externalSystem(isDark).foreground,
    DomainSystemKind.openSourceTool => colors.tertiary,
    DomainSystemKind.webFront || DomainSystemKind.mobileApp => colors.secondary,
    DomainSystemKind.bff ||
    DomainSystemKind.microservice ||
    DomainSystemKind.monolith => colors.primary,
  };

  String _familyLabelForKind(DomainSystemKind kind) => switch (kind) {
    DomainSystemKind.externalApp => 'Externe',
    DomainSystemKind.openSourceTool => 'Open-Source',
    DomainSystemKind.webFront || DomainSystemKind.mobileApp => 'Frontend',
    DomainSystemKind.bff ||
    DomainSystemKind.microservice ||
    DomainSystemKind.monolith => 'Backend',
  };

  Widget _buildApplicatifs(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final services =
        catalog.microservices
            .where((item) => item.domainId == domain.id)
            .toList()
          ..sort((a, b) {
            final kindCmp = a.kind.index.compareTo(b.kind.index);
            if (kindCmp != 0) return kindCmp;
            return a.name.toLowerCase().compareTo(b.name.toLowerCase());
          });

    final countByKind = <DomainSystemKind, int>{
      for (final kind in DomainSystemKind.values)
        kind: services.where((s) => s.kind == kind).length,
    };
    final activeFilter =
        _selectedApplicatifKind != null &&
            (countByKind[_selectedApplicatifKind] ?? 0) > 0
        ? _selectedApplicatifKind
        : null;
    final filteredServices = activeFilter == null
        ? services
        : services.where((s) => s.kind == activeFilter).toList();
    final activeCount = services.where((s) => s.isActive).length;
    final inactiveCount = services.length - activeCount;

    return ListView(
      key: const ValueKey('domain-applicatifs-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Applicatifs du domaine applicatif (${services.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                if (services.isNotEmpty)
                  Text(
                    inactiveCount == 0
                        ? '$activeCount actif(s)'
                        : '$activeCount actif(s) · $inactiveCount inactif(s)',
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
                if (widget.onOpenSystemsServices != null)
                  OutlinedButton.icon(
                    key: const ValueKey('domain-open-systems-services-btn'),
                    onPressed: () => widget.onOpenSystemsServices!(domain.id),
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    label: const Text('Atelier Applicatifs'),
                  ),
                FilledButton.icon(
                  key: const ValueKey('domain-add-applicatif-btn'),
                  onPressed: () => _editApplicatif(
                    context,
                    catalog,
                    domain,
                    defaultKind: activeFilter,
                  ),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Ajouter un applicatif'),
                ),
              ],
            ),
          ],
        ),
        if (services.isNotEmpty) ...[
          const SizedBox(height: 10),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              FilterChip(
                key: const ValueKey('domain-applicatifs-filter-all'),
                visualDensity: VisualDensity.compact,
                label: Text('Tous (${services.length})'),
                selected: activeFilter == null,
                onSelected: (_) =>
                    setState(() => _selectedApplicatifKind = null),
              ),
              for (final kind in DomainSystemKind.values)
                if ((countByKind[kind] ?? 0) > 0)
                  FilterChip(
                    key: ValueKey('domain-applicatifs-filter-${kind.name}'),
                    visualDensity: VisualDensity.compact,
                    avatar: Icon(_iconForApplicatifKind(kind), size: 15),
                    label: Text('${kind.shortLabel} (${countByKind[kind]})'),
                    selected: activeFilter == kind,
                    onSelected: (selected) => setState(
                      () => _selectedApplicatifKind = selected ? kind : null,
                    ),
                  ),
            ],
          ),
        ],
        const SizedBox(height: 12),
        if (services.isEmpty)
          Card(
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 10,
                children: [
                  Icon(Icons.apps_rounded, size: 32, color: colors.outline),
                  Text(
                    'Aucun applicatif inventorié pour ce domaine applicatif.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall,
                  ),
                  Text(
                    'Recensez les fronts Web/Mobile, BFF, (micro)services, monolithes, '
                    'applications externes ou outils open-source du domaine applicatif.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    alignment: WrapAlignment.center,
                    children: [
                      for (final kind in DomainSystemKind.values)
                        ActionChip(
                          key: ValueKey(
                            'domain-applicatifs-empty-add-${kind.name}',
                          ),
                          visualDensity: VisualDensity.compact,
                          avatar: Icon(_iconForApplicatifKind(kind), size: 15),
                          label: Text('+ ${kind.shortLabel}'),
                          onPressed: () => _editApplicatif(
                            context,
                            catalog,
                            domain,
                            defaultKind: kind,
                          ),
                        ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          for (final service in filteredServices)
            _buildApplicatifCard(context, catalog, domain, service),
      ],
    );
  }

  Widget _buildApplicatifCard(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice service,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final kindAccent = _accentForApplicatifKind(service.kind, colors, isDark);
    final extPalette = EventStormPostItColors.externalSystem(isDark);
    final extSuggestedId = service.kind.isOffTheShelf
        ? EventStormingOperations.nextCatalogId(
            'EXT',
            service.name,
            const <String>{},
          )
        : null;

    final explicitStack = catalog.techStackForService(service);
    final domainStack = catalog.techStackForDomain(domain);

    final boundEntries = catalog.configurationEntries
        .where((entry) => entry.microserviceId == service.id)
        .toList();
    final plainCount = boundEntries
        .where((e) => e.entryType == ConfigurationEntryType.plainVariable)
        .length;
    final secretCount = boundEntries
        .where((e) => e.entryType == ConfigurationEntryType.secret)
        .length;
    final uninitSecrets = boundEntries
        .where(
          (e) =>
              e.entryType == ConfigurationEntryType.secret && !e.isInitialized,
        )
        .length;
    final envCount = boundEntries.map((e) => e.environmentId).toSet().length;

    final impactingAdrs = widget.controller.adrCatalog
        .forSystem(service.id)
        .where(
          (adr) =>
              adr.status == AdrStatus.accepted ||
              adr.status == AdrStatus.proposed,
        )
        .toList()
      ..sort(ArchitectureDecisionRecord.compareNewestFirst);
    final hasBreakingImpact = impactingAdrs.any(
      (adr) => adr.systemImpacts.any(
        (imp) => imp.systemId == service.id && imp.breakingChange,
      ),
    );

    final configParts = <String>[
      if (plainCount > 0) '$plainCount var.',
      if (secretCount > 0) '$secretCount secret(s)',
    ];
    final configSummary = configParts.isEmpty
        ? '0 config'
        : '${configParts.join(' · ')} ($envCount env.)';

    final vendorLabel = switch (service.kind) {
      DomainSystemKind.externalApp => 'Fournisseur : ${service.vendor}',
      DomainSystemKind.openSourceTool => 'Licence / Projet : ${service.vendor}',
      _ => 'Équipe / Éditeur : ${service.vendor}',
    };
    final vendorIcon = switch (service.kind) {
      DomainSystemKind.externalApp => Icons.business_rounded,
      DomainSystemKind.openSourceTool => Icons.code_rounded,
      _ => Icons.groups_outlined,
    };

    return Card(
      key: ValueKey('domain-applicatif-${service.id}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      color: service.isActive
          ? colors.surfaceContainerLow
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: service.kind.isOffTheShelf
              ? extPalette.border.withValues(alpha: 0.75)
              : colors.outlineVariant,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: (service.isActive ? kindAccent : colors.outline)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    _iconForApplicatifKind(service.kind),
                    size: 20,
                    color: service.isActive ? kindAccent : colors.outline,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            service.name,
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                              color: service.isActive
                                  ? colors.onSurface
                                  : colors.onSurfaceVariant,
                            ),
                          ),
                          _ApplicatifBadge(
                            key: ValueKey(
                              'domain-applicatif-type-${service.id}',
                            ),
                            icon: _iconForApplicatifKind(service.kind),
                            label: service.kind.label,
                            foreground: service.isActive
                                ? kindAccent
                                : colors.onSurfaceVariant,
                            background:
                                (service.isActive
                                        ? kindAccent
                                        : colors.outline)
                                    .withValues(alpha: 0.12),
                            borderColor:
                                (service.isActive
                                        ? kindAccent
                                        : colors.outline)
                                    .withValues(alpha: 0.35),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(6),
                            ),
                            child: Text(
                              service.serviceCode,
                              style: theme.textTheme.labelSmall?.copyWith(
                                fontFamily: 'monospace',
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                          _ApplicatifBadge(
                            key: ValueKey(
                              'domain-applicatif-status-${service.id}',
                            ),
                            icon: Icons.circle,
                            iconSize: 7,
                            label: service.isActive ? 'Actif' : 'Inactif',
                            foreground: service.isActive
                                ? colors.primary
                                : colors.onSurfaceVariant,
                            background: service.isActive
                                ? colors.primaryContainer.withValues(
                                    alpha: 0.45,
                                  )
                                : colors.surfaceContainerHighest,
                          ),
                        ],
                      ),
                      if (service.description.isNotEmpty)
                        Text(
                          service.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Tooltip(
                      message: service.isActive ? 'Désactiver' : 'Activer',
                      child: Switch(
                        key: ValueKey('domain-applicatif-active-${service.id}'),
                        value: service.isActive,
                        onChanged: (next) => _toggleApplicatifActive(
                          catalog,
                          domain,
                          service,
                          next,
                        ),
                      ),
                    ),
                    IconButton(
                      key: ValueKey('domain-applicatif-edit-${service.id}'),
                      tooltip: 'Modifier ${service.name}',
                      iconSize: 18,
                      onPressed: () => _editApplicatif(
                        context,
                        catalog,
                        domain,
                        existing: service,
                      ),
                      icon: const Icon(Icons.edit_outlined),
                    ),
                    IconButton(
                      key: ValueKey('domain-applicatif-delete-${service.id}'),
                      tooltip: 'Supprimer ${service.name}',
                      iconSize: 18,
                      onPressed: () =>
                          _deleteApplicatif(context, catalog, domain, service),
                      icon: const Icon(Icons.delete_outline_rounded),
                    ),
                  ],
                ),
              ],
            ),
            const Divider(height: 20),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ApplicatifBadge(
                  icon: Icons.category_outlined,
                  label: 'Famille : ${_familyLabelForKind(service.kind)}',
                  foreground: colors.onSurfaceVariant,
                  background: colors.surfaceContainerHighest.withValues(
                    alpha: 0.65,
                  ),
                ),
                if (!service.kind.isOffTheShelf)
                  _ApplicatifBadge(
                    key: ValueKey('domain-applicatif-stack-${service.id}'),
                    icon: explicitStack != null
                        ? Icons.layers_rounded
                        : (domainStack != null
                              ? Icons.layers_outlined
                              : Icons.layers_clear_outlined),
                    label: explicitStack != null
                        ? 'Stack : ${explicitStack.name}'
                        : (domainStack != null
                              ? 'Stack : ${domainStack.name} (domaine applicatif)'
                              : 'Stack : non définie'),
                    foreground: explicitStack != null
                        ? colors.onSecondaryContainer
                        : colors.onSurfaceVariant,
                    background: explicitStack != null
                        ? colors.secondaryContainer.withValues(alpha: 0.6)
                        : colors.surfaceContainerHighest.withValues(
                            alpha: 0.55,
                          ),
                  ),
                if (service.vendor.isNotEmpty)
                  _ApplicatifBadge(
                    key: ValueKey('domain-applicatif-vendor-${service.id}'),
                    icon: vendorIcon,
                    label: vendorLabel,
                    foreground: colors.onSurface,
                    background: colors.surfaceContainerHighest.withValues(
                      alpha: 0.75,
                    ),
                  ),
                if (extSuggestedId != null)
                  Tooltip(
                    message:
                        'Importable comme système externe (EXT-*) en Event Storming',
                    child: Container(
                      key: ValueKey('domain-applicatif-ext-${service.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: extPalette.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: extPalette.border),
                      ),
                      child: Text(
                        extSuggestedId,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          color: extPalette.foreground,
                        ),
                      ),
                    ),
                  ),
                _ApplicatifBadge(
                  key: ValueKey('domain-applicatif-config-${service.id}'),
                  icon: Icons.tune_rounded,
                  label: configSummary,
                  foreground: boundEntries.isEmpty
                      ? colors.onSurfaceVariant
                      : colors.onSurface,
                  background: colors.surfaceContainerHighest.withValues(
                    alpha: boundEntries.isEmpty ? 0.45 : 0.75,
                  ),
                ),
                if (uninitSecrets > 0)
                  _ApplicatifBadge(
                    key: ValueKey(
                      'domain-applicatif-uninit-secrets-badge-${service.id}',
                    ),
                    icon: Icons.warning_amber_rounded,
                    label: '$uninitSecrets secret(s) à initialiser',
                    foreground: colors.error,
                    background: colors.errorContainer.withValues(alpha: 0.5),
                    borderColor: colors.error.withValues(alpha: 0.4),
                    onTap: () {
                      final envById = <String, LogicalEnvironment>{
                        for (final env in catalog.environments) env.id: env,
                      };
                      final missing = boundEntries
                          .where(
                            (e) =>
                                e.entryType == ConfigurationEntryType.secret &&
                                !e.isInitialized,
                          )
                          .toList();
                      showSpecAnomalyDialog(
                        context,
                        title:
                            'Secrets à initialiser — ${service.name} ($uninitSecrets)',
                        subtitle: '${domain.name} · ${service.serviceCode}',
                        items: <SpecAnomalyCauseItem>[
                          for (final s in missing)
                            SpecAnomalyCauseItem(
                              code: s.configKey,
                              title:
                                  'Secret « ${s.configKey} » (${envById[s.environmentId]?.name ?? s.environmentId})',
                              description:
                                  'L’applicatif « ${service.name} » dépend du secret « ${s.configKey} » qui n’est pas encore initialisé.'
                                  '${s.description.isNotEmpty ? '\nUsage : ${s.description}' : ''}',
                              suggestion:
                                  'Ouvrez l’onglet « Environnements & Configurations » pour initialiser la valeur chiffrée de « ${s.configKey} ».',
                            ),
                        ],
                      );
                    },
                  ),
                if (impactingAdrs.isNotEmpty)
                  ActionChip(
                    key: ValueKey('domain-applicatif-adr-badge-${service.id}'),
                    visualDensity: VisualDensity.compact,
                    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    avatar: Icon(
                      hasBreakingImpact
                          ? Icons.warning_amber_rounded
                          : Icons.gavel_rounded,
                      size: 14,
                      color: hasBreakingImpact ? colors.error : colors.primary,
                    ),
                    backgroundColor: hasBreakingImpact
                        ? colors.errorContainer.withValues(alpha: 0.45)
                        : colors.primaryContainer.withValues(alpha: 0.45),
                    label: Text(
                      '${impactingAdrs.length} ADR'
                      '${hasBreakingImpact ? ' · Breaking' : ''}',
                    ),
                    labelStyle: theme.textTheme.labelSmall?.copyWith(
                      color: hasBreakingImpact ? colors.error : colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                    tooltip:
                        'Voir les décisions ADR impactant ${service.name}',
                    onPressed: () => _showApplicatifAdrImpactsDialog(
                      context,
                      domain,
                      service,
                      impactingAdrs,
                    ),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showApplicatifAdrImpactsDialog(
    BuildContext context,
    FunctionalDomain domain,
    Microservice service,
    List<ArchitectureDecisionRecord> adrs,
  ) => showDialog<void>(
    context: context,
    builder: (dialogContext) {
      final theme = Theme.of(dialogContext);
      final colors = theme.colorScheme;
      return AlertDialog(
        key: ValueKey('domain-applicatif-adr-dialog-${service.id}'),
        title: Row(
          spacing: 8,
          children: [
            Icon(Icons.gavel_rounded, color: colors.primary),
            Expanded(
              child: Text(
                'Impacts ADR sur « ${service.name} » (${service.serviceCode})',
              ),
            ),
          ],
        ),
        content: SizedBox(
          width: double.maxFinite,
          child: ListView.separated(
            shrinkWrap: true,
            itemCount: adrs.length,
            separatorBuilder: (_, _) => const SizedBox(height: 10),
            itemBuilder: (_, index) {
              final adr = adrs[index];
              final impact = adr.systemImpacts
                  .where((i) => i.systemId == service.id)
                  .firstOrNull;
              final statusColor = adrStatusColor(adr.status, colors);
              return Card(
                elevation: 0,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(
                    color: impact?.breakingChange == true
                        ? colors.error.withValues(alpha: 0.7)
                        : colors.outlineVariant,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Text(
                            '${adr.code} · ${adr.title}',
                            style: theme.textTheme.titleSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Chip(
                            backgroundColor: statusColor.withValues(
                              alpha: 0.14,
                            ),
                            label: Text(
                              adr.status.label,
                              style: TextStyle(
                                color: statusColor,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                          if (impact != null) ...[
                            Chip(
                              label: Text(impact.impactType.label),
                              visualDensity: VisualDensity.compact,
                            ),
                            Chip(
                              label: Text(impact.severity.label),
                              visualDensity: VisualDensity.compact,
                            ),
                            if (impact.breakingChange)
                              Chip(
                                backgroundColor: colors.errorContainer
                                    .withValues(alpha: 0.5),
                                label: Text(
                                  'Breaking / Indispo',
                                  style: TextStyle(
                                    color: colors.error,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                visualDensity: VisualDensity.compact,
                              ),
                          ],
                        ],
                      ),
                      if (impact != null && impact.summary.isNotEmpty)
                        Text(impact.summary)
                      else if (adr.decision.isNotEmpty)
                        Text(adr.decision),
                    ],
                  ),
                ),
              );
            },
          ),
        ),
        actions: [
          if (widget.onOpenAdrWorkspace != null)
            TextButton.icon(
              onPressed: () {
                Navigator.of(dialogContext).pop();
                widget.onOpenAdrWorkspace!(domain.id);
              },
              icon: const Icon(Icons.open_in_new_rounded, size: 16),
              label: const Text('Ouvrir dans l’atelier ADR'),
            ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fermer'),
          ),
        ],
      );
    },
  );

  Widget _buildAudit(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final events =
        catalog.auditLog.where((event) => event.domainId == domain.id).toList()
          ..sort((a, b) => b.recordedAt.compareTo(a.recordedAt));
    return ListView(
      key: const ValueKey('domain-audit-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Text(
          'Journal local en lecture seule. Les valeurs des secrets ne sont jamais journalisées.',
          style: Theme.of(context).textTheme.bodySmall,
        ),
        const SizedBox(height: 10),
        if (events.isEmpty)
          const _DomainEmptyCard(
            message: 'Aucun événement pour ce domaine applicatif.',
          ),
        for (final event in events)
          ListTile(
            leading: Icon(
              event.isSecret ? Icons.key_outlined : Icons.history_rounded,
            ),
            title: Text(
              '${event.actionType.name} · ${event.targetKey ?? 'domaine applicatif/environnement'}',
            ),
            subtitle: Text(
              '${event.recordedAt.toLocal()} · ${event.actorUsername} · ${event.details}',
            ),
          ),
      ],
    );
  }

  Widget _buildAdrs(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final adrCatalog = widget.controller.adrCatalog;
    final domainAdrs = adrCatalog.forDomain(domain.id).toList()
      ..sort(ArchitectureDecisionRecord.compareNewestFirst);
    final workspaceAcceptedAdrs = adrCatalog.workspaceWide
        .where((r) => r.status.isBinding)
        .toList()
      ..sort(ArchitectureDecisionRecord.compareNewestFirst);

    const pageSize = AdrManagementView.pageSize;
    final domainTotalPages = domainAdrs.isEmpty
        ? 1
        : ((domainAdrs.length - 1) ~/ pageSize) + 1;
    final effectiveDomainPage = _domainAdrPage.clamp(0, domainTotalPages - 1);
    final domainStart = effectiveDomainPage * pageSize;
    final domainEnd = (domainStart + pageSize).clamp(0, domainAdrs.length);
    final pagedDomainAdrs = domainAdrs.isEmpty
        ? const <ArchitectureDecisionRecord>[]
        : domainAdrs.sublist(domainStart, domainEnd);

    final workspaceTotalPages = workspaceAcceptedAdrs.isEmpty
        ? 1
        : ((workspaceAcceptedAdrs.length - 1) ~/ pageSize) + 1;
    final effectiveWorkspacePage = _workspaceAdrPage.clamp(
      0,
      workspaceTotalPages - 1,
    );
    final workspaceStart = effectiveWorkspacePage * pageSize;
    final workspaceEnd = (workspaceStart + pageSize).clamp(
      0,
      workspaceAcceptedAdrs.length,
    );
    final pagedWorkspaceAdrs = workspaceAcceptedAdrs.isEmpty
        ? const <ArchitectureDecisionRecord>[]
        : workspaceAcceptedAdrs.sublist(workspaceStart, workspaceEnd);

    Future<void> openAdrDialog({
      ArchitectureDecisionRecord? existing,
      ArchitectureDecisionRecord? superseding,
    }) async {
      final result = await showAdrEditDialog(
        context,
        domainCatalog: catalog,
        adrCatalog: adrCatalog,
        existing: existing,
        initialScope: AdrScope.domain,
        initialDomainId: domain.id,
        superseding: superseding,
      );
      if (result == null || !mounted) return;
      try {
        await widget.controller.upsertAdr(result);
      } on Object catch (error) {
        if (!mounted) return;
        ScaffoldMessenger.maybeOf(this.context)?.showSnackBar(
          SnackBar(
            content: Text(error is FormatException ? error.message : '$error'),
            behavior: SnackBarBehavior.floating,
          ),
        );
      }
    }

    return ListView(
      key: const ValueKey('domain-adr-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 10,
          runSpacing: 8,
          children: [
            Text(
              'Décisions d’architecture propres à « ${domain.name} » (${domainAdrs.length})',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                if (widget.onOpenAdrWorkspace != null)
                  OutlinedButton.icon(
                    key: const ValueKey('domain-open-adr-workspace-btn'),
                    onPressed: () => widget.onOpenAdrWorkspace!(domain.id),
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    label: const Text('Ouvrir dans l’atelier ADR'),
                  ),
                FilledButton.icon(
                  key: const ValueKey('domain-add-adr-btn'),
                  onPressed: () => openAdrDialog(),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouvel ADR du domaine applicatif'),
                ),
              ],
            ),
          ],
        ),
        const SizedBox(height: 12),
        if (domainAdrs.isEmpty)
          const _DomainEmptyCard(
            message:
                'Aucun ADR propre à ce domaine applicatif. Ajoutez une décision ou ouvrez l’atelier ADR.',
          )
        else ...[
          for (final adr in pagedDomainAdrs)
            Card(
              key: ValueKey('domain-adr-card-${adr.id}'),
              elevation: 0,
              margin: const EdgeInsets.only(bottom: 10),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
                side: BorderSide(color: colors.outlineVariant),
              ),
              child: ListTile(
                leading: CircleAvatar(
                  radius: 16,
                  backgroundColor: adrStatusColor(
                    adr.status,
                    colors,
                  ).withValues(alpha: 0.14),
                  child: Icon(
                    Icons.gavel_rounded,
                    size: 16,
                    color: adrStatusColor(adr.status, colors),
                  ),
                ),
                title: Text('${adr.code} · ${adr.title}'),
                subtitle: Text(
                  '${adr.status.label} · ${adr.kind.label} · ${adr.category.label}'
                  '${adr.decision.isEmpty ? '' : '\n${adr.decision}'}',
                  maxLines: 3,
                  overflow: TextOverflow.ellipsis,
                ),
                isThreeLine: adr.decision.isNotEmpty,
                trailing: Wrap(
                  spacing: 2,
                  children: [
                    if (adr.status == AdrStatus.proposed)
                      IconButton(
                        tooltip: 'Accepter ${adr.code}',
                        onPressed: () => widget.controller.upsertAdr(
                          adr.copyWith(
                            status: AdrStatus.accepted,
                            decidedAt:
                                adr.decidedAt ?? DateTime.now().toUtc(),
                          ),
                        ),
                        icon: const Icon(Icons.check_circle_outline),
                      ),
                    IconButton(
                      tooltip: 'Aperçu Markdown',
                      onPressed: () => showSpecMarkdownViewerDialog(
                        context,
                        markdown: AdrMarkdownExporter.formatAdrMarkdown(
                          adr,
                          domainCatalog: catalog,
                          adrCatalog: adrCatalog,
                        ),
                        title: '${adr.code} — ${adr.title}',
                        filenameStem: adr.code.toLowerCase(),
                      ),
                      icon: const Icon(Icons.visibility_outlined, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Modifier ${adr.code}',
                      onPressed: () => openAdrDialog(existing: adr),
                      icon: const Icon(Icons.edit_outlined, size: 18),
                    ),
                    IconButton(
                      tooltip: 'Supprimer ${adr.code}',
                      onPressed: () async {
                        if (!await _confirm(
                          context,
                          'Supprimer ${adr.code} — « ${adr.title} » ?',
                        )) {
                          return;
                        }
                        await widget.controller.deleteAdr(adr.id);
                      },
                      icon: const Icon(Icons.delete_outline_rounded, size: 18),
                    ),
                  ],
                ),
              ),
            ),
          if (domainTotalPages > 1)
            _buildInlineAdrPagination(
              context,
              keyPrefix: 'domain-adr',
              startIndex: domainStart,
              endIndex: domainEnd,
              totalCount: domainAdrs.length,
              currentPage: effectiveDomainPage,
              totalPages: domainTotalPages,
              onPageChanged: (p) => setState(() => _domainAdrPage = p),
            ),
        ],
        if (workspaceAcceptedAdrs.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'ADR transverses applicables (Workspace · ${workspaceAcceptedAdrs.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              color: colors.onSurfaceVariant,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 8),
          for (final adr in pagedWorkspaceAdrs)
            Card(
              elevation: 0,
              color: colors.surfaceContainerLow,
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                dense: true,
                leading: const Icon(Icons.public_rounded, size: 18),
                title: Text('${adr.code} · ${adr.title}'),
                subtitle: Text(
                  adr.decision.isEmpty ? adr.context : adr.decision,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            ),
          if (workspaceTotalPages > 1)
            _buildInlineAdrPagination(
              context,
              keyPrefix: 'domain-workspace-adr',
              startIndex: workspaceStart,
              endIndex: workspaceEnd,
              totalCount: workspaceAcceptedAdrs.length,
              currentPage: effectiveWorkspacePage,
              totalPages: workspaceTotalPages,
              onPageChanged: (p) => setState(() => _workspaceAdrPage = p),
            ),
        ],
      ],
    );
  }

  Widget _buildInlineAdrPagination(
    BuildContext context, {
    required String keyPrefix,
    required int startIndex,
    required int endIndex,
    required int totalCount,
    required int currentPage,
    required int totalPages,
    required ValueChanged<int> onPageChanged,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final canPrev = currentPage > 0;
    final canNext = currentPage < totalPages - 1;
    return Padding(
      key: ValueKey('$keyPrefix-pagination-bar'),
      padding: const EdgeInsets.only(top: 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.end,
        children: [
          Text(
            '${startIndex + 1}–$endIndex sur $totalCount',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(width: 8),
          IconButton(
            key: ValueKey('$keyPrefix-page-prev-btn'),
            tooltip: 'Page précédente',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: canPrev ? () => onPageChanged(currentPage - 1) : null,
            icon: const Icon(Icons.chevron_left_rounded),
          ),
          Text(
            'Page ${currentPage + 1} / $totalPages',
            key: ValueKey('$keyPrefix-pagination-page'),
            style: theme.textTheme.labelMedium?.copyWith(
              fontWeight: FontWeight.w600,
            ),
          ),
          IconButton(
            key: ValueKey('$keyPrefix-page-next-btn'),
            tooltip: 'Page suivante',
            visualDensity: VisualDensity.compact,
            iconSize: 18,
            onPressed: canNext ? () => onPageChanged(currentPage + 1) : null,
            icon: const Icon(Icons.chevron_right_rounded),
          ),
        ],
      ),
    );
  }

  Future<void> _editDomain(
    BuildContext context, {
    FunctionalDomain? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final code = TextEditingController(text: existing?.domainCode ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    final description = TextEditingController(
      text: existing?.description ?? '',
    );
    final active = ValueNotifier<bool>(existing?.isActive ?? true);
    final availableStacks = widget.controller.domainCatalog.techStacks;
    final selectedStackId = ValueNotifier<String?>(
      existing == null
          ? availableStacks.firstOrNull?.id
          : (availableStacks.any((s) => s.id == existing.techStackId)
                ? existing.techStackId
                : null),
    );
    final result = await showDialog<FunctionalDomain>(
      context: context,
      builder: (dialogContext) => _DialogDisposalScope(
        disposables: [code, name, description, active, selectedStackId],
        child: AlertDialog(
          title: Text(
            existing == null
                ? 'Nouveau domaine applicatif'
                : 'Modifier le domaine applicatif',
          ),
          content: SizedBox(
            width: double.maxFinite,
            child: Form(
              key: formKey,
              child: ListView(
                shrinkWrap: true,
                children: [
                  TextFormField(
                    key: const ValueKey('domain-code-field'),
                    controller: code,
                    decoration: const InputDecoration(
                      labelText: 'Code canonique',
                      hintText: 'billing-domain',
                      helperText: 'kebab-case, 2 à 64 caractères',
                    ),
                    validator: (value) =>
                        _validateCode(value, 'domaine applicatif'),
                  ),
                  TextFormField(
                    key: const ValueKey('domain-name-field'),
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nom'),
                    validator: (value) => (value?.trim().length ?? 0) < 2
                        ? 'Nom requis (2 caractères minimum).'
                        : null,
                  ),
                  TextFormField(
                    controller: description,
                    maxLines: 3,
                    decoration: const InputDecoration(
                      labelText: 'Description métier',
                    ),
                  ),
                  const SizedBox(height: 8),
                  ValueListenableBuilder<String?>(
                    valueListenable: selectedStackId,
                    builder: (context, value, _) =>
                        DropdownButtonFormField<String?>(
                          key: const ValueKey('domain-tech-stack-field'),
                          isExpanded: true,
                          initialValue: value,
                          decoration: const InputDecoration(
                            labelText: 'Stack technique (prompts Build)',
                            icon: Icon(Icons.layers_rounded),
                          ),
                          items: [
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text(
                                'Aucune stack',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                            for (final stack in availableStacks)
                              DropdownMenuItem<String?>(
                                value: stack.id,
                                child: Text(
                                  '${stack.name} (${stack.code})',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                          ],
                          onChanged: (next) => selectedStackId.value = next,
                        ),
                  ),
                  ValueListenableBuilder<bool>(
                    valueListenable: active,
                    builder: (context, value, _) => SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Domaine applicatif actif'),
                      value: value,
                      onChanged: (next) => active.value = next,
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('domain-save-btn'),
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                final duplicate = widget.controller.domainCatalog.domains.any(
                  (item) =>
                      item.domainCode == code.text.trim() &&
                      item.id != existing?.id,
                );
                if (duplicate) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text(
                        'Ce code de domaine applicatif existe déjà.',
                      ),
                    ),
                  );
                  return;
                }
                Navigator.pop(
                  dialogContext,
                  FunctionalDomain(
                    id: existing?.id ?? 'domain_${shortid.generate()}',
                    domainCode: code.text.trim(),
                    name: name.text.trim(),
                    description: description.text.trim(),
                    isActive: active.value,
                    techStackId: selectedStackId.value,
                    promptsExportDirectory: existing?.promptsExportDirectory,
                    contracts: existing?.contracts,
                    useCaseOrchestration: existing?.useCaseOrchestration,
                  ),
                );
              },
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final catalog = widget.controller.domainCatalog;
    await _updateDomain(
      catalog,
      result,
      existing == null ? DomainAuditAction.create : DomainAuditAction.update,
    );
    if (existing == null && mounted) {
      _selectDomain(result.id);
    }
  }

  Future<void> _updateDomain(
    DomainCatalog catalog,
    FunctionalDomain domain,
    DomainAuditAction action,
  ) async {
    final now = DateTime.now().toUtc();
    final next = catalog.copyWith(
      domains: [
        for (final item in catalog.domains)
          if (item.id == domain.id) domain else item,
        if (!catalog.domains.any((item) => item.id == domain.id)) domain,
      ],
    );
    await _saveCatalog(
      _withAudit(
        next,
        _audit(
          domain.id,
          action: action,
          details: action == DomainAuditAction.create
              ? 'Domaine applicatif créé.'
              : 'Domaine applicatif modifié.',
        ),
      ).copyWith(updatedAt: now),
    );
  }

  Future<void> _deleteDomain(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) async {
    final environments = catalog.environments
        .where((item) => item.domainId == domain.id)
        .length;
    final services = catalog.microservices
        .where((item) => item.domainId == domain.id)
        .length;
    if (environments + services > 0) {
      _notice(
        'Suppression impossible : $environments environnement(s) et $services applicatif(s) sont encore rattachés.',
      );
      return;
    }
    if (!await _confirm(
      context,
      'Supprimer le domaine applicatif « ${domain.name} » ?',
    )) {
      return;
    }
    final cleaned = catalog.withoutDomainArchitectureReferences(domain.id);
    final next = cleaned.copyWith(
      domains: cleaned.domains.where((item) => item.id != domain.id).toList(),
      auditLog: [
        ...cleaned.auditLog,
        _audit(
          domain.id,
          action: DomainAuditAction.delete,
          details: 'Domaine applicatif supprimé.',
        ),
      ],
      updatedAt: DateTime.now().toUtc(),
    );
    await _saveCatalog(next);
    if (mounted) _selectDomain(null);
  }

  Future<void> _editEnvironment(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain, {
    LogicalEnvironment? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final code = TextEditingController(text: existing?.environmentCode ?? '');
    final name = TextEditingController(text: existing?.name ?? '');
    final description = TextEditingController(
      text: existing?.description ?? '',
    );
    var status = existing?.status ?? LogicalEnvironmentStatus.active;
    final result = await showDialog<LogicalEnvironment>(
      context: context,
      builder: (dialogContext) => _DialogDisposalScope(
        disposables: [code, name, description],
        child: StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              existing == null
                  ? 'Créer un environnement'
                  : 'Modifier l’environnement',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: Form(
                key: formKey,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    TextFormField(
                      key: const ValueKey('environment-code-field'),
                      controller: code,
                      decoration: const InputDecoration(
                        labelText: 'Code',
                        hintText: 'review-pr-12',
                        helperText: 'kebab-case, unique dans le domaine applicatif',
                      ),
                      validator: (value) =>
                          _validateCode(value, 'environnement'),
                    ),
                    TextFormField(
                      key: const ValueKey('environment-name-field'),
                      controller: name,
                      decoration: const InputDecoration(labelText: 'Nom'),
                      validator: (value) => (value?.trim().length ?? 0) < 2
                          ? 'Nom requis (2 caractères minimum).'
                          : null,
                    ),
                    TextFormField(
                      controller: description,
                      maxLines: 3,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                      ),
                    ),
                    DropdownButtonFormField<LogicalEnvironmentStatus>(
                      initialValue: status,
                      decoration: const InputDecoration(labelText: 'Statut'),
                      items: [
                        for (final item in LogicalEnvironmentStatus.values)
                          DropdownMenuItem(value: item, child: Text(item.name)),
                      ],
                      onChanged: (value) {
                        if (value != null) setDialogState(() => status = value);
                      },
                    ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('environment-save-btn'),
                onPressed: () {
                  if (!formKey.currentState!.validate()) return;
                  final duplicate = widget.controller.domainCatalog.environments
                      .any(
                        (item) =>
                            item.domainId == domain.id &&
                            item.environmentCode == code.text.trim() &&
                            item.id != existing?.id,
                      );
                  if (duplicate) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('Ce code existe déjà dans ce domaine.'),
                      ),
                    );
                    return;
                  }
                  Navigator.pop(
                    dialogContext,
                    LogicalEnvironment(
                      id: existing?.id ?? 'env_${shortid.generate()}',
                      domainId: domain.id,
                      environmentCode: code.text.trim(),
                      name: name.text.trim(),
                      description: description.text.trim(),
                      status: status,
                      isCloned: existing?.isCloned ?? false,
                      sourceEnvironmentId: existing?.sourceEnvironmentId,
                    ),
                  );
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final current = widget.controller.domainCatalog;
    final exists = current.environments.any((item) => item.id == result.id);
    final next = current.copyWith(
      environments: [
        for (final item in current.environments)
          if (item.id == result.id) result else item,
        if (!exists) result,
      ],
    );
    await _saveCatalog(
      _withAudit(
        next,
        _audit(
          domain.id,
          action: exists ? DomainAuditAction.update : DomainAuditAction.create,
          environmentId: result.id,
          details: exists ? 'Environnement modifié.' : 'Environnement créé.',
        ),
      ),
    );
  }

  Future<void> _deleteEnvironment(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    LogicalEnvironment environment,
    int configurationCount,
  ) async {
    final cloneCount = catalog.environments
        .where((item) => item.sourceEnvironmentId == environment.id)
        .length;
    if (configurationCount > 0 || cloneCount > 0) {
      _notice(
        'Suppression impossible : $configurationCount entrée(s) de configuration et $cloneCount clone(s) dépendent encore de cet environnement.',
      );
      return;
    }
    if (!await _confirm(
      context,
      'Supprimer l’environnement « ${environment.name} » ?',
    )) {
      return;
    }
    final next = catalog.copyWith(
      environments: catalog.environments
          .where((item) => item.id != environment.id)
          .toList(),
      auditLog: [
        ...catalog.auditLog,
        _audit(
          domain.id,
          action: DomainAuditAction.delete,
          environmentId: environment.id,
          details: 'Environnement supprimé.',
        ),
      ],
      updatedAt: DateTime.now().toUtc(),
    );
    await _saveCatalog(next);
  }

  Future<void> _cloneEnvironment(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    LogicalEnvironment source,
  ) async {
    final formKey = GlobalKey<FormState>();
    final code = TextEditingController();
    final name = TextEditingController();
    final result = await showDialog<({String code, String name})>(
      context: context,
      builder: (dialogContext) => _DialogDisposalScope(
        disposables: [code, name],
        child: AlertDialog(
          title: Text('Cloner ${source.name}'),
          content: SizedBox(
            width: double.maxFinite,
            child: Form(
              key: formKey,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  TextFormField(
                    controller: code,
                    decoration: const InputDecoration(
                      labelText: 'Code cible',
                      hintText: 'feature-auth',
                    ),
                    validator: (value) => _validateCode(value, 'environnement'),
                  ),
                  TextFormField(
                    controller: name,
                    decoration: const InputDecoration(labelText: 'Nom cible'),
                    validator: (value) =>
                        (value?.trim().length ?? 0) < 2 ? 'Nom requis.' : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('environment-clone-confirm-btn'),
              onPressed: () {
                if (!formKey.currentState!.validate()) return;
                final duplicate = widget.controller.domainCatalog.environments
                    .any(
                      (item) =>
                          item.domainId == domain.id &&
                          item.environmentCode == code.text.trim(),
                    );
                if (duplicate) {
                  ScaffoldMessenger.of(dialogContext).showSnackBar(
                    const SnackBar(
                      content: Text('Ce code existe déjà dans ce domaine.'),
                    ),
                  );
                  return;
                }
                Navigator.pop(dialogContext, (
                  code: code.text.trim(),
                  name: name.text.trim(),
                ));
              },
              child: const Text('Cloner'),
            ),
          ],
        ),
      ),
    );
    if (result == null || !mounted) return;
    final current = widget.controller.domainCatalog;
    final cloneId = 'env_${shortid.generate()}';
    final clone = LogicalEnvironment(
      id: cloneId,
      domainId: domain.id,
      environmentCode: result.code,
      name: result.name,
      description: 'Cloné depuis ${source.environmentCode}.',
      isCloned: true,
      sourceEnvironmentId: source.id,
    );
    final clonedEntries = [
      for (final entry in current.configurationEntries.where(
        (item) => item.environmentId == source.id,
      ))
        ConfigurationEntry(
          id: 'config_${shortid.generate()}',
          domainId: entry.domainId,
          environmentId: cloneId,
          microserviceId: entry.microserviceId,
          configKey: entry.configKey,
          entryType: entry.entryType,
          plainValue: entry.entryType == ConfigurationEntryType.plainVariable
              ? entry.plainValue
              : null,
          isInitialized:
              entry.entryType == ConfigurationEntryType.plainVariable,
          description: entry.description,
        ),
    ];
    await _saveCatalog(
      _withAudit(
        current.copyWith(
          environments: [...current.environments, clone],
          configurationEntries: [
            ...current.configurationEntries,
            ...clonedEntries,
          ],
        ),
        _audit(
          domain.id,
          action: DomainAuditAction.clone,
          environmentId: cloneId,
          details:
              'Clonage de ${source.environmentCode} ; ${clonedEntries.where((item) => item.entryType == ConfigurationEntryType.secret).length} secret(s) à réinitialiser.',
        ),
      ),
    );
  }

  Future<void> _toggleApplicatifActive(
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice service,
    bool nextActive,
  ) async {
    final updated = service.copyWith(isActive: nextActive);
    await _saveCatalog(
      _withAudit(
        catalog.copyWith(
          microservices: [
            for (final item in catalog.microservices)
              if (item.id == service.id) updated else item,
          ],
        ),
        _audit(
          domain.id,
          action: DomainAuditAction.update,
          details:
              'Applicatif « ${service.name} » (${service.kind.shortLabel}) ${nextActive ? 'activé' : 'désactivé'}.',
        ),
      ),
    );
  }

  Future<void> _editApplicatif(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain, {
    Microservice? existing,
    DomainSystemKind? defaultKind,
  }) async {
    final formKey = GlobalKey<FormState>();
    final name = TextEditingController(text: existing?.name ?? '');
    final code = TextEditingController(text: existing?.serviceCode ?? '');
    final vendor = TextEditingController(text: existing?.vendor ?? '');
    final description = TextEditingController(
      text: existing?.description ?? '',
    );
    var selectedKind =
        existing?.kind ?? defaultKind ?? DomainSystemKind.microservice;
    var isActive = existing?.isActive ?? true;
    var codeManuallyEdited = existing != null;
    final availableStacks = catalog.techStacks;
    final domainStack = catalog.techStackForDomain(domain);
    String? selectedStackId = existing?.techStackId;
    if (selectedStackId != null &&
        !availableStacks.any((s) => s.id == selectedStackId)) {
      selectedStackId = null;
    }
    if (selectedKind.isOffTheShelf) {
      selectedStackId = null;
    }

    final result = await showDialog<Microservice>(
      context: context,
      builder: (dialogContext) => _DialogDisposalScope(
        disposables: [name, code, vendor, description],
        child: StatefulBuilder(
          builder: (dialogContext, setLocal) {
            final theme = Theme.of(dialogContext);
            final colors = theme.colorScheme;
            return AlertDialog(
              title: Text(
                existing == null
                    ? 'Nouvel applicatif'
                    : 'Modifier « ${existing.name} »',
              ),
              content: SizedBox(
                width: double.maxFinite,
                child: Form(
                  key: formKey,
                  child: SingleChildScrollView(
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      spacing: 10,
                      children: [
                        DropdownButtonFormField<DomainSystemKind>(
                          key: const ValueKey('applicatif-kind-field'),
                          initialValue: selectedKind,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Type d’applicatif *',
                          ),
                          items: [
                            for (final kind in DomainSystemKind.values)
                              DropdownMenuItem(
                                value: kind,
                                child: Row(
                                  children: [
                                    Icon(
                                      _iconForApplicatifKind(kind),
                                      size: 17,
                                    ),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        kind.label,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                          onChanged: (v) {
                            if (v == null) return;
                            setLocal(() {
                              selectedKind = v;
                              if (selectedKind.isOffTheShelf) {
                                selectedStackId = null;
                              }
                            });
                          },
                        ),
                        if (selectedKind.isOffTheShelf)
                          Container(
                            padding: const EdgeInsets.all(10),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest.withValues(
                                alpha: 0.55,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              selectedKind.isExternal
                                  ? 'Cette application externe sera proposée comme système externe (EXT-*) dans l’Event Storming.'
                                  : 'Cet outil open-source pourra être importé comme système externe (EXT-*) dans l’Event Storming.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ),
                        TextFormField(
                          key: const ValueKey('applicatif-name-field'),
                          controller: name,
                          decoration: InputDecoration(
                            labelText: 'Nom affiché *',
                            hintText: switch (selectedKind) {
                              DomainSystemKind.externalApp => 'Stripe Paiement',
                              DomainSystemKind.openSourceTool => 'Keycloak IAM',
                              DomainSystemKind.webFront => 'Portail Client Web',
                              DomainSystemKind.mobileApp =>
                                'App Mobile Boutique',
                              DomainSystemKind.bff => 'BFF Mobile Checkout',
                              DomainSystemKind.microservice =>
                                'Service Commandes',
                              DomainSystemKind.monolith =>
                                'Cœur ERP Commandes',
                            },
                          ),
                          validator: (value) => (value?.trim().length ?? 0) < 2
                              ? 'Nom requis (2 caractères minimum).'
                              : null,
                          onChanged: (val) {
                            if (!codeManuallyEdited && val.trim().isNotEmpty) {
                              code.text = SystemsServicesAiAgent
                                  .normalizeKebabCode(val);
                            }
                          },
                        ),
                        TextFormField(
                          key: const ValueKey('applicatif-code-field'),
                          controller: code,
                          decoration: InputDecoration(
                            labelText: 'Code technique (kebab-case) *',
                            hintText: selectedKind.isOpenSourceTool
                                ? 'keycloak-iam'
                                : 'order-api',
                          ),
                          validator: (value) =>
                              _validateCode(value, 'applicatif'),
                          onChanged: (_) => codeManuallyEdited = true,
                        ),
                        TextFormField(
                          key: const ValueKey('applicatif-vendor-field'),
                          controller: vendor,
                          decoration: InputDecoration(
                            labelText: selectedKind.isExternal
                                ? 'Fournisseur / Éditeur tiers'
                                : (selectedKind.isOpenSourceTool
                                      ? 'Projet / Communauté / Licence'
                                      : 'Équipe / Éditeur responsable (optionnel)'),
                            hintText: selectedKind.isExternal
                                ? 'Stripe, SendGrid, SAP…'
                                : (selectedKind.isOpenSourceTool
                                      ? 'Apache 2.0, MIT…'
                                      : 'Squad Commandes'),
                          ),
                        ),
                        if (!selectedKind.isOffTheShelf &&
                            availableStacks.isNotEmpty)
                          DropdownButtonFormField<String?>(
                            key: const ValueKey('applicatif-stack-field'),
                            initialValue: selectedStackId,
                            isExpanded: true,
                            decoration: const InputDecoration(
                              labelText: 'Stack technique (optionnel)',
                            ),
                            items: [
                              DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  domainStack != null
                                      ? 'Hériter du domaine applicatif (${domainStack.name})'
                                      : 'Aucune stack spécifique',
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              for (final stack in availableStacks)
                                DropdownMenuItem<String?>(
                                  value: stack.id,
                                  child: Text(
                                    '${stack.name} (${stack.code})',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (v) =>
                                setLocal(() => selectedStackId = v),
                          ),
                        TextFormField(
                          key: const ValueKey('applicatif-description-field'),
                          controller: description,
                          decoration: const InputDecoration(
                            labelText: 'Description / Responsabilité',
                          ),
                          maxLines: 3,
                        ),
                        SwitchListTile(
                          key: const ValueKey('applicatif-active-field'),
                          contentPadding: EdgeInsets.zero,
                          dense: true,
                          title: const Text('Applicatif actif'),
                          value: isActive,
                          onChanged: (v) => setLocal(() => isActive = v),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              actions: [
                TextButton(
                  onPressed: () => Navigator.pop(dialogContext),
                  child: const Text('Annuler'),
                ),
                FilledButton(
                  key: const ValueKey('applicatif-save-btn'),
                  onPressed: () {
                    if (!formKey.currentState!.validate()) return;
                    final duplicate = widget
                        .controller
                        .domainCatalog
                        .microservices
                        .any(
                          (item) =>
                              item.domainId == domain.id &&
                              item.serviceCode == code.text.trim() &&
                              item.id != existing?.id,
                        );
                    if (duplicate) {
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        const SnackBar(
                          content: Text('Ce code existe déjà dans ce domaine.'),
                        ),
                      );
                      return;
                    }
                    Navigator.pop(
                      dialogContext,
                      Microservice(
                        id: existing?.id ?? 'service_${shortid.generate()}',
                        domainId: domain.id,
                        serviceCode: code.text.trim(),
                        name: name.text.trim(),
                        kind: selectedKind,
                        description: description.text.trim(),
                        isActive: isActive,
                        techStackId: selectedKind.isOffTheShelf
                            ? null
                            : selectedStackId,
                        vendor: vendor.text.trim(),
                      ),
                    );
                  },
                  child: const Text('Enregistrer'),
                ),
              ],
            );
          },
        ),
      ),
    );
    if (result == null || !mounted) return;
    final current = widget.controller.domainCatalog;
    final exists = current.microservices.any((item) => item.id == result.id);
    final next = current.copyWith(
      microservices: [
        for (final item in current.microservices)
          if (item.id == result.id) result else item,
        if (!exists) result,
      ],
    );
    await _saveCatalog(
      _withAudit(
        next,
        _audit(
          domain.id,
          action: exists ? DomainAuditAction.update : DomainAuditAction.create,
          details: exists
              ? 'Applicatif « ${result.name} » (${result.kind.shortLabel}) modifié.'
              : 'Applicatif « ${result.name} » (${result.kind.shortLabel}) créé.',
        ),
      ),
    );
  }

  Future<void> _deleteApplicatif(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    Microservice service,
  ) async {
    final assigned = catalog.configurationEntries
        .where((entry) => entry.microserviceId == service.id)
        .length;
    if (assigned > 0) {
      _notice(
        'Suppression impossible : $assigned entrée(s) de configuration ciblent cet applicatif.',
      );
      return;
    }
    if (!await _confirm(
      context,
      'Supprimer l’applicatif « ${service.name} » (${service.kind.label}) ?',
    )) {
      return;
    }
    await _saveCatalog(
      _withAudit(
        catalog.withoutService(service.id),
        _audit(
          domain.id,
          action: DomainAuditAction.delete,
          details:
              'Applicatif « ${service.name} » (${service.kind.shortLabel}) supprimé.',
        ),
      ),
    );
  }

  Future<void> _editConfiguration(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    LogicalEnvironment environment,
    List<Microservice> services, {
    ConfigurationEntry? existing,
  }) async {
    final formKey = GlobalKey<FormState>();
    final key = TextEditingController(text: existing?.configKey ?? '');
    final value = TextEditingController(
      text: existing?.entryType == ConfigurationEntryType.plainVariable
          ? existing?.plainValue ?? ''
          : '',
    );
    final description = TextEditingController(
      text: existing?.description ?? '',
    );
    var type = existing?.entryType ?? ConfigurationEntryType.plainVariable;
    String? serviceId = existing?.microserviceId;
    final result = await showDialog<ConfigurationEntry>(
      context: context,
      builder: (dialogContext) => _DialogDisposalScope(
        disposables: [key, value, description],
        child: StatefulBuilder(
          builder: (context, setDialogState) => AlertDialog(
            title: Text(
              existing == null
                  ? 'Nouvelle configuration'
                  : 'Modifier ${existing.configKey}',
            ),
            content: SizedBox(
              width: double.maxFinite,
              child: Form(
                key: formKey,
                child: ListView(
                  shrinkWrap: true,
                  children: [
                    TextFormField(
                      key: const ValueKey('config-key-field'),
                      controller: key,
                      decoration: const InputDecoration(
                        labelText: 'Clé',
                        hintText: 'DATABASE_URL',
                        helperText: 'UPPER_SNAKE_CASE',
                      ),
                      validator: (raw) {
                        final text = raw?.trim() ?? '';
                        if (text.length < 2 ||
                            text.length > 128 ||
                            !RegExp(r'^[A-Z0-9]+(?:_[A-Z0-9]+)*$')
                                .hasMatch(text)) {
                          return 'Utilisez UPPER_SNAKE_CASE (ex. DATABASE_URL).';
                        }
                        final duplicate = widget
                            .controller
                            .domainCatalog
                            .configurationEntries
                            .any(
                              (entry) =>
                                  entry.id != existing?.id &&
                                  entry.domainId == domain.id &&
                                  entry.environmentId == environment.id &&
                                  entry.microserviceId == serviceId &&
                                  entry.configKey == text,
                            );
                        return duplicate
                            ? 'Cette clé existe déjà pour cette portée.'
                            : null;
                      },
                    ),
                    DropdownButtonFormField<ConfigurationEntryType>(
                      initialValue: type,
                      decoration: const InputDecoration(labelText: 'Type'),
                      items: const [
                        DropdownMenuItem(
                          value: ConfigurationEntryType.plainVariable,
                          child: Text('Variable en clair'),
                        ),
                        DropdownMenuItem(
                          value: ConfigurationEntryType.secret,
                          child: Text('Secret chiffré'),
                        ),
                      ],
                      onChanged: (next) {
                        if (next != null) setDialogState(() => type = next);
                      },
                    ),
                    DropdownButtonFormField<String?>(
                      initialValue: serviceId,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Portée applicative (facultatif)',
                      ),
                      items: [
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Domaine applicatif entier'),
                        ),
                        for (final service in services)
                          DropdownMenuItem<String?>(
                            value: service.id,
                            child: Text(
                              '${service.name} (${service.serviceCode})',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (next) =>
                          setDialogState(() => serviceId = next),
                    ),
                    TextFormField(
                      key: const ValueKey('config-value-field'),
                      controller: value,
                      obscureText: type == ConfigurationEntryType.secret,
                      maxLines: type == ConfigurationEntryType.secret ? 1 : 3,
                      decoration: InputDecoration(
                        labelText: type == ConfigurationEntryType.secret
                            ? 'Valeur secrète'
                            : 'Valeur',
                        helperText:
                            type == ConfigurationEntryType.secret &&
                                existing?.isInitialized == true
                            ? 'Laisser vide pour conserver la valeur actuelle.'
                            : null,
                      ),
                      validator: (raw) {
                        if (type == ConfigurationEntryType.secret &&
                            existing?.isInitialized != true &&
                            (raw?.isEmpty ?? true)) {
                          return 'Une valeur est requise pour initialiser ce secret.';
                        }
                        if (raw != null && raw.length > 2000) {
                          return 'Maximum 2000 caractères.';
                        }
                        return null;
                      },
                    ),
                    TextFormField(
                      controller: description,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description',
                      ),
                    ),
                    if (type == ConfigurationEntryType.secret)
                      const Padding(
                        padding: EdgeInsets.only(top: 8),
                        child: Text(
                          'La valeur sera chiffrée avant sa persistance et masquée dans le catalogue.',
                        ),
                      ),
                  ],
                ),
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('config-save-btn'),
                onPressed: () async {
                  if (!formKey.currentState!.validate()) return;
                  final rawValue = value.text;
                  String? plainValue;
                  String? encryptedValue;
                  var initialized = true;
                  if (type == ConfigurationEntryType.plainVariable) {
                    plainValue = rawValue;
                  } else if (rawValue.isNotEmpty) {
                    try {
                      encryptedValue = await _cipher.encrypt(rawValue);
                    } on Exception catch (error) {
                      if (!dialogContext.mounted) return;
                      ScaffoldMessenger.of(dialogContext).showSnackBar(
                        SnackBar(
                          content: Text('Chiffrement impossible : $error'),
                        ),
                      );
                      return;
                    }
                  } else if (existing?.isInitialized == true) {
                    encryptedValue = existing!.encryptedValue;
                  } else {
                    initialized = false;
                  }
                  if (existing != null && type == existing.entryType) {
                    if (type == ConfigurationEntryType.secret &&
                        rawValue.isEmpty) {
                      encryptedValue = existing.encryptedValue;
                      initialized = existing.isInitialized;
                    } else if (type == ConfigurationEntryType.plainVariable &&
                        rawValue.isEmpty) {
                      plainValue = '';
                    }
                  }
                  final entry = ConfigurationEntry(
                    id: existing?.id ?? 'config_${shortid.generate()}',
                    domainId: domain.id,
                    environmentId: environment.id,
                    microserviceId: serviceId,
                    configKey: key.text.trim(),
                    entryType: type,
                    plainValue: plainValue,
                    encryptedValue: encryptedValue,
                    isInitialized: initialized,
                    description: description.text.trim(),
                  );
                  try {
                    entry.validate();
                  } on FormatException catch (error) {
                    if (!dialogContext.mounted) return;
                    ScaffoldMessenger.of(dialogContext)
                        .showSnackBar(SnackBar(content: Text(error.message)));
                    return;
                  }
                  if (dialogContext.mounted) {
                    Navigator.pop(dialogContext, entry);
                  }
                },
                child: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
    if (result == null || !mounted) return;
    final current = widget.controller.domainCatalog;
    final exists = current.configurationEntries.any(
      (item) => item.id == result.id,
    );
    final next = current.copyWith(
      configurationEntries: [
        for (final item in current.configurationEntries)
          if (item.id == result.id) result else item,
        if (!exists) result,
      ],
    );
    await _saveCatalog(
      _withAudit(
        next,
        _audit(
          domain.id,
          action: exists ? DomainAuditAction.update : DomainAuditAction.create,
          environmentId: environment.id,
          targetKey: result.configKey,
          isSecret: result.entryType == ConfigurationEntryType.secret,
          details: exists
              ? (result.entryType == ConfigurationEntryType.secret
                    ? 'Valeur du secret mise à jour (masquée).'
                    : 'Variable de configuration modifiée.')
              : (result.entryType == ConfigurationEntryType.secret
                    ? 'Secret créé (valeur masquée).'
                    : 'Variable de configuration créée.'),
        ),
      ),
    );
  }

  Future<void> _deleteConfiguration(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
    LogicalEnvironment environment,
    ConfigurationEntry entry,
  ) async {
    if (!await _confirm(context, 'Supprimer la clé ${entry.configKey} ?')) {
      return;
    }
    await _saveCatalog(
      _withAudit(
        catalog.copyWith(
          configurationEntries: catalog.configurationEntries
              .where((item) => item.id != entry.id)
              .toList(),
        ),
        _audit(
          domain.id,
          action: DomainAuditAction.delete,
          environmentId: environment.id,
          targetKey: entry.configKey,
          isSecret: entry.entryType == ConfigurationEntryType.secret,
          details: entry.entryType == ConfigurationEntryType.secret
              ? 'Secret supprimé (valeur masquée).'
              : 'Variable de configuration supprimée.',
        ),
      ),
    );
  }

  Future<void> _showDesignSpecExportDialog(
    BuildContext context,
    DomainCatalog catalog,
    FunctionalDomain domain,
  ) async {
    final sep = Platform.pathSeparator;
    String defaultExportPathFor(DomainIterationSnapshot? snapshot) =>
        '${widget.controller.workspaceDirectory.path}${sep}exports$sep'
        '${DomainDesignSpecExporter.defaultFileName(domain, snapshot: snapshot)}';

    final snapshots = [...domain.iterationSnapshots]
      ..sort((a, b) => b.iterationNumber.compareTo(a.iterationNumber));
    String? selectedSnapshotId;
    var lastAutoPath = defaultExportPathFor(null);
    final filePathController = TextEditingController(text: lastAutoPath);

    DomainIterationSnapshot? resolveSnapshot(String? id) =>
        id == null ? null : snapshots.where((s) => s.id == id).firstOrNull;

    await showDialog<void>(
      context: context,
      builder: (dialogContext) => _DialogDisposalScope(
        disposables: [filePathController],
        child: StatefulBuilder(
          builder: (dialogContext, setDialogState) => AlertDialog(
            key: const ValueKey('domain-export-design-spec-dialog'),
            title: Text('Exporter Spec Design · ${domain.domainCode}'),
            content: SizedBox(
              width: double.maxFinite,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Génère le bundle JSON portable du domaine applicatif '
                    '(les valeurs chiffrées des secrets sont automatiquement exclues).',
                    style: Theme.of(dialogContext).textTheme.bodySmall,
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    key: const ValueKey('domain-export-source-dropdown'),
                    isExpanded: true,
                    initialValue: selectedSnapshotId,
                    decoration: const InputDecoration(
                      labelText: 'Source à exporter',
                    ),
                    items: [
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text(
                          'État courant du domaine applicatif',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      for (final snap in snapshots)
                        DropdownMenuItem<String?>(
                          value: snap.id,
                          child: Text(
                            'Itération ${snap.iterationNumber} — ${snap.label}',
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                    ],
                    onChanged: (nextId) {
                      final nextAutoPath = defaultExportPathFor(
                        resolveSnapshot(nextId),
                      );
                      final currentText = filePathController.text.trim();
                      if (currentText.isEmpty || currentText == lastAutoPath) {
                        filePathController.text = nextAutoPath;
                      }
                      lastAutoPath = nextAutoPath;
                      setDialogState(() => selectedSnapshotId = nextId);
                    },
                  ),
                  const SizedBox(height: 12),
                  TextFormField(
                    key: const ValueKey('domain-export-file-path-field'),
                    controller: filePathController,
                    decoration: const InputDecoration(
                      labelText: 'Fichier cible',
                      helperText:
                          'Chemin d’enregistrement (<workspace>/exports/<fichier>)',
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.pop(dialogContext),
                child: const Text('Annuler'),
              ),
              OutlinedButton.icon(
                key: const ValueKey('domain-export-copy-json-btn'),
                onPressed: () async {
                  final jsonText = DomainDesignSpecExporter.exportToPrettyJson(
                    domain: domain,
                    catalog: catalog,
                    snapshot: resolveSnapshot(selectedSnapshotId),
                    modelPreferences: widget.controller.modelPreferences,
                  );
                  await Clipboard.setData(ClipboardData(text: jsonText));
                  if (!dialogContext.mounted) return;
                  Navigator.pop(dialogContext);
                  _notice(
                    'Spécification Design copiée dans le presse-papiers.',
                  );
                },
                icon: const Icon(Icons.copy_rounded, size: 17),
                label: const Text('Copier le JSON'),
              ),
              FilledButton.icon(
                key: const ValueKey('domain-export-save-file-btn'),
                onPressed: () async {
                  final targetPath = filePathController.text.trim();
                  if (targetPath.isEmpty) {
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      const SnackBar(
                        content: Text('Veuillez indiquer un chemin de fichier.'),
                      ),
                    );
                    return;
                  }
                  try {
                    final saved = await DomainDesignSpecExporter.exportToFile(
                      targetFile: File(targetPath),
                      domain: domain,
                      catalog: catalog,
                      snapshot: resolveSnapshot(selectedSnapshotId),
                      modelPreferences: widget.controller.modelPreferences,
                    );
                    if (!dialogContext.mounted) return;
                    Navigator.pop(dialogContext);
                    _notice(
                      'Spécification Design enregistrée dans ${saved.path}.',
                    );
                  } on Exception catch (error) {
                    if (!dialogContext.mounted) return;
                    ScaffoldMessenger.of(dialogContext).showSnackBar(
                      SnackBar(
                        content: Text(
                          'Impossible d’enregistrer le fichier : $error',
                        ),
                      ),
                    );
                  }
                },
                icon: const Icon(Icons.save_alt_rounded, size: 17),
                label: const Text('Enregistrer'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showEnvExport(
    BuildContext context,
    List<ConfigurationEntry> entries,
    LogicalEnvironment environment,
  ) async {
    final text = DomainEnvExporter.toEnv(entries);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Export .env · ${environment.environmentCode}'),
        content: SizedBox(
          width: double.maxFinite,
          child: SelectableText(
            text.isEmpty ? 'Aucune variable à exporter.' : text,
            key: const ValueKey('domain-env-export-content'),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(dialogContext),
            child: const Text('Fermer'),
          ),
          if (text.isNotEmpty)
            FilledButton.icon(
              key: const ValueKey('domain-env-export-copy-btn'),
              onPressed: () async {
                await Clipboard.setData(ClipboardData(text: text));
                if (!dialogContext.mounted) return;
                Navigator.pop(dialogContext);
                _notice('Export .env copié dans le presse-papiers.');
              },
              icon: const Icon(Icons.copy_rounded, size: 17),
              label: const Text('Copier'),
            ),
        ],
      ),
    );
  }

  Future<bool> _confirm(BuildContext context, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialogContext, false),
              child: const Text('Annuler'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialogContext, true),
              child: const Text('Confirmer'),
            ),
          ],
        ),
      ) ??
      false;

  void _notice(String message) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(content: Text(message), behavior: SnackBarBehavior.floating),
      );
  }

  static String? _validateCode(String? raw, String kind) {
    final code = raw?.trim() ?? '';
    if (code.length < 2 ||
        code.length > 64 ||
        !RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$').hasMatch(code)) {
      return 'Code de $kind invalide : kebab-case (2 à 64 caractères).';
    }
    return null;
  }
}

class _ApplicatifBadge extends StatelessWidget {
  const _ApplicatifBadge({
    required this.icon,
    required this.label,
    required this.foreground,
    required this.background,
    this.borderColor,
    this.iconSize = 13,
    this.onTap,
    super.key,
  });

  final IconData icon;
  final String label;
  final Color foreground;
  final Color background;
  final Color? borderColor;
  final double iconSize;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(8),
        border: borderColor != null ? Border.all(color: borderColor!) : null,
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: iconSize, color: foreground),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Tooltip(
      message: 'Cliquer pour voir la cause de l’alerte',
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: pill,
        ),
      ),
    );
  }
}

class _DomainEmptyCard extends StatelessWidget {
  const _DomainEmptyCard({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) => Card(
    elevation: 0,
    child: Padding(
      padding: const EdgeInsets.all(20),
      child: Text(message, textAlign: TextAlign.center),
    ),
  );
}

class _DialogDisposalScope extends StatefulWidget {
  const _DialogDisposalScope({required this.disposables, required this.child});

  final List<ChangeNotifier> disposables;
  final Widget child;

  @override
  State<_DialogDisposalScope> createState() => _DialogDisposalScopeState();
}

class _DialogDisposalScopeState extends State<_DialogDisposalScope> {
  @override
  void dispose() {
    for (final disposable in widget.disposables) {
      disposable.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

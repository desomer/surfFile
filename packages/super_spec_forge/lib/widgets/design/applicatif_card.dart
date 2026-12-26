/// Carte mutualisée d'un applicatif ([ApplicatifCard]), chip d'accès aux
/// Fonctions applicatives ([ApplicatifCapabilitiesChip]) et dialogue partagé
/// des impacts ADR ([showApplicatifAdrImpactsDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../../services/event_storming_operations.dart';
import '../spec_anomaly_dialog.dart';
import '../workspace/event_storming/event_storming_step_column.dart'
    show EventStormPostItColors;

Color _adrStatusColor(AdrStatus status, ColorScheme colors) => switch (status) {
  AdrStatus.proposed => colors.tertiary,
  AdrStatus.accepted => Colors.green.shade700,
  AdrStatus.rejected => colors.error,
  AdrStatus.deprecated => colors.outline,
  AdrStatus.superseded => Colors.deepOrange.shade700,
};

/// Variante d'affichage d'[ApplicatifCard].
enum ApplicatifCardVariant {
  /// Carte détaillée utilisée dans la Gestion des domaines applicatifs
  /// (icône 40×40, badge de type, statut, séparateur et pied de métadonnées).
  detailed,

  /// Carte compacte utilisée dans l'atelier Applicatifs où les applicatifs
  /// sont déjà regroupés par catégorie.
  compact,
}

/// Retourne l'icône Material associée à un [DomainSystemKind].
IconData iconForApplicatifKind(DomainSystemKind kind) => switch (kind) {
  DomainSystemKind.externalApp => Icons.public_rounded,
  DomainSystemKind.openSourceTool => Icons.handyman_rounded,
  DomainSystemKind.webFront => Icons.web_rounded,
  DomainSystemKind.mobileApp => Icons.smartphone_rounded,
  DomainSystemKind.bff => Icons.mediation_rounded,
  DomainSystemKind.microservice => Icons.dns_outlined,
  DomainSystemKind.monolith => Icons.apartment_rounded,
  DomainSystemKind.worker => Icons.terminal_rounded,
  DomainSystemKind.dataStore => Icons.storage_rounded,
  DomainSystemKind.messaging => Icons.hub_rounded,
};

/// Retourne la couleur d'accent associée à un [DomainSystemKind].
Color accentForApplicatifKind(
  DomainSystemKind kind,
  ColorScheme colors,
  bool isDark,
) => switch (kind) {
  DomainSystemKind.externalApp =>
    EventStormPostItColors.externalSystem(isDark).foreground,
  DomainSystemKind.openSourceTool ||
  DomainSystemKind.dataStore ||
  DomainSystemKind.messaging => colors.tertiary,
  DomainSystemKind.webFront || DomainSystemKind.mobileApp => colors.secondary,
  DomainSystemKind.bff ||
  DomainSystemKind.microservice ||
  DomainSystemKind.monolith ||
  DomainSystemKind.worker => colors.primary,
};

/// Retourne le libellé de famille fonctionnelle associé à un [DomainSystemKind].
String familyLabelForApplicatifKind(DomainSystemKind kind) => switch (kind) {
  DomainSystemKind.externalApp => 'Externe',
  DomainSystemKind.openSourceTool => 'Open-Source',
  DomainSystemKind.dataStore => 'Données & Stockage',
  DomainSystemKind.messaging => 'Messaging / Bus',
  DomainSystemKind.webFront || DomainSystemKind.mobileApp => 'Frontend',
  DomainSystemKind.bff ||
  DomainSystemKind.microservice ||
  DomainSystemKind.monolith ||
  DomainSystemKind.worker => 'Backend',
};

/// Bouton compact permettant d'ouvrir et de consulter les Fonctions
/// applicatives (Application Functions) d'un [Microservice].
class ApplicatifCapabilitiesChip extends StatelessWidget {
  /// Crée le chip pour l'applicatif [service].
  const ApplicatifCapabilitiesChip({
    required this.service,
    required this.onPressed,
    super.key,
  });

  /// Applicatif ciblé.
  final Microservice service;

  /// Callback exécuté lors du clic.
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final hasCapabilities = service.capabilities.isNotEmpty;
    final foreground = hasCapabilities
        ? colors.onTertiaryContainer
        : colors.primary;

    return ActionChip(
      visualDensity: VisualDensity.compact,
      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
      avatar: Icon(Icons.account_tree_rounded, size: 14, color: foreground),
      backgroundColor: hasCapabilities
          ? colors.tertiaryContainer.withValues(alpha: 0.55)
          : colors.surfaceContainerHighest.withValues(alpha: 0.7),
      label: Text(
        !hasCapabilities
            ? 'Fonctions applicatives'
            : (service.totalSubCapabilitiesCount > 0
                  ? '${service.capabilities.length} fn. · ${service.totalSubCapabilitiesCount} sous-fn.'
                  : '${service.capabilities.length} fn.'),
      ),
      labelStyle: theme.textTheme.labelSmall?.copyWith(
        color: foreground,
        fontWeight: FontWeight.w700,
      ),
      tooltip:
          'Ouvrir et gérer les Fonctions applicatives (Application Functions) de ${service.name}',
      onPressed: onPressed,
    );
  }
}

/// Carte mutualisée présentant un [Microservice] (applicatif) d'un
/// [FunctionalDomain], réutilisée dans la Gestion des domaines applicatifs et
/// dans l'atelier Applicatifs.
class ApplicatifCard extends StatelessWidget {
  /// Crée la carte mutualisée d'un applicatif.
  const ApplicatifCard({
    required this.catalog,
    required this.domain,
    required this.service,
    required this.adrCatalog,
    required this.onToggleActive,
    required this.onEdit,
    required this.onDelete,
    this.onOpenCapabilities,
    this.onOpenAdr,
    this.onOpenAdrWorkspace,
    this.variant = ApplicatifCardVariant.detailed,
    this.keyPrefix = 'domain-applicatif',
    this.isSelected = false,
    this.onToggleSelect,
    this.showDomainBadge = false,
    super.key,
  });

  /// Catalogue des domaines portant stacks et configurations.
  final DomainCatalog catalog;

  /// Domaine applicatif propriétaire de [service].
  final FunctionalDomain domain;

  /// Applicatif affiché par la carte.
  final Microservice service;

  /// Catalogue des ADR pour calculer les impacts actifs sur [service].
  final AdrCatalog adrCatalog;

  /// Active ou désactive l'applicatif.
  final ValueChanged<bool> onToggleActive;

  /// Ouvre l'édition de l'applicatif.
  final VoidCallback onEdit;

  /// Ouvre la suppression de l'applicatif.
  final VoidCallback onDelete;

  /// Ouvre les Fonctions applicatives de [service].
  final VoidCallback? onOpenCapabilities;

  /// Ouvre un ADR spécifique depuis la modale d'impacts ADR.
  final void Function(String domainId, String adrId)? onOpenAdr;

  /// Ouvre l'atelier ADR filtré sur [domain] depuis la modale d'impacts ADR.
  final ValueChanged<String>? onOpenAdrWorkspace;

  /// Variante visuelle (`detailed` ou `compact`).
  final ApplicatifCardVariant variant;

  /// Préfixe de clés de widgets (`domain-applicatif` ou `systems-services`).
  final String keyPrefix;

  /// Indique si cet applicatif est ciblé dans le focus IA prioritaire.
  final bool isSelected;

  /// Callback optionnelle basculant l'inclusion de cet applicatif dans le focus IA.
  final VoidCallback? onToggleSelect;

  /// Affiche un badge discret portant le nom du domaine (mode « Tous les domaines »).
  final bool showDomainBadge;

  List<ArchitectureDecisionRecord> _impactingAdrs() =>
      adrCatalog
          .forSystem(service.id)
          .where(
            (adr) =>
                adr.status == AdrStatus.accepted ||
                adr.status == AdrStatus.proposed,
          )
          .toList()
        ..sort(ArchitectureDecisionRecord.compareNewestFirst);

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final extPalette = EventStormPostItColors.externalSystem(isDark);
    final extSuggestedId = service.kind.isOffTheShelf
        ? EventStormingOperations.nextCatalogId(
            'EXT',
            service.name,
            const <String>{},
          )
        : null;

    final impactingAdrs = _impactingAdrs();
    final hasBreakingImpact = impactingAdrs.any(
      (adr) => adr.systemImpacts.any(
        (imp) => imp.systemId == service.id && imp.breakingChange,
      ),
    );

    final isDetailed = variant == ApplicatifCardVariant.detailed;

    final bodyContent = Padding(
      padding: isDetailed
          ? const EdgeInsets.all(14)
          : const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: isDetailed
          ? _buildDetailedBody(
              context,
              theme,
              colors,
              isDark,
              extPalette,
              extSuggestedId,
              impactingAdrs,
              hasBreakingImpact,
            )
          : _buildCompactBody(
              context,
              theme,
              colors,
              extPalette,
              extSuggestedId,
              impactingAdrs,
              hasBreakingImpact,
            ),
    );

    return Card(
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      margin: EdgeInsets.only(bottom: isDetailed ? 12 : 8),
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: 0.24)
          : (isDetailed
                ? (service.isActive
                      ? colors.surfaceContainerLow
                      : colors.surfaceContainerLowest)
                : colors.surfaceContainerLow),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: isSelected
              ? colors.primary
              : (service.kind.isOffTheShelf
                    ? extPalette.border.withValues(alpha: 0.75)
                    : (isDetailed
                          ? colors.outlineVariant
                          : colors.outlineVariant.withValues(alpha: 0.75))),
          width: isSelected ? 1.8 : 1.0,
        ),
      ),
      child: onToggleSelect == null
          ? bodyContent
          : InkWell(
              key: ValueKey('$keyPrefix-select-${service.id}'),
              onTap: onToggleSelect,
              child: bodyContent,
            ),
    );
  }

  Widget _buildTrailingActions() => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (onToggleSelect != null)
        IconButton(
          key: ValueKey('$keyPrefix-focus-btn-${service.id}'),
          tooltip: isSelected
              ? 'Retirer ${service.name} du focus IA'
              : 'Cibler ${service.name} dans le focus IA',
          iconSize: 18,
          onPressed: onToggleSelect,
          icon: Icon(
            isSelected
                ? Icons.center_focus_strong_rounded
                : Icons.center_focus_weak_outlined,
          ),
        ),
      Tooltip(
        message: service.isActive ? 'Désactiver' : 'Activer',
        child: Switch(
          key: ValueKey('$keyPrefix-active-${service.id}'),
          value: service.isActive,
          onChanged: onToggleActive,
        ),
      ),
      IconButton(
        key: ValueKey('$keyPrefix-edit-${service.id}'),
        tooltip: 'Modifier ${service.name}',
        iconSize: 18,
        onPressed: onEdit,
        icon: const Icon(Icons.edit_outlined),
      ),
      IconButton(
        key: ValueKey('$keyPrefix-delete-${service.id}'),
        tooltip: 'Supprimer ${service.name}',
        iconSize: 18,
        onPressed: onDelete,
        icon: const Icon(Icons.delete_outline_rounded),
      ),
    ],
  );

  Widget _buildAdrChip(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    List<ArchitectureDecisionRecord> impactingAdrs,
    bool hasBreakingImpact,
  ) => ActionChip(
    key: ValueKey('$keyPrefix-adr-badge-${service.id}'),
    visualDensity: VisualDensity.compact,
    materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
    avatar: Icon(
      hasBreakingImpact ? Icons.warning_amber_rounded : Icons.gavel_rounded,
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
    tooltip: variant == ApplicatifCardVariant.detailed
        ? 'Voir les décisions ADR impactant ${service.name}'
        : 'Voir les impacts ADR envisagés sur ${service.name}',
    onPressed: () => showApplicatifAdrImpactsDialog(
      context,
      domain: domain,
      service: service,
      adrs: impactingAdrs,
      keyPrefix: keyPrefix,
      onOpenAdr: onOpenAdr,
      onOpenAdrWorkspace: onOpenAdrWorkspace,
    ),
  );

  Widget _buildDetailedBody(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
    EventStormPostItColors extPalette,
    String? extSuggestedId,
    List<ArchitectureDecisionRecord> impactingAdrs,
    bool hasBreakingImpact,
  ) {
    final kindAccent = accentForApplicatifKind(service.kind, colors, isDark);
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
      DomainSystemKind.dataStore => 'Moteur / Hébergement : ${service.vendor}',
      DomainSystemKind.messaging => 'Produit / Protocole : ${service.vendor}',
      _ => 'Équipe / Éditeur : ${service.vendor}',
    };
    final vendorIcon = switch (service.kind) {
      DomainSystemKind.externalApp => Icons.business_rounded,
      DomainSystemKind.openSourceTool => Icons.code_rounded,
      DomainSystemKind.dataStore => Icons.storage_rounded,
      DomainSystemKind.messaging => Icons.hub_rounded,
      _ => Icons.groups_outlined,
    };

    return Column(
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
                iconForApplicatifKind(service.kind),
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
                        key: ValueKey('$keyPrefix-type-${service.id}'),
                        icon: iconForApplicatifKind(service.kind),
                        label: service.kind.label,
                        foreground: service.isActive
                            ? kindAccent
                            : colors.onSurfaceVariant,
                        background:
                            (service.isActive ? kindAccent : colors.outline)
                                .withValues(alpha: 0.12),
                        borderColor:
                            (service.isActive ? kindAccent : colors.outline)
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
                        key: ValueKey('$keyPrefix-status-${service.id}'),
                        icon: Icons.circle,
                        iconSize: 7,
                        label: service.isActive ? 'Actif' : 'Inactif',
                        foreground: service.isActive
                            ? colors.primary
                            : colors.onSurfaceVariant,
                        background: service.isActive
                            ? colors.primaryContainer.withValues(alpha: 0.45)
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
            _buildTrailingActions(),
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
              label: 'Famille : ${familyLabelForApplicatifKind(service.kind)}',
              foreground: colors.onSurfaceVariant,
              background: colors.surfaceContainerHighest.withValues(
                alpha: 0.65,
              ),
            ),
            if (!service.kind.isOffTheShelf)
              _ApplicatifBadge(
                key: ValueKey('$keyPrefix-stack-${service.id}'),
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
                    : colors.surfaceContainerHighest.withValues(alpha: 0.55),
              ),
            if (service.vendor.isNotEmpty)
              _ApplicatifBadge(
                key: ValueKey('$keyPrefix-vendor-${service.id}'),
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
                  key: ValueKey('$keyPrefix-ext-${service.id}'),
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
              key: ValueKey('$keyPrefix-config-${service.id}'),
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
                key: ValueKey('$keyPrefix-uninit-secrets-badge-${service.id}'),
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
              _buildAdrChip(
                context,
                theme,
                colors,
                impactingAdrs,
                hasBreakingImpact,
              ),
            if (onOpenCapabilities != null)
              ApplicatifCapabilitiesChip(
                key: ValueKey('$keyPrefix-capabilities-btn-${service.id}'),
                service: service,
                onPressed: onOpenCapabilities!,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildCompactBody(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    EventStormPostItColors extPalette,
    String? extSuggestedId,
    List<ArchitectureDecisionRecord> impactingAdrs,
    bool hasBreakingImpact,
  ) {
    final stack = catalog.techStackForService(service);
    final envConfigCount = catalog.configurationEntries
        .where((c) => c.microserviceId == service.id)
        .length;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(top: 2),
          child: Icon(
            iconForApplicatifKind(service.kind),
            size: 20,
            color: service.isActive ? colors.primary : colors.outline,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 5,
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
                  if (showDomainBadge)
                    Container(
                      key: ValueKey('$keyPrefix-domain-badge-${service.id}'),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 7,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: colors.secondaryContainer.withValues(alpha: 0.65),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        spacing: 4,
                        children: [
                          Icon(
                            Icons.domain_rounded,
                            size: 12,
                            color: colors.onSecondaryContainer,
                          ),
                          Text(
                            domain.name,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSecondaryContainer,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: colors.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      service.serviceCode,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                      ),
                    ),
                  ),
                  if (extSuggestedId != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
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
                  if (service.vendor.isNotEmpty)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: const Icon(Icons.business_rounded, size: 14),
                      label: Text(service.vendor),
                      labelStyle: theme.textTheme.labelSmall,
                    ),
                  if (stack != null)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: const Icon(Icons.layers_rounded, size: 14),
                      label: Text(stack.name),
                      labelStyle: theme.textTheme.labelSmall,
                    ),
                  if (envConfigCount > 0)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      avatar: const Icon(Icons.tune_rounded, size: 14),
                      label: Text('$envConfigCount var.'),
                      labelStyle: theme.textTheme.labelSmall,
                    ),
                  if (onOpenCapabilities != null)
                    ApplicatifCapabilitiesChip(
                      key: ValueKey('$keyPrefix-capabilities-btn-${service.id}'),
                      service: service,
                      onPressed: onOpenCapabilities!,
                    ),
                  if (impactingAdrs.isNotEmpty)
                    _buildAdrChip(
                      context,
                      theme,
                      colors,
                      impactingAdrs,
                      hasBreakingImpact,
                    ),
                  if (!service.isActive)
                    Chip(
                      visualDensity: VisualDensity.compact,
                      materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                      label: const Text('Inactif'),
                      labelStyle: theme.textTheme.labelSmall,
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
        _buildTrailingActions(),
      ],
    );
  }
}

/// Affiche le dialogue récapitulatif des ADR impactant un applicatif [service].
Future<void> showApplicatifAdrImpactsDialog(
  BuildContext context, {
  required FunctionalDomain domain,
  required Microservice service,
  required List<ArchitectureDecisionRecord> adrs,
  String keyPrefix = 'domain-applicatif',
  void Function(String domainId, String adrId)? onOpenAdr,
  ValueChanged<String>? onOpenAdrWorkspace,
}) => showDialog<void>(
  context: context,
  builder: (dialogContext) {
    final theme = Theme.of(dialogContext);
    final colors = theme.colorScheme;
    return AlertDialog(
      key: ValueKey('$keyPrefix-adr-dialog-${service.id}'),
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
            final statusColor = _adrStatusColor(adr.status, colors);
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
                          backgroundColor: statusColor.withValues(alpha: 0.14),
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
                              backgroundColor: colors.errorContainer.withValues(
                                alpha: 0.5,
                              ),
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
                    if (impact != null && impact.requiredActions.isNotEmpty)
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 2,
                        children: [
                          const Text(
                            'Actions requises :',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          for (final action in impact.requiredActions)
                            Text('• $action'),
                        ],
                      ),
                    if (onOpenAdr != null)
                      Align(
                        alignment: Alignment.centerRight,
                        child: TextButton.icon(
                          key: ValueKey('$keyPrefix-open-adr-${adr.id}'),
                          onPressed: () {
                            Navigator.of(dialogContext).pop();
                            onOpenAdr(domain.id, adr.id);
                          },
                          icon: const Icon(Icons.open_in_new_rounded, size: 16),
                          label: const Text('Ouvrir dans l’atelier ADR'),
                        ),
                      ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
      actions: [
        if (onOpenAdrWorkspace != null)
          TextButton.icon(
            onPressed: () {
              Navigator.of(dialogContext).pop();
              onOpenAdrWorkspace(domain.id);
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

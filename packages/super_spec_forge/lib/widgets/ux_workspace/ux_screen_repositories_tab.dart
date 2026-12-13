/// Onglet « Repositories » de l'atelier Écrans UX listant les repositories JSON
/// manipulés par l'écran actif ([UxScreenRepositoriesTab], [UxScreenRepositoriesSummary]).
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/business_object_spec.dart';
import '../../models/business_rule_spec.dart';
import '../../models/spec_forge_project.dart';
import '../../models/ux/ux_screen_spec.dart';
import '../../services/exporters/spec_super_designer_exporter.dart';
import '../spec_anomaly_dialog.dart';
import '../workspace/json_schema_viewer_dialog.dart';

/// Utilisation d'un repository au sein d'un bloc fonctionnel d'une zone d'écran.
@immutable
class UxScreenRepositorySlotUsage {
  /// Construit un descripteur d'usage de repository dans un slot.
  const UxScreenRepositorySlotUsage({
    required this.zone,
    required this.slot,
    required this.inheritedFromScreen,
  });

  /// Zone cardinale active contenant le bloc.
  final UxLayoutZoneName zone;

  /// Bloc fonctionnel consommant ou éditant ce repository.
  final UxZoneWidgetSlot slot;

  /// `true` lorsque le bloc hérite de `screen.primaryObjectId` sans liaison explicite.
  final bool inheritedFromScreen;
}

/// Repository JSON métier manipulé par un écran UX ([UxScreenSpec]).
@immutable
class UxScreenRepositoryEntry {
  /// Construit une entrée de repository manipulé par l'écran.
  UxScreenRepositoryEntry({
    required this.object,
    required this.alias,
    required this.collectionKey,
    required this.isPrimary,
    List<UxScreenRepositorySlotUsage> usages =
        const <UxScreenRepositorySlotUsage>[],
    List<String> projectedAttributes = const <String>[],
    List<BusinessRuleSpec> relatedRules = const <BusinessRuleSpec>[],
  }) : usages = List<UxScreenRepositorySlotUsage>.unmodifiable(usages),
       projectedAttributes = List<String>.unmodifiable(projectedAttributes),
       relatedRules = List<BusinessRuleSpec>.unmodifiable(relatedRules);

  /// Objet métier source du repository.
  final BusinessObjectSpec object;

  /// Alias snake_case du repository `SuperDesigner` (ex. `employee`).
  final String alias;

  /// Clé de collection plurielle du document racine (ex. `employees`).
  final String collectionKey;

  /// `true` si cet objet correspond à `screen.primaryObjectId`.
  final bool isPrimary;

  /// Blocs fonctionnels des zones actives manipulant ce repository.
  final List<UxScreenRepositorySlotUsage> usages;

  /// Union ordonnée des noms d'attributs projetés par les blocs de l'écran.
  final List<String> projectedAttributes;

  /// Règles de gestion actives ciblant cet objet métier.
  final List<BusinessRuleSpec> relatedRules;

  /// Chemin de liaison de collection (`<alias>.<collectionKey>`).
  String get collectionBinding => '$alias.$collectionKey';

  /// Modèle de liaison ligne / Maître-Détail (`<alias>.<collectionKey>[?].<attribut>`).
  String get rowBindingTemplate => '$alias.$collectionKey[?].<attribut>';

  /// Chemin de liaison complet pour un attribut [attributePath].
  String bindingForAttribute(String attributePath) =>
      '$alias.$collectionKey[?].$attributePath';
}

/// Référence d'objet métier introuvable depuis un écran UX (objet principal ou bloc).
@immutable
class UxScreenBrokenRepositoryRef {
  /// Construit un descripteur de référence cassée.
  UxScreenBrokenRepositoryRef({
    required this.reference,
    List<String> origins = const <String>[],
  }) : origins = List<String>.unmodifiable(origins);

  /// Identifiant ou nom d'objet métier non résolu.
  final String reference;

  /// Emplacements de l'écran qui portent cette référence cassée.
  final List<String> origins;
}

/// Synthèse des repositories JSON manipulés par un écran UX donné.
@immutable
class UxScreenRepositoriesSummary {
  /// Construit la synthèse des repositories d'un écran.
  UxScreenRepositoriesSummary({
    List<UxScreenRepositoryEntry> entries = const <UxScreenRepositoryEntry>[],
    List<UxScreenBrokenRepositoryRef> brokenRefs =
        const <UxScreenBrokenRepositoryRef>[],
  }) : entries = List<UxScreenRepositoryEntry>.unmodifiable(entries),
       brokenRefs = List<UxScreenBrokenRepositoryRef>.unmodifiable(brokenRefs);

  /// Repositories résolus (principal en tête, puis secondaires par ordre d'apparition).
  final List<UxScreenRepositoryEntry> entries;

  /// Références d'objets métiers cassées ou introuvables dans le projet.
  final List<UxScreenBrokenRepositoryRef> brokenRefs;

  /// Nombre total affiché dans le compteur d'onglet.
  int get totalCount => entries.length + brokenRefs.length;

  /// Vrai si aucun repository (ni référence cassée) n'est rattaché à l'écran.
  bool get isEmpty => entries.isEmpty && brokenRefs.isEmpty;

  /// Collecte les repositories manipulés par [screen] dans [project], de manière
  /// cohérente avec `UxSuperDesignerPromptExporter` et `SpecBridge`.
  factory UxScreenRepositoriesSummary.collect(
    SpecForgeProject project,
    UxScreenSpec screen,
  ) {
    final orderedObjectIds = <String>[];
    final objectsById = <String, BusinessObjectSpec>{};
    final usagesByObjectId = <String, List<UxScreenRepositorySlotUsage>>{};
    final projectedAttrsByObjectId = <String, List<String>>{};
    final projectedAttrSetByObjectId = <String, Set<String>>{};

    final brokenOrder = <String>[];
    final brokenOrigins = <String, List<String>>{};

    void registerObject(BusinessObjectSpec obj) {
      if (!objectsById.containsKey(obj.id)) {
        orderedObjectIds.add(obj.id);
        objectsById[obj.id] = obj;
        usagesByObjectId[obj.id] = <UxScreenRepositorySlotUsage>[];
        projectedAttrsByObjectId[obj.id] = <String>[];
        projectedAttrSetByObjectId[obj.id] = <String>{};
      }
    }

    void registerBroken(String ref, String origin) {
      final clean = ref.trim();
      if (clean.isEmpty) return;
      if (!brokenOrigins.containsKey(clean)) {
        brokenOrder.add(clean);
        brokenOrigins[clean] = <String>[];
      }
      final list = brokenOrigins[clean]!;
      if (!list.contains(origin)) {
        list.add(origin);
      }
    }

    void addSlotAttributes(String objectId, List<String> attributeNames) {
      final list = projectedAttrsByObjectId[objectId]!;
      final seen = projectedAttrSetByObjectId[objectId]!;
      for (final raw in attributeNames) {
        final name = raw.trim();
        if (name.isEmpty) continue;
        if (seen.add(name.toLowerCase())) {
          list.add(name);
        }
      }
    }

    // 1. Objet métier principal de l'écran (primaryObjectId)
    final rawPrimaryId = screen.primaryObjectId.trim();
    BusinessObjectSpec? primaryObject;
    if (rawPrimaryId.isNotEmpty) {
      primaryObject = project.findBusinessObject(rawPrimaryId);
      if (primaryObject != null) {
        registerObject(primaryObject);
      } else {
        registerBroken(rawPrimaryId, 'Objet métier principal (primaryObjectId)');
      }
    }

    // 2. Blocs des zones actives
    for (final zone in screen.zones) {
      if (!zone.enabled) continue;
      for (final slot in zone.slots) {
        final explicitId = slot.businessObjectId.trim();
        if (explicitId.isNotEmpty) {
          final resolved = project.findBusinessObject(explicitId);
          if (resolved != null) {
            registerObject(resolved);
            usagesByObjectId[resolved.id]!.add(
              UxScreenRepositorySlotUsage(
                zone: zone.zone,
                slot: slot,
                inheritedFromScreen: false,
              ),
            );
            addSlotAttributes(resolved.id, slot.attributeNames);
          } else {
            registerBroken(
              explicitId,
              'Zone ${zone.zone.label} · ${slot.title}',
            );
          }
        } else if (primaryObject != null) {
          usagesByObjectId[primaryObject.id]!.add(
            UxScreenRepositorySlotUsage(
              zone: zone.zone,
              slot: slot,
              inheritedFromScreen: true,
            ),
          );
          addSlotAttributes(primaryObject.id, slot.attributeNames);
        }
      }
    }

    final entries = <UxScreenRepositoryEntry>[];
    for (final objectId in orderedObjectIds) {
      final obj = objectsById[objectId]!;
      final alias = SpecSuperDesignerExporter.repoAliasFor(obj);
      final collectionKey = SpecSuperDesignerExporter.collectionKeyFor(alias);
      final objLowerId = obj.id.trim().toLowerCase();
      final objLowerTech = obj.technicalName.trim().toLowerCase();
      final relatedRules = <BusinessRuleSpec>[
        for (final rule in project.businessRules)
          if (rule.active &&
              rule.targetObjectIds.any((ref) {
                final norm = ref.trim().toLowerCase();
                return norm == objLowerId ||
                    (objLowerTech.isNotEmpty && norm == objLowerTech);
              }))
            rule,
      ];
      entries.add(
        UxScreenRepositoryEntry(
          object: obj,
          alias: alias,
          collectionKey: collectionKey,
          isPrimary: primaryObject?.id == obj.id,
          usages: usagesByObjectId[objectId] ?? const [],
          projectedAttributes: projectedAttrsByObjectId[objectId] ?? const [],
          relatedRules: relatedRules,
        ),
      );
    }

    final brokenRefs = <UxScreenBrokenRepositoryRef>[
      for (final ref in brokenOrder)
        UxScreenBrokenRepositoryRef(
          reference: ref,
          origins: brokenOrigins[ref] ?? const <String>[],
        ),
    ];

    return UxScreenRepositoriesSummary(
      entries: entries,
      brokenRefs: brokenRefs,
    );
  }
}

/// Onglet affichant les repositories JSON manipulés par un écran UX :
/// liaisons `SuperDesigner`, zones/blocs consommateurs, attributs projetés,
/// relations, cycle de vie, règles RG et ouverture du visualisateur JSON Schema & Seed.
class UxScreenRepositoriesTab extends StatelessWidget {
  /// Construit l'onglet Repositories pour [screen].
  const UxScreenRepositoriesTab({
    required this.project,
    required this.screen,
    required this.summary,
    required this.onSelectZone,
    required this.onOpenScreenMeta,
    this.modelPreferences,
    this.onJumpToBusinessObject,
    this.onJumpToBusinessRule,
    super.key,
  });

  /// Projet consolidé contenant les objets métiers et règles RG.
  final SpecForgeProject project;

  /// Écran UX actuellement inspecté.
  final UxScreenSpec screen;

  /// Synthèse précalculée des repositories manipulés par [screen].
  final UxScreenRepositoriesSummary summary;

  /// Préférences de génération JSON Schema / Seed (strictness, locale).
  final BusinessObjectModelPreferences? modelPreferences;

  /// Callback de navigation vers une zone dans l'onglet « Zones & Blueprint ».
  final ValueChanged<UxLayoutZoneName> onSelectZone;

  /// Callback d'ouverture de la modale « Métadonnées » de l'écran.
  final VoidCallback onOpenScreenMeta;

  /// Callback optionnel pour ouvrir directement l'objet métier dans le Wizard Métier.
  final ValueChanged<String>? onJumpToBusinessObject;

  /// Callback optionnel pour ouvrir directement une règle RG dans le Wizard Métier.
  final ValueChanged<String>? onJumpToBusinessRule;

  SuperDesignerExportBundle _buildBundleForObjects(
    List<BusinessObjectSpec> objects,
  ) {
    final schemas = <String, Map<String, Object?>>{};
    final seeds = <String, Map<String, Object?>>{};
    final yamlParts = <String>[];

    for (final obj in objects) {
      final preview = SpecSuperDesignerExporter.buildRepositoryPreview(
        project,
        obj,
        modelPreferencesOverride: modelPreferences,
      );
      schemas[preview.alias] = preview.schema;
      seeds[preview.alias] = preview.seed;
      yamlParts.add(
        SpecSuperDesignerExporter.toSingleObjectYamlLightSchema(project, obj),
      );
    }

    return SuperDesignerExportBundle(
      yamlLightSchema: yamlParts.join('\n'),
      repositoriesJsonSchemas: Map<String, Map<String, Object?>>.unmodifiable(
        schemas,
      ),
      repositoriesSeedData: Map<String, Map<String, Object?>>.unmodifiable(
        seeds,
      ),
    );
  }

  Future<void> _openSchemaViewer(
    BuildContext context, {
    required List<BusinessObjectSpec> objects,
    required String title,
    required String filenameStem,
  }) => showSpecJsonSchemaViewerDialog(
    context,
    bundle: _buildBundleForObjects(objects),
    title: title,
    filenameStem: filenameStem,
  );

  Future<void> _copyToClipboard(
    BuildContext context,
    String text, {
    required String feedbackLabel,
  }) async {
    await Clipboard.setData(ClipboardData(text: text));
    if (!context.mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('$feedbackLabel copié : $text'),
        duration: const Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListView(
      key: const ValueKey('ux-screen-repositories-list'),
      padding: const EdgeInsets.all(16),
      children: [
        Wrap(
          spacing: 10,
          runSpacing: 8,
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  'Repositories manipulés (${summary.entries.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Repositories JSON dérivés de l’objet principal et des blocs actifs de cet écran.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            if (summary.entries.isNotEmpty)
              FilledButton.tonalIcon(
                key: const ValueKey('ux-screen-repos-schema-viewer-btn'),
                onPressed: () => _openSchemaViewer(
                  context,
                  objects: [for (final e in summary.entries) e.object],
                  title: 'Repositories — ${screen.code} · ${screen.name}',
                  filenameStem: '${screen.code.toLowerCase()}_repositories',
                ),
                icon: const Icon(Icons.schema_outlined, size: 16),
                label: const Text('JSON Schema & Seed'),
              ),
          ],
        ),
        if (summary.brokenRefs.isNotEmpty) ...[
          const SizedBox(height: 12),
          _BrokenRepositoriesBanner(
            screen: screen,
            brokenRefs: summary.brokenRefs,
          ),
        ],
        const SizedBox(height: 12),
        if (summary.isEmpty)
          Card(
            key: const ValueKey('ux-screen-repos-empty-card'),
            elevation: 0,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: colors.outlineVariant),
            ),
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.storage_outlined,
                    size: 32,
                    color: colors.onSurfaceVariant.withValues(alpha: 0.7),
                  ),
                  const SizedBox(height: 10),
                  Text(
                    'Aucun repository manipulé sur cet écran.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Associez un objet métier principal dans les métadonnées ou liez des blocs fonctionnels dans « Zones & Blueprint » pour exposer les repositories JSON de cet écran.',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    alignment: WrapAlignment.center,
                    children: [
                      OutlinedButton.icon(
                        key: const ValueKey('ux-screen-repos-open-meta-btn'),
                        onPressed: onOpenScreenMeta,
                        icon: const Icon(Icons.edit_outlined, size: 16),
                        label: const Text('Configurer les métadonnées'),
                      ),
                      FilledButton.tonalIcon(
                        key: const ValueKey('ux-screen-repos-goto-zones-btn'),
                        onPressed: () => onSelectZone(UxLayoutZoneName.center),
                        icon: const Icon(Icons.layers_outlined, size: 16),
                        label: const Text('Aller aux Zones & Blueprint'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          )
        else
          for (final entry in summary.entries)
            _ScreenRepositoryCard(
              project: project,
              screen: screen,
              entry: entry,
              onSelectZone: onSelectZone,
              onOpenSchemaViewer: () => _openSchemaViewer(
                context,
                objects: <BusinessObjectSpec>[entry.object],
                title:
                    'Repository ${entry.alias} — ${entry.object.name} (${screen.code})',
                filenameStem: '${screen.code.toLowerCase()}_${entry.alias}',
              ),
              onJumpToBusinessObject: onJumpToBusinessObject == null
                  ? null
                  : () => onJumpToBusinessObject!(entry.object.id),
              onJumpToRelatedObject: onJumpToBusinessObject,
              onJumpToBusinessRule: onJumpToBusinessRule,
              onCopyBinding: (value, label) =>
                  _copyToClipboard(context, value, feedbackLabel: label),
            ),
      ],
    );
  }
}

class _BrokenRepositoriesBanner extends StatelessWidget {
  const _BrokenRepositoriesBanner({
    required this.screen,
    required this.brokenRefs,
  });

  final UxScreenSpec screen;
  final List<UxScreenBrokenRepositoryRef> brokenRefs;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: const ValueKey('ux-screen-repos-broken-banner'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: colors.error.withValues(alpha: 0.5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.link_off_rounded,
                size: 18,
                color: colors.onErrorContainer,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '${brokenRefs.length} référence(s) de repository introuvable(s)',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: colors.onErrorContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              for (final broken in brokenRefs)
                _RepoPill(
                  key: ValueKey(
                    'ux-screen-repo-broken-chip-${broken.reference}',
                  ),
                  icon: Icons.error_outline_rounded,
                  label: '${broken.reference} (${broken.origins.join(', ')})',
                  backgroundColor: colors.errorContainer,
                  foregroundColor: colors.onErrorContainer,
                  onTap: () => showSpecAnomalyDialog(
                    context,
                    title: 'Repository introuvable — ${broken.reference}',
                    subtitle: '${screen.code} · ${screen.name}',
                    items: <SpecAnomalyCauseItem>[
                      SpecAnomalyCauseItem(
                        code: broken.reference,
                        title:
                            'L’objet métier « ${broken.reference} » n’existe plus dans le projet',
                        description:
                            'Référencé depuis : ${broken.origins.join(' ; ')}.',
                        suggestion:
                            'Rattachez un objet métier existant dans les métadonnées ou les blocs de l’écran, ou recréez l’objet dans le Wizard Métier.',
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ScreenRepositoryCard extends StatelessWidget {
  const _ScreenRepositoryCard({
    required this.project,
    required this.screen,
    required this.entry,
    required this.onSelectZone,
    required this.onOpenSchemaViewer,
    required this.onCopyBinding,
    this.onJumpToBusinessObject,
    this.onJumpToRelatedObject,
    this.onJumpToBusinessRule,
  });

  final SpecForgeProject project;
  final UxScreenSpec screen;
  final UxScreenRepositoryEntry entry;
  final ValueChanged<UxLayoutZoneName> onSelectZone;
  final VoidCallback onOpenSchemaViewer;
  final VoidCallback? onJumpToBusinessObject;
  final ValueChanged<String>? onJumpToRelatedObject;
  final ValueChanged<String>? onJumpToBusinessRule;
  final void Function(String value, String label) onCopyBinding;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final obj = entry.object;

    final flattenedAttrs = _flattenAttributes(obj.attributes);
    final knownAttrNamesLower = <String>{
      for (final a in flattenedAttrs) a.path.toLowerCase(),
      for (final a in obj.attributes) a.name.toLowerCase(),
    };
    final projectedLower = <String>{
      for (final p in entry.projectedAttributes) p.toLowerCase(),
    };
    final unknownProjected = <String>[
      for (final p in entry.projectedAttributes)
        if (!knownAttrNamesLower.contains(p.toLowerCase())) p,
    ];
    final projectedKnownCount = flattenedAttrs
        .where((a) => projectedLower.contains(a.path.toLowerCase()))
        .length;

    return Card(
      key: ValueKey('ux-screen-repo-card-${entry.alias}'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 12),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(
          color: entry.isPrimary
              ? colors.primary.withValues(alpha: 0.55)
              : colors.outlineVariant,
          width: entry.isPrimary ? 1.4 : 1.0,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            // En-tête du repository
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  child: Wrap(
                    spacing: 8,
                    runSpacing: 5,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      _RepoPill(
                        label: entry.isPrimary ? 'Principal' : 'Secondaire',
                        backgroundColor: entry.isPrimary
                            ? colors.primary
                            : colors.secondaryContainer,
                        foregroundColor: entry.isPrimary
                            ? colors.onPrimary
                            : colors.onSecondaryContainer,
                      ),
                      Tooltip(
                        message: 'Cliquer pour copier l’alias du repository',
                        child: _RepoPill(
                          icon: Icons.storage_outlined,
                          label: entry.alias,
                          monospace: true,
                          backgroundColor: colors.tertiaryContainer,
                          foregroundColor: colors.onTertiaryContainer,
                          onTap: () =>
                              onCopyBinding(entry.alias, 'Alias repository'),
                        ),
                      ),
                      Text(
                        obj.name,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (obj.technicalName.trim().isNotEmpty &&
                          obj.technicalName.trim() != obj.name.trim())
                        Text(
                          '(${obj.technicalName})',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                            fontFamily: 'monospace',
                          ),
                        ),
                    ],
                  ),
                ),
                IconButton(
                  key: ValueKey('ux-screen-repo-schema-btn-${entry.alias}'),
                  tooltip: 'Inspecter le JSON Schema & Seed de « ${entry.alias} »',
                  icon: const Icon(Icons.schema_outlined, size: 18),
                  visualDensity: VisualDensity.compact,
                  onPressed: onOpenSchemaViewer,
                ),
                if (onJumpToBusinessObject != null)
                  IconButton(
                    key: ValueKey('ux-screen-repo-jump-obj-btn-${entry.alias}'),
                    tooltip: 'Ouvrir l’objet métier « ${obj.name} » ↗',
                    icon: const Icon(Icons.open_in_new_rounded, size: 17),
                    visualDensity: VisualDensity.compact,
                    onPressed: onJumpToBusinessObject,
                  ),
              ],
            ),
            if (obj.description.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                obj.description.trim(),
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            // Chemins de liaison SuperDesigner
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Tooltip(
                  message:
                      'Liaison collection (ListView / Table / Chart) — cliquer pour copier',
                  child: _RepoPill(
                    icon: Icons.copy_rounded,
                    label: entry.collectionBinding,
                    monospace: true,
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurface,
                    onTap: () => onCopyBinding(
                      entry.collectionBinding,
                      'Liaison collection',
                    ),
                  ),
                ),
                Tooltip(
                  message:
                      'Liaison Maître / Détail — cliquer pour copier le modèle',
                  child: _RepoPill(
                    icon: Icons.copy_rounded,
                    label: entry.rowBindingTemplate,
                    monospace: true,
                    backgroundColor: colors.surfaceContainerHighest,
                    foregroundColor: colors.onSurfaceVariant,
                    onTap: () => onCopyBinding(
                      entry.rowBindingTemplate,
                      'Modèle de liaison',
                    ),
                  ),
                ),
              ],
            ),
            // Blocs consommateurs dans l'écran
            const Divider(height: 20),
            Text(
              entry.usages.isEmpty
                  ? 'Utilisation dans l’écran'
                  : 'Utilisé dans l’écran (${entry.usages.length} bloc${entry.usages.length > 1 ? 's' : ''})',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 6),
            if (entry.usages.isEmpty)
              Text(
                'Objet métier principal de l’écran (aucun bloc actif explicitement lié dans les zones).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                  fontStyle: FontStyle.italic,
                ),
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  for (final usage in entry.usages)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Tooltip(
                            message:
                                'Inspecter la zone ${usage.zone.label} dans « Zones & Blueprint »',
                            child: _RepoPill(
                              key: ValueKey(
                                'ux-screen-repo-usage-zone-${entry.alias}-${usage.slot.id}',
                              ),
                              icon: Icons.layers_outlined,
                              label: usage.zone.label,
                              backgroundColor: colors.primaryContainer
                                  .withValues(alpha: 0.7),
                              foregroundColor: colors.onPrimaryContainer,
                              onTap: () => onSelectZone(usage.zone),
                            ),
                          ),
                          _RepoPill(
                            label: usage.slot.kind.label,
                            backgroundColor: colors.secondaryContainer
                                .withValues(alpha: 0.75),
                            foregroundColor: colors.onSecondaryContainer,
                          ),
                          Text(
                            usage.slot.title,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          if (usage.inheritedFromScreen)
                            Text(
                              '(hérité de l’écran)',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colors.onSurfaceVariant,
                                fontStyle: FontStyle.italic,
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            // Attributs du repository
            if (flattenedAttrs.isNotEmpty || unknownProjected.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                flattenedAttrs.isEmpty
                    ? 'Attributs référencés'
                    : 'Attributs ($projectedKnownCount projeté${projectedKnownCount > 1 ? 's' : ''} / ${flattenedAttrs.length} disponible${flattenedAttrs.length > 1 ? 's' : ''})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (final attr in flattenedAttrs)
                    Builder(
                      builder: (context) {
                        final isProjected = projectedLower.contains(
                          attr.path.toLowerCase(),
                        );
                        final binding = entry.bindingForAttribute(attr.path);
                        final typeInfo = attr.attribute.isArray
                            ? '${attr.attribute.type.dslKeyword}[]'
                            : attr.attribute.type.dslKeyword;
                        final tooltipParts = <String>[
                          binding,
                          '$typeInfo${attr.attribute.required ? ' · requis' : ''}',
                          if (attr.attribute.description.trim().isNotEmpty)
                            attr.attribute.description.trim(),
                          if (isProjected) 'Projeté dans cet écran',
                          'Cliquer pour copier la liaison',
                        ];
                        return Tooltip(
                          message: tooltipParts.join('\n'),
                          child: _RepoPill(
                            key: ValueKey(
                              'ux-screen-repo-attr-${entry.alias}-${attr.path}',
                            ),
                            icon: isProjected ? Icons.check_rounded : null,
                            label: '${attr.path} : $typeInfo',
                            monospace: true,
                            backgroundColor: isProjected
                                ? colors.primaryContainer
                                : colors.surfaceContainerLow,
                            foregroundColor: isProjected
                                ? colors.onPrimaryContainer
                                : colors.onSurfaceVariant,
                            borderColor: isProjected
                                ? colors.primary.withValues(alpha: 0.45)
                                : colors.outlineVariant,
                            onTap: () =>
                                onCopyBinding(binding, 'Liaison attribut'),
                          ),
                        );
                      },
                    ),
                  for (final unknown in unknownProjected)
                    Tooltip(
                      message:
                          'Attribut « $unknown » référencé dans un bloc mais absent de l’objet métier « ${obj.name} »',
                      child: _RepoPill(
                        key: ValueKey(
                          'ux-screen-repo-unknown-attr-${entry.alias}-$unknown',
                        ),
                        icon: Icons.warning_amber_rounded,
                        label: unknown,
                        monospace: true,
                        backgroundColor: colors.errorContainer,
                        foregroundColor: colors.onErrorContainer,
                      ),
                    ),
                ],
              ),
            ],
            // Relations, Cycle de vie & Règles RG liées à l'objet
            if (obj.relations.isNotEmpty ||
                obj.lifecycleStates.isNotEmpty ||
                entry.relatedRules.isNotEmpty) ...[
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 5,
                children: [
                  for (final rel in obj.relations)
                    Builder(
                      builder: (context) {
                        final target = project.findBusinessObject(
                          rel.targetObjectId,
                        );
                        final targetLabel = target != null
                            ? SpecSuperDesignerExporter.repoAliasFor(target)
                            : rel.targetObjectId;
                        return Tooltip(
                          message:
                              'Relation ${rel.cardinality.label} vers ${target?.name ?? rel.targetObjectId}'
                              '${target != null && onJumpToRelatedObject != null ? '\nCliquer pour ouvrir dans Objets métiers ↗' : ''}',
                          child: _RepoPill(
                            key: target != null
                                ? ValueKey(
                                    'ux-screen-repo-rel-${entry.alias}-${rel.name}',
                                  )
                                : null,
                            icon: Icons.account_tree_outlined,
                            label:
                                '${rel.name} (${rel.cardinality.symbol} → $targetLabel)',
                            backgroundColor: colors.surfaceContainerHighest,
                            foregroundColor: colors.onSurfaceVariant,
                            onTap: target != null &&
                                    onJumpToRelatedObject != null
                                ? () => onJumpToRelatedObject!(target.id)
                                : null,
                          ),
                        );
                      },
                    ),
                  for (final state in obj.lifecycleStates)
                    _RepoPill(
                      icon: Icons.trip_origin_rounded,
                      label: state.effectiveLabel,
                      backgroundColor: colors.surfaceContainerHighest,
                      foregroundColor: colors.onSurfaceVariant,
                    ),
                  for (final rule in entry.relatedRules)
                    Tooltip(
                      message:
                          '${rule.code} — ${rule.title}'
                          '${onJumpToBusinessRule != null ? '\nCliquer pour ouvrir dans Règles de gestion ↗' : ''}',
                      child: _RepoPill(
                        key: ValueKey(
                          'ux-screen-repo-rule-${entry.alias}-${rule.id}',
                        ),
                        icon: Icons.gavel_rounded,
                        label: rule.code.trim().isNotEmpty
                            ? rule.code.trim()
                            : rule.title,
                        backgroundColor: colors.surfaceContainerHighest,
                        foregroundColor: colors.onSurface,
                        onTap: onJumpToBusinessRule == null
                            ? null
                            : () => onJumpToBusinessRule!(rule.id),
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

class _FlattenedRepoAttribute {
  const _FlattenedRepoAttribute({required this.path, required this.attribute});

  final String path;
  final BusinessAttribute attribute;
}

List<_FlattenedRepoAttribute> _flattenAttributes(
  List<BusinessAttribute> attributes, {
  String prefix = '',
}) {
  final result = <_FlattenedRepoAttribute>[];
  for (final attr in attributes) {
    final name = attr.name.trim();
    if (name.isEmpty) continue;
    final path = prefix.isEmpty ? name : '$prefix.$name';
    result.add(_FlattenedRepoAttribute(path: path, attribute: attr));
    if (attr.children.isNotEmpty) {
      result.addAll(_flattenAttributes(attr.children, prefix: path));
    }
  }
  return result;
}

class _RepoPill extends StatelessWidget {
  const _RepoPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.icon,
    this.monospace = false,
    this.borderColor,
    this.onTap,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final IconData? icon;
  final bool monospace;
  final Color? borderColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final pill = Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(6),
        border: borderColor == null ? null : Border.all(color: borderColor!),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 12, color: foregroundColor),
            const SizedBox(width: 4),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w600,
                fontFamily: monospace ? 'monospace' : null,
                color: foregroundColor,
              ),
            ),
          ),
        ],
      ),
    );
    if (onTap == null) return pill;
    return Material(
      type: MaterialType.transparency,
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: onTap,
        child: pill,
      ),
    );
  }
}

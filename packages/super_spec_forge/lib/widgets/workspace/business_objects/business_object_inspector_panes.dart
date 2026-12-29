/// Panneaux d'inspection d'objet métier et d'attribut dans l'atelier Objets métiers
/// ([BusinessObjectInspectorPane], [AttributeInspectorPane], [EnumValuesTable]).
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../../models/business_object_spec.dart';
import '../../../models/feature_object_sync_baseline.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/spec_forge_project.dart';
import '../../../models/value_object_spec.dart';
import '../../../services/business_object_diff_analyzer.dart';
import '../../../services/business_object_operations.dart';
import '../../../services/exporters/spec_super_designer_exporter.dart';
import '../../../services/feature_object_sync_engine.dart';
import '../../../services/spec_forge_controller.dart';
import '../../spec_forge_prism_scope.dart';
import '../attribute_constraints_editor.dart';
import '../business_object_diff_dialog.dart';
import '../replace_similar_business_object_dialog.dart';

/// Panneau inspecteur détaillé d'un [BusinessObjectSpec].
class BusinessObjectInspectorPane extends StatelessWidget {
  /// Construit le panneau inspecteur d'objet métier.
  const BusinessObjectInspectorPane({
    required this.project,
    required this.object,
    required this.controller,
    this.onEditMeta,
    this.onAddAttribute,
    this.onEditAttribute,
    this.onDeleteAttribute,
    this.onSelectAttribute,
    this.readOnly = false,
    this.diffBundle,
    this.isThreeWaySyncedUpToDateOverride,
    this.onOpenDiffDialog,
    this.onReplaceFromSimilar,
    this.onOpenObject,
    super.key,
  });

  /// Projet parent.
  final SpecForgeProject project;

  /// Objet métier sélectionné.
  final BusinessObjectSpec object;

  /// Contrôleur principal.
  final SpecForgeController controller;

  /// Action d'édition des métadonnées de l'objet.
  final VoidCallback? onEditMeta;

  /// Action d'ajout d'un attribut racine.
  final VoidCallback? onAddAttribute;

  /// Action d'édition d'un attribut.
  final ValueChanged<BusinessAttribute>? onEditAttribute;

  /// Action de suppression d'un attribut.
  final ValueChanged<BusinessAttribute>? onDeleteAttribute;

  /// Action optionnelle lors du clic sur un attribut racine pour l'inspecter.
  final ValueChanged<BusinessAttribute>? onSelectAttribute;

  /// Si vrai, masque toutes les actions de mutation (mode consultation).
  final bool readOnly;

  /// Agrégat optionnel de comparaison multi-sources de l'objet métier.
  final ObjectMultiSourceDiffBundle? diffBundle;

  /// Statut pré-calculé de synchro 3-voies pour la cible principale (évite de
  /// relancer `FeatureObjectSyncEngine.isSyncedUpToDateWithSource` pendant `build`).
  final bool? isThreeWaySyncedUpToDateOverride;

  /// Action optionnelle ouvrant la modale de comparatif multi-sources.
  final VoidCallback? onOpenDiffDialog;

  /// Action optionnelle ouvrant la modale « Importer / Remplacer depuis un objet similaire ».
  final VoidCallback? onReplaceFromSimilar;

  /// Action optionnelle pour ouvrir un autre objet métier référencé ou relié.
  final ValueChanged<BusinessObjectSpec>? onOpenObject;

  @override
  Widget build(BuildContext context) {
    return PrismCardExpertScope(
      toggleKey: ValueKey('prism-card-expert-object-${object.id}'),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final theme = Theme.of(cardCtx);
        final colors = theme.colorScheme;
        final prism = SpecForgePrismScope.of(cardCtx);
        final isLight = prism.infoLevel.isLight;
        final isExpert = prism.infoLevel.isExpert;
        final canEdit = !readOnly && prism.canEdit;
        final showTechnicalDetails =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              cardCtx,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
            );
        final totalAttrs = object.totalAttributeCount;
        final ratio = (totalAttrs / BusinessObjectSpec.maxAttributesPerObject)
            .clamp(0.0, 1.0);
        final gaugeColor = totalAttrs > BusinessObjectSpec.maxAttributesPerObject
            ? colors.error
            : (totalAttrs >= 160 ? colors.tertiary : colors.primary);
        final activeBundle = diffBundle;
        final primaryReport =
            (activeBundle != null && activeBundle.hasAnyReference)
            ? activeBundle.primaryReport
            : null;
        final removedAttributes =
            primaryReport?.removedAttributes ?? const <AttributeDiffEntry>[];

        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        !showTechnicalDetails
                            ? object.name
                            : '${object.name} (${object.technicalName})',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (isExpert && showTechnicalDetails)
                        Padding(
                          padding: const EdgeInsets.only(top: 2),
                          child: Text(
                            'id=${object.id} · tech=${object.technicalName} · ${object.relations.length} rel.',
                            key: ValueKey(
                              'inspector-object-expert-meta-${object.id}',
                            ),
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              fontSize: 10.5,
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      if (object.description.isNotEmpty)
                        Text(
                          object.description,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      _ObjectDesignOriginRow(
                        project: project,
                        object: object,
                        controller: controller,
                        diffBundle: diffBundle,
                      ),
                    ],
                  ),
                ),
                expertToggle,
                if (canEdit) ...[
              if (onEditMeta != null)
                IconButton(
                  tooltip: 'Modifier l’objet',
                  icon: const Icon(Icons.edit_outlined),
                  onPressed: onEditMeta,
                ),
              IconButton(
                tooltip: 'Supprimer l’objet',
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: () {
                  final next = BusinessObjectOperations.removeObject(
                    project.businessObjects,
                    object.id,
                  );
                  controller.updateProject(
                    project.copyWith(businessObjects: next),
                  );
                },
              ),
            ],
          ],
        ),
        if (showTechnicalDetails) ...[
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: ratio,
                  color: gaugeColor,
                  minHeight: 6,
                  borderRadius: BorderRadius.circular(4),
                ),
              ),
              const SizedBox(width: 10),
              Text(
                '$totalAttrs / ${BusinessObjectSpec.maxAttributesPerObject} attributs',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: gaugeColor,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          AttributeSchemaPreviewCard(
            title: 'Aperçu JSON Schema (${object.technicalName})',
            schemaBuilder: () => SpecSuperDesignerExporter.objectToJsonSchema(
              project,
              object,
            ),
            badges: [
              '$totalAttrs/${BusinessObjectSpec.maxAttributesPerObject} attributs',
              '${object.relations.length} relation(s)',
            ],
            trailing: canEdit
                ? Tooltip(
                    message:
                        'Rechercher un objet similaire (Design, autre Feature ou autre projet) pour remplacer ou fusionner cet objet sans casser son ID Spec',
                    child: FilledButton.tonalIcon(
                      key: ValueKey(
                        'spec-object-import-replace-btn-${object.id}',
                      ),
                      onPressed:
                          onReplaceFromSimilar ??
                          () async {
                            final result =
                                await ReplaceSimilarBusinessObjectDialog.show(
                                  cardCtx,
                                  controller: controller,
                                  targetObject: object,
                                );
                            if (result != null && cardCtx.mounted) {
                              ScaffoldMessenger.maybeOf(cardCtx)?.showSnackBar(
                                SnackBar(content: Text(result.formatSummary())),
                              );
                            }
                          },
                      icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                      label: const Text('Recherche similaire…'),
                    ),
                  )
                : null,
          ),
        ],
        if (primaryReport != null && activeBundle != null) ...[
          const SizedBox(height: 12),
          Builder(
            builder: (_) {
              final target = primaryReport.target;
              final syncBase = project.activeFeature.syncBaselineFor(object.id);
              final ObjectSyncSourceKind? targetSourceKind;
              String? targetFeatureId;
              String? targetDomainId;
              switch (target.kind) {
                case ObjectDiffReferenceKind.siblingFeature:
                  targetSourceKind = ObjectSyncSourceKind.feature;
                  targetFeatureId = target.featureId;
                case ObjectDiffReferenceKind.designDomain:
                  targetSourceKind = ObjectSyncSourceKind.designDomain;
                  targetDomainId = target.domainId;
                case ObjectDiffReferenceKind.syncBaseline:
                  if (target.domainId != null) {
                    targetSourceKind = ObjectSyncSourceKind.designDomain;
                    targetDomainId = target.domainId;
                  } else if (target.featureId != null) {
                    targetSourceKind = ObjectSyncSourceKind.feature;
                    targetFeatureId = target.featureId;
                  } else {
                    targetSourceKind = null;
                  }
              }
              final hasSyncBaselineForTarget =
                  syncBase != null &&
                  targetSourceKind != null &&
                  syncBase.sourceKind == targetSourceKind &&
                  ((targetSourceKind == ObjectSyncSourceKind.feature &&
                          syncBase.sourceFeatureId.trim() ==
                              (targetFeatureId ?? '').trim()) ||
                      (targetSourceKind == ObjectSyncSourceKind.designDomain &&
                          syncBase.sourceDomainId.trim() ==
                              (targetDomainId ?? '').trim()));
              final isSyncedUpToDate =
                  hasSyncBaselineForTarget &&
                  (isThreeWaySyncedUpToDateOverride ??
                      FeatureObjectSyncEngine.isSyncedUpToDateWithSource(
                        project: project,
                        objectId: object.id,
                        sourceKind: targetSourceKind,
                        sourceFeatureId: targetFeatureId,
                        sourceDomainId: targetDomainId,
                        catalog: controller.domainCatalog,
                        modelPreferences: controller.modelPreferences,
                      ));
              return _InspectorObjectDiffBanner(
                key: ValueKey('inspector-object-diff-banner-${object.id}'),
                objectId: object.id,
                bundle: activeBundle,
                primaryReport: primaryReport,
                isThreeWaySyncedUpToDate: isSyncedUpToDate,
                hasSyncBaselineForTarget: hasSyncBaselineForTarget,
                onOpenDiffDialog: onOpenDiffDialog,
              );
            },
          ),
          if (removedAttributes.isNotEmpty) ...[
            const SizedBox(height: 10),
            _InspectorRemovedAttributesSection(
              key: ValueKey('inspector-removed-attrs-${object.id}'),
              primaryReport: primaryReport,
              removedAttributes: removedAttributes,
              onOpenDiffDialog: onOpenDiffDialog,
            ),
          ],
        ],
        const SizedBox(height: 16),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 6,
          children: [
            Text(
              'Attributs & sous-objets (${object.attributes.length} racine)',
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (canEdit && onAddAttribute != null)
              OutlinedButton.icon(
                key: const ValueKey('spec-objects-add-attr'),
                onPressed: onAddAttribute,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Ajouter'),
              ),
          ],
        ),
        const SizedBox(height: 8),
        if (object.attributes.isEmpty)
          Text(
            'Aucun attribut défini.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          )
        else
          for (final attr in object.attributes)
            Builder(
              builder: (context) {
                final attrDiff = primaryReport?.entryForAttributePath(<String>[
                  attr.id,
                ]);
                final attrDisplayName = _formatAttributeDisplayName(
                  attr,
                  showTechnicalDetails: showTechnicalDetails,
                );
                final attrTypeLabel = showTechnicalDetails
                    ? (attr.isArray
                          ? '${attr.type.dslKeyword}[]'
                          : attr.type.dslKeyword)
                    : _formatBusinessAttributeTypeLabel(project, attr);
                final showExamples =
                    !isLight && attr.schemaConstraints.examples.isNotEmpty;
                return Card(
                  elevation: 0,
                  margin: const EdgeInsets.only(bottom: 6),
                  color: colors.surfaceContainerLow,
                  child: ListTile(
                    dense: true,
                    onTap: onSelectAttribute != null
                        ? () => onSelectAttribute!(attr)
                        : null,
                    title: Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          attrDisplayName,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        if (attrDiff != null && attrDiff.hasSubtreeChanges)
                          AttributeDiffStatusPill(
                            entry: attrDiff,
                            compact: false,
                            onTap: onOpenDiffDialog,
                          ),
                        Chip(
                          label: Text(attrTypeLabel),
                          visualDensity: VisualDensity.compact,
                        ),
                        if (!showTechnicalDetails && attr.required)
                          const Chip(
                            label: Text('Obligatoire'),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (attr.type == BusinessAttributeType.object)
                          Chip(
                            label: Text(
                              '${attr.children.length} sous-champ(s)',
                            ),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (showTechnicalDetails &&
                            attr.isArray &&
                            attr.estimatedMaxRows != null)
                          Chip(
                            label: Text('max ${attr.estimatedMaxRows} lignes'),
                            visualDensity: VisualDensity.compact,
                          ),
                        if (showTechnicalDetails &&
                            attr.schemaConstraints.isNotEmpty)
                          Chip(
                            label: Text(attr.schemaConstraints.formatSummary()),
                            visualDensity: VisualDensity.compact,
                          ),
                      ],
                    ),
                    subtitle: (attr.description.isEmpty && !showExamples)
                        ? null
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (attr.description.isNotEmpty)
                                Text(
                                  attr.description,
                                  maxLines: isLight ? 2 : null,
                                  overflow: isLight
                                      ? TextOverflow.ellipsis
                                      : null,
                                ),
                              if (showExamples)
                                Text(
                                  'Exemples : ${attr.schemaConstraints.examples.map(_formatExampleValue).join(', ')}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.primary,
                                    fontFamily: showTechnicalDetails
                                        ? 'monospace'
                                        : null,
                                  ),
                                ),
                            ],
                          ),
                    trailing: () {
                      final refTarget =
                          attr.type == BusinessAttributeType.reference &&
                              attr.referenceObjectId.trim().isNotEmpty
                          ? project.findBusinessObject(attr.referenceObjectId)
                          : null;
                      final canOpenRef = refTarget != null && onOpenObject != null;
                      if (canEdit &&
                          (onEditAttribute != null ||
                              onDeleteAttribute != null)) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canOpenRef)
                              IconButton(
                                tooltip:
                                    'Ouvrir l’objet « ${refTarget.name} »',
                                icon: Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                  color: colors.primary,
                                ),
                                onPressed: () => onOpenObject!(refTarget),
                              ),
                            if (onEditAttribute != null)
                              IconButton(
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  size: 16,
                                ),
                                onPressed: () => onEditAttribute!(attr),
                              ),
                            if (onDeleteAttribute != null)
                              IconButton(
                                icon: const Icon(
                                  Icons.close_rounded,
                                  size: 16,
                                ),
                                onPressed: () => onDeleteAttribute!(attr),
                              ),
                          ],
                        );
                      }
                      if (canOpenRef || onSelectAttribute != null) {
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            if (canOpenRef)
                              IconButton(
                                tooltip:
                                    'Ouvrir l’objet « ${refTarget.name} »',
                                icon: Icon(
                                  Icons.open_in_new_rounded,
                                  size: 16,
                                  color: colors.primary,
                                ),
                                onPressed: () => onOpenObject!(refTarget),
                              ),
                            if (onSelectAttribute != null)
                              Icon(
                                Icons.chevron_right_rounded,
                                size: 18,
                                color: colors.onSurfaceVariant,
                              ),
                          ],
                        );
                      }
                      return null;
                    }(),
                  ),
                );
              },
            ),
        if (object.relations.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Relations (${object.relations.length})',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 6),
          for (final rel in object.relations)
            Builder(
              builder: (context) {
                final targetObj = project.findBusinessObject(rel.targetObjectId);
                final canOpenTarget = targetObj != null && onOpenObject != null;
                return ListTile(
                  dense: true,
                  leading: const Icon(Icons.link_rounded, size: 18),
                  onTap: canOpenTarget ? () => onOpenObject!(targetObj) : null,
                  title: Text(
                    showTechnicalDetails
                        ? '${rel.name} → ${targetObj?.name ?? rel.targetObjectId} (${rel.cardinality.symbol})'
                        : '${rel.name} → ${targetObj?.name ?? 'Objet lié'} (${rel.cardinality.label})',
                    style: canOpenTarget
                        ? TextStyle(
                            color: colors.primary,
                            fontWeight: FontWeight.w500,
                          )
                        : null,
                  ),
                  subtitle: rel.description.isEmpty
                      ? null
                      : Text(rel.description),
                  trailing: canOpenTarget
                      ? Icon(
                          Icons.open_in_new_rounded,
                          size: 16,
                          color: colors.primary,
                        )
                      : null,
                );
              },
            ),
        ],
        if (object.lifecycleStates.isNotEmpty) ...[
          const SizedBox(height: 16),
          Text(
            'Cycle de vie (${object.lifecycleStates.length} états)',
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final s in object.lifecycleStates)
                Chip(
                  avatar: Icon(
                    s.isInitial
                        ? Icons.play_circle_outline_rounded
                        : (s.isTerminal
                              ? Icons.stop_circle_outlined
                              : Icons.circle_outlined),
                    size: 16,
                  ),
                  label: Text(s.effectiveLabel),
                ),
            ],
          ),
          if (!isLight && object.lifecycleTransitions.isNotEmpty) ...[
            const SizedBox(height: 8),
            ...() {
              final stateLabels = <String, String>{
                for (final s in object.lifecycleStates)
                  s.name: s.effectiveLabel,
              };
              return [
                for (final tr in object.lifecycleTransitions)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text(
                      showTechnicalDetails
                          ? '• ${tr.fromState} → ${tr.toState}'
                                '${tr.trigger.isEmpty ? '' : ' (${tr.trigger})'}'
                                '${tr.guardSummary.isEmpty ? '' : ' — Garde : ${tr.guardSummary}'}'
                          : '• ${stateLabels[tr.fromState] ?? tr.fromState} → ${stateLabels[tr.toState] ?? tr.toState}'
                                '${tr.trigger.isEmpty ? '' : ' (${tr.trigger})'}'
                                '${tr.guardSummary.isEmpty ? '' : ' — Condition : ${tr.guardSummary}'}',
                      style: theme.textTheme.bodySmall,
                    ),
                  ),
              ];
            }(),
          ],
        ],
      ],
    );
      },
    );
  }
}

class _ObjectDesignOriginRow extends StatelessWidget {
  const _ObjectDesignOriginRow({
    required this.project,
    required this.object,
    required this.controller,
    this.diffBundle,
  });

  final SpecForgeProject project;
  final BusinessObjectSpec object;
  final SpecForgeController controller;
  final ObjectMultiSourceDiffBundle? diffBundle;

  @override
  Widget build(BuildContext context) {
    final catalog = controller.domainCatalog;
    final syncBase = project.activeFeature.syncBaselineFor(object.id);
    final target = diffBundle?.primaryReport?.target;

    String? domainId;
    String? domainName;

    if (syncBase != null &&
        syncBase.sourceKind == ObjectSyncSourceKind.designDomain) {
      domainId = syncBase.sourceDomainId.trim();
      domainName = syncBase.sourceDomainName.trim();
    } else if (target != null && target.domainId != null) {
      domainId = target.domainId!.trim();
      domainName = target.domainName?.trim();
    } else {
      for (final f in project.activeFeature.impactAnalysis.findings) {
        if (f.targetKind.name == 'businessObject' &&
            (f.targetId == object.id ||
                f.targetCode == object.technicalName ||
                f.targetName == object.name)) {
          if (f.targetDomainId.trim().isNotEmpty) {
            domainId = f.targetDomainId.trim();
          }
          if (f.targetDomainName.trim().isNotEmpty) {
            domainName = f.targetDomainName.trim();
          }
          break;
        }
      }
    }

    if ((domainName == null || domainName.isEmpty) &&
        domainId != null &&
        domainId.isNotEmpty) {
      for (final d in catalog.domains) {
        if (d.id == domainId) {
          domainName = d.name.trim();
          break;
        }
      }
    }

    final serviceNames = <String>[];
    if (domainId != null && domainId.isNotEmpty) {
      for (final s in catalog.microservices) {
        if (s.domainId == domainId && s.name.trim().isNotEmpty) {
          serviceNames.add(s.name.trim());
        }
      }
    }

    final hasDomain = domainName != null && domainName.isNotEmpty;
    final hasServices = serviceNames.isNotEmpty;
    if (!hasDomain && !hasServices) {
      return const SizedBox.shrink();
    }

    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          if (hasDomain)
            _OriginBadge(
              icon: Icons.domain_rounded,
              label: 'Domaine : $domainName',
              colors: colors,
              theme: theme,
            ),
          if (hasServices)
            _OriginBadge(
              icon: Icons.dns_outlined,
              label:
                  'Applicatif${serviceNames.length > 1 ? 's' : ''} : ${serviceNames.join(', ')}',
              colors: colors,
              theme: theme,
            ),
        ],
      ),
    );
  }
}

class _OriginBadge extends StatelessWidget {
  const _OriginBadge({
    required this.icon,
    required this.label,
    required this.colors,
    required this.theme,
  });

  final IconData icon;
  final String label;
  final ColorScheme colors;
  final ThemeData theme;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
        borderRadius: BorderRadius.circular(6),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: colors.primary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onSurface,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Panneau inspecteur détaillé d'un [BusinessAttribute].
class AttributeInspectorPane extends StatelessWidget {
  /// Construit le panneau inspecteur d'attribut.
  const AttributeInspectorPane({
    required this.project,
    required this.object,
    required this.attribute,
    required this.attributePath,
    required this.onBackToObject,
    this.onEditAttribute,
    this.onAddChildAttribute,
    this.onDeleteAttribute,
    this.onExtractToSeparateObject,
    this.onSelectChildAttribute,
    this.readOnly = false,
    this.availableValueObjects = const <ResolvedValueObject>[],
    this.onPromoteToValueObject,
    this.attributeDiffEntry,
    this.diffReferenceLabel,
    this.onOpenDiffDialog,
    this.onOpenReferencedObject,
    this.onOpenValueObject,
    super.key,
  });

  /// Projet parent.
  final SpecForgeProject project;

  /// Objet métier propriétaire.
  final BusinessObjectSpec object;

  /// Attribut inspecté.
  final BusinessAttribute attribute;

  /// Chemin d'IDs menant à [attribute].
  final List<String> attributePath;

  /// Retourne à la vue de l'objet parent.
  final VoidCallback onBackToObject;

  /// Ouvre le dialogue d'édition de l'attribut.
  final VoidCallback? onEditAttribute;

  /// Ajoute un sous-attribut (si type `object`).
  final VoidCallback? onAddChildAttribute;

  /// Supprime l'attribut.
  final VoidCallback? onDeleteAttribute;

  /// Extrait un tableau > 200 lignes vers un objet séparé.
  final VoidCallback? onExtractToSeparateObject;

  /// Action optionnelle lors du clic sur un sous-attribut pour l'inspecter.
  final ValueChanged<BusinessAttribute>? onSelectChildAttribute;

  /// Si vrai, masque toutes les actions de mutation (mode consultation).
  final bool readOnly;

  /// Value Objects visibles dans le contexte (Domaine + Shared Kernel).
  final List<ResolvedValueObject> availableValueObjects;

  /// Action optionnelle pour promouvoir un attribut primitif/sous-objet en Value Object.
  final VoidCallback? onPromoteToValueObject;

  /// Entrée d'écart optionnelle de l'attribut inspecté par rapport à la référence principale.
  final AttributeDiffEntry? attributeDiffEntry;

  /// Libellé de la source de référence comparée pour [attributeDiffEntry].
  final String? diffReferenceLabel;

  /// Action optionnelle ouvrant la modale de comparatif multi-sources complet.
  final VoidCallback? onOpenDiffDialog;

  /// Action optionnelle pour ouvrir l'objet métier référencé par cet attribut.
  final ValueChanged<BusinessObjectSpec>? onOpenReferencedObject;

  /// Action optionnelle pour ouvrir le Value Object de cet attribut.
  final ValueChanged<ResolvedValueObject>? onOpenValueObject;

  @override
  Widget build(BuildContext context) {
    return PrismCardExpertScope(
      toggleKey: ValueKey(
        'prism-card-expert-attr-${object.id}-${attribute.id}',
      ),
      builder: (cardCtx, expertToggle, isLocalExpert) {
        final theme = Theme.of(cardCtx);
        final colors = theme.colorScheme;
        final prism = SpecForgePrismScope.of(cardCtx);
        final isLight = prism.infoLevel.isLight;
        final isExpert = prism.infoLevel.isExpert;
        final canEdit = !readOnly && prism.canEdit;
        final showTechnicalDetails =
            !isLight &&
            SpecForgePageVisibilityScope.isNotionVisible(
              cardCtx,
              descriptor: SpecForgePageVisibilityCatalog.specWizard,
              notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
            );
        final attrDisplayName = _formatAttributeDisplayName(
          attribute,
          showTechnicalDetails: showTechnicalDetails,
        );
        final pathBreadcrumbs =
            BusinessObjectOperations.resolveAttributePathNames(
              object.attributes,
              attributePath,
            );
        final referencedObject =
            attribute.referenceObjectId.trim().isNotEmpty
            ? project.findBusinessObject(attribute.referenceObjectId)
            : null;
        final canOpenReferenced =
            referencedObject != null && onOpenReferencedObject != null;

        return ListView(
          padding: const EdgeInsets.all(18),
          children: [
            LayoutBuilder(
              builder: (context, headerConstraints) {
                final maxOpenRefWidth =
                    (headerConstraints.maxWidth * 0.38).clamp(68.0, 220.0);
                return Row(
                  children: [
                    Expanded(
                      child: Align(
                        alignment: Alignment.centerLeft,
                        child: TextButton.icon(
                          onPressed: onBackToObject,
                          icon: const Icon(Icons.arrow_back_rounded, size: 16),
                          label: Text(
                            showTechnicalDetails
                                ? object.technicalName
                                : object.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                          ),
                        ),
                      ),
                    ),
                    if (canOpenReferenced) ...[
                      const SizedBox(width: 4),
                      ConstrainedBox(
                        constraints: BoxConstraints(maxWidth: maxOpenRefWidth),
                        child: Tooltip(
                          message:
                              'Ouvrir l’objet référencé « ${referencedObject.name} » (${referencedObject.technicalName})',
                          child: TextButton.icon(
                            key: ValueKey(
                              'spec-attr-inspector-open-ref-btn-${attribute.id}',
                            ),
                            style: TextButton.styleFrom(
                              visualDensity: VisualDensity.compact,
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 6,
                              ),
                            ),
                            onPressed: () =>
                                onOpenReferencedObject!(referencedObject),
                            icon: const Icon(
                              Icons.open_in_new_rounded,
                              size: 15,
                            ),
                            label: Text(
                              showTechnicalDetails
                                  ? referencedObject.technicalName
                                  : referencedObject.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                        ),
                      ),
                    ],
                    expertToggle,
                    if (canEdit) ...[
                      if (onEditAttribute != null)
                        IconButton(
                          tooltip: 'Modifier',
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: onEditAttribute,
                        ),
                      if (onDeleteAttribute != null)
                        IconButton(
                          tooltip: 'Supprimer',
                          icon: const Icon(Icons.delete_outline_rounded),
                          onPressed: onDeleteAttribute,
                        ),
                    ],
                  ],
                );
              },
            ),
            const SizedBox(height: 6),
            Text(
              attrDisplayName,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (isExpert && showTechnicalDetails)
              Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  'id=${attribute.id} · path=${object.technicalName}.${pathBreadcrumbs.join('.')}',
                  key: ValueKey('inspector-attr-expert-meta-${attribute.id}'),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    fontSize: 10.5,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
            const SizedBox(height: 8),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Chip(
                  label: Text(
                    showTechnicalDetails
                        ? '${attribute.type.label} (${attribute.type.dslKeyword})'
                        : _formatBusinessAttributeTypeLabel(
                            project,
                            attribute,
                            availableValueObjects: availableValueObjects,
                          ),
                  ),
                ),
                if (attribute.required)
                  Chip(
                    label: Text(
                      showTechnicalDetails ? 'Obligatoire (!)' : 'Obligatoire',
                    ),
                  ),
                if (showTechnicalDetails && attribute.nullable)
                  const Chip(label: Text('Nullable (?)')),
                if (attribute.unique) const Chip(label: Text('Unique')),
                if (showTechnicalDetails && attribute.isArray)
                  const Chip(label: Text('Tableau ([])')),
                if (showTechnicalDetails &&
                    attribute.isArray &&
                    attribute.estimatedMaxRows != null)
                  Chip(label: Text('Max ${attribute.estimatedMaxRows} lignes')),
                if (showTechnicalDetails &&
                    attribute.schemaConstraints.xMask != null)
                  Chip(
                    key: const ValueKey('spec-attr-inspector-x-mask'),
                    avatar: Icon(
                      Icons.password_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                    label: Text('x-mask: ${attribute.schemaConstraints.xMask}'),
                  ),
                if (showTechnicalDetails &&
                    attribute.schemaConstraints.xSearchable == true)
                  Chip(
                    key: const ValueKey('spec-attr-inspector-x-searchable'),
                    avatar: Icon(
                      Icons.search_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                    label: const Text('x-searchable'),
                  ),
                if (showTechnicalDetails &&
                    attribute.schemaConstraints.xDatabaseIndex == true)
                  Chip(
                    key: const ValueKey('spec-attr-inspector-x-database-index'),
                    avatar: Icon(
                      Icons.storage_rounded,
                      size: 15,
                      color: colors.primary,
                    ),
                    label: const Text('x-database-index'),
                  ),
              ],
            ),
            if (attributeDiffEntry != null &&
                attributeDiffEntry!.hasSubtreeChanges &&
                diffReferenceLabel != null) ...[
              const SizedBox(height: 10),
              AttributePropertyDiffCard(
                key: ValueKey('inspector-attr-diff-card-${attribute.id}'),
                entry: attributeDiffEntry!,
                referenceLabel: diffReferenceLabel!,
                onOpenFullDiff: onOpenDiffDialog,
              ),
            ],
            if (attribute.description.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(attribute.description),
            ],
            if (attribute.constraints.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                'Contraintes : ${attribute.constraints}',
                style: theme.textTheme.bodySmall,
              ),
            ],
            if (attribute.enumValues.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(
                'Choix de l’énumération (${attribute.enumValues.length})',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              EnumValuesTable(
                key: const ValueKey('spec-attr-inspector-enum-table'),
                values: attribute.enumValues,
                names: attribute.schemaConstraints.enumNames,
                descriptions: attribute.schemaConstraints.enumDescriptions,
                showTechnicalDetails: showTechnicalDetails,
              ),
            ],
            if (attribute.schemaConstraints.examples.isNotEmpty) ...[
              const SizedBox(height: 10),
              Text(
                'Exemples',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                key: const ValueKey('spec-attr-inspector-examples'),
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ex in attribute.schemaConstraints.examples)
                    Chip(
                      avatar: Icon(
                        Icons.lightbulb_outline_rounded,
                        size: 15,
                        color: colors.primary,
                      ),
                      label: Text(
                        _formatExampleValue(ex),
                        style: showTechnicalDetails
                            ? const TextStyle(fontFamily: 'monospace')
                            : null,
                      ),
                      visualDensity: VisualDensity.compact,
                    ),
                ],
              ),
            ],
            if (attribute.referenceObjectId.isNotEmpty) ...[
              const SizedBox(height: 10),
              if (canOpenReferenced)
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Text(
                      'Référence vers :',
                      style: theme.textTheme.bodySmall,
                    ),
                    InkWell(
                      key: ValueKey(
                        'spec-attr-inspector-ref-link-${attribute.id}',
                      ),
                      borderRadius: BorderRadius.circular(4),
                      onTap: () => onOpenReferencedObject!(referencedObject),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 2,
                          vertical: 1,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              showTechnicalDetails
                                  ? '${referencedObject.name} (${referencedObject.technicalName})'
                                  : referencedObject.name,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.primary,
                                fontWeight: FontWeight.w600,
                                decoration: TextDecoration.underline,
                                decorationColor: colors.primary.withValues(
                                  alpha: 0.7,
                                ),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Icon(
                              Icons.open_in_new_rounded,
                              size: 14,
                              color: colors.primary,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ],
                )
              else
                Text(
                  'Référence vers : ${referencedObject?.name ?? (showTechnicalDetails ? attribute.referenceObjectId : 'Objet lié')}',
                  style: theme.textTheme.bodySmall,
                ),
            ],
            if (attribute.type == BusinessAttributeType.valueObject) ...[
              const SizedBox(height: 10),
              _ValueObjectSummaryCard(
                valueObjectId: attribute.valueObjectId,
                availableValueObjects: availableValueObjects,
                showTechnicalDetails: showTechnicalDetails,
                onOpen: onOpenValueObject,
              ),
            ] else if (canEdit &&
                showTechnicalDetails &&
                onPromoteToValueObject != null &&
                attribute.type != BusinessAttributeType.reference) ...[
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerLeft,
                child: OutlinedButton.icon(
                  key: const ValueKey('spec-attr-promote-to-vo-btn'),
                  onPressed: onPromoteToValueObject,
                  icon: const Icon(Icons.diamond_outlined, size: 16),
                  label: const Text('Promouvoir en Value Object'),
                ),
              ),
            ],
            if (showTechnicalDetails) ...[
              const SizedBox(height: 12),
              AttributeSchemaPreviewCard(
                schemaBuilder: () =>
                    SpecSuperDesignerExporter.attributeToJsonSchema(
                      attribute,
                      valueObjects: [
                        for (final item in availableValueObjects) item.spec,
                      ],
                      valueObjectScopes: {
                        for (final item in availableValueObjects)
                          item.spec.id: item.scope,
                      },
                    ),
                badges: attribute.schemaConstraints.describeBadges(),
              ),
            ],
            if (showTechnicalDetails &&
                canEdit &&
                onExtractToSeparateObject != null) ...[
              const SizedBox(height: 14),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer.withValues(alpha: 0.5),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Règle tableau imbriqué (max 200 lignes)',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Si ce tableau doit dépasser 200 lignes fonctionnelles, extrayez-le en objet métier séparé relié par relation 1:N.',
                      style: theme.textTheme.bodySmall,
                    ),
                    const SizedBox(height: 8),
                    FilledButton.tonalIcon(
                      key: const ValueKey('spec-objects-extract-array'),
                      onPressed: onExtractToSeparateObject,
                      icon: const Icon(Icons.call_split_rounded, size: 16),
                      label: const Text('Extraire en objet métier dédié'),
                    ),
                  ],
                ),
              ),
            ],
            if (attribute.type == BusinessAttributeType.object) ...[
              const SizedBox(height: 16),
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Text(
                    'Sous-attributs (${attribute.children.length})',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (onAddChildAttribute != null && canEdit)
                    OutlinedButton.icon(
                      key: const ValueKey('spec-objects-add-subattr'),
                      onPressed: onAddChildAttribute,
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Ajouter sous-attribut'),
                    ),
                ],
              ),
              const SizedBox(height: 8),
              if (attribute.children.isEmpty)
                Text(
                  'Aucun sous-attribut dans ce sous-objet.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                )
              else
                for (final child in attribute.children)
                  Builder(
                    builder: (context) {
                      final childDiff = attributeDiffEntry?.children
                          .where(
                            (c) =>
                                c.currentAttributePath.isNotEmpty &&
                                c.currentAttributePath.last == child.id,
                          )
                          .firstOrNull;
                      final childName = _formatAttributeDisplayName(
                        child,
                        showTechnicalDetails: showTechnicalDetails,
                      );
                      final childLabel = showTechnicalDetails
                          ? '${child.name} : ${child.type.dslKeyword}${child.isArray ? '[]' : ''}'
                          : '$childName · ${_formatBusinessAttributeTypeLabel(project, child, availableValueObjects: availableValueObjects)}';
                      return Card(
                        elevation: 0,
                        color: colors.surfaceContainerLow,
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          onTap: onSelectChildAttribute != null
                              ? () => onSelectChildAttribute!(child)
                              : null,
                          title: Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(childLabel),
                              if (childDiff != null &&
                                  childDiff.hasSubtreeChanges)
                                AttributeDiffStatusPill(
                                  entry: childDiff,
                                  compact: true,
                                  onTap: onOpenDiffDialog,
                                ),
                            ],
                          ),
                          subtitle: child.description.isEmpty
                              ? null
                              : Text(child.description),
                          trailing: onSelectChildAttribute != null
                              ? Icon(
                                  Icons.chevron_right_rounded,
                                  size: 18,
                                  color: colors.onSurfaceVariant,
                                )
                              : null,
                        ),
                      );
                    },
                  ),
            ],
          ],
        );
      },
    );
  }
}

class _InspectorObjectDiffBanner extends StatelessWidget {
  const _InspectorObjectDiffBanner({
    required this.objectId,
    required this.bundle,
    required this.primaryReport,
    this.isThreeWaySyncedUpToDate = false,
    this.hasSyncBaselineForTarget = false,
    this.onOpenDiffDialog,
    super.key,
  });

  final String objectId;
  final ObjectMultiSourceDiffBundle bundle;
  final BusinessObjectDiffReport primaryReport;
  final bool isThreeWaySyncedUpToDate;
  final bool hasSyncBaselineForTarget;
  final VoidCallback? onOpenDiffDialog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final extraSourceCount = bundle.availableTargets.length - 1;
    final upstreamDrifted = hasSyncBaselineForTarget && !isThreeWaySyncedUpToDate;

    final ({Color bg, Color fg, Color border, IconData icon}) palette;
    if (primaryReport.isIdentical || isThreeWaySyncedUpToDate) {
      palette = (
        bg: Colors.teal.withValues(alpha: isDark ? 0.20 : 0.10),
        fg: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
        border: Colors.teal.withValues(alpha: isDark ? 0.46 : 0.34),
        icon: Icons.check_circle_outline_rounded,
      );
    } else if (primaryReport.modifiedCount == 0 &&
        primaryReport.removedCount == 0 &&
        primaryReport.metadataDiffs.isEmpty &&
        primaryReport.addedCount > 0 &&
        !upstreamDrifted) {
      palette = (
        bg: Colors.blue.withValues(alpha: isDark ? 0.20 : 0.10),
        fg: isDark ? Colors.lightBlue.shade200 : Colors.blue.shade800,
        border: Colors.blue.withValues(alpha: isDark ? 0.46 : 0.34),
        icon: Icons.compare_arrows_rounded,
      );
    } else {
      palette = (
        bg: Colors.orange.withValues(alpha: isDark ? 0.20 : 0.11),
        fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
        border: Colors.orange.withValues(alpha: isDark ? 0.48 : 0.36),
        icon: upstreamDrifted
            ? Icons.sync_problem_rounded
            : Icons.compare_arrows_rounded,
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
      decoration: BoxDecoration(
        color: palette.bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: palette.border),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 4,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(palette.icon, size: 16, color: palette.fg),
                  Flexible(
                    child: Text(
                      'Comparé à ${primaryReport.target.label} : ${primaryReport.detailedDeltaLabel}',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: palette.fg,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ],
              ),
              if (isThreeWaySyncedUpToDate)
                Container(
                  key: ValueKey('inspector-object-synced-pill-$objectId'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    'Synchro 3-voies à jour',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                )
              else if (upstreamDrifted)
                Container(
                  key: ValueKey('inspector-object-sync-needed-pill-$objectId'),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.72),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    'Source modifiée · synchro requise',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.fg,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              if (extraSourceCount > 0)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surface.withValues(alpha: 0.65),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: palette.border),
                  ),
                  child: Text(
                    '+ $extraSourceCount autre(s) source(s)',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: palette.fg,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
            ],
          ),
          TextButton.icon(
            key: ValueKey('inspector-open-diff-btn-$objectId'),
            style: TextButton.styleFrom(
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: onOpenDiffDialog,
            icon: const Icon(Icons.difference_outlined, size: 15),
            label: const Text('Voir le diff'),
          ),
        ],
      ),
    );
  }
}

class _InspectorRemovedAttributesSection extends StatelessWidget {
  const _InspectorRemovedAttributesSection({
    required this.primaryReport,
    required this.removedAttributes,
    this.onOpenDiffDialog,
    super.key,
  });

  final BusinessObjectDiffReport primaryReport;
  final List<AttributeDiffEntry> removedAttributes;
  final VoidCallback? onOpenDiffDialog;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final fg = isDark ? Colors.red.shade200 : Colors.red.shade800;
    final border = Colors.red.withValues(alpha: isDark ? 0.45 : 0.32);
    final bg = Colors.red.withValues(alpha: isDark ? 0.14 : 0.07);

    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 8,
        children: [
          Row(
            spacing: 6,
            children: [
              Icon(Icons.remove_circle_outline_rounded, size: 16, color: fg),
              Expanded(
                child: Text(
                  'Attributs non repris / supprimés de '
                  '${primaryReport.target.shortBadgePrefix} '
                  '(-${removedAttributes.length})',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: fg,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          for (final entry in removedAttributes)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.surface.withValues(alpha: 0.72),
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: border.withValues(alpha: 0.65)),
              ),
              child: Wrap(
                spacing: 8,
                runSpacing: 4,
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        entry.displayPath,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.lineThrough,
                          color: fg,
                        ),
                      ),
                      if (entry.typeSummary.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 1.5,
                          ),
                          decoration: BoxDecoration(
                            color: colors.surfaceContainerHighest,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            entry.typeSummary,
                            style: theme.textTheme.labelSmall?.copyWith(
                              fontFamily: 'monospace',
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                  AttributeDiffStatusPill(
                    entry: entry,
                    compact: false,
                    onTap: onOpenDiffDialog,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

/// Tableau récapitulatif des valeurs d'énumération (`enum`, `x-enumNames`, `x-enumDescriptions`).
class EnumValuesTable extends StatelessWidget {
  /// Construit le tableau d'énumération.
  const EnumValuesTable({
    required this.values,
    required this.names,
    required this.descriptions,
    this.showTechnicalDetails = true,
    super.key,
  });

  /// Valeurs techniques.
  final List<String> values;

  /// Libellés humains associés (`x-enumNames`).
  final List<String> names;

  /// Descriptions associées (`x-enumDescriptions`).
  final List<String> descriptions;

  /// Affiche la colonne des codes techniques et les noms de propriétés JSON Schema.
  final bool showTechnicalDetails;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Table(
        columnWidths: showTechnicalDetails
            ? const {
                0: FlexColumnWidth(1.0),
                1: FlexColumnWidth(1.2),
                2: FlexColumnWidth(1.8),
              }
            : const {
                0: FlexColumnWidth(1.2),
                1: FlexColumnWidth(2.0),
              },
        defaultVerticalAlignment: TableCellVerticalAlignment.middle,
        border: TableBorder(
          horizontalInside: BorderSide(
            color: colors.outlineVariant.withValues(alpha: 0.6),
          ),
        ),
        children: [
          TableRow(
            decoration: BoxDecoration(color: colors.surfaceContainerLow),
            children: showTechnicalDetails
                ? [
                    _headerCell(theme, 'Valeur (enum)'),
                    _headerCell(theme, 'Nom (x-enumNames)'),
                    _headerCell(theme, 'Descriptif (x-enumDescriptions)'),
                  ]
                : [
                    _headerCell(theme, 'Choix'),
                    _headerCell(theme, 'Description'),
                  ],
          ),
          for (var i = 0; i < values.length; i++)
            TableRow(
              children: showTechnicalDetails
                  ? [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text(
                          values[i],
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'monospace',
                            fontWeight: FontWeight.w700,
                            color: colors.primary,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text(
                          i < names.length && names[i].trim().isNotEmpty
                              ? names[i].trim()
                              : '—',
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight:
                                i < names.length && names[i].trim().isNotEmpty
                                ? FontWeight.w600
                                : FontWeight.w400,
                            color:
                                i < names.length && names[i].trim().isNotEmpty
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text(
                          i < descriptions.length &&
                                  descriptions[i].trim().isNotEmpty
                              ? descriptions[i].trim()
                              : '—',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color:
                                i < descriptions.length &&
                                    descriptions[i].trim().isNotEmpty
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ]
                  : [
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text(
                          i < names.length && names[i].trim().isNotEmpty
                              ? names[i].trim()
                              : values[i],
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w600,
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 7,
                        ),
                        child: Text(
                          i < descriptions.length &&
                                  descriptions[i].trim().isNotEmpty
                              ? descriptions[i].trim()
                              : '—',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color:
                                i < descriptions.length &&
                                    descriptions[i].trim().isNotEmpty
                                ? colors.onSurface
                                : colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
            ),
        ],
      ),
    );
  }

  Widget _headerCell(ThemeData theme, String label) => Padding(
    padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
    child: Text(
      label,
      style: theme.textTheme.labelSmall?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

String _formatAttributeDisplayName(
  BusinessAttribute attr, {
  required bool showTechnicalDetails,
}) {
  if (!showTechnicalDetails) {
    final title = attr.schemaConstraints.title?.trim() ?? '';
    if (title.isNotEmpty) return title;
  }
  return attr.name;
}

String _formatBusinessAttributeTypeLabel(
  SpecForgeProject project,
  BusinessAttribute attr, {
  List<ResolvedValueObject> availableValueObjects =
      const <ResolvedValueObject>[],
}) {
  if (attr.type == BusinessAttributeType.reference) {
    final targetName =
        project.findBusinessObject(attr.referenceObjectId)?.name ?? 'Objet lié';
    return attr.isArray ? 'Liste → $targetName' : 'Référence → $targetName';
  }
  if (attr.type == BusinessAttributeType.valueObject) {
    final needle = attr.valueObjectId.trim();
    final matched = availableValueObjects
        .where(
          (item) =>
              item.spec.id == needle ||
              item.spec.technicalName.toLowerCase() == needle.toLowerCase(),
        )
        .firstOrNull;
    final voLabel = matched != null && matched.spec.name.trim().isNotEmpty
        ? matched.spec.name.trim()
        : BusinessAttributeType.valueObject.label;
    return attr.isArray ? 'Liste · $voLabel' : voLabel;
  }
  if (attr.type == BusinessAttributeType.object) {
    return attr.isArray ? 'Liste de sous-objets' : 'Sous-objet';
  }
  return attr.isArray ? 'Liste · ${attr.type.label}' : attr.type.label;
}

String _formatExampleValue(Object? value) {
  if (value is String) return value;
  return jsonEncode(value);
}

class _ValueObjectSummaryCard extends StatelessWidget {
  const _ValueObjectSummaryCard({
    required this.valueObjectId,
    required this.availableValueObjects,
    this.showTechnicalDetails = true,
    this.onOpen,
  });

  final String valueObjectId;
  final List<ResolvedValueObject> availableValueObjects;
  final bool showTechnicalDetails;
  final ValueChanged<ResolvedValueObject>? onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final needle = valueObjectId.trim();
    final resolved = availableValueObjects
        .where(
          (item) =>
              item.spec.id == needle ||
              item.spec.technicalName.toLowerCase() == needle.toLowerCase(),
        )
        .firstOrNull;

    if (resolved == null) {
      return Card(
        key: const ValueKey('spec-attr-inspector-vo-missing'),
        elevation: 0,
        color: colors.errorContainer.withValues(alpha: 0.4),
        child: Padding(
          padding: const EdgeInsets.all(10),
          child: Text(
            needle.isEmpty
                ? 'Aucun Value Object associé à cet attribut.'
                : 'Value Object introuvable dans le catalogue : $needle',
            style: theme.textTheme.bodySmall?.copyWith(color: colors.error),
          ),
        ),
      );
    }

    final vo = resolved.spec;
    return Card(
      key: const ValueKey('spec-attr-inspector-vo-card'),
      elevation: 0,
      color: colors.secondaryContainer.withValues(alpha: 0.45),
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
                Icon(Icons.diamond_outlined, size: 16, color: colors.primary),
                Text(
                  showTechnicalDetails
                      ? '${vo.technicalName} — ${vo.name}'
                      : vo.name,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Chip(
                  visualDensity: VisualDensity.compact,
                  label: Text(resolved.scope.label),
                ),
                if (showTechnicalDetails)
                  Chip(
                    visualDensity: VisualDensity.compact,
                    label: Text(vo.kind.label),
                  ),
                if (onOpen case final open?)
                  TextButton.icon(
                    key: const ValueKey('spec-attr-inspector-open-vo-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => open(resolved),
                    icon: const Icon(Icons.open_in_new_rounded, size: 15),
                    label: const Text('Ouvrir'),
                  ),
              ],
            ),
            if (showTechnicalDetails)
              Text(
                vo.formatStructureSummary(),
                style: theme.textTheme.bodySmall?.copyWith(
                  fontFamily: 'monospace',
                ),
              ),
            if (vo.description.isNotEmpty)
              Text(vo.description, style: theme.textTheme.bodySmall),
          ],
        ),
      ),
    );
  }
}

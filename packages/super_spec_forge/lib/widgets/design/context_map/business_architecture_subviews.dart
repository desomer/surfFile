/// Sous-vues d'architecture métier de l'atelier Context Map & Capability Map :
/// - Fonctions métier & Produits ([FunctionsAndProductsSubView])
/// - Chaînes de valeur & Processus métier ([ValueStreamsAndProcessesSubView]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';

import '../../../ai/context_map_ai.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/reverse_spec_moderation.dart';
import '../../../models/spec_forge_page_visibility.dart';
import '../../../models/system_capability.dart';
import '../../reverse_spec_moderation_badge.dart';
import '../../spec_forge_glass.dart';
import '../../spec_forge_prism_scope.dart';
import 'capability_map_tab.dart' show strategicTypeColor;
import 'context_map_filter_bar.dart';
import 'context_map_wizard_stepper.dart' show ContextMapFocusToggleButton;
import 'value_stream_process_visual_editor.dart';

final RegExp _codeRegex = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

String _slugify(String raw) {
  final slug = raw
      .toLowerCase()
      .replaceAll(RegExp(r'[àâä]'), 'a')
      .replaceAll(RegExp(r'[éèêë]'), 'e')
      .replaceAll(RegExp(r'[îï]'), 'i')
      .replaceAll(RegExp(r'[ôö]'), 'o')
      .replaceAll(RegExp(r'[ùûü]'), 'u')
      .replaceAll('ç', 'c')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
      .replaceAll(RegExp(r'^-+|-+$'), '');
  return slug.length >= 2 ? slug : 'item-${shortid.generate().toLowerCase()}';
}

/// Vue CRUD des Fonctions métier ([BusinessFunctionSpec]) et Produits ([ProductSpec]).
class FunctionsAndProductsSubView extends StatelessWidget {
  /// Crée la sous-vue Fonctions & Produits.
  const FunctionsAndProductsSubView({
    required this.catalog,
    required this.onCatalogChanged,
    this.filters,
    this.searchQuery = '',
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de sauvegarde.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Filtres transverses globaux.
  final ContextMapFilterState? filters;

  /// Filtre textuel.
  final String searchQuery;

  /// Clés (`focusKey`) des éléments ciblés dans le focus prioritaire IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

  Future<void> _editFunction(
    BuildContext context, {
    BusinessFunctionSpec? existing,
  }) async {
    final res = await showDialog<BusinessFunctionSpec>(
      context: context,
      builder: (_) => _BusinessFunctionDialog(
        catalog: catalog,
        existing: existing,
      ),
    );
    if (res == null) return;
    final list = List<BusinessFunctionSpec>.from(catalog.businessFunctions);
    final idx = list.indexWhere((f) => f.id == res.id);
    if (idx >= 0) {
      list[idx] = res;
    } else {
      list.add(res);
    }
    await onCatalogChanged(
      catalog.copyWith(
        businessFunctions: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _deleteFunction(BusinessFunctionSpec fn) async {
    await onCatalogChanged(
      catalog.copyWith(
        businessFunctions: catalog.businessFunctions
            .where((f) => f.id != fn.id)
            .toList(),
        products: [
          for (final p in catalog.products)
            p.businessFunctionId == fn.id
                ? p.copyWith(clearBusinessFunctionId: true)
                : p,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editProduct(
    BuildContext context, {
    ProductSpec? existing,
  }) async {
    final res = await showDialog<ProductSpec>(
      context: context,
      builder: (_) => _ProductDialog(catalog: catalog, existing: existing),
    );
    if (res == null) return;
    final list = List<ProductSpec>.from(catalog.products);
    final idx = list.indexWhere((p) => p.id == res.id);
    if (idx >= 0) {
      list[idx] = res;
    } else {
      list.add(res);
    }
    await onCatalogChanged(
      catalog.copyWith(
        products: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _deleteProduct(ProductSpec prod) async {
    await onCatalogChanged(
      catalog.copyWith(
        products: catalog.products.where((p) => p.id != prod.id).toList(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _moderate(
    ReverseSpecArtifactKind kind,
    String artifactId,
    ReverseSpecModerationStatus status, {
    String? reviewerNote,
  }) async {
    final nextReg = catalog.reverseSpecModeration.withStatus(
      kind: kind,
      artifactId: artifactId,
      status: status,
      reviewerNote: reviewerNote,
    );
    if (nextReg == catalog.reverseSpecModeration) return;
    await onCatalogChanged(
      catalog.copyWith(
        reverseSpecModeration: nextReg,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    final f = filters ?? ContextMapFilterState(searchQuery: searchQuery);
    final q = f.searchQuery.trim().toLowerCase();

    final functions = catalog.businessFunctions.where((fn) {
      if (!f.matchesOwnerTeam(fn.ownerTeam)) {
        return false;
      }
      if (f.unlinkedOnly &&
          fn.capabilityId != null &&
          fn.linkedBoundedContextIds.isNotEmpty) {
        return false;
      }
      if (f.domainIds.isNotEmpty) {
        final matchesDomain =
            fn.linkedDomainIds.any(f.domainIds.contains) ||
            fn.linkedBoundedContextIds.any(
              (bcId) => f.domainIds.contains(
                catalog.boundedContextById(bcId)?.domainId,
              ),
            );
        if (!matchesDomain) return false;
      }
      if (f.boundedContextIds.isNotEmpty &&
          !fn.linkedBoundedContextIds.any(f.boundedContextIds.contains)) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.businessFunction,
            fn.id,
          )) {
        return false;
      }
      if (q.isEmpty) return true;
      return fn.name.toLowerCase().contains(q) ||
          fn.code.toLowerCase().contains(q) ||
          fn.ownerTeam.toLowerCase().contains(q);
    }).toList();

    final products = catalog.products.where((p) {
      if (f.strategicTypes.isNotEmpty &&
          !f.strategicTypes.contains(p.strategicType)) {
        return false;
      }
      if (f.maturities.isNotEmpty && !f.maturities.contains(p.maturity)) {
        return false;
      }
      if (f.domainIds.isNotEmpty) {
        final matchesDomain =
            p.linkedBoundedContextIds.any(
              (bcId) => f.domainIds.contains(
                catalog.boundedContextById(bcId)?.domainId,
              ),
            ) ||
            p.linkedSystemIds.any(
              (svcId) =>
                  f.domainIds.contains(catalog.serviceById(svcId)?.domainId),
            );
        if (!matchesDomain) return false;
      }
      if (f.boundedContextIds.isNotEmpty &&
          !p.linkedBoundedContextIds.any(f.boundedContextIds.contains)) {
        return false;
      }
      if (f.unlinkedOnly &&
          (p.linkedBoundedContextIds.isNotEmpty ||
              p.linkedSystemIds.isNotEmpty)) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.product,
            p.id,
          )) {
        return false;
      }
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.code.toLowerCase().contains(q) ||
          p.productOwner.toLowerCase().contains(q);
    }).toList();

    return SingleChildScrollView(
      key: const ValueKey('context-map-functions-products-subview'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          // Section Fonctions métier
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Fonctions métier (${functions.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isLight)
                      Text(
                        'Regroupements organisationnels entre Business Capabilities et Produits.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (canEdit)
                FilledButton.tonalIcon(
                  key: const ValueKey('add-business-function-btn'),
                  onPressed: () => _editFunction(context),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouvelle fonction'),
                ),
            ],
          ),
          if (functions.isEmpty)
            Text(
              'Aucune fonction métier déclarée.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final fn in functions)
                  SizedBox(
                    width: 300,
                    child: PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-fn-${fn.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardCanEdit = cardPrism.canEdit;
                        final showTechCodes =
                            !cardIsLight &&
                            (isLocalExpert ||
                                cardIsExpert ||
                                SpecForgePageVisibilityScope.isNotionVisible(
                                  cardCtx,
                                  descriptor: SpecForgePageVisibilityCatalog
                                      .contextMapWizard,
                                  notionId:
                                      ContextMapWizardNotions.technicalCodesAndIds,
                                ));
                        final metaParts = <String>[
                          if (showTechCodes) fn.code,
                          if (fn.ownerTeam.isNotEmpty) fn.ownerTeam,
                        ];
                        final fnMod = catalog.reverseSpecModeration.entryFor(
                          ReverseSpecArtifactKind.businessFunction,
                          fn.id,
                        );
                        final fnStyle = moderationCardDecoration(fnMod, colors);
                        final fnFocusItem = ContextMapFocusItem(
                          kind: ContextMapFocusKind.businessFunction,
                          id: fn.id,
                          label: fn.name,
                          subtitle: fn.code,
                        );
                        final isFnFocused = focusedKeys.contains(
                          fnFocusItem.focusKey,
                        );
                        return Card(
                          key: ValueKey('business-function-${fn.id}'),
                          elevation: 0,
                          clipBehavior: Clip.antiAlias,
                          margin: EdgeInsets.zero,
                          color: isFnFocused
                              ? colors.primaryContainer.withValues(alpha: 0.22)
                              : fnStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: SpecForgeGlass.borderRadius,
                            side: BorderSide(
                              color: isFnFocused
                                  ? colors.primary
                                  : (fnStyle.cardBorder ??
                                        SpecForgeGlass.border(colors)),
                              width: isFnFocused ? 1.8 : fnStyle.borderWidth,
                            ),
                          ),
                          child: InkWell(
                            onTap: onToggleFocusItem == null
                                ? null
                                : () => onToggleFocusItem!(fnFocusItem),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        fn.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    if (onToggleFocusItem != null)
                                      () {
                                        final item = ContextMapFocusItem(
                                          kind: ContextMapFocusKind
                                              .businessFunction,
                                          id: fn.id,
                                          label: fn.name,
                                          subtitle: fn.code,
                                        );
                                        return ContextMapFocusToggleButton(
                                          item: item,
                                          isFocused: focusedKeys.contains(
                                            item.focusKey,
                                          ),
                                          onToggle: () =>
                                              onToggleFocusItem!(item),
                                        );
                                      }(),
                                    expertToggle,
                                    if (cardCanEdit) ...[
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                        ),
                                        onPressed: () =>
                                            _editFunction(context, existing: fn),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        onPressed: () => _deleteFunction(fn),
                                      ),
                                    ],
                                  ],
                                ),
                                if (fnMod != null)
                                  ReverseSpecModerationBadge(
                                    entry: fnMod,
                                    showQuickApprove: cardCanEdit,
                                    onModerate: cardCanEdit
                                        ? (status, {reviewerNote}) => _moderate(
                                            ReverseSpecArtifactKind
                                                .businessFunction,
                                            fn.id,
                                            status,
                                            reviewerNote: reviewerNote,
                                          )
                                        : null,
                                  ),
                                if (metaParts.isNotEmpty)
                                  Text(
                                    metaParts.join(' · '),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (cardIsExpert)
                                  Text(
                                    'id: ${fn.id} · code: ${fn.code} · ${fn.linkedBoundedContextIds.length} BC',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (fn.description.isNotEmpty)
                                  Text(
                                    fn.description,
                                    maxLines: cardIsExpert ? null : 2,
                                    overflow: cardIsExpert
                                        ? TextOverflow.visible
                                        : TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                              ],
                            ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),

          const Divider(height: 16),

          // Section Produits
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Produits (${products.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isLight)
                      Text(
                        'Produits numériques assemblant Bounded Contexts et applicatifs.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (canEdit)
                FilledButton.icon(
                  key: const ValueKey('add-product-btn'),
                  onPressed: () => _editProduct(context),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouveau produit'),
                ),
            ],
          ),
          if (products.isEmpty)
            Text(
              'Aucun produit déclaré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final prod in products)
                  SizedBox(
                    width: 310,
                    child: PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-prod-${prod.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardCanEdit = cardPrism.canEdit;
                        final prodMod = catalog.reverseSpecModeration.entryFor(
                          ReverseSpecArtifactKind.product,
                          prod.id,
                        );
                        final prodStyle = moderationCardDecoration(
                          prodMod,
                          colors,
                        );
                        final prodFocusItem = ContextMapFocusItem(
                          kind: ContextMapFocusKind.product,
                          id: prod.id,
                          label: prod.name,
                          subtitle: prod.code,
                        );
                        final isProdFocused = focusedKeys.contains(
                          prodFocusItem.focusKey,
                        );
                        return Card(
                          key: ValueKey('enterprise-product-${prod.id}'),
                          elevation: 0,
                          clipBehavior: Clip.antiAlias,
                          margin: EdgeInsets.zero,
                          color: isProdFocused
                              ? colors.primaryContainer.withValues(alpha: 0.22)
                              : prodStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: SpecForgeGlass.borderRadius,
                            side: BorderSide(
                              color: isProdFocused
                                  ? colors.primary
                                  : (prodStyle.cardBorder ??
                                        strategicTypeColor(
                                          prod.strategicType,
                                          colors,
                                        )),
                              width: isProdFocused
                                  ? 1.8
                                  : prodStyle.borderWidth,
                            ),
                          ),
                          child: InkWell(
                            onTap: onToggleFocusItem == null
                                ? null
                                : () => onToggleFocusItem!(prodFocusItem),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        prod.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    if (onToggleFocusItem != null)
                                      () {
                                        final item = ContextMapFocusItem(
                                          kind: ContextMapFocusKind.product,
                                          id: prod.id,
                                          label: prod.name,
                                          subtitle: prod.code,
                                        );
                                        return ContextMapFocusToggleButton(
                                          item: item,
                                          isFocused: focusedKeys.contains(
                                            item.focusKey,
                                          ),
                                          onToggle: () =>
                                              onToggleFocusItem!(item),
                                        );
                                      }(),
                                    expertToggle,
                                    if (cardCanEdit) ...[
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                        ),
                                        onPressed: () => _editProduct(
                                          context,
                                          existing: prod,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        onPressed: () => _deleteProduct(prod),
                                      ),
                                    ],
                                  ],
                                ),
                                if (prodMod != null)
                                  ReverseSpecModerationBadge(
                                    entry: prodMod,
                                    showQuickApprove: cardCanEdit,
                                    onModerate: cardCanEdit
                                        ? (status, {reviewerNote}) => _moderate(
                                            ReverseSpecArtifactKind.product,
                                            prod.id,
                                            status,
                                            reviewerNote: reviewerNote,
                                          )
                                        : null,
                                  ),
                                Text(
                                  '${prod.strategicType.label} · ${prod.maturity.shortLabel}'
                                  '${prod.productOwner.isEmpty ? '' : ' · PO : ${prod.productOwner}'}',
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                                if (cardIsExpert)
                                  Text(
                                    'id: ${prod.id} · code: ${prod.code}',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (prod.description.isNotEmpty)
                                  Text(
                                    prod.description,
                                    maxLines: cardIsExpert ? null : 2,
                                    overflow: cardIsExpert
                                        ? TextOverflow.visible
                                        : TextOverflow.ellipsis,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                if (!cardIsLight)
                                  Text(
                                    '${prod.linkedBoundedContextIds.length} BC · '
                                    '${prod.linkedSystemIds.length} applicatif(s)',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.primary,
                                    ),
                                  ),
                              ],
                            ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

/// Vue CRUD des Value Streams ([ValueStreamSpec]) et Processus métier ([BusinessProcessSpec]).
class ValueStreamsAndProcessesSubView extends StatelessWidget {
  /// Crée la sous-vue Value Streams & Processus.
  const ValueStreamsAndProcessesSubView({
    required this.catalog,
    required this.onCatalogChanged,
    this.filters,
    this.searchQuery = '',
    this.focusedKeys = const <String>{},
    this.onToggleFocusItem,
    super.key,
  });

  /// Catalogue courant.
  final DomainCatalog catalog;

  /// Callback de sauvegarde.
  final Future<void> Function(DomainCatalog next) onCatalogChanged;

  /// Filtres transverses globaux.
  final ContextMapFilterState? filters;

  /// Filtre textuel.
  final String searchQuery;

  /// Clés (`focusKey`) des éléments ciblés dans le focus prioritaire IA.
  final Set<String> focusedKeys;

  /// Callback basculant l'inclusion d'un élément dans le focus prioritaire IA.
  final ValueChanged<ContextMapFocusItem>? onToggleFocusItem;

  Future<void> _saveValueStream(ValueStreamSpec res) async {
    final list = List<ValueStreamSpec>.from(catalog.valueStreams);
    final idx = list.indexWhere((v) => v.id == res.id);
    if (idx >= 0) {
      list[idx] = res;
    } else {
      list.add(res);
    }
    await onCatalogChanged(
      catalog.copyWith(
        valueStreams: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editValueStream(
    BuildContext context, {
    ValueStreamSpec? existing,
  }) async {
    final res = await showDialog<ValueStreamSpec>(
      context: context,
      builder: (_) => _ValueStreamDialog(catalog: catalog, existing: existing),
    );
    if (res == null) return;
    await _saveValueStream(res);
  }

  Future<void> _openVisualValueStream(
    BuildContext context, {
    ValueStreamSpec? existing,
    bool readOnly = false,
  }) async {
    final res = await showValueStreamVisualEditor(
      context,
      catalog: catalog,
      existing: existing,
      readOnly: readOnly,
    );
    if (res == null || readOnly) return;
    await _saveValueStream(res);
  }

  Future<void> _deleteValueStream(ValueStreamSpec vs) async {
    await onCatalogChanged(
      catalog.copyWith(
        valueStreams: catalog.valueStreams.where((v) => v.id != vs.id).toList(),
        businessProcesses: [
          for (final proc in catalog.businessProcesses)
            proc.valueStreamId == vs.id
                ? proc.copyWith(clearValueStreamId: true)
                : proc,
        ],
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _saveProcess(BusinessProcessSpec res) async {
    final list = List<BusinessProcessSpec>.from(catalog.businessProcesses);
    final idx = list.indexWhere((p) => p.id == res.id);
    if (idx >= 0) {
      list[idx] = res;
    } else {
      list.add(res);
    }
    await onCatalogChanged(
      catalog.copyWith(
        businessProcesses: list,
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  Future<void> _editProcess(
    BuildContext context, {
    BusinessProcessSpec? existing,
  }) async {
    final res = await showDialog<BusinessProcessSpec>(
      context: context,
      builder: (_) =>
          _BusinessProcessDialog(catalog: catalog, existing: existing),
    );
    if (res == null) return;
    await _saveProcess(res);
  }

  Future<void> _openVisualProcess(
    BuildContext context, {
    BusinessProcessSpec? existing,
    bool readOnly = false,
  }) async {
    final res = await showBusinessProcessVisualEditor(
      context,
      catalog: catalog,
      existing: existing,
      readOnly: readOnly,
    );
    if (res == null || readOnly) return;
    await _saveProcess(res);
  }

  Future<void> _deleteProcess(BusinessProcessSpec proc) async {
    await onCatalogChanged(
      catalog.copyWith(
        businessProcesses: catalog.businessProcesses
            .where((p) => p.id != proc.id)
            .toList(),
        updatedAt: DateTime.now().toUtc(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    final isLight = prism.infoLevel.isLight;
    final canEdit = prism.canEdit;
    final f = filters ?? ContextMapFilterState(searchQuery: searchQuery);
    final q = f.searchQuery.trim().toLowerCase();

    final streams = catalog.valueStreams.where((v) {
      if (!f.matchesOwnerTeam(v.ownerTeam)) {
        return false;
      }
      if (f.domainIds.isNotEmpty) {
        final matchesDomain = v.linkedBoundedContextIds.any(
          (bcId) => f.domainIds.contains(
            catalog.boundedContextById(bcId)?.domainId,
          ),
        );
        if (!matchesDomain) return false;
      }
      if (f.boundedContextIds.isNotEmpty &&
          !v.linkedBoundedContextIds.any(f.boundedContextIds.contains)) {
        return false;
      }
      if (f.unlinkedOnly &&
          (v.linkedCapabilityIds.isNotEmpty ||
              v.linkedBoundedContextIds.isNotEmpty)) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.valueStream,
            v.id,
          )) {
        return false;
      }
      if (q.isEmpty) return true;
      return v.name.toLowerCase().contains(q) ||
          v.code.toLowerCase().contains(q) ||
          v.customerSegment.toLowerCase().contains(q) ||
          v.ownerTeam.toLowerCase().contains(q);
    }).toList();

    final processes = catalog.businessProcesses.where((p) {
      if (!f.matchesOwnerTeam(p.ownerTeam)) {
        return false;
      }
      if (f.domainIds.isNotEmpty) {
        final matchesDomain = p.linkedBoundedContextIds.any(
          (bcId) => f.domainIds.contains(
            catalog.boundedContextById(bcId)?.domainId,
          ),
        );
        if (!matchesDomain) return false;
      }
      if (f.boundedContextIds.isNotEmpty &&
          !p.linkedBoundedContextIds.any(f.boundedContextIds.contains)) {
        return false;
      }
      if (f.unlinkedOnly && p.linkedBoundedContextIds.isNotEmpty) {
        return false;
      }
      if (f.onlyPendingModeration &&
          !catalog.reverseSpecModeration.hasPendingFor(
            ReverseSpecArtifactKind.businessProcess,
            p.id,
          )) {
        return false;
      }
      if (q.isEmpty) return true;
      return p.name.toLowerCase().contains(q) ||
          p.code.toLowerCase().contains(q) ||
          p.ownerTeam.toLowerCase().contains(q);
    }).toList();

    return SingleChildScrollView(
      key: const ValueKey('context-map-valuestreams-processes-subview'),
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 20,
        children: [
          // Section Value Streams
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Value Streams (${streams.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isLight)
                      Text(
                        'Chaînes de valeur transverses activables comme calques dans le Plan.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (canEdit)
                FilledButton.tonalIcon(
                  key: const ValueKey('add-value-stream-btn'),
                  onPressed: () => _editValueStream(context),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouveau Value Stream'),
                ),
            ],
          ),
          if (streams.isEmpty)
            Text(
              'Aucun Value Stream déclaré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final vs in streams)
                  SizedBox(
                    width: 320,
                    child: PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-vs-${vs.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardCanEdit = cardPrism.canEdit;
                        final showTechCodes =
                            !cardIsLight &&
                            (isLocalExpert ||
                                cardIsExpert ||
                                SpecForgePageVisibilityScope.isNotionVisible(
                                  cardCtx,
                                  descriptor: SpecForgePageVisibilityCatalog
                                      .contextMapWizard,
                                  notionId:
                                      ContextMapWizardNotions.technicalCodesAndIds,
                                ));
                        final metaParts = <String>[
                          if (showTechCodes) vs.code,
                          if (vs.customerSegment.isNotEmpty) vs.customerSegment,
                        ];
                        final vsMod = catalog.reverseSpecModeration.entryFor(
                          ReverseSpecArtifactKind.valueStream,
                          vs.id,
                        );
                        final vsStyle = moderationCardDecoration(vsMod, colors);
                        final vsFocusItem = ContextMapFocusItem(
                          kind: ContextMapFocusKind.valueStream,
                          id: vs.id,
                          label: vs.name,
                          subtitle: vs.code,
                        );
                        final isVsFocused = focusedKeys.contains(
                          vsFocusItem.focusKey,
                        );
                        return Card(
                          key: ValueKey('value-stream-${vs.id}'),
                          elevation: 0,
                          clipBehavior: Clip.antiAlias,
                          margin: EdgeInsets.zero,
                          color: isVsFocused
                              ? colors.primaryContainer.withValues(alpha: 0.22)
                              : vsStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: SpecForgeGlass.borderRadius,
                            side: BorderSide(
                              color: isVsFocused
                                  ? colors.primary
                                  : (vsStyle.cardBorder ??
                                        SpecForgeGlass.border(colors)),
                              width: isVsFocused ? 1.8 : vsStyle.borderWidth,
                            ),
                          ),
                          child: InkWell(
                            onTap: onToggleFocusItem == null
                                ? null
                                : () => onToggleFocusItem!(vsFocusItem),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        vs.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    if (onToggleFocusItem != null)
                                      () {
                                        final item = ContextMapFocusItem(
                                          kind: ContextMapFocusKind.valueStream,
                                          id: vs.id,
                                          label: vs.name,
                                          subtitle: vs.code,
                                        );
                                        return ContextMapFocusToggleButton(
                                          item: item,
                                          isFocused: focusedKeys.contains(
                                            item.focusKey,
                                          ),
                                          onToggle: () =>
                                              onToggleFocusItem!(item),
                                        );
                                      }(),
                                    expertToggle,
                                    if (cardCanEdit) ...[
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                        ),
                                        onPressed: () => _editValueStream(
                                          context,
                                          existing: vs,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        onPressed: () =>
                                            _deleteValueStream(vs),
                                      ),
                                    ],
                                  ],
                                ),
                                if (vsMod != null)
                                  ReverseSpecModerationBadge(
                                    entry: vsMod,
                                    showQuickApprove: cardCanEdit,
                                    onModerate: cardCanEdit
                                        ? (status, {reviewerNote}) async {
                                            final nextReg = catalog
                                                .reverseSpecModeration
                                                .withStatus(
                                                  kind: ReverseSpecArtifactKind
                                                      .valueStream,
                                                  artifactId: vs.id,
                                                  status: status,
                                                  reviewerNote: reviewerNote,
                                                );
                                            if (nextReg ==
                                                catalog.reverseSpecModeration) {
                                              return;
                                            }
                                            await onCatalogChanged(
                                              catalog.copyWith(
                                                reverseSpecModeration: nextReg,
                                                updatedAt:
                                                    DateTime.now().toUtc(),
                                              ),
                                            );
                                          }
                                        : null,
                                  ),
                                if (metaParts.isNotEmpty)
                                  Text(
                                    metaParts.join(' · '),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (cardIsExpert)
                                  Text(
                                    'id: ${vs.id} · code: ${vs.code} · ${vs.linkedCapabilityIds.length} cap. · ${vs.linkedBoundedContextIds.length} BC',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (vs.steps.isNotEmpty)
                                  InkWell(
                                    onTap: () => _openVisualValueStream(
                                      cardCtx,
                                      existing: vs,
                                      readOnly: !cardCanEdit,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.primary.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: colors.primary.withValues(
                                            alpha: 0.18,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        vs.steps.map((s) => s.name).join(' → '),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.primary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 2),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    key: ValueKey(
                                      'vs-visual-editor-btn-${vs.id}',
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      textStyle: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    onPressed: () => _openVisualValueStream(
                                      cardCtx,
                                      existing: vs,
                                      readOnly: !cardCanEdit,
                                    ),
                                    icon: const Icon(
                                      Icons.view_timeline_outlined,
                                      size: 15,
                                    ),
                                    label: Text(
                                      cardCanEdit
                                          ? 'Éditeur visuel (${vs.steps.length})'
                                          : 'Aperçu visuel (${vs.steps.length})',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),

          const Divider(height: 16),

          // Section Processus métier
          Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Processus métier (${processes.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (!isLight)
                      Text(
                        'Processus de bout en bout traversant Bounded Contexts et applicatifs.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
              ),
              if (canEdit)
                FilledButton.icon(
                  key: const ValueKey('add-business-process-btn'),
                  onPressed: () => _editProcess(context),
                  icon: const Icon(Icons.add_rounded, size: 17),
                  label: const Text('Nouveau processus'),
                ),
            ],
          ),
          if (processes.isEmpty)
            Text(
              'Aucun processus métier déclaré.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            )
          else
            Wrap(
              spacing: 12,
              runSpacing: 12,
              children: [
                for (final proc in processes)
                  SizedBox(
                    width: 320,
                    child: PrismCardExpertScope(
                      toggleKey: ValueKey('prism-card-expert-proc-${proc.id}'),
                      builder: (cardCtx, expertToggle, isLocalExpert) {
                        final cardPrism = SpecForgePrismScope.of(cardCtx);
                        final cardIsLight = cardPrism.infoLevel.isLight;
                        final cardIsExpert = cardPrism.infoLevel.isExpert;
                        final cardCanEdit = cardPrism.canEdit;
                        final showTechCodes =
                            !cardIsLight &&
                            (isLocalExpert ||
                                cardIsExpert ||
                                SpecForgePageVisibilityScope.isNotionVisible(
                                  cardCtx,
                                  descriptor: SpecForgePageVisibilityCatalog
                                      .contextMapWizard,
                                  notionId:
                                      ContextMapWizardNotions.technicalCodesAndIds,
                                ));
                        final metaParts = <String>[
                          if (showTechCodes) proc.code,
                          if (proc.trigger.isNotEmpty) proc.trigger,
                        ];
                        final procMod = catalog.reverseSpecModeration.entryFor(
                          ReverseSpecArtifactKind.businessProcess,
                          proc.id,
                        );
                        final procStyle = moderationCardDecoration(
                          procMod,
                          colors,
                        );
                        final procFocusItem = ContextMapFocusItem(
                          kind: ContextMapFocusKind.businessProcess,
                          id: proc.id,
                          label: proc.name,
                          subtitle: proc.code,
                        );
                        final isProcFocused = focusedKeys.contains(
                          procFocusItem.focusKey,
                        );
                        return Card(
                          key: ValueKey('business-process-${proc.id}'),
                          elevation: 0,
                          clipBehavior: Clip.antiAlias,
                          margin: EdgeInsets.zero,
                          color: isProcFocused
                              ? colors.primaryContainer.withValues(alpha: 0.22)
                              : procStyle.cardBg,
                          shape: RoundedRectangleBorder(
                            borderRadius: SpecForgeGlass.borderRadius,
                            side: BorderSide(
                              color: isProcFocused
                                  ? colors.primary
                                  : (procStyle.cardBorder ??
                                        SpecForgeGlass.border(colors)),
                              width: isProcFocused
                                  ? 1.8
                                  : procStyle.borderWidth,
                            ),
                          ),
                          child: InkWell(
                            onTap: onToggleFocusItem == null
                                ? null
                                : () => onToggleFocusItem!(procFocusItem),
                            child: Padding(
                              padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        proc.name,
                                        style: theme.textTheme.titleSmall
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                    if (onToggleFocusItem != null)
                                      () {
                                        final item = ContextMapFocusItem(
                                          kind: ContextMapFocusKind
                                              .businessProcess,
                                          id: proc.id,
                                          label: proc.name,
                                          subtitle: proc.code,
                                        );
                                        return ContextMapFocusToggleButton(
                                          item: item,
                                          isFocused: focusedKeys.contains(
                                            item.focusKey,
                                          ),
                                          onToggle: () =>
                                              onToggleFocusItem!(item),
                                        );
                                      }(),
                                    expertToggle,
                                    if (cardCanEdit) ...[
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 16,
                                        ),
                                        onPressed: () => _editProcess(
                                          context,
                                          existing: proc,
                                        ),
                                      ),
                                      IconButton(
                                        visualDensity: VisualDensity.compact,
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 16,
                                        ),
                                        onPressed: () => _deleteProcess(proc),
                                      ),
                                    ],
                                  ],
                                ),
                                if (procMod != null)
                                  ReverseSpecModerationBadge(
                                    entry: procMod,
                                    showQuickApprove: cardCanEdit,
                                    onModerate: cardCanEdit
                                        ? (status, {reviewerNote}) async {
                                            final nextReg = catalog
                                                .reverseSpecModeration
                                                .withStatus(
                                                  kind: ReverseSpecArtifactKind
                                                      .businessProcess,
                                                  artifactId: proc.id,
                                                  status: status,
                                                  reviewerNote: reviewerNote,
                                                );
                                            if (nextReg ==
                                                catalog.reverseSpecModeration) {
                                              return;
                                            }
                                            await onCatalogChanged(
                                              catalog.copyWith(
                                                reverseSpecModeration: nextReg,
                                                updatedAt:
                                                    DateTime.now().toUtc(),
                                              ),
                                            );
                                          }
                                        : null,
                                  ),
                                if (metaParts.isNotEmpty)
                                  Text(
                                    metaParts.join(' · '),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (cardIsExpert)
                                  Text(
                                    'id: ${proc.id} · code: ${proc.code} · ${proc.linkedBoundedContextIds.length} BC',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontFamily: 'monospace',
                                      fontSize: 10,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                if (proc.steps.isNotEmpty)
                                  InkWell(
                                    onTap: () => _openVisualProcess(
                                      cardCtx,
                                      existing: proc,
                                      readOnly: !cardCanEdit,
                                    ),
                                    borderRadius: BorderRadius.circular(8),
                                    child: Container(
                                      width: double.infinity,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 6,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.tertiary.withValues(
                                          alpha: 0.06,
                                        ),
                                        borderRadius: BorderRadius.circular(8),
                                        border: Border.all(
                                          color: colors.tertiary.withValues(
                                            alpha: 0.18,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        proc.steps
                                            .map((s) => s.name)
                                            .join(' → '),
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color: colors.tertiary,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                  ),
                                const SizedBox(height: 2),
                                Align(
                                  alignment: Alignment.centerLeft,
                                  child: OutlinedButton.icon(
                                    key: ValueKey(
                                      'proc-visual-editor-btn-${proc.id}',
                                    ),
                                    style: OutlinedButton.styleFrom(
                                      visualDensity: VisualDensity.compact,
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 6,
                                      ),
                                      textStyle: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                    onPressed: () => _openVisualProcess(
                                      cardCtx,
                                      existing: proc,
                                      readOnly: !cardCanEdit,
                                    ),
                                    icon: const Icon(
                                      Icons.schema_outlined,
                                      size: 15,
                                    ),
                                    label: Text(
                                      cardCanEdit
                                          ? 'Éditeur visuel (${proc.steps.length})'
                                          : 'Aperçu visuel (${proc.steps.length})',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            ),
                          ),
                        );
                      },
                    ),
                  ),
              ],
            ),
        ],
      ),
    );
  }
}

class _BusinessFunctionDialog extends StatefulWidget {
  const _BusinessFunctionDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final BusinessFunctionSpec? existing;

  @override
  State<_BusinessFunctionDialog> createState() =>
      _BusinessFunctionDialogState();
}

class _BusinessFunctionDialogState extends State<_BusinessFunctionDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _ownerCtrl;
  late final TextEditingController _descCtrl;
  String? _capId;
  late Set<String> _bcIds;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _ownerCtrl = TextEditingController(text: ex?.ownerTeam ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _capId = ex?.capabilityId;
    _bcIds = <String>{...?ex?.linkedBoundedContextIds};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _ownerCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null
          ? 'Nouvelle fonction métier'
          : 'Modifier la fonction métier',
    ),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('bfn-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom *'),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères.'
                    : null,
              ),
              TextFormField(
                key: const ValueKey('bfn-code-field'),
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code kebab-case (auto si vide)',
                ),
                validator: (v) {
                  final s = v?.trim() ?? '';
                  if (s.isNotEmpty && !_codeRegex.hasMatch(s)) {
                    return 'Format kebab-case requis.';
                  }
                  return null;
                },
              ),
              if (widget.catalog.enterpriseCapabilities.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: widget.catalog.enterpriseCapabilities.any(
                    (c) => c.id == _capId,
                  )
                      ? _capId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Capability parente (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucune'),
                    ),
                    for (final c in widget.catalog.enterpriseCapabilities)
                      DropdownMenuItem<String?>(
                        value: c.id,
                        child: Text(c.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _capId = v),
                ),
              TextFormField(
                controller: _ownerCtrl,
                decoration: const InputDecoration(labelText: 'Équipe owner'),
              ),
              TextFormField(
                controller: _descCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              if (widget.catalog.boundedContexts.isNotEmpty) ...[
                const Text('Bounded Contexts rattachés :'),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final bc in widget.catalog.boundedContexts)
                      FilterChip(
                        label: Text(bc.name),
                        selected: _bcIds.contains(bc.id),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _bcIds.add(bc.id);
                          } else {
                            _bcIds.remove(bc.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        key: const ValueKey('bfn-save-btn'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          final name = _nameCtrl.text.trim();
          final code = _codeCtrl.text.trim().isNotEmpty
              ? _codeCtrl.text.trim()
              : _slugify(name);
          final domainIds = <String>{
            for (final id in _bcIds)
              if (widget.catalog.boundedContextById(id) != null)
                widget.catalog.boundedContextById(id)!.domainId,
          };
          Navigator.of(context).pop(
            BusinessFunctionSpec(
              id: widget.existing?.id ?? 'bfn_${shortid.generate()}',
              code: code,
              name: name,
              description: _descCtrl.text.trim(),
              ownerTeam: _ownerCtrl.text.trim(),
              capabilityId: _capId,
              linkedDomainIds: domainIds.toList(),
              linkedBoundedContextIds: _bcIds.toList(),
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class _ProductDialog extends StatefulWidget {
  const _ProductDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final ProductSpec? existing;

  @override
  State<_ProductDialog> createState() => _ProductDialogState();
}

class _ProductDialogState extends State<_ProductDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _poCtrl;
  late final TextEditingController _descCtrl;
  late CapabilityStrategicType _strategic;
  late CapabilityMaturity _maturity;
  String? _fnId;
  late Set<String> _bcIds;
  late Set<String> _sysIds;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _poCtrl = TextEditingController(text: ex?.productOwner ?? '');
    _descCtrl = TextEditingController(text: ex?.description ?? '');
    _strategic = ex?.strategicType ?? CapabilityStrategicType.core;
    _maturity = ex?.maturity ?? CapabilityMaturity.existing;
    _fnId = ex?.businessFunctionId;
    _bcIds = <String>{...?ex?.linkedBoundedContextIds};
    _sysIds = <String>{...?ex?.linkedSystemIds};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _poCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null ? 'Nouveau produit' : 'Modifier le produit',
    ),
    content: SizedBox(
      width: 500,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('prod-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom du produit *'),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères.'
                    : null,
              ),
              TextFormField(
                key: const ValueKey('prod-code-field'),
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code kebab-case (auto si vide)',
                ),
              ),
              Row(
                spacing: 10,
                children: [
                  Expanded(
                    child: DropdownButtonFormField<CapabilityStrategicType>(
                      isExpanded: true,
                      initialValue: _strategic,
                      decoration: const InputDecoration(
                        labelText: 'Stratégie',
                      ),
                      items: [
                        for (final t in CapabilityStrategicType.values)
                          DropdownMenuItem(value: t, child: Text(t.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _strategic = v);
                      },
                    ),
                  ),
                  Expanded(
                    child: DropdownButtonFormField<CapabilityMaturity>(
                      isExpanded: true,
                      initialValue: _maturity,
                      decoration: const InputDecoration(labelText: 'Maturité'),
                      items: [
                        for (final m in CapabilityMaturity.values)
                          DropdownMenuItem(value: m, child: Text(m.label)),
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => _maturity = v);
                      },
                    ),
                  ),
                ],
              ),
              if (widget.catalog.businessFunctions.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: widget.catalog.businessFunctions.any(
                    (f) => f.id == _fnId,
                  )
                      ? _fnId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Fonction métier parente (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucune'),
                    ),
                    for (final fn in widget.catalog.businessFunctions)
                      DropdownMenuItem<String?>(
                        value: fn.id,
                        child: Text(fn.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _fnId = v),
                ),
              TextFormField(
                controller: _poCtrl,
                decoration: const InputDecoration(labelText: 'Product Owner'),
              ),
              TextFormField(
                controller: _descCtrl,
                minLines: 2,
                maxLines: 3,
                decoration: const InputDecoration(labelText: 'Description'),
              ),
              if (widget.catalog.boundedContexts.isNotEmpty) ...[
                const Text('Bounded Contexts :'),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final bc in widget.catalog.boundedContexts)
                      FilterChip(
                        label: Text(bc.name),
                        selected: _bcIds.contains(bc.id),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _bcIds.add(bc.id);
                          } else {
                            _bcIds.remove(bc.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
              if (widget.catalog.microservices.isNotEmpty) ...[
                const Text('Applicatifs :'),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final svc in widget.catalog.microservices)
                      FilterChip(
                        label: Text(svc.name),
                        selected: _sysIds.contains(svc.id),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _sysIds.add(svc.id);
                          } else {
                            _sysIds.remove(svc.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        key: const ValueKey('prod-save-btn'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          final name = _nameCtrl.text.trim();
          final code = _codeCtrl.text.trim().isNotEmpty
              ? _codeCtrl.text.trim()
              : _slugify(name);
          final domainIds = <String>{
            for (final id in _bcIds)
              if (widget.catalog.boundedContextById(id) != null)
                widget.catalog.boundedContextById(id)!.domainId,
            for (final sId in _sysIds)
              if (widget.catalog.serviceById(sId) != null)
                widget.catalog.serviceById(sId)!.domainId,
          };
          Navigator.of(context).pop(
            ProductSpec(
              id: widget.existing?.id ?? 'prod_${shortid.generate()}',
              code: code,
              name: name,
              description: _descCtrl.text.trim(),
              productOwner: _poCtrl.text.trim(),
              strategicType: _strategic,
              maturity: _maturity,
              businessFunctionId: _fnId,
              linkedCapabilityIds:
                  widget.existing?.linkedCapabilityIds ?? const <String>[],
              linkedDomainIds: domainIds.toList(),
              linkedBoundedContextIds: _bcIds.toList(),
              linkedSystemIds: _sysIds.toList(),
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class _ValueStreamDialog extends StatefulWidget {
  const _ValueStreamDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final ValueStreamSpec? existing;

  @override
  State<_ValueStreamDialog> createState() => _ValueStreamDialogState();
}

class _ValueStreamDialogState extends State<_ValueStreamDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _segmentCtrl;
  late final TextEditingController _stepsCtrl;
  late Set<String> _bcIds;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _segmentCtrl = TextEditingController(text: ex?.customerSegment ?? '');
    _stepsCtrl = TextEditingController(
      text: ex?.steps.map((s) => s.name).join(', ') ?? '',
    );
    _bcIds = <String>{...?ex?.linkedBoundedContextIds};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _segmentCtrl.dispose();
    _stepsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null
          ? 'Nouveau Value Stream'
          : 'Modifier le Value Stream',
    ),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('vs-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(
                  labelText: 'Nom *',
                  hintText: 'Ex. Order-to-Cash',
                ),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères.'
                    : null,
              ),
              TextFormField(
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code kebab-case (auto si vide)',
                ),
              ),
              TextFormField(
                controller: _segmentCtrl,
                decoration: const InputDecoration(
                  labelText: 'Segment client / Bénéficiaire',
                ),
              ),
              TextFormField(
                controller: _stepsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Étapes (séparées par des virgules)',
                  hintText: 'Ex. Acquisition, Commande, Facturation, Livraison',
                ),
              ),
              if (widget.catalog.boundedContexts.isNotEmpty) ...[
                const Text('Bounded Contexts traversés :'),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final bc in widget.catalog.boundedContexts)
                      FilterChip(
                        label: Text(bc.name),
                        selected: _bcIds.contains(bc.id),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _bcIds.add(bc.id);
                          } else {
                            _bcIds.remove(bc.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        key: const ValueKey('vs-save-btn'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          final name = _nameCtrl.text.trim();
          final code = _codeCtrl.text.trim().isNotEmpty
              ? _codeCtrl.text.trim()
              : _slugify(name);
          final bcList = _bcIds.toList();
          final stepNames = _stepsCtrl.text
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.length >= 2)
              .toList();
          final steps = <ValueStreamStepSpec>[
            for (var i = 0; i < stepNames.length; i++)
              ValueStreamStepSpec(
                id: 'vstep_${i + 1}_${shortid.generate()}',
                name: stepNames[i],
                boundedContextId: i < bcList.length ? bcList[i] : null,
              ),
          ];
          Navigator.of(context).pop(
            ValueStreamSpec(
              id: widget.existing?.id ?? 'vs_${shortid.generate()}',
              code: code,
              name: name,
              customerSegment: _segmentCtrl.text.trim(),
              steps: steps,
              linkedBoundedContextIds: bcList,
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

class _BusinessProcessDialog extends StatefulWidget {
  const _BusinessProcessDialog({required this.catalog, this.existing});

  final DomainCatalog catalog;
  final BusinessProcessSpec? existing;

  @override
  State<_BusinessProcessDialog> createState() => _BusinessProcessDialogState();
}

class _BusinessProcessDialogState extends State<_BusinessProcessDialog> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameCtrl;
  late final TextEditingController _codeCtrl;
  late final TextEditingController _triggerCtrl;
  late final TextEditingController _stepsCtrl;
  String? _vsId;
  late Set<String> _bcIds;

  @override
  void initState() {
    super.initState();
    final ex = widget.existing;
    _nameCtrl = TextEditingController(text: ex?.name ?? '');
    _codeCtrl = TextEditingController(text: ex?.code ?? '');
    _triggerCtrl = TextEditingController(text: ex?.trigger ?? '');
    _stepsCtrl = TextEditingController(
      text: ex?.steps.map((s) => s.name).join(', ') ?? '',
    );
    _vsId = ex?.valueStreamId;
    _bcIds = <String>{...?ex?.linkedBoundedContextIds};
  }

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _triggerCtrl.dispose();
    _stepsCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(
      widget.existing == null
          ? 'Nouveau processus métier'
          : 'Modifier le processus métier',
    ),
    content: SizedBox(
      width: 480,
      child: SingleChildScrollView(
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              TextFormField(
                key: const ValueKey('proc-name-field'),
                controller: _nameCtrl,
                decoration: const InputDecoration(labelText: 'Nom *'),
                validator: (v) => (v == null || v.trim().length < 2)
                    ? 'Au moins 2 caractères.'
                    : null,
              ),
              TextFormField(
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code kebab-case (auto si vide)',
                ),
              ),
              if (widget.catalog.valueStreams.isNotEmpty)
                DropdownButtonFormField<String?>(
                  initialValue: widget.catalog.valueStreams.any(
                    (v) => v.id == _vsId,
                  )
                      ? _vsId
                      : null,
                  decoration: const InputDecoration(
                    labelText: 'Value Stream associé (optionnel)',
                  ),
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text('Aucun'),
                    ),
                    for (final vs in widget.catalog.valueStreams)
                      DropdownMenuItem<String?>(
                        value: vs.id,
                        child: Text(vs.name),
                      ),
                  ],
                  onChanged: (v) => setState(() => _vsId = v),
                ),
              TextFormField(
                controller: _triggerCtrl,
                decoration: const InputDecoration(
                  labelText: 'Déclencheur',
                  hintText: 'Ex. Commande validée par le client',
                ),
              ),
              TextFormField(
                controller: _stepsCtrl,
                decoration: const InputDecoration(
                  labelText: 'Étapes (séparées par des virgules)',
                ),
              ),
              if (widget.catalog.boundedContexts.isNotEmpty) ...[
                const Text('Bounded Contexts impliqués :'),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    for (final bc in widget.catalog.boundedContexts)
                      FilterChip(
                        label: Text(bc.name),
                        selected: _bcIds.contains(bc.id),
                        onSelected: (sel) => setState(() {
                          if (sel) {
                            _bcIds.add(bc.id);
                          } else {
                            _bcIds.remove(bc.id);
                          }
                        }),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.of(context).pop(),
        child: const Text('Annuler'),
      ),
      FilledButton(
        key: const ValueKey('proc-save-btn'),
        onPressed: () {
          if (!_formKey.currentState!.validate()) return;
          final name = _nameCtrl.text.trim();
          final code = _codeCtrl.text.trim().isNotEmpty
              ? _codeCtrl.text.trim()
              : _slugify(name);
          final bcList = _bcIds.toList();
          final stepNames = _stepsCtrl.text
              .split(',')
              .map((s) => s.trim())
              .where((s) => s.length >= 2)
              .toList();
          final steps = <BusinessProcessStepSpec>[
            for (var i = 0; i < stepNames.length; i++)
              BusinessProcessStepSpec(
                id: 'pstep_${i + 1}_${shortid.generate()}',
                name: stepNames[i],
                boundedContextId: i < bcList.length ? bcList[i] : null,
              ),
          ];
          Navigator.of(context).pop(
            BusinessProcessSpec(
              id: widget.existing?.id ?? 'proc_${shortid.generate()}',
              code: code,
              name: name,
              valueStreamId: _vsId,
              trigger: _triggerCtrl.text.trim(),
              steps: steps,
              linkedBoundedContextIds: bcList,
            ),
          );
        },
        child: const Text('Enregistrer'),
      ),
    ],
  );
}

/// Service de promotion non destructive des livrables Spec UX ([UxForgeSpec])
/// vers la spécification de conception Frontend d'un domaine ([FrontendDesignSpec]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show EditorPageType;

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/contract_stage.dart';
import '../models/frontend_design_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import 'spec_storage_slug.dart';

/// Résultat immuable d'une promotion Spec UX vers [FrontendDesignSpec].
@immutable
class FrontendPromotionResult {
  /// Construit un résultat immuable de promotion Frontend.
  const FrontendPromotionResult({
    required this.updatedSpec,
    required this.tokensUpdated,
    required this.addedScreensCount,
    required this.mergedScreensCount,
    this.addedShellsCount = 0,
    this.addedRoutesCount = 0,
    this.mergedRoutesCount = 0,
    this.addedGuardsCount = 0,
    required this.summary,
  });

  /// Spécification Frontend résultante validée après promotion et fusion 3-voies.
  final FrontendDesignSpec updatedSpec;

  /// Indique si les tokens du Design System ont été mis à jour depuis le thème UX.
  final bool tokensUpdated;

  /// Nombre de nouveaux écrans Frontend importés depuis Spec UX.
  final int addedScreensCount;

  /// Nombre d'écrans Frontend existants fusionnés de façon non destructive.
  final int mergedScreensCount;

  /// Nombre de nouveaux shells applicatifs créés depuis Spec UX.
  final int addedShellsCount;

  /// Nombre de nouvelles routes Frontend importées depuis Spec UX.
  final int addedRoutesCount;

  /// Nombre de routes Frontend existantes fusionnées de façon non destructive.
  final int mergedRoutesCount;

  /// Nombre de nouveaux guards pré-générés depuis les personas et règles UX.
  final int addedGuardsCount;

  /// Synthèse concise en français des opérations effectuées.
  final String summary;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendPromotionResult &&
          other.updatedSpec == updatedSpec &&
          other.tokensUpdated == tokensUpdated &&
          other.addedScreensCount == addedScreensCount &&
          other.mergedScreensCount == mergedScreensCount &&
          other.addedShellsCount == addedShellsCount &&
          other.addedRoutesCount == addedRoutesCount &&
          other.mergedRoutesCount == mergedRoutesCount &&
          other.addedGuardsCount == addedGuardsCount &&
          other.summary == summary;

  @override
  int get hashCode => Object.hash(
    updatedSpec,
    tokensUpdated,
    addedScreensCount,
    mergedScreensCount,
    addedShellsCount,
    addedRoutesCount,
    mergedRoutesCount,
    addedGuardsCount,
    summary,
  );
}

/// Moteur pur de promotion des tokens visuels et schémas directeurs d'écrans UX
/// d'un [SpecForgeProject] vers un [FrontendDesignSpec] de domaine.
abstract final class FrontendDesignPromoter {
  /// Promeut le thème visuel et les écrans de `project.uxSpec` dans [current]
  /// (ciblé optionnellement sur l'applicatif Front [targetApplicationId]) en
  /// préservant tous les enrichissements Design existants.
  static FrontendPromotionResult promoteFromProject({
    required SpecForgeProject project,
    FrontendDesignSpec? current,
    String? targetApplicationId,
  }) {
    final baseSpec = current ?? FrontendDesignSpec.empty;
    final trimmedAppId = targetApplicationId?.trim();
    final effectiveAppId = (trimmedAppId == null || trimmedAppId.isEmpty)
        ? null
        : trimmedAppId;
    final uxSpec = project.uxSpec;

    // 1. Promotion non destructive des tokens du Design System.
    final baseTokens = baseSpec.tokens;
    final FrontendDesignTokensSpec nextTokens;
    if (uxSpec.navigation.hasContent) {
      final seed = uxSpec.navigation.visualTheme;
      final mergedConventions = <String>[...baseTokens.conventions];
      final voiceGuidelines = seed.uxVoiceGuidelines.trim();
      if (voiceGuidelines.isNotEmpty &&
          !mergedConventions.any(
            (c) => c.trim().toLowerCase() == voiceGuidelines.toLowerCase(),
          )) {
        mergedConventions.add(voiceGuidelines);
      }
      final rawFont = seed.fontFamily.trim();
      final nextRadius = seed.cardRadius.isFinite
          ? seed.cardRadius.clamp(0.0, 32.0)
          : baseTokens.borderRadiusPx;
      nextTokens = baseTokens.copyWith(
        primaryHex: FrontendDesignTokensSpec.normalizeHexColor(
          seed.accentHex,
          fallback: baseTokens.primaryHex,
        ),
        themeMode: UxVisualThemeSeed.normalizeThemeMode(seed.themeMode),
        surfaceStyle: UxVisualThemeSeed.normalizeSurfaceSystem(
          seed.surfaceSystem,
        ),
        fontFamily: rawFont.isEmpty ? baseTokens.fontFamily : rawFont,
        density: seed.density,
        borderRadiusPx: nextRadius,
        conventions: mergedConventions,
        uxRules: baseTokens.uxRules.trim().isEmpty && voiceGuidelines.isNotEmpty
            ? voiceGuidelines
            : baseTokens.uxRules,
        voiceAndMicrocopy:
            baseTokens.voiceAndMicrocopy.trim().isEmpty &&
                voiceGuidelines.isNotEmpty
            ? voiceGuidelines
            : baseTokens.voiceAndMicrocopy,
      );
    } else {
      nextTokens = baseTokens;
    }
    final tokensUpdated = nextTokens != baseTokens;

    // 2. Promotion et fusion 3-voies des écrans UX.
    final usedScreenIds = <String>{
      for (final screen in baseSpec.screens) screen.id,
    };
    final usedTechNamesInScope = <String>{
      for (final screen in baseSpec.screens)
        if (screen.applicationId == effectiveAppId)
          screen.technicalName.toLowerCase(),
    };

    final matchedExistingIds = <String>{};
    final mergedByExistingId = <String, FrontendScreenDesignSpec>{};
    final addedScreens = <FrontendScreenDesignSpec>[];
    var addedScreensCount = 0;
    var mergedScreensCount = 0;

    for (final uxScreen in uxSpec.screens) {
      final routePath = _resolveRoutePath(uxSpec.navigation, uxScreen);
      final promotedSlots = _extractScreenSlots(project, uxScreen);
      final promotedFields = _extractFormFields(project, uxScreen);
      final (:loadingState, :emptyState, :errorState) = _mapUxStates(
        uxScreen.states,
      );

      final existing = _findMatchingExistingScreen(
        existingScreens: baseSpec.screens,
        matchedExistingIds: matchedExistingIds,
        uxScreen: uxScreen,
        totalUxScreensCount: uxSpec.screens.length,
        targetApplicationId: effectiveAppId,
      );

      if (existing != null) {
        matchedExistingIds.add(existing.id);
        mergedScreensCount++;

        final mergedSlots = _mergeSlots(existing.slots, promotedSlots);
        final mergedFields = _mergeFormFields(
          existing.formFields,
          promotedFields,
        );
        final nextCode = _resolveMergedCode(existing.code, uxScreen.code);
        final hasSpecificUxLoading =
            uxScreen.states.hasContent || existing.loadingState.trim().isEmpty;

        mergedByExistingId[existing.id] = existing.copyWith(
          name: uxScreen.name.trim(),
          code: nextCode,
          routePath: routePath,
          sourceUxScreenId: uxScreen.id,
          pattern: uxScreen.pattern,
          slots: mergedSlots,
          formFields: mergedFields,
          loadingState: hasSpecificUxLoading && loadingState.isNotEmpty
              ? loadingState
              : existing.loadingState,
          emptyState: emptyState.isNotEmpty ? emptyState : existing.emptyState,
          errorState: errorState.isNotEmpty ? errorState : existing.errorState,
        );
      } else {
        addedScreensCount++;
        final newId = _allocateUniqueScreenId(
          uxScreen: uxScreen,
          targetApplicationId: effectiveAppId,
          usedScreenIds: usedScreenIds,
        );
        final newTechName = _allocateUniqueTechnicalName(
          screenName: uxScreen.name,
          usedTechNamesLower: usedTechNamesInScope,
        );
        final rawCode = uxScreen.code.trim();
        final newScreen = FrontendScreenDesignSpec(
          id: newId,
          code: rawCode == 'SCR' ? '' : rawCode,
          technicalName: newTechName,
          name: uxScreen.name.trim(),
          routePath: routePath,
          applicationId: effectiveAppId,
          sourceUxScreenId: uxScreen.id,
          pattern: uxScreen.pattern,
          states: const <ContractStage, ContractStatus>{
            ContractStage.design: ContractStatus.inProgress,
          },
          slots: promotedSlots,
          formFields: <FrontendFormFieldSpec>[
            for (final candidate in promotedFields) candidate.spec,
          ],
          loadingState: loadingState,
          emptyState: emptyState,
          errorState: errorState,
        );
        addedScreens.add(newScreen);
      }
    }

    final nextScreens = <FrontendScreenDesignSpec>[
      for (final screen in baseSpec.screens)
        mergedByExistingId[screen.id] ?? screen,
      ...addedScreens,
    ];

    // 3. Promotion non destructive de la navigation UX (Shell, Routes & Guards).
    final navPromotion = _promoteNavigation(
      project: project,
      baseNav: baseSpec.navigation,
      promotedScreens: nextScreens,
      targetApplicationId: effectiveAppId,
    );

    final updatedSpec = baseSpec.copyWith(
      tokens: nextTokens,
      screens: nextScreens,
      navigation: navPromotion.navigation,
    );
    updatedSpec.validate();

    return FrontendPromotionResult(
      updatedSpec: updatedSpec,
      tokensUpdated: tokensUpdated,
      addedScreensCount: addedScreensCount,
      mergedScreensCount: mergedScreensCount,
      addedShellsCount: navPromotion.addedShellsCount,
      addedRoutesCount: navPromotion.addedRoutesCount,
      mergedRoutesCount: navPromotion.mergedRoutesCount,
      addedGuardsCount: navPromotion.addedGuardsCount,
      summary: _buildSummary(
        tokensUpdated: tokensUpdated,
        addedScreensCount: addedScreensCount,
        mergedScreensCount: mergedScreensCount,
        addedShellsCount: navPromotion.addedShellsCount,
        addedRoutesCount: navPromotion.addedRoutesCount,
        mergedRoutesCount: navPromotion.mergedRoutesCount,
        addedGuardsCount: navPromotion.addedGuardsCount,
      ),
    );
  }

  static String _resolveRoutePath(
    UxNavigationSpec navigation,
    UxScreenSpec uxScreen,
  ) {
    final matchedRoute = navigation.findRoute(uxScreen.routeId);
    if (matchedRoute != null && matchedRoute.path.trim().isNotEmpty) {
      return FrontendScreenDesignSpec.normalizeRoutePath(matchedRoute.path);
    }
    return FrontendScreenDesignSpec.normalizeRoutePath(
      '/${_kebab(uxScreen.name)}',
    );
  }

  static FrontendScreenDesignSpec? _findMatchingExistingScreen({
    required List<FrontendScreenDesignSpec> existingScreens,
    required Set<String> matchedExistingIds,
    required UxScreenSpec uxScreen,
    required int totalUxScreensCount,
    required String? targetApplicationId,
  }) {
    final uxId = uxScreen.id.trim();
    for (final candidate in existingScreens) {
      if (matchedExistingIds.contains(candidate.id)) continue;
      if (candidate.applicationId != targetApplicationId) continue;
      if (uxId.isNotEmpty && candidate.sourceUxScreenId == uxId) {
        return candidate;
      }
    }

    final uxCode = uxScreen.code.trim();
    if (uxCode.isEmpty) return null;
    if (uxCode.toUpperCase() == 'SCR' && totalUxScreensCount > 1) {
      return null;
    }
    final uxCodeLower = uxCode.toLowerCase();
    for (final candidate in existingScreens) {
      if (matchedExistingIds.contains(candidate.id)) continue;
      if (candidate.applicationId != targetApplicationId) continue;
      if (candidate.sourceUxScreenId.isNotEmpty &&
          candidate.sourceUxScreenId != uxId) {
        continue;
      }
      if (candidate.code.trim().toLowerCase() == uxCodeLower) {
        return candidate;
      }
    }
    return null;
  }

  static String _resolveMergedCode(String existingCode, String uxCode) {
    final trimmedUx = uxCode.trim();
    if (trimmedUx.isEmpty) return existingCode;
    if (trimmedUx.toUpperCase() == 'SCR' && existingCode.trim().isNotEmpty) {
      return existingCode;
    }
    return trimmedUx;
  }

  static List<FrontendScreenSlotSpec> _extractScreenSlots(
    SpecForgeProject project,
    UxScreenSpec uxScreen,
  ) {
    final slots = <FrontendScreenSlotSpec>[];
    final usedSlotIds = <String>{};

    for (final zoneSpec in uxScreen.zones) {
      if (!zoneSpec.enabled) continue;
      for (var i = 0; i < zoneSpec.slots.length; i++) {
        final uxSlot = zoneSpec.slots[i];
        final baseId = uxSlot.id.trim().isNotEmpty
            ? uxSlot.id.trim()
            : 'slot_${zoneSpec.zone.name}_${i + 1}';
        var slotId = baseId;
        var suffix = 2;
        while (!usedSlotIds.add(slotId)) {
          slotId = '${baseId}_$suffix';
          suffix++;
        }

        final rawBo = uxSlot.businessObjectId.trim();
        final resolvedContractName = rawBo.isEmpty
            ? ''
            : (_findBusinessObject(project, rawBo)?.technicalName ?? rawBo);

        final rawTitle = uxSlot.title.trim();
        slots.add(
          FrontendScreenSlotSpec(
            id: slotId,
            zone: zoneSpec.zone,
            title: rawTitle.isEmpty ? uxSlot.kind.label : rawTitle,
            boundContractName: resolvedContractName,
            notes: uxSlot.summary.trim(),
          ),
        );
      }
    }
    return slots;
  }

  static List<_PromotedFormFieldCandidate> _extractFormFields(
    SpecForgeProject project,
    UxScreenSpec uxScreen,
  ) {
    final fields = <_PromotedFormFieldCandidate>[];
    final seenFieldNamesLower = <String>{};
    final fallbackObject = _findBusinessObject(
      project,
      uxScreen.primaryObjectId,
    );

    void addCandidate(_PromotedFormFieldCandidate candidate) {
      final cleanName = candidate.name.trim();
      if (cleanName.isEmpty) return;
      if (!seenFieldNamesLower.add(cleanName.toLowerCase())) return;
      fields.add(candidate);
    }

    var sawFormSection = false;
    for (final zoneSpec in uxScreen.zones) {
      if (!zoneSpec.enabled) continue;
      for (final slot in zoneSpec.slots) {
        if (slot.kind != UxWidgetKind.formSection) continue;
        sawFormSection = true;
        final slotObject = slot.businessObjectId.trim().isNotEmpty
            ? _findBusinessObject(project, slot.businessObjectId)
            : fallbackObject;
        final leafAttributes = slotObject == null
            ? const <_LeafAttributeEntry>[]
            : _collectLeafAttributes(slotObject.attributes);

        if (slot.attributeNames.isNotEmpty) {
          for (final rawAttr in slot.attributeNames) {
            final cleanAttr = rawAttr
                .trim()
                .replaceAll('[?]', '')
                .replaceAll('[]', '');
            if (cleanAttr.isEmpty) continue;
            final matched = _matchLeafAttribute(leafAttributes, cleanAttr);
            if (matched != null) {
              addCandidate(
                _buildFieldFromAttribute(
                  project: project,
                  uxScreen: uxScreen,
                  targetObject: slotObject,
                  entry: matched,
                ),
              );
            } else {
              final linkedRule = _findLinkedRuleForField(
                project: project,
                uxScreen: uxScreen,
                targetObject: slotObject,
                fieldName: cleanAttr,
              );
              addCandidate(
                _PromotedFormFieldCandidate(
                  hasBusinessAttribute: false,
                  spec: FrontendFormFieldSpec(
                    name: cleanAttr,
                    label: _humanizeIdentifier(cleanAttr),
                    controlType: _inferControlTypeFromName(cleanAttr),
                    linkedRuleCode: linkedRule.code,
                    validationRule: linkedRule.validationHint,
                  ),
                ),
              );
            }
          }
        } else if (leafAttributes.isNotEmpty) {
          final editableEntries = _filterEditableAttributes(leafAttributes);
          for (final entry in editableEntries) {
            addCandidate(
              _buildFieldFromAttribute(
                project: project,
                uxScreen: uxScreen,
                targetObject: slotObject,
                entry: entry,
              ),
            );
          }
        }
      }
    }

    if (!sawFormSection &&
        uxScreen.pattern == UxScreenPattern.form &&
        fallbackObject != null) {
      final editableEntries = _filterEditableAttributes(
        _collectLeafAttributes(fallbackObject.attributes),
      );
      for (final entry in editableEntries) {
        addCandidate(
          _buildFieldFromAttribute(
            project: project,
            uxScreen: uxScreen,
            targetObject: fallbackObject,
            entry: entry,
          ),
        );
      }
    }

    return fields;
  }

  static _PromotedFormFieldCandidate _buildFieldFromAttribute({
    required SpecForgeProject project,
    required UxScreenSpec uxScreen,
    required BusinessObjectSpec? targetObject,
    required _LeafAttributeEntry entry,
  }) {
    final attr = entry.attribute;
    final linkedRule = _findLinkedRuleForField(
      project: project,
      uxScreen: uxScreen,
      targetObject: targetObject,
      fieldName: entry.relativePath,
      attributeName: attr.name,
    );
    final constraintText = attr.constraints.trim();
    final validationRule = constraintText.isNotEmpty
        ? constraintText
        : linkedRule.validationHint;
    final voName =
        attr.type == BusinessAttributeType.valueObject &&
            attr.valueObjectId.trim().isNotEmpty
        ? attr.valueObjectId.trim()
        : '';

    return _PromotedFormFieldCandidate(
      hasBusinessAttribute: true,
      spec: FrontendFormFieldSpec(
        name: entry.relativePath,
        label: _humanizeIdentifier(attr.name),
        controlType: _mapAttributeControlType(attr),
        required: attr.required,
        validationRule: validationRule,
        linkedRuleCode: linkedRule.code,
        linkedValueObjectName: voName,
      ),
    );
  }

  static List<_LeafAttributeEntry> _collectLeafAttributes(
    List<BusinessAttribute> attributes, [
    String prefix = '',
  ]) {
    final entries = <_LeafAttributeEntry>[];
    for (final attr in attributes) {
      final path = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      if (!attr.isArray &&
          attr.type == BusinessAttributeType.object &&
          attr.children.isNotEmpty) {
        entries.addAll(_collectLeafAttributes(attr.children, path));
      } else {
        entries.add(_LeafAttributeEntry(relativePath: path, attribute: attr));
      }
    }
    return entries;
  }

  static List<_LeafAttributeEntry> _filterEditableAttributes(
    List<_LeafAttributeEntry> entries,
  ) {
    final withoutAutoUuidId = entries
        .where(
          (e) =>
              !(e.attribute.name.toLowerCase() == 'id' &&
                  e.attribute.type == BusinessAttributeType.uuid),
        )
        .toList();
    return withoutAutoUuidId.isNotEmpty ? withoutAutoUuidId : entries;
  }

  static _LeafAttributeEntry? _matchLeafAttribute(
    List<_LeafAttributeEntry> entries,
    String rawName,
  ) {
    final needle = rawName.trim().toLowerCase();
    for (final entry in entries) {
      if (entry.relativePath.toLowerCase() == needle ||
          entry.attribute.name.toLowerCase() == needle ||
          entry.attribute.id.toLowerCase() == needle) {
        return entry;
      }
    }
    final lastDot = needle.lastIndexOf('.');
    if (lastDot >= 0 && lastDot < needle.length - 1) {
      final tail = needle.substring(lastDot + 1);
      for (final entry in entries) {
        if (entry.attribute.name.toLowerCase() == tail) {
          return entry;
        }
      }
    }
    return null;
  }

  static String _mapAttributeControlType(
    BusinessAttribute attr,
  ) => switch (attr.type) {
    BusinessAttributeType.integer || BusinessAttributeType.number => 'number',
    BusinessAttributeType.boolean => 'checkbox',
    BusinessAttributeType.date => 'date',
    BusinessAttributeType.datetime => 'datetime',
    BusinessAttributeType.email => 'email',
    BusinessAttributeType.url => 'url',
    BusinessAttributeType.enumeration ||
    BusinessAttributeType.reference => attr.isArray ? 'multiselect' : 'select',
    BusinessAttributeType.object || BusinessAttributeType.json => 'textarea',
    BusinessAttributeType.string ||
    BusinessAttributeType.uuid ||
    BusinessAttributeType.valueObject => 'text',
  };

  static String _inferControlTypeFromName(String fieldName) {
    final lower = fieldName.toLowerCase();
    if (lower.contains('email') || lower.contains('courriel')) return 'email';
    if (lower.contains('datetime') || lower.contains('horodat')) {
      return 'datetime';
    }
    if (lower.contains('date')) return 'date';
    if (lower.startsWith('is_') ||
        lower.startsWith('has_') ||
        lower == 'actif' ||
        lower == 'active') {
      return 'checkbox';
    }
    if (lower.contains('url') || lower.contains('lien')) return 'url';
    return 'text';
  }

  static ({String code, String validationHint}) _findLinkedRuleForField({
    required SpecForgeProject project,
    required UxScreenSpec uxScreen,
    required BusinessObjectSpec? targetObject,
    required String fieldName,
    String? attributeName,
  }) {
    final allRules = project.businessRules.where((r) => r.active).toList();
    final orderedActionRefs = <String>[
      for (final action in uxScreen.actions)
        if (action.hierarchy == UxActionHierarchy.primary)
          ...action.businessRuleIds,
      for (final action in uxScreen.actions)
        if (action.hierarchy != UxActionHierarchy.primary)
          ...action.businessRuleIds,
    ];
    final actionRules = <BusinessRuleSpec>[];
    final seenActionRuleIds = <String>{};
    for (final rawRef in orderedActionRefs) {
      final resolved = _findBusinessRule(allRules, rawRef);
      if (resolved != null && seenActionRuleIds.add(resolved.id)) {
        actionRules.add(resolved);
      }
    }

    String codeOf(BusinessRuleSpec rule) =>
        rule.code.trim().isNotEmpty ? rule.code.trim() : rule.id.trim();

    String hintOf(BusinessRuleSpec rule) =>
        rule.errorMessage.trim().isNotEmpty ? rule.errorMessage.trim() : '';

    // 1. Règle référencée sur les actions de l'écran ciblant explicitement l'attribut.
    for (final rule in actionRules) {
      if (_ruleTargetsField(rule, targetObject, fieldName, attributeName)) {
        return (code: codeOf(rule), validationHint: hintOf(rule));
      }
    }

    // 2. Toute règle métier du projet ciblant explicitement l'attribut.
    for (final rule in allRules) {
      if (_ruleTargetsField(rule, targetObject, fieldName, attributeName)) {
        return (code: codeOf(rule), validationHint: hintOf(rule));
      }
    }

    // 3. Règle référencée sur les actions de l'écran mentionnant le champ ou ciblant l'objet métier.
    for (final rule in actionRules) {
      if (rule.targetAttributes.isNotEmpty) continue;
      if (_ruleMentionsField(rule, fieldName, attributeName) ||
          (targetObject != null && _ruleTargetsObject(rule, targetObject))) {
        return (code: codeOf(rule), validationHint: hintOf(rule));
      }
    }

    // 4. Repli sur une règle d'action d'écran générique non restreinte à un autre objet/attribut.
    for (final rawRef in orderedActionRefs) {
      final cleanRef = rawRef.trim();
      if (cleanRef.isEmpty) continue;
      final resolved = _findBusinessRule(allRules, cleanRef);
      if (resolved == null) {
        return (code: cleanRef, validationHint: '');
      }
      if (resolved.targetAttributes.isEmpty &&
          (resolved.targetObjectIds.isEmpty || targetObject == null)) {
        return (code: codeOf(resolved), validationHint: hintOf(resolved));
      }
    }

    return (code: '', validationHint: '');
  }

  static BusinessRuleSpec? _findBusinessRule(
    List<BusinessRuleSpec> rules,
    String idOrCode,
  ) {
    final needle = idOrCode.trim().toLowerCase();
    if (needle.isEmpty) return null;
    for (final rule in rules) {
      if (rule.id.trim().toLowerCase() == needle ||
          (rule.code.trim().isNotEmpty &&
              rule.code.trim().toLowerCase() == needle)) {
        return rule;
      }
    }
    return null;
  }

  static bool _ruleTargetsObject(
    BusinessRuleSpec rule,
    BusinessObjectSpec object,
  ) {
    final idLower = object.id.trim().toLowerCase();
    final techLower = object.technicalName.trim().toLowerCase();
    final nameLower = object.name.trim().toLowerCase();
    for (final rawTarget in rule.targetObjectIds) {
      final target = rawTarget.trim().toLowerCase();
      if (target == idLower || target == techLower || target == nameLower) {
        return true;
      }
    }
    return false;
  }

  static bool _ruleTargetsField(
    BusinessRuleSpec rule,
    BusinessObjectSpec? targetObject,
    String fieldName,
    String? attributeName,
  ) {
    if (rule.targetAttributes.isEmpty) return false;
    final fieldLower = fieldName.trim().toLowerCase();
    final attrLower = (attributeName ?? fieldName).trim().toLowerCase();
    final objectMatches =
        targetObject == null ||
        rule.targetObjectIds.isEmpty ||
        _ruleTargetsObject(rule, targetObject);

    for (final rawTargetAttr in rule.targetAttributes) {
      final targetAttr = rawTargetAttr.trim().toLowerCase();
      if (targetAttr.isEmpty) continue;
      if (targetAttr == fieldLower || targetAttr == attrLower) {
        if (objectMatches) return true;
      }
      final dot = targetAttr.indexOf('.');
      if (dot > 0 && dot < targetAttr.length - 1) {
        final objPrefix = targetAttr.substring(0, dot).trim();
        final attrSuffix = targetAttr.substring(dot + 1).trim();
        final prefixMatches =
            targetObject == null ||
            objPrefix == targetObject.id.trim().toLowerCase() ||
            objPrefix == targetObject.technicalName.trim().toLowerCase() ||
            objPrefix == targetObject.name.trim().toLowerCase();
        if (prefixMatches &&
            (attrSuffix == fieldLower || attrSuffix == attrLower)) {
          return true;
        }
      }
    }
    return false;
  }

  static bool _ruleMentionsField(
    BusinessRuleSpec rule,
    String fieldName,
    String? attributeName,
  ) {
    final candidates = <String>{
      fieldName.trim(),
      if (attributeName != null) attributeName.trim(),
    }..removeWhere((s) => s.length < 3);
    if (candidates.isEmpty) return false;
    final corpus = <String>[
      rule.title,
      rule.condition,
      rule.effect,
      rule.description,
    ].join(' ');
    for (final token in candidates) {
      final pattern = RegExp(
        '\\b${RegExp.escape(token)}\\b',
        caseSensitive: false,
      );
      if (pattern.hasMatch(corpus)) return true;
    }
    return false;
  }

  static ({String loadingState, String emptyState, String errorState})
  _mapUxStates(UxScreenStatesSpec states) {
    final title = states.emptyStateTitle.trim();
    final cta = states.emptyStateCta.trim();
    final emptyState = switch ((title.isNotEmpty, cta.isNotEmpty)) {
      (true, true) => '$title — $cta',
      (true, false) => title,
      (false, true) => cta,
      (false, false) => '',
    };
    return (
      loadingState: states.loadingPattern.trim(),
      emptyState: emptyState,
      errorState: states.errorHandling.trim(),
    );
  }

  static List<FrontendScreenSlotSpec> _mergeSlots(
    List<FrontendScreenSlotSpec> existingSlots,
    List<FrontendScreenSlotSpec> promotedSlots,
  ) {
    if (promotedSlots.isEmpty) return existingSlots;

    final matchedExistingIds = <String>{};
    final usedMergedIds = <String>{};
    final merged = <FrontendScreenSlotSpec>[];

    for (final nextSlot in promotedSlots) {
      FrontendScreenSlotSpec? matched;
      for (final candidate in existingSlots) {
        if (matchedExistingIds.contains(candidate.id)) continue;
        if (candidate.id == nextSlot.id) {
          matched = candidate;
          break;
        }
      }
      if (matched == null) {
        final nextTitleLower = nextSlot.title.trim().toLowerCase();
        for (final candidate in existingSlots) {
          if (matchedExistingIds.contains(candidate.id)) continue;
          if (candidate.zone == nextSlot.zone &&
              candidate.title.trim().toLowerCase() == nextTitleLower) {
            matched = candidate;
            break;
          }
        }
      }

      if (matched != null) {
        matchedExistingIds.add(matched.id);
        usedMergedIds.add(matched.id);
        merged.add(
          matched.copyWith(
            zone: nextSlot.zone,
            title: nextSlot.title,
            boundContractName: nextSlot.boundContractName.isNotEmpty
                ? nextSlot.boundContractName
                : matched.boundContractName,
            notes: nextSlot.notes.isNotEmpty ? nextSlot.notes : matched.notes,
          ),
        );
      } else {
        var uniqueId = nextSlot.id;
        var suffix = 2;
        while (usedMergedIds.contains(uniqueId) ||
            existingSlots.any(
              (s) => !matchedExistingIds.contains(s.id) && s.id == uniqueId,
            )) {
          uniqueId = '${nextSlot.id}_$suffix';
          suffix++;
        }
        usedMergedIds.add(uniqueId);
        merged.add(nextSlot.copyWith(id: uniqueId));
      }
    }

    for (final leftover in existingSlots) {
      if (matchedExistingIds.contains(leftover.id)) continue;
      if (usedMergedIds.add(leftover.id)) {
        merged.add(leftover);
      }
    }

    return merged;
  }

  static List<FrontendFormFieldSpec> _mergeFormFields(
    List<FrontendFormFieldSpec> existingFields,
    List<_PromotedFormFieldCandidate> promotedFields,
  ) {
    if (promotedFields.isEmpty) return existingFields;

    final existingByNameLower = <String, FrontendFormFieldSpec>{
      for (final field in existingFields)
        field.name.trim().toLowerCase(): field,
    };
    final matchedNamesLower = <String>{};
    final merged = <FrontendFormFieldSpec>[];

    for (final candidate in promotedFields) {
      final nextField = candidate.spec;
      final key = nextField.name.trim().toLowerCase();
      final existing = existingByNameLower[key];
      if (existing != null) {
        matchedNamesLower.add(key);
        final effectiveControlType = candidate.hasBusinessAttribute
            ? nextField.controlType
            : (existing.controlType.isNotEmpty
                  ? existing.controlType
                  : nextField.controlType);
        final effectiveRequired = candidate.hasBusinessAttribute
            ? nextField.required
            : (existing.required || nextField.required);
        merged.add(
          FrontendFormFieldSpec(
            name: nextField.name,
            label: nextField.label.isNotEmpty
                ? nextField.label
                : existing.label,
            controlType: effectiveControlType,
            required: effectiveRequired,
            validationRule: nextField.validationRule.isNotEmpty
                ? nextField.validationRule
                : existing.validationRule,
            linkedRuleCode: nextField.linkedRuleCode.isNotEmpty
                ? nextField.linkedRuleCode
                : existing.linkedRuleCode,
            linkedValueObjectName: existing.linkedValueObjectName.isNotEmpty
                ? existing.linkedValueObjectName
                : nextField.linkedValueObjectName,
          ),
        );
      } else {
        matchedNamesLower.add(key);
        merged.add(nextField);
      }
    }

    for (final leftover in existingFields) {
      final key = leftover.name.trim().toLowerCase();
      if (!matchedNamesLower.contains(key)) {
        merged.add(leftover);
      }
    }

    return merged;
  }

  static BusinessObjectSpec? _findBusinessObject(
    SpecForgeProject project,
    String idOrName,
  ) {
    final trimmed = idOrName.trim();
    if (trimmed.isEmpty) return null;
    final activeMatch = project.findBusinessObject(trimmed);
    if (activeMatch != null) return activeMatch;
    final lower = trimmed.toLowerCase();
    for (final feature in project.allFeatures) {
      for (final obj in feature.businessObjects) {
        if (obj.id.toLowerCase() == lower ||
            obj.technicalName.toLowerCase() == lower ||
            obj.name.toLowerCase() == lower) {
          return obj;
        }
      }
    }
    return null;
  }

  static String _allocateUniqueScreenId({
    required UxScreenSpec uxScreen,
    required String? targetApplicationId,
    required Set<String> usedScreenIds,
  }) {
    final screenSlug = SpecStorageSlug.slugify(
      uxScreen.id.trim().isNotEmpty ? uxScreen.id : uxScreen.name,
      fallback: 'screen',
      separator: '_',
      maxLength: 40,
    );
    final appPrefix = targetApplicationId == null
        ? ''
        : '${SpecStorageSlug.slugify(targetApplicationId, fallback: 'app', separator: '_', maxLength: 24)}_';
    final baseId = 'fe_$appPrefix$screenSlug';
    var candidate = baseId;
    var suffix = 2;
    while (!usedScreenIds.add(candidate)) {
      candidate = '${baseId}_$suffix';
      suffix++;
    }
    return candidate;
  }

  static String _allocateUniqueTechnicalName({
    required String screenName,
    required Set<String> usedTechNamesLower,
  }) {
    final pascal = _pascal(screenName);
    final lowerPascal = pascal.toLowerCase();
    final baseName =
        (pascal.length > 4 &&
            (lowerPascal.endsWith('page') || lowerPascal.endsWith('screen')))
        ? pascal
        : '${pascal}Page';
    var candidate = baseName;
    var suffix = 2;
    while (!usedTechNamesLower.add(candidate.toLowerCase())) {
      candidate = '$baseName$suffix';
      suffix++;
    }
    return candidate;
  }

  static String _kebab(String raw) =>
      SpecStorageSlug.slugify(raw, fallback: 'screen', separator: '-');

  static String _pascal(String raw) {
    final slug = SpecStorageSlug.slugify(
      raw,
      fallback: 'Screen',
      separator: '-',
      maxLength: 96,
    );
    final words = slug
        .split('-')
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .toList();
    if (words.isEmpty) return 'Screen';
    final joined = words.join();
    return RegExp(r'^[0-9]').hasMatch(joined) ? 'Screen$joined' : joined;
  }

  static String _humanizeIdentifier(String raw) {
    final clean = raw.trim();
    if (clean.isEmpty) return 'Champ';
    final leaf = clean.contains('.') ? clean.split('.').last : clean;
    final spaced = leaf
        .replaceAllMapped(
          RegExp(r'([a-z0-9])([A-Z])'),
          (m) => '${m[1]} ${m[2]}',
        )
        .replaceAll(RegExp(r'[_-]+'), ' ')
        .trim();
    if (spaced.isEmpty) return clean;
    return '${spaced[0].toUpperCase()}${spaced.substring(1)}';
  }

  static String _buildSummary({
    required bool tokensUpdated,
    required int addedScreensCount,
    required int mergedScreensCount,
    int addedShellsCount = 0,
    int addedRoutesCount = 0,
    int mergedRoutesCount = 0,
    int addedGuardsCount = 0,
  }) {
    final screenParts = <String>[
      if (addedScreensCount > 0) '+$addedScreensCount écran(s) importé(s)',
      if (mergedScreensCount > 0)
        addedScreensCount > 0
            ? '$mergedScreensCount fusionné(s)'
            : '$mergedScreensCount écran(s) fusionné(s)',
    ];
    final navParts = <String>[
      if (addedShellsCount > 0) '+$addedShellsCount shell(s)',
      if (addedRoutesCount > 0) '+$addedRoutesCount route(s)',
      if (mergedRoutesCount > 0) '$mergedRoutesCount route(s) fusionnée(s)',
      if (addedGuardsCount > 0) '+$addedGuardsCount guard(s)',
    ];
    final parts = <String>[
      if (tokensUpdated) 'Tokens mis à jour',
      if (screenParts.isNotEmpty) screenParts.join(', '),
      if (navParts.isNotEmpty) navParts.join(', '),
    ];
    if (parts.isEmpty) {
      return 'Aucune nouveauté UX à promouvoir';
    }
    return parts.join(' · ');
  }

  static ({
    FrontendNavigationSpec navigation,
    int addedShellsCount,
    int addedRoutesCount,
    int mergedRoutesCount,
    int addedGuardsCount,
  })
  _promoteNavigation({
    required SpecForgeProject project,
    required FrontendNavigationSpec baseNav,
    required List<FrontendScreenDesignSpec> promotedScreens,
    required String? targetApplicationId,
  }) {
    final uxNav = project.uxSpec.navigation;
    if (!uxNav.hasContent && uxNav.routes.isEmpty) {
      return (
        navigation: baseNav,
        addedShellsCount: 0,
        addedRoutesCount: 0,
        mergedRoutesCount: 0,
        addedGuardsCount: 0,
      );
    }

    final appPrefix = targetApplicationId == null
        ? ''
        : '${SpecStorageSlug.slugify(targetApplicationId, fallback: 'app', separator: '_', maxLength: 24)}_';

    // 1. Cadres applicatifs (Shells).
    final nextShells = <FrontendShellSpec>[...baseNav.shells];
    var addedShellsCount = 0;
    final usedShellIds = <String>{for (final s in nextShells) s.id};
    final usedShellTech = <String>{
      for (final s in nextShells)
        if (s.applicationId == targetApplicationId)
          s.technicalName.toLowerCase(),
    };
    final uxShellIdToFeShellId = <String, String>{};
    FrontendShellSpec? primaryShell = nextShells
        .where((s) => s.applicationId == targetApplicationId)
        .firstOrNull;

    if (uxNav.shells.isNotEmpty) {
      for (final uxShell in uxNav.shells) {
        final existing = nextShells
            .where(
              (s) =>
                  s.applicationId == targetApplicationId &&
                  (s.id == uxShell.id ||
                      s.name.toLowerCase() == uxShell.name.toLowerCase()),
            )
            .firstOrNull;
        if (existing != null) {
          uxShellIdToFeShellId[uxShell.id] = existing.id;
          primaryShell ??= existing;
          continue;
        }
        final shellId = _allocateUniqueId(
          'fe_$appPrefix${SpecStorageSlug.slugify(uxShell.id, fallback: 'shell', separator: '_', maxLength: 32)}',
          usedShellIds,
        );
        final pascalShell = _pascal(uxShell.name);
        final shellTech = _allocateUniqueAsciiName(
          pascalShell.toLowerCase().endsWith('shell')
              ? pascalShell
              : '${pascalShell}Shell',
          usedShellTech,
        );
        final promoted = FrontendShellSpec(
          id: shellId,
          technicalName: shellTech,
          name: uxShell.name,
          applicationId: targetApplicationId,
          desktopPattern: uxShell.pattern,
          tabletPattern: uxShell.pattern == UxShellPattern.sidebar
              ? UxShellPattern.navigationRail
              : uxShell.pattern,
          mobilePattern: uxShell.pattern == UxShellPattern.minimal
              ? UxShellPattern.minimal
              : (uxShell.hasBottomNavigationBar
                    ? UxShellPattern.tabs
                    : UxShellPattern.tabs),
          hasAppBar: uxShell.hasAppBar,
          hasBreadcrumbs: uxShell.hasBreadcrumbs,
          hasGlobalSearch: uxShell.hasGlobalSearch,
          notes: uxShell.description,
        );
        nextShells.add(promoted);
        addedShellsCount++;
        uxShellIdToFeShellId[uxShell.id] = promoted.id;
        if (uxNav.rootShellId == uxShell.id || primaryShell == null) {
          primaryShell = promoted;
        }
      }
    } else if (primaryShell == null &&
        (uxNav.routes.isNotEmpty ||
            uxNav.shellPattern != UxShellPattern.navigationRail ||
            !uxNav.hasAppBar ||
            !uxNav.hasBreadcrumbs ||
            uxNav.hasGlobalSearch)) {
      final shellId = _allocateUniqueId(
        'fe_${appPrefix}shell_main',
        usedShellIds,
      );
      final shellTech = _allocateUniqueAsciiName(
        'MainAppShell',
        usedShellTech,
      );
      primaryShell = FrontendShellSpec(
        id: shellId,
        technicalName: shellTech,
        name: 'Shell applicatif principal',
        applicationId: targetApplicationId,
        desktopPattern: uxNav.shellPattern,
        tabletPattern: uxNav.shellPattern == UxShellPattern.sidebar
            ? UxShellPattern.navigationRail
            : uxNav.shellPattern,
        mobilePattern: uxNav.shellPattern == UxShellPattern.minimal
            ? UxShellPattern.minimal
            : UxShellPattern.tabs,
        hasAppBar: uxNav.hasAppBar,
        hasBreadcrumbs: uxNav.hasBreadcrumbs,
        hasGlobalSearch: uxNav.hasGlobalSearch,
      );
      nextShells.add(primaryShell);
      addedShellsCount = 1;
    }

    // 2. Guards pré-générés depuis personas / règles d'habilitation UX.
    final nextGuards = <FrontendRouteGuardSpec>[...baseNav.guards];
    final usedGuardIds = <String>{for (final g in nextGuards) g.id};
    final usedGuardTech = <String>{
      for (final g in nextGuards)
        if (g.applicationId == targetApplicationId)
          g.technicalName.toLowerCase(),
    };
    var addedGuardsCount = 0;

    final anyProtectedUxRoute = uxNav.routes.any(
      (r) =>
          r.allowedPersonaIds.isNotEmpty || r.permissionRuleIds.isNotEmpty,
    );

    String? authGuardId;
    if (anyProtectedUxRoute) {
      final existingAuth = nextGuards
          .where(
            (g) =>
                g.applicationId == targetApplicationId &&
                g.kind == FrontendGuardKind.authentication,
          )
          .firstOrNull;
      if (existingAuth != null) {
        authGuardId = existingAuth.id;
      } else {
        final gid = _allocateUniqueId('fe_${appPrefix}guard_auth', usedGuardIds);
        final gTech = _allocateUniqueAsciiName('AuthGuard', usedGuardTech);
        nextGuards.add(
          FrontendRouteGuardSpec(
            id: gid,
            technicalName: gTech,
            name: 'Authentification requise',
            kind: FrontendGuardKind.authentication,
            applicationId: targetApplicationId,
            priority: 10,
            reactiveStateSource: 'authSessionState',
            failureAction: FrontendGuardFailureAction.redirect,
            preserveRedirectParam: true,
            redirectParamName: 'redirect',
            enforceInternalRelativeRedirect: true,
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.inProgress,
            },
            description:
                'Redirige un utilisateur non authentifié vers la route de connexion en préservant sa destination interne.',
          ),
        );
        authGuardId = gid;
        addedGuardsCount++;
      }
    }

    // Map persona/rule key -> guardId pour les guards RBAC.
    final personaNameById = <String, String>{
      for (final p in project.vision.personas) p.id: p.name.trim(),
    };

    String? ensureRbacGuard(UxRouteNode uxRoute) {
      if (uxRoute.allowedPersonaIds.isEmpty &&
          uxRoute.permissionRuleIds.isEmpty) {
        return null;
      }
      final roles = <String>[
        for (final pid in uxRoute.allowedPersonaIds)
          (personaNameById[pid]?.isNotEmpty ?? false)
              ? personaNameById[pid]!
              : pid,
      ];
      final rules = List<String>.from(uxRoute.permissionRuleIds);
      final keyRoles = roles.map((e) => e.toLowerCase()).toSet();
      final keyRules = rules.map((e) => e.toLowerCase()).toSet();

      for (final existing in nextGuards) {
        if (existing.applicationId != targetApplicationId) continue;
        if (existing.kind != FrontendGuardKind.rbacPermission) continue;
        final existingRoles = existing.requiredRolesOrPermissions
            .map((e) => e.toLowerCase())
            .toSet();
        final existingRules = existing.linkedRuleCodes
            .map((e) => e.toLowerCase())
            .toSet();
        if (setEquals(existingRoles, keyRoles) &&
            setEquals(existingRules, keyRules)) {
          return existing.id;
        }
      }

      final labelSource = roles.isNotEmpty
          ? roles.join(' / ')
          : (rules.isNotEmpty ? rules.join(', ') : uxRoute.title);
      final baseTech = '${_pascal(labelSource)}RbacGuard';
      final gTech = _allocateUniqueAsciiName(baseTech, usedGuardTech);
      final gid = _allocateUniqueId(
        'fe_${appPrefix}guard_rbac_${SpecStorageSlug.slugify(labelSource, fallback: 'role', separator: '_', maxLength: 24)}',
        usedGuardIds,
      );
      nextGuards.add(
        FrontendRouteGuardSpec(
          id: gid,
          technicalName: gTech,
          name: 'Accès $labelSource',
          kind: FrontendGuardKind.rbacPermission,
          applicationId: targetApplicationId,
          priority: 20,
          reactiveStateSource: 'userPermissionsState',
          requiredRolesOrPermissions: roles,
          linkedRuleCodes: rules,
          failureAction: FrontendGuardFailureAction.forbidden403,
          preserveRedirectParam: false,
          enforceInternalRelativeRedirect: true,
          states: const <ContractStage, ContractStatus>{
            ContractStage.design: ContractStatus.inProgress,
          },
          description:
              'Vérifie les rôles et règles d’habilitation requis issus de Spec UX.',
        ),
      );
      addedGuardsCount++;
      return gid;
    }

    // 3. Promotion / fusion des routes UX.
    final usedRouteIds = <String>{for (final r in baseNav.routes) r.id};
    final usedRouteTech = <String>{
      for (final r in baseNav.routes)
        if (r.applicationId == targetApplicationId)
          r.technicalName.toLowerCase(),
    };

    final matchedExistingRouteIds = <String>{};
    final mergedRoutesByExistingId = <String, FrontendRouteSpec>{};
    final addedRoutes = <FrontendRouteSpec>[];
    final uxRouteIdToFeRouteId = <String, String>{};
    var addedRoutesCount = 0;
    var mergedRoutesCount = 0;

    // Pré-index des écrans UX par routeId pour relier automatiquement linkedScreenId.
    final uxScreenByRouteId = <String, UxScreenSpec>{
      for (final scr in project.uxSpec.screens)
        if (scr.routeId.trim().isNotEmpty) scr.routeId.trim(): scr,
    };

    String? resolveLinkedScreenId(UxRouteNode uxRoute) {
      final matchedUxScreen = uxScreenByRouteId[uxRoute.id];
      if (matchedUxScreen != null) {
        for (final feScreen in promotedScreens) {
          if (feScreen.applicationId == targetApplicationId &&
              feScreen.sourceUxScreenId == matchedUxScreen.id) {
            return feScreen.id;
          }
        }
      }
      final normPath = FrontendRouteSpec.normalizePath(uxRoute.path);
      for (final feScreen in promotedScreens) {
        if (feScreen.applicationId == targetApplicationId &&
            feScreen.routePath.isNotEmpty &&
            feScreen.routePath.toLowerCase() == normPath.toLowerCase()) {
          return feScreen.id;
        }
      }
      return null;
    }

    FrontendRoutePresentation mapPresentation(UxRouteNode uxRoute) =>
        switch (uxRoute.pageType) {
          EditorPageType.dialog => FrontendRoutePresentation.dialog,
          EditorPageType.bottomSheet => FrontendRoutePresentation.bottomSheet,
          EditorPageType.sideSheet => FrontendRoutePresentation.sideSheet,
          EditorPageType.standard || EditorPageType.a4Document =>
            uxRoute.showInPrimaryNav
                ? FrontendRoutePresentation.shellBranch
                : FrontendRoutePresentation.page,
        };

    for (var i = 0; i < uxNav.routes.length; i++) {
      final uxRoute = uxNav.routes[i];
      final normPath = FrontendRouteSpec.normalizePath(uxRoute.path);
      final extractedPathParams = FrontendRouteSpec.extractPathParamNames(
        normPath,
      );
      final linkedScreenId = resolveLinkedScreenId(uxRoute);

      FrontendRouteSpec? existing;
      for (final candidate in baseNav.routes) {
        if (matchedExistingRouteIds.contains(candidate.id)) continue;
        if (candidate.applicationId != targetApplicationId) continue;
        if (candidate.sourceUxRouteId == uxRoute.id) {
          existing = candidate;
          break;
        }
      }
      if (existing == null) {
        for (final candidate in baseNav.routes) {
          if (matchedExistingRouteIds.contains(candidate.id)) continue;
          if (candidate.applicationId != targetApplicationId) continue;
          if (candidate.sourceUxRouteId.isEmpty &&
              candidate.path.toLowerCase() == normPath.toLowerCase()) {
            existing = candidate;
            break;
          }
        }
      }

      if (existing != null) {
        matchedExistingRouteIds.add(existing.id);
        uxRouteIdToFeRouteId[uxRoute.id] = existing.id;
        mergedRoutesCount++;

        final existingPathParamNames = <String>{
          for (final p in existing.pathParams) p.name.toLowerCase(),
        };
        final mergedParams = <FrontendRouteParamSpec>[
          ...existing.params,
          for (final pName in extractedPathParams)
            if (!existingPathParamNames.contains(pName.toLowerCase()))
              FrontendRouteParamSpec(
                name: pName,
                location: FrontendRouteParamLocation.path,
                type: pName.toLowerCase().endsWith('id') ? 'UUID' : 'String',
                required: true,
              ),
        ];

        final resolvedShellIdForRoute = uxRoute.pageType.isModal
            ? null
            : (uxRoute.shellId.isNotEmpty
                  ? (uxShellIdToFeShellId[uxRoute.shellId] ?? primaryShell?.id)
                  : primaryShell?.id);
        mergedRoutesByExistingId[existing.id] = existing.copyWith(
          name: uxRoute.title.trim(),
          path: normPath,
          sourceUxRouteId: uxRoute.id,
          linkedScreenId: existing.linkedScreenId ?? linkedScreenId,
          shellId: existing.shellId ?? resolvedShellIdForRoute,
          params: mergedParams,
        );
      } else {
        addedRoutesCount++;
        final newId = _allocateUniqueId(
          'fe_${appPrefix}route_${SpecStorageSlug.slugify(uxRoute.id.isNotEmpty ? uxRoute.id : uxRoute.title, fallback: 'route', separator: '_', maxLength: 32)}',
          usedRouteIds,
        );
        final pascalTitle = _pascal(uxRoute.title);
        final baseTech = pascalTitle.toLowerCase().endsWith('route')
            ? pascalTitle
            : '${pascalTitle}Route';
        final newTech = _allocateUniqueAsciiName(baseTech, usedRouteTech);
        final rbacGuardId = ensureRbacGuard(uxRoute);
        final routeGuardIds = <String>[
          if (rbacGuardId != null) ?authGuardId,
          ?rbacGuardId,
        ];
        final isLikelyPublic =
            routeGuardIds.isEmpty &&
            (normPath == '/login' ||
                normPath == '/register' ||
                normPath == '/forgot-password' ||
                normPath.startsWith('/public'));

        final newRoute = FrontendRouteSpec(
          id: newId,
          technicalName: newTech,
          routeName: SpecStorageSlug.slugify(
            uxRoute.title,
            fallback: 'route',
            separator: '.',
          ),
          name: uxRoute.title.trim(),
          path: normPath,
          applicationId: targetApplicationId,
          sourceUxRouteId: uxRoute.id,
          linkedScreenId: linkedScreenId,
          shellId: uxRoute.pageType.isModal
              ? null
              : (uxRoute.shellId.isNotEmpty
                    ? (uxShellIdToFeShellId[uxRoute.shellId] ??
                          primaryShell?.id)
                    : primaryShell?.id),
          presentation: mapPresentation(uxRoute),
          showInPrimaryNav: uxRoute.showInPrimaryNav,
          navOrder: i,
          iconName: uxRoute.iconName,
          isPublic: isLikelyPublic,
          guardIds: routeGuardIds,
          params: <FrontendRouteParamSpec>[
            for (final pName in extractedPathParams)
              FrontendRouteParamSpec(
                name: pName,
                location: FrontendRouteParamLocation.path,
                type: pName.toLowerCase().endsWith('id') ? 'UUID' : 'String',
                required: true,
              ),
          ],
          states: const <ContractStage, ContractStatus>{
            ContractStage.design: ContractStatus.inProgress,
          },
        );
        uxRouteIdToFeRouteId[uxRoute.id] = newId;
        addedRoutes.add(newRoute);
      }
    }

    // Passe 2 : résolution des parentRouteId sur les routes promues sans parent déjà fixé.
    final uxParentByUxId = <String, String>{
      for (final r in uxNav.routes)
        if (r.parentRouteId.trim().isNotEmpty) r.id: r.parentRouteId.trim(),
    };
    FrontendRouteSpec resolveParent(FrontendRouteSpec route) {
      if (route.parentRouteId.isNotEmpty || route.sourceUxRouteId.isEmpty) {
        return route;
      }
      final uxParentId = uxParentByUxId[route.sourceUxRouteId];
      if (uxParentId == null) return route;
      final feParentId = uxRouteIdToFeRouteId[uxParentId];
      if (feParentId == null || feParentId == route.id) return route;
      return route.copyWith(parentRouteId: feParentId);
    }

    final nextRoutes = <FrontendRouteSpec>[
      for (final route in baseNav.routes)
        resolveParent(mergedRoutesByExistingId[route.id] ?? route),
      for (final route in addedRoutes) resolveParent(route),
    ];

    // Affectation de homeRouteId sur le shell principal si vide.
    final resolvedShells = <FrontendShellSpec>[
      for (final shell in nextShells)
        if (primaryShell != null &&
            shell.id == primaryShell.id &&
            shell.homeRouteId.isEmpty)
          () {
            final uxHome = uxNav.homeRouteId.trim();
            final mappedHome = uxHome.isNotEmpty
                ? uxRouteIdToFeRouteId[uxHome]
                : (addedRoutes.isNotEmpty ? addedRoutes.first.id : null);
            return mappedHome != null && mappedHome.isNotEmpty
                ? shell.copyWith(homeRouteId: mappedHome)
                : shell;
          }()
        else
          shell,
    ];

    return (
      navigation: baseNav.copyWith(
        shells: resolvedShells,
        routes: nextRoutes,
        guards: nextGuards,
      ),
      addedShellsCount: addedShellsCount,
      addedRoutesCount: addedRoutesCount,
      mergedRoutesCount: mergedRoutesCount,
      addedGuardsCount: addedGuardsCount,
    );
  }

  static String _allocateUniqueId(String baseId, Set<String> usedIds) {
    var candidate = baseId;
    var suffix = 2;
    while (!usedIds.add(candidate)) {
      candidate = '${baseId}_$suffix';
      suffix++;
    }
    return candidate;
  }

  static String _allocateUniqueAsciiName(
    String baseName,
    Set<String> usedNamesLower,
  ) {
    var candidate = baseName;
    var suffix = 2;
    while (!usedNamesLower.add(candidate.toLowerCase())) {
      candidate = '$baseName$suffix';
      suffix++;
    }
    return candidate;
  }
}

class _LeafAttributeEntry {
  const _LeafAttributeEntry({
    required this.relativePath,
    required this.attribute,
  });

  final String relativePath;
  final BusinessAttribute attribute;
}

class _PromotedFormFieldCandidate {
  const _PromotedFormFieldCandidate({
    required this.hasBusinessAttribute,
    required this.spec,
  });

  final bool hasBusinessAttribute;
  final FrontendFormFieldSpec spec;

  String get name => spec.name;
}

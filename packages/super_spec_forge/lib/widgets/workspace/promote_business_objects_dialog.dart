/// Page dédiée et boîte de dialogue de promotion des objets métiers de la Spec
/// vers les domaines fonctionnels de l'espace Design
/// ([PromoteBusinessObjectsView], [PromoteBusinessObjectsDialog]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/business_object_spec.dart';
import '../../models/business_rule_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_layer_spec.dart';
import '../../models/glossary_governance.dart';
import '../../models/spec_forge_project.dart';
import '../../services/business_object_diff_analyzer.dart';
import '../../services/glossary_governance_analyzer.dart';
import '../../services/spec_design_merge_engine.dart';
import '../../services/spec_design_promoter.dart';
import '../../services/spec_forge_controller.dart';
import '../design/contract_entry_view.dart' show contractTypeColor;
import '../spec_forge_prism_scope.dart';
import '../spec_split_handle.dart';
import 'business_object_diff_dialog.dart';
import 'business_objects/business_object_readonly_detail_view.dart';

final RegExp _kebabDomainCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// Modale maître-détail permettant de promouvoir les objets métier vers Design
/// (utilisée notamment depuis la resynchronisation d'un domaine Design).
///
/// S'appuie directement sur [PromoteBusinessObjectsView].
class PromoteBusinessObjectsDialog extends StatelessWidget {
  /// Crée la modale de promotion connectée au [controller].
  const PromoteBusinessObjectsDialog({
    required this.controller,
    this.initialDomainId,
    this.initialCheckedObjectIds = const <String>{},
    super.key,
  });

  /// Contrôleur portant le projet courant et le catalogue de domaines.
  final SpecForgeController controller;

  /// Identifiant de domaine présélectionné à l'ouverture (ex. depuis Design).
  final String? initialDomainId;

  /// Identifiants d'objets métier Spec pré-cochés à l'ouverture.
  final Set<String> initialCheckedObjectIds;

  /// Affiche la modale et retourne le [PromotionExecutionResult] en cas de succès.
  static Future<PromotionExecutionResult?> show(
    BuildContext context, {
    required SpecForgeController controller,
    String? initialDomainId,
    Set<String> initialCheckedObjectIds = const <String>{},
  }) => showDialog<PromotionExecutionResult>(
    context: context,
    builder: (_) => PromoteBusinessObjectsDialog(
      controller: controller,
      initialDomainId: initialDomainId,
      initialCheckedObjectIds: initialCheckedObjectIds,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availW = constraints.maxWidth.isFinite
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final availH = constraints.maxHeight.isFinite
            ? constraints.maxHeight
            : MediaQuery.sizeOf(context).height;
        final maxW = (availW - 40).clamp(320.0, 1360.0);
        final maxH = (availH - 40).clamp(320.0, 840.0);
        final dialogWidth = (availW * 0.94).clamp(
          maxW < 900.0 ? maxW : 900.0,
          maxW,
        );
        final dialogHeight = (availH * 0.88).clamp(
          maxH < 560.0 ? maxH : 560.0,
          maxH,
        );
        return Dialog(
          key: const ValueKey('promote-business-objects-dialog'),
          insetPadding: const EdgeInsets.all(20),
          constraints: BoxConstraints(
            maxWidth: dialogWidth,
            maxHeight: dialogHeight,
          ),
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(16),
          ),
          child: SizedBox(
            width: dialogWidth,
            height: dialogHeight,
            child: PromoteBusinessObjectsView(
              controller: controller,
              initialDomainId: initialDomainId,
              initialCheckedObjectIds: initialCheckedObjectIds,
              isDialog: true,
              onCancel: () => Navigator.of(context).pop(),
              onPromoted: (result) => Navigator.of(context).pop(result),
            ),
          ),
        );
      },
    );
  }
}

/// Page complète maître-détail permettant de sélectionner les objets métiers
/// du projet courant (à gauche), d'inspecter leur structure détaillée (arbre,
/// inspecteur d'attributs, JSON Schema, relations, cycle de vie et exemples
/// JSON comme dans l'étape « Objets métier » du wizard de spécification) et de
/// configurer leur promotion vers Design (domaine, service, type DSL, stratégie
/// de conflit et règles de gestion associées).
class PromoteBusinessObjectsView extends StatefulWidget {
  /// Crée la vue de promotion connectée au [controller].
  const PromoteBusinessObjectsView({
    required this.controller,
    this.initialDomainId,
    this.initialCheckedObjectIds = const <String>{},
    this.initialFocusedObjectId,
    this.onPromoted,
    this.onSubmittingChanged,
    this.onCancel,
    this.isDialog = false,
    super.key,
  });

  /// Contrôleur portant le projet courant et le catalogue de domaines.
  final SpecForgeController controller;

  /// Identifiant de domaine présélectionné à l'ouverture (ex. depuis Design).
  final String? initialDomainId;

  /// Identifiants d'objets métier Spec pré-cochés à l'ouverture.
  final Set<String> initialCheckedObjectIds;

  /// Objet à afficher dans le détail sans modifier les cases à cocher.
  final String? initialFocusedObjectId;

  /// Callback appelée lorsque la promotion s'est exécutée avec succès.
  final ValueChanged<PromotionExecutionResult>? onPromoted;

  /// Signale le début et la fin de la promotion à l'atelier hôte.
  final ValueChanged<bool>? onSubmittingChanged;

  /// Callback optionnelle d'annulation / fermeture (ex. en mode modale).
  final VoidCallback? onCancel;

  /// Indique si la vue est rendue dans une modale ([PromoteBusinessObjectsDialog]).
  final bool isDialog;

  @override
  State<PromoteBusinessObjectsView> createState() =>
      _PromoteBusinessObjectsViewState();
}

class _RowDraft {
  _RowDraft({
    required this.checked,
    required this.domainId,
    required this.serviceId,
    required this.contractType,
    required Set<String> linkedRuleIds,
  }) : linkedRuleIds = Set<String>.from(linkedRuleIds);

  bool checked;
  String? domainId;
  String? serviceId;
  String contractType;
  PromotionConflictResolution conflictResolution =
      PromotionConflictResolution.smartMerge;
  final Set<String> linkedRuleIds;
}

class _PromoteBusinessObjectsViewState extends State<PromoteBusinessObjectsView>
    with SingleTickerProviderStateMixin {
  final GlobalKey _splitRowKey = GlobalKey();
  final TextEditingController _filterCtrl = TextEditingController();
  final TextEditingController _rgFilterCtrl = TextEditingController();
  late final TabController _detailTabController;
  late final Map<String, _RowDraft> _drafts;
  final Set<String> _dirtyRuleObjectIds = <String>{};
  String? _selectedObjectId;
  String? _batchDomainId;
  String? _batchServiceId;
  String _filterQuery = '';
  bool _onlyCheckedFilter = false;
  String _rgFilterQuery = '';
  bool _rgOnlyLinked = false;
  bool _autoBumpVersion = false;
  bool _submitting = false;
  String? _errorMessage;
  double _masterPaneFraction = 0.28;
  double _masterDragOffset = SpecSplitHandle.width / 2;

  SpecForgeProject? _cachedDiffProject;
  DomainCatalog? _cachedDiffCatalog;
  Map<String, ObjectMultiSourceDiffBundle>? _cachedDiffBundles;

  SpecForgeProject? get _project => widget.controller.project;
  List<FunctionalDomain> get _domains =>
      widget.controller.domainCatalog.domains;

  List<Microservice> _servicesForDomain(String? domainId) {
    if (domainId == null || domainId.trim().isEmpty) {
      return const <Microservice>[];
    }
    return widget.controller.domainCatalog.backendServicesForDomain(domainId);
  }

  String? _resolveInitialServiceId({
    required FunctionalDomain? domain,
    required String? entryId,
  }) {
    if (domain == null || entryId == null) return null;
    final rawServiceId = domain.contracts?.details[entryId]?.serviceId;
    if (rawServiceId == null || rawServiceId.trim().isEmpty) return null;
    final existsInDomain = widget.controller.domainCatalog
        .backendServicesForDomain(domain.id)
        .any((s) => s.id == rawServiceId);
    return existsInDomain ? rawServiceId : null;
  }

  @override
  void initState() {
    super.initState();
    _detailTabController = TabController(length: 3, vsync: this);
    final project = _project;
    final domains = _domains;
    final preferredDomain = widget.initialDomainId != null
        ? domains.where((d) => d.id == widget.initialDomainId).firstOrNull
        : null;
    _batchDomainId =
        preferredDomain?.id ?? (domains.length == 1 ? domains.first.id : null);
    _drafts = <String, _RowDraft>{};
    if (project != null) {
      _syncDraftsWithProject(project, initialPass: true);
      _selectedObjectId =
          widget.initialFocusedObjectId ??
          project.businessObjects
              .where((o) => widget.initialCheckedObjectIds.contains(o.id))
              .firstOrNull
              ?.id ??
          project.businessObjects.firstOrNull?.id;
    }
  }

  void _syncDraftsWithProject(
    SpecForgeProject project, {
    bool initialPass = false,
  }) {
    final domains = _domains;
    final preferredDomain = widget.initialDomainId != null
        ? domains.where((d) => d.id == widget.initialDomainId).firstOrNull
        : null;
    final validIds = <String>{for (final obj in project.businessObjects) obj.id};
    _drafts.removeWhere((id, _) => !validIds.contains(id));

    for (final obj in project.businessObjects) {
      if (_drafts.containsKey(obj.id)) continue;
      final preferredHit = preferredDomain == null
          ? null
          : SpecDesignPromoter.findEntryForSpecObject(
              preferredDomain.contracts,
              obj,
              projectId: project.id,
            );
      final existingDomain = preferredHit != null
          ? preferredDomain
          : domains
                .where(
                  (d) =>
                      SpecDesignPromoter.findEntryForSpecObject(
                        d.contracts,
                        obj,
                        projectId: project.id,
                      ) !=
                      null,
                )
                .firstOrNull;
      final existingEntry = preferredHit ??
          (existingDomain == null
              ? null
              : SpecDesignPromoter.findEntryForSpecObject(
                  existingDomain.contracts,
                  obj,
                  projectId: project.id,
                ));
      final preChecked =
          initialPass && widget.initialCheckedObjectIds.contains(obj.id);
      final resolvedDomain =
          existingDomain ?? (preChecked ? preferredDomain : null);
      final initialServiceId = _resolveInitialServiceId(
        domain: existingDomain,
        entryId: existingEntry?.id,
      );
      final initialLinkedRules = <String>{
        for (final rule in project.businessRules)
          if (SpecDesignPromoter.isRuleLinkedToSpecObject(rule, obj)) rule.id,
      };
      _drafts[obj.id] = _RowDraft(
        checked: preChecked,
        domainId: resolvedDomain?.id,
        serviceId: initialServiceId,
        contractType:
            existingEntry?.type ??
            SpecDesignPromoter.defaultContractTypeFor(obj),
        linkedRuleIds: initialLinkedRules,
      );
    }
  }

  Map<String, ObjectMultiSourceDiffBundle> _resolveDiffBundles(
    SpecForgeProject project,
    DomainCatalog catalog,
  ) {
    if (identical(_cachedDiffProject, project) &&
        identical(_cachedDiffCatalog, catalog) &&
        _cachedDiffBundles != null) {
      return _cachedDiffBundles!;
    }
    _cachedDiffProject = project;
    _cachedDiffCatalog = catalog;
    final bundles = BusinessObjectDiffAnalyzer.analyzeActiveFeature(
      project: project,
      domainCatalog: catalog,
    );
    _cachedDiffBundles = bundles;
    return bundles;
  }

  @override
  void dispose() {
    _detailTabController.dispose();
    _filterCtrl.dispose();
    _rgFilterCtrl.dispose();
    super.dispose();
  }

  List<BusinessObjectSpec> _filteredObjects(SpecForgeProject project) {
    final q = _filterQuery.trim().toLowerCase();
    return project.businessObjects.where((obj) {
      if (_onlyCheckedFilter && _drafts[obj.id]?.checked != true) {
        return false;
      }
      if (q.isEmpty) return true;
      return obj.name.toLowerCase().contains(q) ||
          obj.technicalName.toLowerCase().contains(q) ||
          obj.description.toLowerCase().contains(q);
    }).toList();
  }

  Map<String, String?> get _plannedDomainByObjectId => <String, String?>{
    for (final entry in _drafts.entries)
      entry.key: entry.value.checked ? entry.value.domainId : null,
  };

  int get _checkedCount => _drafts.values.where((d) => d.checked).length;

  bool get _hasCheckedWithoutDomain => _drafts.values.any(
    (d) => d.checked && (d.domainId == null || d.domainId!.isEmpty),
  );

  List<ObjectPromotionChoice> get _selectedChoices => <ObjectPromotionChoice>[
    for (final entry in _drafts.entries)
      if (entry.value.checked &&
          entry.value.domainId != null &&
          entry.value.domainId!.isNotEmpty)
        ObjectPromotionChoice(
          objectId: entry.key,
          domainId: entry.value.domainId,
          contractType: entry.value.contractType,
          serviceId: entry.value.serviceId,
          applyServiceId: true,
          linkedRuleIds: Set<String>.unmodifiable(entry.value.linkedRuleIds),
          syncRulesToDomainInvariants: false,
          conflictResolution: entry.value.conflictResolution,
          autoBumpVersion: _autoBumpVersion,
        ),
  ];

  Map<String, ObjectPromotionPreview> _computePreviews(
    SpecForgeProject project,
  ) {
    final catalog = widget.controller.domainCatalog;
    final prefs = widget.controller.modelPreferences;
    final byObjectId = <String, ObjectPromotionPreview>{};
    final checkedChoices = _selectedChoices;
    if (checkedChoices.isNotEmpty) {
      try {
        final checkedPreviews = SpecDesignPromoter.previewPromotion(
          project: project,
          catalog: catalog,
          choices: checkedChoices,
          modelPreferences: prefs,
        );
        for (final p in checkedPreviews) {
          byObjectId[p.specObject.id] = p;
        }
      } on Object {
        // Ignore un état intermédiaire invalide le temps de l'édition.
      }
    }
    for (final entry in _drafts.entries) {
      final draft = entry.value;
      if (draft.checked ||
          draft.domainId == null ||
          draft.domainId!.isEmpty ||
          byObjectId.containsKey(entry.key)) {
        continue;
      }
      final probeChoice = ObjectPromotionChoice(
        objectId: entry.key,
        domainId: draft.domainId,
        contractType: draft.contractType,
        serviceId: draft.serviceId,
        applyServiceId: true,
        linkedRuleIds: Set<String>.unmodifiable(draft.linkedRuleIds),
        syncRulesToDomainInvariants: false,
        conflictResolution: draft.conflictResolution,
        autoBumpVersion: _autoBumpVersion,
      );
      try {
        final probePreviews = SpecDesignPromoter.previewPromotion(
          project: project,
          catalog: catalog,
          choices: <ObjectPromotionChoice>[...checkedChoices, probeChoice],
          modelPreferences: prefs,
        );
        final match = probePreviews
            .where((p) => p.specObject.id == entry.key)
            .firstOrNull;
        if (match != null) {
          byObjectId[entry.key] = match;
        }
      } on Object {
        // Ignore un état intermédiaire invalide.
      }
    }
    return byObjectId;
  }

  void _assignDomainToDraft(
    SpecForgeProject project,
    BusinessObjectSpec object,
    _RowDraft draft,
    String? nextDomainId,
  ) {
    draft.domainId = nextDomainId;
    draft.checked = nextDomainId != null;
    if (nextDomainId == null) {
      draft.serviceId = null;
      return;
    }
    final nextServices = _servicesForDomain(nextDomainId);
    final keepsService =
        draft.serviceId != null &&
        nextServices.any((s) => s.id == draft.serviceId);
    if (!keepsService) {
      final targetDomain = _domains
          .where((d) => d.id == nextDomainId)
          .firstOrNull;
      final existingEntry = targetDomain == null
          ? null
          : SpecDesignPromoter.findEntryForSpecObject(
              targetDomain.contracts,
              object,
              projectId: project.id,
            );
      draft.serviceId = _resolveInitialServiceId(
        domain: targetDomain,
        entryId: existingEntry?.id,
      );
    }
  }

  void _selectAllVisible(List<BusinessObjectSpec> visible) {
    setState(() {
      final fallbackDomainId =
          _batchDomainId ?? (_domains.length == 1 ? _domains.first.id : null);
      for (final obj in visible) {
        final draft = _drafts[obj.id];
        if (draft == null) continue;
        draft.checked = true;
        if (draft.domainId == null && fallbackDomainId != null) {
          draft.domainId = fallbackDomainId;
          if (_batchDomainId == fallbackDomainId && _batchServiceId != null) {
            draft.serviceId = _batchServiceId;
          }
        }
      }
      _errorMessage = null;
    });
  }

  void _clearAll() {
    setState(() {
      for (final draft in _drafts.values) {
        draft.checked = false;
      }
      _errorMessage = null;
    });
  }

  void _applyBatchDomain(
    SpecForgeProject project,
    List<BusinessObjectSpec> visible,
  ) {
    final domainId = _batchDomainId;
    if (domainId == null) return;
    final batchServices = _servicesForDomain(domainId);
    final resolvedServiceId =
        _batchServiceId != null &&
            batchServices.any((s) => s.id == _batchServiceId)
        ? _batchServiceId
        : null;
    setState(() {
      final anyChecked = visible.any((o) => _drafts[o.id]?.checked == true);
      for (final obj in visible) {
        final draft = _drafts[obj.id];
        if (draft == null) continue;
        if (!anyChecked || draft.checked) {
          _assignDomainToDraft(project, obj, draft, domainId);
          draft.serviceId = resolvedServiceId;
        }
      }
      _errorMessage = null;
    });
  }

  Future<void> _openCreateDomainDialog() async {
    final created = await _showQuickCreateDomainDialog(
      context,
      controller: widget.controller,
    );
    if (created == null || !mounted) return;
    setState(() {
      _batchDomainId = created.id;
      _batchServiceId = null;
      for (final draft in _drafts.values) {
        if (draft.checked && draft.domainId == null) {
          draft.domainId = created.id;
        }
      }
      _errorMessage = null;
    });
  }

  Future<void> _openCreateServiceDialog({
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required FunctionalDomain domain,
  }) async {
    final created = await _showQuickCreateServiceDialog(
      context,
      controller: widget.controller,
      domain: domain,
    );
    if (created == null || !mounted) return;
    setState(() {
      final draft = _drafts[object.id];
      if (draft != null) {
        if (draft.domainId != domain.id) {
          _assignDomainToDraft(project, object, draft, domain.id);
        }
        draft.serviceId = created.id;
        draft.checked = true;
      }
      _errorMessage = null;
    });
  }

  Future<void> _submit() async {
    if (_submitting) return;
    if (_hasCheckedWithoutDomain) {
      setState(() {
        _errorMessage =
            'Choisissez un domaine applicatif cible pour chaque objet coché (ou décochez-le).';
      });
      return;
    }
    final choices = _selectedChoices;
    if (choices.isEmpty) return;

    final ruleObjectIds = <String>{
      ..._dirtyRuleObjectIds,
      for (final choice in choices) choice.objectId,
    };
    final ruleIdsByObjectId = <String, Set<String>>{
      for (final objId in ruleObjectIds)
        if (_drafts[objId] != null)
          objId: Set<String>.from(_drafts[objId]!.linkedRuleIds),
    };

    setState(() {
      _submitting = true;
      _errorMessage = null;
    });
    final onSubmittingChanged = widget.onSubmittingChanged;
    onSubmittingChanged?.call(true);
    try {
      final result = await widget.controller.promoteBusinessObjectsToDesign(
        choices,
        ruleIdsByObjectId: ruleIdsByObjectId,
      );
      if (!mounted) return;
      _dirtyRuleObjectIds.clear();
      setState(() => _submitting = false);
      if (widget.onPromoted != null) {
        widget.onPromoted!(result);
      } else if (widget.isDialog) {
        Navigator.of(context).pop(result);
      }
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _errorMessage = switch (error) {
          FormatException(:final message) => message,
          StateError(:final message) => message,
          _ => '$error',
        };
      });
    } finally {
      onSubmittingChanged?.call(false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final project = _project;
        if (project == null) {
          return const SizedBox.shrink();
        }
        _syncDraftsWithProject(project);
        final theme = Theme.of(context);
        final colors = theme.colorScheme;
        final domains = _domains;
        final domainIds = {for (final d in domains) d.id};
        if (_batchDomainId != null && !domainIds.contains(_batchDomainId)) {
          _batchDomainId = null;
          _batchServiceId = null;
        } else if (_batchDomainId != null && _batchServiceId != null) {
          final validBatchServices = _servicesForDomain(_batchDomainId);
          if (!validBatchServices.any((s) => s.id == _batchServiceId)) {
            _batchServiceId = null;
          }
        }
        for (final draft in _drafts.values) {
          if (draft.domainId != null && !domainIds.contains(draft.domainId)) {
            draft.domainId = null;
            draft.serviceId = null;
          } else if (draft.domainId != null && draft.serviceId != null) {
            final validServices = _servicesForDomain(draft.domainId);
            if (!validServices.any((s) => s.id == draft.serviceId)) {
              draft.serviceId = null;
            }
          }
        }

        final visible = _filteredObjects(project);
        final activeObject = visible.isEmpty
            ? null
            : (visible.where((o) => o.id == _selectedObjectId).firstOrNull ??
                  visible.first);
        if (activeObject != null && _selectedObjectId != activeObject.id) {
          _selectedObjectId = activeObject.id;
        }

        final plannedDomains = _plannedDomainByObjectId;
        final previewsByObjectId = _computePreviews(project);
        final readyChoices = _selectedChoices;

        // Contrôle Gouvernance Glossaire avant promotion Spec -> Design.
        final govCatalog = widget.controller.glossaryGovernance;
        final promotionViolations = <GlossaryViolation>[];
        if (govCatalog.policy.enforceOnPromotion &&
            (govCatalog.activeRulesCount > 0 ||
                govCatalog.policy.syncWithModelDictionary)) {
          for (final choice in readyChoices) {
            final obj = project.businessObjects
                .where((o) => o.id == choice.objectId)
                .firstOrNull;
            if (obj == null) continue;
            final targetDom = domains
                .where((d) => d.id == choice.domainId)
                .firstOrNull;
            void checkId(
              String id,
              GlossaryModelingScope scope,
              GlossaryTargetKind kind,
              String loc, {
              BusinessAttributeType? attributeType,
            }) {
              if (id.trim().isEmpty) return;
              final res = widget.controller.checkGlossaryIdentifier(
                identifier: id,
                scope: scope,
                targetKind: kind,
                attributeType: attributeType,
                locationLabel: loc,
                domainId: targetDom?.id,
                domainName: targetDom?.name,
              );
              promotionViolations.addAll(res.violations);
            }

            if (obj.technicalName.trim().isNotEmpty) {
              checkId(
                obj.technicalName,
                GlossaryModelingScope.specBusinessObjects,
                GlossaryTargetKind.specBusinessObjectTechnicalName,
                obj.name.trim().isNotEmpty &&
                        GlossaryGovernanceAnalyzer.normalizeText(obj.name) !=
                            GlossaryGovernanceAnalyzer.normalizeText(
                              obj.technicalName,
                            )
                    ? '${obj.name} (${obj.technicalName})'
                    : obj.technicalName,
              );
            } else {
              checkId(
                obj.name,
                GlossaryModelingScope.specBusinessObjects,
                GlossaryTargetKind.specBusinessObjectName,
                obj.name,
              );
            }
            void walkAttrs(List<BusinessAttribute> attrs, String prefix) {
              for (final a in attrs) {
                final path = '$prefix.${a.name}';
                checkId(
                  a.name,
                  GlossaryModelingScope.specAttributes,
                  GlossaryTargetKind.specAttributeName,
                  path,
                  attributeType: a.type,
                );
                if (a.children.isNotEmpty) walkAttrs(a.children, path);
              }
            }

            walkAttrs(obj.attributes, obj.name);
          }
        }
        final blockingPromotionViolations = promotionViolations
            .where((v) => v.isBlocking)
            .toList();

        final canSubmit =
            !_submitting &&
            readyChoices.isNotEmpty &&
            !_hasCheckedWithoutDomain &&
            blockingPromotionViolations.isEmpty;

        final targetedDomainCount = readyChoices
            .map((c) => c.domainId)
            .whereType<String>()
            .toSet()
            .length;
        final diffBundles = _resolveDiffBundles(
          project,
          widget.controller.domainCatalog,
        );

        return Material(
          key: const ValueKey('promote-business-objects-view'),
          color: colors.surface,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildPageHeader(
                theme: theme,
                colors: colors,
                project: project,
                targetedDomainCount: targetedDomainCount,
                readyChoicesCount: readyChoices.length,
                canSubmit: canSubmit,
              ),
              if (promotionViolations.isNotEmpty)
                Container(
                  key: ValueKey(
                    blockingPromotionViolations.isNotEmpty
                        ? 'promote-glossary-blocking-banner'
                        : 'promote-glossary-warning-banner',
                  ),
                  margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color:
                        (blockingPromotionViolations.isNotEmpty
                                ? colors.errorContainer
                                : colors.tertiaryContainer)
                            .withValues(alpha: 0.6),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: blockingPromotionViolations.isNotEmpty
                          ? colors.error
                          : colors.tertiary,
                    ),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        blockingPromotionViolations.isNotEmpty
                            ? Icons.block_rounded
                            : Icons.warning_amber_rounded,
                        size: 18,
                        color: blockingPromotionViolations.isNotEmpty
                            ? colors.error
                            : colors.tertiary,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          blockingPromotionViolations.isNotEmpty
                              ? 'Promotion bloquée par la Gouvernance Glossaire : '
                                    '${blockingPromotionViolations.length} synonyme(s) toxique(s) détecté(s) '
                                    '(ex. « ${blockingPromotionViolations.first.identifier} » → « ${blockingPromotionViolations.first.suggestedReplacement} »).'
                              : 'Gouvernance Glossaire : ${promotionViolations.length} synonyme(s) toxique(s) détecté(s) '
                                    '(ex. « ${promotionViolations.first.identifier} » → « ${promotionViolations.first.suggestedReplacement} »).',
                          style: theme.textTheme.bodySmall,
                        ),
                      ),
                    ],
                  ),
                ),
              if (domains.isEmpty)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colors.secondaryContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: colors.onSecondaryContainer,
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'Aucun domaine applicatif n’existe encore dans ce workspace. '
                          'Cliquez sur « Nouveau domaine applicatif » pour en créer un avant la promotion.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSecondaryContainer,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (_errorMessage != null)
                Container(
                  margin: const EdgeInsets.fromLTRB(20, 10, 20, 0),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 9,
                  ),
                  decoration: BoxDecoration(
                    color: colors.errorContainer.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.error),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        Icons.error_outline_rounded,
                        size: 18,
                        color: colors.error,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _errorMessage!,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onErrorContainer,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (domains.isNotEmpty && project.businessObjects.isNotEmpty)
                _buildBatchBar(theme, colors, project, domains, visible),
              const Divider(height: 1),
              Expanded(
                child: project.businessObjects.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            spacing: 10,
                            children: [
                              Icon(
                                Icons.data_object_rounded,
                                size: 40,
                                color: colors.onSurfaceVariant,
                              ),
                              Text(
                                'Aucun objet métier dans la FEAT active.',
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              Text(
                                'Modélisez d’abord vos objets métier dans le Wizard de spécification avant de les promouvoir vers Design.',
                                textAlign: TextAlign.center,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                      )
                    : LayoutBuilder(
                        builder: (context, constraints) {
                          const dividerWidth = SpecSplitHandle.width;
                          const minMasterWidth = 260.0;
                          const minDetailWidth = 420.0;
                          final availableWidth =
                              (constraints.maxWidth - dividerWidth).clamp(
                                0.0,
                                double.infinity,
                              );
                          final masterWidth =
                              availableWidth <= minMasterWidth + minDetailWidth
                              ? (availableWidth * _masterPaneFraction).clamp(
                                  220.0,
                                  360.0,
                                )
                              : (availableWidth * _masterPaneFraction).clamp(
                                  minMasterWidth,
                                  (availableWidth - minDetailWidth).clamp(
                                    minMasterWidth,
                                    460.0,
                                  ),
                                );

                          return Row(
                            key: _splitRowKey,
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              SizedBox(
                                width: masterWidth,
                                child: _buildMasterPane(
                                  theme: theme,
                                  colors: colors,
                                  project: project,
                                  domains: domains,
                                  visible: visible,
                                  activeObjectId: activeObject?.id,
                                  previewsByObjectId: previewsByObjectId,
                                ),
                              ),
                              SpecSplitHandle(
                                key: const ValueKey(
                                  'promote-master-detail-split-handle',
                                ),
                                onDoubleTap: () =>
                                    setState(() => _masterPaneFraction = 0.28),
                                onHorizontalDragDown: (details) {
                                  final box =
                                      _splitRowKey.currentContext
                                              ?.findRenderObject()
                                          as RenderBox?;
                                  if (box != null) {
                                    final localX = box
                                        .globalToLocal(details.globalPosition)
                                        .dx;
                                    _masterDragOffset = (localX - masterWidth)
                                        .clamp(0.0, SpecSplitHandle.width);
                                  } else {
                                    _masterDragOffset =
                                        SpecSplitHandle.width / 2;
                                  }
                                },
                                onHorizontalDragUpdate: (details) {
                                  final box =
                                      _splitRowKey.currentContext
                                              ?.findRenderObject()
                                          as RenderBox?;
                                  if (box == null || availableWidth <= 0) {
                                    return;
                                  }
                                  final localX = box
                                      .globalToLocal(details.globalPosition)
                                      .dx;
                                  final nextWidth = localX - _masterDragOffset;
                                  final minFrac =
                                      availableWidth >
                                          minMasterWidth + minDetailWidth
                                      ? (minMasterWidth / availableWidth)
                                      : 0.22;
                                  final maxFrac =
                                      availableWidth >
                                          minMasterWidth + minDetailWidth
                                      ? ((availableWidth - minDetailWidth) /
                                                availableWidth)
                                            .clamp(minFrac, 0.48)
                                      : 0.45;
                                  setState(() {
                                    _masterPaneFraction =
                                        (nextWidth / availableWidth).clamp(
                                          minFrac,
                                          maxFrac,
                                        );
                                  });
                                },
                              ),
                              Expanded(
                                child: activeObject == null
                                    ? Center(
                                        child: Text(
                                          'Aucun objet métier ne correspond au filtre.',
                                          style: theme.textTheme.bodyMedium
                                              ?.copyWith(
                                                color: colors.onSurfaceVariant,
                                              ),
                                        ),
                                      )
                                    : _buildDetailPane(
                                        theme: theme,
                                        colors: colors,
                                        project: project,
                                        domains: domains,
                                        object: activeObject,
                                        plannedDomains: plannedDomains,
                                        preview:
                                            previewsByObjectId[activeObject.id],
                                        diffBundle:
                                            diffBundles[activeObject.id],
                                      ),
                              ),
                            ],
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildPageHeader({
    required ThemeData theme,
    required ColorScheme colors,
    required SpecForgeProject project,
    required int targetedDomainCount,
    required int readyChoicesCount,
    required bool canSubmit,
  }) {
    final subtitleParts = <String>[
      '$_checkedCount / ${project.businessObjects.length} objet(s) sélectionné(s)',
      if (targetedDomainCount > 0) '$targetedDomainCount domaine(s) ciblé(s)',
      '${project.businessRules.length} RG',
    ];
    return Container(
      padding: EdgeInsets.fromLTRB(
        widget.isDialog ? 16 : 20,
        widget.isDialog ? 10 : 14,
        widget.isDialog ? 16 : 20,
        widget.isDialog ? 10 : 12,
      ),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        border: Border(bottom: BorderSide(color: colors.outlineVariant)),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.rocket_launch_rounded,
                  color: colors.onPrimaryContainer,
                  size: 21,
                ),
              ),
              const SizedBox(width: 12),
              Flexible(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Promouvoir les objets métier',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${project.name} · ${subtitleParts.join(' · ')}',
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              FilterChip(
                key: const ValueKey('promote-dialog-auto-bump-toggle'),
                visualDensity: VisualDensity.compact,
                selected: _autoBumpVersion,
                label: const Text('Incrémenter SemVer auto'),
                tooltip:
                    'Incrémente automatiquement la version sémantique (Patch/Mineur/Majeur) des contrats mis à jour',
                onSelected: _submitting
                    ? null
                    : (value) => setState(() => _autoBumpVersion = value),
              ),
              OutlinedButton.icon(
                key: const ValueKey('promote-dialog-new-domain-btn'),
                onPressed: _submitting || !SpecForgePrismScope.of(context).canEdit
                    ? null
                    : _openCreateDomainDialog,
                icon: const Icon(Icons.add_rounded, size: 16),
                label: const Text('Nouveau domaine applicatif'),
              ),
              if (widget.isDialog && widget.onCancel != null)
                TextButton(
                  key: const ValueKey('promote-dialog-cancel-btn'),
                  onPressed: _submitting ? null : widget.onCancel,
                  child: const Text('Annuler'),
                ),
              FilledButton.icon(
                key: const ValueKey('promote-dialog-submit-btn'),
                onPressed: canSubmit && SpecForgePrismScope.of(context).canEdit
                    ? _submit
                    : null,
                icon: _submitting
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: CircularProgressIndicator(strokeWidth: 2),
                      )
                    : const Icon(Icons.publish_rounded, size: 17),
                label: Text(
                  readyChoicesCount == 0
                      ? 'Promouvoir'
                      : 'Promouvoir ($readyChoicesCount)',
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildBatchBar(
    ThemeData theme,
    ColorScheme colors,
    SpecForgeProject project,
    List<FunctionalDomain> domains,
    List<BusinessObjectSpec> visible,
  ) {
    final batchServices = _servicesForDomain(_batchDomainId);
    final batchServiceValue = _batchDomainId == null
        ? null
        : (batchServices.any((s) => s.id == _batchServiceId)
              ? _batchServiceId
              : null);
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: widget.isDialog ? 16 : 20,
        vertical: widget.isDialog ? 7 : 9,
      ),
      color: colors.surfaceContainerLowest,
      child: Wrap(
        spacing: 10,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            spacing: 6,
            children: [
              Icon(
                Icons.playlist_add_check_rounded,
                size: 18,
                color: colors.primary,
              ),
              Text(
                'Affectation groupée :',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          SizedBox(
            width: 220,
            child: InputDecorator(
              decoration: const InputDecoration(
                isDense: true,
                labelText: 'Domaine applicatif',
                border: OutlineInputBorder(),
                contentPadding: EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  key: const ValueKey('promote-dialog-batch-domain-dropdown'),
                  value: _batchDomainId,
                  isDense: true,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'Choisir un domaine applicatif…',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final domain in domains)
                      DropdownMenuItem<String?>(
                        value: domain.id,
                        child: Text(
                          domain.name,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: _submitting
                      ? null
                      : (value) => setState(() {
                          if (_batchDomainId != value) {
                            _batchDomainId = value;
                            _batchServiceId = null;
                          }
                        }),
                ),
              ),
            ),
          ),
          SizedBox(
            width: 230,
            child: InputDecorator(
              decoration: InputDecoration(
                isDense: true,
                labelText: 'Service / Système cible',
                enabled: _batchDomainId != null,
                border: const OutlineInputBorder(),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
              ),
              child: DropdownButtonHideUnderline(
                child: DropdownButton<String?>(
                  key: const ValueKey('promote-dialog-batch-service-dropdown'),
                  value: batchServiceValue,
                  isDense: true,
                  isExpanded: true,
                  items: [
                    const DropdownMenuItem<String?>(
                      value: null,
                      child: Text(
                        'Domaine applicatif global (partagé)',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                    for (final svc in batchServices)
                      DropdownMenuItem<String?>(
                        value: svc.id,
                        child: Text(
                          svc.isActive
                              ? '${svc.name} (${svc.kind.shortLabel})'
                              : '${svc.name} (${svc.kind.shortLabel}) [inactif]',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (_submitting || _batchDomainId == null)
                      ? null
                      : (value) => setState(() => _batchServiceId = value),
                ),
              ),
            ),
          ),
          FilledButton.tonal(
            key: const ValueKey('promote-dialog-batch-apply-btn'),
            onPressed: _batchDomainId == null || visible.isEmpty
                ? null
                : () => _applyBatchDomain(project, visible),
            child: Text(
              _checkedCount > 0 ? 'Appliquer aux cochés' : 'Appliquer à tous',
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterPane({
    required ThemeData theme,
    required ColorScheme colors,
    required SpecForgeProject project,
    required List<FunctionalDomain> domains,
    required List<BusinessObjectSpec> visible,
    required String? activeObjectId,
    required Map<String, ObjectPromotionPreview> previewsByObjectId,
  }) {
    return Container(
      color: colors.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 8,
              children: [
                TextField(
                  key: const ValueKey('promote-dialog-filter-field'),
                  controller: _filterCtrl,
                  onChanged: (value) => setState(() => _filterQuery = value),
                  style: theme.textTheme.bodySmall,
                  decoration: InputDecoration(
                    isDense: true,
                    hintText: 'Filtrer un objet métier…',
                    prefixIcon: const Icon(Icons.search_rounded, size: 16),
                    suffixIcon: _filterQuery.isNotEmpty
                        ? IconButton(
                            iconSize: 15,
                            onPressed: () {
                              _filterCtrl.clear();
                              setState(() => _filterQuery = '');
                            },
                            icon: const Icon(Icons.close_rounded),
                          )
                        : null,
                    border: const OutlineInputBorder(),
                    contentPadding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 8,
                    ),
                  ),
                ),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TextButton(
                      key: const ValueKey('promote-dialog-select-all-btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: visible.isEmpty
                          ? null
                          : () => _selectAllVisible(visible),
                      child: const Text('Tout cocher'),
                    ),
                    TextButton(
                      key: const ValueKey('promote-dialog-clear-all-btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                      ),
                      onPressed: _checkedCount == 0 ? null : _clearAll,
                      child: const Text('Tout décocher'),
                    ),
                    FilterChip(
                      key: const ValueKey('promote-filter-only-checked'),
                      visualDensity: VisualDensity.compact,
                      selected: _onlyCheckedFilter,
                      label: Text('Cochés ($_checkedCount)'),
                      onSelected: (v) =>
                          setState(() => _onlyCheckedFilter = v),
                    ),
                  ],
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: visible.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Aucun objet métier ne correspond au filtre.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    key: const ValueKey('promote-objects-master-list'),
                    padding: const EdgeInsets.all(10),
                    itemCount: visible.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) => _buildMasterListItem(
                      theme: theme,
                      colors: colors,
                      project: project,
                      domains: domains,
                      object: visible[index],
                      isSelected: visible[index].id == activeObjectId,
                      preview: previewsByObjectId[visible[index].id],
                    ),
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildMasterListItem({
    required ThemeData theme,
    required ColorScheme colors,
    required SpecForgeProject project,
    required List<FunctionalDomain> domains,
    required BusinessObjectSpec object,
    required bool isSelected,
    required ObjectPromotionPreview? preview,
  }) {
    final draft = _drafts[object.id]!;
    final selectedDomain = domains
        .where((d) => d.id == draft.domainId)
        .firstOrNull;
    final selectedService = draft.serviceId == null
        ? null
        : widget.controller.domainCatalog.serviceById(draft.serviceId);
    final missingDomain = draft.checked && selectedDomain == null;

    final borderColor = missingDomain
        ? colors.error
        : (isSelected
              ? colors.primary
              : (draft.checked
                    ? colors.primary.withValues(alpha: 0.45)
                    : colors.outlineVariant));
    final backgroundColor = isSelected
        ? colors.primaryContainer.withValues(alpha: 0.30)
        : (draft.checked
              ? colors.primaryContainer.withValues(alpha: 0.12)
              : colors.surfaceContainerLowest);

    final linkedRulesCount = draft.linkedRuleIds.length;
    String? compactDiffLabel;
    if (selectedDomain != null && preview != null) {
      if (preview.isNewEntry) {
        compactDiffLabel = 'Nouveau';
      } else if (preview.willSkip) {
        compactDiffLabel = 'Ignoré';
      } else if (preview.mergeResult != null && !preview.mergeResult!.hasChanges) {
        compactDiffLabel = 'À jour';
      } else if (preview.mergeResult != null) {
        final m = preview.mergeResult!;
        compactDiffLabel = 'Δ +${m.addedCount}/~${m.updatedCount}/-${m.removedCount}';
      }
    }

    return Material(
      color: Colors.transparent,
      child: InkWell(
        key: ValueKey('promote-row-${object.id}'),
        borderRadius: BorderRadius.circular(10),
        onTap: () => setState(() => _selectedObjectId = object.id),
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: backgroundColor,
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: borderColor,
              width: isSelected ? 1.6 : 1.0,
            ),
          ),
          child: Padding(
            padding: const EdgeInsets.fromLTRB(4, 8, 10, 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Checkbox(
                  key: ValueKey('promote-check-${object.id}'),
                  value: draft.checked,
                  visualDensity: VisualDensity.compact,
                  onChanged: _submitting
                      ? null
                      : (value) {
                          setState(() {
                            _selectedObjectId = object.id;
                            final nextChecked = value ?? false;
                            draft.checked = nextChecked;
                            if (nextChecked && draft.domainId == null) {
                              final fallback =
                                  _batchDomainId ??
                                  (domains.length == 1
                                      ? domains.first.id
                                      : null);
                              if (fallback != null) {
                                _assignDomainToDraft(
                                  project,
                                  object,
                                  draft,
                                  fallback,
                                );
                                if (_batchDomainId == fallback &&
                                    _batchServiceId != null) {
                                  draft.serviceId = _batchServiceId;
                                }
                              }
                            }
                            _errorMessage = null;
                          });
                        },
                ),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 4,
                    children: [
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              object.name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: isSelected
                                    ? FontWeight.w700
                                    : FontWeight.w600,
                              ),
                            ),
                          ),
                          const SizedBox(width: 4),
                          Text(
                            '${object.totalAttributeCount} attr.',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      Text(
                        '${object.technicalName} · ${object.aggregateRoot ? 'Agrégat' : 'Sous-objet'}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colors.onSurfaceVariant,
                          fontFamily: 'monospace',
                        ),
                      ),
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: [
                          if (missingDomain)
                            _CompactChip(
                              label: 'Domaine applicatif requis',
                              background: colors.errorContainer,
                              foreground: colors.onErrorContainer,
                            )
                          else if (selectedDomain != null)
                            _CompactChip(
                              label: selectedService == null
                                  ? selectedDomain.name
                                  : '${selectedDomain.name} · ${selectedService.name}',
                              background: colors.secondaryContainer,
                              foreground: colors.onSecondaryContainer,
                            ),
                          if (compactDiffLabel != null)
                            _CompactChip(
                              label: compactDiffLabel,
                              background: colors.surfaceContainerHighest,
                              foreground: colors.onSurfaceVariant,
                            ),
                          if (linkedRulesCount > 0)
                            _CompactChip(
                              label: '$linkedRulesCount RG',
                              background: colors.tertiaryContainer,
                              foreground: colors.onTertiaryContainer,
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildDetailPane({
    required ThemeData theme,
    required ColorScheme colors,
    required SpecForgeProject project,
    required List<FunctionalDomain> domains,
    required BusinessObjectSpec object,
    required Map<String, String?> plannedDomains,
    required ObjectPromotionPreview? preview,
    required ObjectMultiSourceDiffBundle? diffBundle,
  }) {
    final draft = _drafts[object.id]!;
    final selectedDomain = domains
        .where((d) => d.id == draft.domainId)
        .firstOrNull;
    final domainServices = _servicesForDomain(selectedDomain?.id);
    final existingEntry = selectedDomain == null
        ? null
        : SpecDesignPromoter.findEntryForSpecObject(
            selectedDomain.contracts,
            object,
            projectId: project.id,
          );
    final hasConflict = draft.checked && existingEntry != null;
    final missingDomain = draft.checked && selectedDomain == null;
    final externalRefCount =
        (draft.checked &&
            selectedDomain != null &&
            (!hasConflict ||
                draft.conflictResolution !=
                    PromotionConflictResolution.skipExisting))
        ? SpecDesignPromoter.countExternalReferencesForObject(
            project: project,
            catalog: widget.controller.domainCatalog,
            object: object,
            targetDomainId: selectedDomain.id,
            plannedDomainByObjectId: plannedDomains,
          )
        : 0;

    final statusPills = _buildStatusPills(
      colors: colors,
      draft: draft,
      selectedDomain: selectedDomain,
      preview: preview,
    );
    final canShowMergePreview =
        selectedDomain != null &&
        preview != null &&
        !preview.isNewEntry &&
        preview.mergeResult != null;
    final hasMultiSourceDiff = diffBundle != null && diffBundle.hasAnyReference;

    void openDiffDialog() {
      if (!hasMultiSourceDiff) return;
      unawaited(
        BusinessObjectDiffDialog.show(
          context,
          controller: widget.controller,
          project: project,
          object: object,
          initialBundle: diffBundle,
        ),
      );
    }

    return Column(
      key: ValueKey('promote-detail-pane-${object.id}'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // 1. En-tête épinglé de l'objet & statut de promotion
        Container(
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
          color: colors.surfaceContainerLow,
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 140),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                spacing: 6,
                children: [
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    alignment: WrapAlignment.spaceBetween,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Wrap(
                        spacing: 8,
                        runSpacing: 4,
                        crossAxisAlignment: WrapCrossAlignment.center,
                        children: [
                          Container(
                            width: 30,
                            height: 30,
                            decoration: BoxDecoration(
                              color: colors.secondaryContainer,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Icon(
                              object.aggregateRoot
                                  ? Icons.hub_rounded
                                  : Icons.data_object_rounded,
                              size: 16,
                              color: colors.onSecondaryContainer,
                            ),
                          ),
                          Text(
                            object.name,
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            object.technicalName,
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: colors.onSurfaceVariant,
                              fontFamily: 'monospace',
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 7,
                              vertical: 2,
                            ),
                            decoration: BoxDecoration(
                              color: colors.surfaceContainerHighest,
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              object.aggregateRoot ? 'Agrégat' : 'Sous-objet',
                              style: theme.textTheme.labelSmall,
                            ),
                          ),
                          Text(
                            '${object.totalAttributeCount} attribut(s)'
                            '${object.relations.isEmpty ? '' : ' · ${object.relations.length} relation(s)'}'
                            '${object.lifecycleStates.isEmpty ? '' : ' · ${object.lifecycleStates.length} états'}',
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                      if (hasMultiSourceDiff || canShowMergePreview)
                        Wrap(
                          spacing: 4,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            if (hasMultiSourceDiff)
                              TextButton.icon(
                                key: ValueKey('promote-open-diff-${object.id}'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: openDiffDialog,
                                icon: const Icon(
                                  Icons.difference_outlined,
                                  size: 16,
                                ),
                                label: const Text('Comparer'),
                              ),
                            if (canShowMergePreview)
                              TextButton.icon(
                                key: ValueKey('promote-preview-${object.id}'),
                                style: TextButton.styleFrom(
                                  visualDensity: VisualDensity.compact,
                                ),
                                onPressed: () => _showMergePreviewDialog(
                                  context,
                                  preview: preview,
                                ),
                                icon: const Icon(
                                  Icons.compare_arrows_rounded,
                                  size: 16,
                                ),
                                label: const Text('Aperçu du merge'),
                              ),
                          ],
                        ),
                    ],
                  ),
                  if (object.description.trim().isNotEmpty)
                    Text(
                      object.description,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  if (statusPills.isNotEmpty)
                    Wrap(spacing: 6, runSpacing: 6, children: statusPills),
                  if (externalRefCount > 0)
                    Row(
                      children: [
                        Icon(
                          Icons.swap_horiz_rounded,
                          size: 16,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            '$externalRefCount référence(s) hors domaine applicatif convertie(s) en identifiant scalaire',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        ),

        // 2. Onglets du panneau droit : Promotion & RG | Détail de l'objet | Exemples JSON
        Material(
          color: colors.surfaceContainerLow,
          child: TabBar(
            controller: _detailTabController,
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            tabs: [
              Tab(
                key: const ValueKey('promote-tab-promotion'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Icon(Icons.rocket_launch_outlined, size: 16),
                    Text(
                      draft.linkedRuleIds.isEmpty
                          ? 'Promotion & Règles'
                          : 'Promotion & Règles (${draft.linkedRuleIds.length} RG)',
                    ),
                  ],
                ),
              ),
              Tab(
                key: const ValueKey('promote-tab-object-detail'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    const Icon(Icons.account_tree_outlined, size: 16),
                    Text(
                      'Détail de l’objet (${object.totalAttributeCount})',
                    ),
                  ],
                ),
              ),
              const Tab(
                key: ValueKey('promote-tab-object-examples'),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(Icons.data_object_rounded, size: 16),
                    Text('Exemples JSON'),
                  ],
                ),
              ),
            ],
          ),
        ),

        // 3. Contenu de l'onglet actif
        Expanded(
          child: TabBarView(
            controller: _detailTabController,
            children: [
              SingleChildScrollView(
                key: ValueKey('promote-config-scroll-${object.id}'),
                padding: const EdgeInsets.all(18),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 14,
                  children: [
                    // Destination Design : Domaine, Service & Type DSL + Conflit
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLowest,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(
                          color: missingDomain
                              ? colors.error
                              : colors.outlineVariant,
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        spacing: 12,
                        children: [
                Text(
                  'Cible Design & Contrat',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Expanded(
                      flex: 3,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Domaine applicatif cible',
                          errorText: missingDomain
                              ? 'Domaine applicatif requis'
                              : null,
                          border: const OutlineInputBorder(),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            key: ValueKey('promote-domain-${object.id}'),
                            value: draft.domainId,
                            isDense: true,
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text('— Aucun domaine applicatif —'),
                              ),
                              for (final domain in domains)
                                DropdownMenuItem<String?>(
                                  value: domain.id,
                                  child: Text(
                                    domain.isActive
                                        ? domain.name
                                        : '${domain.name} (inactif)',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _submitting
                                ? null
                                : (nextDomainId) {
                                    setState(() {
                                      _assignDomainToDraft(
                                        project,
                                        object,
                                        draft,
                                        nextDomainId,
                                      );
                                      _errorMessage = null;
                                    });
                                  },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: InputDecorator(
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Type DSL',
                          border: const OutlineInputBorder(),
                          prefixIconConstraints: const BoxConstraints(
                            minWidth: 24,
                            minHeight: 24,
                          ),
                          prefixIcon: Padding(
                            padding: const EdgeInsets.only(left: 8, right: 4),
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: contractTypeColor(draft.contractType),
                                shape: BoxShape.circle,
                              ),
                              child: const SizedBox(width: 8, height: 8),
                            ),
                          ),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String>(
                            key: ValueKey('promote-type-${object.id}'),
                            value: draft.contractType,
                            isDense: true,
                            isExpanded: true,
                            items: [
                              for (final type in DomainContracts.types)
                                DropdownMenuItem<String>(
                                  value: type,
                                  child: Text(
                                    type,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: _submitting
                                ? null
                                : (value) {
                                    if (value == null) return;
                                    setState(() => draft.contractType = value);
                                  },
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Row(
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    Expanded(
                      child: InputDecorator(
                        decoration: InputDecoration(
                          isDense: true,
                          labelText: 'Service / Système cible',
                          enabled: selectedDomain != null,
                          border: const OutlineInputBorder(),
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                        ),
                        child: DropdownButtonHideUnderline(
                          child: DropdownButton<String?>(
                            key: ValueKey('promote-service-${object.id}'),
                            value: selectedDomain == null
                                ? null
                                : (domainServices.any(
                                        (s) => s.id == draft.serviceId,
                                      )
                                      ? draft.serviceId
                                      : null),
                            isDense: true,
                            isExpanded: true,
                            items: [
                              const DropdownMenuItem<String?>(
                                value: null,
                                child: Text(
                                  'Domaine applicatif global (partagé)',
                                ),
                              ),
                              for (final svc in domainServices)
                                DropdownMenuItem<String?>(
                                  value: svc.id,
                                  child: Text(
                                    svc.isActive
                                        ? '${svc.name} (${svc.kind.shortLabel})'
                                        : '${svc.name} (${svc.kind.shortLabel}) [inactif]',
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                            ],
                            onChanged: (_submitting || selectedDomain == null)
                                ? null
                                : (nextServiceId) {
                                    setState(() {
                                      draft.serviceId = nextServiceId;
                                    });
                                  },
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 10),
                    OutlinedButton.icon(
                      key: ValueKey('promote-new-service-${object.id}'),
                      onPressed: (_submitting ||
                              selectedDomain == null ||
                              !SpecForgePrismScope.of(context).canEdit)
                          ? null
                          : () => _openCreateServiceDialog(
                              project: project,
                              object: object,
                              domain: selectedDomain,
                            ),
                      icon: const Icon(Icons.add_rounded, size: 16),
                      label: const Text('Nouveau service'),
                    ),
                  ],
                ),
                if (hasConflict && selectedDomain != null) ...[
                  const Divider(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        size: 16,
                        color: colors.tertiary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          'Déjà présent dans « ${selectedDomain.name} » (${existingEntry.path})',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.tertiary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                  SegmentedButton<PromotionConflictResolution>(
                    key: ValueKey('promote-conflict-${object.id}'),
                    style: const ButtonStyle(
                      visualDensity: VisualDensity.compact,
                    ),
                    segments: [
                      for (final option in PromotionConflictResolution.values)
                        ButtonSegment<PromotionConflictResolution>(
                          value: option,
                          label: Text(option.label),
                        ),
                    ],
                    selected: <PromotionConflictResolution>{
                      draft.conflictResolution,
                    },
                    onSelectionChanged: _submitting
                        ? null
                        : (selection) {
                            setState(() {
                              draft.conflictResolution = selection.first;
                            });
                          },
                  ),
                ],
              ],
            ),
          ),

                    // Règles de gestion (RG) associées à l'objet
                    _buildBusinessRulesSection(
                      theme: theme,
                      colors: colors,
                      project: project,
                      object: object,
                      draft: draft,
                    ),
                  ],
                ),
              ),
              KeyedSubtree(
                key: ValueKey('promote-object-detail-tab-${object.id}'),
                child: BusinessObjectReadOnlyDetailView(
                  project: project,
                  object: object,
                  controller: widget.controller,
                  diffBundle: diffBundle,
                  onOpenDiffDialog: hasMultiSourceDiff ? openDiffDialog : null,
                ),
              ),
              KeyedSubtree(
                key: ValueKey('promote-object-examples-tab-${object.id}'),
                child: BusinessObjectReadOnlyExamplesView(
                  project: project,
                  object: object,
                  controller: widget.controller,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }

  List<Widget> _buildStatusPills({
    required ColorScheme colors,
    required _RowDraft draft,
    required FunctionalDomain? selectedDomain,
    required ObjectPromotionPreview? preview,
  }) {
    final objectId = preview?.specObject.id;
    final statusPills = <Widget>[];
    if (selectedDomain == null || preview == null || objectId == null) {
      return statusPills;
    }
    final isDark = colors.brightness == Brightness.dark;
    if (preview.isNewEntry) {
      statusPills.add(
        _PromoteStatusPill(
          key: ValueKey('promote-status-$objectId'),
          label: 'Nouveau contrat',
          icon: Icons.fiber_new_rounded,
          backgroundColor: Colors.blue.withValues(alpha: isDark ? 0.22 : 0.12),
          foregroundColor: isDark
              ? Colors.lightBlue.shade200
              : Colors.blue.shade800,
          borderColor: Colors.blue.withValues(alpha: isDark ? 0.48 : 0.34),
        ),
      );
      return statusPills;
    }

    final mergeResult = preview.mergeResult;
    if (preview.willSkip || mergeResult == null) {
      statusPills.add(
        _PromoteStatusPill(
          key: ValueKey('promote-status-$objectId'),
          label: 'Ignoré',
          icon: Icons.block_rounded,
          backgroundColor: colors.surfaceContainerHighest,
          foregroundColor: colors.onSurfaceVariant,
          borderColor: colors.outlineVariant,
        ),
      );
    } else if (!mergeResult.hasChanges) {
      statusPills.add(
        _PromoteStatusPill(
          key: ValueKey('promote-status-$objectId'),
          label: 'À jour avec Design',
          icon: Icons.check_circle_outline_rounded,
          backgroundColor: Colors.green.withValues(alpha: isDark ? 0.20 : 0.11),
          foregroundColor: isDark
              ? Colors.green.shade200
              : Colors.green.shade800,
          borderColor: Colors.green.withValues(alpha: isDark ? 0.46 : 0.32),
        ),
      );
      if (mergeResult.preservedValueObjectIds.isNotEmpty &&
          draft.conflictResolution == PromotionConflictResolution.smartMerge) {
        statusPills.add(
          _PromoteStatusPill(
            key: ValueKey('promote-vo-preserved-$objectId'),
            label:
                '${mergeResult.preservedValueObjectIds.length} VO préservé(s)',
            icon: Icons.diamond_outlined,
            backgroundColor: Colors.teal.withValues(
              alpha: isDark ? 0.22 : 0.12,
            ),
            foregroundColor: isDark
                ? Colors.teal.shade200
                : Colors.teal.shade800,
            borderColor: Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35),
          ),
        );
      }
    } else {
      statusPills.add(
        _PromoteStatusPill(
          key: ValueKey('promote-status-$objectId'),
          label:
              'Δ +${mergeResult.addedCount} / ~${mergeResult.updatedCount} / -${mergeResult.removedCount}',
          icon: Icons.merge_type_rounded,
          backgroundColor: Colors.orange.withValues(
            alpha: isDark ? 0.22 : 0.13,
          ),
          foregroundColor: isDark
              ? Colors.amber.shade200
              : Colors.orange.shade900,
          borderColor: Colors.orange.withValues(alpha: isDark ? 0.50 : 0.36),
        ),
      );
      if (mergeResult.preservedValueObjectIds.isNotEmpty &&
          draft.conflictResolution == PromotionConflictResolution.smartMerge) {
        statusPills.add(
          _PromoteStatusPill(
            key: ValueKey('promote-vo-preserved-$objectId'),
            label:
                '${mergeResult.preservedValueObjectIds.length} VO préservé(s)',
            icon: Icons.diamond_outlined,
            backgroundColor: Colors.teal.withValues(
              alpha: isDark ? 0.22 : 0.12,
            ),
            foregroundColor: isDark
                ? Colors.teal.shade200
                : Colors.teal.shade800,
            borderColor: Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35),
          ),
        );
      }
      if (mergeResult.conflictCount > 0) {
        statusPills.add(
          _PromoteStatusPill(
            key: ValueKey('promote-conflicts-pill-$objectId'),
            label: '${mergeResult.conflictCount} conflit(s)',
            icon: Icons.warning_amber_rounded,
            backgroundColor: Colors.amber.withValues(
              alpha: isDark ? 0.24 : 0.16,
            ),
            foregroundColor: isDark
                ? Colors.amber.shade200
                : Colors.amber.shade900,
            borderColor: Colors.amber.withValues(alpha: isDark ? 0.55 : 0.42),
          ),
        );
      }
    }
    if (_autoBumpVersion &&
        !preview.willSkip &&
        preview.suggestedVersion != preview.currentVersion) {
      statusPills.add(
        _PromoteStatusPill(
          key: ValueKey('promote-semver-pill-$objectId'),
          label: 'v${preview.currentVersion} → v${preview.suggestedVersion}',
          icon: Icons.auto_fix_high_rounded,
          backgroundColor: colors.secondaryContainer,
          foregroundColor: colors.onSecondaryContainer,
          borderColor: colors.secondary.withValues(alpha: 0.35),
        ),
      );
    }
    return statusPills;
  }

  Widget _buildBusinessRulesSection({
    required ThemeData theme,
    required ColorScheme colors,
    required SpecForgeProject project,
    required BusinessObjectSpec object,
    required _RowDraft draft,
  }) {
    final allRules = project.businessRules;
    final rgQuery = _rgFilterQuery.trim().toLowerCase();
    final filteredRules = allRules.where((rule) {
      final isLinked = draft.linkedRuleIds.contains(rule.id);
      if (_rgOnlyLinked && !isLinked) return false;
      if (rgQuery.isEmpty) return true;
      return rule.code.toLowerCase().contains(rgQuery) ||
          rule.title.toLowerCase().contains(rgQuery) ||
          rule.description.toLowerCase().contains(rgQuery) ||
          rule.condition.toLowerCase().contains(rgQuery);
    }).toList();

    final isDomainLayerEligible = HexagonalDomainLayerSpec.isEligibleType(
      draft.contractType,
    );

    return Container(
      key: ValueKey('promote-rg-section-${object.id}'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 10,
        children: [
          Row(
            children: [
              Icon(Icons.gavel_rounded, size: 18, color: colors.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Règles de gestion (RG) associées (${draft.linkedRuleIds.length} / ${allRules.length})',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (allRules.isNotEmpty) ...[
                TextButton(
                  key: ValueKey('promote-rg-link-all-${object.id}'),
                  onPressed: _submitting
                      ? null
                      : () => setState(() {
                          for (final r in filteredRules) {
                            draft.linkedRuleIds.add(r.id);
                          }
                          _dirtyRuleObjectIds.add(object.id);
                        }),
                  child: const Text('Tout lier'),
                ),
                TextButton(
                  key: ValueKey('promote-rg-unlink-all-${object.id}'),
                  onPressed: (_submitting || draft.linkedRuleIds.isEmpty)
                      ? null
                      : () => setState(() {
                          for (final r in filteredRules) {
                            draft.linkedRuleIds.remove(r.id);
                          }
                          _dirtyRuleObjectIds.add(object.id);
                        }),
                  child: const Text('Tout délier'),
                ),
              ],
            ],
          ),
          Text(
            isDomainLayerEligible
                ? 'Met à jour les objets cibles de chaque RG dans la Spec, l’empreinte Design (ruleFingerprints) et les invariants de la couche Domain.'
                : 'Met à jour les objets cibles de chaque RG dans la Spec et l’empreinte Design (ruleFingerprints).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          if (allRules.isEmpty)
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                'Aucune règle de gestion définie dans la Spec.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            )
          else ...[
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                SizedBox(
                  width: 240,
                  child: TextField(
                    key: ValueKey('promote-rg-filter-${object.id}'),
                    controller: _rgFilterCtrl,
                    onChanged: (value) =>
                        setState(() => _rgFilterQuery = value),
                    style: theme.textTheme.bodySmall,
                    decoration: InputDecoration(
                      isDense: true,
                      hintText: 'Filtrer une RG (code, titre)…',
                      prefixIcon: const Icon(Icons.search_rounded, size: 16),
                      suffixIcon: _rgFilterQuery.isNotEmpty
                          ? IconButton(
                              iconSize: 15,
                              onPressed: () {
                                _rgFilterCtrl.clear();
                                setState(() => _rgFilterQuery = '');
                              },
                              icon: const Icon(Icons.close_rounded),
                            )
                          : null,
                      border: const OutlineInputBorder(),
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 8,
                      ),
                    ),
                  ),
                ),
                FilterChip(
                  key: ValueKey('promote-rg-only-linked-${object.id}'),
                  visualDensity: VisualDensity.compact,
                  selected: _rgOnlyLinked,
                  label: const Text('Associées uniquement'),
                  onSelected: (value) => setState(() => _rgOnlyLinked = value),
                ),
              ],
            ),
            if (filteredRules.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 8),
                child: Text(
                  'Aucune règle de gestion ne correspond à ce filtre.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              )
            else
              Column(
                spacing: 6,
                children: [
                  for (final rule in filteredRules)
                    _buildRuleItem(
                      theme: theme,
                      colors: colors,
                      object: object,
                      draft: draft,
                      rule: rule,
                    ),
                ],
              ),
          ],
        ],
      ),
    );
  }

  Widget _buildRuleItem({
    required ThemeData theme,
    required ColorScheme colors,
    required BusinessObjectSpec object,
    required _RowDraft draft,
    required BusinessRuleSpec rule,
  }) {
    final isLinked = draft.linkedRuleIds.contains(rule.id);
    final isExplicitInSpec =
        SpecDesignPromoter.isRuleExplicitlyLinkedToSpecObject(rule, object);
    final isSuggested =
        !isExplicitInSpec &&
        SpecDesignPromoter.isRuleLinkedToSpecObject(rule, object);

    final summaryParts = <String>[
      if (rule.trigger.trim().isNotEmpty) 'Quand ${rule.trigger.trim()}',
      if (rule.condition.trim().isNotEmpty) 'Si ${rule.condition.trim()}',
      if (rule.effect.trim().isNotEmpty) 'Alors ${rule.effect.trim()}',
    ];
    final summary = summaryParts.isNotEmpty
        ? summaryParts.join(' · ')
        : rule.description.trim();

    return Material(
      color: isLinked
          ? colors.primaryContainer.withValues(alpha: 0.14)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: isLinked
              ? colors.primary.withValues(alpha: 0.45)
              : colors.outlineVariant,
        ),
      ),
      clipBehavior: Clip.antiAlias,
      child: CheckboxListTile(
        key: ValueKey('promote-rg-check-${object.id}-${rule.id}'),
        value: isLinked,
        dense: true,
        controlAffinity: ListTileControlAffinity.leading,
        contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
        onChanged: _submitting
            ? null
            : (checked) {
                setState(() {
                  if (checked ?? false) {
                    draft.linkedRuleIds.add(rule.id);
                  } else {
                    draft.linkedRuleIds.remove(rule.id);
                  }
                  _dirtyRuleObjectIds.add(object.id);
                });
              },
        title: Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            if (rule.code.trim().isNotEmpty)
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                decoration: BoxDecoration(
                  color: colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  rule.code.trim(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'monospace',
                    fontWeight: FontWeight.w700,
                    color: colors.onSecondaryContainer,
                  ),
                ),
              ),
            Text(
              rule.title,
              style: theme.textTheme.bodyMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            _CompactChip(
              label: rule.category.label,
              background: colors.surfaceContainerHighest,
              foreground: colors.onSurfaceVariant,
            ),
            _CompactChip(
              label: rule.priority.label,
              background: colors.surfaceContainerHighest,
              foreground: colors.onSurfaceVariant,
            ),
            if (!rule.active)
              _CompactChip(
                label: 'Inactive',
                background: colors.errorContainer,
                foreground: colors.onErrorContainer,
              ),
            if (isSuggested)
              _CompactChip(
                label: 'Détectée',
                background: colors.tertiaryContainer,
                foreground: colors.onTertiaryContainer,
              ),
          ],
        ),
        subtitle: summary.isEmpty
            ? null
            : Padding(
                padding: const EdgeInsets.only(top: 2),
                child: Text(
                  summary,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ),
      ),
    );
  }
}

class _CompactChip extends StatelessWidget {
  const _CompactChip({
    required this.label,
    required this.background,
    required this.foreground,
  });

  final String label;
  final Color background;
  final Color foreground;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        label,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          color: foreground,
          fontSize: 10.5,
          fontWeight: FontWeight.w600,
          height: 1.15,
        ),
      ),
    );
  }
}

Future<Microservice?> _showQuickCreateServiceDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required FunctionalDomain domain,
}) => showDialog<Microservice>(
  context: context,
  builder: (_) =>
      _QuickCreateServiceDialog(controller: controller, domain: domain),
);

class _QuickCreateServiceDialog extends StatefulWidget {
  const _QuickCreateServiceDialog({
    required this.controller,
    required this.domain,
  });

  final SpecForgeController controller;
  final FunctionalDomain domain;

  @override
  State<_QuickCreateServiceDialog> createState() =>
      _QuickCreateServiceDialogState();
}

class _QuickCreateServiceDialogState extends State<_QuickCreateServiceDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _vendorCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  DomainSystemKind _kind = DomainSystemKind.microservice;
  bool _codeEditedManually = false;
  String? _saveError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _vendorCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  static String _slugify(String raw) {
    final lower = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return lower.length > 64 ? lower.substring(0, 64) : lower;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('promote-quick-create-service-dialog'),
      title: Text('Nouveau service · ${widget.domain.name}'),
      content: SizedBox(
        width: 460,
        child: Form(
          key: _formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  key: const ValueKey('promote-new-service-name-field'),
                  controller: _nameCtrl,
                  autofocus: true,
                  decoration: const InputDecoration(
                    labelText: 'Nom du service / système',
                    hintText: 'Service Facturation',
                  ),
                  onChanged: (value) {
                    if (!_codeEditedManually) {
                      _codeCtrl.text = _slugify(value);
                    }
                  },
                  validator: (value) => (value?.trim().length ?? 0) < 2
                      ? 'Nom requis (2 caractères minimum).'
                      : null,
                ),
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('promote-new-service-code-field'),
                  controller: _codeCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Code technique',
                    hintText: 'service-facturation',
                    helperText: 'kebab-case, 2 à 64 caractères',
                  ),
                  onChanged: (_) => _codeEditedManually = true,
                  validator: (value) {
                    final trimmed = value?.trim() ?? '';
                    if (trimmed.length < 2 ||
                        trimmed.length > 64 ||
                        !_kebabDomainCodePattern.hasMatch(trimmed)) {
                      return 'Code attendu en kebab-case (2 à 64 caractères).';
                    }
                    if (widget.controller.domainCatalog.microservices.any(
                      (s) =>
                          s.domainId == widget.domain.id &&
                          s.serviceCode == trimmed,
                    )) {
                      return 'Ce code de service existe déjà dans ce domaine.';
                    }
                    return null;
                  },
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<DomainSystemKind>(
                  key: const ValueKey('promote-new-service-kind-dropdown'),
                  initialValue: _kind,
                  decoration: const InputDecoration(
                    labelText: 'Catégorie',
                  ),
                  items: [
                    for (final kind in DomainSystemKind.values)
                      if (kind.isBackend)
                        DropdownMenuItem<DomainSystemKind>(
                          value: kind,
                          child: Text(kind.label),
                        ),
                  ],
                  onChanged: (value) {
                    if (value != null) setState(() => _kind = value);
                  },
                ),
                if (_kind.isOffTheShelf) ...[
                  const SizedBox(height: 10),
                  TextFormField(
                    key: const ValueKey('promote-new-service-vendor-field'),
                    controller: _vendorCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Fournisseur / éditeur (optionnel)',
                    ),
                  ),
                ],
                const SizedBox(height: 10),
                TextFormField(
                  key: const ValueKey('promote-new-service-desc-field'),
                  controller: _descCtrl,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Responsabilité / description (optionnel)',
                  ),
                ),
                if (_saveError != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _saveError!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('promote-new-service-save-btn'),
          onPressed: () async {
            if (!_formKey.currentState!.validate()) return;
            try {
              final created = await widget.controller.createDomainSystemService(
                domainId: widget.domain.id,
                serviceCode: _codeCtrl.text.trim(),
                name: _nameCtrl.text.trim(),
                kind: _kind,
                vendor: _vendorCtrl.text.trim(),
                description: _descCtrl.text.trim(),
              );
              if (context.mounted) {
                Navigator.pop(context, created);
              }
            } on Object catch (e) {
              if (mounted) {
                setState(() => _saveError = '$e');
              }
            }
          },
          child: const Text('Créer'),
        ),
      ],
    );
  }
}

Future<FunctionalDomain?> _showQuickCreateDomainDialog(
  BuildContext context, {
  required SpecForgeController controller,
}) => showDialog<FunctionalDomain>(
  context: context,
  builder: (_) => _QuickCreateDomainDialog(controller: controller),
);

class _QuickCreateDomainDialog extends StatefulWidget {
  const _QuickCreateDomainDialog({required this.controller});

  final SpecForgeController controller;

  @override
  State<_QuickCreateDomainDialog> createState() =>
      _QuickCreateDomainDialogState();
}

class _QuickCreateDomainDialogState extends State<_QuickCreateDomainDialog> {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  bool _codeEditedManually = false;
  String? _saveError;

  @override
  void dispose() {
    _nameCtrl.dispose();
    _codeCtrl.dispose();
    _descCtrl.dispose();
    super.dispose();
  }

  static String _slugify(String raw) {
    final lower = raw
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àâä]'), 'a')
        .replaceAll(RegExp(r'[éèêë]'), 'e')
        .replaceAll(RegExp(r'[îï]'), 'i')
        .replaceAll(RegExp(r'[ôö]'), 'o')
        .replaceAll(RegExp(r'[ùûü]'), 'u')
        .replaceAll('ç', 'c')
        .replaceAll(RegExp(r'[^a-z0-9]+'), '-')
        .replaceAll(RegExp(r'^-+|-+$'), '');
    return lower.length > 64 ? lower.substring(0, 64) : lower;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      key: const ValueKey('promote-quick-create-domain-dialog'),
      title: const Text('Nouveau domaine applicatif'),
      content: SizedBox(
        width: double.maxFinite,
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              TextFormField(
                key: const ValueKey('promote-new-domain-name-field'),
                controller: _nameCtrl,
                autofocus: true,
                decoration: const InputDecoration(
                  labelText: 'Nom du domaine applicatif',
                  hintText: 'Facturation',
                ),
                onChanged: (value) {
                  if (!_codeEditedManually) {
                    _codeCtrl.text = _slugify(value);
                  }
                },
                validator: (value) => (value?.trim().length ?? 0) < 2
                    ? 'Nom requis (2 caractères minimum).'
                    : null,
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey('promote-new-domain-code-field'),
                controller: _codeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Code canonique',
                  hintText: 'facturation',
                  helperText: 'kebab-case, 2 à 64 caractères',
                ),
                onChanged: (_) => _codeEditedManually = true,
                validator: (value) {
                  final trimmed = value?.trim() ?? '';
                  if (trimmed.length < 2 ||
                      trimmed.length > 64 ||
                      !_kebabDomainCodePattern.hasMatch(trimmed)) {
                    return 'Code attendu en kebab-case (2 à 64 caractères).';
                  }
                  if (widget.controller.domainCatalog.domains.any(
                    (d) => d.domainCode == trimmed,
                  )) {
                    return 'Ce code de domaine applicatif existe déjà.';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 10),
              TextFormField(
                key: const ValueKey('promote-new-domain-desc-field'),
                controller: _descCtrl,
                maxLines: 2,
                decoration: const InputDecoration(
                  labelText: 'Description métier (optionnel)',
                ),
              ),
              if (_saveError != null)
                Padding(
                  padding: const EdgeInsets.only(top: 8),
                  child: Text(
                    _saveError!,
                    style: TextStyle(
                      color: Theme.of(context).colorScheme.error,
                    ),
                  ),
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
          key: const ValueKey('promote-new-domain-save-btn'),
          onPressed: () async {
            if (!_formKey.currentState!.validate()) return;
            try {
              final domain = await widget.controller.createFunctionalDomain(
                domainCode: _codeCtrl.text.trim(),
                name: _nameCtrl.text.trim(),
                description: _descCtrl.text.trim(),
              );
              if (context.mounted) {
                Navigator.pop(context, domain);
              }
            } on Object catch (e) {
              if (mounted) {
                setState(() => _saveError = '$e');
              }
            }
          },
          child: const Text('Créer'),
        ),
      ],
    );
  }
}

class _PromoteStatusPill extends StatelessWidget {
  const _PromoteStatusPill({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.borderColor,
    this.icon,
    super.key,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final Color borderColor;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        spacing: 4,
        children: [
          if (icon != null) Icon(icon, size: 13, color: foregroundColor),
          Text(
            label,
            style: TextStyle(
              color: foregroundColor,
              fontSize: 11,
              fontWeight: FontWeight.w600,
              height: 1.15,
            ),
          ),
        ],
      ),
    );
  }
}

Future<void> _showMergePreviewDialog(
  BuildContext context, {
  required ObjectPromotionPreview preview,
}) => showDialog<void>(
  context: context,
  builder: (_) => _MergePreviewDialog(preview: preview),
);

class _MergePreviewDialog extends StatelessWidget {
  const _MergePreviewDialog({required this.preview});

  final ObjectPromotionPreview preview;

  static ({Color bg, Color fg, Color border, IconData icon}) _paletteForKind(
    AttributeMergeKind kind,
    ColorScheme colors,
  ) {
    final isDark = colors.brightness == Brightness.dark;
    return switch (kind) {
      AttributeMergeKind.addedFromSpec => (
        bg: Colors.green.withValues(alpha: isDark ? 0.22 : 0.12),
        fg: isDark ? Colors.green.shade200 : Colors.green.shade800,
        border: Colors.green.withValues(alpha: isDark ? 0.50 : 0.35),
        icon: Icons.add_circle_outline_rounded,
      ),
      AttributeMergeKind.updatedFromSpec => (
        bg: Colors.orange.withValues(alpha: isDark ? 0.22 : 0.13),
        fg: isDark ? Colors.amber.shade200 : Colors.orange.shade900,
        border: Colors.orange.withValues(alpha: isDark ? 0.50 : 0.36),
        icon: Icons.sync_rounded,
      ),
      AttributeMergeKind.preservedDesignValueObject => (
        bg: Colors.teal.withValues(alpha: isDark ? 0.22 : 0.12),
        fg: isDark ? Colors.teal.shade200 : Colors.teal.shade800,
        border: Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35),
        icon: Icons.diamond_outlined,
      ),
      AttributeMergeKind.preservedDesignOnly => (
        bg: Colors.indigo.withValues(alpha: isDark ? 0.22 : 0.11),
        fg: isDark ? Colors.indigo.shade200 : Colors.indigo.shade800,
        border: Colors.indigo.withValues(alpha: isDark ? 0.48 : 0.34),
        icon: Icons.shield_outlined,
      ),
      AttributeMergeKind.removedFromSpec => (
        bg: Colors.red.withValues(alpha: isDark ? 0.22 : 0.11),
        fg: isDark ? Colors.red.shade200 : Colors.red.shade800,
        border: Colors.red.withValues(alpha: isDark ? 0.52 : 0.36),
        icon: Icons.remove_circle_outline_rounded,
      ),
      AttributeMergeKind.conflictKeptDesign => (
        bg: Colors.amber.withValues(alpha: isDark ? 0.24 : 0.16),
        fg: isDark ? Colors.amber.shade200 : Colors.amber.shade900,
        border: Colors.amber.withValues(alpha: isDark ? 0.55 : 0.42),
        icon: Icons.warning_amber_rounded,
      ),
    };
  }

  @override
  Widget build(BuildContext context) {
    final screen = MediaQuery.sizeOf(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = colors.brightness == Brightness.dark;
    final mergeResult = preview.mergeResult!;

    return AlertDialog(
      key: const ValueKey('promote-merge-preview-dialog'),
      insetPadding: const EdgeInsets.all(20),
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.compare_arrows_rounded, color: colors.primary),
              Text(
                'Aperçu du merge — ${preview.specObject.name}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              _PromoteStatusPill(
                key: const ValueKey('merge-preview-version-badge'),
                label:
                    'v${preview.currentVersion} → v${preview.suggestedVersion}',
                icon: Icons.tag_rounded,
                backgroundColor: colors.secondaryContainer,
                foregroundColor: colors.onSecondaryContainer,
                borderColor: colors.secondary.withValues(alpha: 0.35),
              ),
            ],
          ),
          Text(
            'Domaine applicatif « ${preview.targetDomainName} »'
            '${preview.existingEntryPath != null ? ' · ${preview.existingEntryPath}' : ''}'
            ' · Stratégie : ${preview.choice.conflictResolution.label}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: double.maxFinite,
        height: (screen.height * 0.65).clamp(320.0, 560.0),
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 12,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: [
                  _PromoteStatusPill(
                    label: '+${mergeResult.addedCount} ajouté(s)',
                    backgroundColor: Colors.green.withValues(
                      alpha: isDark ? 0.22 : 0.12,
                    ),
                    foregroundColor: isDark
                        ? Colors.green.shade200
                        : Colors.green.shade800,
                    borderColor: Colors.green.withValues(
                      alpha: isDark ? 0.50 : 0.35,
                    ),
                  ),
                  _PromoteStatusPill(
                    label: '~${mergeResult.updatedCount} mis à jour',
                    backgroundColor: Colors.orange.withValues(
                      alpha: isDark ? 0.22 : 0.13,
                    ),
                    foregroundColor: isDark
                        ? Colors.amber.shade200
                        : Colors.orange.shade900,
                    borderColor: Colors.orange.withValues(
                      alpha: isDark ? 0.50 : 0.36,
                    ),
                  ),
                  _PromoteStatusPill(
                    label: '-${mergeResult.removedCount} retiré(s)',
                    backgroundColor: Colors.red.withValues(
                      alpha: isDark ? 0.22 : 0.11,
                    ),
                    foregroundColor: isDark
                        ? Colors.red.shade200
                        : Colors.red.shade800,
                    borderColor: Colors.red.withValues(
                      alpha: isDark ? 0.52 : 0.36,
                    ),
                  ),
                  if (mergeResult.preservedValueObjectIds.isNotEmpty)
                    _PromoteStatusPill(
                      label:
                          '${mergeResult.preservedValueObjectIds.length} VO préservé(s)',
                      icon: Icons.diamond_outlined,
                      backgroundColor: Colors.teal.withValues(
                        alpha: isDark ? 0.22 : 0.12,
                      ),
                      foregroundColor: isDark
                          ? Colors.teal.shade200
                          : Colors.teal.shade800,
                      borderColor: Colors.teal.withValues(
                        alpha: isDark ? 0.50 : 0.35,
                      ),
                    ),
                  if (mergeResult.preservedDesignOnlyCount > 0)
                    _PromoteStatusPill(
                      label:
                          '${mergeResult.preservedDesignOnlyCount} attribut(s) Design conservé(s)',
                      icon: Icons.shield_outlined,
                      backgroundColor: Colors.indigo.withValues(
                        alpha: isDark ? 0.22 : 0.11,
                      ),
                      foregroundColor: isDark
                          ? Colors.indigo.shade200
                          : Colors.indigo.shade800,
                      borderColor: Colors.indigo.withValues(
                        alpha: isDark ? 0.48 : 0.34,
                      ),
                    ),
                  if (mergeResult.conflictCount > 0)
                    _PromoteStatusPill(
                      label: '${mergeResult.conflictCount} conflit(s)',
                      icon: Icons.warning_amber_rounded,
                      backgroundColor: Colors.amber.withValues(
                        alpha: isDark ? 0.24 : 0.16,
                      ),
                      foregroundColor: isDark
                          ? Colors.amber.shade200
                          : Colors.amber.shade900,
                      borderColor: Colors.amber.withValues(
                        alpha: isDark ? 0.55 : 0.42,
                      ),
                    ),
                ],
              ),
              if (mergeResult.warnings.isNotEmpty)
                Container(
                  key: const ValueKey('merge-preview-warnings'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: Colors.amber.withValues(alpha: isDark ? 0.18 : 0.12),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: Colors.amber.withValues(
                        alpha: isDark ? 0.48 : 0.38,
                      ),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      Row(
                        spacing: 6,
                        children: [
                          Icon(
                            Icons.warning_amber_rounded,
                            size: 16,
                            color: isDark
                                ? Colors.amber.shade200
                                : Colors.amber.shade900,
                          ),
                          Text(
                            'Avertissements (${mergeResult.warnings.length})',
                            style: theme.textTheme.labelLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                      for (final warning in mergeResult.warnings)
                        Text(warning, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
              if (mergeResult.decisions.isEmpty)
                Container(
                  padding: const EdgeInsets.all(16),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Text(
                    'Aucune différence d’attribut détectée : le contrat Design est aligné avec la Spec.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                )
              else
                Container(
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      for (var i = 0; i < mergeResult.decisions.length; i++) ...[
                        if (i > 0)
                          Divider(
                            height: 1,
                            color: colors.outlineVariant.withValues(
                              alpha: 0.55,
                            ),
                          ),
                        Builder(
                          builder: (_) {
                            final d = mergeResult.decisions[i];
                            final palette = _paletteForKind(d.kind, colors);
                            return Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 9,
                              ),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 4,
                                children: [
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 4,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      _PromoteStatusPill(
                                        label: d.kind.label,
                                        icon: palette.icon,
                                        backgroundColor: palette.bg,
                                        foregroundColor: palette.fg,
                                        borderColor: palette.border,
                                      ),
                                      Text(
                                        d.attributePath,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                      if (d.preservedValueObjectId != null &&
                                          d.preservedValueObjectId!
                                              .trim()
                                              .isNotEmpty)
                                        _PromoteStatusPill(
                                          label:
                                              'VO : ${d.preservedValueObjectId}',
                                          icon: Icons.diamond_outlined,
                                          backgroundColor:
                                              colors.surfaceContainerHighest,
                                          foregroundColor: colors.onSurface,
                                          borderColor: colors.outlineVariant,
                                        ),
                                    ],
                                  ),
                                  Text(
                                    d.summary,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                      ],
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          key: const ValueKey('merge-preview-close-btn'),
          onPressed: () => Navigator.pop(context),
          child: const Text('Fermer'),
        ),
      ],
    );
  }
}


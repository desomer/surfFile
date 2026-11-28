/// Vue d'atelier Data Studio SQLite `super_backend` et d'édition des politiques
/// de collections ([DataStudioView]).
///
/// Offre une interface Desktop réactive en trois volets :
/// 1. Volet gauche : liste des collections de l'overlay (`project.overlay.collections`),
///    ajout d'une collection personnalisée, compteurs temps réel, badges de politiques
///    (`softDelete`, `optimisticVersion`, `strictSchema`, `isOrphaned`) et dialogue
///    de réglage rapide d'une [BackendCollectionConfig].
/// 2. Volet central : barre de recherche (`q` ou filtre `champ=valeur`), puce
///    d'inclusion des lignes supprimées logiquement, rafraîchissement, amorçage
///    de seeds (+5) et liste scrollable des entités avec inspection en un clic.
/// 3. Volet droit : éditeur JSON monospace pré-rempli, bannière de validation
///    JSON Schema Draft 2020-12 en direct ([JsonSchemaPayloadValidator]) et
///    opérations SCRUD complètes (**Créer**, **Enregistrer (PATCH)**, **Supprimer**).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_backend/super_backend.dart';

import '../../models/backend_domain_project.dart';
import '../../models/backend_overlay_config.dart';
import '../../models/domain_design_spec.dart';
import '../../models/json_value_utils.dart';
import '../../services/runtime/provisioned_backend_service.dart';
import '../../services/validation/json_schema_payload_validator.dart';

const JsonEncoder _prettyJsonEncoder = JsonEncoder.withIndent('  ');

final RegExp _collectionNameCheck = RegExp(r'^[a-zA-Z0-9_-]{1,64}$');

/// Signature optionnelle d'amorçage d'une collection persistante.
typedef CollectionSeedCallback =
    Future<void> Function(
      String collectionName, {
      required int count,
      required bool clearExisting,
    });

/// Atelier interactif d'exploration des données SQLite `super_backend`, de
/// validation JSON Schema Draft 2020-12 en direct et de configuration des
/// politiques de persistance par collection.
class DataStudioView extends StatefulWidget {
  /// Crée la vue Data Studio pour [project] et [backendService].
  const DataStudioView({
    required this.project,
    required this.backendService,
    this.initialSelectedCollectionId,
    this.onUpdateCollectionConfig,
    this.onSeedCollection,
    this.onDataMutated,
    super.key,
  });

  /// Projet de domaine courant (couche Design + overlay Backend).
  final BackendDomainProject project;

  /// Service d'exécution SCRUD provisionné au-dessus de SQLite / mémoire.
  final ProvisionedBackendService backendService;

  /// Identifiant ou nom de la collection sélectionnée initialement.
  final String? initialSelectedCollectionId;

  /// Callback déclenché lors de la modification ou de l'ajout d'une [BackendCollectionConfig].
  final ValueChanged<BackendCollectionConfig>? onUpdateCollectionConfig;

  /// Callback optionnel déléguant la génération de seeds au contrôleur parent.
  final CollectionSeedCallback? onSeedCollection;

  /// Callback notifiant le contrôleur parent après toute mutation de données.
  final VoidCallback? onDataMutated;

  @override
  State<DataStudioView> createState() => _DataStudioViewState();
}

class _DataStudioViewState extends State<DataStudioView> {
  late final TextEditingController _searchController;
  late final TextEditingController _jsonController;
  late JsonSchemaPayloadValidator _validator;

  String? _selectedCollectionId;
  String? _selectedEntityId;
  bool _isCreatingNew = true;
  bool _includeSoftDeleted = false;
  bool _loading = false;
  bool _mutating = false;
  bool _editorTouched = false;

  Map<String, int> _rowCounts = const <String, int>{};
  List<Map<String, Object?>> _entities = const <Map<String, Object?>>[];
  int _totalEntities = 0;

  String? _jsonSyntaxError;
  PayloadValidationResult _liveValidation = PayloadValidationResult.valid;
  String? _operationError;
  String? _operationNotice;

  List<BackendCollectionConfig> get _collections =>
      widget.project.overlay.collections;

  BackendCollectionConfig? get _selectedCollection {
    final id = _selectedCollectionId;
    if (id == null) return _collections.firstOrNull;
    for (final col in _collections) {
      if (col.id == id || col.collectionName == id) return col;
    }
    return _collections.firstOrNull;
  }

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _jsonController = TextEditingController();
    _validator = JsonSchemaPayloadValidator.fromDesignSpec(
      widget.project.designSpec,
    );
    _syncBackendConfiguration();
    _selectedCollectionId = _resolveInitialCollectionId();
    _prefillSampleForCurrentCollection(seedIndex: 1);
    _jsonController.addListener(_onJsonTextChanged);
    unawaited(_refreshAll(autoSelectFirstIfUntouched: true));
  }

  @override
  void didUpdateWidget(covariant DataStudioView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final specChanged = oldWidget.project.designSpec != widget.project.designSpec;
    final overlayChanged = oldWidget.project.overlay != widget.project.overlay;
    final serviceChanged = oldWidget.backendService != widget.backendService;
    final initialChanged =
        oldWidget.initialSelectedCollectionId !=
        widget.initialSelectedCollectionId;

    if (specChanged) {
      _validator = JsonSchemaPayloadValidator.fromDesignSpec(
        widget.project.designSpec,
      );
    }
    if (specChanged || overlayChanged || serviceChanged) {
      _syncBackendConfiguration();
    }

    if (initialChanged && widget.initialSelectedCollectionId != null) {
      final matched = _findCollectionInProject(
        widget.initialSelectedCollectionId!,
      );
      if (matched != null && matched.id != _selectedCollectionId) {
        _selectedCollectionId = matched.id;
        _selectedEntityId = null;
        _isCreatingNew = true;
        _editorTouched = false;
        _prefillSampleForCurrentCollection(seedIndex: 1);
        unawaited(_refreshAll(autoSelectFirstIfUntouched: true));
        return;
      }
    }

    final current = _selectedCollection;
    if (current == null) {
      _selectedCollectionId = null;
    } else if (_selectedCollectionId != current.id) {
      _selectedCollectionId = current.id;
    }

    if (specChanged || overlayChanged || serviceChanged) {
      _recomputeLiveValidation();
      unawaited(_refreshAll(autoSelectFirstIfUntouched: false));
    }
  }

  @override
  void dispose() {
    _jsonController.removeListener(_onJsonTextChanged);
    _searchController.dispose();
    _jsonController.dispose();
    super.dispose();
  }

  void _syncBackendConfiguration() {
    if (widget.backendService.designSpec != widget.project.designSpec ||
        widget.backendService.overlay != widget.project.overlay) {
      widget.backendService.updateConfiguration(
        designSpec: widget.project.designSpec,
        overlay: widget.project.overlay,
      );
    }
  }

  String? _resolveInitialCollectionId() {
    final initial = widget.initialSelectedCollectionId?.trim();
    if (initial != null && initial.isNotEmpty) {
      final found = _findCollectionInProject(initial);
      if (found != null) return found.id;
    }
    return _collections.firstOrNull?.id;
  }

  BackendCollectionConfig? _findCollectionInProject(String idOrName) {
    final needle = idOrName.trim().toLowerCase();
    for (final col in _collections) {
      if (col.id.toLowerCase() == needle ||
          col.collectionName.toLowerCase() == needle ||
          col.contractEntryId?.toLowerCase() == needle) {
        return col;
      }
    }
    return null;
  }

  ImportedContractEntry? _contractFor(BackendCollectionConfig? col) {
    if (col == null) return null;
    return widget.backendService.contractForCollection(col);
  }

  void _onJsonTextChanged() {
    if (!mounted) return;
    setState(() {
      _editorTouched = true;
      _recomputeLiveValidationInternal();
    });
  }

  void _recomputeLiveValidation() {
    if (!mounted) return;
    setState(_recomputeLiveValidationInternal);
  }

  void _recomputeLiveValidationInternal() {
    final raw = _jsonController.text.trim();
    if (raw.isEmpty) {
      _jsonSyntaxError = 'Le document JSON ne peut pas être vide.';
      _liveValidation = PayloadValidationResult.valid;
      return;
    }
    Object? decoded;
    try {
      decoded = jsonDecode(raw);
    } on FormatException catch (e) {
      _jsonSyntaxError = 'Syntaxe JSON invalide : ${e.message}';
      _liveValidation = PayloadValidationResult.valid;
      return;
    }
    if (decoded is! Map) {
      _jsonSyntaxError =
          'Une entité doit être un objet JSON `{ ... }` à la racine.';
      _liveValidation = PayloadValidationResult.valid;
      return;
    }

    _jsonSyntaxError = null;
    final col = _selectedCollection;
    final contract = _contractFor(col);
    if (col == null || contract == null || contract.jsonSchema.isEmpty) {
      _liveValidation = PayloadValidationResult.valid;
      return;
    }

    final systemFields = <String>{
      ...JsonSchemaPayloadValidator.defaultSystemFields,
      col.keyField,
      col.versionField,
      col.softDeleteField,
    };
    _liveValidation = _validator.validate(
      decoded,
      contract.jsonSchema,
      allowSystemFields: true,
      systemFields: systemFields,
    );
  }

  Map<String, Object?> _buildSampleEntityMap(
    BackendCollectionConfig col, {
    required int seedIndex,
  }) {
    final contract = _contractFor(col);
    final existingIds = <String>{
      for (final item in _entities) _extractEntityId(item, col),
    };
    var candidateIndex = seedIndex < 1 ? 1 : seedIndex;
    for (var attempt = 0; attempt < 200; attempt++) {
      final sample = contract != null
          ? Map<String, Object?>.of(
              widget.backendService.generateSampleEntity(
                contract,
                index: candidateIndex,
              ),
            )
          : <String, Object?>{
              col.keyField:
                  '00000000-0000-4000-8000-'
                  '${candidateIndex.toRadixString(16).padLeft(12, '0')}',
              'label': '${col.label} #$candidateIndex',
              if (col.concurrencyMode ==
                  BackendConcurrencyMode.optimisticVersion)
                col.versionField: 1,
            };
      final sampleId = _extractEntityId(sample, col);
      if (sampleId.isEmpty || !existingIds.contains(sampleId)) {
        return sample;
      }
      candidateIndex++;
    }
    return <String, Object?>{col.keyField: ''};
  }

  void _prefillSampleForCurrentCollection({int? seedIndex}) {
    final col = _selectedCollection;
    if (col == null) {
      _setJsonEditorText('{\n  "id": ""\n}', markTouched: false);
      return;
    }
    final nextIndex = seedIndex ?? (_totalEntities + 1);
    final sample = _buildSampleEntityMap(col, seedIndex: nextIndex);
    _setJsonEditorText(_prettyJsonEncoder.convert(sample), markTouched: false);
  }

  void _setJsonEditorText(String text, {required bool markTouched}) {
    _jsonController.removeListener(_onJsonTextChanged);
    _jsonController.text = text;
    _editorTouched = markTouched;
    _recomputeLiveValidationInternal();
    _jsonController.addListener(_onJsonTextChanged);
  }

  String _extractEntityId(
    Map<String, Object?> entity,
    BackendCollectionConfig col,
  ) {
    final primary = entity[col.keyField];
    if (primary != null && '$primary'.trim().isNotEmpty) {
      return '$primary'.trim();
    }
    final fallback = entity['id'];
    if (fallback != null && '$fallback'.trim().isNotEmpty) {
      return '$fallback'.trim();
    }
    return '';
  }

  ScrudSearchRequest _buildSearchRequest(String rawSearch) {
    final trimmed = rawSearch.trim();
    if (trimmed.isEmpty) {
      return ScrudSearchRequest(
        pagination: const ScrudPagination(pageSize: 200),
      );
    }
    if (trimmed.contains('=') && !trimmed.startsWith('=')) {
      final eqIdx = trimmed.indexOf('=');
      final rawKey = trimmed.substring(0, eqIdx).trim();
      final rawVal = trimmed.substring(eqIdx + 1).trim();
      if (rawKey.isNotEmpty && rawVal.isNotEmpty) {
        try {
          return ScrudSearchRequest.fromParameters(<String, Object?>{
            'size': 200,
            rawKey: rawVal,
          });
        } on SuperBackendException {
          // Replie sur une recherche plein texte `q`.
        }
      }
    }
    return ScrudSearchRequest(
      pagination: const ScrudPagination(pageSize: 200),
      query: trimmed,
    );
  }

  Future<void> _refreshAll({required bool autoSelectFirstIfUntouched}) async {
    if (!mounted) return;
    setState(() => _loading = true);
    try {
      final counts = await widget.backendService.collectionRowCounts(
        includeSoftDeleted: _includeSoftDeleted,
      );
      final col = _selectedCollection;
      var items = const <Map<String, Object?>>[];
      var total = 0;

      if (col != null && col.enabled) {
        final result = await widget.backendService.search(
          col.collectionName,
          request: _buildSearchRequest(_searchController.text),
          includeSoftDeleted: _includeSoftDeleted,
        );
        items = result.items;
        total = result.total;
      }

      if (!mounted) return;
      setState(() {
        _rowCounts = counts;
        _entities = items;
        _totalEntities = total;

        if (col != null) {
          if (_selectedEntityId != null) {
            final refreshed = items
                .where((e) => _extractEntityId(e, col) == _selectedEntityId)
                .firstOrNull;
            if (refreshed != null && !_editorTouched) {
              _setJsonEditorText(
                _prettyJsonEncoder.convert(refreshed),
                markTouched: false,
              );
            } else if (refreshed == null) {
              _selectedEntityId = null;
              _isCreatingNew = true;
              if (!_editorTouched) {
                _prefillSampleForCurrentCollection(seedIndex: total + 1);
              }
            }
          } else if (autoSelectFirstIfUntouched &&
              !_editorTouched &&
              items.isNotEmpty) {
            final first = items.first;
            _selectedEntityId = _extractEntityId(first, col);
            _isCreatingNew = false;
            _setJsonEditorText(
              _prettyJsonEncoder.convert(first),
              markTouched: false,
            );
          } else if (!_editorTouched && _isCreatingNew) {
            _prefillSampleForCurrentCollection(seedIndex: total + 1);
          }
        }
      });
    } on SuperBackendException catch (e) {
      if (!mounted) return;
      setState(() => _operationError = e.message);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() => _operationError = '$e');
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  void _selectCollection(BackendCollectionConfig col) {
    if (_selectedCollectionId == col.id) return;
    setState(() {
      _selectedCollectionId = col.id;
      _selectedEntityId = null;
      _isCreatingNew = true;
      _operationError = null;
      _operationNotice = null;
      _prefillSampleForCurrentCollection(seedIndex: 1);
    });
    unawaited(_refreshAll(autoSelectFirstIfUntouched: true));
  }

  void _selectEntity(Map<String, Object?> entity, BackendCollectionConfig col) {
    final id = _extractEntityId(entity, col);
    setState(() {
      _selectedEntityId = id.isEmpty ? null : id;
      _isCreatingNew = false;
      _operationError = null;
      _operationNotice = null;
      _setJsonEditorText(
        _prettyJsonEncoder.convert(entity),
        markTouched: false,
      );
    });
  }

  void _startNewEntity() {
    final col = _selectedCollection;
    if (col == null) return;
    setState(() {
      _selectedEntityId = null;
      _isCreatingNew = true;
      _operationError = null;
      _operationNotice =
          'Modèle d’entité pré-rempli pour « ${col.collectionName} ».';
      _prefillSampleForCurrentCollection(seedIndex: _totalEntities + 1);
    });
  }

  void _showSnack(String message, {bool isError = false}) {
    if (!mounted) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final scheme = Theme.of(context).colorScheme;
    messenger
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(message),
          backgroundColor: isError ? scheme.error : null,
          behavior: SnackBarBehavior.floating,
          duration: Duration(seconds: isError ? 5 : 3),
        ),
      );
  }

  Map<String, Object?> _decodeEditorObject() {
    final raw = _jsonController.text.trim();
    if (raw.isEmpty) {
      throw const FormatException('Le contenu JSON est vide.');
    }
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      throw const FormatException(
        'La racine du document doit être un objet JSON `{ ... }`.',
      );
    }
    return freezeJsonMap(decoded);
  }

  String _formatValidationException(PayloadValidationException error) {
    if (error.result.violations.isEmpty) {
      return error.message;
    }
    final lines = <String>[
      'Validation JSON Schema refusée (${error.result.violations.length} violation(s)) :',
      for (final v in error.result.violations)
        '• ${v.path} [${v.rule}] : ${v.message}',
    ];
    return lines.join('\n');
  }

  void _handleBackendError(Object error) {
    String message;
    if (error is PayloadValidationException) {
      message = _formatValidationException(error);
    } else if (error is OptimisticConcurrencyException) {
      message =
          'Conflit de concurrence optimiste (HTTP 409) sur « ${error.collection}/${error.entityId} » : '
          'version envoyée ${error.expectedVersion}, version actuelle ${error.actualVersion}. '
          'Rafraîchissez l’entité avant d’enregistrer.';
    } else if (error is ImmutableCollectionArchiveException) {
      message =
          'Suppression bloquée (HTTP 409) : la collection « ${error.collection} » '
          'est en politique d’archivage immuable.';
    } else if (error is SuperBackendException) {
      message = '${error.message} (${error.code})';
    } else if (error is FormatException) {
      message = 'Format JSON invalide : ${error.message}';
    } else {
      message = '$error';
    }
    if (!mounted) return;
    setState(() {
      _operationError = message;
      _operationNotice = null;
    });
    _showSnack(message.split('\n').first, isError: true);
  }

  Future<void> _handleSeedCollection() async {
    final col = _selectedCollection;
    if (col == null || _mutating) return;
    setState(() {
      _mutating = true;
      _operationError = null;
      _operationNotice = null;
    });
    try {
      if (widget.onSeedCollection != null) {
        await widget.onSeedCollection!(
          col.collectionName,
          count: 5,
          clearExisting: false,
        );
      } else {
        await widget.backendService.seedCollection(
          col.collectionName,
          count: 5,
          clearExisting: false,
        );
      }
      widget.onDataMutated?.call();
      await _refreshAll(autoSelectFirstIfUntouched: true);
      if (!mounted) return;
      const msg = '5 entités de seed générées avec succès.';
      setState(() => _operationNotice = msg);
      _showSnack(msg);
    } on Object catch (e) {
      _handleBackendError(e);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _handleCreateEntity() async {
    final col = _selectedCollection;
    if (col == null || _mutating) return;
    setState(() {
      _mutating = true;
      _operationError = null;
      _operationNotice = null;
    });
    try {
      final payload = _decodeEditorObject();
      final created = await widget.backendService.create(
        col.collectionName,
        payload,
      );
      final createdId = _extractEntityId(created, col);
      widget.onDataMutated?.call();
      if (!mounted) return;
      setState(() {
        _selectedEntityId = createdId.isEmpty ? null : createdId;
        _isCreatingNew = false;
        _operationNotice = 'Entité « $createdId » créée avec succès.';
        _setJsonEditorText(
          _prettyJsonEncoder.convert(created),
          markTouched: false,
        );
      });
      await _refreshAll(autoSelectFirstIfUntouched: false);
      _showSnack('Entité « $createdId » créée.');
    } on Object catch (e) {
      _handleBackendError(e);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _handleSavePatchEntity() async {
    final col = _selectedCollection;
    if (col == null || _mutating) return;
    setState(() {
      _mutating = true;
      _operationError = null;
      _operationNotice = null;
    });
    try {
      final payload = _decodeEditorObject();
      final targetId = _selectedEntityId ?? _extractEntityId(payload, col);
      if (targetId.isEmpty) {
        throw const FormatException(
          'Sélectionnez une entité existante ou renseignez son identifiant pour appliquer un PATCH.',
        );
      }
      final updated = await widget.backendService.update(
        col.collectionName,
        targetId,
        payload,
        merge: true,
      );
      widget.onDataMutated?.call();
      if (!mounted) return;
      setState(() {
        _selectedEntityId = targetId;
        _isCreatingNew = false;
        _operationNotice = 'Entité « $targetId » mise à jour (PATCH).';
        _setJsonEditorText(
          _prettyJsonEncoder.convert(updated),
          markTouched: false,
        );
      });
      await _refreshAll(autoSelectFirstIfUntouched: false);
      _showSnack('Entité « $targetId » enregistrée.');
    } on Object catch (e) {
      _handleBackendError(e);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  Future<void> _handleDeleteEntity() async {
    final col = _selectedCollection;
    if (col == null || _mutating) return;
    final targetId = _selectedEntityId;
    if (targetId == null || targetId.isEmpty) {
      _handleBackendError(
        const FormatException('Aucune entité sélectionnée à supprimer.'),
      );
      return;
    }
    setState(() {
      _mutating = true;
      _operationError = null;
      _operationNotice = null;
    });
    try {
      await widget.backendService.delete(col.collectionName, targetId);
      widget.onDataMutated?.call();
      final isSoft = col.deletionMode == BackendDeletionMode.softDelete;
      if (!mounted) return;
      setState(() {
        if (!isSoft || !_includeSoftDeleted) {
          _selectedEntityId = null;
          _isCreatingNew = true;
          _editorTouched = false;
        }
        _operationNotice = isSoft
            ? 'Entité « $targetId » marquée supprimée (soft-delete).'
            : 'Entité « $targetId » supprimée physiquement.';
      });
      await _refreshAll(autoSelectFirstIfUntouched: false);
      if (mounted && _selectedEntityId == null) {
        setState(() {
          _prefillSampleForCurrentCollection(seedIndex: _totalEntities + 1);
        });
      }
      _showSnack(
        isSoft
            ? 'Suppression logique appliquée sur « $targetId ».'
            : 'Entité « $targetId » supprimée.',
      );
    } on Object catch (e) {
      _handleBackendError(e);
    } finally {
      if (mounted) setState(() => _mutating = false);
    }
  }

  void _applyUpdatedCollectionLocally(BackendCollectionConfig updated) {
    final currentOverlay = widget.backendService.overlay;
    final nextList = <BackendCollectionConfig>[];
    var replaced = false;
    for (final existing in currentOverlay.collections) {
      if (existing.id == updated.id) {
        nextList.add(updated);
        replaced = true;
      } else {
        nextList.add(existing);
      }
    }
    if (!replaced) {
      nextList.add(updated);
    }
    widget.backendService.updateConfiguration(
      overlay: currentOverlay.copyWith(collections: nextList),
    );
    widget.onUpdateCollectionConfig?.call(updated);
  }

  Future<void> _showCollectionPolicyDialog(BackendCollectionConfig col) async {
    var enabled = col.enabled;
    var strictSchema = col.strictSchemaValidation;
    var deletionMode = col.deletionMode;
    var concurrencyMode = col.concurrencyMode;

    final updated = await showDialog<BackendCollectionConfig>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text('Politique — ${col.label} (${col.collectionName})'),
          content: SizedBox(
            width: 440,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SwitchListTile(
                    key: const ValueKey('policy-enabled-switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Collection active'),
                    subtitle: const Text(
                      'Autorise les requêtes SCRUD sur cette collection.',
                    ),
                    value: enabled,
                    onChanged: (v) => setDialogState(() => enabled = v),
                  ),
                  SwitchListTile(
                    key: const ValueKey('policy-strict-schema-switch'),
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Validation stricte JSON Schema'),
                    subtitle: const Text(
                      'Valide chaque écriture contre le contrat Draft 2020-12.',
                    ),
                    value: strictSchema,
                    onChanged: (v) => setDialogState(() => strictSchema = v),
                  ),
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Politique de suppression',
                      border: OutlineInputBorder(),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<BackendDeletionMode>(
                        key: const ValueKey('policy-deletion-dropdown'),
                        value: deletionMode,
                        isExpanded: true,
                        isDense: true,
                        items: <DropdownMenuItem<BackendDeletionMode>>[
                          for (final mode in BackendDeletionMode.values)
                            DropdownMenuItem<BackendDeletionMode>(
                              value: mode,
                              child: Text(mode.label),
                            ),
                        ],
                        onChanged: (next) {
                          if (next != null) {
                            setDialogState(() => deletionMode = next);
                          }
                        },
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  InputDecorator(
                    decoration: const InputDecoration(
                      isDense: true,
                      labelText: 'Contrôle de concurrence',
                      border: OutlineInputBorder(),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<BackendConcurrencyMode>(
                        key: const ValueKey('policy-concurrency-dropdown'),
                        value: concurrencyMode,
                        isExpanded: true,
                        isDense: true,
                        items: <DropdownMenuItem<BackendConcurrencyMode>>[
                          for (final mode in BackendConcurrencyMode.values)
                            DropdownMenuItem<BackendConcurrencyMode>(
                              value: mode,
                              child: Text(mode.label),
                            ),
                        ],
                        onChanged: (next) {
                          if (next != null) {
                            setDialogState(() => concurrencyMode = next);
                          }
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Annuler'),
            ),
            FilledButton(
              key: const ValueKey('policy-save-btn'),
              onPressed: () => Navigator.of(dialogContext).pop(
                col.copyWith(
                  enabled: enabled,
                  strictSchemaValidation: strictSchema,
                  deletionMode: deletionMode,
                  concurrencyMode: concurrencyMode,
                ),
              ),
              child: const Text('Appliquer'),
            ),
          ],
        ),
      ),
    );

    if (updated == null || !mounted) return;
    _applyUpdatedCollectionLocally(updated);
    _recomputeLiveValidation();
    await _refreshAll(autoSelectFirstIfUntouched: false);
  }

  Future<void> _showAddCustomCollectionDialog() async {
    final nameCtrl = TextEditingController();
    final labelCtrl = TextEditingController();
    final keyFieldCtrl = TextEditingController(text: 'id');
    var deletionMode = BackendDeletionMode.hardDelete;
    var concurrencyMode = BackendConcurrencyMode.none;
    String? dialogError;

    final created = await showDialog<BackendCollectionConfig>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          final scheme = Theme.of(context).colorScheme;
          return AlertDialog(
            title: const Text('Nouvelle collection personnalisée'),
            content: SizedBox(
              width: 440,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    if (dialogError != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 10),
                        child: Text(
                          dialogError!,
                          style: TextStyle(color: scheme.error, fontSize: 12.5),
                        ),
                      ),
                    TextField(
                      key: const ValueKey('data-studio-custom-collection-name'),
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Nom technique (collectionName)',
                        hintText: 'audit_logs',
                        helperText: 'Lettres, chiffres, _ ou - (1..64 car.)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey(
                        'data-studio-custom-collection-label',
                      ),
                      controller: labelCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Libellé affiché',
                        hintText: 'Journaux d’audit',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: keyFieldCtrl,
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Champ clé primaire',
                        hintText: 'id',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InputDecorator(
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Politique de suppression',
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<BackendDeletionMode>(
                          value: deletionMode,
                          isExpanded: true,
                          isDense: true,
                          items: <DropdownMenuItem<BackendDeletionMode>>[
                            for (final mode in BackendDeletionMode.values)
                              DropdownMenuItem<BackendDeletionMode>(
                                value: mode,
                                child: Text(mode.label),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => deletionMode = v);
                            }
                          },
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    InputDecorator(
                      decoration: const InputDecoration(
                        isDense: true,
                        labelText: 'Contrôle de concurrence',
                        border: OutlineInputBorder(),
                      ),
                      child: DropdownButtonHideUnderline(
                        child: DropdownButton<BackendConcurrencyMode>(
                          value: concurrencyMode,
                          isExpanded: true,
                          isDense: true,
                          items: <DropdownMenuItem<BackendConcurrencyMode>>[
                            for (final mode in BackendConcurrencyMode.values)
                              DropdownMenuItem<BackendConcurrencyMode>(
                                value: mode,
                                child: Text(mode.label),
                              ),
                          ],
                          onChanged: (v) {
                            if (v != null) {
                              setDialogState(() => concurrencyMode = v);
                            }
                          },
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('data-studio-custom-collection-submit'),
                onPressed: () {
                  final rawName = nameCtrl.text.trim();
                  if (!_collectionNameCheck.hasMatch(rawName)) {
                    setDialogState(
                      () => dialogError =
                          'Nom technique invalide (attendu : [a-zA-Z0-9_-]{1,64}).',
                    );
                    return;
                  }
                  final duplicate = _collections.any(
                    (c) =>
                        c.collectionName.toLowerCase() == rawName.toLowerCase(),
                  );
                  if (duplicate) {
                    setDialogState(
                      () => dialogError =
                          'Une collection « $rawName » existe déjà.',
                    );
                    return;
                  }
                  final label = labelCtrl.text.trim().isEmpty
                      ? rawName
                      : labelCtrl.text.trim();
                  final keyField = keyFieldCtrl.text.trim().isEmpty
                      ? 'id'
                      : keyFieldCtrl.text.trim();
                  final config = BackendCollectionConfig(
                    id: 'col_custom_${rawName.toLowerCase()}',
                    collectionName: rawName,
                    label: label,
                    keyField: keyField,
                    strictSchemaValidation: false,
                    deletionMode: deletionMode,
                    concurrencyMode: concurrencyMode,
                  );
                  try {
                    config.validate();
                  } on FormatException catch (e) {
                    setDialogState(() => dialogError = e.message);
                    return;
                  }
                  Navigator.of(dialogContext).pop(config);
                },
                child: const Text('Créer la collection'),
              ),
            ],
          );
        },
      ),
    );

    nameCtrl.dispose();
    labelCtrl.dispose();
    keyFieldCtrl.dispose();

    if (created == null || !mounted) return;
    _applyUpdatedCollectionLocally(created);
    setState(() {
      _selectedCollectionId = created.id;
      _selectedEntityId = null;
      _isCreatingNew = true;
      _operationError = null;
      _operationNotice =
          'Collection personnalisée « ${created.collectionName} » ajoutée.';
      _prefillSampleForCurrentCollection(seedIndex: 1);
    });
    await _refreshAll(autoSelectFirstIfUntouched: false);
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        if (maxWidth < 560) {
          return SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                SizedBox(height: 260, child: _buildLeftCollectionsPane()),
                const Divider(height: 1),
                SizedBox(height: 360, child: _buildCenterEntitiesPane()),
                const Divider(height: 1),
                SizedBox(height: 440, child: _buildRightEditorPane()),
              ],
            ),
          );
        }

        final leftWidth = maxWidth >= 1040
            ? 270.0
            : (maxWidth * 0.27).clamp(175.0, 270.0);
        final rightWidth = maxWidth >= 1040
            ? 380.0
            : (maxWidth * 0.36).clamp(225.0, 380.0);

        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            SizedBox(width: leftWidth, child: _buildLeftCollectionsPane()),
            const VerticalDivider(width: 1),
            Expanded(child: _buildCenterEntitiesPane()),
            const VerticalDivider(width: 1),
            SizedBox(width: rightWidth, child: _buildRightEditorPane()),
          ],
        );
      },
    );
  }

  Widget _buildLeftCollectionsPane() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final selected = _selectedCollection;

    return ColoredBox(
      color: scheme.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
            child: Row(
              children: <Widget>[
                Icon(Icons.storage_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'Collections (${_collections.length})',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  key: const ValueKey('data-studio-add-collection-btn'),
                  tooltip: 'Ajouter une collection personnalisée',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add_circle_outline_rounded, size: 20),
                  onPressed: _showAddCustomCollectionDialog,
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Expanded(
            child: _collections.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Text(
                        'Aucune collection provisionnée dans cet overlay.',
                        textAlign: TextAlign.center,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(8),
                    itemCount: _collections.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 6),
                    itemBuilder: (context, index) {
                      final col = _collections[index];
                      final isSelected = selected?.id == col.id;
                      final count = _rowCounts[col.collectionName] ?? 0;
                      return _CollectionPolicyCard(
                        key: ValueKey(
                          'data-studio-collection-${col.collectionName}',
                        ),
                        collection: col,
                        rowCount: count,
                        selected: isSelected,
                        onTap: () => _selectCollection(col),
                        onEditPolicy: () => _showCollectionPolicyDialog(col),
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildCenterEntitiesPane() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final col = _selectedCollection;

    if (col == null) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Text(
            'Sélectionnez ou créez une collection pour explorer ses entités SQLite.',
            textAlign: TextAlign.center,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final contract = _contractFor(col);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (_loading || _mutating) const LinearProgressIndicator(minHeight: 2),
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      '${col.label} (${col.collectionName})',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (contract != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        contract.technicalName,
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  const SizedBox(width: 8),
                  Text(
                    '$_totalEntities ligne(s)',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('data-studio-search-field'),
                controller: _searchController,
                decoration: InputDecoration(
                  isDense: true,
                  prefixIcon: const Icon(Icons.search_rounded, size: 18),
                  hintText: 'Filtrer (texte libre q ou champ=valeur)…',
                  border: const OutlineInputBorder(),
                  suffixIcon: _searchController.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer le filtre',
                          visualDensity: VisualDensity.compact,
                          icon: const Icon(Icons.clear_rounded, size: 16),
                          onPressed: () {
                            _searchController.clear();
                            unawaited(
                              _refreshAll(autoSelectFirstIfUntouched: false),
                            );
                          },
                        ),
                ),
                onChanged: (_) {
                  setState(() {});
                  unawaited(_refreshAll(autoSelectFirstIfUntouched: false));
                },
                onSubmitted: (_) =>
                    unawaited(_refreshAll(autoSelectFirstIfUntouched: false)),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  FilterChip(
                    key: const ValueKey('data-studio-include-deleted-chip'),
                    label: const Text('Inclure supprimés (soft-delete)'),
                    selected: _includeSoftDeleted,
                    visualDensity: VisualDensity.compact,
                    onSelected: (val) {
                      setState(() => _includeSoftDeleted = val);
                      unawaited(_refreshAll(autoSelectFirstIfUntouched: false));
                    },
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('data-studio-refresh-btn'),
                    onPressed: (_loading || _mutating)
                        ? null
                        : () => _refreshAll(autoSelectFirstIfUntouched: false),
                    icon: const Icon(Icons.refresh_rounded, size: 16),
                    label: const Text('Rafraîchir'),
                  ),
                  OutlinedButton.icon(
                    key: const ValueKey('data-studio-seed-btn'),
                    onPressed: (!col.enabled || _mutating)
                        ? null
                        : _handleSeedCollection,
                    icon: const Icon(Icons.auto_fix_high_rounded, size: 16),
                    label: const Text('Générer Seeds (+5)'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('data-studio-new-entity-btn'),
                    onPressed: !col.enabled ? null : _startNewEntity,
                    icon: const Icon(Icons.add_rounded, size: 16),
                    label: const Text('+ Nouvelle entité'),
                  ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: !col.enabled
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.pause_circle_outline_rounded,
                          size: 36,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'La collection « ${col.collectionName} » est désactivée.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium,
                        ),
                        const SizedBox(height: 8),
                        OutlinedButton.icon(
                          onPressed: () => _showCollectionPolicyDialog(col),
                          icon: const Icon(Icons.tune_rounded, size: 16),
                          label: const Text('Configurer la collection'),
                        ),
                      ],
                    ),
                  ),
                )
              : _entities.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Icon(
                          Icons.inbox_outlined,
                          size: 36,
                          color: scheme.onSurfaceVariant,
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Aucune entité trouvée dans « ${col.collectionName} ».',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.all(10),
                  itemCount: _entities.length,
                  separatorBuilder: (_, _) => const SizedBox(height: 6),
                  itemBuilder: (context, index) {
                    final entity = _entities[index];
                    final id = _extractEntityId(entity, col);
                    final isSelected =
                        !_isCreatingNew &&
                        _selectedEntityId != null &&
                        _selectedEntityId == id;
                    return _EntitySummaryRow(
                      key: ValueKey('data-studio-entity-$id'),
                      entity: entity,
                      collection: col,
                      entityId: id,
                      selected: isSelected,
                      onTap: () => _selectEntity(entity, col),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildRightEditorPane() {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final col = _selectedCollection;
    final contract = _contractFor(col);
    final canMutateExisting =
        col != null &&
        col.enabled &&
        !_mutating &&
        _selectedEntityId != null &&
        _selectedEntityId!.isNotEmpty;

    return ColoredBox(
      color: scheme.surfaceContainerLowest,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
            child: Row(
              children: <Widget>[
                Icon(Icons.data_object_rounded, size: 18, color: scheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    _isCreatingNew || _selectedEntityId == null
                        ? 'Nouvelle entité JSON'
                        : 'Entité : $_selectedEntityId',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Formater le JSON',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.format_align_left_rounded, size: 18),
                  onPressed: _jsonSyntaxError != null
                      ? null
                      : () {
                          try {
                            final obj = _decodeEditorObject();
                            setState(() {
                              _setJsonEditorText(
                                _prettyJsonEncoder.convert(obj),
                                markTouched: _editorTouched,
                              );
                            });
                          } on FormatException {
                            // Ignore si le JSON n'est pas formatable.
                          }
                        },
                ),
                IconButton(
                  tooltip: 'Copier le JSON',
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.copy_rounded, size: 18),
                  onPressed: () {
                    unawaited(
                      Clipboard.setData(
                        ClipboardData(text: _jsonController.text),
                      ),
                    );
                    _showSnack('JSON copié dans le presse-papiers.');
                  },
                ),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: _LiveSchemaValidationBanner(
              key: const ValueKey('data-studio-validation-banner'),
              syntaxError: _jsonSyntaxError,
              validationResult: _liveValidation,
              hasContractSchema:
                  contract != null && contract.jsonSchema.isNotEmpty,
              strictEnforcement: col?.strictSchemaValidation ?? false,
            ),
          ),
          if (_operationError != null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Container(
                key: const ValueKey('data-studio-error-banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: scheme.errorContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Icon(
                      Icons.error_outline_rounded,
                      size: 18,
                      color: scheme.onErrorContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 96),
                        child: SingleChildScrollView(
                          child: Text(
                            _operationError!,
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: scheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      padding: EdgeInsets.zero,
                      constraints: const BoxConstraints.tightFor(
                        width: 22,
                        height: 22,
                      ),
                      icon: Icon(
                        Icons.close_rounded,
                        size: 16,
                        color: scheme.onErrorContainer,
                      ),
                      onPressed: () => setState(() => _operationError = null),
                    ),
                  ],
                ),
              ),
            ),
          if (_operationNotice != null && _operationError == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
              child: Container(
                key: const ValueKey('data-studio-status-banner'),
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: scheme.secondaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  children: <Widget>[
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: scheme.onSecondaryContainer,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        _operationNotice!,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: TextField(
                key: const ValueKey('data-studio-json-editor'),
                controller: _jsonController,
                expands: true,
                maxLines: null,
                minLines: null,
                textAlignVertical: TextAlignVertical.top,
                style: const TextStyle(
                  fontFamily: 'Consolas',
                  fontSize: 12.5,
                  height: 1.4,
                ),
                decoration: const InputDecoration(
                  border: OutlineInputBorder(),
                  contentPadding: EdgeInsets.all(10),
                  hintText: '{\n  "id": "..."\n}',
                ),
              ),
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                FilledButton.icon(
                  key: const ValueKey('data-studio-create-btn'),
                  onPressed: (col == null || !col.enabled || _mutating)
                      ? null
                      : _handleCreateEntity,
                  icon: const Icon(Icons.add_task_rounded, size: 16),
                  label: const Text('Créer'),
                ),
                FilledButton.tonalIcon(
                  key: const ValueKey('data-studio-save-btn'),
                  onPressed: canMutateExisting ? _handleSavePatchEntity : null,
                  icon: const Icon(Icons.save_outlined, size: 16),
                  label: const Text('Enregistrer (PATCH)'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('data-studio-delete-btn'),
                  style: OutlinedButton.styleFrom(
                    foregroundColor: scheme.error,
                  ),
                  onPressed: canMutateExisting ? _handleDeleteEntity : null,
                  icon: const Icon(Icons.delete_outline_rounded, size: 16),
                  label: const Text('Supprimer'),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CollectionPolicyCard extends StatelessWidget {
  const _CollectionPolicyCard({
    required this.collection,
    required this.rowCount,
    required this.selected,
    required this.onTap,
    required this.onEditPolicy,
    super.key,
  });

  final BackendCollectionConfig collection;
  final int rowCount;
  final bool selected;
  final VoidCallback onTap;
  final VoidCallback onEditPolicy;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final policyBadges = <({String label, Color bg, Color fg})>[
      if (collection.isOrphaned)
        (
          label: 'Orpheline',
          bg: scheme.errorContainer,
          fg: scheme.onErrorContainer,
        ),
      if (!collection.enabled)
        (
          label: 'Désactivée',
          bg: scheme.surfaceContainerHighest,
          fg: scheme.onSurfaceVariant,
        ),
      if (collection.deletionMode == BackendDeletionMode.softDelete)
        (
          label: 'softDelete',
          bg: scheme.tertiaryContainer,
          fg: scheme.onTertiaryContainer,
        )
      else if (collection.deletionMode == BackendDeletionMode.immutableArchive)
        (
          label: 'immutableArchive',
          bg: scheme.tertiaryContainer,
          fg: scheme.onTertiaryContainer,
        ),
      if (collection.concurrencyMode ==
          BackendConcurrencyMode.optimisticVersion)
        (
          label: 'optimisticVersion',
          bg: scheme.secondaryContainer,
          fg: scheme.onSecondaryContainer,
        ),
      if (collection.strictSchemaValidation)
        (
          label: 'strictSchema',
          bg: scheme.primaryContainer.withValues(alpha: 0.7),
          fg: scheme.onPrimaryContainer,
        ),
    ];

    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.45)
          : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          collection.label,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          collection.collectionName,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontFamily: 'Consolas',
                            fontSize: 11.5,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    key: ValueKey(
                      'data-studio-count-${collection.collectionName}',
                    ),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      '$rowCount',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    key: ValueKey(
                      'data-studio-policy-btn-${collection.collectionName}',
                    ),
                    tooltip:
                        'Politiques de ${collection.collectionName}',
                    visualDensity: VisualDensity.compact,
                    iconSize: 17,
                    constraints: const BoxConstraints.tightFor(
                      width: 28,
                      height: 28,
                    ),
                    padding: EdgeInsets.zero,
                    onPressed: onEditPolicy,
                    icon: const Icon(Icons.tune_rounded),
                  ),
                ],
              ),
              if (policyBadges.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 4,
                  runSpacing: 4,
                  children: <Widget>[
                    for (final b in policyBadges)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 6,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: b.bg,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Text(
                          b.label,
                          style: TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w600,
                            color: b.fg,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _EntitySummaryRow extends StatelessWidget {
  const _EntitySummaryRow({
    required this.entity,
    required this.collection,
    required this.entityId,
    required this.selected,
    required this.onTap,
    super.key,
  });

  final Map<String, Object?> entity;
  final BackendCollectionConfig collection;
  final String entityId;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    final versionVal = entity[collection.versionField];
    final softDeletedVal =
        entity[collection.softDeleteField] ?? entity['deletedAt'];
    final isSoftDeleted = softDeletedVal != null;

    final ignoredKeys = <String>{
      'id',
      collection.keyField,
      collection.versionField,
      collection.softDeleteField,
      'deletedAt',
    };
    final summaryPairs = <String>[];
    for (final entry in entity.entries) {
      if (summaryPairs.length >= 4) break;
      if (ignoredKeys.contains(entry.key)) continue;
      final val = entry.value;
      if (val == null || val is Map || val is List) continue;
      final text = '$val';
      final clipped = text.length > 36 ? '${text.substring(0, 35)}…' : text;
      summaryPairs.add('${entry.key}: $clipped');
    }

    return Material(
      color: selected
          ? scheme.primaryContainer.withValues(alpha: 0.4)
          : scheme.surface,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(8),
        side: BorderSide(
          color: selected ? scheme.primary : scheme.outlineVariant,
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(8),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  Text(
                    entityId.isEmpty ? '(sans id)' : entityId,
                    style: const TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (versionVal != null)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'v$versionVal',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: scheme.onSecondaryContainer,
                        ),
                      ),
                    ),
                  if (isSoftDeleted)
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: scheme.errorContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        'Supprimé (soft-delete)',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                          color: scheme.onErrorContainer,
                        ),
                      ),
                    ),
                ],
              ),
              if (summaryPairs.isNotEmpty) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  summaryPairs.join('  •  '),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _LiveSchemaValidationBanner extends StatelessWidget {
  const _LiveSchemaValidationBanner({
    required this.syntaxError,
    required this.validationResult,
    required this.hasContractSchema,
    required this.strictEnforcement,
    super.key,
  });

  final String? syntaxError;
  final PayloadValidationResult validationResult;
  final bool hasContractSchema;
  final bool strictEnforcement;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    if (syntaxError != null) {
      return Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(
          color: scheme.errorContainer,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(
              Icons.warning_amber_rounded,
              size: 16,
              color: scheme.onErrorContainer,
            ),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                syntaxError!,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onErrorContainer,
                ),
              ),
            ),
          ],
        ),
      );
    }

    if (validationResult.isValid) {
      const okBg = Color(0xFFE6F4EA);
      const okFg = Color(0xFF137333);
      final isDark = theme.brightness == Brightness.dark;
      final bg = isDark ? const Color(0xFF1B3B26) : okBg;
      final fg = isDark ? const Color(0xFF81C995) : okFg;

      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(color: fg.withValues(alpha: 0.4)),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.verified_rounded, size: 16, color: fg),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                hasContractSchema
                    ? 'Conforme au JSON Schema Draft 2020-12'
                          '${strictEnforcement ? '' : ' (mode souple)'}'
                    : 'Conforme au JSON Schema Draft 2020-12 (collection libre)',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: fg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    final violations = validationResult.violations;
    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: scheme.errorContainer,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Row(
            children: <Widget>[
              Icon(
                Icons.gpp_bad_outlined,
                size: 16,
                color: scheme.onErrorContainer,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${violations.length} violation(s) JSON Schema Draft 2020-12 :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: scheme.onErrorContainer,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 110),
            child: SingleChildScrollView(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  for (final v in violations)
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Text(
                        '• ${v.path} (${v.rule}) : ${v.message}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: scheme.onErrorContainer,
                          fontSize: 11.5,
                        ),
                      ),
                    ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Atelier de consultation et d'édition en direct de plusieurs exemples JSON
/// significatifs et conformes au JSON Schema pour chaque objet métier
/// ([BusinessObjectsJsonExamplesView]).
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:highlight/languages/json.dart' as json_lang;
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import '../../services/business_object_examples_builder.dart';
import '../../services/json_schema_seed_fixer.dart';
import '../spec_anomaly_dialog.dart';
import '../spec_split_handle.dart';

/// Panneau affichant pour chaque objet métier une collection de plusieurs
/// exemples JSON variés et validés en direct par [JsonSchemaValidator],
/// accompagnés d'un aperçu tabulaire multi-lignes et d'un éditeur [CodeEditor].
class BusinessObjectsJsonExamplesView extends StatefulWidget {
  /// Crée la vue d'exemples JSON multi-lignes pour [project].
  const BusinessObjectsJsonExamplesView({
    required this.project,
    this.modelPreferencesOverride,
    this.valueObjects = const <ValueObjectSpec>[],
    this.valueObjectScopes = const <String, ValueObjectScope>{},
    super.key,
  });

  /// Projet SpecForge actif.
  final SpecForgeProject project;

  /// Préférences de modélisation appliquées (strictness, locale).
  final BusinessObjectModelPreferences? modelPreferencesOverride;

  /// Value Objects résolus (Shared Kernel + domaines) pour les attributs typés VO.
  final List<ValueObjectSpec> valueObjects;

  /// Portée (`shared` / `domain`) indexée par `ValueObjectSpec.id`.
  final Map<String, ValueObjectScope> valueObjectScopes;

  @override
  State<BusinessObjectsJsonExamplesView> createState() =>
      _BusinessObjectsJsonExamplesViewState();
}

class _BusinessObjectsJsonExamplesViewState
    extends State<BusinessObjectsJsonExamplesView>
    with AutomaticKeepAliveClientMixin {
  final GlobalKey _splitRowKey = GlobalKey();
  double _repoPaneFraction = 0.27;
  double _dragOffset = SpecSplitHandle.width / 2;

  int _exampleCount = BusinessObjectExamplesBuilder.defaultExampleCount;
  String _signature = '';
  List<BusinessObjectExampleBundle> _bundles =
      const <BusinessObjectExampleBundle>[];
  String? _selectedAlias;

  final Map<String, String> _draftsByAlias = <String, String>{};
  final Map<String, JsonSchemaValidationResult?> _validationByAlias =
      <String, JsonSchemaValidationResult?>{};
  final Map<String, String?> _syntaxErrorByAlias = <String, String?>{};
  final ValueNotifier<String> _errorNotifier = ValueNotifier<String>('');
  late final CodeEditorConfig _editorConfig;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _syncFromProject(notify: false);
    _editorConfig = CodeEditorConfig(
      mode: json_lang.json,
      type: 'json',
      getText: () =>
          _selectedAlias == null ? '{}' : (_draftsByAlias[_selectedAlias!] ?? '{}'),
      onChange: (String value, CodeEditorConfig _) {
        final alias = _selectedAlias;
        if (alias == null) return;
        _draftsByAlias[alias] = value;
        _validateAlias(alias, value, notify: true);
      },
      notifError: _errorNotifier,
      useLargeTextViewer: false,
    );
  }

  @override
  void didUpdateWidget(covariant BusinessObjectsJsonExamplesView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed = _syncFromProject(notify: false);
    if (changed) {
      _editorConfig.repaintCode();
    }
  }

  @override
  void dispose() {
    _errorNotifier.dispose();
    super.dispose();
  }

  bool _syncFromProject({required bool notify}) {
    final generated = BusinessObjectExamplesBuilder.buildAll(
      widget.project,
      exampleCount: _exampleCount,
      modelPreferencesOverride: widget.modelPreferencesOverride,
      valueObjects: widget.valueObjects,
      valueObjectScopes: widget.valueObjectScopes,
    );
    final nextSignature = jsonEncode(<String, Object?>{
      'count': _exampleCount,
      'schemas': <String, Object?>{
        for (final b in generated) b.alias: b.schema,
      },
      'docs': <String, Object?>{
        for (final b in generated) b.alias: b.document,
      },
    });
    if (nextSignature == _signature) return false;
    _signature = nextSignature;
    _bundles = generated;

    final aliases = [for (final b in generated) b.alias];
    if (_selectedAlias == null || !aliases.contains(_selectedAlias)) {
      _selectedAlias = aliases.isNotEmpty ? aliases.first : null;
    }

    _draftsByAlias.removeWhere((k, _) => !aliases.contains(k));
    _validationByAlias.removeWhere((k, _) => !aliases.contains(k));
    _syntaxErrorByAlias.removeWhere((k, _) => !aliases.contains(k));

    for (final bundle in generated) {
      final encoded =
          '${const JsonEncoder.withIndent('  ').convert(bundle.document)}\n';
      _draftsByAlias[bundle.alias] = encoded;
      _validationByAlias[bundle.alias] = bundle.validation;
      _syntaxErrorByAlias[bundle.alias] = null;
    }

    if (notify && mounted) {
      setState(() {});
    }
    return true;
  }

  BusinessObjectExampleBundle? _bundleFor(String alias) {
    for (final b in _bundles) {
      if (b.alias == alias) return b;
    }
    return null;
  }

  void _selectAlias(String alias) {
    if (_selectedAlias == alias) return;
    setState(() {
      _selectedAlias = alias;
    });
    _editorConfig.repaintCode();
  }

  void _changeExampleCount(int nextCount) {
    if (_exampleCount == nextCount) return;
    setState(() {
      _exampleCount = nextCount;
      _signature = '';
    });
    _syncFromProject(notify: true);
    _editorConfig.repaintCode();
  }

  void _validateAlias(String alias, String rawJson, {required bool notify}) {
    final bundle = _bundleFor(alias);
    JsonSchemaValidationResult? result;
    String? syntaxError;
    try {
      final decoded = jsonDecode(rawJson);
      if (bundle != null) {
        result = JsonSchemaValidator.validate(decoded, bundle.schema);
      }
      _errorNotifier.value = '';
    } on FormatException catch (e) {
      syntaxError = e.message;
      _errorNotifier.value = e.message;
    }

    void apply() {
      _validationByAlias[alias] = result;
      _syntaxErrorByAlias[alias] = syntaxError;
    }

    if (notify && mounted) {
      setState(apply);
    } else {
      apply();
    }
  }

  void _resetSelected() {
    final alias = _selectedAlias;
    if (alias == null) return;
    final bundle = _bundleFor(alias);
    if (bundle == null) return;
    final encoded =
        '${const JsonEncoder.withIndent('  ').convert(bundle.document)}\n';
    _draftsByAlias[alias] = encoded;
    _validateAlias(alias, encoded, notify: true);
    _editorConfig.repaintCode();
  }

  void _fixSelected() {
    final alias = _selectedAlias;
    if (alias == null) return;
    final bundle = _bundleFor(alias);
    final raw = _draftsByAlias[alias] ?? '{}';
    final result = JsonSchemaSeedFixer.fix(raw, bundle?.schema);
    if (result.syntaxError != null) {
      ScaffoldMessenger.maybeOf(context)?.showSnackBar(
        SnackBar(
          content: Text(
            'Impossible de réparer automatiquement la syntaxe JSON : ${result.syntaxError}',
          ),
        ),
      );
      return;
    }
    _draftsByAlias[alias] = result.fixedJson;
    _validateAlias(alias, result.fixedJson, notify: true);
    _editorConfig.repaintCode();

    final remainingCount = result.validation?.issues.length ?? 0;
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(
          remainingCount == 0
              ? 'Exemples JSON corrigés automatiquement selon le JSON Schema.'
              : 'Correction partielle appliquée ($remainingCount erreur(s) restante(s)).',
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    if (_bundles.isEmpty) {
      return const Center(
        child: Text(
          'Aucun exemple JSON à générer.\nModélisez d’abord au moins un objet métier.',
          textAlign: TextAlign.center,
        ),
      );
    }

    final activeAlias = _selectedAlias ?? _bundles.first.alias;
    final activeBundle = _bundleFor(activeAlias) ?? _bundles.first;
    final activeValidation = _validationByAlias[activeAlias];
    final activeSyntaxError = _syntaxErrorByAlias[activeAlias];

    return LayoutBuilder(
      builder: (context, constraints) {
        const dividerWidth = SpecSplitHandle.width;
        const minRepoWidth = 210.0;
        const minDetailWidth = 360.0;
        final totalWidth = constraints.maxWidth;
        final availableWidth = (totalWidth - dividerWidth).clamp(
          0.0,
          double.infinity,
        );
        final repoWidth = availableWidth <= minRepoWidth + minDetailWidth
            ? availableWidth * _repoPaneFraction
            : (availableWidth * _repoPaneFraction).clamp(
                minRepoWidth,
                availableWidth - minDetailWidth,
              );

        return Row(
          key: _splitRowKey,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            SizedBox(
              key: const ValueKey('spec-examples-object-list-pane'),
              width: repoWidth,
              child: Container(
                color: colors.surfaceContainerLowest,
                child: ListView(
                  padding: const EdgeInsets.all(10),
                  children: [
                    Padding(
                      padding: const EdgeInsets.fromLTRB(6, 4, 6, 8),
                      child: Text(
                        'Objets (${_bundles.length})',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ),
                    for (final bundle in _bundles)
                      _buildObjectTile(bundle, activeAlias, theme, colors),
                  ],
                ),
              ),
            ),
            SpecSplitHandle(
              key: const ValueKey('spec-examples-split-handle'),
              onDoubleTap: () => setState(() => _repoPaneFraction = 0.27),
              onHorizontalDragDown: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box != null) {
                  final localX = box.globalToLocal(details.globalPosition).dx;
                  _dragOffset = (localX - repoWidth).clamp(
                    0.0,
                    SpecSplitHandle.width,
                  );
                } else {
                  _dragOffset = SpecSplitHandle.width / 2;
                }
              },
              onHorizontalDragUpdate: (details) {
                final box =
                    _splitRowKey.currentContext?.findRenderObject()
                        as RenderBox?;
                if (box == null || availableWidth <= 0) return;
                final localX = box.globalToLocal(details.globalPosition).dx;
                final nextWidth = localX - _dragOffset;
                final minFrac = availableWidth > minRepoWidth + minDetailWidth
                    ? (minRepoWidth / availableWidth)
                    : 0.18;
                final maxFrac = availableWidth > minRepoWidth + minDetailWidth
                    ? ((availableWidth - minDetailWidth) / availableWidth)
                    : 0.55;
                setState(() {
                  _repoPaneFraction = (nextWidth / availableWidth).clamp(
                    minFrac,
                    maxFrac,
                  );
                });
              },
            ),
            Expanded(
              key: const ValueKey('spec-examples-detail-pane'),
              child: _buildDetailPane(
                activeBundle,
                activeValidation,
                activeSyntaxError,
                theme,
                colors,
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildObjectTile(
    BusinessObjectExampleBundle bundle,
    String activeAlias,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final alias = bundle.alias;
    final isSelected = alias == activeAlias;
    final syntaxError = _syntaxErrorByAlias[alias];
    final validation = _validationByAlias[alias];
    final isValid = syntaxError == null && (validation?.isValid ?? true);
    final issueCount = validation?.issues.length ?? 0;

    final rawText = _draftsByAlias[alias] ?? '{}';
    var rowCount = _exampleCount;
    try {
      final decoded = jsonDecode(rawText);
      if (decoded is Map && decoded[bundle.collectionKey] is List) {
        rowCount = (decoded[bundle.collectionKey] as List).length;
      }
    } catch (_) {}

    return Card(
      key: ValueKey('spec-examples-object-tile-$alias'),
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 6),
      color: isSelected
          ? colors.primaryContainer.withValues(alpha: 0.6)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(10),
        side: BorderSide(
          color: isSelected ? colors.primary : colors.outlineVariant,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: () => _selectAlias(alias),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      bundle.object.name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      bundle.collectionKey,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontFamily: 'monospace',
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Builder(
                builder: (context) {
                  final pill = Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 7,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: isValid
                          ? colors.secondaryContainer
                          : colors.errorContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      isValid
                          ? '$rowCount ex.'
                          : (syntaxError != null ? 'JSON' : '$issueCount err.'),
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isValid
                            ? colors.onSecondaryContainer
                            : colors.onErrorContainer,
                      ),
                    ),
                  );
                  if (isValid) return pill;
                  return Tooltip(
                    message:
                        'Cliquer pour voir la cause des erreurs JSON Schema',
                    child: Material(
                      type: MaterialType.transparency,
                      child: InkWell(
                        borderRadius: BorderRadius.circular(999),
                        onTap: () => showSpecAnomalyDialog(
                          context,
                          title: syntaxError != null
                              ? 'Erreur de syntaxe JSON — ${bundle.object.name}'
                              : 'Erreurs JSON Schema — ${bundle.object.name} ($issueCount)',
                          subtitle: alias,
                          items: syntaxError != null
                              ? <SpecAnomalyCauseItem>[
                                  SpecAnomalyCauseItem(
                                    code: 'JSON',
                                    title: 'Document JSON mal formé',
                                    description: syntaxError,
                                    suggestion:
                                        'Corrigez la syntaxe JSON ou cliquez sur « Corriger » / « Réinitialiser ».',
                                  ),
                                ]
                              : <SpecAnomalyCauseItem>[
                                  for (final issue
                                      in validation?.issues ??
                                          const <JsonSchemaValidationIssue>[])
                                    SpecAnomalyCauseItem(
                                      code:
                                          '${issue.instancePath} · ${issue.keyword}',
                                      title:
                                          'Violation sur ${issue.instancePath}',
                                      description: issue.message,
                                      suggestion:
                                          'Cliquez sur « Corriger » pour aligner l’exemple sur la contrainte.',
                                    ),
                                ],
                        ),
                        child: pill,
                      ),
                    ),
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildDetailPane(
    BusinessObjectExampleBundle bundle,
    JsonSchemaValidationResult? validation,
    String? syntaxError,
    ThemeData theme,
    ColorScheme colors,
  ) {
    final alias = bundle.alias;
    final isDark = theme.brightness == Brightness.dark;
    _editorConfig.style = SuperCodeStyle(
      theme: isDark ? SuperCodeTheme.atomOneDark : SuperCodeTheme.atomOneLight,
      fontSize: 13,
      lineHeight: 1.45,
      showLineNumbers: true,
      showFoldingHandles: true,
    );

    final rawText = _draftsByAlias[alias] ?? '{}';
    Object? decodedDoc;
    try {
      decodedDoc = jsonDecode(rawText);
    } catch (_) {}

    final isValid = syntaxError == null && (validation?.isValid ?? true);
    final issues = validation?.issues ?? const <JsonSchemaValidationIssue>[];
    var rowCount = _exampleCount;
    if (decodedDoc is Map && decodedDoc[bundle.collectionKey] is List) {
      rowCount = (decodedDoc[bundle.collectionKey] as List).length;
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final minEditorHeight = (constraints.maxHeight - 310).clamp(
          180.0,
          560.0,
        );
        return SingleChildScrollView(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Container(
                key: const ValueKey('spec-examples-live-validation-banner'),
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: isValid
                      ? colors.secondaryContainer.withValues(alpha: 0.55)
                      : colors.errorContainer.withValues(alpha: 0.65),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: isValid
                        ? colors.secondary.withValues(alpha: 0.45)
                        : colors.error.withValues(alpha: 0.55),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Wrap(
                      spacing: 8,
                      runSpacing: 6,
                      alignment: WrapAlignment.spaceBetween,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              isValid
                                  ? Icons.verified_rounded
                                  : Icons.error_outline_rounded,
                              size: 18,
                              color: isValid ? colors.secondary : colors.error,
                            ),
                            const SizedBox(width: 8),
                            Flexible(
                              child: Text(
                                isValid
                                    ? (rowCount <= 1
                                          ? '$rowCount exemple JSON conforme au JSON Schema (JsonSchemaValidator)'
                                          : '$rowCount exemples JSON conformes au JSON Schema (JsonSchemaValidator)')
                                    : (syntaxError != null
                                          ? 'JSON invalide : $syntaxError'
                                          : '${issues.length} erreur(s) de validation JSON Schema'),
                                style: theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: isValid
                                      ? colors.onSecondaryContainer
                                      : colors.onErrorContainer,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            SegmentedButton<int>(
                              key: const ValueKey(
                                'spec-examples-count-selector',
                              ),
                              showSelectedIcon: false,
                              style: SegmentedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              segments: const [
                                ButtonSegment(value: 1, label: Text('1 ex.')),
                                ButtonSegment(value: 3, label: Text('3 ex.')),
                                ButtonSegment(value: 5, label: Text('5 ex.')),
                                ButtonSegment(value: 8, label: Text('8 ex.')),
                              ],
                              selected: {_exampleCount},
                              onSelectionChanged: (sel) =>
                                  _changeExampleCount(sel.first),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey('spec-examples-reset'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: _resetSelected,
                              icon: const Icon(Icons.refresh_rounded, size: 15),
                              label: const Text('Réinitialiser'),
                            ),
                            OutlinedButton.icon(
                              key: const ValueKey('spec-examples-copy'),
                              style: OutlinedButton.styleFrom(
                                visualDensity: VisualDensity.compact,
                              ),
                              onPressed: () async {
                                await Clipboard.setData(
                                  ClipboardData(text: rawText),
                                );
                              },
                              icon: const Icon(Icons.copy_rounded, size: 15),
                              label: const Text('Copier'),
                            ),
                            if (!isValid)
                              Tooltip(
                                message:
                                    'Corriger automatiquement les exemples JSON selon le JSON Schema',
                                child: FilledButton.tonalIcon(
                                  key: const ValueKey('spec-examples-fix'),
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                  ),
                                  onPressed: _fixSelected,
                                  icon: const Icon(
                                    Icons.auto_fix_high_rounded,
                                    size: 15,
                                  ),
                                  label: const Text('Corriger'),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                    if (issues.isNotEmpty) ...[
                      const SizedBox(height: 6),
                      ConstrainedBox(
                        constraints: const BoxConstraints(maxHeight: 72),
                        child: SingleChildScrollView(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              for (final issue in issues.take(6))
                                Padding(
                                  padding: const EdgeInsets.only(bottom: 2),
                                  child: Text(
                                    '• ${issue.instancePath} (${issue.keyword}) : ${issue.message}',
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      color: colors.onErrorContainer,
                                      fontFamily: 'monospace',
                                    ),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              if (decodedDoc is Map) ...[
                const SizedBox(height: 8),
                _ExamplesQuickTablePreview(document: decodedDoc),
              ],
              const SizedBox(height: 8),
              SizedBox(
                height: minEditorHeight,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: colors.outlineVariant),
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: CodeEditor(
                      key: ValueKey('spec-examples-editor-$alias'),
                      config: _editorConfig,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _ExamplesQuickTablePreview extends StatelessWidget {
  const _ExamplesQuickTablePreview({required this.document});

  final Map<dynamic, dynamic> document;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    String? collectionKey;
    List<Map<dynamic, dynamic>> rows = const [];
    for (final entry in document.entries) {
      if (entry.value is List) {
        final maps = (entry.value as List).whereType<Map>().toList();
        if (maps.isNotEmpty) {
          collectionKey = '${entry.key}';
          rows = maps;
          break;
        }
      }
    }

    if (collectionKey == null || rows.isEmpty) {
      return const SizedBox.shrink();
    }

    final columns = <String>{
      for (final row in rows)
        for (final k in row.keys) '$k',
    }.take(10).toList();

    return Container(
      key: const ValueKey('spec-examples-table-preview'),
      constraints: const BoxConstraints(maxHeight: 220),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        child: SingleChildScrollView(
          child: DataTable(
            headingRowHeight: 34,
            dataRowMinHeight: 32,
            dataRowMaxHeight: 40,
            columns: [
              for (final col in columns)
                DataColumn(
                  label: Text(
                    col,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
            ],
            rows: [
              for (final row in rows.take(20))
                DataRow(
                  cells: [
                    for (final col in columns)
                      DataCell(
                        ConstrainedBox(
                          constraints: const BoxConstraints(maxWidth: 190),
                          child: Text(
                            _formatCell(row[col]),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.bodySmall?.copyWith(
                              fontFamily: 'monospace',
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
            ],
          ),
        ),
      ),
    );
  }

  static String _formatCell(Object? value) {
    if (value == null) return 'null';
    if (value is Map || value is List) return jsonEncode(value);
    return '$value';
  }
}

/// Boîte de dialogue d'import d'une spécification Design de domaine fonctionnel
/// ([ImportDomainDesignDialog], [ImportDomainSelectionResult],
/// [showImportDomainDesignDialog]) depuis un workspace `SuperSpecForge`, un
/// fichier `.domain-design.json` ou le presse-papiers JSON.
library;

import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/domain_design_spec.dart';
import '../../services/importer/domain_design_importer.dart';

String _defaultSpecForgeWorkspacePath() {
  if (Platform.isWindows) {
    final userProfile = Platform.environment['USERPROFILE']?.trim();
    if (userProfile != null && userProfile.isNotEmpty) {
      return '$userProfile\\.super_spec_forge';
    }
  } else {
    final home = Platform.environment['HOME']?.trim();
    if (home != null && home.isNotEmpty) {
      return '$home/.super_spec_forge';
    }
  }
  return '~/.super_spec_forge';
}

String _twoDigits(int value) => value.toString().padLeft(2, '0');

String _formatSnapshotDate(DateTime dateTime) {
  final local = dateTime.toLocal();
  return '${local.year}-${_twoDigits(local.month)}-${_twoDigits(local.day)}';
}

/// Mode d'acquisition de la spécification Design dans [ImportDomainDesignDialog].
enum ImportDomainSourceMode {
  /// Exploration directe d'un dossier Workspace `SuperSpecForge` (`domains/catalog.json`).
  workspace,

  /// Chargement d'un fichier bundle portable `.domain-design.json`.
  file,

  /// Saisie ou collage direct du contenu JSON du bundle.
  paste,
}

/// Résultat immuable retourné par [ImportDomainDesignDialog] lors de la confirmation.
@immutable
class ImportDomainSelectionResult {
  /// Crée un résultat de sélection d'import Design immuable.
  const ImportDomainSelectionResult({
    required this.spec,
    required this.sourceLabel,
    this.notes = '',
  });

  /// Spécification Design validée et prête à être importée.
  final DomainDesignSpec spec;

  /// Libellé lisible décrivant l'origine de l'import (workspace, chemin fichier ou presse-papiers).
  final String sourceLabel;

  /// Notes libres optionnelles associées à cet import dans l'historique.
  final String notes;

  /// Retourne une copie modifiée de ce résultat.
  ImportDomainSelectionResult copyWith({
    DomainDesignSpec? spec,
    String? sourceLabel,
    String? notes,
  }) => ImportDomainSelectionResult(
    spec: spec ?? this.spec,
    sourceLabel: sourceLabel ?? this.sourceLabel,
    notes: notes ?? this.notes,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ImportDomainSelectionResult &&
          other.spec == spec &&
          other.sourceLabel == sourceLabel &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(spec, sourceLabel, notes);
}

/// Ouvre la boîte de dialogue modale d'import d'une [DomainDesignSpec] et
/// retourne le [ImportDomainSelectionResult] choisi, ou `null` en cas d'annulation.
Future<ImportDomainSelectionResult?> showImportDomainDesignDialog(
  BuildContext context, {
  DomainDesignImporter? importer,
  String? initialSpecForgeWorkspacePath,
}) => showDialog<ImportDomainSelectionResult>(
  context: context,
  barrierDismissible: false,
  builder: (_) => ImportDomainDesignDialog(
    importer: importer ?? const DomainDesignImporter(),
    initialSpecForgeWorkspacePath: initialSpecForgeWorkspacePath,
  ),
);

/// Dialogue interactif permettant d'importer une [DomainDesignSpec] selon 3 modes :
/// workspace `SuperSpecForge`, fichier `.domain-design.json` ou collage JSON.
class ImportDomainDesignDialog extends StatefulWidget {
  /// Crée le dialogue d'import Design.
  const ImportDomainDesignDialog({
    this.importer = const DomainDesignImporter(),
    this.initialSpecForgeWorkspacePath,
    super.key,
  });

  /// Service d'import et de validation des spécifications Design.
  final DomainDesignImporter importer;

  /// Chemin initial optionnel vers le dossier Workspace `SuperSpecForge`.
  final String? initialSpecForgeWorkspacePath;

  @override
  State<ImportDomainDesignDialog> createState() =>
      _ImportDomainDesignDialogState();
}

class _ImportDomainDesignDialogState extends State<ImportDomainDesignDialog> {
  ImportDomainSourceMode _mode = ImportDomainSourceMode.workspace;

  late final TextEditingController _workspacePathController;
  late final TextEditingController _filePathController;
  late final TextEditingController _pasteJsonController;
  late final TextEditingController _notesController;

  bool _busy = false;

  // État du mode Workspace SuperSpecForge.
  List<SpecForgeCatalogDomainSummary> _discoveredDomains =
      const <SpecForgeCatalogDomainSummary>[];
  bool _hasExploredWorkspace = false;
  SpecForgeCatalogDomainSummary? _selectedWorkspaceDomain;
  String? _selectedSnapshotId;
  DomainDesignSpec? _workspaceSpec;
  String? _workspaceError;

  // État du mode Fichier .domain-design.json.
  DomainDesignSpec? _fileSpec;
  String? _fileError;

  // État du mode Coller le JSON.
  DomainDesignSpec? _pasteSpec;
  String? _pasteError;

  @override
  void initState() {
    super.initState();
    final initialWs = widget.initialSpecForgeWorkspacePath?.trim();
    _workspacePathController = TextEditingController(
      text: (initialWs != null && initialWs.isNotEmpty)
          ? initialWs
          : _defaultSpecForgeWorkspacePath(),
    );
    _filePathController = TextEditingController();
    _pasteJsonController = TextEditingController();
    _notesController = TextEditingController();
  }

  @override
  void dispose() {
    _workspacePathController.dispose();
    _filePathController.dispose();
    _pasteJsonController.dispose();
    _notesController.dispose();
    super.dispose();
  }

  DomainDesignSpec? get _activeSpec => switch (_mode) {
    ImportDomainSourceMode.workspace => _workspaceSpec,
    ImportDomainSourceMode.file => _fileSpec,
    ImportDomainSourceMode.paste => _pasteSpec,
  };

  String? get _activeError => switch (_mode) {
    ImportDomainSourceMode.workspace => _workspaceError,
    ImportDomainSourceMode.file => _fileError,
    ImportDomainSourceMode.paste => _pasteError,
  };

  String _resolveSourceLabel(DomainDesignSpec spec) {
    switch (_mode) {
      case ImportDomainSourceMode.workspace:
        final wsPath = _workspacePathController.text.trim();
        final domain = _selectedWorkspaceDomain;
        if (domain == null) {
          return wsPath.isNotEmpty ? wsPath : spec.domain.domainCode;
        }
        if (_selectedSnapshotId != null) {
          final snap = domain.snapshots
              .where((s) => s.id == _selectedSnapshotId)
              .firstOrNull;
          final snapLabel = snap != null
              ? 'Itération ${snap.iterationNumber} — ${snap.label}'
              : _selectedSnapshotId!;
          return '$wsPath (${domain.domainCode} · $snapLabel)';
        }
        return '$wsPath (${domain.domainCode} · état courant)';
      case ImportDomainSourceMode.file:
        final path = _filePathController.text.trim();
        return path.isNotEmpty ? path : '${spec.domain.domainCode}.domain-design.json';
      case ImportDomainSourceMode.paste:
        return 'Presse-papiers JSON (${spec.domain.domainCode})';
    }
  }

  String _formatErrorMessage(Object error) {
    if (error is FormatException) return error.message;
    if (error is FileSystemException) {
      final pathPart = error.path != null ? ' (${error.path})' : '';
      return '${error.message}$pathPart';
    }
    return '$error';
  }

  Future<void> _exploreWorkspace() async {
    final rawPath = _workspacePathController.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _workspaceError =
            'Veuillez saisir le chemin du dossier Workspace SuperSpecForge.';
        _discoveredDomains = const <SpecForgeCatalogDomainSummary>[];
        _selectedWorkspaceDomain = null;
        _selectedSnapshotId = null;
        _workspaceSpec = null;
        _hasExploredWorkspace = false;
      });
      return;
    }

    setState(() {
      _busy = true;
      _workspaceError = null;
      _workspaceSpec = null;
    });

    try {
      final domains = await widget.importer.inspectSpecForgeWorkspace(
        Directory(rawPath),
      );
      if (!mounted) return;

      if (domains.isEmpty) {
        setState(() {
          _discoveredDomains = const <SpecForgeCatalogDomainSummary>[];
          _selectedWorkspaceDomain = null;
          _selectedSnapshotId = null;
          _hasExploredWorkspace = true;
          _workspaceError =
              'Aucun domaine trouvé dans « $rawPath » (attendu : domains/catalog.json).';
        });
        return;
      }

      final previousCode = _selectedWorkspaceDomain?.domainCode;
      final nextSelected =
          domains.where((d) => d.domainCode == previousCode).firstOrNull ??
          domains.first;
      final validSnapshotId = nextSelected.snapshots.any(
        (s) => s.id == _selectedSnapshotId,
      )
          ? _selectedSnapshotId
          : null;

      final spec = await widget.importer.importFromSpecForgeWorkspace(
        workspaceDirectory: Directory(rawPath),
        domainIdOrCode: nextSelected.domainCode,
        snapshotId: validSnapshotId,
      );
      if (!mounted) return;

      setState(() {
        _discoveredDomains = domains;
        _selectedWorkspaceDomain = nextSelected;
        _selectedSnapshotId = validSnapshotId;
        _workspaceSpec = spec;
        _hasExploredWorkspace = true;
        _workspaceError = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _discoveredDomains = const <SpecForgeCatalogDomainSummary>[];
        _selectedWorkspaceDomain = null;
        _selectedSnapshotId = null;
        _workspaceSpec = null;
        _hasExploredWorkspace = true;
        _workspaceError = _formatErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _selectWorkspaceDomain(
    SpecForgeCatalogDomainSummary domain, {
    String? snapshotId,
  }) async {
    final rawPath = _workspacePathController.text.trim();
    if (rawPath.isEmpty) return;

    setState(() {
      _selectedWorkspaceDomain = domain;
      _selectedSnapshotId = snapshotId;
      _busy = true;
      _workspaceError = null;
    });

    try {
      final spec = await widget.importer.importFromSpecForgeWorkspace(
        workspaceDirectory: Directory(rawPath),
        domainIdOrCode: domain.domainCode,
        snapshotId: snapshotId,
      );
      if (!mounted) return;
      setState(() {
        _workspaceSpec = spec;
        _workspaceError = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _workspaceSpec = null;
        _workspaceError = _formatErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  Future<void> _loadBundleFilePreview() async {
    final rawPath = _filePathController.text.trim();
    if (rawPath.isEmpty) {
      setState(() {
        _fileSpec = null;
        _fileError =
            'Veuillez indiquer le chemin complet d’un fichier .domain-design.json.';
      });
      return;
    }

    setState(() {
      _busy = true;
      _fileError = null;
    });

    try {
      final spec = await widget.importer.importFromBundleFile(File(rawPath));
      if (!mounted) return;
      setState(() {
        _fileSpec = spec;
        _fileError = null;
      });
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _fileSpec = null;
        _fileError = _formatErrorMessage(e);
      });
    } finally {
      if (mounted) {
        setState(() => _busy = false);
      }
    }
  }

  void _onPasteJsonChanged(String rawJson) {
    final trimmed = rawJson.trim();
    if (trimmed.isEmpty) {
      setState(() {
        _pasteSpec = null;
        _pasteError = null;
      });
      return;
    }
    try {
      final parsed = widget.importer.parseBundleJsonString(trimmed);
      setState(() {
        _pasteSpec = parsed;
        _pasteError = null;
      });
    } on Object catch (e) {
      setState(() {
        _pasteSpec = null;
        _pasteError = _formatErrorMessage(e);
      });
    }
  }

  Future<void> _pasteFromClipboard() async {
    try {
      final data = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted) return;
      final text = data?.text ?? '';
      if (text.trim().isEmpty) {
        setState(() {
          _pasteSpec = null;
          _pasteError = 'Le presse-papiers ne contient aucun texte JSON.';
        });
        return;
      }
      _pasteJsonController.text = text;
      _onPasteJsonChanged(text);
    } on Object catch (e) {
      if (!mounted) return;
      setState(() {
        _pasteSpec = null;
        _pasteError = _formatErrorMessage(e);
      });
    }
  }

  void _confirmImport() {
    final spec = _activeSpec;
    if (spec == null || _busy) return;
    Navigator.of(context).pop(
      ImportDomainSelectionResult(
        spec: spec,
        sourceLabel: _resolveSourceLabel(spec),
        notes: _notesController.text.trim(),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final screenSize = MediaQuery.sizeOf(context);
    final maxDialogWidth = math.max(320.0, math.min(760.0, screenSize.width - 32));
    final maxDialogHeight = math.max(
      360.0,
      math.min(680.0, screenSize.height - 32),
    );

    final activeSpec = _activeSpec;
    final activeError = _activeError;

    return Dialog(
      insetPadding: const EdgeInsets.all(16),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: maxDialogWidth,
          maxHeight: maxDialogHeight,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildDialogHeader(theme, colors),
            const Divider(height: 1),
            Flexible(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    _buildModeSelector(),
                    const SizedBox(height: 16),
                    if (_busy) ...[
                      const LinearProgressIndicator(),
                      const SizedBox(height: 12),
                    ],
                    switch (_mode) {
                      ImportDomainSourceMode.workspace =>
                        _buildWorkspaceModeSection(theme, colors),
                      ImportDomainSourceMode.file => _buildFileModeSection(
                        theme,
                        colors,
                      ),
                      ImportDomainSourceMode.paste => _buildPasteModeSection(
                        theme,
                        colors,
                      ),
                    },
                    if (activeError != null) ...[
                      const SizedBox(height: 16),
                      _buildErrorBanner(theme, colors, activeError),
                    ],
                    if (activeSpec != null) ...[
                      const SizedBox(height: 16),
                      _buildSpecSummaryBanner(theme, colors, activeSpec),
                    ],
                    const SizedBox(height: 16),
                    TextField(
                      key: const ValueKey('import-notes-field'),
                      controller: _notesController,
                      minLines: 1,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes d’import (optionnel)',
                        hintText:
                            'Ex. Synchronisation initiale du sprint 3 ou correctif contrat DTO…',
                        prefixIcon: Icon(Icons.sticky_note_2_outlined, size: 18),
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
              child: Wrap(
                alignment: WrapAlignment.end,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 10,
                runSpacing: 8,
                children: [
                  TextButton(
                    key: const ValueKey('cancel-import-domain-btn'),
                    onPressed: _busy
                        ? null
                        : () => Navigator.of(context).pop(),
                    child: const Text('Annuler'),
                  ),
                  FilledButton.icon(
                    key: const ValueKey('confirm-import-domain-btn'),
                    onPressed: (activeSpec != null && !_busy)
                        ? _confirmImport
                        : null,
                    icon: const Icon(Icons.download_done_rounded, size: 18),
                    label: const Text('Importer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDialogHeader(ThemeData theme, ColorScheme colors) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
    color: colors.surfaceContainerLow,
    child: Row(
      children: [
        Icon(Icons.architecture_rounded, color: colors.primary),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Importer une spécification Design de domaine',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                'Chargez la couche Design en lecture seule depuis SuperSpecForge ou un bundle .domain-design.json.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
        IconButton(
          tooltip: 'Fermer',
          onPressed: _busy ? null : () => Navigator.of(context).pop(),
          icon: const Icon(Icons.close_rounded),
        ),
      ],
    ),
  );

  Widget _buildModeSelector() => Wrap(
    spacing: 8,
    runSpacing: 8,
    children: <Widget>[
      ChoiceChip(
        key: const ValueKey('import-mode-workspace'),
        avatar: const Icon(Icons.folder_special_outlined, size: 18),
        label: const Text('Workspace SuperSpecForge'),
        selected: _mode == ImportDomainSourceMode.workspace,
        onSelected: (selected) {
          if (selected) {
            setState(() => _mode = ImportDomainSourceMode.workspace);
          }
        },
      ),
      ChoiceChip(
        key: const ValueKey('import-mode-file'),
        avatar: const Icon(Icons.insert_drive_file_outlined, size: 18),
        label: const Text('Fichier .domain-design.json'),
        selected: _mode == ImportDomainSourceMode.file,
        onSelected: (selected) {
          if (selected) {
            setState(() => _mode = ImportDomainSourceMode.file);
          }
        },
      ),
      ChoiceChip(
        key: const ValueKey('import-mode-paste'),
        avatar: const Icon(Icons.content_paste_rounded, size: 18),
        label: const Text('Coller le JSON'),
        selected: _mode == ImportDomainSourceMode.paste,
        onSelected: (selected) {
          if (selected) {
            setState(() => _mode = ImportDomainSourceMode.paste);
          }
        },
      ),
    ],
  );

  Widget _buildWorkspaceModeSection(ThemeData theme, ColorScheme colors) {
    final selectedDomain = _selectedWorkspaceDomain;
    final seenSnapshotIds = <String>{};
    final sortedSnapshots = selectedDomain == null
        ? const <ImportedSnapshotMeta>[]
        : (<ImportedSnapshotMeta>[
            for (final snap in selectedDomain.snapshots)
              if (seenSnapshotIds.add(snap.id)) snap,
          ]..sort((a, b) => b.iterationNumber.compareTo(a.iterationNumber)));

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        LayoutBuilder(
          builder: (context, constraints) {
            final compact = constraints.maxWidth < 460;
            final textField = TextField(
              key: const ValueKey('import-workspace-path-field'),
              controller: _workspacePathController,
              onSubmitted: (_) => _exploreWorkspace(),
              decoration: const InputDecoration(
                labelText: 'Dossier Workspace SuperSpecForge',
                hintText: r'C:\Users\...\ .super_spec_forge',
                prefixIcon: Icon(Icons.folder_open_rounded, size: 18),
                border: OutlineInputBorder(),
                isDense: true,
              ),
            );
            final exploreButton = FilledButton.tonalIcon(
              key: const ValueKey('import-explore-workspace-btn'),
              onPressed: _busy ? null : _exploreWorkspace,
              icon: const Icon(Icons.travel_explore_rounded, size: 18),
              label: const Text('Explorer'),
            );
            if (compact) {
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  textField,
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerRight,
                    child: exploreButton,
                  ),
                ],
              );
            }
            return Row(
              children: [
                Expanded(child: textField),
                const SizedBox(width: 10),
                exploreButton,
              ],
            );
          },
        ),
        const SizedBox(height: 12),
        if (!_hasExploredWorkspace && _discoveredDomains.isEmpty)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: colors.outlineVariant),
            ),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Cliquez sur « Explorer » pour inspecter domains/catalog.json et lister les domaines fonctionnels disponibles.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ),
          )
        else if (_discoveredDomains.isNotEmpty) ...[
          Text(
            'Domaines découverts (${_discoveredDomains.length})',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 8),
          for (final domain in _discoveredDomains) ...[
            _buildDomainSummaryCard(
              theme: theme,
              colors: colors,
              domain: domain,
              isSelected: selectedDomain?.domainCode == domain.domainCode,
            ),
            const SizedBox(height: 8),
          ],
          if (selectedDomain != null) ...[
            const SizedBox(height: 4),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: colors.outlineVariant),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                    'Version à importer pour « ${selectedDomain.name} »',
                    style: theme.textTheme.labelLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 8),
                  InputDecorator(
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                      isDense: true,
                      contentPadding: EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                    ),
                    child: DropdownButtonHideUnderline(
                      child: DropdownButton<String?>(
                        key: const ValueKey('import-snapshot-dropdown'),
                        isExpanded: true,
                        value: _selectedSnapshotId,
                        items: <DropdownMenuItem<String?>>[
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('État courant du domaine'),
                          ),
                          for (final snap in sortedSnapshots)
                            DropdownMenuItem<String?>(
                              value: snap.id,
                              child: Text(
                                'Itération ${snap.iterationNumber} — ${snap.label} (${_formatSnapshotDate(snap.createdAt)})',
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                        ],
                        onChanged: _busy
                            ? null
                            : (nextSnapId) => _selectWorkspaceDomain(
                                selectedDomain,
                                snapshotId: nextSnapId,
                              ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ],
      ],
    );
  }

  Widget _buildDomainSummaryCard({
    required ThemeData theme,
    required ColorScheme colors,
    required SpecForgeCatalogDomainSummary domain,
    required bool isSelected,
  }) => Material(
    key: ValueKey('import-domain-card-${domain.domainCode}'),
    color: isSelected
        ? colors.primaryContainer.withValues(alpha: 0.45)
        : colors.surfaceContainerLow,
    shape: RoundedRectangleBorder(
      borderRadius: BorderRadius.circular(10),
      side: BorderSide(
        color: isSelected ? colors.primary : colors.outlineVariant,
        width: isSelected ? 1.5 : 1,
      ),
    ),
    child: InkWell(
      borderRadius: BorderRadius.circular(10),
      onTap: _busy
          ? null
          : () => _selectWorkspaceDomain(domain, snapshotId: null),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Wrap(
              spacing: 8,
              runSpacing: 6,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Icon(
                  isSelected
                      ? Icons.radio_button_checked_rounded
                      : Icons.radio_button_off_rounded,
                  size: 18,
                  color: isSelected ? colors.primary : colors.onSurfaceVariant,
                ),
                Text(
                  domain.name,
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                _SmallPillBadge(
                  label: domain.domainCode,
                  backgroundColor: colors.surfaceContainerHighest,
                  foregroundColor: colors.onSurfaceVariant,
                  monospace: true,
                ),
                if (!domain.isActive)
                  _SmallPillBadge(
                    label: 'Inactif',
                    backgroundColor: colors.errorContainer,
                    foregroundColor: colors.onErrorContainer,
                  ),
              ],
            ),
            if (domain.description.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                domain.description.trim(),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _SmallPillBadge(
                  label: '${domain.modelsCount} modèles',
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                ),
                _SmallPillBadge(
                  label: '${domain.useCasesCount} Use Cases',
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                ),
                _SmallPillBadge(
                  label: '${domain.snapshots.length} snapshots',
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                ),
              ],
            ),
          ],
        ),
      ),
    ),
  );

  Widget _buildFileModeSection(ThemeData theme, ColorScheme colors) =>
      LayoutBuilder(
        builder: (context, constraints) {
          final compact = constraints.maxWidth < 460;
          final pathField = TextField(
            key: const ValueKey('import-file-path-field'),
            controller: _filePathController,
            onSubmitted: (_) => _loadBundleFilePreview(),
            decoration: const InputDecoration(
              labelText: 'Chemin du fichier .domain-design.json',
              hintText: r'C:\exports\billing-core.domain-design.json',
              prefixIcon: Icon(Icons.description_outlined, size: 18),
              border: OutlineInputBorder(),
              isDense: true,
            ),
          );
          final loadButton = FilledButton.tonalIcon(
            key: const ValueKey('import-load-file-btn'),
            onPressed: _busy ? null : _loadBundleFilePreview,
            icon: const Icon(Icons.file_open_outlined, size: 18),
            label: const Text('Charger l’aperçu'),
          );
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              if (compact) ...[
                pathField,
                const SizedBox(height: 8),
                Align(alignment: Alignment.centerRight, child: loadButton),
              ] else
                Row(
                  children: [
                    Expanded(child: pathField),
                    const SizedBox(width: 10),
                    loadButton,
                  ],
                ),
              const SizedBox(height: 8),
              Text(
                'Indiquez un bundle portable exporté depuis SuperSpecForge (contrat super_spec_forge.domain_design_spec v1).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          );
        },
      );

  Widget _buildPasteModeSection(ThemeData theme, ColorScheme colors) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 8,
        runSpacing: 8,
        children: [
          Text(
            'Contenu JSON du bundle (.domain-design.json)',
            style: theme.textTheme.labelLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          OutlinedButton.icon(
            key: const ValueKey('import-paste-clipboard-btn'),
            onPressed: _busy ? null : _pasteFromClipboard,
            icon: const Icon(Icons.content_paste_go_rounded, size: 16),
            label: const Text('Coller le presse-papiers'),
          ),
        ],
      ),
      const SizedBox(height: 8),
      TextField(
        key: const ValueKey('import-paste-json-field'),
        controller: _pasteJsonController,
        onChanged: _onPasteJsonChanged,
        minLines: 6,
        maxLines: 10,
        style: theme.textTheme.bodySmall?.copyWith(fontFamily: 'monospace'),
        decoration: const InputDecoration(
          hintText: '{\n  "format": "super_spec_forge.domain_design_spec",\n  ...\n}',
          border: OutlineInputBorder(),
          alignLabelWithHint: true,
        ),
      ),
    ],
  );

  Widget _buildErrorBanner(
    ThemeData theme,
    ColorScheme colors,
    String message,
  ) => Container(
    key: const ValueKey('import-error-banner'),
    padding: const EdgeInsets.all(12),
    decoration: BoxDecoration(
      color: colors.errorContainer.withValues(alpha: 0.65),
      borderRadius: BorderRadius.circular(10),
      border: Border.all(color: colors.error),
    ),
    child: Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Icon(Icons.error_outline_rounded, color: colors.error, size: 20),
        const SizedBox(width: 10),
        Expanded(
          child: SelectableText(
            message,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onErrorContainer,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    ),
  );

  Widget _buildSpecSummaryBanner(
    ThemeData theme,
    ColorScheme colors,
    DomainDesignSpec spec,
  ) {
    final isDark = colors.brightness == Brightness.dark;
    final accentFg = isDark ? Colors.teal.shade200 : Colors.teal.shade900;
    final accentBg = Colors.teal.withValues(alpha: isDark ? 0.20 : 0.10);
    final accentBorder = Colors.teal.withValues(alpha: isDark ? 0.50 : 0.35);

    return Container(
      key: const ValueKey('import-spec-summary-banner'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: accentBg,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accentBorder),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Icon(Icons.verified_rounded, size: 18, color: accentFg),
              Text(
                spec.domain.name,
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: accentFg,
                ),
              ),
              _SmallPillBadge(
                label: spec.domain.domainCode,
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
                monospace: true,
              ),
              _SmallPillBadge(
                label: spec.sourceKind.label,
                backgroundColor: colors.primaryContainer,
                foregroundColor: colors.onPrimaryContainer,
              ),
              if (spec.snapshotMeta != null)
                _SmallPillBadge(
                  label:
                      'Itération ${spec.snapshotMeta!.iterationNumber} — ${spec.snapshotMeta!.label}',
                  backgroundColor: colors.tertiaryContainer,
                  foregroundColor: colors.onTertiaryContainer,
                ),
              if (spec.domain.techStack != null)
                _SmallPillBadge(
                  label: spec.domain.techStack!.name,
                  backgroundColor: colors.secondaryContainer,
                  foregroundColor: colors.onSecondaryContainer,
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: [
              _SmallPillBadge(
                label: '${spec.models.length} Modèles',
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
              ),
              _SmallPillBadge(
                label: '${spec.valueObjects.length} Value Objects',
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
              ),
              _SmallPillBadge(
                label: '${spec.useCases.length} Use Cases',
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
              ),
              _SmallPillBadge(
                label: '${spec.sagas.length} Sagas',
                backgroundColor: colors.surface,
                foregroundColor: colors.onSurface,
              ),
              if (spec.dtos.isNotEmpty || spec.messages.isNotEmpty)
                _SmallPillBadge(
                  label:
                      '${spec.dtos.length} DTO · ${spec.messages.length} Messages',
                  backgroundColor: colors.surface,
                  foregroundColor: colors.onSurface,
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _SmallPillBadge extends StatelessWidget {
  const _SmallPillBadge({
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    this.monospace = false,
  });

  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final bool monospace;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
    decoration: BoxDecoration(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(999),
    ),
    child: Text(
      label,
      style: Theme.of(context).textTheme.labelSmall?.copyWith(
        color: foregroundColor,
        fontWeight: FontWeight.w600,
        fontFamily: monospace ? 'monospace' : null,
      ),
    ),
  );
}

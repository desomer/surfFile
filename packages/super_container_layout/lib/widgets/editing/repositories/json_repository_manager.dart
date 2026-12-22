/// Gestionnaire et éditeur visuel des repositories JSON ([JsonRepositoryManager]).
library;

import 'dart:convert';
import 'package:super_container_layout/services/platform/platform_io.dart';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../../../services/repositories/json_repository_store.dart';
import '../../../services/repositories/json_repository_scope.dart';
import '../../../theme/appearance.dart';
import '../dialogs/editor_dialog.dart';
import '../dialogs/editor_dialog_header.dart';
import '../overlay/editor_zoom.dart';
import '../datasources/datasource_manager.dart';
import '../providers/data_provider_manager.dart';
import 'calculated_attributes_dialog.dart';
import 'floating_repository_editor.dart';
import 'repository_schema_dialog.dart';
import '../../appearance/appearance_scope.dart';

/// Boîte de dialogue de gestion et d'édition des documents du [JsonRepositoryStore].
class JsonRepositoryManager extends StatefulWidget {
  const JsonRepositoryManager({
    this.store,
    this.appearance,
    this.initialRepositoryId,
    super.key,
  });

  static const _preferredWidth = AlwaysStoppedAnimation<double>(900);
  static int _openCount = 0;

  /// Indique si au moins une boîte de dialogue [JsonRepositoryManager] est actuellement ouverte.
  static bool get isOpen => _openCount > 0;

  final JsonRepositoryStore? store;
  final ValueNotifier<Appearance>? appearance;
  final String? initialRepositoryId;

  static Future<void> show(
    BuildContext context, {
    String? initialRepositoryId,
  }) async {
    final store = JsonRepositoryScope.maybeOf(context);
    final appearance = AppearanceScope.controllerOf(context);
    final zoom = EditorZoomScope.controllerOf(context);
    _openCount++;
    try {
      await showEditorDialog<void>(
        context: context,
        target: zoom?.contentContext,
        preferredWidth: _preferredWidth,
        barrierDismissible: false,
        builder: (_) => JsonRepositoryManager(
          store: store,
          appearance: appearance,
          initialRepositoryId: initialRepositoryId,
        ),
      );
    } finally {
      if (_openCount > 0) _openCount--;
    }
  }

  @override
  State<JsonRepositoryManager> createState() => _JsonRepositoryManagerState();
}

class _JsonRepositoryManagerState extends State<JsonRepositoryManager> {
  final _folder = TextEditingController();
  final _text = TextEditingController();
  JsonRepositoryStore? _store;
  _OwnedStore? _ownedStore;
  List<String> _names = [];
  String? _selected;
  String? _selectedId;
  String _savedText = '';
  String? _error;
  String? _notice;
  bool _busy = false;
  bool _confirming = false;
  bool get _dirty => _selected != null && _text.text != _savedText;

  @override
  void initState() {
    super.initState();
    _text.addListener(_edited);
    _run(() async {
      final store = widget.store ?? JsonRepositoryStore.defaultStore();
      if (widget.store == null) _ownedStore = _OwnedStore(store);
      _folder.text = store.directory.path;
      await _loadDirectory(store, initialId: widget.initialRepositoryId);
    });
  }

  void _edited() => setState(() => _notice = null);

  @override
  void dispose() {
    _store?.removeListener(_repositoryChanged);
    _ownedStore?.release();
    _folder.dispose();
    _text.removeListener(_edited);
    _text.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() operation) async {
    if (_busy) return;
    setState(() {
      _busy = true;
      _error = null;
      _notice = null;
    });
    try {
      await operation();
    } on FileSystemException catch (error) {
      if (mounted) {
        setState(() => _error = 'Erreur de fichier : ${error.message}');
      }
    } on FormatException catch (error) {
      if (mounted) setState(() => _error = error.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<bool> _discard() async {
    if (!_dirty) return true;
    if (_confirming) return false;
    _confirming = true;
    final result = await showEditorDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Modifications non enregistrées'),
        content: const Text('Abandonner les modifications du repository ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Conserver'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Abandonner'),
          ),
        ],
      ),
    );
    _confirming = false;
    return result == true && mounted;
  }

  Future<void> _loadDirectory(
    JsonRepositoryStore store, {
    String? initialId,
  }) async {
    final names = await store.list();
    String? preselectedName;
    String? preselectedId;
    String preselectedText = '';
    if (initialId != null && initialId.isNotEmpty) {
      final catalog = await store.catalog();
      final match = catalog.where((entry) => entry.id == initialId).firstOrNull;
      if (match != null) {
        preselectedName = match.name;
        preselectedId = match.id;
        preselectedText = await store.read(match.name);
      }
    }
    if (!mounted) return;
    _store?.removeListener(_repositoryChanged);
    store.addListener(_repositoryChanged);
    setState(() {
      _store = store;
      _names = names;
      _selected = preselectedName;
      _selectedId = preselectedId;
      _savedText = preselectedText;
      _text.text = preselectedText;
    });
  }

  void _repositoryChanged() {
    if (_busy || !mounted) return;
    if (_dirty) {
      setState(
        () => _error =
            'Le repository a changé. Enregistrez ou rechargez votre saisie.',
      );
      return;
    }
    _run(() async {
      final names = await _store!.list();
      final id = _selectedId;
      final catalog = id == null ? null : await _store!.catalog();
      final selected = catalog?.where((entry) => entry.id == id).firstOrNull;
      final text = selected == null ? null : await _store!.read(selected.name);
      if (!mounted) return;
      setState(() {
        _names = names;
        _selected = selected?.name;
        _selectedId = selected?.id;
        _savedText = text ?? '';
        _text.text = _savedText;
      });
    });
  }

  Future<void> _changeDirectory() async {
    if (!await _discard() || !mounted) return;
    await _run(() async {
      final path = _folder.text.trim();
      if (path.isEmpty) {
        throw const FormatException('Indiquez un dossier de repositories.');
      }
      final shared = widget.store;
      if (shared != null &&
          Directory(path).absolute.path == shared.directory.absolute.path) {
        await _loadDirectory(shared);
        _ownedStore?.release();
        _ownedStore = null;
      } else {
        final store = JsonRepositoryStore(Directory(path));
        try {
          await _loadDirectory(store);
          _ownedStore?.release();
          _ownedStore = _OwnedStore(store);
        } on FileSystemException {
          store.dispose();
          rethrow;
        }
      }
    });
  }

  Future<void> _select(String name, {bool reloadPersistent = false}) async {
    if (!await _discard() || !mounted) return;
    await _run(() async {
      final id = await _store!.idOf(name);
      if (reloadPersistent && _store!.isPersistentRepository(id)) {
        await _store!.loadRepository(id);
      }
      final text = await _store!.read(name);
      if (!mounted) return;
      setState(() {
        _selected = name;
        _selectedId = id;
        _savedText = text;
        _text.text = text;
      });
    });
  }

  Future<String?> _askName({String? current}) => showEditorDialog<String>(
    context: context,
    builder: (_) => _RepositoryNameDialog(current: current),
  );

  Future<void> _create() async {
    if (!await _discard() || !mounted) return;
    final name = await _askName();
    if (name == null || !mounted) return;
    await _run(() async {
      await _store!.create(name);
      final names = await _store!.list();
      final text = await _store!.read(name);
      final id = await _store!.idOf(name);
      if (!mounted) return;
      setState(() {
        _names = names;
        _selected = name;
        _selectedId = id;
        _savedText = text;
        _text.text = text;
        _notice = 'Repository créé.';
      });
    });
  }

  Future<void> _rename() async {
    final name = await _askName(current: _selected);
    if (name == null || !mounted) return;
    await _run(() async {
      await _store!.rename(_selected!, name);
      final names = await _store!.list();
      if (!mounted) return;
      setState(() {
        _selected = name;
        _names = names;
        _notice = 'Repository renommé.';
      });
    });
  }

  Future<void> _delete([String? target]) async {
    final name = target ?? _selected;
    if (name == null || _busy || _confirming || _store == null) return;
    final appearance =
        (widget.appearance ?? AppearanceScope.controllerOf(context))?.value;
    var inUse = false;
    await _run(() async {
      inUse = await _store!.isRepositoryInUse(name, appearance: appearance);
      if (inUse) {
        final provider = _store!.providers.providerUsing(
          await _store!.idOf(name),
        );
        throw FormatException(
          provider == null
              ? 'Impossible de supprimer « $name » : '
                    'ce repository est encore utilisé par un bind de '
                    'l’application.'
              : 'Impossible de supprimer « $name » : '
                    'ce repository est utilisé par le provider '
                    '« ${provider.label} ».',
        );
      }
    });
    if (inUse || _error != null || !mounted) return;
    _confirming = true;
    final confirmed = await showEditorDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Supprimer le repository ?'),
        content: Text('Supprimer définitivement « $name » ($name.json) ?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('repository-confirm-delete'),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    _confirming = false;
    if (confirmed != true || !mounted) return;
    await _run(() async {
      final currentAppearance =
          (widget.appearance ?? AppearanceScope.controllerOf(context))?.value;
      await _store!.delete(name, appearance: currentAppearance);
      final names = await _store!.list();
      if (!mounted) return;
      final removedSelected =
          _selected != null && _selected!.toLowerCase() == name.toLowerCase();
      setState(() {
        _names = names;
        if (removedSelected) {
          _selected = null;
          _selectedId = null;
          _savedText = '';
          _text.clear();
        }
        _notice = 'Repository supprimé.';
      });
    });
  }

  Future<void> _save() => _run(() async {
    final text = _text.text;
    await _store!.save(_selected!, text, expectedText: _savedText);
    if (!mounted) return;
    setState(() {
      _savedText = text;
      _notice = 'Repository enregistré.';
    });
  });

  Future<void> _openCalculatedAttributes() async {
    if (_selected == null || _selectedId == null || _store == null || _busy) {
      return;
    }
    await CalculatedAttributesDialog.show(
      context,
      store: _store!,
      repositoryId: _selectedId!,
      repositoryName: _selected,
    );
  }

  Future<void> _openSchemaDialog() async {
    if (_selected == null || _selectedId == null || _store == null || _busy) {
      return;
    }
    await RepositorySchemaDialog.show(
      context,
      store: _store!,
      repositoryId: _selectedId!,
      repositoryName: _selected,
    );
    if (mounted) setState(() {});
  }

  Future<void> _openFloatingEditor() async {
    if (_selected == null || _selectedId == null || _store == null || _busy) {
      return;
    }
    if (_dirty) {
      final choice = await showEditorDialog<String>(
        context: context,
        builder: (context) => AlertDialog(
          title: const Text('Modifications non enregistrées'),
          content: const Text(
            'Enregistrer ou abandonner la saisie avant d’ouvrir l’éditeur ?',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(context, 'cancel'),
              child: const Text('Annuler'),
            ),
            TextButton(
              onPressed: () => Navigator.pop(context, 'discard'),
              child: const Text('Abandonner'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(context, 'save'),
              child: const Text('Enregistrer'),
            ),
          ],
        ),
      );
      if (!mounted || choice == null || choice == 'cancel') return;
      if (choice == 'save') {
        await _save();
        if (!mounted || _dirty || _error != null) return;
      } else {
        _text.text = _savedText;
        await _select(_selected!, reloadPersistent: false);
        if (!mounted || _error != null) return;
      }
    }
    final owned = _ownedStore;
    owned?.retain();
    final opened = openFloatingRepositoryEditor(
      context,
      store: _store!,
      repositoryId: _selectedId!,
      name: _selected!,
      text: _savedText,
      onClosed: owned?.release,
    );
    if (!opened) owned?.release();
  }

  void _format() {
    try {
      final value = jsonDecode(_text.text);
      _text.text = '${const JsonEncoder.withIndent('  ').convert(value)}\n';
      setState(() => _error = null);
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  Future<void> _close() async {
    if (_busy || !await _discard() || !mounted) return;
    setState(() {
      _selected = null;
    });
    // Let PopScope observe the clean state before popping.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) Navigator.pop(context);
    });
  }

  Future<void> _openProviders() =>
      DataProviderManager.show(context, store: _store);

  Future<void> _openDatasources() =>
      DatasourceManager.show(context, store: _store);

  Widget _repositories() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      FilledButton.icon(
        key: const ValueKey('repository-create'),
        onPressed: _busy || _store == null ? null : _create,
        icon: const Icon(Icons.add),
        label: const Text('Nouveau'),
      ),
      const SizedBox(height: 8),
      Expanded(
        child: _names.isEmpty
            ? const Text('Aucun repository dans ce dossier.')
            : ListView(
                children: [
                  for (final name in _names)
                    ListTile(
                      key: ValueKey('repository-entry-$name'),
                      title: Text(name),
                      subtitle: Text('$name.json'),
                      selected: name == _selected,
                      enabled: !_busy,
                      onTap: () => _select(name),
                      trailing: IconButton(
                        key: ValueKey('repository-delete-$name'),
                        tooltip: 'Supprimer',
                        onPressed: _busy ? null : () => _delete(name),
                        icon: const Icon(Icons.delete_outline),
                      ),
                    ),
                ],
              ),
      ),
    ],
  );

  Widget _editor() => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      if (_selected != null)
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          children: [
            Text('$_selected${_dirty ? ' *' : ''}'),
            TextButton.icon(
              key: const ValueKey('repository-open-floating'),
              onPressed: _busy ? null : _openFloatingEditor,
              icon: const Icon(Icons.open_in_new),
              label: const Text('Éditeur flottant'),
            ),
            IconButton(
              key: const ValueKey('repository-calculated-attributes'),
              tooltip: 'Champs calculés (JS)',
              visualDensity: VisualDensity.compact,
              onPressed: _busy ? null : _openCalculatedAttributes,
              icon: const Icon(Icons.functions, size: 18),
            ),
            IconButton(
              key: const ValueKey('repository-json-schema'),
              tooltip: _store?.jsonSchemaOf(_selectedId!) != null
                  ? 'JSON Schema (associé)'
                  : 'Associer un JSON Schema',
              visualDensity: VisualDensity.compact,
              onPressed: _busy ? null : _openSchemaDialog,
              icon: Icon(
                _store?.jsonSchemaOf(_selectedId!) != null
                    ? Icons.verified_outlined
                    : Icons.schema_outlined,
                size: 18,
                color: _store?.jsonSchemaOf(_selectedId!) != null
                    ? Theme.of(context).colorScheme.primary
                    : null,
              ),
            ),
            TextButton(
              onPressed: _busy ? null : _rename,
              child: const Text('Renommer'),
            ),
            TextButton(
              onPressed: _busy
                  ? null
                  : () => _select(_selected!, reloadPersistent: true),
              child: const Text('Recharger'),
            ),
            TextButton(
              onPressed: _busy ? null : _format,
              child: const Text('Formater'),
            ),
            TextButton(
              key: const ValueKey('repository-delete'),
              onPressed: _busy ? null : () => _delete(_selected!),
              child: const Text('Supprimer'),
            ),
          ],
        ),
      if (_selectedId != null) ...[
        Wrap(
          spacing: 12,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SelectableText(
              'ID technique : $_selectedId',
              key: const ValueKey('repository-id'),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            if (_store?.jsonSchemaOf(_selectedId!) != null)
              Text(
                '• JSON Schema actif',
                key: const ValueKey('repository-schema-badge'),
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.primary,
                ),
              ),
          ],
        ),
        const SizedBox(height: 8),
      ],
      Expanded(
        child: _selected == null
            ? const Center(child: Text('Sélectionnez ou créez un repository.'))
            : TextField(
                key: const ValueKey('repository-json'),
                controller: _text,
                readOnly: _busy,
                expands: true,
                maxLines: null,
                minLines: null,
                keyboardType: TextInputType.multiline,
                style: const TextStyle(fontFamily: 'monospace'),
                decoration: const InputDecoration(
                  labelText: 'Contenu JSON',
                  alignLabelWithHint: true,
                  border: OutlineInputBorder(),
                ),
              ),
      ),
    ],
  );

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !_busy && !_dirty,
    onPopInvokedWithResult: (didPop, _) {
      if (!didPop && !_busy) _close();
    },
    child: AlertDialog(
      insetPadding: const EdgeInsets.all(24),
      title: EditorDialogHeader(
        label: 'Repository',
        actions: [
          IconButton(
            key: const ValueKey('repository-providers'),
            tooltip: 'Providers (appels d’API alimentant les repositories)',
            // Hauteur du titre : n'agrandit pas l'en-tête des petites fenêtres.
            constraints: const BoxConstraints.tightFor(width: 32, height: 28),
            padding: EdgeInsets.zero,
            iconSize: 20,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: _busy || _store == null ? null : _openProviders,
            icon: const Icon(Icons.cloud_sync_outlined),
          ),
          IconButton(
            key: const ValueKey('repository-datasources'),
            tooltip: 'Datasources (providers SCRUD d’une même notion)',
            constraints: const BoxConstraints.tightFor(width: 32, height: 28),
            padding: EdgeInsets.zero,
            iconSize: 20,
            style: IconButton.styleFrom(
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
            onPressed: _busy || _store == null ? null : _openDatasources,
            icon: const Icon(Icons.dataset_outlined),
          ),
        ],
      ),
      content: SizedBox(
        width: 900,
        height: 560,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TextField(
              key: const ValueKey('repository-directory'),
              controller: _folder,
              enabled: !_busy,
              decoration: InputDecoration(
                labelText: 'Dossier des repositories',
                suffixIcon: IconButton(
                  tooltip: 'Charger le dossier',
                  onPressed: _busy ? null : _changeDirectory,
                  icon: const Icon(Icons.folder_open),
                ),
              ),
              onSubmitted: _busy ? null : (_) => _changeDirectory(),
            ),
            if (_store != null)
              Text('Dossier ouvert : ${_store!.directory.path}'),
            if (_busy) const LinearProgressIndicator(),
            if (_error != null)
              Text(
                _error!,
                key: const ValueKey('repository-error'),
                style: TextStyle(color: Theme.of(context).colorScheme.error),
              ),
            if (_notice != null) Text(_notice!),
            const SizedBox(height: 12),
            Expanded(
              child: LayoutBuilder(
                builder: (context, constraints) => constraints.maxWidth < 600
                    ? Column(
                        children: [
                          SizedBox(
                            height: math.min(130, constraints.maxHeight * .4),
                            child: _repositories(),
                          ),
                          const SizedBox(height: 8),
                          Expanded(child: _editor()),
                        ],
                      )
                    : Row(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          SizedBox(width: 220, child: _repositories()),
                          const SizedBox(width: 16),
                          Expanded(child: _editor()),
                        ],
                      ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: _busy ? null : _close,
          child: const Text('Fermer'),
        ),
        FilledButton(
          key: const ValueKey('repository-save'),
          onPressed: _busy || !_dirty ? null : _save,
          child: const Text('Enregistrer'),
        ),
      ],
    ),
  );
}

class _OwnedStore {
  _OwnedStore(this.store);

  final JsonRepositoryStore store;
  int _references = 1;

  void retain() => _references++;

  void release() {
    if (--_references == 0) store.dispose();
  }
}

class _RepositoryNameDialog extends StatefulWidget {
  const _RepositoryNameDialog({this.current});
  final String? current;

  @override
  State<_RepositoryNameDialog> createState() => _RepositoryNameDialogState();
}

class _RepositoryNameDialogState extends State<_RepositoryNameDialog> {
  late final _name = TextEditingController(text: widget.current);
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    super.dispose();
  }

  void _submit() {
    try {
      Navigator.pop(context, JsonRepositoryStore.validateName(_name.text));
    } on FormatException catch (error) {
      setState(() => _error = error.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
    title: Text(widget.current == null ? 'Nouveau repository' : 'Renommer'),
    content: TextField(
      key: const ValueKey('repository-name'),
      controller: _name,
      autofocus: true,
      onSubmitted: (_) => _submit(),
      decoration: InputDecoration(
        labelText: 'Nom du repository',
        helperText: 'Le fichier portera ce nom, suivi de .json.',
        errorText: _error,
      ),
    ),
    actions: [
      TextButton(
        onPressed: () => Navigator.pop(context),
        child: const Text('Annuler'),
      ),
      FilledButton(onPressed: _submit, child: const Text('Valider')),
    ],
  );
}

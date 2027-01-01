/// Fenêtre de création d'un projet à partir des domaines applicatifs
/// ([showProjectFromDomainsDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../services/domain_project_builder.dart';
import '../services/spec_forge_controller.dart';

/// Propose les objets métier des domaines et crée le projet qui les reprend.
/// Retourne `true` si le projet a été créé.
Future<bool> showProjectFromDomainsDialog(
  BuildContext context, {
  required SpecForgeController controller,
  String initialName = '',
  String initialIdea = '',
}) async =>
    await showDialog<bool>(
      context: context,
      builder: (_) => _ProjectFromDomainsDialog(
        controller: controller,
        initialName: initialName,
        initialIdea: initialIdea,
      ),
    ) ??
    false;

class _ProjectFromDomainsDialog extends StatefulWidget {
  const _ProjectFromDomainsDialog({
    required this.controller,
    required this.initialName,
    required this.initialIdea,
  });

  final SpecForgeController controller;
  final String initialName;
  final String initialIdea;

  @override
  State<_ProjectFromDomainsDialog> createState() =>
      _ProjectFromDomainsDialogState();
}

class _ProjectFromDomainsDialogState extends State<_ProjectFromDomainsDialog> {
  late final _name = TextEditingController(text: widget.initialName);
  late final _idea = TextEditingController(text: widget.initialIdea);

  /// Objets cochés par l'utilisateur, sans ceux qu'ils entraînent.
  final _picked = <DomainEntryKey>{};
  bool _submitting = false;
  String? _error;

  @override
  void dispose() {
    _name.dispose();
    _idea.dispose();
    super.dispose();
  }

  void _toggle(Iterable<DomainEntryKey> keys, bool selected) => setState(() {
    _error = null;
    selected ? _picked.addAll(keys) : _picked.removeAll(keys);
  });

  Future<void> _submit() async {
    if (_submitting) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      await widget.controller.createProjectFromDomains(
        selection: _picked,
        idea: _idea.text,
        name: _name.text,
      );
      if (mounted) Navigator.of(context).pop(true);
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _submitting = false;
        _error = error is FormatException
            ? error.message
            : 'Création impossible : $error';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final catalog = widget.controller.domainCatalog;
    final sources = DomainProjectBuilder.sourcesOf(catalog);
    final selected = DomainProjectBuilder.withReferences(catalog, _picked);
    final homonyms = DomainProjectBuilder.homonymsOf(catalog, selected);
    final byDomain = <String, List<DomainProjectSource>>{};
    for (final source in sources) {
      byDomain.putIfAbsent(source.key.domainId, () => []).add(source);
    }
    final chosen = sources.where((s) => selected.contains(s.key));
    final existingCount = chosen.where((s) => s.isExisting).length;
    final message =
        _error ??
        (homonyms.isEmpty
            ? null
            : DomainProjectBuilder.homonymMessage(homonyms.first));

    return AlertDialog(
      key: const ValueKey('project-from-domains-dialog'),
      title: const Text('Nouveau projet à partir des domaines'),
      content: SizedBox(
        width: 640,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                'Les objets choisis et leurs règles sont repris dans le projet. '
                'Ce qui est livré ou présent dans le code y est marqué '
                '« Existant ». Les domaines ne sont pas modifiés.',
                style: theme.textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              TextField(
                key: const ValueKey('project-from-domains-name'),
                controller: _name,
                decoration: const InputDecoration(
                  labelText: 'Nom du projet / évolution (optionnel)',
                  border: OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('project-from-domains-idea'),
                controller: _idea,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  labelText: 'Que voulez-vous faire évoluer ? (optionnel)',
                  border: OutlineInputBorder(),
                  alignLabelWithHint: true,
                ),
              ),
              const SizedBox(height: 12),
              if (byDomain.isEmpty)
                const Text('Aucun domaine actif ne contient d’objet métier.'),
              for (final domainSources in byDomain.values)
                _domainTile(theme, domainSources, selected),
            ],
          ),
        ),
      ),
      actions: [
        if (message != null)
          Text(
            message,
            key: const ValueKey('project-from-domains-error'),
            style: TextStyle(color: theme.colorScheme.error),
          )
        else
          Text(
            '${selected.length} objet(s), dont $existingCount existant(s)',
            key: const ValueKey('project-from-domains-summary'),
            style: theme.textTheme.bodySmall,
          ),
        TextButton(
          onPressed: _submitting ? null : () => Navigator.of(context).pop(false),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('project-from-domains-create'),
          onPressed: _submitting || _picked.isEmpty || homonyms.isNotEmpty
              ? null
              : _submit,
          child: const Text('Créer le projet'),
        ),
      ],
    );
  }

  Widget _domainTile(
    ThemeData theme,
    List<DomainProjectSource> sources,
    Set<DomainEntryKey> selected,
  ) {
    final domainId = sources.first.key.domainId;
    final existing = {
      for (final source in sources)
        if (source.isExisting) source.key,
    };
    final selectedCount = sources
        .where((s) => selected.contains(s.key))
        .length;
    final allExistingSelected =
        existing.isNotEmpty && selected.containsAll(existing);
    return ExpansionTile(
      key: ValueKey('project-from-domains-domain-$domainId'),
      tilePadding: EdgeInsets.zero,
      controlAffinity: ListTileControlAffinity.trailing,
      leading: Tooltip(
        message: existing.isEmpty
            ? 'Rien n’est encore en place : choisissez les objets un par un'
            : 'Reprendre tout l’existant du domaine',
        child: Checkbox(
          key: ValueKey('project-from-domains-check-$domainId'),
          tristate: true,
          value: allExistingSelected
              ? true
              : (selectedCount == 0 ? false : null),
          onChanged: existing.isEmpty || _submitting
              ? null
              : (_) => allExistingSelected
                    ? _toggle([for (final s in sources) s.key], false)
                    : _toggle(existing, true),
        ),
      ),
      title: Text(sources.first.domainName),
      subtitle: Text(
        '${sources.length} objet(s), dont ${existing.length} en place',
      ),
      children: [
        for (final source in sources)
          CheckboxListTile(
            key: ValueKey(
              'project-from-domains-entry-$domainId-${source.key.entryId}',
            ),
            dense: true,
            controlAffinity: ListTileControlAffinity.leading,
            value: selected.contains(source.key),
            // Un objet entraîné par un autre ne peut pas être retiré seul.
            onChanged:
                _submitting ||
                    (selected.contains(source.key) &&
                        !_picked.contains(source.key))
                ? null
                : (value) => _toggle([source.key], value ?? false),
            title: Text(source.name),
            subtitle: Text(
              [
                source.technicalName,
                if (source.rulesCount > 0) '${source.rulesCount} règle(s)',
                if (selected.contains(source.key) &&
                    !_picked.contains(source.key))
                  'référencé par la sélection',
              ].join(' · '),
            ),
            secondary: Tooltip(
              message: source.stateReason,
              child: Text(
                source.state.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: source.isExisting
                      ? theme.colorScheme.primary
                      : theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
      ],
    );
  }
}

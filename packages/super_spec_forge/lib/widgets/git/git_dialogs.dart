/// Dialogues modaux de configuration Git (remote, identité, création de branche) ([showGitRemoteDialog]).
library;

import 'package:material_ui/material_ui.dart';

import '../../services/spec_git_service.dart';
import '../form_dialog.dart';

/// Résultat du dialogue de configuration d'un dépôt distant.
@immutable
class GitRemoteDialogResult {
  /// Construit le résultat d'édition d'un remote.
  const GitRemoteDialogResult({
    required this.name,
    required this.url,
    this.remove = false,
  });

  /// Nom du remote (ex. `origin`).
  final String name;

  /// URL distante (HTTPS ou SSH).
  final String url;

  /// Vrai lorsque l'utilisateur demande la suppression du remote.
  final bool remove;
}

/// Ouvre le dialogue d'ajout/modification/suppression du dépôt distant (`origin` par défaut).
Future<GitRemoteDialogResult?> showGitRemoteDialog(
  BuildContext context, {
  GitRemoteInfo? currentRemote,
}) {
  return showDialog<GitRemoteDialogResult>(
    context: context,
    builder: (context) => _GitRemoteDialog(currentRemote: currentRemote),
  );
}

class _GitRemoteDialog extends StatefulWidget {
  const _GitRemoteDialog({this.currentRemote});

  final GitRemoteInfo? currentRemote;

  @override
  State<_GitRemoteDialog> createState() => _GitRemoteDialogState();
}

class _GitRemoteDialogState extends State<_GitRemoteDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _urlController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.currentRemote?.name ?? 'origin',
    );
    _urlController = TextEditingController(
      text: widget.currentRemote?.pushUrl ?? '',
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _urlController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final url = _urlController.text.trim();
    if (name.isEmpty) {
      setState(() => _error = 'Le nom du dépôt distant est requis.');
      return;
    }
    if (url.isEmpty) {
      setState(() => _error = 'L’URL du dépôt distant est requise.');
      return;
    }
    Navigator.of(context).pop(GitRemoteDialogResult(name: name, url: url));
  }

  @override
  Widget build(BuildContext context) {
    final hasExisting = widget.currentRemote != null;
    return FormDialog(
      key: const ValueKey('git-remote-dialog'),
      icon: Icons.account_tree_outlined,
      title: Text(
        hasExisting
            ? 'Configurer le dépôt distant'
            : 'Connecter un dépôt distant',
      ),
      width: 640,
      required: {
        'Nom du remote': _nameController,
        'URL du dépôt distant': _urlController,
      },
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          TextField(
            key: const ValueKey('git-remote-name-field'),
            controller: _nameController,
            enabled: !hasExisting,
            decoration: const InputDecoration(
              labelText: 'Nom du remote',
              hintText: 'origin',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('git-remote-url-field'),
            controller: _urlController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'URL du dépôt distant (HTTPS ou SSH)',
              hintText: 'https://github.com/org/mon-workspace.git',
              helperText: 'L’authentification s’appuie sur votre clé SSH ou Git Credential Manager.',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
      actions: [
        if (hasExisting)
          TextButton(
            key: const ValueKey('git-remote-remove-btn'),
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(context).colorScheme.error,
            ),
            onPressed: () => Navigator.of(context).pop(
              GitRemoteDialogResult(
                name: widget.currentRemote!.name,
                url: widget.currentRemote!.pushUrl,
                remove: true,
              ),
            ),
            child: const Text('Déconnecter'),
          ),
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('git-remote-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Ouvre le dialogue de configuration de l'identité locale Git (`user.name` / `user.email`).
Future<GitUserIdentity?> showGitIdentityDialog(
  BuildContext context, {
  required GitUserIdentity currentIdentity,
}) {
  return showDialog<GitUserIdentity>(
    context: context,
    builder: (context) => _GitIdentityDialog(currentIdentity: currentIdentity),
  );
}

class _GitIdentityDialog extends StatefulWidget {
  const _GitIdentityDialog({required this.currentIdentity});

  final GitUserIdentity currentIdentity;

  @override
  State<_GitIdentityDialog> createState() => _GitIdentityDialogState();
}

class _GitIdentityDialogState extends State<_GitIdentityDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _emailController;
  String? _error;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentIdentity.name);
    _emailController = TextEditingController(
      text: widget.currentIdentity.email,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _emailController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final email = _emailController.text.trim();
    if (name.isEmpty || email.isEmpty) {
      setState(() => _error = 'Le nom et l’adresse email sont requis.');
      return;
    }
    Navigator.of(context).pop(GitUserIdentity(name: name, email: email));
  }

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      key: const ValueKey('git-identity-dialog'),
      icon: Icons.person_outline_rounded,
      title: const Text('Identité Git du dépôt'),
      width: 640,
      required: {
        'Nom complet': _nameController,
        'Adresse email': _emailController,
      },
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            'Enregistrée localement dans ce dépôt (git config user.name / user.email).',
            style: Theme.of(context).textTheme.bodySmall,
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('git-identity-name-field'),
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nom complet (user.name)',
              hintText: 'Ada Lovelace',
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 12),
          TextField(
            key: const ValueKey('git-identity-email-field'),
            controller: _emailController,
            decoration: const InputDecoration(
              labelText: 'Adresse email (user.email)',
              hintText: 'ada@exemple.fr',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          if (_error != null) ...[
            const SizedBox(height: 8),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('git-identity-save-btn'),
          onPressed: _submit,
          child: const Text('Enregistrer'),
        ),
      ],
    );
  }
}

/// Ouvre le dialogue de création d'une nouvelle branche locale Git.
Future<({String name, bool checkout})?> showGitCreateBranchDialog(
  BuildContext context, {
  required String currentBranch,
}) {
  return showDialog<({String name, bool checkout})>(
    context: context,
    builder: (context) => _GitCreateBranchDialog(currentBranch: currentBranch),
  );
}

class _GitCreateBranchDialog extends StatefulWidget {
  const _GitCreateBranchDialog({required this.currentBranch});

  final String currentBranch;

  @override
  State<_GitCreateBranchDialog> createState() => _GitCreateBranchDialogState();
}

class _GitCreateBranchDialogState extends State<_GitCreateBranchDialog> {
  final TextEditingController _nameController = TextEditingController();
  bool _checkout = true;
  String? _error;

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    if (!SpecGitService.isValidBranchName(name)) {
      setState(
        () => _error =
            'Nom de branche invalide (évitez espaces, .., ~, ^, :, ?, *, [).',
      );
      return;
    }
    Navigator.of(context).pop((name: name, checkout: _checkout));
  }

  @override
  Widget build(BuildContext context) {
    return FormDialog(
      key: const ValueKey('git-create-branch-dialog'),
      icon: Icons.account_tree_outlined,
      title: const Text('Nouvelle branche Git'),
      width: 640,
      required: {'Nom de la branche': _nameController},
      content: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (widget.currentBranch.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 12),
              child: Text(
                'Créée à partir de la branche active « ${widget.currentBranch} ».',
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          TextField(
            key: const ValueKey('git-branch-name-field'),
            controller: _nameController,
            autofocus: true,
            decoration: const InputDecoration(
              labelText: 'Nom de la branche',
              hintText: 'feat/lot-facturation',
              border: OutlineInputBorder(),
            ),
            onSubmitted: (_) => _submit(),
          ),
          const SizedBox(height: 8),
          CheckboxListTile(
            contentPadding: EdgeInsets.zero,
            controlAffinity: ListTileControlAffinity.leading,
            title: const Text('Basculer immédiatement sur cette branche'),
            value: _checkout,
            onChanged: (value) => setState(() => _checkout = value ?? true),
          ),
          if (_error != null) ...[
            const SizedBox(height: 4),
            Text(
              _error!,
              style: TextStyle(
                color: Theme.of(context).colorScheme.error,
                fontSize: 12,
              ),
            ),
          ],
        ],
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: const ValueKey('git-create-branch-save-btn'),
          onPressed: _submit,
          child: const Text('Créer'),
        ),
      ],
    );
  }
}

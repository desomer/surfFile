/// Boîte de dialogue modale permettant de renommer un projet ou une évolution ([showRenameProjectDialog]).
library;

import 'package:material_ui/material_ui.dart';

import 'form_dialog.dart';

/// Ouvre une boîte de dialogue demandant un nouveau nom pour un projet [currentName].
///
/// Retourne le nouveau nom nettoyé si validé et différent de [currentName],
/// ou `null` si l'utilisateur annule ou laisse le nom inchangé.
Future<String?> showRenameProjectDialog(
  BuildContext context, {
  required String currentName,
  String keyPrefix = 'rename-project',
}) {
  return showDialog<String>(
    context: context,
    builder: (_) => _RenameProjectDialog(
      currentName: currentName,
      keyPrefix: keyPrefix,
    ),
  );
}

class _RenameProjectDialog extends StatefulWidget {
  const _RenameProjectDialog({
    required this.currentName,
    required this.keyPrefix,
  });

  final String currentName;
  final String keyPrefix;

  @override
  State<_RenameProjectDialog> createState() => _RenameProjectDialogState();
}

class _RenameProjectDialogState extends State<_RenameProjectDialog> {
  late final TextEditingController _nameController;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.currentName);
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  void _submit() {
    final trimmed = _nameController.text.trim();
    if (trimmed.isEmpty) return;
    if (trimmed == widget.currentName.trim()) {
      Navigator.of(context).pop(null);
      return;
    }
    Navigator.of(context).pop(trimmed);
  }

  @override
  Widget build(BuildContext context) {
    final trimmed = _nameController.text.trim();
    final canConfirm = trimmed.isNotEmpty;

    return FormDialog(
      key: ValueKey('${widget.keyPrefix}-dialog'),
      icon: Icons.drive_file_rename_outline_rounded,
      title: const Text('Renommer le projet / évolution'),
      width: 488,
      required: {'Nom du projet / évolution': _nameController},
      content: TextField(
        key: ValueKey('${widget.keyPrefix}-field'),
        controller: _nameController,
        autofocus: true,
        textInputAction: TextInputAction.done,
        onChanged: (_) => setState(() {}),
        onSubmitted: (_) {
          if (canConfirm) _submit();
        },
        decoration: InputDecoration(
          labelText: 'Nom du projet / évolution *',
          hintText: 'Ex. Portail de gestion des commandes B2B',
          border: const OutlineInputBorder(),
          errorText: _nameController.text.isNotEmpty && trimmed.isEmpty
              ? 'Le nom ne peut pas être vide.'
              : null,
        ),
      ),
      actions: [
        TextButton(
          key: ValueKey('${widget.keyPrefix}-cancel-btn'),
          onPressed: () => Navigator.of(context).pop(null),
          child: const Text('Annuler'),
        ),
        FilledButton(
          key: ValueKey('${widget.keyPrefix}-confirm-btn'),
          onPressed: canConfirm ? _submit : null,
          child: const Text('Renommer'),
        ),
      ],
    );
  }
}

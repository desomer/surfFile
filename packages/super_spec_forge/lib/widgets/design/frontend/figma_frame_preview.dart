/// Aperçu à la demande d'une frame Figma et ajout au brouillon du chat.
library;

import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;

import '../../../models/frontend_design_spec.dart';
import '../../../services/figma_frame_reader.dart';
import '../../../services/figma_token_store.dart';

/// Affiche le rendu de la référence de l'écran sélectionné sans l'importer.
class FigmaFramePreview extends StatefulWidget {
  /// Crée l'aperçu lié à [reference].
  const FigmaFramePreview({
    required this.reference,
    required this.reader,
    required this.tokenStore,
    required this.onAttach,
    super.key,
  });

  /// Référence Figma enregistrée sur l'écran.
  final FigmaNodeReference reference;

  /// Service de lecture distant.
  final FigmaFrameReader reader;

  /// Stockage chiffré propre au workspace de l'écran.
  final FigmaTokenStore tokenStore;

  /// Ajoute l'image au brouillon, sans envoyer de message.
  final ValueChanged<VibeChatAttachment> onAttach;

  @override
  State<FigmaFramePreview> createState() => _FigmaFramePreviewState();
}

class _FigmaFramePreviewState extends State<FigmaFramePreview> {
  bool _loading = false;
  Uint8List? _image;
  String? _error;

  Future<String?> _askForToken() {
    var input = '';
    return showDialog<String>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setDialogState) {
          void submit() {
            if (input.trim().isNotEmpty) {
              Navigator.of(context).pop(input.trim());
            }
          }

          return AlertDialog(
            title: const Text('Accès à Figma'),
            content: SizedBox(
              width: 400,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                spacing: 12,
                children: [
                  const Text(
                    'Dans Figma, créez un jeton personnel avec le droit '
                    'file_content:read. Après validation, le jeton est enregistré '
                    'sous forme chiffrée dans ce workspace.',
                  ),
                  TextField(
                    key: const ValueKey('front-screen-figma-token-field'),
                    autofocus: true,
                    obscureText: true,
                    autocorrect: false,
                    enableSuggestions: false,
                    onChanged: (text) => setDialogState(() => input = text),
                    onSubmitted: (_) => submit(),
                    decoration: const InputDecoration(
                      labelText: 'Jeton d’accès personnel',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ],
              ),
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: const Text('Annuler'),
              ),
              FilledButton(
                key: const ValueKey('front-screen-figma-token-submit'),
                onPressed: input.trim().isEmpty ? null : submit,
                child: const Text('Charger'),
              ),
            ],
          );
        },
      ),
    );
  }

  Future<void> _load({bool replaceToken = false}) async {
    if (_loading) return;
    final store = widget.tokenStore;
    setState(() => _loading = true);
    String? storedToken;
    try {
      if (!replaceToken) {
        try {
          storedToken = await store.load();
        } on FigmaTokenStoreException catch (error) {
          if (mounted) setState(() => _error = error.message);
        }
      }
      if (!mounted) return;
      var token = storedToken;
      if (token == null) {
        setState(() => _loading = false);
        token = await _askForToken();
        if (!mounted || token == null) return;
      }
      setState(() {
        _loading = true;
        _error = null;
        _image = null;
      });
      final image = await widget.reader.read(widget.reference, token: token);
      String? storageError;
      if (storedToken == null) {
        try {
          await store.save(token);
        } on FigmaTokenStoreException catch (error) {
          storageError = error.message;
        }
      }
      if (mounted) {
        setState(() {
          _image = image;
          _error = storageError;
        });
      }
    } on FigmaReadException catch (error) {
      var message = error.message;
      if (error.tokenRejected && storedToken != null) {
        try {
          await store.removeIfMatches(storedToken);
        } on FigmaTokenStoreException catch (storageError) {
          message = '${error.message} ${storageError.message}';
        }
      }
      if (mounted) setState(() => _error = message);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final image = _image;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      spacing: 8,
      children: [
        Wrap(
          alignment: WrapAlignment.end,
          spacing: 8,
          runSpacing: 8,
          children: [
            TextButton(
              key: const ValueKey('front-screen-figma-replace-token-btn'),
              onPressed: _loading ? null : () => _load(replaceToken: true),
              child: const Text('Remplacer le jeton'),
            ),
            FilledButton.tonalIcon(
              key: const ValueKey('front-screen-figma-load-btn'),
              onPressed: _loading ? null : _load,
              icon: const Icon(Icons.image_outlined, size: 16),
              label: Text(
                image == null ? 'Lire la maquette' : 'Actualiser l’aperçu',
              ),
            ),
          ],
        ),
        if (_loading) const LinearProgressIndicator(),
        if (_error case final error?)
          Text(error, style: TextStyle(color: theme.colorScheme.error)),
        if (image != null)
          Image.memory(
            image,
            key: const ValueKey('front-screen-figma-preview'),
            height: 300,
            fit: BoxFit.contain,
            semanticLabel: 'Aperçu de la frame Figma',
            errorBuilder: (context, _, _) => Text(
              'L’image Figma ne peut pas être affichée.',
              style: TextStyle(color: theme.colorScheme.error),
            ),
            frameBuilder: (context, child, frame, _) => Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              spacing: 8,
              children: [
                Center(child: child),
                if (frame != null)
                  OutlinedButton.icon(
                    key: const ValueKey('front-screen-figma-attach-btn'),
                    onPressed: () {
                      final node = widget.reference.nodeId.replaceAll(
                        RegExp(r'[:;]'),
                        '-',
                      );
                      widget.onAttach(
                        VibeChatAttachment.image(
                          name: 'figma-${widget.reference.fileKey}-$node.png',
                          bytes: image,
                        ),
                      );
                    },
                    icon: const Icon(Icons.attach_file_rounded, size: 16),
                    label: const Text('Joindre au chat IA'),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

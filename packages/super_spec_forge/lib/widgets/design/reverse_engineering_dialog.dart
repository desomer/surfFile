/// Dialogue et page de préparation et de copie d'un prompt d'audit métier du code source.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../ai/reverse_engineering_prompt.dart';

const String _reverseEngineeringTitle =
    'Reverse engineering · Préparer un audit';

/// Ouvre le préparateur, sans accès au dépôt ni appel à un service IA.
Future<void> showReverseEngineeringDialog(BuildContext context) =>
    showDialog<void>(
      context: context,
      builder: (_) => const _ReverseEngineeringDialog(),
    );

/// Page dédiée de préparation et de copie du prompt d'audit métier, partageant
/// le même contenu que le dialogue ouvert depuis Design.
class ReverseEngineeringView extends StatelessWidget {
  /// Crée la page de préparation d'un audit métier par reverse engineering.
  const ReverseEngineeringView({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return _ReverseEngineeringPromptHost(
      builder: (context, formContent, feedback, copyButton) => Align(
        alignment: Alignment.topCenter,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 48,
                      height: 48,
                      decoration: BoxDecoration(
                        color: colors.primaryContainer,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Icon(
                        Icons.manage_search_rounded,
                        color: colors.onPrimaryContainer,
                        size: 26,
                      ),
                    ),
                    const SizedBox(width: 16),
                    Expanded(
                      child: Text(
                        _reverseEngineeringTitle,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 24),
                Card(
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(color: colors.outlineVariant),
                  ),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        formContent,
                        const SizedBox(height: 20),
                        Wrap(
                          alignment: WrapAlignment.end,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          spacing: 12,
                          runSpacing: 8,
                          children: [
                            ?feedback,
                            copyButton,
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ReverseEngineeringDialog extends StatelessWidget {
  const _ReverseEngineeringDialog();

  @override
  Widget build(BuildContext context) => _ReverseEngineeringPromptHost(
    builder: (context, formContent, feedback, copyButton) => AlertDialog(
      key: const ValueKey('reverse-engineering-dialog'),
      title: const Text(_reverseEngineeringTitle),
      content: SizedBox(
        width: 900,
        height: 620,
        child: SingleChildScrollView(child: formContent),
      ),
      actions: [
        ?feedback,
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
        copyButton,
      ],
    ),
  );
}

class _ReverseEngineeringPromptHost extends StatefulWidget {
  const _ReverseEngineeringPromptHost({required this.builder});

  final Widget Function(
    BuildContext context,
    Widget formContent,
    Widget? feedback,
    Widget copyButton,
  )
  builder;

  @override
  State<_ReverseEngineeringPromptHost> createState() =>
      _ReverseEngineeringPromptHostState();
}

class _ReverseEngineeringPromptHostState
    extends State<_ReverseEngineeringPromptHost> {
  final _formKey = GlobalKey<FormState>();
  final _includedPaths = TextEditingController();
  final _excludedPaths = TextEditingController(
    text: '.git\nnode_modules\nvendor\nbuild\ndist\n.dart_tool',
  );
  final _instructions = TextEditingController();
  bool _copying = false;
  String? _feedback;
  bool _copyFailed = false;

  @override
  void dispose() {
    _includedPaths.dispose();
    _excludedPaths.dispose();
    _instructions.dispose();
    super.dispose();
  }

  String get _prompt => buildReverseEngineeringPrompt(
    includedPaths: _includedPaths.text,
    excludedPaths: _excludedPaths.text,
    instructions: _instructions.text,
  );

  Future<void> _copy() async {
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _copying = true;
      _feedback = null;
    });
    try {
      await Clipboard.setData(ClipboardData(text: _prompt));
      if (!mounted) return;
      setState(() {
        _copyFailed = false;
        _feedback = 'Prompt copié dans le presse-papiers.';
      });
    } on PlatformException catch (error) {
      if (!mounted) return;
      setState(() {
        _copyFailed = true;
        _feedback = 'Copie impossible : ${error.message ?? error.code}';
      });
    } finally {
      if (mounted) setState(() => _copying = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final formContent = Form(
      key: _formKey,
      onChanged: () => setState(() => _feedback = null),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 16,
        children: [
          const Text(
            'Audit du dépôt entier, potentiellement multi-domaines : '
            'initiatives et features, personas et rôles, Capability Map, '
            'Bounded Contexts, Context Map DDD (Owner Team, Core/Supporting/Generic, '
            'API exposées, Events publiés, relations DDD, dépendances), Modèle C4, '
            'RG macro/micro, objets métier et parcours Event Storming légers '
            '(commande → événement(s)), avec preuves source. '
            'Le résultat inclut aussi un JSON détaillé par Bounded Context. '
            'L’IA est invitée à travailler avec des sous-agents spécialisés '
            'par Bounded Context et par tâche, puis à consolider.\n'
            'Copiez ce prompt dans une IA ayant accès au dépôt. '
            'Aucun audit ni import n’est lancé ici. '
            'Les JSON intermédiaires préparent un futur import SuperSpecForge ; '
            'les parcours ne sont pas directement au DSL natif.',
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-included-paths'),
            controller: _includedPaths,
            minLines: 1,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Chemins inclus (optionnel, un par ligne)',
              helperText: 'Vide : tout le dépôt, hors exclusions.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-excluded-paths'),
            controller: _excludedPaths,
            minLines: 2,
            maxLines: 4,
            decoration: const InputDecoration(
              labelText: 'Chemins exclus (un par ligne)',
              helperText: 'Les tests et migrations restent inclus.',
            ),
          ),
          TextFormField(
            key: const ValueKey('reverse-engineering-instructions'),
            controller: _instructions,
            minLines: 2,
            maxLines: 5,
            decoration: const InputDecoration(
              labelText: 'Contexte métier et consignes complémentaires',
              hintText: 'Vocabulaire, parcours prioritaires, limites connues…',
            ),
          ),
          ExpansionTile(
            key: const ValueKey('reverse-engineering-preview'),
            tilePadding: EdgeInsets.zero,
            title: const Text('Aperçu du prompt et du contrat JSON'),
            children: [
              Align(
                alignment: Alignment.centerLeft,
                child: SelectableText(
                  _prompt,
                  style: theme.textTheme.bodySmall?.copyWith(
                    fontFamily: 'monospace',
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
    final feedback = _feedback == null
        ? null
        : Text(
            _feedback!,
            key: const ValueKey('reverse-engineering-feedback'),
            style: TextStyle(
              color: _copyFailed ? theme.colorScheme.error : null,
            ),
          );
    final copyButton = FilledButton.icon(
      key: const ValueKey('reverse-engineering-copy'),
      onPressed: _copying ? null : _copy,
      icon: const Icon(Icons.copy_rounded, size: 18),
      label: const Text('Copier le prompt'),
    );
    return widget.builder(context, formContent, feedback, copyButton);
  }
}

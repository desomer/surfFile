/// Ligne « Données » d'un scénario ou d'un cas de test : jeux d'essai à utiliser
/// ([QaFixtureLine]) et aperçu de leur contenu ([showQaFixtureDialog]).
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/qa/qa_fixture_spec.dart';
import '../../models/qa/qa_forge_spec.dart';
import '../../models/qa/qa_forge_stage.dart';
import '../../services/spec_forge_controller.dart';

/// Indique les jeux d'essai à utiliser, ou leur absence. Un clic sur un jeu
/// affiche ses données sans quitter la page.
class QaFixtureLine extends StatelessWidget {
  /// Crée la ligne des jeux [fixtureRefs] (identifiants ou codes `FIX-xxx`).
  const QaFixtureLine({
    required this.controller,
    required this.qaSpec,
    required this.fixtureRefs,
    this.usesExamplesTable = false,
    super.key,
  });

  /// Contrôleur, pour rejoindre l'étape « Jeux d'essais ».
  final SpecForgeController controller;

  /// Spécification QA qui contient les jeux.
  final QaForgeSpec qaSpec;

  /// Jeux référencés par le test.
  final List<String> fixtureRefs;

  /// Vrai pour un plan de scénario, dont les données sont dans ses exemples.
  final bool usesExamplesTable;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final refs = [
      for (final ref in fixtureRefs)
        if (ref.trim().isNotEmpty) ref.trim(),
    ];
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    return Wrap(
      spacing: 6,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Icon(Icons.dataset_outlined, size: 16, color: colors.onSurfaceVariant),
        Text('Données :', style: muted?.copyWith(fontWeight: FontWeight.w700)),
        if (refs.isEmpty && usesExamplesTable)
          Text('table d’exemples ci-dessous', style: muted)
        else if (refs.isEmpty)
          Tooltip(
            message:
                'Rien n’indique quelles données utiliser. Associez un jeu en '
                'modifiant ce test.',
            child: Text(
              'Aucun jeu d’essai',
              style: muted?.copyWith(
                color: colors.error,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        for (final ref in refs) _chip(context, ref, qaSpec.findFixture(ref)),
      ],
    );
  }

  Widget _chip(BuildContext context, String ref, QaFixtureSpec? fixture) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final style = theme.textTheme.labelMedium;
    if (fixture == null) {
      return Text(
        '$ref (introuvable)',
        style: style?.copyWith(color: colors.error),
      );
    }
    final completeness = fixture.completeness;
    return Tooltip(
      message: 'Voir les données',
      child: Material(
        color: colors.primaryContainer,
        borderRadius: BorderRadius.circular(6),
        child: InkWell(
          key: ValueKey('qa-fixture-chip-${fixture.id}'),
          borderRadius: BorderRadius.circular(6),
          onTap: () => showQaFixtureDialog(
            context,
            controller: controller,
            fixture: fixture,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Text(
              '${fixture.code} — ${fixture.name}'
              '${completeness == null ? '' : ' (${completeness.label})'}',
              style: style?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Affiche les données de [fixture], avec un accès à l'étape « Jeux d'essais ».
Future<void> showQaFixtureDialog(
  BuildContext context, {
  required SpecForgeController controller,
  required QaFixtureSpec fixture,
}) async {
  final json = const JsonEncoder.withIndent('  ').convert(fixture.payload);
  final open = await showDialog<bool>(
    context: context,
    builder: (context) {
      final theme = Theme.of(context);
      final completeness = fixture.completeness;
      final facts = [
        fixture.kind.label,
        if (completeness != null)
          '${completeness.label} : ${completeness.description}',
        if (fixture.expectedValid)
          'Attendu : accepté'
        else
          'Attendu : refusé'
              '${fixture.expectedErrorHint.isEmpty ? '' : ' (${fixture.expectedErrorHint})'}',
        if (fixture.sourceRef.isNotEmpty) 'Source : ${fixture.sourceRef}',
      ];
      return AlertDialog(
        key: const ValueKey('qa-fixture-dialog'),
        title: Text('${fixture.code} — ${fixture.name}'),
        content: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              spacing: 8,
              children: [
                if (fixture.description.isNotEmpty) Text(fixture.description),
                for (final fact in facts)
                  Text(fact, style: theme.textTheme.bodySmall),
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: fixture.payload.isEmpty
                      ? const Text('Ce jeu ne contient aucune donnée.')
                      : SelectableText(
                          json,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontFamily: 'Consolas',
                          ),
                        ),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton.icon(
            onPressed: () => Clipboard.setData(ClipboardData(text: json)),
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copier'),
          ),
          TextButton(
            key: const ValueKey('qa-fixture-dialog-open'),
            onPressed: () => Navigator.of(context).pop(true),
            child: const Text('Ouvrir dans Jeux d’essais'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(),
            child: const Text('Fermer'),
          ),
        ],
      );
    },
  );
  if (open != true) return;
  await controller.goToQaStage(QaForgeStage.testFixtures);
  controller.focusQaItem(fixtureId: fixture.id);
}

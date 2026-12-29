/// Prompt court à lancer dans un agent IA relié au serveur MCP `specforge`
/// pour écrire les tests BDD et TDD de la feature active
/// ([QaAgentPromptBuilder]).
library;

import '../../models/qa/tdd_suite_spec.dart';
import '../../models/spec_forge_project.dart';

/// Situation du code au moment d'écrire les tests.
enum QaAgentPromptMode {
  /// Le code existe : les tests décrivent ce qu'il fait et doivent passer.
  existingCode(
    'Code existant',
    'L’agent écrit les tests manquants sans modifier le code, et vous signale les écarts.',
  ),

  /// Le code reste à écrire : un test en échec, puis le code.
  newCode(
    'Code à développer',
    'L’agent écrit un test, le voit échouer, puis écrit le code qui le fait passer.',
  );

  const QaAgentPromptMode(this.label, this.description);

  /// Libellé court.
  final String label;

  /// Ce que fera l'agent.
  final String description;

  /// Mode proposé pour [project] : un projet issu d'un audit a déjà son code.
  static QaAgentPromptMode suggestedFor(SpecForgeProject project) =>
      project.reverseSpecAuditReport != null ? existingCode : newCode;
}

/// Construit le prompt à partir de l'état des tests de la feature active.
abstract final class QaAgentPromptBuilder {
  /// Prompt pour la feature active de [project].
  static String build(SpecForgeProject project, QaAgentPromptMode mode) {
    final feature = project.activeFeature;
    final code = feature.code.trim().isEmpty ? feature.id : feature.code.trim();
    final cases = [for (final s in feature.qaSpec.tddSuites) ...s.cases];
    final toWrite = cases
        .where((c) => c.presence != TddTestPresence.existing)
        .length;
    final scenarios = feature.qaSpec.features.fold<int>(
      0,
      (total, f) => total + f.scenarios.length,
    );
    final hasUnknown = cases.any((c) => c.presence == null);

    final steps = <String>[
      'Appelle `get_qa_overview` avec `featureIdOrCode: "$code"`. Si aucun projet n’est ouvert ou si la feature est introuvable, arrête-toi et dis-le-moi.',
      'Regarde comment les tests du dépôt sont écrits et lancés (outil, dossiers, nommage, jeux d’essai) et suis ces conventions. Pour les données, réutilise d’abord celles du dépôt, puis les jeux `FIX-` à l’état `complete` ; un jeu `partial` ne contient que quelques valeurs et doit être complété.',
      if (cases.isNotEmpty) ...[
        'Prends les cas TDD ${hasUnknown ? 'qui ne sont pas à l’état `existing`' : 'à l’état `missing`'}, dans leur ordre. Lis le détail de chaque suite avec `inspect_qa_artifact` (`featureIdOrCode: "$code"`). Ne réécris pas les tests déjà présents.',
      ] else
        'Cette feature n’a pas encore de suite TDD. Pars des scénarios BDD et des règles de gestion (`inspect_qa_artifact` avec `featureIdOrCode: "$code"`) : propose-moi d’abord la liste des tests unitaires utiles, avec la règle `RG-` couverte par chacun, et attends mon accord.',
      switch (mode) {
        QaAgentPromptMode.existingCode =>
          'Écris les tests un par un et lance-les. Le code existe déjà : un test correct doit passer. S’il échoue, ne modifie ni le code ni l’attendu ; note l’écart entre le code et la spécification.',
        QaAgentPromptMode.newCode =>
          'Pour chaque test : écris-le, vérifie qu’il échoue pour la bonne raison, écris le minimum de code pour qu’il passe, puis nettoie en gardant tous les tests verts.',
      },
      if (scenarios > 0)
        'Vérifie ensuite les $scenarios scénario(s) BDD. Si le dépôt a déjà un outil Gherkin, automatise-les ; sinon, indique pour chacun le test qui le couvre, ou qu’il n’est pas couvert.',
      'Commence le nom de chaque test par l’étiquette qui le relie à SpecForge : `[$code/TDD-001/TC-001]` pour un cas TDD, `[$code/SCN-001]` pour un scénario, avec les vrais codes. Ajoute la règle si elle est connue : `[RG-…]`.',
      'Lance les tests avec un rapport JUnit (par exemple `jest-junit`, s’il est déjà dans le dépôt), puis transmets-le avec `import_qa_test_report` (`reportPath` : chemin absolu du fichier `.xml`). Corrige les étiquettes signalées dans `unknownTags`. Ne modifie jamais le rapport à la main.',
      if (cases.isNotEmpty)
        'Si le dépôt ne peut pas produire ce rapport, déclare les cas dont le test passe avec `update_qa_test_presence` (`featureIdOrCode: "$code"`, `testRef: "chemin/fichier (nom du test)"`). Ne déclare jamais un test en échec ou non lancé.',
      'Termine par un bilan : tests écrits, tests en échec, écarts entre le code et la spécification, scénarios non couverts. Ne commite rien sans mon accord.',
    ];
    final state = <String>[
      '$scenarios scénario(s) BDD',
      if (cases.isEmpty)
        'aucune suite TDD'
      else
        '${cases.length} cas TDD dont $toWrite à écrire',
    ].join(', ');

    return '''
Utilise le serveur MCP `specforge` pour écrire les tests de la feature **$code — ${feature.name.trim()}** du projet « ${project.name.trim()} » ($state).

${[for (final (i, step) in steps.indexed) '${i + 1}. $step'].join('\n')}
''';
  }
}

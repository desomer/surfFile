/// Bouton et boîte de dialogue pédagogique expliquant la différence de
/// philosophie entre le **BDD** (Behavior-Driven Development) et le **TDD**
/// (Test-Driven Development) ainsi que leur complémentarité en Double Boucle
/// dans le wizard QA ([QaBddTddHelpFocus], [QaBddTddPhilosophyHelpButton],
/// [QaBddTddPhilosophyHelpDialog], [showQaBddTddPhilosophyHelpDialog]).
library;

import 'package:material_ui/material_ui.dart';

/// Étape QA ayant ouvert la modale d'aide afin de mettre en évidence la
/// philosophie correspondante tout en présentant la comparaison complète.
enum QaBddTddHelpFocus {
  /// Ouvert depuis l'étape QA 2 (Gherkin BDD).
  bdd('Gherkin BDD', 'Étape QA 2'),

  /// Ouvert depuis l'étape QA 3 (Suites TDD).
  tdd('Suites TDD', 'Étape QA 3');

  /// Construit un focus d'ouverture.
  const QaBddTddHelpFocus(this.label, this.stepBadge);

  /// Libellé court de l'étape.
  final String label;

  /// Badge d'étape affiché dans l'en-tête.
  final String stepBadge;
}

/// Bouton « Aide » réutilisable dans l'en-tête des étapes **Gherkin BDD** et
/// **Suites TDD** du wizard QA.
class QaBddTddPhilosophyHelpButton extends StatelessWidget {
  /// Crée le bouton d'aide BDD vs TDD associé à [initialFocus].
  const QaBddTddPhilosophyHelpButton({
    required this.initialFocus,
    this.buttonKey,
    this.label = 'Aide',
    super.key,
  });

  /// Étape QA d'origine pour mettre en valeur sa fiche dans la modale.
  final QaBddTddHelpFocus initialFocus;

  /// Clé optionnelle appliquée au bouton (par défaut `qa-bdd-tdd-help-btn-<focus>`).
  final Key? buttonKey;

  /// Libellé affiché sur le bouton.
  final String label;

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message:
          'Comprendre la différence de philosophie entre le BDD (Gherkin) et le TDD (tests unitaires) et comment les combiner',
      child: OutlinedButton.icon(
        key: buttonKey ?? ValueKey('qa-bdd-tdd-help-btn-${initialFocus.name}'),
        onPressed: () => showQaBddTddPhilosophyHelpDialog(
          context,
          initialFocus: initialFocus,
        ),
        icon: const Icon(Icons.help_outline_rounded, size: 16),
        label: Text(label),
      ),
    );
  }
}

/// Ouvre la boîte de dialogue pédagogique expliquant la différence de
/// philosophie entre **BDD** et **TDD**.
Future<void> showQaBddTddPhilosophyHelpDialog(
  BuildContext context, {
  QaBddTddHelpFocus initialFocus = QaBddTddHelpFocus.bdd,
}) {
  return showDialog<void>(
    context: context,
    builder: (_) => QaBddTddPhilosophyHelpDialog(initialFocus: initialFocus),
  );
}

@immutable
class _ComparisonRowData {
  const _ComparisonRowData({
    required this.dimension,
    required this.bdd,
    required this.tdd,
  });

  final String dimension;
  final String bdd;
  final String tdd;
}

/// Boîte de dialogue pédagogique comparant la philosophie du **BDD** et du **TDD**
/// et leur articulation en *Double Boucle (Outside-In)* dans SpecForge.
class QaBddTddPhilosophyHelpDialog extends StatelessWidget {
  /// Crée la boîte de dialogue d'aide BDD vs TDD.
  const QaBddTddPhilosophyHelpDialog({
    this.initialFocus = QaBddTddHelpFocus.bdd,
    super.key,
  });

  /// Étape QA depuis laquelle l'aide a été ouverte.
  final QaBddTddHelpFocus initialFocus;

  static const List<_ComparisonRowData> _comparisonRows = <_ComparisonRowData>[
    _ComparisonRowData(
      dimension: 'Intention philosophique',
      bdd: 'Construire le bon produit (« Build the right thing ») : aligner métier, PO, QA et dev sur la valeur attendue.',
      tdd: 'Bien construire le produit (« Build the thing right ») : guider le design du code et garantir sa solidité technique.',
    ),
    _ComparisonRowData(
      dimension: 'Point de vue',
      bdd: 'Extérieur / Boîte noire : comportement observable du système du point de vue d’un acteur métier.',
      tdd: 'Intérieur / Boîte blanche ou grise : contrat d’une classe, d’un agrégat, d’une règle ou d’une fonction.',
    ),
    _ComparisonRowData(
      dimension: 'Question clé',
      bdd: '« Qu’est-ce qui doit se passer pour l’utilisateur quand cette situation survient ? » (le QUOI)',
      tdd: '« Cette unité respecte-t-elle précisément son contrat, ses invariants et tous ses cas limites ? » (le COMMENT)',
    ),
    _ComparisonRowData(
      dimension: 'Langage & Public',
      bdd: 'Langage omniprésent partagé (Gherkin : Étant donné / Quand / Alors), lisible par les non-développeurs.',
      tdd: 'Langage du code (Arrange / Act / Assert) rédigé et maintenu par les développeurs.',
    ),
    _ComparisonRowData(
      dimension: 'Granularité & Cadence',
      bdd: 'Quelques scénarios structurants par règle ou parcours (exemples concrets, documentation vivante).',
      tdd: 'Nombreux cas atomiques ultra-rapides (bornes, nulls, erreurs, précision, concurrence, transitions).',
    ),
    _ComparisonRowData(
      dimension: 'Rôle dans la durée',
      bdd: 'Spécification exécutable et documentation vivante qui reste stable tant que le métier ne change pas.',
      tdd: 'Filet de sécurité instantané permettant de refactoriser l’architecture interne sans régression.',
    ),
  ];

  static const List<({String title, String detail})> _antiPatterns =
      <({String title, String detail})>[
        (
          title: 'Écrire du BDD technique (couplé à l’UI ou à la BDD SQL)',
          detail:
              'Évitez les sélecteurs CSS, noms de tables ou codes HTTP internes dans Gherkin : décrivez l’intention métier pour que le scénario survive aux refontes techniques.',
        ),
        (
          title: 'Tout tester en BDD (pyramide inversée)',
          detail:
              'Multiplier des dizaines de combinaisons de calculs ou de validations en BDD ralentit et fragilise la suite : déléguez l’exhaustivité combinatoire aux suites TDD.',
        ),
        (
          title: 'Remplacer le BDD par du TDD seul',
          detail:
              'Un code couvert à 100 % par des tests unitaires peut être techniquement irréprochable tout en ne répondant pas au besoin métier réel.',
        ),
        (
          title: 'Dupliquer mécaniquement chaque cas entre BDD et TDD',
          detail:
              'Le BDD prouve le comportement métier visible de bout en bout ; le TDD verrouille finement chaque invariant, formule et cas limite unitaire.',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final bddFocused = initialFocus == QaBddTddHelpFocus.bdd;
    final tddFocused = initialFocus == QaBddTddHelpFocus.tdd;

    return Dialog(
      key: const ValueKey('qa-bdd-tdd-help-dialog'),
      insetPadding: const EdgeInsets.all(24),
      clipBehavior: Clip.antiAlias,
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 780),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // En-tête
            Container(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 14),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(bottom: BorderSide(color: colors.outlineVariant)),
              ),
              child: Row(
                spacing: 12,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.compare_arrows_rounded,
                      size: 20,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      spacing: 2,
                      children: [
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          crossAxisAlignment: WrapCrossAlignment.center,
                          children: [
                            Text(
                              'Philosophie : BDD vs TDD',
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: colors.secondaryContainer,
                                borderRadius: BorderRadius.circular(999),
                              ),
                              child: Text(
                                '${initialFocus.stepBadge} · ${initialFocus.label}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colors.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                        Text(
                          'Deux approches complémentaires : le BDD garantit que l’on construit le bon produit, le TDD garantit qu’on le construit bien.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    key: const ValueKey('qa-bdd-tdd-help-close-icon'),
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),

            // Contenu pédagogique défilable
            Expanded(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(20),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  spacing: 18,
                  children: [
                    // 1. Les deux philosophies côte à côte
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final sideBySide = constraints.maxWidth >= 680;
                        final bddCard = _PhilosophyPillarCard(
                          icon: Icons.fact_check_outlined,
                          badge: 'BDD · Behavior-Driven Development',
                          headline: '« Construire le bon produit »',
                          accentColor: colors.primary,
                          isHighlighted: bddFocused,
                          summary:
                              'Né comme une évolution collaborative du TDD, le BDD place la conversation entre Métier, QA et Développeurs (Three Amigos) au cœur de la spécification. Il formalise des comportements observables en langage naturel Gherkin (Étant donné / Quand / Alors) afin que la spécification devienne une documentation vivante exécutable.',
                          bullets: const [
                            'Centré sur le QUOI : la valeur métier et le résultat observable en boîte noire.',
                            'Vocabulaire omniprésent partagé, compréhensible sans lire une ligne de code.',
                            'Dans SpecForge (Étape QA 2) : Features `.feature`, scénarios nominaux/limites/erreurs et tables `Exemples:` reliés aux EXF, JRN, SCR et RG.',
                          ],
                        );
                        final tddCard = _PhilosophyPillarCard(
                          icon: Icons.science_outlined,
                          badge: 'TDD · Test-Driven Development',
                          headline: '« Bien construire le produit »',
                          accentColor: colors.tertiary,
                          isHighlighted: tddFocused,
                          summary:
                              'Le TDD est avant tout une discipline de conception logicielle (et pas seulement de test) rythmée par la micro-boucle Red → Green → Refactor. En écrivant d’abord un test unitaire atomique (Arrange / Act / Assert) qui échoue, le développeur fait émerger un code découplé, minimal, lisible et protégé contre les régressions.',
                          bullets: const [
                            'Centré sur le COMMENT : contrats internes, invariants d’agrégats, formules et cas limites techniques.',
                            'Exécution quasi instantanée permettant un refactoring continu en toute confiance.',
                            'Dans SpecForge (Étape QA 3) : Suites unitaires & contrats classées par couche (Calcul, Validation, Cycle de vie, Habilitations, JSON Schema, IHM/UX).',
                          ],
                        );
                        if (!sideBySide) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            spacing: 12,
                            children: [bddCard, tddCard],
                          );
                        }
                        return Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 14,
                          children: [
                            Expanded(child: bddCard),
                            Expanded(child: tddCard),
                          ],
                        );
                      },
                    ),

                    // 2. La Double Boucle (Outside-In)
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 10,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Icon(
                                Icons.loop_rounded,
                                size: 19,
                                color: colors.primary,
                              ),
                              Expanded(
                                child: Text(
                                  'La Double Boucle (Outside-In) : comment BDD et TDD se complètent',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          Text(
                            'Plutôt que de s’opposer, BDD et TDD s’emboîtent comme deux boucles de rétroaction complémentaires :',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colors.onSurfaceVariant,
                            ),
                          ),
                          const _LoopStepRow(
                            step: '1',
                            title: 'Boucle externe BDD (Scénario Gherkin au rouge)',
                            detail:
                                'On formalise un scénario métier concret (Étant donné / Quand / Alors) qui décrit le comportement attendu par l’utilisateur. Tant que la fonctionnalité n’est pas codée, ce scénario échoue et sert de boussole.',
                          ),
                          const _LoopStepRow(
                            step: '2',
                            title: 'Boucles internes TDD (Red → Green → Refactor)',
                            detail:
                                'Pour faire progresser ce scénario, on construit chaque brique interne (règles RG-xxx, calculs, validations, transitions d’état, contrats) via de petits cycles unitaires AAA : test rouge → implémentation minimale verte → refactoring propre.',
                          ),
                          const _LoopStepRow(
                            step: '3',
                            title: 'Boucle externe BDD au vert (Valeur prouvée + design verrouillé)',
                            detail:
                                'Lorsque toutes les briques unitaires sont en place, le scénario Gherkin passe au vert : la valeur métier est démontrée de bout en bout et chaque cas limite reste verrouillé par les tests TDD.',
                          ),
                        ],
                      ),
                    ),

                    // 3. Tableau comparatif synthétique
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: colors.outlineVariant),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            color: colors.surfaceContainerHighest.withValues(
                              alpha: 0.55,
                            ),
                            child: Row(
                              spacing: 12,
                              children: [
                                Expanded(
                                  flex: 2,
                                  child: Text(
                                    'Axe de comparaison',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(fontWeight: FontWeight.w700),
                                  ),
                                ),
                                Expanded(
                                  flex: 4,
                                  child: Text(
                                    'BDD (Gherkin · Étape QA 2)',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: colors.primary,
                                        ),
                                  ),
                                ),
                                Expanded(
                                  flex: 4,
                                  child: Text(
                                    'TDD (Suites unitaires · Étape QA 3)',
                                    style: theme.textTheme.labelMedium
                                        ?.copyWith(
                                          fontWeight: FontWeight.w700,
                                          color: colors.tertiary,
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                          for (var i = 0; i < _comparisonRows.length; i++)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 14,
                                vertical: 10,
                              ),
                              decoration: BoxDecoration(
                                color: i.isOdd
                                    ? colors.surfaceContainerLowest
                                    : null,
                                border: Border(
                                  top: BorderSide(color: colors.outlineVariant),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                spacing: 12,
                                children: [
                                  Expanded(
                                    flex: 2,
                                    child: Text(
                                      _comparisonRows[i].dimension,
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      _comparisonRows[i].bdd,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                  Expanded(
                                    flex: 4,
                                    child: Text(
                                      _comparisonRows[i].tdd,
                                      style: theme.textTheme.bodySmall,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ),

                    // 4. Pièges classiques à éviter
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.errorContainer.withValues(alpha: 0.16),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colors.error.withValues(alpha: 0.35),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        spacing: 8,
                        children: [
                          Row(
                            spacing: 8,
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 18,
                                color: colors.error,
                              ),
                              Expanded(
                                child: Text(
                                  'Pièges fréquents à éviter',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          for (final item in _antiPatterns)
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 8,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 2),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: colors.error,
                                  ),
                                ),
                                Expanded(
                                  child: RichText(
                                    text: TextSpan(
                                      style: theme.textTheme.bodySmall,
                                      children: [
                                        TextSpan(
                                          text: '${item.title} : ',
                                          style: const TextStyle(
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                        TextSpan(text: item.detail),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),

            // Pied de page
            Container(
              padding: const EdgeInsets.fromLTRB(20, 10, 20, 12),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                border: Border(top: BorderSide(color: colors.outlineVariant)),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.end,
                children: [
                  FilledButton.tonal(
                    key: const ValueKey('qa-bdd-tdd-help-close-btn'),
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Fermer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PhilosophyPillarCard extends StatelessWidget {
  const _PhilosophyPillarCard({
    required this.icon,
    required this.badge,
    required this.headline,
    required this.accentColor,
    required this.isHighlighted,
    required this.summary,
    required this.bullets,
  });

  final IconData icon;
  final String badge;
  final String headline;
  final Color accentColor;
  final bool isHighlighted;
  final String summary;
  final List<String> bullets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: isHighlighted
            ? accentColor.withValues(alpha: 0.08)
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isHighlighted
              ? accentColor.withValues(alpha: 0.7)
              : colors.outlineVariant,
          width: isHighlighted ? 1.5 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            spacing: 8,
            children: [
              Icon(icon, size: 18, color: accentColor),
              Expanded(
                child: Text(
                  badge,
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: accentColor,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              if (isHighlighted)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 7,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accentColor.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Étape active',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accentColor,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
            ],
          ),
          Text(
            headline,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          Text(summary, style: theme.textTheme.bodySmall),
          Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 6,
            children: [
              for (final bullet in bullets)
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: Icon(
                        Icons.check_circle_outline_rounded,
                        size: 14,
                        color: accentColor,
                      ),
                    ),
                    Expanded(
                      child: Text(bullet, style: theme.textTheme.bodySmall),
                    ),
                  ],
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LoopStepRow extends StatelessWidget {
  const _LoopStepRow({
    required this.step,
    required this.title,
    required this.detail,
  });

  final String step;
  final String title;
  final String detail;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      spacing: 10,
      children: [
        Container(
          width: 22,
          height: 22,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: colors.primaryContainer,
            shape: BoxShape.circle,
          ),
          child: Text(
            step,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onPrimaryContainer,
              fontWeight: FontWeight.w800,
            ),
          ),
        ),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            spacing: 2,
            children: [
              Text(
                title,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                detail,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

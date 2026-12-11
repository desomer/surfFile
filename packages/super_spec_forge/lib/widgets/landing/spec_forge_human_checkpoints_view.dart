/// Vue de l'onglet « Points de contrôle » de la page de présentation `SpecForge`
/// présentant d'abord les risques d'une IA insuffisamment cadrée puis la liste
/// structurée des points de contrôle humains impératifs outillés par SpecForge
/// ([SpecForgeHumanCheckpointsView]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Modèle immuable d'un risque majeur lorsque l'IA n'est pas suffisamment cadrée.
@immutable
class _UncappedAiRisk {
  const _UncappedAiRisk({
    required this.title,
    required this.detail,
    required this.icon,
  });

  final String title;
  final String detail;
  final IconData icon;
}

/// Modèle immuable d'un point de contrôle humain impératif outillé par SpecForge.
@immutable
class HumanCheckpointItem {
  /// Crée un point de contrôle humain.
  const HumanCheckpointItem({
    required this.code,
    required this.phase,
    required this.title,
    required this.personas,
    required this.humanDecision,
    required this.specForgeSupport,
    required this.riskIfSkipped,
    required this.icon,
    required this.action,
  });

  /// Code séquentiel stable (`PC-01`..`PC-11`).
  final String code;

  /// Étape du cycle (`Spec`, `Design`, `Test`, `Build`, `Run`).
  final String phase;

  /// Titre clair du point de contrôle.
  final String title;

  /// Personas humains responsables de ce contrôle.
  final List<SolutionPersonaLane> personas;

  /// Ce que l'humain doit vérifier et arbitrer (décision non délégable à l'IA).
  final String humanDecision;

  /// Comment SpecForge outille concrètement cette vérification.
  final String specForgeSupport;

  /// Conséquence concrète si l'on laisse l'IA décider seule à cette étape.
  final String riskIfSkipped;

  /// Icône illustrant le contrôle.
  final IconData icon;

  /// Raccourci vers l'écran SpecForge permettant d'exécuter ce contrôle.
  final SolutionQuickAction action;
}

/// Vue Flutter de l'onglet « Points de contrôle » présentant les risques d'une IA
/// non cadrée et les 11 jalons humains impératifs de bout en bout.
class SpecForgeHumanCheckpointsView extends StatefulWidget {
  /// Crée la vue « Points de contrôle ».
  const SpecForgeHumanCheckpointsView({
    this.onOpenDestination,
    super.key,
  });

  /// Callback optionnel déclenché lorsqu'un raccourci d'action est cliqué.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  /// Liste ordonnée des 11 points de contrôle humains impératifs.
  static const List<HumanCheckpointItem> checkpoints = <HumanCheckpointItem>[
    HumanCheckpointItem(
      code: 'PC-01',
      phase: 'Spec',
      title: 'Verrouiller le périmètre, les Non-objectifs & le Glossaire',
      personas: <SolutionPersonaLane>[
        SolutionPersonaLane.product,
        SolutionPersonaLane.architect,
      ],
      humanDecision:
          'Arbitrer explicitement ce qui entre dans le lot (MoSCoW), définir les Non-objectifs (ce que l’IA a interdiction d’inventer) et valider les définitions canoniques du vocabulaire métier.',
      specForgeSupport:
          'Glossaire d’entreprise, Lexique projet et atelier Vision & Cadrage injectés automatiquement dans tous les agents IA.',
      riskIfSkipped:
          'L’IA « comble le vide » en inventant des fonctionnalités hors périmètre et multiplie les termes ambigus dès le premier prompt.',
      icon: Icons.language_rounded,
      action: SolutionQuickAction(
        label: 'Glossaire d’entreprise',
        destination: SpecForgeSolutionDestination.specCompanyGlossary,
        icon: Icons.language_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-02',
      phase: 'Spec',
      title: 'Valider les Objets métiers, Règles RG-xxx & faits de Rétro-spec',
      personas: <SolutionPersonaLane>[SolutionPersonaLane.product],
      humanDecision:
          'Relire chaque objet métier (attributs, bornes, cardinalités), confirmer les règles de gestion RG-xxx sur des cas concrets et trancher entre faits observés et hypothèses inférées sur le legacy.',
      specForgeSupport:
          'Event Storming plein écran, Arbre & Inspecteur JSON Schema Draft 2020-12 avec validateur Seed en direct, Example Mapping 4 couleurs et Reverse Spec sourcée fichier/ligne.',
      riskIfSkipped:
          'Des règles métier erronées ou incomplètes se propagent silencieusement dans les APIs, les bases de données et le code généré.',
      icon: Icons.auto_awesome_rounded,
      action: SolutionQuickAction(
        label: 'Wizard de spécification',
        destination: SpecForgeSolutionDestination.specWizard,
        icon: Icons.auto_awesome_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-03',
      phase: 'Spec',
      title: 'Confronter les Parcours UX & Maquettes interactives haute fidélité',
      personas: <SolutionPersonaLane>[SolutionPersonaLane.product],
      humanDecision:
          'Valider avec les utilisateurs finaux les parcours, la navigation et des maquettes cliquables très poussées strictement fidèles aux objets métiers découverts avant toute ligne de code.',
      specForgeSupport:
          'Wizard UX & Parcours et Studio de maquettes interactives No-Code branché directement sur les JSON Schemas et jeux de données réels.',
      riskIfSkipped:
          'On génère rapidement une interface qui ne correspond pas aux usages réels ou qui diverge des champs et contraintes du modèle métier.',
      icon: Icons.dashboard_customize_outlined,
      action: SolutionQuickAction(
        label: 'Studio de maquettes interactives',
        destination: SpecForgeSolutionDestination.buildFrontNoCode,
        icon: Icons.dashboard_customize_outlined,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-04',
      phase: 'Spec',
      title: 'Statuer le Go / No-Go sur l’Audit 360° & le Chiffrage PERT / TCO',
      personas: <SolutionPersonaLane>[
        SolutionPersonaLane.product,
        SolutionPersonaLane.architect,
      ],
      humanDecision:
          'Examiner le score de maturité /100, lever les incohérences inter-features et approuver la trajectoire budgétaire CAPEX / OPEX (1, 3 et 5 ans) avant d’engager les équipes en Design et Build.',
      specForgeSupport:
          'Audit déterministe 360° (Spec, UX, QA, dérive Design) + estimateur PERT 3 points lié à la grille TJM d’entreprise et au simulateur de gain IA.',
      riskIfSkipped:
          'Un dossier immature part en développement : les corrections tardives coûtent 2× à 5× plus cher en tokens IA et en reprise humaine.',
      icon: Icons.fact_check_rounded,
      action: SolutionQuickAction(
        label: 'Audit 360° Go/No-Go',
        destination: SpecForgeSolutionDestination.specProjectAudit,
        icon: Icons.fact_check_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-05',
      phase: 'Design',
      title: 'Arbitrer la Promotion Design, le Merge 3-voies & les Nommages',
      personas: <SolutionPersonaLane>[SolutionPersonaLane.architect],
      humanDecision:
          'Contrôler chaque diff (+ / ~ / -) lors de la promotion vers les domaines, valider les invariants de la Couche Domain (7 volets) et les Value Objects, et bloquer tout synonyme toxique.',
      specForgeSupport:
          'Moteur de Promotion & Merge 3-voies, Modèles & Contrats DDD, Dictionnaire technique et Garde-fou de Gouvernance Glossaire.',
      riskIfSkipped:
          'Les agents créent `client_id` dans un service et `customer_account_id` dans un autre, détruisant la cohérence du SI polyrepo.',
      icon: Icons.gpp_good_outlined,
      action: SolutionQuickAction(
        label: 'Gouvernance Glossaire',
        destination: SpecForgeSolutionDestination.designGlossaryGovernance,
        icon: Icons.gpp_good_outlined,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-06',
      phase: 'Design',
      title: 'Approuver l’Urbanisation SI, les ADR (MADR) & les Patterns GoF',
      personas: <SolutionPersonaLane>[SolutionPersonaLane.architect],
      humanDecision:
          'Valider les frontières de Bounded Contexts, signer les décisions structurantes (ADR au statut Accepté) et imposer explicitement les Design Patterns GoF adaptés plutôt que de laisser l’IA improviser.',
      specForgeSupport:
          'Capability Map, Context Map DDD, Modèle C4, Plan en poupées russes, Registre MADR exécutable et catalogue argumenté des 22 Patterns GoF.',
      riskIfSkipped:
          'Érosion rapide d’architecture (couplage inter-domaines, abstractions incohérentes, choix techniques contradictoires entre sprints).',
      icon: Icons.gavel_rounded,
      action: SolutionQuickAction(
        label: 'Registre des ADR',
        destination: SpecForgeSolutionDestination.designAdr,
        icon: Icons.gavel_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-07',
      phase: 'Design',
      title: 'Valider les Use Cases, Sagas (Compensations) & Contrats API / UI',
      personas: <SolutionPersonaLane>[
        SolutionPersonaLane.architect,
        SolutionPersonaLane.engineer,
      ],
      humanDecision:
          'Vérifier les orchestrations, l’idempotence et les matrices de compensation des Sagas en cas d’échec, les contrats OpenAPI/AsyncAPI, les mappings sortants ACL et les guards RBAC Frontend.',
      specForgeSupport:
          'Ateliers Cas d’usage & Sagas, Points d’entrée OpenAPI/AsyncAPI, Mapping double-arbre ACL, Navigation/Guards RBAC et export OpenSpec.',
      riskIfSkipped:
          'Transactions partielles irréversibles en production, contrats cassants entre microservices et contrôles d’accès oubliés côté UI/API.',
      icon: Icons.alt_route_rounded,
      action: SolutionQuickAction(
        label: 'Cas d’usage & Sagas',
        destination: SpecForgeSolutionDestination.designUsecaseOrchestration,
        icon: Icons.alt_route_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-08',
      phase: 'Test',
      title: 'Approuver les Jeux d’essais aux bornes, Scénarios BDD & Suites TDD',
      personas: <SolutionPersonaLane>[
        SolutionPersonaLane.engineer,
        SolutionPersonaLane.product,
      ],
      humanDecision:
          'S’assurer que les cas limites, cas d’erreur et invariants critiques sont verrouillés par des fixtures, scénarios Gherkin et tests TDD validés humainement avant que l’IA n’écrive le code.',
      specForgeSupport:
          'Wizard BDD / Gherkin & TDD (fixtures, `.feature` FR/EN, matrices Red → Green → Refactor) et audit de couverture 360° RG-xxx ↔ Tests.',
      riskIfSkipped:
          'L’IA écrit des tests complaisants qui valident son propre code buggé au lieu de vérifier le comportement métier attendu.',
      icon: Icons.science_rounded,
      action: SolutionQuickAction(
        label: 'Wizard BDD & TDD',
        destination: SpecForgeSolutionDestination.specQaWizard,
        icon: Icons.science_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-09',
      phase: 'Spec → Build',
      title: 'Arbitrer le découpage User Stories (SPIDR / INVEST) & Couverture 100 %',
      personas: <SolutionPersonaLane>[
        SolutionPersonaLane.product,
        SolutionPersonaLane.engineer,
      ],
      humanDecision:
          'Valider la granularité verticale de chaque User Story (INVEST), vérifier qu’aucune exigence EXF, règle RG-xxx, écran SCR ou scénario Gherkin SCN ne reste orphelin, et trancher entre mise à jour d’un ticket existant (`REQ-xxx`) ou création.',
      specForgeSupport:
          'Wizard User Stories en 5 étapes (pré-découpage déterministe, raffinement IA, détection d’orphelins et cycles, atelier Three Amigos intégré et réconciliation 1-pour-1 avec le backlog).',
      riskIfSkipped:
          'Des stories trop grosses ou purement techniques partent en sprint, des règles métier critiques sont oubliées et des tickets en doublon polluent le backlog.',
      icon: Icons.playlist_add_check_rounded,
      action: SolutionQuickAction(
        label: 'Wizard User Stories',
        destination: SpecForgeSolutionDestination.specUserStoryWizard,
        icon: Icons.playlist_add_check_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-10',
      phase: 'Build',
      title: 'Qualifier les Issues, Cadrer les Stacks & Relire le Code (Day 2)',
      personas: <SolutionPersonaLane>[SolutionPersonaLane.engineer],
      humanDecision:
          'Challenger les tickets en atelier Three Amigos, contrôler les règles de stack (9 couches) puis effectuer une revue de code humaine chirurgicale (latence P99, BOLA/IDOR, fuites PII, simplicité) avant merge.',
      specForgeSupport:
          'Backlog Build & atelier multi-agents Three Amigos, profils de Stacks techniques, Prompts Hexagonaux / Delta (vN → vN+1) et workspace Git intégré.',
      riskIfSkipped:
          'Code spaghetti sur-complexifié, failles de sécurité silencieuses et perte totale de maîtrise humaine face aux incidents (« Mur du Day 2 »).',
      icon: Icons.construction_rounded,
      action: SolutionQuickAction(
        label: 'Prompts agentiques',
        destination: SpecForgeSolutionDestination.buildAgenticPrompts,
        icon: Icons.terminal_rounded,
        primary: true,
      ),
    ),
    HumanCheckpointItem(
      code: 'PC-11',
      phase: 'Run',
      title: 'Contrôler les Secrets, les Tâches SRE & l’Analyse Ishikawa IT',
      personas: <SolutionPersonaLane>[
        SolutionPersonaLane.engineer,
        SolutionPersonaLane.architect,
      ],
      humanDecision:
          'Valider la séparation et le chiffrement des secrets par environnement, superviser les tâches récurrentes d’exploitation et arbitrer les plans d’action causes racines après incident.',
      specForgeSupport:
          'Chiffrement fort AES-256-GCM dans le coffre OS, catalogue de Tâches récurrentes SRE, diagrammes d’Ishikawa IT et escalade vers Spec/ADR.',
      riskIfSkipped:
          'Fuites de clés, rustines promptées dans l’urgence qui aggravent la dette et récurrence des mêmes incidents en production.',
      icon: Icons.autorenew_rounded,
      action: SolutionQuickAction(
        label: 'Tâches & Ishikawa IT',
        destination: SpecForgeSolutionDestination.runRecurringTasks,
        icon: Icons.autorenew_rounded,
        primary: true,
      ),
    ),
  ];

  @override
  State<SpecForgeHumanCheckpointsView> createState() =>
      _SpecForgeHumanCheckpointsViewState();
}

class _SpecForgeHumanCheckpointsViewState
    extends State<SpecForgeHumanCheckpointsView> {
  SolutionPersonaLane? _selectedPersonaFilter;

  static const List<_UncappedAiRisk> _uncappedAiRisks = <_UncappedAiRisk>[
    _UncappedAiRisk(
      title: '1. Hallucination fonctionnelle (« combler le vide »)',
      detail:
          'Un LLM ne tolère pas l’ambiguïté : dès qu’une spécification est incomplète ou sans Non-objectifs, l’IA invente des règles, des champs ou des écrans jamais validés par le métier.',
      icon: Icons.edit_note_rounded,
    ),
    _UncappedAiRisk(
      title: '2. Over-engineering agentique & coûts doublés',
      detail:
          'Sans cadre d’architecture ni patterns imposés, les agents créent des abstractions prématurées, multiplient les fichiers inutiles et font payer deux fois : génération sur-dimensionnée puis nettoyage.',
      icon: Icons.layers_clear_outlined,
    ),
    _UncappedAiRisk(
      title: '3. Dérive sémantique & duplication des règles métier',
      detail:
          'Sans glossaire gouverné ni registre unique de contrats, l’IA introduit des synonymes toxiques (`client_id` vs `customer_account_id`) et duplique la même règle de calcul de façon contradictoire.',
      icon: Icons.content_copy_rounded,
    ),
    _UncappedAiRisk(
      title: '4. Érosion d’architecture (Architecture Drift)',
      detail:
          'Pour aller vite, l’agent contourne les frontières DDD, couple les Bounded Contexts, met la logique métier dans l’infra et oublie l’idempotence comme les compensations de Sagas.',
      icon: Icons.account_tree_outlined,
    ),
    _UncappedAiRisk(
      title: '5. Failles de sécurité silencieuses & tests complaisants',
      detail:
          'Un code IA qui passe ses propres tests peut embarquer des failles BOLA/IDOR, des fuites PII dans les logs ou des dépendances non auditées si l’humain ne verrouille pas BDD/TDD et revue.',
      icon: Icons.security_rounded,
    ),
    _UncappedAiRisk(
      title: '6. Dette cognitive & « Mur du Day 2 »',
      detail:
          'Si l’IA décide de tout sans validation humaine, personne ne comprend plus vraiment le système. À la première panne critique en production, le MTTR explose et les rustines aggravent la dette.',
      icon: Icons.nightlight_round,
    ),
  ];

  Color _personaColor(
    SolutionPersonaLane lane,
    ColorScheme colors,
    bool isDark,
  ) => switch (lane) {
    SolutionPersonaLane.product =>
      isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706),
    SolutionPersonaLane.architect => colors.primary,
    SolutionPersonaLane.engineer =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    SolutionPersonaLane.transverse => colors.tertiary,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final filtered = _selectedPersonaFilter == null
        ? SpecForgeHumanCheckpointsView.checkpoints
        : SpecForgeHumanCheckpointsView.checkpoints
              .where((item) => item.personas.contains(_selectedPersonaFilter))
              .toList(growable: false);

    return SingleChildScrollView(
      key: const ValueKey('checkpoints-scroll-view'),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeaderBanner(theme, colors, isDark),
              const SizedBox(height: 28),
              _buildRisksSection(theme, colors),
              const SizedBox(height: 36),
              _buildCheckpointsHeader(theme, colors, isDark, filtered.length),
              const SizedBox(height: 16),
              Column(
                key: const ValueKey('checkpoints-list-section'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < filtered.length; i++) ...[
                    if (i > 0) const SizedBox(height: 14),
                    _buildCheckpointCard(
                      item: filtered[i],
                      theme: theme,
                      colors: colors,
                      isDark: isDark,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 32),
              _buildGoldenRuleSummary(theme, colors, isDark),
              const SizedBox(height: 20),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderBanner(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Container(
      key: const ValueKey('checkpoints-header-banner'),
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              colors.surfaceContainerHigh,
              colors.primary,
              isDark ? 0.14 : 0.08,
            )!,
            colors.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: colors.primary.withValues(alpha: isDark ? 0.34 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(999),
            ),
            child: Text(
              'GOUVERNANCE HUMAIN-DANS-LA-BOUCLE · NE PAS LAISSER L’IA TOUT DÉCIDER',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'L’IA accélère et propose. L’humain arbitre, contrôle et signe chaque jalon critique.',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Dans un SI d’entreprise, déléguer aveuglément les décisions métier, d’architecture et de sécurité à des agents autonomes fabrique une dette silencieuse irréversible. SpecForge matérialise ${SpecForgeHumanCheckpointsView.checkpoints.length} points de contrôle humains impératifs — rapides, visuels et outillés — pour garder la pleine maîtrise de l’idée jusqu’au Run.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRisksSection(ThemeData theme, ColorScheme colors) {
    return Container(
      key: const ValueKey('checkpoints-ai-risks-section'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.errorContainer.withValues(alpha: 0.22),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.error.withValues(alpha: 0.30),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.warning_amber_rounded,
                size: 24,
                color: colors.error,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'Rappel — Ce qui arrive si l’IA n’est pas suffisamment cadrée par l’humain',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            'Avant de parcourir les jalons de contrôle, voici les 6 dérives systémiques observées dès qu’une équipe laisse les agents IA concevoir, architecturer et coder sans verrou humain :',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.45,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 820 ? 2 : 1;
              final itemWidth =
                  (constraints.maxWidth - (columns - 1) * 16) / columns;
              return Wrap(
                spacing: 16,
                runSpacing: 12,
                children: [
                  for (final risk in _uncappedAiRisks)
                    SizedBox(
                      width: itemWidth,
                      child: Container(
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest.withValues(
                            alpha: 0.72,
                          ),
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colors.error.withValues(alpha: 0.22),
                          ),
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Padding(
                              padding: const EdgeInsets.only(top: 2),
                              child: Icon(
                                risk.icon,
                                size: 19,
                                color: colors.error,
                              ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    risk.title,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                  const SizedBox(height: 4),
                                  Text(
                                    risk.detail,
                                    style: theme.textTheme.bodySmall?.copyWith(
                                      fontSize: 12.5,
                                      height: 1.42,
                                      color: colors.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildCheckpointsHeader(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
    int count,
  ) {
    return Wrap(
      spacing: 16,
      runSpacing: 12,
      alignment: WrapAlignment.spaceBetween,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'LES ${SpecForgeHumanCheckpointsView.checkpoints.length} POINTS DE CONTRÔLE IMPÉRATIFS DE L’HUMAIN',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$count jalon(s) de validation outillés par SpecForge',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            _buildFilterPill(
              chipKey: const ValueKey('checkpoints-filter-all'),
              label: 'Tous les rôles',
              selected: _selectedPersonaFilter == null,
              accent: colors.primary,
              onTap: () => setState(() => _selectedPersonaFilter = null),
              theme: theme,
              colors: colors,
            ),
            for (final lane in const <SolutionPersonaLane>[
              SolutionPersonaLane.product,
              SolutionPersonaLane.architect,
              SolutionPersonaLane.engineer,
            ])
              _buildFilterPill(
                chipKey: ValueKey('checkpoints-filter-${lane.id}'),
                label: lane.label,
                icon: lane.icon,
                selected: _selectedPersonaFilter == lane,
                accent: _personaColor(lane, colors, isDark),
                onTap: () => setState(() {
                  _selectedPersonaFilter =
                      _selectedPersonaFilter == lane ? null : lane;
                }),
                theme: theme,
                colors: colors,
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildFilterPill({
    required Key chipKey,
    required String label,
    required bool selected,
    required Color accent,
    required VoidCallback onTap,
    required ThemeData theme,
    required ColorScheme colors,
    IconData? icon,
  }) {
    return Material(
      key: chipKey,
      color: selected
          ? accent.withValues(alpha: 0.16)
          : colors.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: selected
              ? accent
              : colors.outlineVariant.withValues(alpha: 0.8),
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 15,
                  color: selected ? accent : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 6),
              ],
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCheckpointCard({
    required HumanCheckpointItem item,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final primaryAccent = _personaColor(item.personas.first, colors, isDark);

    return Container(
      key: ValueKey('checkpoint-card-${item.code}'),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: primaryAccent.withValues(alpha: isDark ? 0.24 : 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(
                    color: primaryAccent.withValues(alpha: 0.45),
                  ),
                ),
                child: Text(
                  '${item.code} · ${item.phase}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: isDark ? primaryAccent : colors.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  color: colors.errorContainer.withValues(alpha: 0.35),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.verified_user_outlined,
                      size: 13,
                      color: colors.error,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      'Validation humaine impérative',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              for (final persona in item.personas)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _personaColor(persona, colors, isDark)
                          .withValues(alpha: 0.45),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        persona.icon,
                        size: 13,
                        color: _personaColor(persona, colors, isDark),
                      ),
                      const SizedBox(width: 5),
                      Text(
                        persona.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(9),
                decoration: BoxDecoration(
                  color: primaryAccent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(item.icon, size: 20, color: primaryAccent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  item.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
              ),
              if (widget.onOpenDestination != null) ...[
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  key: ValueKey('checkpoint-action-${item.code}'),
                  onPressed: () =>
                      widget.onOpenDestination!(item.action.destination),
                  icon: Icon(item.action.icon, size: 15),
                  label: Text(item.action.label),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 860 ? 3 : 1;
              final colWidth =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;
              return Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: colWidth,
                    child: _CheckpointDetailTile(
                      icon: Icons.person_outline_rounded,
                      accentColor: primaryAccent,
                      label: 'Ce que l’humain décide',
                      body: item.humanDecision,
                    ),
                  ),
                  SizedBox(
                    width: colWidth,
                    child: _CheckpointDetailTile(
                      icon: Icons.handyman_outlined,
                      accentColor: colors.primary,
                      label: 'Outillage SpecForge',
                      body: item.specForgeSupport,
                    ),
                  ),
                  SizedBox(
                    width: colWidth,
                    child: _CheckpointDetailTile(
                      icon: Icons.report_problem_outlined,
                      accentColor: colors.error,
                      label: 'Si laissé à l’IA seule',
                      body: item.riskIfSkipped,
                      isWarning: true,
                    ),
                  ),
                ],
              );
            },
          ),
        ],
      ),
    );
  }

  Widget _buildGoldenRuleSummary(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Container(
      key: const ValueKey('checkpoints-golden-rule-box'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.primaryContainer.withValues(alpha: isDark ? 0.28 : 0.42),
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.primary.withValues(alpha: 0.30),
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Icon(
            Icons.shield_rounded,
            size: 24,
            color: colors.primary,
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'La règle d’or des 3 Harnais de Gouvernance',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  'Verrou Métier (PC-01 → PC-04) + Verrou Architecture & Contrats (PC-05 → PC-07) + Verrou Qualité, Code & Run (PC-08 → PC-10) : l’IA produit à pleine vitesse uniquement à l’intérieur de décisions validées par vos experts humains et traçables sous Git.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    height: 1.48,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CheckpointDetailTile extends StatelessWidget {
  const _CheckpointDetailTile({
    required this.icon,
    required this.accentColor,
    required this.label,
    required this.body,
    this.isWarning = false,
  });

  final IconData icon;
  final Color accentColor;
  final String label;
  final String body;
  final bool isWarning;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isWarning
            ? colors.errorContainer.withValues(alpha: 0.14)
            : colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: isWarning
              ? colors.error.withValues(alpha: 0.25)
              : colors.outlineVariant.withValues(alpha: 0.65),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(icon, size: 15, color: accentColor),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  label,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.onSurface,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12.5,
              height: 1.42,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

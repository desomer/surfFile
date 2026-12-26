/// Vue de l'onglet « Approche DDD & BDD » de la page de présentation `SpecForge`
/// détaillant comment les approches *Domain-Driven Design* (DDD) et
/// *Behavior-Driven Development* (BDD) sont unifiées et outillées de bout en
/// bout dans `SpecForge` ([ParadigmPillarCategory],
/// [DomainBehaviorPillarSpec], [CompilationLoopStep],
/// [SpecForgeDomainBehaviorView]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Catégorie méthodologique d'un pilier appliqué dans `SpecForge`.
enum ParadigmPillarCategory {
  /// Approche Domain-Driven Design (langage omniprésent, Bounded Contexts, modèle & architecture hexagonale).
  domainDriven(
    id: 'ddd',
    label: 'Domain-Driven (DDD)',
    shortLabel: 'DDD',
    icon: Icons.hub_outlined,
  ),

  /// Approche Behavior-Driven Development (découverte par l'exemple, Gherkin, BDD/TDD).
  behaviorDriven(
    id: 'bdd',
    label: 'Behavior-Driven (BDD)',
    shortLabel: 'BDD',
    icon: Icons.fact_check_outlined,
  ),

  /// Passerelle unifiée où DDD et BDD s'alimentent mutuellement dans SpecForge.
  convergence(
    id: 'convergence',
    label: 'Convergence DDD × BDD',
    shortLabel: 'DDD × BDD',
    icon: Icons.merge_type_rounded,
  );

  const ParadigmPillarCategory({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.icon,
  });

  /// Identifiant stable de la catégorie.
  final String id;

  /// Libellé complet affiché dans les filtres et badges.
  final String label;

  /// Libellé compact.
  final String shortLabel;

  /// Icône associée.
  final IconData icon;
}

/// Fiche détaillée d'un concept DDD / BDD et de son application concrète dans `SpecForge`.
@immutable
class DomainBehaviorPillarSpec {
  /// Crée une fiche de pilier méthodologique.
  const DomainBehaviorPillarSpec({
    required this.id,
    required this.code,
    required this.category,
    required this.title,
    required this.conceptQuestion,
    required this.theoryPrinciple,
    required this.specForgeApplication,
    required this.artefacts,
    required this.icon,
    this.action,
  });

  /// Identifiant unique et stable.
  final String id;

  /// Code affiché (`DDD-01`, `BDD-01`, `CONV-01`…).
  final String code;

  /// Catégorie (`DDD`, `BDD` ou `Convergence`).
  final ParadigmPillarCategory category;

  /// Titre du pilier.
  final String title;

  /// Question clé à laquelle répond ce pilier.
  final String conceptQuestion;

  /// Principe fondateur issu du DDD ou du BDD classique.
  final String theoryPrinciple;

  /// Comment SpecForge l'outille concrètement pour piloter humains et agents IA.
  final String specForgeApplication;

  /// Artefacts concrets produits et versionnés sous Git.
  final List<String> artefacts;

  /// Icône représentative.
  final IconData icon;

  /// Raccourci optionnel vers l'atelier correspondant dans `SpecForge`.
  final SolutionQuickAction? action;
}

/// Étape de la boucle de compilation unifiée `DDD × BDD → Build`.
@immutable
class CompilationLoopStep {
  /// Crée une étape de la boucle de compilation.
  const CompilationLoopStep({
    required this.stepNumber,
    required this.title,
    required this.dddContribution,
    required this.bddContribution,
    required this.outputForAi,
  });

  /// Numéro d'ordre (`01`..`04`).
  final String stepNumber;

  /// Titre de l'étape.
  final String title;

  /// Apport de l'approche Domain-Driven à cette étape.
  final String dddContribution;

  /// Apport de l'approche Behavior-Driven à cette étape.
  final String bddContribution;

  /// Résultat compilé fourni aux agents IA et aux développeurs.
  final String outputForAi;
}

/// Vue Flutter de l'onglet « Approche DDD & BDD » expliquant l'application
/// concrète du *Domain-Driven Design* et du *Behavior-Driven Development* dans
/// `SpecForge`.
class SpecForgeDomainBehaviorView extends StatefulWidget {
  /// Crée la vue « Approche DDD & BDD ».
  const SpecForgeDomainBehaviorView({
    this.onOpenDestination,
    super.key,
  });

  /// Callback optionnel déclenché lorsqu'un raccourci d'action est cliqué.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  /// Catalogue des 9 piliers structurant l'application DDD & BDD dans `SpecForge`.
  static const List<DomainBehaviorPillarSpec> pillars =
      <DomainBehaviorPillarSpec>[
        DomainBehaviorPillarSpec(
          id: 'ddd_ubiquitous_language',
          code: 'DDD-01',
          category: ParadigmPillarCategory.domainDriven,
          title: 'Ubiquitous Language & Gouvernance anti-synonymes',
          conceptQuestion:
              'Comment garantir que Métier, Produit, Architectes, Devs et IA utilisent exactement les mêmes mots ?',
          theoryPrinciple:
              'Dans le DDD d’Eric Evans, le Langage Omniprésent élimine les traductions approximatives entre experts métier et code. Chaque terme a une définition unique au sein de son contexte.',
          specForgeApplication:
              'SpecForge rend le langage omniprésent exécutable : le Glossaire d’entreprise, le Lexique projet et le Dictionnaire technique sont injectés dans tous les agents IA, et le garde-fou « Gouvernance Glossaire » bloque les synonymes toxiques (`client_id` vs `customer_account_id`) jusque dans les DTOs et événements.',
          artefacts: <String>[
            'Glossaire d’entreprise partagé',
            'Lexique par projet / évolution',
            'Garde-fou Gouvernance Glossaire & Dictionnaire technique',
          ],
          icon: Icons.language_rounded,
          action: SolutionQuickAction(
            label: 'Gouvernance Glossaire',
            destination: SpecForgeSolutionDestination.designGlossaryGovernance,
            icon: Icons.gpp_good_outlined,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'ddd_strategic_design',
          code: 'DDD-02',
          category: ParadigmPillarCategory.domainDriven,
          title: 'Strategic Design : Bounded Contexts, Context Map & C4',
          conceptQuestion:
              'Comment tracer les frontières du SI et éviter que l’IA ne crée un monolithe couplé ?',
          theoryPrinciple:
              'Le Strategic Design distingue les domaines Core, Supporting et Generic, isole chaque modèle dans un Bounded Context avec son Owner Team et explicite les relations amont/aval (OHS/PL, ACL, Shared Kernel, Customer/Supplier).',
          specForgeApplication:
              'Le Wizard Urbanisation & Context Map (5 étapes) relie de façon vivante Capability Map L1/L2 → Bounded Contexts → Context Map DDD interactive → Applicatifs → Modèle C4 (L1/L2), complété par le Plan interactif du SI zoomable et des audits de cohérence déterministes.',
          artefacts: <String>[
            'Capability Map L1/L2 & Value Streams',
            'Context Map DDD & Dépendances critiques',
            'Diagrammes C4 synchronisés & Plan en poupées russes',
          ],
          icon: Icons.account_tree_rounded,
          action: SolutionQuickAction(
            label: 'Urbanisation & Context Map',
            destination: SpecForgeSolutionDestination.designContextMap,
            icon: Icons.account_tree_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'ddd_tactical_domain',
          code: 'DDD-03',
          category: ParadigmPillarCategory.domainDriven,
          title: 'Tactical Design : Agrégats, Value Objects & Couche Domain pure',
          conceptQuestion:
              'Comment exprimer la logique métier pure sans la polluer par la base de données ou le framework ?',
          theoryPrinciple:
              'Les entités, agrégats (garants d’invariants), Value Objects immuables, Domain Events et Policy Services concentrent les règles métier au cœur du modèle, indépendamment de l’infrastructure.',
          specForgeApplication:
              'Les objets métiers sont d’abord typés en JSON Schema Draft 2020-12 puis promus en Design : Catalogue de Value Objects (Shared Kernel & par domaine) et Couche Domain à 8 volets (RG, Invariants, State changing, Query, Policy Services, Factory, Domain events, Persistence policy) testable en sandbox QuickJS pur.',
          artefacts: <String>[
            'JSON Schemas stricts & validateur Seed',
            'Catalogue Value Objects immuables',
            'Couche Domain 8 volets & preview QuickJS sans infra',
          ],
          icon: Icons.diamond_outlined,
          action: SolutionQuickAction(
            label: 'Modèles & Contrats DDD',
            destination: SpecForgeSolutionDestination.designModelsContracts,
            icon: Icons.data_object_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'ddd_hexagonal_sagas',
          code: 'DDD-04',
          category: ParadigmPillarCategory.domainDriven,
          title: 'Architecture Hexagonale, Sagas & Anti-Corruption Layer (ACL)',
          conceptQuestion:
              'Comment brancher APIs, événements et systèmes externes sans corrompre le domaine ?',
          theoryPrinciple:
              'Ports & Adapters (Hexagonal) sépare le domaine des points d’entrée (REST, messaging) et des adaptateurs sortants via des couches anti-corruption (ACL), tandis que les Sagas orchestrent les transactions distribuées avec compensation.',
          specForgeApplication:
              'SpecForge modélise les Use Cases, les Sagas avec matrice de compensation & idempotence, les 22 Design Patterns GoF argumentés, les contrats entrants OpenAPI/AsyncAPI, le mapping sortant double-arbre ACL et compile des prompts Build sur 9 couches hexagonales.',
          artefacts: <String>[
            'Use Cases, Sagas & Patterns GoF',
            'Contrats OpenAPI 3 / AsyncAPI & Mapping ACL',
            'Prompts Build Architecture Hexagonale (9 couches)',
          ],
          icon: Icons.alt_route_rounded,
          action: SolutionQuickAction(
            label: 'Cas d’usage & Sagas',
            destination: SpecForgeSolutionDestination.designUsecaseOrchestration,
            icon: Icons.alt_route_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'bdd_discovery_three_amigos',
          code: 'BDD-01',
          category: ParadigmPillarCategory.behaviorDriven,
          title: 'Découverte collaborative : Three Amigos & Example Mapping',
          conceptQuestion:
              'Comment lever les zones d’ombre et les cas limites avant d’écrire une seule ligne de code ?',
          theoryPrinciple:
              'La phase « Discovery » du BDD réunit Produit, Dev et QA (Three Amigos) autour de l’Example Mapping 4 couleurs : Story (jaune), Règles (bleu), Exemples concrets (vert) et Questions ouvertes (rouge).',
          specForgeApplication:
              'SpecForge intègre nativement l’Example Mapping 4 couleurs à l’étape 7 du Wizard Spec, et propose sur chaque ticket ou User Story l’atelier multi-agents « Three Amigos » (2 à N experts IA challengés par l’humain) pour enrichir le brief ou découper un sujet complexe.',
          artefacts: <String>[
            'Tableau Example Mapping 4 couleurs relié aux RG-xxx',
            'Sessions Three Amigos traçables sur les tickets',
          ],
          icon: Icons.view_kanban_outlined,
          action: SolutionQuickAction(
            label: 'Ouvrir le Wizard Spec',
            destination: SpecForgeSolutionDestination.specWizard,
            icon: Icons.auto_awesome_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'bdd_gherkin_executable',
          code: 'BDD-02',
          category: ParadigmPillarCategory.behaviorDriven,
          title: 'Formulation Gherkin (.feature FR/EN) & Jeux d’essais aux bornes',
          conceptQuestion:
              'Comment transformer une règle métier textuelle en critère d’acceptation vérifiable sans ambiguïté ?',
          theoryPrinciple:
              'La phase « Formulation » du BDD traduit les exemples retenus en scénarios structurés Given / When / Then (Étant donné / Quand / Alors) compréhensibles par le métier comme par les frameworks de test.',
          specForgeApplication:
              'Le Wizard BDD / Gherkin & TDD génère et édite les fixtures concrètes (cas nominaux, bornes JSON Schema, cas d’erreur RG) puis formalise les fichiers `.feature` officiels en français (`# language: fr`) ou en anglais, avec Plans de Scénarios et tables d’Exemples.',
          artefacts: <String>[
            'Fixtures déterministes aux bornes',
            'Fichiers `.feature` Gherkin (FR / EN)',
          ],
          icon: Icons.fact_check_outlined,
          action: SolutionQuickAction(
            label: 'Wizard BDD & TDD',
            destination: SpecForgeSolutionDestination.specQaWizard,
            icon: Icons.science_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'bdd_tdd_coverage',
          code: 'BDD-03',
          category: ParadigmPillarCategory.behaviorDriven,
          title: 'Boucle TDD (Red → Green → Refactor) & Couverture 360°',
          conceptQuestion:
              'Comment empêcher l’IA d’écrire des tests complaisants qui ne testent que son propre code ?',
          theoryPrinciple:
              'Le BDD s’articule avec le TDD à l’échelle unitaire : on verrouille d’abord le comportement attendu (Arrange / Act / Assert) avant d’implémenter, puis on vérifie qu’aucune règle n’est orpheline.',
          specForgeApplication:
              'Les suites TDD atomiques et les cas Gherkin sont validés en amont puis injectés directement dans les prompts d’implémentation et de test Build. L’Audit 360° calcule automatiquement la couverture Métier + UX ↔ Tests.',
          artefacts: <String>[
            'Matrices TDD unitaires Arrange / Act / Assert',
            'Audit de couverture 360° RG-xxx & Écrans ↔ Tests',
          ],
          icon: Icons.science_rounded,
          action: SolutionQuickAction(
            label: 'Audit 360° Go/No-Go',
            destination: SpecForgeSolutionDestination.specProjectAudit,
            icon: Icons.fact_check_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'conv_event_storming_stories',
          code: 'CONV-01',
          category: ParadigmPillarCategory.convergence,
          title: 'Event Storming & User Stories SPIDR / INVEST (le pont naturel)',
          conceptQuestion:
              'Où la modélisation DDD rencontre-t-elle concrètement le découpage agile et le comportement BDD ?',
          theoryPrinciple:
              'L’Event Storming fait émerger à la fois les frontières de domaines/agrégats (DDD) et la chronologie comportementale Acteur → Commande → Événement → Politique (BDD).',
          specForgeApplication:
              'SpecForge relie la frise Event Storming plein écran aux Objets métiers, aux Écrans UX et aux scénarios Gherkin, puis les compile via le Wizard User Stories SPIDR / INVEST (5 étapes) avec couverture 100 % sans orphelins (`EXF`, `RG`, `SCR`, `SCN`).',
          artefacts: <String>[
            'Frise Event Storming structurée & DSL',
            'User Stories SPIDR / INVEST tracées à 100 %',
          ],
          icon: Icons.bolt_rounded,
          action: SolutionQuickAction(
            label: 'Wizard User Stories',
            destination: SpecForgeSolutionDestination.specUserStoryWizard,
            icon: Icons.playlist_add_check_rounded,
            primary: true,
          ),
        ),
        DomainBehaviorPillarSpec(
          id: 'conv_reverse_merge',
          code: 'CONV-02',
          category: ParadigmPillarCategory.convergence,
          title: 'Rétro-spécification DDD/BDD & Évolution continue (Merge 3-voies)',
          conceptQuestion:
              'Comment appliquer DDD + BDD sur un SI existant sans tout réécrire et sans dériver en Lot N+1 ?',
          theoryPrinciple:
              'Un modèle vivant doit refléter le code réel en production et absorber les évolutions futures sans casser les contrats ni perdre la traçabilité des comportements attendus.',
          specForgeApplication:
              'Reverse Spec extrait depuis le dépôt source les Bounded Contexts, règles (Quand / Si / Alors) et parcours Event Storming avec preuve fichier/ligne. En Lot N+1, le moteur de Promotion & Merge 3-voies + jalons SemVer + prompts Delta préservent l’existant.',
          artefacts: <String>[
            'Audit Reverse Spec sourcé fichier + symbole + ligne',
            'Merge 3-voies (+ / ~ / -) & Prompts Build Delta',
          ],
          icon: Icons.merge_type_rounded,
          action: SolutionQuickAction(
            label: 'Ouvrir Reverse Spec',
            destination: SpecForgeSolutionDestination.specReverseSpec,
            icon: Icons.manage_search_rounded,
            primary: true,
          ),
        ),
      ];

  /// Étapes de la boucle de compilation unifiée DDD × BDD dans SpecForge.
  static const List<CompilationLoopStep> compilationLoop =
      <CompilationLoopStep>[
        CompilationLoopStep(
          stepNumber: '01',
          title: 'Aligner les mots & les flux',
          dddContribution:
              'Glossaire d’entreprise, Lexique projet et Bounded Contexts cibles.',
          bddContribution:
              'Ateliers Three Amigos, Event Storming & découverte des comportements attendus.',
          outputForAi:
              'Un vocabulaire canonique unique et une chronologie Commande → Événement sans ambiguïté.',
        ),
        CompilationLoopStep(
          stepNumber: '02',
          title: 'Structurer le modèle & les exemples',
          dddContribution:
              'Objets métiers JSON Schema, Value Objects et invariants de la Couche Domain.',
          bddContribution:
              'Example Mapping 4 couleurs, règles RG-xxx et maquettes fidèles au modèle.',
          outputForAi:
              'Des contrats de données stricts enrichis par des cas nominaux, limites et d’erreur.',
        ),
        CompilationLoopStep(
          stepNumber: '03',
          title: 'Verrouiller contrats & preuves',
          dddContribution:
              'Context Map, ADR Acceptés, Sagas compensables, OpenAPI/AsyncAPI & ACL.',
          bddContribution:
              'Fixtures aux bornes, `.feature` Gherkin FR/EN, suites TDD & User Stories INVEST.',
          outputForAi:
              'Un dossier OpenSpec (`specs/`) figé par jalon et audité à 100 % avant le Build.',
        ),
        CompilationLoopStep(
          stepNumber: '04',
          title: 'Compiler vers le code hexagonal',
          dddContribution:
              'Prompts d’implémentation par couche (9 couches Hexagonales & Patterns GoF).',
          bddContribution:
              'Prompts de tests TDD Red → Green → Refactor et critères d’acceptation Gherkin.',
          outputForAi:
              'Un code découplé, testable dès le 1er jet et maintenable sur le Day 2.',
        ),
      ];

  @override
  State<SpecForgeDomainBehaviorView> createState() =>
      _SpecForgeDomainBehaviorViewState();
}

class _SpecForgeDomainBehaviorViewState
    extends State<SpecForgeDomainBehaviorView> {
  ParadigmPillarCategory? _selectedCategory;

  Color _categoryColor(
    ParadigmPillarCategory category,
    ColorScheme colors,
    bool isDark,
  ) => switch (category) {
    ParadigmPillarCategory.domainDriven => colors.primary,
    ParadigmPillarCategory.behaviorDriven =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    ParadigmPillarCategory.convergence =>
      isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706),
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final filteredPillars = _selectedCategory == null
        ? SpecForgeDomainBehaviorView.pillars
        : SpecForgeDomainBehaviorView.pillars
              .where((p) => p.category == _selectedCategory)
              .toList(growable: false);

    return SingleChildScrollView(
      key: const ValueKey('domain-behavior-scroll-view'),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeroBanner(theme, colors, isDark),
              const SizedBox(height: 28),
              _buildDualComparisonSection(theme, colors, isDark),
              const SizedBox(height: 28),
              _buildGofPatternsSection(theme, colors, isDark),
              const SizedBox(height: 28),
              _buildCompilationLoopSection(theme, colors, isDark),
              const SizedBox(height: 32),
              _buildPillarsHeader(theme, colors, isDark, filteredPillars.length),
              const SizedBox(height: 16),
              _buildPillarsGrid(
                pillars: filteredPillars,
                theme: theme,
                colors: colors,
                isDark: isDark,
              ),
              const SizedBox(height: 24),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroBanner(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Container(
      key: const ValueKey('domain-behavior-hero-banner'),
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
              'MÉTHODOLOGIE · DOMAIN-DRIVEN (DDD) × BEHAVIOR-DRIVEN (BDD)',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Le Domain-Driven structure votre métier et votre SI. Le Behavior-Driven prouve chaque comportement par des exemples.',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Pris séparément, le DDD sans tests comportementaux reste parfois théorique, et le BDD sans modélisation DDD finit en scénarios fragiles sur un code couplé. SpecForge réunit les deux approches dans un même référentiel Git : vos frontières de domaines, modèles et règles RG-xxx alimentent directement l’Example Mapping, les fichiers Gherkin et vos agents de Build.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLowest.withValues(alpha: 0.8),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.26),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(Icons.auto_awesome_rounded, size: 18, color: colors.primary),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'Équation SpecForge : Langage omniprésent & Bounded Contexts (DDD) + Exemples concrets, Gherkin & TDD (BDD) = Harnais déterministe anti-hallucination pour vos agents IA.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDualComparisonSection(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    final dddAccent = _categoryColor(
      ParadigmPillarCategory.domainDriven,
      colors,
      isDark,
    );
    final bddAccent = _categoryColor(
      ParadigmPillarCategory.behaviorDriven,
      colors,
      isDark,
    );

    return LayoutBuilder(
      key: const ValueKey('domain-behavior-comparison-section'),
      builder: (context, constraints) {
        final twoCols = constraints.maxWidth >= 860;
        final cardWidth = twoCols
            ? (constraints.maxWidth - 16) / 2
            : constraints.maxWidth;

        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            SizedBox(
              width: cardWidth,
              child: _ApproachOverviewCard(
                cardKey: const ValueKey('domain-behavior-ddd-overview'),
                badge: 'DOMAIN-DRIVEN DESIGN (DDD)',
                title: 'Concevoir autour du cœur métier et isoler le SI',
                question: 'Répond à : « Quels concepts, quelles frontières et quels invariants ? »',
                accentColor: dddAccent,
                icon: Icons.hub_outlined,
                bullets: const <({String title, String detail})>[
                  (
                    title: 'Langage omniprésent verrouillé',
                    detail:
                        'Glossaire d’entreprise, Lexique projet et Gouvernance anti-synonymes toxiques.',
                  ),
                  (
                    title: 'Strategic Design (SI)',
                    detail:
                        'Capability Map L1/L2, Bounded Contexts, Context Map (OHS/PL, ACL, SK) & C4.',
                  ),
                  (
                    title: 'Tactical Design & Couche Domain pure',
                    detail:
                        'Agrégats JSON Schema, Value Objects immuables, 8 volets Domain + sandbox QuickJS.',
                  ),
                  (
                    title: 'Architecture Hexagonale & Évolution',
                    detail:
                        'Use Cases, Sagas compensables, 22 Patterns GoF, OpenAPI/AsyncAPI, ACL & Merge 3-voies.',
                  ),
                ],
              ),
            ),
            SizedBox(
              width: cardWidth,
              child: _ApproachOverviewCard(
                cardKey: const ValueKey('domain-behavior-bdd-overview'),
                badge: 'BEHAVIOR-DRIVEN DEVELOPMENT (BDD)',
                title: 'Spécifier par l’exemple et prouver avant de coder',
                question: 'Répond à : « Quel comportement observable dans chaque cas réel ? »',
                accentColor: bddAccent,
                icon: Icons.fact_check_outlined,
                bullets: const <({String title, String detail})>[
                  (
                    title: 'Découverte collaborative (Discovery)',
                    detail:
                        'Event Storming, Example Mapping 4 couleurs et atelier multi-agents Three Amigos.',
                  ),
                  (
                    title: 'Formulation exécutable (Formulation)',
                    detail:
                        'Règles RG-xxx reliées aux scénarios Gherkin `.feature` (FR/EN) et Tables d’Exemples.',
                  ),
                  (
                    title: 'User Stories verticales & INVEST',
                    detail:
                        'Slicing SPIDR traçable jusqu’aux critères Gherkin avec couverture 100 % sans orphelins.',
                  ),
                  (
                    title: 'Automatisation & Shift-Left (TDD)',
                    detail:
                        'Fixtures aux bornes, suites TDD Red → Green → Refactor et Audit 360° de couverture.',
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildGofPatternsSection(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    final accent = colors.primary;
    const families = <({String name, String count, String examples})>[
      (
        name: 'Créationnels',
        count: '5',
        examples: 'Factory Method, Abstract Factory, Builder, Prototype, Singleton',
      ),
      (
        name: 'Structurels',
        count: '7',
        examples: 'Adapter, Bridge, Composite, Decorator, Facade, Flyweight, Proxy',
      ),
      (
        name: 'Comportementaux',
        count: '10',
        examples:
            'Chain of Responsibility, Command, Mediator, Memento, Observer, State, Strategy, Template Method, Iterator, Visitor',
      ),
    ];

    const risksWithoutGof = <({String title, String detail})>[
      (
        title: '« God Services » & cascades de if/else',
        detail:
            'Sans Strategy, State ou Chain of Responsibility, chaque nouvelle règle métier s’empile dans des fonctions géantes fragiles et impossibles à isoler.',
      ),
      (
        title: 'Dérive stylistique entre générations IA',
        detail:
            'Promptée sans patron explicite, l’IA réinvente une structure différente à chaque ticket : un module utilise des callbacks ad hoc, le voisin duplique des switch rigides.',
      ),
      (
        title: 'Over-engineering ou couplage dur à l’infra',
        detail:
            'Soit l’agent sur-abstraie inutilement, soit il couple directement le Domain aux SDK externes faute d’Adapter / Facade / Proxy clairement imposé.',
      ),
      (
        title: 'Tests coûteux & « Mur du Day 2 »',
        detail:
            'Un code sans séparation de responsabilités exige de mocker la moitié du système pour tester une simple règle, freinant toute évolution en production.',
      ),
    ];

    const factoryAndSpecForgeImpacts = <({String title, String detail})>[
      (
        title: 'Compression sémantique maximale en IA Factory',
        detail:
            'Nommer un pattern GoF (Strategy, Adapter, Decorator, Command, Memento…) transmet à l’agent IA en un mot un modèle d’architecture éprouvé, universellement maîtrisé par les LLM.',
      ),
      (
        title: 'Standardisation multi-squads à l’échelle',
        detail:
            'Dans une IA Factory, tous les microservices et fronts partagent les mêmes structures prévisibles : revue de code plus rapide, onboarding immédiat et zéro surprise pour les équipes SRE.',
      ),
      (
        title: 'Sélection & justification dans SpecForge',
        detail:
            'Dans Cas d’usage & orchestration (Use Cases CQRS et Sagas), l’architecte choisit parmi les 22 Design Patterns GoF (catalogue Refactoring Guru) et consigne le pourquoi (rationale).',
      ),
      (
        title: 'Injection automatique dans les prompts Build',
        detail:
            'Le générateur Hexagonal (9 couches) injecte chaque pattern GoF retenu et son rôle exact dans les prompts Copilot / Claude Code / Cursor, garantissant un code Senior dès le 1er jet.',
      ),
    ];

    return Container(
      key: const ValueKey('domain-behavior-gof-section'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.38 : 0.28),
          width: 1.2,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 10,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.extension_outlined,
                      size: 14,
                      color: colors.onPrimaryContainer,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'DESIGN PATTERNS GoF · 22 PATTERNS CANONIQUES',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        letterSpacing: 0.7,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              if (widget.onOpenDestination != null)
                FilledButton.tonalIcon(
                  key: const ValueKey('domain-behavior-gof-action'),
                  onPressed: () => widget.onOpenDestination!(
                    SpecForgeSolutionDestination.designUsecaseOrchestration,
                  ),
                  icon: const Icon(Icons.alt_route_rounded, size: 15),
                  label: const Text('Voir Use Cases & 22 Patterns GoF'),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            'Pourquoi les Design Patterns « GoF » (Gang of Four) sont indispensables dans une IA Factory et dans SpecForge',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'Les Design Patterns GoF (22 solutions architecturales éprouvées, structurées en 3 familles) apportent un vocabulaire précis pour instancier, assembler et orchestrer les objets sans couplage rigide. Sans eux, une IA produit vite… du code jetable.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.48,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          LayoutBuilder(
            builder: (context, constraints) {
              final cols = constraints.maxWidth >= 880 ? 3 : 1;
              final w = (constraints.maxWidth - (cols - 1) * 10) / cols;
              return Wrap(
                spacing: 10,
                runSpacing: 10,
                children: [
                  for (final fam in families)
                    SizedBox(
                      width: w,
                      child: Container(
                        padding: const EdgeInsets.all(12),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(12),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(
                                      alpha: isDark ? 0.22 : 0.14,
                                    ),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    '${fam.count} patterns',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: isDark ? accent : colors.onSurface,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    fam.name,
                                    style: theme.textTheme.titleSmall?.copyWith(
                                      fontWeight: FontWeight.w700,
                                      color: colors.onSurface,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              fam.examples,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.8,
                                height: 1.38,
                                color: colors.onSurfaceVariant,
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
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final twoCols = constraints.maxWidth >= 860;
              final colWidth = twoCols
                  ? (constraints.maxWidth - 14) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  SizedBox(
                    width: colWidth,
                    child: Container(
                      key: const ValueKey('domain-behavior-gof-risks'),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.errorContainer.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: colors.error.withValues(alpha: 0.28),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.warning_amber_rounded,
                                size: 18,
                                color: colors.error,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Risques sans Design Patterns GoF',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0; i < risksWithoutGof.length; i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Icon(
                                    Icons.close_rounded,
                                    size: 15,
                                    color: colors.error,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: RichText(
                                    text: TextSpan(
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 12.2,
                                            height: 1.4,
                                            color: colors.onSurfaceVariant,
                                          ),
                                      children: [
                                        TextSpan(
                                          text: '${risksWithoutGof[i].title} : ',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: colors.onSurface,
                                          ),
                                        ),
                                        TextSpan(
                                          text: risksWithoutGof[i].detail,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    ),
                  ),
                  SizedBox(
                    width: colWidth,
                    child: Container(
                      key: const ValueKey('domain-behavior-gof-impact'),
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: colors.primaryContainer.withValues(
                          alpha: isDark ? 0.20 : 0.28,
                        ),
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(
                          color: accent.withValues(alpha: 0.30),
                        ),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              Icon(
                                Icons.precision_manufacturing_outlined,
                                size: 18,
                                color: accent,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  'Impact dans une IA Factory & dans SpecForge',
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w800,
                                    color: colors.onSurface,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          for (var i = 0;
                              i < factoryAndSpecForgeImpacts.length;
                              i++) ...[
                            if (i > 0) const SizedBox(height: 8),
                            Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Padding(
                                  padding: const EdgeInsets.only(top: 3),
                                  child: Icon(
                                    Icons.check_circle_outline_rounded,
                                    size: 15,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: RichText(
                                    text: TextSpan(
                                      style: theme.textTheme.bodySmall
                                          ?.copyWith(
                                            fontSize: 12.2,
                                            height: 1.4,
                                            color: colors.onSurfaceVariant,
                                          ),
                                      children: [
                                        TextSpan(
                                          text:
                                              '${factoryAndSpecForgeImpacts[i].title} : ',
                                          style: TextStyle(
                                            fontWeight: FontWeight.w700,
                                            color: colors.onSurface,
                                          ),
                                        ),
                                        TextSpan(
                                          text:
                                              factoryAndSpecForgeImpacts[i]
                                                  .detail,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ],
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

  Widget _buildCompilationLoopSection(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    final dddAccent = _categoryColor(
      ParadigmPillarCategory.domainDriven,
      colors,
      isDark,
    );
    final bddAccent = _categoryColor(
      ParadigmPillarCategory.behaviorDriven,
      colors,
      isDark,
    );

    return Container(
      key: const ValueKey('domain-behavior-loop-section'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            'CONVERGENCE OPÉRATIONNELLE DANS SPECFORGE',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Comment DDD et BDD s’enchaînent en 4 temps jusqu’au prompt Build',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 16),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 960
                  ? 4
                  : (constraints.maxWidth >= 600 ? 2 : 1);
              final tileWidth =
                  (constraints.maxWidth - (columns - 1) * 12) / columns;

              return Wrap(
                spacing: 12,
                runSpacing: 12,
                children: [
                  for (final step in SpecForgeDomainBehaviorView.compilationLoop)
                    SizedBox(
                      width: tileWidth,
                      child: Container(
                        key: ValueKey('domain-behavior-loop-${step.stepNumber}'),
                        padding: const EdgeInsets.all(14),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.75),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colors.primaryContainer,
                                borderRadius: BorderRadius.circular(8),
                              ),
                              child: Text(
                                'Étape ${step.stepNumber}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: colors.onPrimaryContainer,
                                ),
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              step.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 10),
                            _MiniTagLine(
                              tag: 'DDD',
                              color: dddAccent,
                              text: step.dddContribution,
                            ),
                            const SizedBox(height: 6),
                            _MiniTagLine(
                              tag: 'BDD',
                              color: bddAccent,
                              text: step.bddContribution,
                            ),
                            const SizedBox(height: 8),
                            Divider(
                              height: 1,
                              color: colors.outlineVariant.withValues(
                                alpha: 0.65,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              step.outputForAi,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                height: 1.38,
                                color: colors.onSurface,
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

  Widget _buildPillarsHeader(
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
              'CARTOGRAPHIE DES PRATIQUES DDD & BDD DANS SPECFORGE',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              '$count pratique(s) détaillée(s) et directement actionnables',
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
            _CategoryFilterPill(
              pillKey: const ValueKey('domain-behavior-filter-all'),
              label: 'Toutes les approches',
              selected: _selectedCategory == null,
              accent: colors.primary,
              onTap: () => setState(() => _selectedCategory = null),
            ),
            for (final category in ParadigmPillarCategory.values)
              _CategoryFilterPill(
                pillKey: ValueKey('domain-behavior-filter-${category.id}'),
                label: category.label,
                icon: category.icon,
                selected: _selectedCategory == category,
                accent: _categoryColor(category, colors, isDark),
                onTap: () => setState(() {
                  _selectedCategory =
                      _selectedCategory == category ? null : category;
                }),
              ),
          ],
        ),
      ],
    );
  }

  Widget _buildPillarsGrid({
    required List<DomainBehaviorPillarSpec> pillars,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    return Column(
      key: const ValueKey('domain-behavior-pillars-list'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var i = 0; i < pillars.length; i++) ...[
          if (i > 0) const SizedBox(height: 14),
          _buildPillarCard(
            pillar: pillars[i],
            theme: theme,
            colors: colors,
            isDark: isDark,
          ),
        ],
      ],
    );
  }

  Widget _buildPillarCard({
    required DomainBehaviorPillarSpec pillar,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final accent = _categoryColor(pillar.category, colors, isDark);

    return Container(
      key: ValueKey('domain-behavior-pillar-${pillar.id}'),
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
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.24 : 0.14),
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: accent.withValues(alpha: 0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(pillar.category.icon, size: 13.5, color: accent),
                    const SizedBox(width: 5),
                    Text(
                      '${pillar.code} · ${pillar.category.label}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: isDark ? accent : colors.onSurface,
                      ),
                    ),
                  ],
                ),
              ),
              Text(
                pillar.conceptQuestion,
                style: theme.textTheme.bodySmall?.copyWith(
                  fontStyle: FontStyle.italic,
                  color: colors.onSurfaceVariant,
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
                  color: accent.withValues(alpha: 0.14),
                  borderRadius: BorderRadius.circular(11),
                ),
                child: Icon(pillar.icon, size: 20, color: accent),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  pillar.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: colors.onSurface,
                  ),
                ),
              ),
              if (pillar.action != null && widget.onOpenDestination != null) ...[
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  key: ValueKey('domain-behavior-action-${pillar.id}'),
                  onPressed: () =>
                      widget.onOpenDestination!(pillar.action!.destination),
                  icon: Icon(pillar.action!.icon, size: 15),
                  label: Text(pillar.action!.label),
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
              final twoCols = constraints.maxWidth >= 820;
              final colWidth = twoCols
                  ? (constraints.maxWidth - 12) / 2
                  : constraints.maxWidth;
              return Wrap(
                spacing: 12,
                runSpacing: 10,
                children: [
                  SizedBox(
                    width: colWidth,
                    child: _PillarInfoBlock(
                      icon: Icons.menu_book_outlined,
                      accentColor: accent,
                      title: 'Principe méthodologique',
                      body: pillar.theoryPrinciple,
                    ),
                  ),
                  SizedBox(
                    width: colWidth,
                    child: _PillarInfoBlock(
                      icon: Icons.handyman_outlined,
                      accentColor: colors.primary,
                      title: 'Application concrète dans SpecForge',
                      body: pillar.specForgeApplication,
                    ),
                  ),
                ],
              );
            },
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Artefacts Git :',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              for (final artefact in pillar.artefacts)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.check_rounded, size: 13, color: accent),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          artefact,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ApproachOverviewCard extends StatelessWidget {
  const _ApproachOverviewCard({
    required this.cardKey,
    required this.badge,
    required this.title,
    required this.question,
    required this.accentColor,
    required this.icon,
    required this.bullets,
  });

  final Key cardKey;
  final String badge;
  final String title;
  final String question;
  final Color accentColor;
  final IconData icon;
  final List<({String title, String detail})> bullets;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: accentColor.withValues(alpha: isDark ? 0.42 : 0.35),
          width: 1.3,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: accentColor.withValues(alpha: isDark ? 0.24 : 0.14),
              borderRadius: BorderRadius.circular(999),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 14, color: accentColor),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    badge,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w800,
                      letterSpacing: 0.5,
                      color: isDark ? accentColor : colors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            question,
            style: theme.textTheme.bodySmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: accentColor,
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < bullets.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(
                    Icons.check_circle_outline_rounded,
                    size: 16,
                    color: accentColor,
                  ),
                ),
                const SizedBox(width: 9),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.42,
                        color: colors.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: '${bullets[i].title} : ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        TextSpan(text: bullets[i].detail),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniTagLine extends StatelessWidget {
  const _MiniTagLine({
    required this.tag,
    required this.color,
    required this.text,
  });

  final String tag;
  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
          decoration: BoxDecoration(
            color: color.withValues(alpha: isDark ? 0.22 : 0.14),
            borderRadius: BorderRadius.circular(6),
          ),
          child: Text(
            tag,
            style: theme.textTheme.labelSmall?.copyWith(
              fontSize: 10,
              fontWeight: FontWeight.w800,
              color: isDark ? color : colors.onSurface,
            ),
          ),
        ),
        const SizedBox(width: 7),
        Expanded(
          child: Text(
            text,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 11.8,
              height: 1.38,
              color: colors.onSurfaceVariant,
            ),
          ),
        ),
      ],
    );
  }
}

class _CategoryFilterPill extends StatelessWidget {
  const _CategoryFilterPill({
    required this.pillKey,
    required this.label,
    required this.selected,
    required this.accent,
    required this.onTap,
    this.icon,
  });

  final Key pillKey;
  final String label;
  final bool selected;
  final Color accent;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Material(
      key: pillKey,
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
                  size: 14.5,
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
}

class _PillarInfoBlock extends StatelessWidget {
  const _PillarInfoBlock({
    required this.icon,
    required this.accentColor,
    required this.title,
    required this.body,
  });

  final IconData icon;
  final Color accentColor;
  final String title;
  final String body;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.65),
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
                  title,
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

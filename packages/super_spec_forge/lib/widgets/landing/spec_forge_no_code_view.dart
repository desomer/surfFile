/// Vue de l'onglet « No Code » de la page de présentation `SpecForge` expliquant
/// pourquoi le Code est précieux mais que le No-Code IA est parfois largement
/// suffisant, positionnant `SuperDesigner` face aux offres No-Code SaaS du
/// marché (APIs existantes, bases de données, auto-hébergement sans SaaS
/// propriétaire) et détaillant ses capacités complètes
/// ([NoCodeCapabilityCategory], [SuperDesignerCapabilityItem],
/// [SpecForgeNoCodeView]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Catégorie fonctionnelle d'une capacité de `SuperDesigner`.
enum NoCodeCapabilityCategory {
  /// Édition visuelle à chaud et co-conception assistée par Vibe IA.
  editingAi(
    id: 'editing_ai',
    label: 'Édition & Vibe IA',
    icon: Icons.auto_awesome_outlined,
  ),

  /// Composants métier, mise en page multi-pages et Design Systems.
  uiDesign(
    id: 'ui_design',
    label: 'UI & Design Systems',
    icon: Icons.palette_outlined,
  ),

  /// Repositories JSON réactifs, JSON Schema, connecteurs HTTP et CRUD.
  dataApi(
    id: 'data_api',
    label: 'Données & API',
    icon: Icons.storage_rounded,
  ),

  /// Comportements réactifs, scripts QuickJS, PDF et export de code réversible.
  logicExport(
    id: 'logic_export',
    label: 'Logique & Exports',
    icon: Icons.bolt_rounded,
  );

  const NoCodeCapabilityCategory({
    required this.id,
    required this.label,
    required this.icon,
  });

  /// Identifiant stable de la catégorie.
  final String id;

  /// Libellé affiché dans les filtres et badges.
  final String label;

  /// Icône représentative de la catégorie.
  final IconData icon;
}

/// Description immuable d'une capacité clé de `SuperDesigner`.
@immutable
class SuperDesignerCapabilityItem {
  /// Crée une fiche de capacité `SuperDesigner`.
  const SuperDesignerCapabilityItem({
    required this.id,
    required this.category,
    required this.title,
    required this.summary,
    required this.highlights,
    required this.icon,
  });

  /// Identifiant stable de la capacité.
  final String id;

  /// Catégorie fonctionnelle associée.
  final NoCodeCapabilityCategory category;

  /// Titre clair de la capacité.
  final String title;

  /// Explication synthétique de la valeur apportée.
  final String summary;

  /// Points techniques concrets et livrables couverts par `SuperDesigner`.
  final List<String> highlights;

  /// Icône illustrant la capacité.
  final IconData icon;
}

/// Vue Flutter de l'onglet « No Code » comparant Code sur-mesure et No-Code IA
/// et présentant l'ensemble des capacités de `SuperDesigner`.
class SpecForgeNoCodeView extends StatefulWidget {
  /// Crée la vue « No Code ».
  const SpecForgeNoCodeView({
    this.onOpenDestination,
    super.key,
  });

  /// Callback optionnel déclenché lorsqu'un raccourci d'action est cliqué.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  /// Catalogue structuré des 9 capacités majeures de `SuperDesigner`.
  static const List<SuperDesignerCapabilityItem> capabilities =
      <SuperDesignerCapabilityItem>[
        SuperDesignerCapabilityItem(
          id: 'vibe_ai_studio',
          category: NoCodeCapabilityCategory.editingAi,
          title: 'Assistant Vibe IA en temps réel (SSE) & Co-conception',
          summary:
              'Décrivez un écran, un parcours ou un ajustement en langage naturel : l’assistant Vibe IA génère et met à jour l’application en direct, pose des questions de clarification structurées si besoin et applique chaque patch de façon transactionnelle.',
          highlights: <String>[
            'Streaming incrémental SSE avec aperçu live et Undo / Redo complet',
            'Questionnaires de clarification interactifs (askUser) & pièces jointes',
            'Audit intégré (détection de composants fantômes et diagnostic de page)',
          ],
          icon: Icons.auto_awesome_rounded,
        ),
        SuperDesignerCapabilityItem(
          id: 'wysiwyg_editor',
          category: NoCodeCapabilityCategory.editingAi,
          title: 'Édition visuelle WYSIWYG à chaud (Zones & Grille)',
          summary:
              'Les mêmes composants s’exécutent sans surcoût en mode normal et basculent instantanément en édition directe : manipulez la mise en page, les styles et les dimensions au pixel près sans attendre une recompilation.',
          highlights: <String>[
            'Glisser-déposer en modes Zones et Grille avec poignées de redimensionnement',
            'Sélection progressive par double-clic dans les sous-arbres imbriqués',
            'Duplication profonde et suppression propre du graphe sans orphelins',
          ],
          icon: Icons.dashboard_customize_outlined,
        ),
        SuperDesignerCapabilityItem(
          id: 'multipage_shells',
          category: NoCodeCapabilityCategory.uiDesign,
          title: 'Architecture Multi-Pages, Shells partagés & Sandbox',
          summary:
              'Construisez de véritables applications complètes avec navigation structurée, coquilles applicatives partagées et isolation par application sur disque.',
          highlights: <String>[
            'Catalogue de pages routées (go_router) et Shells partagés réutilisables',
            'SuperScaffold avec en-tête, barres latérales adaptatives (Drawer) et outlet',
            'Gestion multi-applications sandboxées et persistance JSON lisible sous Git',
          ],
          icon: Icons.layers_outlined,
        ),
        SuperDesignerCapabilityItem(
          id: 'component_catalog',
          category: NoCodeCapabilityCategory.uiDesign,
          title: 'Catalogue de composants métier & Extensions modulaires',
          summary:
              'Assemblez des interfaces riches grâce à une bibliothèque complète de composants GenUI natifs et d’extensions spécialisées prêtes à brancher sur vos données.',
          highlights: <String>[
            'Formulaires & affichage : SuperValue (texte, checkbox, switch), SuperAction, SuperIndicator',
            'Collections & structure : SuperListView, SuperTable, SuperTreeView, SuperTab, SuperConditional',
            'Extensions dédiées : graphiques interactifs (SuperChart) et éditeur / viewer code, JSON & YAML (SuperCode)',
          ],
          icon: Icons.widgets_outlined,
        ),
        SuperDesignerCapabilityItem(
          id: 'design_systems_surfaces',
          category: NoCodeCapabilityCategory.uiDesign,
          title: '24 Design Systems DESIGN.md & Surfaces haute fidélité',
          summary:
              'Appliquez ou importez votre charte graphique en un clic tout en gardant un rendu Desktop moderne, cohérent en mode clair comme en mode sombre.',
          highlights: <String>[
            '24 Design Systems embarqués (DESIGN.md) + import / génération de chartes personnalisées',
            'Tokens dynamiques Material 3 (theme:*), polices Google Fonts téléchargées à la volée',
            'Surfaces Material, Neumorphism, Liquid Glass, effets Néon, flou et états automatiques (hover, selected, états métier)',
          ],
          icon: Icons.palette_outlined,
        ),
        SuperDesignerCapabilityItem(
          id: 'reactive_repositories',
          category: NoCodeCapabilityCategory.dataApi,
          title: 'Repositories JSON réactifs, JSON Schema & Maître / Détail',
          summary:
              'Branchez vos champs, listes, tableaux et graphiques directement sur des sources JSON typées et validées par JSON Schema, sans écrire une ligne de plomberie.',
          highlights: <String>[
            'Validation par JSON Schema et attributs calculés dynamiques (@calculs)',
            'Liaisons réactives [?] pour l’itération par ligne et le pattern Maître / Détail natif',
            'Mise à jour instantanée de toute l’interface dès qu’une donnée change',
          ],
          icon: Icons.data_object_rounded,
        ),
        SuperDesignerCapabilityItem(
          id: 'http_crud_datasources',
          category: NoCodeCapabilityCategory.dataApi,
          title: 'Connecteurs HTTP & Datasources Search / CRUD',
          summary:
              'Connectez votre application No-Code à vos APIs REST et microservices existants pour dépasser le simple prototype et livrer un véritable outil connecté.',
          highlights: <String>[
            'Providers HTTP (GET, POST, PUT, PATCH, DELETE) avec gabarits {{chemin}} et variables d’environnement',
            'Datasources unifiées Search / Create / Read / Update / Delete avec pagination et tri',
            'Gestion native des états chargement / erreur et synchronisation locale automatique',
          ],
          icon: Icons.cloud_sync_outlined,
        ),
        SuperDesignerCapabilityItem(
          id: 'behaviors_quickjs',
          category: NoCodeCapabilityCategory.logicExport,
          title: 'Comportements déclaratifs, Validateurs & Scripts QuickJS',
          summary:
              'Orchestrez des interactions métier fines via un moteur déclaratif complet, et complétez ponctuellement par des scripts QuickJS isolés lorsque la logique l’exige.',
          highlights: <String>[
            '16 événements (onTap, onChanged, onSubmitted, onSelected, onHover, onBinding…) avec debounce et elseAction',
            '20 types d’actions : navigation, mutations, tri / filtrage côté client, Datasources, tooltips et bus d’événements',
            'Moteur QuickJS embarqué pour les calculs et règles sur-mesure en toute maîtrise',
          ],
          icon: Icons.bolt_rounded,
        ),
        SuperDesignerCapabilityItem(
          id: 'exports_reversibility',
          category: NoCodeCapabilityCategory.logicExport,
          title: 'Export PDF A4 vectoriel & Code Flutter / Dart réversible',
          summary:
              'Aucun enfermement propriétaire : vos écrans restent versionnables en JSON plat sous Git, produisent des documents PDF A4 et peuvent s’exporter en code Dart propre.',
          highlights: <String>[
            'Modèle GenUI plat 100 % Local-First et diffable dans Git (components, styles, behaviors)',
            'Génération de documents PDF A4 vectoriels directement depuis vos mises en page',
            'Export en code Flutter / Dart structuré pour basculer vers du sur-mesure si le projet grandit',
          ],
          icon: Icons.code_rounded,
        ),
      ];

  @override
  State<SpecForgeNoCodeView> createState() => _SpecForgeNoCodeViewState();
}

class _SpecForgeNoCodeViewState extends State<SpecForgeNoCodeView> {
  NoCodeCapabilityCategory? _selectedCategory;

  static const List<String> _heroBadges = <String>[
    'Moteur GenUI plat 100 % JSON & Local-First',
    'Édition visuelle à chaud + Assistant Vibe IA (SSE)',
    'Connecteurs HTTP / CRUD, JSON Schema & QuickJS',
    'Export PDF A4 & Code Flutter / Dart réversible',
  ];

  static const List<({String title, String detail})> _noCodeSweetSpot =
      <({String title, String detail})>[
        (
          title: 'Back-offices, consoles d’administration & outils internes',
          detail:
              'Formulaires CRUD, écrans de suivi, recherche multi-critères et tables de pilotage livrés en quelques heures au lieu de plusieurs sprints.',
        ),
        (
          title: 'Tableaux de bord opérationnels & reporting métier',
          detail:
              'Indicateurs KPI, graphiques SuperChart, vues Maître / Détail et export PDF A4 branchés directement sur vos APIs REST.',
        ),
        (
          title: 'Maquettes vivantes & validation utilisateur sur vraies données',
          detail:
              'Confrontez très tôt les utilisateurs finaux à une application réellement cliquable et alimentée par vos JSON Schemas avant d’engager un budget de dev.',
        ),
        (
          title: 'Applications départementales à forte vitesse d’itération',
          detail:
              'Faites évoluer les écrans à chaud avec le métier — visuellement ou via Vibe IA — sans attendre un cycle complet de build et déploiement.',
        ),
      ];

  static const List<({String title, String detail})> _codeIndispensable =
      <({String title, String detail})>[
        (
          title: 'Cœur de métier critique & forte volumétrie',
          detail:
              'Moteurs transactionnels, algorithmes complexes, calculs intensifs et exigences strictes de latence P99 ou de résilience distribuée.',
        ),
        (
          title: 'Orchestration multi-microservices & Sagas',
          detail:
              'Transactions distribuées avec matrices de compensation, messaging asynchrone AsyncAPI et intégrations profondes dans le SI.',
        ),
        (
          title: 'Produits grand public & différenciation sur-mesure',
          detail:
              'Expériences client fortement personnalisées, animations spécifiques, sécurité avancée et gouvernance complète sur 9 couches Hexagonales.',
        ),
        (
          title: 'Et quand un besoin No-Code grandit…',
          detail:
              'Rien n’est perdu : les contrats métier restent dans SpecForge et SuperDesigner exporte un socle Flutter / Dart propre pour prendre le relais.',
        ),
      ];

  static const List<
    ({
      String id,
      String badge,
      String title,
      String summary,
      String marketLimit,
      String superDesignerEdge,
      IconData icon,
    })
  >
  _marketDifferentiators =
      <
        ({
          String id,
          String badge,
          String title,
          String summary,
          String marketLimit,
          String superDesignerEdge,
          IconData icon,
        })
      >[
        (
          id: 'existing_apis',
          badge: 'APIS EXISTANTES',
          title: 'Fonctionne directement sur vos APIs existantes',
          summary:
              'Inutile de réécrire votre backend ni de contourner votre SI : SuperDesigner consomme nativement vos APIs REST, BFF et microservices déjà en production.',
          marketLimit:
              'Les plateformes No-Code SaaS imposent souvent de recréer la logique dans leur moteur propriétaire ou d’empiler des connecteurs et passerelles payants.',
          superDesignerEdge:
              'Connecteurs HTTP natifs (GET, POST, PUT, PATCH, DELETE), Datasources Search / CRUD, variables d’environnement et contrats validés par vos JSON Schemas.',
          icon: Icons.api_rounded,
        ),
        (
          id: 'your_databases',
          badge: 'VOS BASES DE DONNÉES',
          title: 'S’appuie sur vos propres bases de données',
          summary:
              'Vos données métier restent dans vos bases d’entreprise (via vos APIs et backends internes) ou en stockage local maîtrisé, sans jamais partir chez un éditeur tiers.',
          marketLimit:
              'Les offres du marché répliquent ou hébergent vos tables dans une base SaaS propriétaire, créant du Shadow IT et des risques RGPD / souveraineté.',
          superDesignerEdge:
              'Zéro duplication de données dans un cloud externe : vous conservez vos bases, vos habilitations, vos politiques de rétention et votre conformité SI.',
          icon: Icons.storage_rounded,
        ),
        (
          id: 'self_hosted',
          badge: 'SANS SAAS PROPRIÉTAIRE',
          title: 'S’héberge librement sur votre infrastructure',
          summary:
              'Déployez vos applications No-Code en interne — sur vos serveurs On-Premise, votre cloud privé, votre intranet ou en poste Desktop — sans aucun SaaS propriétaire.',
          marketLimit:
              'Les studios No-Code SaaS verrouillent l’exécution sur leur plateforme avec une facturation au siège/utilisateur et un risque de vendor lock-in.',
          superDesignerEdge:
              'Artefacts 100 % JSON plats versionnables sous Git, exécution autonome sans runtime SaaS tiers et export réversible en code Flutter / Dart.',
          icon: Icons.dns_outlined,
        ),
      ];

  static const List<
    ({String step, String title, String detail, IconData icon})
  >
  _bridgeSteps = <({String step, String title, String detail, IconData icon})>[
    (
      step: '01',
      title: 'Spécifier & découper en User Stories',
      detail:
          'Définissez vos objets métiers (JSON Schema), règles RG-xxx, parcours UX et tokens Design System, puis découpez la Feature en User Stories verticales SPIDR / INVEST à 100 % de couverture.',
      icon: Icons.lightbulb_outline_rounded,
    ),
    (
      step: '02',
      title: 'Exporter le pont Front NoCode',
      detail:
          'Depuis Build › Front NoCode, générez en un clic le dossier SpecBridge (manifeste, repositories JSON, schémas et pages).',
      icon: Icons.sync_alt_rounded,
    ),
    (
      step: '03',
      title: 'Construire dans SuperDesigner',
      detail:
          'Assemblez vos écrans visuellement ou avec Vibe IA, connectez vos Datasources HTTP / CRUD et synchronisez les évolutions (diff).',
      icon: Icons.dashboard_customize_outlined,
    ),
    (
      step: '04',
      title: 'Livrer en No-Code ou basculer en Code',
      detail:
          'Pilotez chaque User Story du backlog indifféremment en No-Code IA si cela suffit, ou basculez sans friction vers l’export Dart et les prompts Hexagonaux avec les mêmes critères Gherkin.',
      icon: Icons.rocket_launch_outlined,
    ),
  ];

  Color _categoryColor(
    NoCodeCapabilityCategory category,
    ColorScheme colors,
    bool isDark,
  ) => switch (category) {
    NoCodeCapabilityCategory.editingAi => colors.primary,
    NoCodeCapabilityCategory.uiDesign =>
      isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706),
    NoCodeCapabilityCategory.dataApi =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    NoCodeCapabilityCategory.logicExport => colors.tertiary,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final filteredCapabilities = _selectedCategory == null
        ? SpecForgeNoCodeView.capabilities
        : SpecForgeNoCodeView.capabilities
              .where((item) => item.category == _selectedCategory)
              .toList(growable: false);

    return SingleChildScrollView(
      key: const ValueKey('nocode-scroll-view'),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeroBanner(theme, colors, isDark),
              const SizedBox(height: 32),
              _buildCodeVsNoCodeSection(theme, colors, isDark),
              const SizedBox(height: 32),
              _buildMarketComparisonSection(theme, colors, isDark),
              const SizedBox(height: 36),
              _buildCapabilitiesHeader(
                theme,
                colors,
                isDark,
                filteredCapabilities.length,
              ),
              const SizedBox(height: 16),
              _buildCapabilitiesGrid(
                filteredCapabilities,
                theme,
                colors,
                isDark,
              ),
              const SizedBox(height: 36),
              _buildBridgeSection(theme, colors, isDark),
              const SizedBox(height: 32),
              _buildSummaryCta(theme, colors, isDark),
              const SizedBox(height: 20),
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
      key: const ValueKey('nocode-hero-banner'),
      padding: const EdgeInsets.all(28),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(22),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              colors.surfaceContainerHigh,
              colors.primary,
              isDark ? 0.16 : 0.09,
            )!,
            colors.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: colors.primary.withValues(alpha: isDark ? 0.36 : 0.24),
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
              'NO-CODE IA · APPROCHE PRAGMATIQUE & STUDIO SUPERDESIGNER',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colors.onPrimaryContainer,
                fontWeight: FontWeight.w700,
                letterSpacing: 0.8,
              ),
            ),
          ),
          const SizedBox(height: 16),
          Text(
            'Le code, c’est bien — mais le No-Code IA est parfois largement suffisant.',
            style: theme.textTheme.headlineMedium?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.18,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 920),
            child: Text(
              'Écrire, tester, déployer et maintenir du code sur-mesure est indispensable pour le cœur critique de votre SI. Mais pour de nombreux back-offices, outils internes, tableaux de bord, consoles métier ou applications de validation, mobiliser toute une chaîne de développement est surdimensionné. Avec SuperDesigner, notre studio No-Code IA connecté à SpecForge, vous passez de vos contrats métier à une application réactive, stylée et branchée sur vos APIs en quelques minutes — sans enfermement propriétaire.',
              style: theme.textTheme.bodyLarge?.copyWith(
                height: 1.55,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 20),
          Wrap(
            spacing: 10,
            runSpacing: 8,
            children: [
              for (final badge in _heroBadges)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLowest.withValues(
                      alpha: isDark ? 0.5 : 0.85,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_circle_outline_rounded,
                        size: 15,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 6),
                      Text(
                        badge,
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colors.onSurface,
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

  Widget _buildCodeVsNoCodeSection(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Column(
      key: const ValueKey('nocode-comparison-section'),
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          'CHOISIR LE JUSTE NIVEAU D’INGÉNIERIE',
          style: theme.textTheme.labelMedium?.copyWith(
            color: colors.primary,
            fontWeight: FontWeight.w700,
            letterSpacing: 1.0,
          ),
        ),
        const SizedBox(height: 6),
        Text(
          'Ne sur-investissez plus en code là où le No-Code IA répond déjà à 100 % du besoin',
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const SizedBox(height: 16),
        LayoutBuilder(
          builder: (context, constraints) {
            final twoColumns = constraints.maxWidth >= 820;
            final cardWidth = twoColumns
                ? (constraints.maxWidth - 16) / 2
                : constraints.maxWidth;
            return Wrap(
              spacing: 16,
              runSpacing: 16,
              children: [
                SizedBox(
                  width: cardWidth,
                  child: _buildComparisonCard(
                    cardKey: const ValueKey('nocode-card-when-nocode'),
                    icon: Icons.auto_fix_high_rounded,
                    badge: 'SUPERDESIGNER · NO-CODE IA',
                    title: 'Quand le No-Code IA suffit (et démultiplie la vélocité)',
                    subtitle:
                        'Idéal pour livrer vite sans accumuler de plomberie technique ni de dette de maintenance :',
                    items: _noCodeSweetSpot,
                    accent: colors.primary,
                    highlighted: true,
                    theme: theme,
                    colors: colors,
                    isDark: isDark,
                  ),
                ),
                SizedBox(
                  width: cardWidth,
                  child: _buildComparisonCard(
                    cardKey: const ValueKey('nocode-card-when-code'),
                    icon: Icons.code_rounded,
                    badge: 'SPECFORGE · CODE SUR-MESURE',
                    title: 'Quand le Code gouverné reste indispensable',
                    subtitle:
                        'Indispensable dès que les enjeux métier, techniques ou réglementaires exigent un contrôle total :',
                    items: _codeIndispensable,
                    accent: isDark
                        ? const Color(0xFF4DD0E1)
                        : const Color(0xFF0E7490),
                    highlighted: false,
                    theme: theme,
                    colors: colors,
                    isDark: isDark,
                  ),
                ),
              ],
            );
          },
        ),
      ],
    );
  }

  Widget _buildComparisonCard({
    required Key cardKey,
    required IconData icon,
    required String badge,
    required String title,
    required String subtitle,
    required List<({String title, String detail})> items,
    required Color accent,
    required bool highlighted,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    return Container(
      key: cardKey,
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: highlighted
            ? Color.lerp(
                colors.surfaceContainerLow,
                accent,
                isDark ? 0.12 : 0.06,
              )
            : colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: highlighted
              ? accent.withValues(alpha: isDark ? 0.42 : 0.30)
              : colors.outlineVariant.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 20, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            title,
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            subtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 13,
              height: 1.45,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(height: 10),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.check_rounded,
                    size: 17,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 13,
                        height: 1.45,
                        color: colors.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: '${items[i].title} : ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        TextSpan(text: items[i].detail),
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

  Widget _buildMarketComparisonSection(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    final accent = isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490);
    return Container(
      key: const ValueKey('nocode-market-comparison-section'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              colors.surfaceContainerHigh,
              accent,
              isDark ? 0.14 : 0.08,
            )!,
            colors.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: accent.withValues(alpha: isDark ? 0.36 : 0.26),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(
                  Icons.shield_outlined,
                  size: 20,
                  color: accent,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'FACE AUX AUTRES OFFRES NO-CODE DU MARCHÉ',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: accent,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 1.0,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Text(
            'Vos APIs existantes, vos bases de données et votre hébergement — sans aucun SaaS propriétaire',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 960),
            child: Text(
              'Là où la plupart des plateformes No-Code du marché vous enferment dans un SaaS propriétaire avec leur propre base de données et une facturation au siège, SuperDesigner s’intègre directement dans votre architecture existante et s’héberge librement sur votre infrastructure.',
              style: theme.textTheme.bodyMedium?.copyWith(
                height: 1.5,
                color: colors.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 900 ? 3 : 1;
              final cardWidth =
                  (constraints.maxWidth - (columns - 1) * 14) / columns;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final pillar in _marketDifferentiators)
                    SizedBox(
                      width: cardWidth,
                      child: Container(
                        key: ValueKey('nocode-market-pillar-${pillar.id}'),
                        padding: const EdgeInsets.all(18),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest.withValues(
                            alpha: isDark ? 0.58 : 0.92,
                          ),
                          borderRadius: BorderRadius.circular(14),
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
                                  padding: const EdgeInsets.all(7),
                                  decoration: BoxDecoration(
                                    color: accent.withValues(
                                      alpha: isDark ? 0.22 : 0.12,
                                    ),
                                    borderRadius: BorderRadius.circular(9),
                                  ),
                                  child: Icon(
                                    pillar.icon,
                                    size: 18,
                                    color: accent,
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    pillar.badge,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: accent,
                                      fontWeight: FontWeight.w800,
                                      letterSpacing: 0.7,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              pillar.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: colors.onSurface,
                                height: 1.25,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              pillar.summary,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.6,
                                height: 1.45,
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 12),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: colors.errorContainer.withValues(
                                  alpha: isDark ? 0.18 : 0.28,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: colors.error.withValues(alpha: 0.22),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      Icons.close_rounded,
                                      size: 15,
                                      color: colors.error,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: RichText(
                                      text: TextSpan(
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              height: 1.4,
                                              color: colors.onSurfaceVariant,
                                            ),
                                        children: [
                                          TextSpan(
                                            text: 'Offres SaaS du marché : ',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: colors.onSurface,
                                            ),
                                          ),
                                          TextSpan(text: pillar.marketLimit),
                                        ],
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            const SizedBox(height: 8),
                            Container(
                              padding: const EdgeInsets.all(10),
                              decoration: BoxDecoration(
                                color: accent.withValues(
                                  alpha: isDark ? 0.14 : 0.08,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: accent.withValues(alpha: 0.28),
                                ),
                              ),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Padding(
                                    padding: const EdgeInsets.only(top: 1),
                                    child: Icon(
                                      Icons.check_circle_outline_rounded,
                                      size: 15,
                                      color: accent,
                                    ),
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: RichText(
                                      text: TextSpan(
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontSize: 12,
                                              height: 1.4,
                                              color: colors.onSurfaceVariant,
                                            ),
                                        children: [
                                          TextSpan(
                                            text: 'SuperDesigner : ',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              color: colors.onSurface,
                                            ),
                                          ),
                                          TextSpan(
                                            text: pillar.superDesignerEdge,
                                          ),
                                        ],
                                      ),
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

  Widget _buildCapabilitiesHeader(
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
              'CAPACITÉS DE SUPERDESIGNER',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colors.primary,
                fontWeight: FontWeight.w700,
                letterSpacing: 1.0,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Un studio No-Code IA complet ($count capacité(s) affichée(s))',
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
              chipKey: const ValueKey('nocode-filter-all'),
              label: 'Toutes les capacités',
              selected: _selectedCategory == null,
              accent: colors.primary,
              onTap: () => setState(() => _selectedCategory = null),
              theme: theme,
              colors: colors,
            ),
            for (final category in NoCodeCapabilityCategory.values)
              _buildFilterPill(
                chipKey: ValueKey('nocode-filter-${category.id}'),
                label: category.label,
                icon: category.icon,
                selected: _selectedCategory == category,
                accent: _categoryColor(category, colors, isDark),
                onTap: () => setState(() {
                  _selectedCategory =
                      _selectedCategory == category ? null : category;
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

  Widget _buildCapabilitiesGrid(
    List<SuperDesignerCapabilityItem> items,
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return LayoutBuilder(
      key: const ValueKey('nocode-capabilities-grid'),
      builder: (context, constraints) {
        final columns = constraints.maxWidth >= 960
            ? 3
            : (constraints.maxWidth >= 640 ? 2 : 1);
        final cardWidth = (constraints.maxWidth - (columns - 1) * 16) / columns;
        return Wrap(
          spacing: 16,
          runSpacing: 16,
          children: [
            for (final item in items)
              SizedBox(
                width: cardWidth,
                child: _buildCapabilityCard(
                  item: item,
                  theme: theme,
                  colors: colors,
                  isDark: isDark,
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildCapabilityCard({
    required SuperDesignerCapabilityItem item,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final accent = _categoryColor(item.category, colors, isDark);
    return Container(
      key: ValueKey('nocode-capability-${item.id}'),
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
          Row(
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: isDark ? 0.22 : 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(item.icon, size: 19, color: accent),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: isDark ? 0.16 : 0.10),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    item.category.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: isDark ? accent : colors.onSurface,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Text(
            item.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
              height: 1.25,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            item.summary,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12.8,
              height: 1.48,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          for (var i = 0; i < item.highlights.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 3),
                  child: Icon(
                    Icons.circle,
                    size: 6,
                    color: accent,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    item.highlights[i],
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontSize: 12.2,
                      height: 1.4,
                      color: colors.onSurface,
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

  Widget _buildBridgeSection(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Container(
      key: const ValueKey('nocode-bridge-section'),
      padding: const EdgeInsets.all(24),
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
            'SYNERGIE SPECFORGE ↔ SUPERDESIGNER',
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.primary,
              fontWeight: FontWeight.w700,
              letterSpacing: 1.0,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Des spécifications gouvernées jusqu’à l’application No-Code IA, sans ressaisie',
            style: theme.textTheme.titleMedium?.copyWith(
              fontWeight: FontWeight.w800,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            'Contrairement aux outils No-Code isolés qui recréent du Shadow IT, SuperDesigner s’alimente directement depuis vos contrats métier SpecForge via le pont SpecBridge.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.45,
              color: colors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 18),
          LayoutBuilder(
            builder: (context, constraints) {
              final columns = constraints.maxWidth >= 960
                  ? 4
                  : (constraints.maxWidth >= 600 ? 2 : 1);
              final cardWidth =
                  (constraints.maxWidth - (columns - 1) * 14) / columns;
              return Wrap(
                spacing: 14,
                runSpacing: 14,
                children: [
                  for (final step in _bridgeSteps)
                    SizedBox(
                      width: cardWidth,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerLowest.withValues(
                            alpha: isDark ? 0.55 : 0.9,
                          ),
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(
                            color: colors.outlineVariant.withValues(alpha: 0.7),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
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
                                    step.step,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colors.onPrimaryContainer,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                const Spacer(),
                                Icon(
                                  step.icon,
                                  size: 18,
                                  color: colors.primary,
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Text(
                              step.title,
                              style: theme.textTheme.titleSmall?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.onSurface,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              step.detail,
                              style: theme.textTheme.bodySmall?.copyWith(
                                fontSize: 12.5,
                                height: 1.42,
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
        ],
      ),
    );
  }

  Widget _buildSummaryCta(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Container(
      key: const ValueKey('nocode-summary-cta'),
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(18),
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
          color: colors.primary.withValues(alpha: isDark ? 0.36 : 0.24),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Icon(
                Icons.tips_and_updates_outlined,
                size: 22,
                color: colors.primary,
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Text(
                  'En résumé : le bon outil au bon niveau de complexité',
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
            'Démarrez en No-Code IA avec SuperDesigner dès qu’une application métier, un back-office ou un prototype interactif suffit — et réservez l’investissement du code sur-mesure aux composants vraiment critiques, tout en pilotant les mêmes User Stories SPIDR / INVEST et critères Gherkin dans SpecForge.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
          if (widget.onOpenDestination != null) ...[
            const SizedBox(height: 16),
            Wrap(
              spacing: 12,
              runSpacing: 10,
              children: [
                FilledButton.icon(
                  key: const ValueKey('nocode-action-front-nocode'),
                  onPressed: () => widget.onOpenDestination!(
                    SpecForgeSolutionDestination.buildFrontNoCode,
                  ),
                  icon: const Icon(Icons.dashboard_customize_outlined, size: 18),
                  label: const Text('Ouvrir Build › Front NoCode'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('nocode-action-ux-wizard'),
                  onPressed: () => widget.onOpenDestination!(
                    SpecForgeSolutionDestination.specUxWizard,
                  ),
                  icon: const Icon(Icons.design_services_outlined, size: 18),
                  label: const Text('Ouvrir le Wizard UX & Parcours'),
                ),
                OutlinedButton.icon(
                  key: const ValueKey('nocode-action-user-story-wizard'),
                  onPressed: () => widget.onOpenDestination!(
                    SpecForgeSolutionDestination.specUserStoryWizard,
                  ),
                  icon: const Icon(Icons.playlist_add_check_rounded, size: 18),
                  label: const Text('Ouvrir le Wizard User Stories'),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }
}

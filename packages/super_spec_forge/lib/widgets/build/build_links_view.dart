/// Page de liens de l'onglet Build du `NavigationRail` ([BuildLinksView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_prism.dart';
import '../design_links_view.dart';
import '../quote_illustrations.dart';

/// Vue principale de l'onglet Build présentant des cartes-liens vers
/// le backlog de build, la gestion des stacks techniques et la génération des
/// prompts agentiques.
class BuildLinksView extends StatelessWidget {
  /// Crée la page d'actions Build.
  const BuildLinksView({
    this.techStacksCount = 0,
    this.domainsCount = 0,
    this.requestsCount = 0,
    this.openRequestsCount = 0,
    this.backlogsCount = 1,
    this.onLinkTap,
    this.onOpenLandingPage,
    super.key,
  });

  /// Titre de l'en-tête de la section Backlog de build.
  static const buildBacklogSectionTitle = 'Backlog & Priorisation Build';

  /// Libellés partagés par les cartes et la barre d'application.
  static const buildBacklogLabel = 'Backlog de build';
  static const techStacksLabel = 'Stacks techniques';
  static const agenticPromptsLabel = 'Prompts agentiques';
  static const frontNoCodeLabel = 'Front NoCode';
  static const backNoCodeLabel = 'Back NoCode';

  /// Citation affichée en tête de la page Build.
  static const quoteText =
      '« Rendez d’abord les changements faciles, puis faites les changements faciles. »';

  /// Auteur de la citation affichée en tête de la page Build.
  static const quoteAuthor = 'Kent Beck';

  /// Illustration SVG monochrome affichée à côté de la citation Build.
  static const quoteIllustrationSvg = QuoteIllustrations.build;

  /// Nombre de profils de stacks techniques configurés dans le catalogue.
  final int techStacksCount;

  /// Nombre de domaines fonctionnels définis dans le catalogue.
  final int domainsCount;

  /// Nombre total de demandes enregistrées dans le backlog.
  final int requestsCount;

  /// Nombre de demandes ouvertes (hors résolues/rejetées) dans le backlog.
  final int openRequestsCount;

  /// Nombre de backlogs Build actifs.
  final int backlogsCount;

  /// Callback déclenchée lors du clic sur une carte.
  final ValueChanged<DesignLinkItem>? onLinkTap;

  /// Callback optionnelle déclenchée pour ouvrir la page de présentation produit.
  final VoidCallback? onOpenLandingPage;

  /// Construit les sections de cartes à jour, partagées par les deux menus.
  List<DesignLinkSection> buildSections() {
    return <DesignLinkSection>[
      DesignLinkSection(
        id: 'build_backlog_management',
        title: buildBacklogSectionTitle,
        roles: const <SpecForgeRole>{
          SpecForgeRole.product,
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'build_backlog',
            label: buildBacklogLabel,
            icon: Icons.inbox_rounded,
            subtitle: requestsCount > 0
                ? '$openRequestsCount ouverte(s) / $requestsCount'
                    '${backlogsCount > 1 ? ' · $backlogsCount backlogs' : ' · Impact, complexité & risque'}'
                : (backlogsCount > 1
                      ? '$backlogsCount backlogs · Impact, complexité & risque'
                      : 'Incident, Defect, Product/Tech Enhancement, Debt, Archi & AI'),
            tooltip:
                'Qualifier et prioriser le backlog de build (7 types, impact business/technique, complexité, risque, Kanban, matrice et passerelles Spec/ADR)',
          ),
        ],
      ),
      DesignLinkSection(
        id: 'build_workspace',
        title: 'Atelier Build',
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'tech_stacks',
            label: techStacksLabel,
            icon: Icons.layers_rounded,
            subtitle: techStacksCount > 0
                ? '$techStacksCount profil(s) · Arborescences & règles'
                : 'Stacks, dossiers & règles Markdown',
            tooltip: 'Configurer les profils de stacks techniques, les arborescences cibles, les règles Markdown et la Documentation IA',
          ),
          DesignLinkItem(
            id: 'agentic_prompts',
            label: agenticPromptsLabel,
            icon: Icons.terminal_rounded,
            subtitle: domainsCount > 0
                ? '$domainsCount domaine(s) applicatif(s) · Architecture Hexagonale'
                : 'Suivi & prompts hexagonaux',
            tooltip: 'Suivre l’avancement des items de design et générer les prompts IA en Architecture Hexagonale',
          ),
        ],
      ),
      const DesignLinkSection(
        id: 'no_code',
        title: 'No Code',
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'front_nocode',
            label: frontNoCodeLabel,
            icon: Icons.dashboard_customize_outlined,
            subtitle: 'Liens specs & objets métier → dossier SuperDesigner',
            tooltip:
                'Relier les écrans Frontend et objets métier (repos & JSON Schemas) et initialiser un dossier de specs par page pour SuperDesigner',
          ),
          DesignLinkItem(
            id: 'back_nocode',
            label: backNoCodeLabel,
            icon: Icons.schema_outlined,
            subtitle: 'Workflows, APIs & logique métier',
            tooltip:
                'Construire visuellement les workflows, APIs et règles backend sans code',
            isComingSoon: true,
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return DesignLinksView(
      sections: buildSections(),
      keyPrefix: 'build',
      header: const DesignQuoteBanner(
        key: ValueKey('build-quote-banner'),
        quoteText: BuildLinksView.quoteText,
        quoteAuthor: BuildLinksView.quoteAuthor,
        illustrationSvg: BuildLinksView.quoteIllustrationSvg,
        illustrationKey: ValueKey('build-quote-illustration'),
        illustrationSemanticLabel: 'Illustration de l’étape Build',
      ),
      onLinkTap: onLinkTap,
      onOpenLandingPage: onOpenLandingPage,
    );
  }
}

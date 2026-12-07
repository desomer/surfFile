/// Page de liens de l'onglet Test du `NavigationRail` ([TestLinksView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_prism.dart';
import '../design_links_view.dart';
import '../quote_illustrations.dart';

/// Vue principale de l'onglet Test présentant des cartes-liens vers les
/// fonctionnalités de campagnes de test, validation et recette qualité.
class TestLinksView extends StatelessWidget {
  /// Crée la page d'actions Test.
  const TestLinksView({
    this.gherkinFeaturesCount = 0,
    this.tddCasesCount = 0,
    this.fixturesCount = 0,
    this.domainsCount = 0,
    this.environmentsCount = 0,
    this.onLinkTap,
    this.onOpenLandingPage,
    this.onOpenExecutiveOnePager,
    this.onOpenMarketingPlaybook,
    super.key,
  });

  /// Libellés partagés des cartes Test.
  static const campaignsLabel = 'Campagnes & Plans de test';
  static const integrationE2eLabel = 'Tests d’intégration & E2E';
  static const datasetsMocksLabel = 'Jeux de données & Mocks';
  static const performanceSecurityLabel = 'Charge, Sécurité & Recette';

  /// Citation affichée en tête de la page Test.
  static const quoteText =
      '« Les tests peuvent montrer la présence de bugs, mais jamais leur absence. »';

  /// Auteur de la citation affichée en tête de la page Test.
  static const quoteAuthor = 'Edsger W. Dijkstra';

  /// Illustration SVG monochrome affichée à côté de la citation Test.
  static const quoteIllustrationSvg = QuoteIllustrations.test;

  /// Nombre de features Gherkin définies dans le projet actif.
  final int gherkinFeaturesCount;

  /// Nombre de cas TDD définis dans le projet actif.
  final int tddCasesCount;

  /// Nombre de fixtures définies dans le projet actif.
  final int fixturesCount;

  /// Nombre de domaines fonctionnels définis dans le catalogue.
  final int domainsCount;

  /// Nombre d'environnements configurés dans le catalogue.
  final int environmentsCount;

  /// Callback déclenchée lors du clic sur une carte.
  final ValueChanged<DesignLinkItem>? onLinkTap;

  /// Callback optionnelle déclenchée pour ouvrir la page de présentation produit.
  final VoidCallback? onOpenLandingPage;

  /// Callback optionnelle déclenchée pour ouvrir la plaquette exécutive.
  final VoidCallback? onOpenExecutiveOnePager;

  /// Callback optionnelle déclenchée pour ouvrir le dossier marketing.
  final VoidCallback? onOpenMarketingPlaybook;

  @override
  Widget build(BuildContext context) {
    final sections = <DesignLinkSection>[
      DesignLinkSection(
        id: 'test_functional',
        title: 'Tests fonctionnels & Validation',
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'test_campaigns',
            label: campaignsLabel,
            icon: Icons.fact_check_outlined,
            subtitle: (gherkinFeaturesCount > 0 || tddCasesCount > 0)
                ? '$gherkinFeaturesCount feature(s) · $tddCasesCount cas TDD'
                : 'Scénarios Gherkin, suites & couverture',
            tooltip:
                'Piloter les campagnes de test fonctionnel, scénarios BDD/Gherkin et suites automatisées',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'test_e2e_integration',
            label: integrationE2eLabel,
            icon: Icons.hub_outlined,
            subtitle: domainsCount > 0
                ? '$domainsCount domaine(s) applicatif(s) · Contrats, API & parcours'
                : 'Contrats API, parcours UI & smoke tests',
            tooltip:
                'Exécuter et suivre les tests de contrat, d’intégration inter-services et bout-en-bout',
            isComingSoon: true,
          ),
        ],
      ),
      DesignLinkSection(
        id: 'test_quality_security',
        title: 'Qualité, Performance & Sécurité',
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'test_datasets',
            label: datasetsMocksLabel,
            icon: Icons.dataset_outlined,
            subtitle: fixturesCount > 0
                ? '$fixturesCount fixture(s) · Cas nominaux & limites'
                : 'Fixtures, cas limites & serveurs de mock',
            tooltip:
                'Gérer les jeux de données de test, fixtures déterministes et bouchons d’environnement',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'test_performance_security',
            label: performanceSecurityLabel,
            icon: Icons.shield_outlined,
            subtitle: environmentsCount > 0
                ? '$environmentsCount environnement(s) · Stress, OWASP & PV'
                : 'Tests de charge, audit sécurité & PV de recette',
            tooltip:
                'Évaluer la tenue en charge, la sécurité applicative et valider la mise en production',
            isComingSoon: true,
          ),
        ],
      ),
    ];

    return DesignLinksView(
      sections: sections,
      keyPrefix: 'test',
      header: const DesignQuoteBanner(
        key: ValueKey('test-quote-banner'),
        quoteText: TestLinksView.quoteText,
        quoteAuthor: TestLinksView.quoteAuthor,
        illustrationSvg: TestLinksView.quoteIllustrationSvg,
        illustrationKey: ValueKey('test-quote-illustration'),
        illustrationSemanticLabel: 'Illustration de l’étape Test',
      ),
      onLinkTap: onLinkTap,
      onOpenLandingPage: onOpenLandingPage,
      onOpenExecutiveOnePager: onOpenExecutiveOnePager,
      onOpenMarketingPlaybook: onOpenMarketingPlaybook,
    );
  }
}

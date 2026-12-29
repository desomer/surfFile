/// Page de liens de l'onglet Run du `NavigationRail` ([RunLinksView]).
library;

import 'package:material_ui/material_ui.dart';

import '../../models/spec_forge_prism.dart';
import '../design_links_view.dart';
import '../quote_illustrations.dart';

/// Vue principale de l'onglet Run présentant des cartes-liens vers les
/// fonctionnalités d'exécution, de déploiement et d'observabilité.
class RunLinksView extends StatelessWidget {
  /// Crée la page d'actions Run.
  const RunLinksView({
    this.environmentsCount = 0,
    this.servicesCount = 0,
    this.recurringTasksCount = 0,
    this.requestsCount = 0,
    this.openRequestsCount = 0,
    this.backlogsCount = 1,
    this.onLinkTap,
    this.onOpenLandingPage,
    super.key,
  });

  /// Libellés partagés des cartes Run.
  static const requestsLabel = 'Demandes & Triage Run';
  static const recurringTasksLabel = 'Tâches récurrentes & Ishikawa IT';
  static const environmentsDeployLabel = 'Environnements & Déploiements';
  static const localSandboxLabel = 'Bac à sable & Exécution locale';
  static const observabilityLabel = 'Observabilité, Logs & SLO';
  static const finopsRunLabel = 'Coûts Run & FinOps';

  /// Citation affichée en tête de la page Run.
  static const quoteText =
      '« Vous le construisez, vous l’exploitez. »';

  /// Auteur de la citation affichée en tête de la page Run.
  static const quoteAuthor = 'Werner Vogels';

  /// Illustration SVG monochrome affichée à côté de la citation Run.
  static const quoteIllustrationSvg = QuoteIllustrations.run;

  /// Nombre d'environnements configurés dans le catalogue des domaines.
  final int environmentsCount;

  /// Nombre d'applicatifs/services recensés dans le catalogue des domaines.
  final int servicesCount;

  /// Nombre de tâches récurrentes configurées dans le catalogue Run.
  final int recurringTasksCount;

  /// Nombre total de demandes Run enregistrées dans le catalogue.
  final int requestsCount;

  /// Nombre de demandes Run ouvertes (hors résolues/rejetées).
  final int openRequestsCount;

  /// Nombre de backlogs Run actifs.
  final int backlogsCount;

  /// Callback déclenchée lors du clic sur une carte.
  final ValueChanged<DesignLinkItem>? onLinkTap;

  /// Callback optionnelle déclenchée pour ouvrir la page de présentation produit.
  final VoidCallback? onOpenLandingPage;

  /// Construit les sections de cartes à jour, partagées par les deux menus.
  List<DesignLinkSection> buildSections() {
    return <DesignLinkSection>[
      DesignLinkSection(
        id: 'run_requests_management',
        title: 'Demandes, Triage & Priorisation Run',
        roles: const <SpecForgeRole>{
          SpecForgeRole.product,
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'run_requests',
            label: requestsLabel,
            icon: Icons.inbox_rounded,
            subtitle: requestsCount > 0
                ? '$openRequestsCount ouverte(s) / $requestsCount'
                    '${backlogsCount > 1 ? ' · $backlogsCount backlogs' : ' · Impact, complexité & risque'}'
                : (backlogsCount > 1
                      ? '$backlogsCount backlogs · Impact, complexité & risque'
                      : 'Incident, Defect, Product/Tech Enhancement, Debt, Archi & AI'),
            tooltip:
                'Qualifier et prioriser les demandes Run (7 types, impact business/technique, complexité, risque, Kanban, matrice et passerelles Spec/ADR)',
          ),
        ],
      ),
      DesignLinkSection(
        id: 'run_operations_tasks',
        title: 'Tâches récurrentes & Résolution IT',
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'run_recurring_tasks',
            label: recurringTasksLabel,
            icon: Icons.autorenew_rounded,
            subtitle: recurringTasksCount > 0
                ? '$recurringTasksCount tâche(s) · Usage, scope & Ishikawa IT'
                : 'Cadence, usage, scope & actions Ishikawa IT',
            tooltip:
                'Gérer les tâches récurrentes Run, leur usage, leur scope et leurs actions possibles en diagramme d’Ishikawa IT',
          ),
        ],
      ),
      DesignLinkSection(
        id: 'run_execution',
        title: 'Exécution & Déploiement',
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'run_environments',
            label: environmentsDeployLabel,
            icon: Icons.rocket_launch_outlined,
            subtitle: environmentsCount > 0
                ? '$environmentsCount environnement(s) · Pipelines & releases'
                : 'Cibles, pipelines CI/CD & releases',
            tooltip:
                'Piloter les déploiements par environnement, les releases et les rollbacks',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'run_sandbox',
            label: localSandboxLabel,
            icon: Icons.play_circle_outline_rounded,
            subtitle: servicesCount > 0
                ? '$servicesCount applicatif(s) · Lancement & mocks'
                : 'Lancement des apps, mocks & smoke tests',
            tooltip:
                'Démarrer les services et fronts en local ou sandbox avec jeux de test',
            isComingSoon: true,
          ),
        ],
      ),
      const DesignLinkSection(
        id: 'run_operations',
        title: 'Observabilité & Opérations',
        roles: <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'run_observability',
            label: observabilityLabel,
            icon: Icons.analytics_outlined,
            subtitle: 'Métriques, traces, alertes & incidents',
            tooltip:
                'Suivre les SLO/SLI, journaux structurés, traces distribuées et runbooks',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'run_finops',
            label: finopsRunLabel,
            icon: Icons.savings_outlined,
            subtitle: 'Suivi OPEX réel vs chiffrage FinOps',
            tooltip:
                'Comparer la consommation cloud et IA réelle aux prévisions Run & OPEX',
            isComingSoon: true,
            roles: <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
          ),
        ],
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    return DesignLinksView(
      sections: buildSections(),
      keyPrefix: 'run',
      header: const DesignQuoteBanner(
        key: ValueKey('run-quote-banner'),
        quoteText: RunLinksView.quoteText,
        quoteAuthor: RunLinksView.quoteAuthor,
        illustrationSvg: RunLinksView.quoteIllustrationSvg,
        illustrationKey: ValueKey('run-quote-illustration'),
        illustrationSemanticLabel: 'Illustration de l’étape Run',
      ),
      onLinkTap: onLinkTap,
      onOpenLandingPage: onOpenLandingPage,
    );
  }
}

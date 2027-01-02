/// Cartes Spec présentées dans les rubriques du menu ([SpecLinksView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/business_object_model_preferences.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/project_audit_spec.dart';
import '../models/spec_forge_prism.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../services/cost_calculator.dart';
import '../services/project_audit_analyzer.dart';
import '../services/project_documentation_builder.dart';
import '../services/project_si_impact_aggregator.dart';
import '../services/security_by_design_analyzer.dart';
import 'design_links_view.dart';
import 'feature_closure_view.dart';
import 'quote_illustrations.dart';

/// Cartes Spec à jour, avec compteurs et alertes : liens vers
/// l'écran Projets ([IdeaLauncherView]), les Wizards de spécification et
/// les référentiels d'entreprise.
@immutable
class SpecLinksView {
  /// Crée la page de liens Spec.
  const SpecLinksView({
    this.activeProject,
    this.companyGlossary,
    this.modelPreferences,
    this.domainCatalog,
    this.recentProjectsCount = 0,
    this.companyGlossaryTermsCount = 0,
    this.enterpriseRateCardProfilesCount = 0,
    this.webPreviewUri,
    this.isWebPreviewLoading = false,
    this.isWebPreviewLiveSyncEnabled = false,
    this.onToggleWebPreviewLiveSync,
    this.onFeatureSelected,
    this.onLinkTap,
  });

  /// Projet actuellement ouvert en mémoire, le cas échéant.
  final SpecForgeProject? activeProject;

  /// Glossaire d'entreprise optionnel utilisé pour le résumé de l'audit projet.
  final CompanyGlossary? companyGlossary;

  /// Préférences de modélisation optionnelles utilisées pour le résumé de l'audit projet.
  final BusinessObjectModelPreferences? modelPreferences;

  /// Catalogue de domaines Design optionnel utilisé pour le contrôle de dérive dans l'audit projet.
  final DomainCatalog? domainCatalog;

  /// URL locale active du mini-serveur Web WASM (`http://127.0.0.1:<port>/`), si démarré.
  final Uri? webPreviewUri;

  /// Vrai pendant la préparation du bundle ou le démarrage du serveur Web local.
  final bool isWebPreviewLoading;

  /// Vrai lorsque la synchronisation temps réel avec `SuperDesigner` est active.
  final bool isWebPreviewLiveSyncEnabled;

  /// Callback déclenché lors du clic sur le bouton « Synchro » de la carte navigateur.
  final VoidCallback? onToggleWebPreviewLiveSync;

  /// Libellés partagés par les cartes et le titre de la page ouverte.
  static const projectsLabel = 'Nouveau projet / évolution';
  static const projectSearchLabel = 'Recherche de projet / évolution';
  static const documentationLabel = 'Documentation du projet';
  static const featureClosureLabel = 'Clôturer la feature';
  static const initiativesLabel = 'Initiatives & Features';
  static const projectLexiconLabel = 'Lexique du projet / évolution';
  static const glossaryLabel = 'Glossaire d’entreprise';
  static const modelingDictionaryLabel = 'Dictionnaire technique & Modèle';
  static const enterpriseRatesLabel = 'Grille TJM & Abaques IT';
  static const uxWizardLabel = 'Wizard UX & Parcours';
  static const qaWizardLabel = 'Wizard BDD / Gherkin & TDD';
  static const projectAuditLabel = 'Revue & Audit projet / évolution';
  static const projectChangesLabel = 'Ce que ce projet change';
  static const siImpactLabel = 'Impact sur le SI';
  static const securityByDesignLabel = 'Sécurité by design';
  static const costWizardLabel = 'Estimation de coût IT';
  static const browserPreviewLabel = 'Voir l’application dans votre navigateur';
  static const userStoryWizardLabel = 'Wizard User Stories';
  static const promoteToDesignLabel = 'Promouvoir les objets métier';
  static const reverseSpecLabel = 'Reverse spec';

  /// Construit la portion mise en avant (nom du projet) du titre de la section
  /// « Spécifications ».
  static String? buildSpecificationSectionAccent(SpecForgeProject? project) {
    if (project == null) return null;
    final projectName = project.name.trim();
    return projectName.isEmpty ? null : projectName;
  }

  /// Construit le titre de la section « Spécifications » selon [project].
  static String buildSpecificationSectionTitle(SpecForgeProject? project) {
    final accent = buildSpecificationSectionAccent(project);
    if (accent == null) return 'Spécifications';
    return 'Spécifications — $accent';
  }

  /// Construit la portion mise en avant (nom du projet) du titre de la section
  /// « Estimation ».
  static String? buildEstimationSectionAccent(SpecForgeProject? project) {
    if (project == null) return null;
    final projectName = project.name.trim();
    return projectName.isEmpty ? null : projectName;
  }

  /// Construit le titre de la section « Estimation » selon [project].
  static String buildEstimationSectionTitle(SpecForgeProject? project) {
    final accent = buildEstimationSectionAccent(project);
    if (accent == null) return 'Estimation';
    return 'Estimation — $accent';
  }

  /// Construit la portion mise en avant (nom du projet) du titre de la section
  /// « Promouvoir vers Design ».
  static String? buildPromoteToDesignSectionAccent(SpecForgeProject? project) {
    if (project == null) return null;
    final projectName = project.name.trim();
    return projectName.isEmpty ? null : projectName;
  }

  /// Construit le titre de la section « Promouvoir vers Design » selon [project].
  static String buildPromoteToDesignSectionTitle(SpecForgeProject? project) {
    final accent = buildPromoteToDesignSectionAccent(project);
    if (accent == null) return 'Promouvoir vers Design';
    return 'Promouvoir vers Design — $accent';
  }

  /// Citation affichée en tête de la page Spec.
  static const quoteText =
      '« Ce n’est pas le code qui est compliqué. C’est ce qu’on croit savoir sur le métier qui l’est. »';

  /// Auteur de la citation affichée en tête de la page Spec.
  static const quoteAuthor = 'Alberto Brandolini';

  /// Illustration SVG monochrome affichée à côté de la citation Spec.
  static const quoteIllustrationSvg = QuoteIllustrations.spec;

  /// Nombre de projets récents enregistrés.
  final int recentProjectsCount;

  /// Nombre de termes présents dans le glossaire d'entreprise.
  final int companyGlossaryTermsCount;

  /// Nombre de profils présents dans la grille tarifaire TJM d'entreprise.
  final int enterpriseRateCardProfilesCount;

  /// Callback déclenché lors de la sélection d'une autre feature (`FEAT`) dans
  /// l'en-tête de la section « Spécifications ».
  final ValueChanged<SpecFeatureSpec>? onFeatureSelected;

  /// Callback déclenché lors du clic sur une carte.
  final ValueChanged<DesignLinkItem>? onLinkTap;


  static SpecForgeProject? _cachedAuditProject;
  static CompanyGlossary? _cachedAuditGlossary;
  static BusinessObjectModelPreferences? _cachedAuditPrefs;
  static DomainCatalog? _cachedAuditDomains;
  static ProjectAuditReport? _cachedAuditReport;

  static ProjectAuditReport _resolveAuditReport(
    SpecForgeProject project, {
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferences,
    DomainCatalog? domainCatalog,
  }) {
    if (identical(_cachedAuditProject, project) &&
        identical(_cachedAuditGlossary, companyGlossary) &&
        identical(_cachedAuditPrefs, modelPreferences) &&
        identical(_cachedAuditDomains, domainCatalog) &&
        _cachedAuditReport != null) {
      return _cachedAuditReport!;
    }
    _cachedAuditProject = project;
    _cachedAuditGlossary = companyGlossary;
    _cachedAuditPrefs = modelPreferences;
    _cachedAuditDomains = domainCatalog;
    final report = ProjectAuditAnalyzer.analyze(
      project,
      companyGlossary: companyGlossary,
      modelPreferences: modelPreferences,
      domainCatalog: domainCatalog,
    );
    _cachedAuditReport = report;
    return report;
  }

  static String _buildProjectAuditSubtitle(
    SpecForgeProject? project, {
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferences,
    DomainCatalog? domainCatalog,
  }) {
    if (project == null) {
      return 'Audit 360°, inter-features & Go / No-Go';
    }
    final report = _resolveAuditReport(
      project,
      companyGlossary: companyGlossary,
      modelPreferences: modelPreferences,
      domainCatalog: domainCatalog,
    );
    final decision = project.projectAudit.decision;
    final verdict = decision == ProjectAuditDecision.pending
        ? 'Score ${report.readinessScore}/100'
        : '${decision.shortLabel} · ${report.readinessScore}/100';
    if (report.errorsCount > 0 || report.warningsCount > 0) {
      return '$verdict · ${report.errorsCount} err. · ${report.warningsCount} att.';
    }
    return '$verdict · Prêt pour chiffrage';
  }

  static String _buildDocumentationSubtitle(
    SpecForgeProject? project, {
    DomainCatalog? domainCatalog,
  }) {
    if (project == null) {
      return 'Aucun projet / évolution actif';
    }
    final featCount = project.totalFeatureCount;
    final impactedCount = domainCatalog == null
        ? 0
        : ProjectDocumentationBuilder.countImpactedDomains(
            project: project,
            catalog: domainCatalog,
          );
    if (impactedCount > 0) {
      return '$featCount FEAT · $impactedCount domaine(s) impacté(s)';
    }
    return '$featCount FEAT · Spécifications & dossiers techniques';
  }

  static String _buildSiImpactSubtitle(SpecForgeProject? project) {
    if (project == null) {
      return 'Impacts SI consolidés sur les FEAT';
    }
    final report = ProjectSiImpactAggregator.build(project);
    if (report.totalFindingsCount == 0) {
      return 'Aucun impact identifié · ${project.totalFeatureCount} FEAT';
    }
    if (report.activeFindingsCount == 0) {
      return '${report.totalFindingsCount} impact(s) écarté(s) · '
          '${report.featuresWithFindingsCount}/${project.totalFeatureCount} FEAT';
    }
    final highSuffix = report.activeHighImpactCount > 0
        ? ' · ${report.activeHighImpactCount} fort(s)'
        : '';
    return '${report.activeFindingsCount} impact(s)$highSuffix · '
        '${report.featuresWithFindingsCount}/${project.totalFeatureCount} FEAT';
  }

  static String _buildSecuritySubtitle(SpecForgeProject? project) {
    if (project == null) return 'Contrôles, données sensibles & accès';
    final report = SecurityByDesignAnalyzer.build(project);
    final missing = report.countOf(SecurityControlStatus.missing);
    final waived = report.countOf(SecurityControlStatus.waived);
    return missing == 0
        ? '${report.countOf(SecurityControlStatus.mentioned)} contrôle(s) mentionné(s)'
              '${waived > 0 ? ' · $waived écarté(s)' : ''}'
        : '$missing/${report.applicableCount} contrôle(s) à préciser';
  }

  static String _buildCostSubtitle(SpecForgeProject? project) {
    if (project == null) {
      return 'PERT (j/h), Build/Run, TCO & gain IA';
    }
    final costSpec = project.costSpec;
    if (costSpec.wbsItems.isEmpty && costSpec.runItems.isEmpty) {
      return 'À chiffrer · ${costSpec.currency.code}';
    }
    final summary = CostCalculator.compute(costSpec);
    final buildDays = CostCalculator.formatDays(
      summary.fullLot.effectiveTotalDays,
    );
    final buildCost = CostCalculator.formatAmount(
      summary.fullLot.effectiveTotalCost,
      summary.currency,
      compact: true,
    );
    if (summary.monthlyRunYear1 > 0) {
      final runMonthly = CostCalculator.formatAmount(
        summary.monthlyRunYear1,
        summary.currency,
        compact: true,
      );
      return '$buildDays · Build $buildCost · Run $runMonthly/mois';
    }
    return '$buildDays · Build $buildCost';
  }

  static (DesignLinkMetric, DesignLinkStatus)? _auditSummary(
    SpecForgeProject? project, {
    CompanyGlossary? companyGlossary,
    BusinessObjectModelPreferences? modelPreferences,
    DomainCatalog? domainCatalog,
  }) {
    if (project == null) return null;
    final report = _resolveAuditReport(
      project,
      companyGlossary: companyGlossary,
      modelPreferences: modelPreferences,
      domainCatalog: domainCatalog,
    );
    final errors = report.errorsCount;
    final warnings = report.warningsCount;
    final decision = project.projectAudit.decision;
    return (
      DesignLinkMetric(
        '${report.readinessScore}',
        '/ 100',
        detail: errors + warnings == 0
            ? 'Aucune anomalie'
            : '$errors erreur${errors > 1 ? 's' : ''} · '
                  '$warnings avertissement${warnings > 1 ? 's' : ''}',
      ),
      switch (decision) {
        ProjectAuditDecision.go => DesignLinkStatus(
          decision.shortLabel,
          DesignLinkTone.success,
        ),
        ProjectAuditDecision.goWithReserves => DesignLinkStatus(
          decision.shortLabel,
          DesignLinkTone.warning,
        ),
        ProjectAuditDecision.noGo => DesignLinkStatus(
          decision.shortLabel,
          DesignLinkTone.danger,
        ),
        ProjectAuditDecision.pending =>
          errors > 0 || report.readinessScore < 50
              ? const DesignLinkStatus('À traiter', DesignLinkTone.danger)
              : warnings > 0
              ? const DesignLinkStatus('À examiner', DesignLinkTone.warning)
              : const DesignLinkStatus('Prêt', DesignLinkTone.success),
      },
    );
  }

  static DesignLinkStatus? _siImpactStatus(SpecForgeProject? project) {
    if (project == null) return null;
    final report = ProjectSiImpactAggregator.build(project);
    if (report.proposedFindingsCount > 0) {
      return const DesignLinkStatus('À examiner', DesignLinkTone.warning);
    }
    return report.totalFindingsCount > 0
        ? const DesignLinkStatus('Examiné', DesignLinkTone.success)
        : null;
  }

  static (DesignLinkMetric, DesignLinkStatus)? _securitySummary(
    SpecForgeProject? project,
  ) {
    if (project == null) return null;
    final report = SecurityByDesignAnalyzer.build(project);
    final missing = report.countOf(SecurityControlStatus.missing);
    if (missing == 0) return null;
    return (
      DesignLinkMetric(
        '$missing',
        '/ ${report.applicableCount}',
        detail: missing > 1
            ? 'Contrôles restant à préciser'
            : 'Contrôle restant à préciser',
      ),
      const DesignLinkStatus('À préciser', DesignLinkTone.warning),
    );
  }

  static (DesignLinkMetric?, DesignLinkStatus)? _costSummary(
    SpecForgeProject? project,
  ) {
    if (project == null) return null;
    final spec = project.costSpec;
    if (spec.wbsItems.isNotEmpty || spec.runItems.isNotEmpty) {
      return (null, const DesignLinkStatus('Chiffré', DesignLinkTone.success));
    }
    return (
      DesignLinkMetric(
        '—',
        spec.currency.code,
        detail: 'Aucune estimation pour le moment',
      ),
      const DesignLinkStatus('À chiffrer', DesignLinkTone.neutral),
    );
  }

  /// Construit les sections de cartes à jour.
  List<DesignLinkSection> buildSections() {
    final project = activeProject;
    final audit = _auditSummary(
      project,
      companyGlossary: companyGlossary,
      modelPreferences: modelPreferences,
      domainCatalog: domainCatalog,
    );
    final security = _securitySummary(project);
    final cost = _costSummary(project);
    return <DesignLinkSection>[
      DesignLinkSection(
        id: 'enterprise',
        title: 'Entreprise',
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'company_glossary',
            label: glossaryLabel,
            icon: Icons.language_rounded,
            subtitle: companyGlossaryTermsCount > 0
                ? '$companyGlossaryTermsCount terme(s)'
                : 'Référentiel partagé',
            tooltip: 'Gérer le glossaire terminologique d’entreprise partagé entre tous les projets / évolutions',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
          ),
          DesignLinkItem(
            id: 'enterprise_rates',
            label: enterpriseRatesLabel,
            icon: Icons.payments_outlined,
            subtitle: enterpriseRateCardProfilesCount > 0
                ? '$enterpriseRateCardProfilesCount profil(s) TJM'
                : 'Profils TJM & abaques PERT',
            tooltip: 'Configurer la grille TJM d’entreprise, les abaques T-shirt (j/h) et les ratios FinOps partagés',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
          ),
        ],
      ),
      DesignLinkSection(
        id: 'spec_workspace',
        title: 'Projets / Évolutions',
        showSeparatorAfter: true,
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'projects',
            label: projectsLabel,
            icon: Icons.create_new_folder_outlined,
            subtitle: recentProjectsCount > 0
                ? 'Créer ou reprendre ($recentProjectsCount récent(s))'
                : 'Démarrer depuis une idée',
            tooltip: 'Démarrer une nouvelle forge depuis une idée ou reprendre un projet / évolution récent',
          ),
          DesignLinkItem(
            id: 'project_search',
            label: projectSearchLabel,
            icon: Icons.search_rounded,
            subtitle: recentProjectsCount > 0
                ? '$recentProjectsCount projet(s) / évolution(s) · Filtres & domaines applicatifs'
                : 'Filtrer par date, domaine applicatif, étape',
            tooltip:
                'Rechercher un projet / évolution par date, domaine applicatif impacté, étape ou livrables',
          ),
          DesignLinkItem(
            id: 'project_documentation',
            label: documentationLabel,
            icon: Icons.library_books_outlined,
            isDisabled: project == null,
            subtitle: _buildDocumentationSubtitle(
              project,
              domainCatalog: domainCatalog,
            ),
            tooltip: project != null
                ? 'Consulter les documents de spécification des FEAT de « ${project.name} » et les dossiers techniques des domaines impactés (par jalon)'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          DesignLinkItem(
            id: 'project_lexicon',
            label: projectLexiconLabel,
            icon: Icons.menu_book_rounded,
            subtitle: project == null
                ? 'Référentiel partagé du projet / évolution'
                : '${project.lexicon.terms.length} terme(s) · Partagé inter-features',
            tooltip: project != null
                ? 'Gérer le lexique métier partagé du projet / évolution « ${project.name} » (référentiel transverse hors stepper)'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
        ],
      ),
      DesignLinkSection(
        id: 'spec_specification',
        title: buildSpecificationSectionTitle(project),
        titleAccent: buildSpecificationSectionAccent(project),
        showFrame: true,
        featureSelector: project == null
            ? null
            : DesignLinkSectionFeatureSelector(
                features: project.allFeatures,
                selectedFeature: project.activeFeature,
                onFeatureSelected: onFeatureSelected,
              ),
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'initiatives',
            label: initiativesLabel,
            icon: Icons.account_tree_rounded,
            subtitle: project != null
                ? '${project.initiatives.length} initiative(s) · ${project.totalFeatureCount} feature(s)'
                : 'Découpage produit par projet / évolution',
            tooltip: project != null
                ? 'Gérer les initiatives et features du projet / évolution « ${project.name} » et lancer ses Wizards'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
          ),
          DesignLinkItem(
            id: 'wizard',
            label: 'Wizard de spécification',
            icon: Icons.auto_awesome_rounded,
            subtitle: project == null
                ? 'Aucun projet / évolution actif'
                : (project.hasSingleDefaultFeature
                      ? project.name
                      : '${project.name} › ${project.activeFeature.displayLabel}'),
            highlightSubtitle: project != null,
            tooltip: project != null
                ? 'Ouvrir le wizard de la feature « ${project.activeFeature.name} » (${project.name})'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          DesignLinkItem(
            id: 'ux_wizard',
            label: uxWizardLabel,
            icon: Icons.design_services_rounded,
            subtitle: project == null
                ? 'Parcours, navigation & écrans'
                : '${project.uxSpec.journeys.length} parcours · ${project.uxSpec.screens.length} écran(s)',
            tooltip: project != null
                ? 'Concevoir les parcours, la navigation et les écrans UX du projet / évolution « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
          ),
          DesignLinkItem(
            id: 'qa_wizard',
            label: qaWizardLabel,
            icon: Icons.science_rounded,
            subtitle: project == null
                ? 'Jeux d’essais, .feature & TDD'
                : '${project.qaSpec.features.length} feature(s) · ${project.qaSpec.totalTddCaseCount} cas TDD',
            tooltip: project != null
                ? 'Forger les jeux d’essais, les scénarios Gherkin et les suites TDD du projet / évolution « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
        ],
      ),
      DesignLinkSection(
        id: 'spec_estimation',
        title: buildEstimationSectionTitle(project),
        titleAccent: buildEstimationSectionAccent(project),
        showSeparatorAfter: true,
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'project_audit',
            label: projectAuditLabel,
            icon: Icons.fact_check_rounded,
            metric: audit?.$1,
            status: audit?.$2,
            subtitle: _buildProjectAuditSubtitle(
              project,
              companyGlossary: companyGlossary,
              modelPreferences: modelPreferences,
              domainCatalog: domainCatalog,
            ),
            tooltip: project != null
                ? 'Auditer la cohérence 360° (Spec, UX, BDD/TDD, inter-features, dérive Design) et statuer Go/No-Go avant chiffrage sur « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          DesignLinkItem(
            id: 'project_changes',
            label: projectChangesLabel,
            icon: Icons.difference_outlined,
            subtitle: 'Ajouté, modifié, inchangé : avant et après',
            tooltip: project != null
                ? 'Comparer « ${project.name} » à l’existant : ajouts, modifications et éléments inchangés'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          DesignLinkItem(
            id: 'si_impact',
            label: siImpactLabel,
            icon: Icons.radar_rounded,
            status: _siImpactStatus(project),
            subtitle: _buildSiImpactSubtitle(project),
            tooltip: project != null
                ? 'Consulter et arbitrer la liste consolidée des impacts sur le SI identifiés dans les FEAT de « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          DesignLinkItem(
            id: 'security_by_design',
            label: securityByDesignLabel,
            icon: Icons.security_rounded,
            metric: security?.$1,
            status: security?.$2,
            subtitle: _buildSecuritySubtitle(project),
            tooltip: project != null
                ? 'Repérer les contrôles de sécurité absents des spécifications de « ${project.name} », les données sensibles et les points d’entrée à protéger'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          DesignLinkItem(
            id: 'cost_wizard',
            label: costWizardLabel,
            icon: Icons.calculate_rounded,
            metric: cost?.$1,
            status: cost?.$2,
            subtitle: _buildCostSubtitle(project),
            tooltip: project != null
                ? 'Chiffrer les charges PERT (j/h), les coûts Build/Run, l’impact IA et le TCO du projet / évolution « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
            minRoleLevelByRole: const <SpecForgeRole, SpecForgeRoleLevel>{
              SpecForgeRole.product: SpecForgeRoleLevel.expert,
            },
          ),
          DesignLinkItem(
            id: 'feature_closure',
            label: featureClosureLabel,
            icon: Icons.flag_outlined,
            isDisabled: project == null,
            subtitle: project == null
                ? 'Ouvrez d’abord un projet / évolution'
                : project.activeFeature.status.isClosed
                ? closedFeatureLabel(project.activeFeature)
                : 'Constater le livré et reporter le reste',
            tooltip: project != null
                ? 'Constater ce qui est livré, figer un jalon dans les domaines et clore la feature « ${project.activeFeature.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
        ],
      ),
      DesignLinkSection(
        id: 'spec_promote_to_design',
        title: buildPromoteToDesignSectionTitle(project),
        titleAccent: buildPromoteToDesignSectionAccent(project),
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'user_story_wizard',
            label: userStoryWizardLabel,
            icon: Icons.auto_stories_rounded,
            subtitle: project == null
                ? 'Ouvrez d’abord un projet / évolution'
                : '${project.allFeatures.where((f) => f.effectiveStatus.isSettled).length}/${project.totalFeatureCount} FEAT validée(s) · Spec · UX · BDD',
            tooltip: project != null
                ? 'Générer les User Stories du Backlog de build depuis une Feature validée (Spec, UX, Gherkin BDD) de « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'promote_to_design',
            label: promoteToDesignLabel,
            icon: Icons.rocket_launch_rounded,
            subtitle: project == null
                ? 'Ouvrez d’abord un projet / évolution'
                : (project.businessObjects.isEmpty
                      ? 'Aucun objet métier dans la FEAT active'
                      : '${project.businessObjects.length} objet(s) · ${project.businessRules.length} RG'),
            tooltip: project != null
                ? 'Ouvrir la page de promotion des objets métier vers Design pour « ${project.name} »'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
          ),
          const DesignLinkItem(
            id: 'reverse_spec',
            label: reverseSpecLabel,
            icon: Icons.hub_rounded,
            subtitle: 'Pilotage MCP · audit métier du dépôt & import',
            tooltip:
                'Piloter l’audit métier, la validation, l’import, le rejeu et la modération via MCP (ou en mode manuel JSON)',
          ),
          DesignLinkItem(
            id: 'browser_preview',
            label: browserPreviewLabel,
            icon: Icons.open_in_browser_rounded,
            isDisabled: project == null || isWebPreviewLoading,
            subtitle: project == null
                ? 'Ouvrez d’abord un projet / évolution'
                : isWebPreviewLoading
                ? 'Démarrage du serveur local…'
                : webPreviewUri != null
                ? (isWebPreviewLiveSyncEnabled
                      ? 'Synchro temps réel · ${webPreviewUri!.origin}'
                      : 'Serveur local · ${webPreviewUri!.origin}')
                : (isWebPreviewLiveSyncEnabled
                      ? 'Synchro temps réel activée'
                      : 'Aperçu Web WASM local (lecture seule)'),
            highlightSubtitle:
                (webPreviewUri != null || isWebPreviewLiveSyncEnabled) &&
                !isWebPreviewLoading,
            tooltip: project != null
                ? 'Servir et ouvrir l’application SuperDesigner de « ${project.name} » dans votre navigateur sur localhost (lecture seule, en mémoire)'
                : 'Ouvrez ou créez d’abord un projet / évolution dans Accueil › Mes projets',
            cornerAction: DesignLinkCornerAction(
              label: 'Synchro',
              icon: Icons.sync_rounded,
              isActive: isWebPreviewLiveSyncEnabled,
              isEnabled: project != null && !isWebPreviewLoading,
              buttonKey: const ValueKey('spec-link-browser_preview-sync-btn'),
              tooltip: isWebPreviewLiveSyncEnabled
                  ? 'Synchronisation temps réel active avec SuperDesigner (cliquer pour désactiver)'
                  : 'Activer la synchronisation temps réel des modifications faites dans SuperDesigner',
              onTap: onToggleWebPreviewLiveSync,
            ),
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
        ],
      ),
    ];
  }
}

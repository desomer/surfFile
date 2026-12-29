/// Page de liens de l'onglet Design du `NavigationRail` ([DesignLinksView]).
library;

import 'package:flutter_svg/flutter_svg.dart';
import 'package:material_ui/material_ui.dart';

import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/domain_catalog.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/feature_object_sync_baseline.dart';
import '../models/glossary_governance.dart';
import '../models/spec_forge_prism.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/ux/ux_forge_spec.dart';
import '../services/context_map_coherence_analyzer.dart';
import '../services/context_map_moderation_tracker.dart';
import '../services/glossary_governance_analyzer.dart';
import 'design/design_domain_breadcrumb.dart';
import 'quote_illustrations.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_forge_tooltip.dart';

/// Action secondaire compacte affichée dans le coin supérieur droit d'une carte
/// [DesignLinkItem] (par ex. le bouton de bascule « Synchro »).
@immutable
class DesignLinkCornerAction {
  /// Crée une action de coin pour une carte [DesignLinkItem].
  const DesignLinkCornerAction({
    required this.label,
    required this.icon,
    this.isActive = false,
    this.isEnabled = true,
    this.tooltip,
    this.buttonKey,
    this.onTap,
  });

  /// Libellé court affiché dans la pilule (ex. `Synchro`).
  final String label;

  /// Icône affichée à gauche de [label].
  final IconData icon;

  /// Indique si l'état basculé est actif (met en valeur la pilule).
  final bool isActive;

  /// Indique si le bouton est cliquable.
  final bool isEnabled;

  /// Info-bulle optionnelle propre à ce bouton.
  final String? tooltip;

  /// Clé de widget optionnelle pour les tests.
  final Key? buttonKey;

  /// Callback déclenché lors du clic sur ce bouton sans activer la carte parente.
  final VoidCallback? onTap;
}

/// Élément de lien affiché sous forme de carte arrondie dans [DesignLinksView].
@immutable
class DesignLinkItem {
  /// Crée un lien cliquable de la page Design ou Spec.
  const DesignLinkItem({
    required this.id,
    required this.label,
    required this.icon,
    this.subtitle,
    this.highlightSubtitle = false,
    this.tooltip,
    this.cornerAction,
    this.isComingSoon = false,
    this.isDisabled = false,
    this.roles = const <SpecForgeRole>{},
    this.minRoleLevel = SpecForgeRoleLevel.intermediate,
    this.minRoleLevelByRole = const <SpecForgeRole, SpecForgeRoleLevel>{},
    this.minLevel = SpecForgeInfoLevel.light,
  });

  /// Identifiant stable du lien (utilisé pour les clés de test et callbacks).
  final String id;

  /// Libellé affiché dans la carte.
  final String label;

  /// Icône affichée à gauche du libellé.
  final IconData icon;

  /// Sous-titre optionnel affiché sous [label].
  final String? subtitle;

  /// Met en valeur [subtitle] avec la couleur principale (`colorScheme.primary`,
  /// dérivée de la couleur seed active) lorsqu'il affiche le projet / la feature.
  final bool highlightSubtitle;

  /// Info-bulle optionnelle au survol.
  final String? tooltip;

  /// Action secondaire optionnelle affichée dans le coin supérieur droit de la carte.
  final DesignLinkCornerAction? cornerAction;

  /// Indique si la fonctionnalité est encore à venir (carte affichée grisée).
  final bool isComingSoon;

  /// Indique si la carte est temporairement indisponible / grisée (ex. aucun projet actif).
  final bool isDisabled;

  /// Rôles principalement concernés par cette carte (vide = hérite de la section / tous rôles).
  final Set<SpecForgeRole> roles;

  /// Niveau métier minimal requis pour l'affichage principal de la carte.
  final SpecForgeRoleLevel minRoleLevel;

  /// Niveau métier minimal spécifique par rôle (surcharge [minRoleLevel] si plus restrictif).
  final Map<SpecForgeRole, SpecForgeRoleLevel> minRoleLevelByRole;

  /// Niveau d'information minimal requis pour l'affichage principal de la carte.
  final SpecForgeInfoLevel minLevel;

  /// Retourne le niveau métier minimal effectif pour [role].
  SpecForgeRoleLevel minRoleLevelFor(SpecForgeRole role) {
    final override = minRoleLevelByRole[role];
    if (override != null && override.index > minRoleLevel.index) {
      return override;
    }
    return minRoleLevel;
  }
}

/// Configuration du sélecteur de domaine applicatif affiché dans l'en-tête
/// d'une [DesignLinkSection] (Backend, Frontend, BFF).
@immutable
class DesignLinkSectionDomainSelector {
  /// Crée un sélecteur de domaine applicatif pour un en-tête de section.
  const DesignLinkSectionDomainSelector({
    required this.domains,
    required this.selectedDomain,
    this.onDomainSelected,
  });

  /// Domaines applicatifs disponibles dans le catalogue.
  final List<FunctionalDomain> domains;

  /// Domaine applicatif actuellement actif.
  final FunctionalDomain selectedDomain;

  /// Callback invoqué lors du choix d'un autre domaine dans le menu.
  final ValueChanged<FunctionalDomain>? onDomainSelected;
}

/// Configuration du sélecteur de feature (`FEAT`) affiché dans l'en-tête
/// d'une [DesignLinkSection] (ex. « Spécifications » dans `SpecLinksView`).
@immutable
class DesignLinkSectionFeatureSelector {
  /// Crée un sélecteur de feature pour un en-tête de section.
  const DesignLinkSectionFeatureSelector({
    required this.features,
    required this.selectedFeature,
    this.onFeatureSelected,
  });

  /// Features disponibles dans le projet actif.
  final List<SpecFeatureSpec> features;

  /// Feature actuellement active.
  final SpecFeatureSpec selectedFeature;

  /// Callback invoqué lors du choix d'une autre feature dans le menu.
  final ValueChanged<SpecFeatureSpec>? onFeatureSelected;
}

/// Section repliable regroupant plusieurs [DesignLinkItem].
@immutable
class DesignLinkSection {
  /// Crée une section de liens pour la page Design.
  const DesignLinkSection({
    required this.id,
    required this.title,
    this.titleAccent,
    this.domainSelector,
    this.featureSelector,
    this.showFrame = false,
    required this.items,
    this.showSeparatorAfter = false,
    this.roles = const <SpecForgeRole>{},
    this.minRoleLevel = SpecForgeRoleLevel.intermediate,
    this.minRoleLevelByRole = const <SpecForgeRole, SpecForgeRoleLevel>{},
    this.minLevel = SpecForgeInfoLevel.light,
  });

  /// Identifiant stable de la section.
  final String id;

  /// Titre de la section affiché au-dessus de la grille de cartes.
  final String title;

  /// Portion optionnelle de [title] (ex. nom du projet / feature active)
  /// mise en valeur avec la couleur principale (`colorScheme.primary`, dérivée
  /// de la couleur seed active).
  final String? titleAccent;

  /// Sélecteur optionnel du domaine applicatif actif affiché à côté de [title].
  final DesignLinkSectionDomainSelector? domainSelector;

  /// Sélecteur optionnel de la feature (`FEAT`) active affiché à côté de [title].
  final DesignLinkSectionFeatureSelector? featureSelector;

  /// Entoure la section d'un léger cadre gris pour la distinguer visuellement.
  final bool showFrame;

  /// Cartes de liens appartenant à cette section.
  final List<DesignLinkItem> items;

  /// Indique s'il faut insérer un séparateur horizontal et un espacement accru
  /// après cette section (ex. entre une catégorie globale et les volets projet).
  final bool showSeparatorAfter;

  /// Rôles principalement concernés par cette section (vide = tous rôles).
  final Set<SpecForgeRole> roles;

  /// Niveau métier minimal requis pour l'affichage principal de la section.
  final SpecForgeRoleLevel minRoleLevel;

  /// Niveau métier minimal spécifique par rôle (surcharge [minRoleLevel] si plus restrictif).
  final Map<SpecForgeRole, SpecForgeRoleLevel> minRoleLevelByRole;

  /// Niveau d'information minimal requis pour l'affichage principal de la section.
  final SpecForgeInfoLevel minLevel;

  /// Retourne le niveau métier minimal effectif pour [role].
  SpecForgeRoleLevel minRoleLevelFor(SpecForgeRole role) {
    final override = minRoleLevelByRole[role];
    if (override != null && override.index > minRoleLevel.index) {
      return override;
    }
    return minRoleLevel;
  }
}

/// Vue principale de l'onglet Design présentant des sections repliables de cartes-liens.
class DesignLinksView extends StatefulWidget {
  /// Crée la page de liens Design (ou Spec via [keyPrefix]).
  const DesignLinksView({
    this.sections = defaultSections,
    this.onLinkTap,
    this.onOpenLandingPage,
    this.keyPrefix = 'design',
    this.header,
    this.showDefaultHeader = true,
    this.footer,
    super.key,
  });

  /// Contenu affiché sous les cartes, dans la même zone défilante.
  final Widget? footer;

  /// Citation affichée par défaut en tête de la page Design.
  static const quoteText =
      '« Tout système complexe qui fonctionne a invariablement évolué à partir d’un système simple qui fonctionnait. »';

  /// Auteur de la citation affichée par défaut en tête de la page Design.
  static const quoteAuthor = 'John Gall';

  /// Illustration SVG monochrome affichée à côté de la citation Design.
  static const quoteIllustrationSvg = QuoteIllustrations.design;

  /// Libellé de la carte « Dictionnaire technique & Modèle ».
  static const modelingDictionaryLabel = 'Dictionnaire technique & Modèle';

  /// Sections par défaut (urbaniste & architecte, conventions & gouvernance
  /// glossaire, concepteur backend, concepteur frontend, concepteur BFF, puis
  /// Reverse Design).
  static const List<DesignLinkSection> defaultSections = <DesignLinkSection>[
    DesignLinkSection(
      id: 'urban_planner_architect',
      title: 'Pour l’urbaniste & architecte',
      roles: <SpecForgeRole>{SpecForgeRole.architect},
      items: <DesignLinkItem>[
        DesignLinkItem(
          id: 'domain_management',
          label: 'Gestion des domaines applicatifs',
          icon: Icons.domain_rounded,
          subtitle: 'Domaines applicatifs, env., applicatifs & secrets',
          roles: <SpecForgeRole>{
            SpecForgeRole.product,
            SpecForgeRole.architect,
          },
        ),
        DesignLinkItem(
          id: 'context_map',
          label: 'Urbanisation & Context Map',
          icon: Icons.account_tree_rounded,
          subtitle: 'Capability Map, Bounded Contexts, Relations DDD & C4',
          tooltip:
              'Cartographier Capability Map → Bounded Contexts (Owner Team, Core/Supporting/Generic, APIs, Events) → Context Map (Relations DDD & Dépendances) → Modèle C4',
          roles: <SpecForgeRole>{
            SpecForgeRole.architect,
            SpecForgeRole.product,
            SpecForgeRole.dev,
          },
        ),
        DesignLinkItem(
          id: 'systems_services',
          label: 'Applicatifs',
          icon: Icons.apps_rounded,
          subtitle: 'Application Components & Fonctions applicatives',
          roles: <SpecForgeRole>{
            SpecForgeRole.product,
            SpecForgeRole.architect,
            SpecForgeRole.dev,
          },
        ),
        DesignLinkItem(
          id: 'architecture_plan',
          label: 'Plan interactif du SI',
          icon: Icons.layers_rounded,
          subtitle: 'Vue IcePanel en poupées russes · Domaines, BC, Apps & Modèles',
          tooltip:
              'Explorer visuellement l’architecture en poupées russes par zoom progressif (Domaines & Capabilities → Bounded Contexts → Applicatifs → Services/APIs → Agrégats & Composants)',
          roles: <SpecForgeRole>{
            SpecForgeRole.architect,
            SpecForgeRole.product,
            SpecForgeRole.dev,
          },
        ),
        DesignLinkItem(
          id: 'architecture_decisions',
          label: 'Décisions d’architecture (ADR)',
          icon: Icons.gavel_rounded,
          subtitle: 'Registre MADR · Transverse & domaines applicatifs',
          tooltip:
              'Tracer, arbitrer avec l’IA et exporter les ADR (transverses et par domaine applicatif)',
          roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
        ),
      ],
    ),
    DesignLinkSection(
      id: 'conventions_governance',
      title: 'Conventions & Gouvernance Glossaire',
      showSeparatorAfter: true,
      roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
      items: <DesignLinkItem>[
        DesignLinkItem(
          id: 'modeling_dictionary',
          label: modelingDictionaryLabel,
          icon: Icons.rule_folder_outlined,
          subtitle: 'Conventions techniques, casse & règles globales',
          tooltip:
              'Règles techniques (Id, Ref, Code, Number, dates, booléens) et préférences globales de modélisation',
          roles: <SpecForgeRole>{
            SpecForgeRole.architect,
            SpecForgeRole.dev,
          },
        ),
        DesignLinkItem(
          id: 'glossary_governance',
          label: 'Gouvernance Glossaire',
          icon: Icons.gpp_good_outlined,
          subtitle: 'Anti-synonymes toxiques · Contrats & objets',
          tooltip:
              'Empêcher les synonymes toxiques dans la modélisation des objets métiers, attributs, contrats DSL et Value Objects (préfixes, suffixes, pluriels, conjugaisons & exceptions Bounded Context)',
          roles: <SpecForgeRole>{
            SpecForgeRole.architect,
            SpecForgeRole.product,
            SpecForgeRole.dev,
          },
        ),
      ],
    ),
    DesignLinkSection(
      id: 'backend_designer',
      title: 'Pour le concepteur backend',
      roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
      items: <DesignLinkItem>[
        DesignLinkItem(
          id: 'models_contracts',
          label: 'Modèles & Contrats',
          icon: Icons.data_object_rounded,
          subtitle: 'Modèles métier, DTO, messages & DSL',
        ),
        DesignLinkItem(
          id: 'value_objects',
          label: 'Catalogue des Value Objects',
          icon: Icons.diamond_outlined,
          subtitle: 'Shared Kernel & Value Objects métier',
          tooltip:
              'Définir les Value Objects immuables (Shared Kernel & par domaine applicatif) de l’Architecture Hexagonale',
        ),
        DesignLinkItem(
          id: 'outbound_mapping',
          label: 'Mapping sortant',
          icon: Icons.map_outlined,
          subtitle: 'Traduction vers les ports sortants',
        ),
        DesignLinkItem(
          id: 'usecase_orchestration',
          label: 'Cas d’usage & orchestration',
          icon: Icons.check_circle_outline_rounded,
          subtitle: 'Use cases, commandes, queries & sagas',
        ),
        DesignLinkItem(
          id: 'inbound_entry_points',
          label: 'Points d’entrée entrants',
          icon: Icons.hub_outlined,
          subtitle: 'API REST, événements & contrôleurs',
        ),
        DesignLinkItem(
          id: 'infra_adapters',
          label: 'Adaptateurs d’infrastructure',
          icon: Icons.speaker_notes_outlined,
          subtitle: 'Persistance, messaging & connecteurs',
          isComingSoon: true,
        ),
        DesignLinkItem(
          id: 'openspec',
          label: 'Dossier technique & OpenSpec',
          icon: Icons.integration_instructions_outlined,
          subtitle: 'Dossier Design complet, specs/ & Codebase',
          tooltip:
              'Consulter et exporter le Dossier technique complet (toutes les étapes Design), l’arborescence OpenSpec specs/ et le prompt Codebase IA',
        ),
      ],
    ),
    DesignLinkSection(
      id: 'frontend_designer',
      title: 'Pour le concepteur frontend',
      roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
      items: <DesignLinkItem>[
        DesignLinkItem(
          id: 'front_presentation',
          label: 'Écrans, Vues & Formulaires',
          icon: Icons.dashboard_customize_outlined,
          subtitle: 'Pages, formulaires & 4 états visuels',
          tooltip:
              'Structurer les écrans, sous-widgets, validations de formulaires et états loading/empty/error/data',
          roles: <SpecForgeRole>{
            SpecForgeRole.product,
            SpecForgeRole.architect,
            SpecForgeRole.dev,
          },
        ),
        DesignLinkItem(
          id: 'front_navigation',
          label: 'Navigation, Shell & Guards',
          icon: Icons.alt_route_rounded,
          subtitle: 'Routes typées, guards & deep links',
          tooltip:
              'Concevoir l’arborescence de routes typées, le shell applicatif, les guards auth/RBAC et les deep links',
          roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
        ),
        DesignLinkItem(
          id: 'front_design_system',
          label: 'Design System & Composants UI',
          icon: Icons.palette_outlined,
          subtitle: 'DESIGN.md, TOKENS.json, Figma & composants UI',
          tooltip:
              'Gérer DESIGN.md (règles UX, accessibilité, responsive), TOKENS.json (couleurs, espacements, typographie), la source Figma officielle et les composants UI',
          roles: <SpecForgeRole>{
            SpecForgeRole.product,
            SpecForgeRole.architect,
            SpecForgeRole.dev,
          },
        ),
        DesignLinkItem(
          id: 'front_state',
          label: 'Gestion d’état & Flux UI',
          icon: Icons.bolt_rounded,
          subtitle: 'Providers/Store, états & invalidation',
          tooltip:
              'Modéliser les Providers/Notifiers ou Stores par feature, les états immuables et les stratégies d’invalidation',
          isComingSoon: true,
        ),
        DesignLinkItem(
          id: 'front_data',
          label: 'Contrats API, DTOs & Cache client',
          icon: Icons.cloud_sync_outlined,
          subtitle: 'DataSources, mappers DTO & cache TTL',
          tooltip:
              'Spécifier la consommation API/BFF, les DTOs JSON, les mappers vers le Domain client et le cache local',
          isComingSoon: true,
        ),
        DesignLinkItem(
          id: 'front_platform',
          label: 'Capacités natives, Sécurité & Offline',
          icon: Icons.phonelink_lock_rounded,
          subtitle: 'Coffre tokens, offline-first & OS',
          tooltip:
              'Encapsuler le stockage chiffré, la connectivité/reprise offline, les permissions OS, le push et le lifecycle',
          isComingSoon: true,
        ),
      ],
    ),
    DesignLinkSection(
      id: 'bff_designer',
      title: 'Pour le concepteur BFF',
      showSeparatorAfter: true,
      roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
      items: <DesignLinkItem>[
        DesignLinkItem(
          id: 'bff_contracts',
          label: 'Contrats d’écran & ViewModels',
          icon: Icons.api_rounded,
          subtitle: 'Endpoints UI, ViewModels & RFC 7807',
          tooltip:
              'Concevoir les endpoints BFF par écran, la validation d’entrée, les ViewModels façonnés et les erreurs RFC 7807',
          isComingSoon: true,
        ),
        DesignLinkItem(
          id: 'bff_orchestration',
          label: 'Agrégation & Orchestration BFF',
          icon: Icons.call_split_rounded,
          subtitle: 'Fan-out/fan-in, fallbacks & assemblage',
          tooltip:
              'Orchestrer les appels parallèles multi-services, les fallbacks partiels et l’assemblage des ViewModels',
          isComingSoon: true,
        ),
        DesignLinkItem(
          id: 'bff_downstream',
          label: 'Clients Downstream & ACL',
          icon: Icons.swap_horiz_rounded,
          subtitle: 'Ports downstream, ACL & résilience',
          tooltip:
              'Définir les ports et clients downstream, l’Anti-Corruption Layer et les politiques timeout/retry/circuit-breaker',
          isComingSoon: true,
        ),
        DesignLinkItem(
          id: 'bff_auth_session',
          label: 'Sécurité, Sessions & Cache BFF',
          icon: Icons.shield_outlined,
          subtitle: 'Sessions, CSRF, RBAC, Redis & quotas',
          tooltip:
              'Configurer les sessions/cookies sécurisés, le CSRF, les guards RBAC, le cache-aside Redis et le rate-limiting',
          isComingSoon: true,
        ),
      ],
    ),
    DesignLinkSection(
      id: 'reverse_design',
      title: 'Reverse Design',
      roles: <SpecForgeRole>{SpecForgeRole.architect, SpecForgeRole.dev},
      items: <DesignLinkItem>[
        DesignLinkItem(
          id: 'reverse_design_backend_api',
          label: 'Reverse API Backend',
          icon: Icons.hub_rounded,
          subtitle: 'Pilotage MCP · Modèles, VO, Outbound, Use Cases & API',
          tooltip:
              'Piloter via MCP l’audit d’un dépôt backend, la validation stricte et le pré-remplissage des 5 assistants backend (ou en mode manuel JSON)',
        ),
        DesignLinkItem(
          id: 'reverse_design_front',
          label: 'Reverse Front',
          icon: Icons.web_rounded,
          subtitle: 'Web & mobile · Écrans, appels API, routes & guards',
          tooltip:
              'Auditer un front existant et pré-remplir ses écrans, sa navigation et leurs liens vers les points d’entrée du BFF',
        ),
      ],
    ),
  ];

  /// Résout les identifiants de domaines du [catalog] impactés par [project]
  /// en croisant :
  /// 1. les promotions de contrats (`ContractDetails.specOrigin.projectId`),
  /// 2. les synchronisations Design (`FeatureObjectSyncBaseline` de source `designDomain`),
  /// 3. les documents Event Storming (`meta.domain` / `meta.boundedContext`),
  /// 4. les promotions UX Frontend (`sourceUxScreenId` / `sourceUxRouteId`).
  static Set<String> resolveProjectImpactedDomainIds(
    SpecForgeProject project,
    DomainCatalog catalog,
  ) {
    if (catalog.domains.isEmpty) return const <String>{};
    final validDomainIds = <String>{for (final d in catalog.domains) d.id};
    final impacted = <String>{};
    final projectId = project.id.trim();

    final projectUxScreenIds = <String>{};
    final projectUxRouteIds = <String>{};
    for (final feature in project.allFeatures) {
      for (final baseline in feature.objectSyncBaselines.values) {
        if (baseline.sourceKind == ObjectSyncSourceKind.designDomain &&
            baseline.sourceDomainId.trim().isNotEmpty) {
          final id = baseline.sourceDomainId.trim();
          if (validDomainIds.contains(id)) impacted.add(id);
        }
      }
      for (final doc in feature.eventStorming.documents) {
        final docDomain = doc.meta.domain.trim().toLowerCase();
        final docCtx = doc.meta.boundedContext.trim().toLowerCase();
        for (final domain in catalog.domains) {
          final nameNorm = domain.name.trim().toLowerCase();
          final codeNorm = domain.domainCode.trim().toLowerCase();
          if ((docDomain.isNotEmpty &&
                  (docDomain == nameNorm || docDomain == codeNorm)) ||
              (docCtx.isNotEmpty &&
                  (docCtx == nameNorm || docCtx == codeNorm))) {
            impacted.add(domain.id);
          }
        }
      }
      for (final screen in feature.uxSpec.screens) {
        final id = screen.id.trim();
        if (id.isNotEmpty) projectUxScreenIds.add(id);
      }
      for (final route in feature.uxSpec.navigation.routes) {
        final id = route.id.trim();
        if (id.isNotEmpty) projectUxRouteIds.add(id);
      }
    }

    for (final domain in catalog.domains) {
      final contracts = domain.contracts;
      if (contracts != null && projectId.isNotEmpty) {
        for (final detail in contracts.details.values) {
          if (detail.specOrigin?.projectId.trim() == projectId) {
            impacted.add(domain.id);
            break;
          }
        }
      }
      final frontend = domain.frontendDesign;
      if (frontend != null &&
          (projectUxScreenIds.isNotEmpty || projectUxRouteIds.isNotEmpty)) {
        final matchesScreen = frontend.screens.any(
          (s) =>
              s.sourceUxScreenId.trim().isNotEmpty &&
              projectUxScreenIds.contains(s.sourceUxScreenId.trim()),
        );
        final matchesRoute = frontend.navigation.routes.any(
          (r) =>
              r.sourceUxRouteId.trim().isNotEmpty &&
              projectUxRouteIds.contains(r.sourceUxRouteId.trim()),
        );
        if (matchesScreen || matchesRoute) {
          impacted.add(domain.id);
        }
      }
    }
    return impacted;
  }

  /// Résout le domaine applicatif actif dans [catalog] à partir de
  /// [activeDesignDomainId], avec repli sur le premier domaine du catalogue
  /// (même résolution que `DesignDomainBreadcrumbBar` et `SpecForgeController`).
  static FunctionalDomain? resolveActiveDesignDomain(
    DomainCatalog? catalog,
    String? activeDesignDomainId,
  ) {
    if (catalog == null || catalog.domains.isEmpty) return null;
    final normalizedId = activeDesignDomainId?.trim();
    if (normalizedId != null && normalizedId.isNotEmpty) {
      final match = catalog.domains
          .where((d) => d.id == normalizedId)
          .firstOrNull;
      if (match != null) return match;
    }
    return catalog.domains.first;
  }

  /// Construit les sections Design enrichies avec les compteurs courants du
  /// workspace ([domainCatalog], [adrCatalog]), du domaine applicatif actif
  /// ([activeDesignDomainId]), du projet actif ([activeProject]) et de la
  /// spécification UX ([uxSpec]).
  ///
  /// - Les sections globales « Pour l’urbaniste & architecte » et
  ///   « Conventions & Gouvernance Glossaire » reflètent toujours l'ensemble du
  ///   workspace.
  /// - Les 3 sections concepteurs (Backend, Frontend, BFF) filtrent leurs
  ///   métriques du [domainCatalog] sur le domaine applicatif actif, piloté
  ///   par un sélecteur déroulant unique dans l'en-tête « Pour le concepteur
  ///   backend » (lorsque le catalogue contient au moins un domaine).
  static List<DesignLinkSection> buildDefaultSections({
    DomainCatalog? domainCatalog,
    AdrCatalog? adrCatalog,
    GlossaryGovernanceCatalog? glossaryGovernance,
    BusinessObjectModelPreferences? modelPreferences,
    GlossaryGovernanceReport? glossaryGovernanceReport,
    bool isGlossaryGovernanceScanning = false,
    SpecForgeProject? activeProject,
    String? activeDesignDomainId,
    UxForgeSpec? uxSpec,
    String? activeProjectName,
    ValueChanged<FunctionalDomain>? onDomainSelected,
  }) {
    final catalog = domainCatalog;
    final activeDomain = resolveActiveDesignDomain(
      catalog,
      activeDesignDomainId,
    );
    final hasActiveScope = activeDomain != null || activeProject != null;
    final effectiveUxSpec = uxSpec ?? activeProject?.uxSpec;
    final domainSelector = catalog != null && activeDomain != null
        ? DesignLinkSectionDomainSelector(
            domains: catalog.domains,
            selectedDomain: activeDomain,
            onDomainSelected: onDomainSelected,
          )
        : null;

    final domainsCount = catalog?.domains.length ?? 0;
    final envsCount = catalog?.environments.length ?? 0;
    final appsCount = catalog?.microservices.length ?? 0;
    final extAppsCount =
        catalog?.microservices.where((s) => s.kind.isOffTheShelf).length ?? 0;

    final List<FunctionalDomain> scopedDomains;
    final List<Microservice> scopedMicroservices;
    if (catalog == null || activeDomain == null) {
      scopedDomains = const <FunctionalDomain>[];
      scopedMicroservices = const <Microservice>[];
    } else {
      scopedDomains = <FunctionalDomain>[activeDomain];
      scopedMicroservices = <Microservice>[
        for (final service in catalog.microservices)
          if (service.domainId == activeDomain.id) service,
      ];
    }

    final bffCount = scopedMicroservices
        .where((s) => s.kind == DomainSystemKind.bff)
        .length;
    final downstreamCount = scopedMicroservices
        .where(
          (s) =>
              s.kind == DomainSystemKind.microservice ||
              s.kind == DomainSystemKind.monolith ||
              s.kind == DomainSystemKind.worker ||
              s.kind.isExternal,
        )
        .length;
    final bffStacksCount =
        catalog?.techStacks.where((s) => s.stackType.isBff).length ?? 0;
    final webFrontCount = scopedMicroservices
        .where((s) => s.kind == DomainSystemKind.webFront)
        .length;
    final mobileAppCount = scopedMicroservices
        .where((s) => s.kind == DomainSystemKind.mobileApp)
        .length;
    final frontAppsCount = webFrontCount + mobileAppCount;

    final uxScreensCount = effectiveUxSpec?.screens.length ?? 0;
    final uxRoutesCount = effectiveUxSpec?.navigation.routes.length ?? 0;
    final hasUxNavigation = effectiveUxSpec?.navigation.hasContent ?? false;

    final totalAdrs = adrCatalog?.records.length ?? 0;
    final acceptedAdrs =
        adrCatalog?.records
            .where((r) => r.status == AdrStatus.accepted)
            .length ??
        0;
    final proposedAdrs =
        adrCatalog?.records
            .where((r) => r.status == AdrStatus.proposed)
            .length ??
        0;

    var contractsCount = 0;
    var domainsWithContracts = 0;
    var inboundEndpointsCount = 0;
    var inboundAsyncCount = 0;
    var inboundGraphQlCount = 0;
    var domainsWithInboundEndpoints = 0;
    var outboundCallsCount = 0;
    var outboundMappingsRulesCount = 0;
    var domainVosCount = 0;
    var useCasesCount = 0;
    var sagasCount = 0;
    var snapshotsCount = 0;
    var designedComponentsCount = 0;
    var designedScreensCount = 0;
    var designedRoutesCount = 0;
    var designedGuardsCount = 0;
    var designedShellsCount = 0;
    var hasDesignedTokens = false;
    for (final domain in scopedDomains) {
      final count =
          domain.contracts?.groups.fold<int>(
            0,
            (sum, group) => sum + group.children.length,
          ) ??
          0;
      if (count > 0) {
        contractsCount += count;
        domainsWithContracts++;
      }
      final eps = domain.inboundEndpoints?.endpoints ?? const [];
      if (eps.isNotEmpty) {
        inboundEndpointsCount += eps.length;
        inboundAsyncCount += eps
            .where(DomainInboundEndpoints.isAsyncEndpoint)
            .length;
        inboundGraphQlCount += eps
            .where(DomainInboundEndpoints.isGraphQlEndpoint)
            .length;
        domainsWithInboundEndpoints++;
      }
      final outCalls = domain.outboundMappings?.calls.length ?? 0;
      if (outCalls > 0) {
        outboundCallsCount += outCalls;
        outboundMappingsRulesCount +=
            domain.outboundMappings?.totalMappingsCount ?? 0;
      }
      domainVosCount += domain.valueObjects.length;
      useCasesCount += domain.useCaseOrchestration?.useCases.length ?? 0;
      sagasCount += domain.useCaseOrchestration?.sagas.length ?? 0;
      snapshotsCount += domain.iterationSnapshots.length;
      designedComponentsCount += domain.frontendDesign?.components.length ?? 0;
      designedScreensCount += domain.frontendDesign?.screens.length ?? 0;
      designedRoutesCount +=
          domain.frontendDesign?.navigation.routes.length ?? 0;
      designedGuardsCount +=
          domain.frontendDesign?.navigation.guards.length ?? 0;
      designedShellsCount +=
          domain.frontendDesign?.navigation.shells.length ?? 0;
      if (domain.frontendDesign?.tokens.hasContent == true) {
        hasDesignedTokens = true;
      }
    }
    final sharedVosCount = catalog?.sharedValueObjects.length ?? 0;

    final bcCount = catalog?.boundedContexts.length ?? 0;
    final dddRelCount = catalog?.contextMapRelations.length ?? 0;
    final entCapCount = catalog?.enterpriseCapabilities.length ?? 0;
    final c4Count = catalog?.c4Architecture.containers.length ?? 0;
    final orphanInternalAppsCount = catalog == null || bcCount == 0
        ? 0
        : catalog.microservices
              .where(
                (s) =>
                    s.isActive &&
                    !s.kind.isExternal &&
                    catalog.boundedContextsForService(s.id).isEmpty,
              )
              .length;
    final auditIssues = catalog == null
        ? const <ContextMapCoherenceIssue>[]
        : ContextMapCoherenceAnalyzer.analyze(catalog);
    final auditAlertsCount = auditIssues
        .where((i) => i.severity != ContextMapIssueSeverity.info)
        .length;
    final pendingUrbanModerationCount = catalog == null
        ? 0
        : ContextMapModerationTracker.pruneToExisting(
            catalog,
          ).pendingCountForKinds(ContextMapModerationTracker.allWizardKinds);
    final overdueAdrs =
        adrCatalog?.records.where((r) => r.isReviewOverdue()).length ?? 0;

    final domainSubtitle = domainsCount > 0
        ? '$domainsCount domaine(s) applicatif(s) · $envsCount env. · $appsCount app.'
        : 'Domaines applicatifs, env., applicatifs & secrets';

    final systemsSubtitle = appsCount > 0
        ? (extAppsCount == 0 && orphanInternalAppsCount == 0
              ? '$appsCount applicatif(s) recensé(s)'
              : [
                  '$appsCount applicatif(s)',
                  if (extAppsCount > 0) '$extAppsCount ext./OSS',
                  if (orphanInternalAppsCount > 0)
                    '$orphanInternalAppsCount non rattaché(s)',
                ].join(' · '))
        : 'Fronts, BFF, services & apps externes';

    final adrSubtitle = totalAdrs > 0
        ? [
            '$totalAdrs ADR',
            if (acceptedAdrs > 0) '$acceptedAdrs accepté(s)',
            if (proposedAdrs > 0) '$proposedAdrs proposé(s)',
            if (overdueAdrs > 0) '$overdueAdrs à réviser',
          ].join(' · ')
        : 'Registre MADR · Transverse & domaines applicatifs';

    final contextMapBaseParts = <String>[
      if (entCapCount > 0) '$entCapCount cap.',
      if (bcCount > 0) '$bcCount BC',
      if (dddRelCount > 0) '$dddRelCount rel. DDD',
      if (c4Count > 0) '$c4Count C4',
      if (auditAlertsCount > 0) '$auditAlertsCount alerte(s)',
      if (pendingUrbanModerationCount > 0)
        '$pendingUrbanModerationCount à modérer',
    ];
    final contextMapSubtitle = contextMapBaseParts.isNotEmpty
        ? contextMapBaseParts.join(' · ')
        : 'Capability Map, Bounded Contexts, Relations DDD & C4';
    final planSubtitle = (domainsCount + bcCount + appsCount) > 0
        ? '$domainsCount dom. · $bcCount BC · $appsCount app. · Poupées russes'
        : 'Vue IcePanel en poupées russes · Zoom progressif SI';

    final String modelDictionarySubtitle;
    if (modelPreferences != null) {
      final activeRulesCount = modelPreferences.technicalRules
          .where((r) => r.enabled)
          .length;
      modelDictionarySubtitle =
          '$activeRulesCount règle(s) · ${modelPreferences.attributeCase.label} · ${modelPreferences.idStrategy.shortLabel}';
    } else {
      modelDictionarySubtitle =
          'Conventions techniques, casse & règles globales';
    }

    final String glossaryGovernanceSubtitle;
    if (glossaryGovernance != null &&
        (glossaryGovernance.rules.isNotEmpty ||
            (glossaryGovernance.policy.syncWithModelDictionary &&
                modelPreferences != null))) {
      final modeLabel =
          glossaryGovernance.policy.enforcementMode ==
              GlossaryEnforcementMode.block
          ? 'Blocage'
          : 'Avert.';
      if (isGlossaryGovernanceScanning && glossaryGovernanceReport == null) {
        glossaryGovernanceSubtitle = glossaryGovernance.rules.isNotEmpty
            ? '${glossaryGovernance.activeRulesCount} règle(s) · Analyse… · $modeLabel'
            : 'Analyse en cours… · $modeLabel';
      } else {
        final scanReport =
            glossaryGovernanceReport ??
            GlossaryGovernanceAnalyzer.scanWorkspace(
              catalog: glossaryGovernance,
              projects: <SpecForgeProject>[?activeProject],
              domainCatalog: catalog,
              modelPreferences: modelPreferences,
            );
        final violCount = scanReport.violations.length;
        if (glossaryGovernance.rules.isNotEmpty) {
          glossaryGovernanceSubtitle = violCount > 0
              ? '${glossaryGovernance.activeRulesCount} règle(s) · $violCount violation(s) · $modeLabel'
              : '${glossaryGovernance.activeRulesCount} règle(s) · Conforme · $modeLabel';
        } else {
          glossaryGovernanceSubtitle = violCount > 0
              ? '$violCount violation(s) dict. tech. · $modeLabel'
              : 'Anti-synonymes toxiques · Contrats & objets';
        }
      }
    } else {
      glossaryGovernanceSubtitle =
          'Anti-synonymes toxiques · Contrats & objets';
    }

    final contractsSubtitle = contractsCount > 0
        ? (domainsWithContracts > 1
              ? '$contractsCount contrat(s) · $domainsWithContracts domaines applicatifs'
              : '$contractsCount modèle(s) & contrat(s)')
        : (hasActiveScope
              ? '0 modèle(s) & contrat(s)'
              : 'Modèles métier, DTO, messages & DSL');

    final voSubtitle = (domainVosCount + sharedVosCount) > 0
        ? (domainVosCount > 0 && sharedVosCount > 0
              ? '$domainVosCount domaine applicatif · $sharedVosCount partagé(s)'
              : (sharedVosCount > 0
                    ? (hasActiveScope
                          ? '0 domaine applicatif · $sharedVosCount partagé(s)'
                          : '$sharedVosCount partagé(s) (Shared Kernel)')
                    : '$domainVosCount Value Object(s)'))
        : (hasActiveScope
              ? '0 Value Object(s)'
              : 'Shared Kernel & Value Objects métier');

    final outboundSubtitle = outboundCallsCount > 0
        ? (outboundMappingsRulesCount > 0
              ? '$outboundCallsCount appel(s) · $outboundMappingsRulesCount mapping(s) ACL'
              : '$outboundCallsCount appel(s) sortant(s)')
        : (hasActiveScope
              ? '0 appel(s) sortant(s)'
              : 'Traduction vers les ports sortants');

    final useCasesSubtitle = (useCasesCount + sagasCount) > 0
        ? (sagasCount > 0
              ? '$useCasesCount cas d’usage · $sagasCount saga(s)'
              : '$useCasesCount cas d’usage défini(s)')
        : (hasActiveScope
              ? '0 cas d’usage · 0 saga(s)'
              : 'Use cases, commandes, queries & sagas');

    final inboundRestCount =
        inboundEndpointsCount - inboundAsyncCount - inboundGraphQlCount;
    final inboundParts = <String>[
      if (inboundRestCount > 0) '$inboundRestCount REST',
      if (inboundGraphQlCount > 0) '$inboundGraphQlCount GraphQL',
      if (inboundAsyncCount > 0) '$inboundAsyncCount AsyncAPI',
    ];
    final inboundSubtitle = inboundEndpointsCount > 0
        ? (inboundParts.length > 1
              ? inboundParts.join(' · ')
              : (inboundGraphQlCount > 0
                    ? '$inboundGraphQlCount opération(s) GraphQL'
                    : (inboundAsyncCount > 0
                          ? '$inboundAsyncCount canal(aux) AsyncAPI'
                          : (domainsWithInboundEndpoints > 1
                                ? '$inboundEndpointsCount endpoint(s) · $domainsWithInboundEndpoints domaines applicatifs'
                                : '$inboundEndpointsCount endpoint(s) défini(s)'))))
        : (hasActiveScope
              ? '0 endpoint(s) défini(s)'
              : 'API REST, AsyncAPI & contrôleurs');

    final openSpecArtifactsCount =
        contractsCount +
        useCasesCount +
        sagasCount +
        inboundEndpointsCount +
        outboundCallsCount;
    final openSpecSubtitle = (openSpecArtifactsCount > 0 || snapshotsCount > 0)
        ? '$openSpecArtifactsCount artefact(s) · Dossier & specs/'
        : (hasActiveScope
              ? '0 artefact(s) · Dossier & specs/'
              : 'Dossier Design complet, specs/ & Codebase');

    final bffContractsSubtitle = bffCount > 0
        ? (uxScreensCount > 0
              ? '$bffCount BFF · $uxScreensCount écran(s) cibles'
              : '$bffCount BFF · ViewModels & RFC 7807')
        : (hasActiveScope
              ? '0 BFF · $uxScreensCount écran(s) cibles'
              : 'Endpoints UI, ViewModels & RFC 7807');

    final bffOrchestrationSubtitle = bffCount > 0
        ? '$bffCount BFF · Fan-out/fan-in & fallbacks'
        : (hasActiveScope
              ? '0 BFF · Fan-out/fan-in & fallbacks'
              : 'Fan-out/fan-in, fallbacks & assemblage');

    final bffDownstreamSubtitle = (bffCount > 0 && downstreamCount > 0)
        ? '$downstreamCount cible(s) · ACL & résilience'
        : (hasActiveScope
              ? '$downstreamCount cible(s) · ACL & résilience'
              : 'Ports downstream, ACL & résilience');

    final bffAuthSessionSubtitle = bffCount > 0
        ? (bffStacksCount > 0
              ? '$bffCount BFF · Sessions, Redis & quotas'
              : '$bffCount BFF · CSRF, RBAC & Redis')
        : (hasActiveScope
              ? '0 BFF · Sessions, CSRF & Redis'
              : 'Sessions, CSRF, RBAC, Redis & quotas');

    final frontDesignSystemSubtitle = designedComponentsCount > 0
        ? '$designedComponentsCount composant(s) UI · Tokens'
        : (hasDesignedTokens
              ? 'Tokens configurés · WCAG'
              : (hasUxNavigation && effectiveUxSpec != null
                    ? 'Thème ${effectiveUxSpec.navigation.visualTheme.accentHex} · ${effectiveUxSpec.navigation.visualTheme.density.label}'
                    : (hasActiveScope
                          ? '0 composant(s) UI · Tokens'
                          : 'Tokens thème, atomes/molécules & WCAG')));

    final frontPresentationSubtitle = designedScreensCount > 0
        ? '$designedScreensCount écran(s) conçu(s) · 4 états'
        : (uxScreensCount > 0
              ? '$uxScreensCount écran(s) UX · Formulaires & 4 états'
              : (frontAppsCount > 0
                    ? '$frontAppsCount front(s) · Pages & 4 états'
                    : (hasActiveScope
                          ? '0 écran(s) conçu(s) · 0 UX'
                          : 'Pages, formulaires & 4 états visuels')));

    final frontNavigationSubtitle =
        (designedRoutesCount > 0 ||
            designedGuardsCount > 0 ||
            designedShellsCount > 0)
        ? '$designedRoutesCount route(s) · $designedGuardsCount guard(s) · $designedShellsCount shell(s)'
        : (uxRoutesCount > 0 && effectiveUxSpec != null
              ? '$uxRoutesCount route(s) · ${effectiveUxSpec.navigation.shellPattern.label}'
              : (hasActiveScope
                    ? '0 route(s) · 0 guard(s)'
                    : 'Routes typées, guards & deep links'));

    final frontStateSubtitle = frontAppsCount > 0
        ? '$frontAppsCount front(s) · États & invalidation'
        : (hasActiveScope
              ? '0 front(s) · États & invalidation'
              : 'Providers/Store, états & invalidation');

    final frontDataSubtitle = bffCount > 0
        ? '$bffCount BFF cible(s) · DTOs & mappers'
        : (frontAppsCount > 0
              ? '$frontAppsCount front(s) · DataSources & DTOs'
              : (hasActiveScope
                    ? '0 BFF · 0 front(s) · DTOs'
                    : 'DataSources, mappers DTO & cache TTL'));

    final frontPlatformSubtitle = (mobileAppCount > 0 && webFrontCount > 0)
        ? '$mobileAppCount mobile · $webFrontCount web · Offline-first'
        : (mobileAppCount > 0
              ? '$mobileAppCount mobile · Coffre & offline-first'
              : (webFrontCount > 0
                    ? '$webFrontCount front(s) web · Stockage & PWA'
                    : (hasActiveScope
                          ? '0 mobile · 0 web · Offline'
                          : 'Coffre tokens, offline-first & OS')));

    return <DesignLinkSection>[
      DesignLinkSection(
        id: 'urban_planner_architect',
        title: 'Pour l’urbaniste & architecte',
        roles: const <SpecForgeRole>{SpecForgeRole.architect},
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'domain_management',
            label: 'Gestion des domaines applicatifs',
            icon: Icons.domain_rounded,
            subtitle: domainSubtitle,
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
            },
          ),
          DesignLinkItem(
            id: 'context_map',
            label: 'Urbanisation & Context Map',
            icon: Icons.account_tree_rounded,
            subtitle: contextMapSubtitle,
            highlightSubtitle:
                auditAlertsCount > 0 || pendingUrbanModerationCount > 0,
            tooltip:
                'Cartographier Capability Map → Bounded Contexts (Owner Team, Core/Supporting/Generic, APIs, Events) → Context Map (Relations DDD & Dépendances) → Modèle C4',
            roles: const <SpecForgeRole>{
              SpecForgeRole.architect,
              SpecForgeRole.product,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'systems_services',
            label: 'Applicatifs',
            icon: Icons.apps_rounded,
            subtitle: systemsSubtitle,
            highlightSubtitle: orphanInternalAppsCount > 0,
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'architecture_plan',
            label: 'Plan interactif du SI',
            icon: Icons.layers_rounded,
            subtitle: planSubtitle,
            tooltip:
                'Explorer visuellement l’architecture en poupées russes par zoom progressif (Domaines & Capabilities → Bounded Contexts → Applicatifs → Services/APIs → Agrégats & Composants)',
            roles: const <SpecForgeRole>{
              SpecForgeRole.architect,
              SpecForgeRole.product,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'architecture_decisions',
            label: 'Décisions d’architecture (ADR)',
            icon: Icons.gavel_rounded,
            subtitle: adrSubtitle,
            highlightSubtitle: overdueAdrs > 0,
            tooltip:
                'Tracer, arbitrer avec l’IA et exporter les ADR (transverses et par domaine applicatif)',
            roles: const <SpecForgeRole>{
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
        ],
      ),
      DesignLinkSection(
        id: 'conventions_governance',
        title: 'Conventions & Gouvernance Glossaire',
        showSeparatorAfter: true,
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'modeling_dictionary',
            label: modelingDictionaryLabel,
            icon: Icons.rule_folder_outlined,
            subtitle: modelDictionarySubtitle,
            tooltip:
                'Règles techniques (Id, Ref, Code, Number, dates, booléens) et préférences globales de modélisation',
            roles: const <SpecForgeRole>{
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'glossary_governance',
            label: 'Gouvernance Glossaire',
            icon: Icons.gpp_good_outlined,
            subtitle: glossaryGovernanceSubtitle,
            tooltip:
                'Empêcher les synonymes toxiques dans la modélisation des objets métiers, attributs, contrats DSL et Value Objects (préfixes, suffixes, pluriels, conjugaisons & exceptions Bounded Context)',
            roles: const <SpecForgeRole>{
              SpecForgeRole.architect,
              SpecForgeRole.product,
              SpecForgeRole.dev,
            },
          ),
        ],
      ),
      DesignLinkSection(
        id: 'backend_designer',
        title: 'Pour le concepteur backend',
        domainSelector: domainSelector,
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'models_contracts',
            label: 'Modèles & Contrats',
            icon: Icons.data_object_rounded,
            subtitle: contractsSubtitle,
          ),
          DesignLinkItem(
            id: 'value_objects',
            label: 'Catalogue des Value Objects',
            icon: Icons.diamond_outlined,
            subtitle: voSubtitle,
            tooltip:
                'Définir les Value Objects immuables (Shared Kernel & par domaine applicatif) de l’Architecture Hexagonale',
          ),
          DesignLinkItem(
            id: 'outbound_mapping',
            label: 'Mapping sortant',
            icon: Icons.map_outlined,
            subtitle: outboundSubtitle,
          ),
          DesignLinkItem(
            id: 'usecase_orchestration',
            label: 'Cas d’usage & orchestration',
            icon: Icons.check_circle_outline_rounded,
            subtitle: useCasesSubtitle,
          ),
          DesignLinkItem(
            id: 'inbound_entry_points',
            label: 'Points d’entrée entrants',
            icon: Icons.hub_outlined,
            subtitle: inboundSubtitle,
          ),
          const DesignLinkItem(
            id: 'infra_adapters',
            label: 'Adaptateurs d’infrastructure',
            icon: Icons.speaker_notes_outlined,
            subtitle: 'Persistance, messaging & connecteurs',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'openspec',
            label: 'Dossier technique & OpenSpec',
            icon: Icons.integration_instructions_outlined,
            subtitle: openSpecSubtitle,
            tooltip:
                'Consulter et exporter le Dossier technique complet (toutes les étapes Design), l’arborescence OpenSpec specs/ et le prompt Codebase IA',
          ),
        ],
      ),
      DesignLinkSection(
        id: 'frontend_designer',
        title: 'Pour le concepteur frontend',
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'front_presentation',
            label: 'Écrans, Vues & Formulaires',
            icon: Icons.dashboard_customize_outlined,
            subtitle: frontPresentationSubtitle,
            tooltip:
                'Structurer les écrans, sous-widgets, validations de formulaires et états loading/empty/error/data',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'front_navigation',
            label: 'Navigation, Shell & Guards',
            icon: Icons.alt_route_rounded,
            subtitle: frontNavigationSubtitle,
            tooltip:
                'Concevoir l’arborescence de routes typées, le shell applicatif, les guards auth/RBAC et les deep links',
            roles: const <SpecForgeRole>{
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'front_design_system',
            label: 'Design System & Composants UI',
            icon: Icons.palette_outlined,
            subtitle: frontDesignSystemSubtitle,
            tooltip:
                'Gérer DESIGN.md (règles UX, accessibilité, responsive), TOKENS.json (couleurs, espacements, typographie), la source Figma officielle et les composants UI',
            roles: const <SpecForgeRole>{
              SpecForgeRole.product,
              SpecForgeRole.architect,
              SpecForgeRole.dev,
            },
          ),
          DesignLinkItem(
            id: 'front_state',
            label: 'Gestion d’état & Flux UI',
            icon: Icons.bolt_rounded,
            subtitle: frontStateSubtitle,
            tooltip:
                'Modéliser les Providers/Notifiers ou Stores par feature, les états immuables et les stratégies d’invalidation',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'front_data',
            label: 'Contrats API, DTOs & Cache client',
            icon: Icons.cloud_sync_outlined,
            subtitle: frontDataSubtitle,
            tooltip:
                'Spécifier la consommation API/BFF, les DTOs JSON, les mappers vers le Domain client et le cache local',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'front_platform',
            label: 'Capacités natives, Sécurité & Offline',
            icon: Icons.phonelink_lock_rounded,
            subtitle: frontPlatformSubtitle,
            tooltip:
                'Encapsuler le stockage chiffré, la connectivité/reprise offline, les permissions OS, le push et le lifecycle',
            isComingSoon: true,
          ),
        ],
      ),
      DesignLinkSection(
        id: 'bff_designer',
        title: 'Pour le concepteur BFF',
        showSeparatorAfter: true,
        roles: const <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'bff_contracts',
            label: 'Contrats d’écran & ViewModels',
            icon: Icons.api_rounded,
            subtitle: bffContractsSubtitle,
            tooltip:
                'Concevoir les endpoints BFF par écran, la validation d’entrée, les ViewModels façonnés et les erreurs RFC 7807',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'bff_orchestration',
            label: 'Agrégation & Orchestration BFF',
            icon: Icons.call_split_rounded,
            subtitle: bffOrchestrationSubtitle,
            tooltip:
                'Orchestrer les appels parallèles multi-services, les fallbacks partiels et l’assemblage des ViewModels',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'bff_downstream',
            label: 'Clients Downstream & ACL',
            icon: Icons.swap_horiz_rounded,
            subtitle: bffDownstreamSubtitle,
            tooltip:
                'Définir les ports et clients downstream, l’Anti-Corruption Layer et les politiques timeout/retry/circuit-breaker',
            isComingSoon: true,
          ),
          DesignLinkItem(
            id: 'bff_auth_session',
            label: 'Sécurité, Sessions & Cache BFF',
            icon: Icons.shield_outlined,
            subtitle: bffAuthSessionSubtitle,
            tooltip:
                'Configurer les sessions/cookies sécurisés, le CSRF, les guards RBAC, le cache-aside Redis et le rate-limiting',
            isComingSoon: true,
          ),
        ],
      ),
      const DesignLinkSection(
        id: 'reverse_design',
        title: 'Reverse Design',
        roles: <SpecForgeRole>{
          SpecForgeRole.architect,
          SpecForgeRole.dev,
        },
        items: <DesignLinkItem>[
          DesignLinkItem(
            id: 'reverse_design_backend_api',
            label: 'Reverse API Backend',
            icon: Icons.hub_rounded,
            subtitle: 'Pilotage MCP · Modèles, VO, Outbound, Use Cases & API',
            tooltip:
                'Piloter via MCP l’audit d’un dépôt backend, la validation stricte et le pré-remplissage des 5 assistants backend (ou en mode manuel JSON)',
          ),
          DesignLinkItem(
            id: 'reverse_design_front',
            label: 'Reverse Front',
            icon: Icons.web_rounded,
            subtitle: 'Web & mobile · Écrans, appels API, routes & guards',
            tooltip:
                'Auditer un front existant et pré-remplir ses écrans, sa navigation et leurs liens vers les points d’entrée du BFF',
          ),
        ],
      ),
    ];
  }

  /// Sections à afficher sur la page.
  final List<DesignLinkSection> sections;

  /// Callback optionnel déclenché lors du clic sur une carte.
  ///
  /// S'il est omis, un [SnackBar] de retour visuel est affiché.
  final ValueChanged<DesignLinkItem>? onLinkTap;

  /// Préfixe utilisé pour les [ValueKey] des en-têtes de section et cartes.
  final String keyPrefix;

  /// Callback optionnel déclenché lors du clic sur le lien de présentation produit
  /// affiché à côté de la bannière de citation.
  final VoidCallback? onOpenLandingPage;

  /// En-tête optionnel affiché au-dessus de la première section.
  ///
  /// Lorsqu'il est omis et que [showDefaultHeader] vaut `true`, affiche
  /// [DesignQuoteBanner] avec [quoteText] et [quoteAuthor].
  final Widget? header;

  /// Indique s'il faut afficher la bannière de citation par défaut lorsque [header] est `null`.
  final bool showDefaultHeader;

  @override
  State<DesignLinksView> createState() => _DesignLinksViewState();
}

class _DesignLinksViewState extends State<DesignLinksView> {
  final Set<String> _collapsedSectionIds = <String>{};
  bool _otherViewsExpanded = false;
  SpecForgeRole? _lastRole;
  SpecForgeRoleLevel? _lastRoleLevel;

  void _toggleSection(String sectionId) {
    setState(() {
      if (!_collapsedSectionIds.remove(sectionId)) {
        _collapsedSectionIds.add(sectionId);
      }
    });
  }

  void _handleItemTap(BuildContext context, DesignLinkItem item) {
    final callback = widget.onLinkTap;
    if (callback != null) {
      callback(item);
      return;
    }
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('${item.label} — bientôt disponible'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  static Set<SpecForgeRole> _effectiveRolesFor(
    DesignLinkSection section,
    DesignLinkItem item,
  ) => item.roles.isNotEmpty ? item.roles : section.roles;

  static SpecForgeInfoLevel _effectiveMinLevelFor(
    DesignLinkSection section,
    DesignLinkItem item,
  ) => item.minLevel.index >= section.minLevel.index
      ? item.minLevel
      : section.minLevel;

  static SpecForgeRoleLevel _effectiveMinRoleLevelFor(
    DesignLinkSection section,
    DesignLinkItem item,
    SpecForgeRole role,
  ) {
    final sectionLevel = section.minRoleLevelFor(role);
    final itemLevel = item.minRoleLevelFor(role);
    return itemLevel.index >= sectionLevel.index ? itemLevel : sectionLevel;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final prism = SpecForgePrismScope.of(context);
    if (_lastRole != prism.role || _lastRoleLevel != prism.roleLevel) {
      _lastRole = prism.role;
      _lastRoleLevel = prism.roleLevel;
      _otherViewsExpanded = false;
    }
    final isLight = prism.infoLevel.isLight;
    final effectiveHeader = isLight
        ? null
        : (widget.header ??
              (widget.showDefaultHeader
                  ? DesignQuoteBanner(
                      key: ValueKey('${widget.keyPrefix}-quote-banner'),
                      quoteText: DesignLinksView.quoteText,
                      quoteAuthor: DesignLinksView.quoteAuthor,
                      illustrationSvg: DesignLinksView.quoteIllustrationSvg,
                      illustrationKey: ValueKey(
                        '${widget.keyPrefix}-quote-illustration',
                      ),
                      illustrationSemanticLabel:
                          'Illustration de l’étape Design',
                    )
                  : null));

    final primarySections = <DesignLinkSection>[];
    final otherSections = <DesignLinkSection>[];
    var otherItemsCount = 0;

    for (final section in widget.sections) {
      final primaryItems = <DesignLinkItem>[];
      final secondaryItems = <DesignLinkItem>[];
      for (final item in section.items) {
        if (isLight && item.isComingSoon) continue;
        final roles = _effectiveRolesFor(section, item);
        final minRoleLevel = _effectiveMinRoleLevelFor(
          section,
          item,
          prism.role,
        );
        final minLevel = _effectiveMinLevelFor(section, item);
        if (prism.matches(
          roles: roles,
          minRoleLevel: minRoleLevel,
          minLevel: minLevel,
        )) {
          primaryItems.add(item);
        } else {
          secondaryItems.add(item);
        }
      }
      if (primaryItems.isNotEmpty) {
        primarySections.add(
          DesignLinkSection(
            id: section.id,
            title: section.title,
            titleAccent: section.titleAccent,
            domainSelector: section.domainSelector,
            featureSelector: section.featureSelector,
            showFrame: section.showFrame,
            items: primaryItems,
            showSeparatorAfter: section.showSeparatorAfter,
            roles: section.roles,
            minRoleLevel: section.minRoleLevel,
            minRoleLevelByRole: section.minRoleLevelByRole,
            minLevel: section.minLevel,
          ),
        );
      }
      if (secondaryItems.isNotEmpty) {
        otherItemsCount += secondaryItems.length;
        otherSections.add(
          DesignLinkSection(
            id: section.id,
            title: section.title,
            titleAccent: section.titleAccent,
            domainSelector: section.domainSelector,
            featureSelector: section.featureSelector,
            showFrame: section.showFrame,
            items: secondaryItems,
            roles: section.roles,
            minRoleLevel: section.minRoleLevel,
            minRoleLevelByRole: section.minRoleLevelByRole,
            minLevel: section.minLevel,
          ),
        );
      }
    }

    return Align(
      alignment: Alignment.topLeft,
      child: SingleChildScrollView(
        padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (effectiveHeader != null) ...[
              if (widget.onOpenLandingPage != null)
                Wrap(
                  spacing: 16,
                  runSpacing: 12,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    effectiveHeader,
                    _QuoteLandingPageLinkCard(
                      keyPrefix: widget.keyPrefix,
                      onOpenLandingPage: widget.onOpenLandingPage!,
                    ),
                  ],
                )
              else
                effectiveHeader,
              const SizedBox(height: 22),
            ],
            for (var i = 0; i < primarySections.length; i++) ...[
              if (i > 0)
                if (primarySections[i - 1].showSeparatorAfter)
                  Padding(
                    key: ValueKey(
                      '${widget.keyPrefix}-section-separator-${primarySections[i - 1].id}',
                    ),
                    padding: const EdgeInsets.symmetric(vertical: 24),
                    child: Divider(
                      height: 1,
                      thickness: 1,
                      color: colors.outlineVariant.withValues(alpha: 0.75),
                    ),
                  )
                else
                  const SizedBox(height: 28),
              _buildSection(context, theme, colors, primarySections[i], prism),
            ],
            if (otherSections.isNotEmpty) ...[
              if (primarySections.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 22),
                  child: Divider(
                    height: 1,
                    thickness: 1,
                    color: colors.outlineVariant.withValues(alpha: 0.65),
                  ),
                ),
              _buildOtherRolesSection(
                context,
                theme,
                colors,
                prism,
                otherSections,
                otherItemsCount,
              ),
            ],
            if (widget.footer case final footer?) ...[
              const SizedBox(height: 32),
              footer,
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildOtherRolesSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    SpecForgePrism prism,
    List<DesignLinkSection> otherSections,
    int otherItemsCount,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        InkWell(
          key: ValueKey('${widget.keyPrefix}-prism-other-roles-section'),
          onTap: () =>
              setState(() => _otherViewsExpanded = !_otherViewsExpanded),
          borderRadius: BorderRadius.circular(10),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.filter_tilt_shift_rounded,
                  size: 18,
                  color: colors.onSurfaceVariant,
                ),
                const SizedBox(width: 8),
                Flexible(
                  child: Text(
                    'Autres vues — hors prisme ${prism.role.label} ($otherItemsCount)',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                AnimatedRotation(
                  turns: _otherViewsExpanded ? 0.0 : -0.25,
                  duration: const Duration(milliseconds: 180),
                  curve: Curves.easeOut,
                  child: Icon(
                    Icons.arrow_circle_down_outlined,
                    size: 20,
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ),
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topLeft,
          child: !_otherViewsExpanded
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      for (var i = 0; i < otherSections.length; i++) ...[
                        if (i > 0) const SizedBox(height: 18),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Flexible(
                              child: _buildSectionTitle(
                                otherSections[i],
                                theme.textTheme.labelLarge?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colors.onSurfaceVariant,
                                ),
                                colors,
                              ),
                            ),
                            if (otherSections[i].domainSelector != null) ...[
                              const SizedBox(width: 8),
                              DesignDomainSelectorPill(
                                triggerKey: ValueKey(
                                  '${widget.keyPrefix}-other-section-domain-selector-${otherSections[i].id}',
                                ),
                                optionKeyPrefix:
                                    '${widget.keyPrefix}-other-section-domain-option-${otherSections[i].id}',
                                domains:
                                    otherSections[i].domainSelector!.domains,
                                selectedDomain: otherSections[i]
                                    .domainSelector!
                                    .selectedDomain,
                                onDomainSelected: otherSections[i]
                                    .domainSelector!
                                    .onDomainSelected,
                                height: 26,
                              ),
                            ],
                            if (otherSections[i].featureSelector != null) ...[
                              const SizedBox(width: 8),
                              SpecFeatureSelectorPill(
                                triggerKey: ValueKey(
                                  '${widget.keyPrefix}-other-section-feature-selector-${otherSections[i].id}',
                                ),
                                optionKeyPrefix:
                                    '${widget.keyPrefix}-other-section-feature-option-${otherSections[i].id}',
                                features:
                                    otherSections[i].featureSelector!.features,
                                selectedFeature: otherSections[i]
                                    .featureSelector!
                                    .selectedFeature,
                                onFeatureSelected: otherSections[i]
                                    .featureSelector!
                                    .onFeatureSelected,
                                height: 26,
                              ),
                            ],
                          ],
                        ),
                        const SizedBox(height: 10),
                        Wrap(
                          spacing: 16,
                          runSpacing: 14,
                          children: [
                            for (final item in otherSections[i].items)
                              _DesignLinkPillCard(
                                item: item,
                                sectionRoles: otherSections[i].roles,
                                infoLevel: prism.infoLevel,
                                keyPrefix: widget.keyPrefix,
                                onTap: () => _handleItemTap(context, item),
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
  }

  static Widget _buildSectionTitle(
    DesignLinkSection section,
    TextStyle? baseStyle,
    ColorScheme colors,
  ) {
    final title = section.title;
    final accent = section.titleAccent?.trim();
    if (accent == null || accent.isEmpty) {
      return Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final matchIndex = title.lastIndexOf(accent);
    if (matchIndex < 0) {
      return Text(
        title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: baseStyle,
      );
    }
    final prefix = title.substring(0, matchIndex);
    final highlighted = title.substring(matchIndex, matchIndex + accent.length);
    final suffix = title.substring(matchIndex + accent.length);
    final accentStyle = (baseStyle ?? const TextStyle()).copyWith(
      color: colors.primary,
      fontWeight: FontWeight.w600,
    );
    return Text.rich(
      TextSpan(
        style: baseStyle,
        children: <InlineSpan>[
          if (prefix.isNotEmpty) TextSpan(text: prefix),
          TextSpan(text: highlighted, style: accentStyle),
          if (suffix.isNotEmpty) TextSpan(text: suffix),
        ],
      ),
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
    );
  }

  Widget _buildSection(
    BuildContext context,
    ThemeData theme,
    ColorScheme colors,
    DesignLinkSection section,
    SpecForgePrism prism,
  ) {
    final isCollapsed = _collapsedSectionIds.contains(section.id);
    final titleStyle = theme.textTheme.titleMedium?.copyWith(
      fontWeight: FontWeight.w500,
      fontSize: 18,
      color: colors.onSurface,
    );
    final selector = section.domainSelector;
    final featureSelector = section.featureSelector;
    final hasSelector = selector != null || featureSelector != null;

    Widget buildExpertBadge() => Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        '${section.items.length} · ${section.id}',
        style: theme.textTheme.labelSmall?.copyWith(
          fontFamily: 'monospace',
          fontSize: 10.5,
          color: colors.onSurfaceVariant,
        ),
      ),
    );

    Widget buildCollapseIcon() => AnimatedRotation(
      turns: isCollapsed ? -0.25 : 0.0,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      child: Icon(
        Icons.arrow_circle_down_outlined,
        size: 22,
        color: colors.onSurface,
      ),
    );

    final Widget header = !hasSelector
        ? InkWell(
            key: ValueKey('${widget.keyPrefix}-section-header-${section.id}'),
            onTap: () => _toggleSection(section.id),
            borderRadius: BorderRadius.circular(10),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Flexible(
                    child: _buildSectionTitle(section, titleStyle, colors),
                  ),
                  if (prism.infoLevel.isExpert) ...[
                    const SizedBox(width: 8),
                    buildExpertBadge(),
                  ],
                  const SizedBox(width: 10),
                  buildCollapseIcon(),
                ],
              ),
            ),
          )
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: InkWell(
                  key: ValueKey(
                    '${widget.keyPrefix}-section-header-${section.id}',
                  ),
                  onTap: () => _toggleSection(section.id),
                  borderRadius: BorderRadius.circular(10),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 4,
                      vertical: 6,
                    ),
                    child: _buildSectionTitle(section, titleStyle, colors),
                  ),
                ),
              ),
              if (selector != null) ...[
                const SizedBox(width: 10),
                DesignDomainSelectorPill(
                  triggerKey: ValueKey(
                    '${widget.keyPrefix}-section-domain-selector-${section.id}',
                  ),
                  optionKeyPrefix:
                      '${widget.keyPrefix}-section-domain-option-${section.id}',
                  domains: selector.domains,
                  selectedDomain: selector.selectedDomain,
                  onDomainSelected: selector.onDomainSelected,
                ),
              ],
              if (featureSelector != null) ...[
                const SizedBox(width: 10),
                SpecFeatureSelectorPill(
                  triggerKey: ValueKey(
                    '${widget.keyPrefix}-section-feature-selector-${section.id}',
                  ),
                  optionKeyPrefix:
                      '${widget.keyPrefix}-section-feature-option-${section.id}',
                  features: featureSelector.features,
                  selectedFeature: featureSelector.selectedFeature,
                  onFeatureSelected: featureSelector.onFeatureSelected,
                ),
              ],
              if (prism.infoLevel.isExpert) ...[
                const SizedBox(width: 8),
                buildExpertBadge(),
              ],
              const SizedBox(width: 6),
              InkWell(
                key: ValueKey(
                  '${widget.keyPrefix}-section-collapse-${section.id}',
                ),
                onTap: () => _toggleSection(section.id),
                borderRadius: BorderRadius.circular(16),
                child: Padding(
                  padding: const EdgeInsets.all(4),
                  child: buildCollapseIcon(),
                ),
              ),
            ],
          );

    final sectionContent = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        header,
        AnimatedSize(
          duration: const Duration(milliseconds: 200),
          curve: Curves.easeInOut,
          alignment: Alignment.topLeft,
          child: isCollapsed
              ? const SizedBox.shrink()
              : Padding(
                  padding: const EdgeInsets.only(top: 14),
                  child: Wrap(
                    spacing: 16,
                    runSpacing: 14,
                    children: [
                      for (final item in section.items)
                        _DesignLinkPillCard(
                          item: item,
                          sectionRoles: section.roles,
                          infoLevel: prism.infoLevel,
                          keyPrefix: widget.keyPrefix,
                          onTap: () => _handleItemTap(context, item),
                        ),
                    ],
                  ),
                ),
        ),
      ],
    );

    if (!section.showFrame) {
      return sectionContent;
    }

    final isDark = theme.brightness == Brightness.dark;
    return Container(
      key: ValueKey('${widget.keyPrefix}-section-frame-${section.id}'),
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerHighest.withValues(
          alpha: isDark ? 0.22 : 0.28,
        ),
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: colors.outlineVariant.withValues(
            alpha: isDark ? 0.55 : 0.65,
          ),
        ),
      ),
      child: sectionContent,
    );
  }
}

class _DesignLinkPillCard extends StatefulWidget {
  const _DesignLinkPillCard({
    required this.item,
    required this.sectionRoles,
    required this.infoLevel,
    required this.keyPrefix,
    required this.onTap,
  });

  final DesignLinkItem item;
  final Set<SpecForgeRole> sectionRoles;
  final SpecForgeInfoLevel infoLevel;
  final String keyPrefix;
  final VoidCallback onTap;

  @override
  State<_DesignLinkPillCard> createState() => _DesignLinkPillCardState();
}

class _DesignLinkPillCardState extends State<_DesignLinkPillCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final isComingSoon = widget.item.isComingSoon;
    final isDisabled = widget.item.isDisabled;
    final isMuted = isComingSoon || isDisabled;

    final topColor = isMuted
        ? (isDark
              ? colors.surfaceContainer.withValues(alpha: _hovered ? 0.56 : 0.48)
              : colors.surfaceContainerLow.withValues(
                  alpha: _hovered ? 0.88 : 0.78,
                ))
        : (isDark
              ? Color.lerp(
                  colors.surfaceContainerHighest,
                  colors.onSurface,
                  _hovered ? 0.16 : 0.10,
                )!
              : Color.lerp(
                  colors.surfaceContainerLowest,
                  colors.primary,
                  _hovered ? 0.07 : 0.02,
                )!);
    final bottomColor = isMuted
        ? (isDark
              ? colors.surfaceContainerLow.withValues(
                  alpha: _hovered ? 0.62 : 0.54,
                )
              : colors.surfaceContainer.withValues(
                  alpha: _hovered ? 0.88 : 0.78,
                ))
        : (isDark
              ? Color.lerp(
                  colors.surfaceContainerHigh,
                  colors.surfaceContainer,
                  _hovered ? 0.10 : 0.45,
                )!
              : Color.lerp(
                  colors.surfaceContainerHigh,
                  colors.surfaceContainer,
                  _hovered ? 0.25 : 0.55,
                )!);
    final borderColor = isMuted
        ? colors.outlineVariant.withValues(alpha: isDark ? 0.42 : 0.55)
        : (isDark
              ? colors.outline.withValues(alpha: _hovered ? 0.85 : 0.55)
              : (_hovered
                    ? colors.primary.withValues(alpha: 0.55)
                    : colors.outlineVariant));
    final iconColor = isMuted
        ? colors.onSurface.withValues(alpha: 0.38)
        : colors.onSurface;
    final labelColor = isMuted
        ? colors.onSurface.withValues(alpha: 0.45)
        : colors.onSurface;
    final subtitleColor = isMuted
        ? colors.onSurfaceVariant.withValues(alpha: 0.48)
        : (widget.item.highlightSubtitle
              ? colors.primary
              : colors.onSurfaceVariant);
    final chevronColor = isMuted
        ? colors.onSurface.withValues(alpha: 0.28)
        : colors.onSurface.withValues(alpha: 0.85);

    final isLight = widget.infoLevel.isLight;
    final isExpert = widget.infoLevel.isExpert;
    final showSubtitle = !isLight && widget.item.subtitle != null;
    final effectiveRoles = widget.item.roles.isNotEmpty
        ? widget.item.roles
        : widget.sectionRoles;
    final expertMeta = effectiveRoles.isEmpty
        ? '${widget.item.id} · Tous rôles'
        : '${widget.item.id} · ${effectiveRoles.map((r) => r.shortLabel).join('/')}';

    final cornerAction = widget.item.cornerAction;

    final cardContent = Material(
      type: MaterialType.transparency,
      child: InkWell(
        key: ValueKey('${widget.keyPrefix}-link-${widget.item.id}'),
        borderRadius: BorderRadius.circular(18),
        onTap: isDisabled ? null : widget.onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
          child: Row(
            children: [
              Icon(widget.item.icon, size: 24, color: iconColor),
              const SizedBox(width: 12),
              Expanded(
                child: !showSubtitle && !isExpert
                    ? Text(
                        widget.item.label,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          fontSize: 13.5,
                          height: 1.25,
                          color: labelColor,
                        ),
                      )
                    : SingleChildScrollView(
                        physics: const NeverScrollableScrollPhysics(),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.item.label,
                              maxLines: isExpert ? 1 : 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                                fontSize: 13.5,
                                height: 1.25,
                                color: labelColor,
                              ),
                            ),
                            if (showSubtitle) ...[
                              const SizedBox(height: 3),
                              Text(
                                widget.item.subtitle!,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontSize: 11.5,
                                  height: 1.25,
                                  fontWeight: widget.item.highlightSubtitle
                                      ? FontWeight.w600
                                      : null,
                                  color: subtitleColor,
                                ),
                              ),
                            ],
                            if (isExpert) ...[
                              const SizedBox(height: 2),
                              Text(
                                expertMeta,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  fontSize: 10,
                                  color: colors.onSurfaceVariant.withValues(
                                    alpha: 0.8,
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
              ),
              const SizedBox(width: 8),
              Padding(
                padding: EdgeInsets.only(top: cornerAction != null ? 14 : 0),
                child: Icon(
                  Icons.chevron_right_rounded,
                  size: 22,
                  color: chevronColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final card = MouseRegion(
      cursor: isMuted
          ? SystemMouseCursors.basic
          : SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        constraints: BoxConstraints.tightFor(
          width: 276,
          height: isLight ? 60 : (isExpert ? 92 : 82),
        ),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(18),
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [topColor, bottomColor],
          ),
          border: Border.all(color: borderColor, width: 1.15),
          boxShadow: isMuted
              ? const <BoxShadow>[]
              : [
                  BoxShadow(
                    color: colors.shadow.withValues(alpha: isDark ? 0.22 : 0.06),
                    blurRadius: _hovered ? 10 : 4,
                    offset: const Offset(0, 2),
                  ),
                ],
        ),
        child: cornerAction == null
            ? cardContent
            : Stack(
                children: [
                  Positioned.fill(child: cardContent),
                  Positioned(
                    top: 5,
                    right: 7,
                    child: _DesignLinkCornerActionPill(action: cornerAction),
                  ),
                ],
              ),
      ),
    );

    final tooltip = widget.item.tooltip;
    if (tooltip != null && tooltip.isNotEmpty) {
      return SpecForgeTooltip(
        title: widget.item.label,
        message: tooltip,
        icon: widget.item.icon,
        tone: widget.item.isComingSoon
            ? SpecForgeTooltipTone.neutral
            : SpecForgeTooltipTone.accent,
        child: card,
      );
    }
    return card;
  }
}

class _DesignLinkCornerActionPill extends StatelessWidget {
  const _DesignLinkCornerActionPill({required this.action});

  final DesignLinkCornerAction action;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;
    final enabled = action.isEnabled && action.onTap != null;
    final active = action.isActive;

    final bgColor = !enabled
        ? colors.surfaceContainerHighest.withValues(alpha: 0.45)
        : active
        ? colors.primaryContainer
        : (isDark
              ? colors.surfaceContainerHighest.withValues(alpha: 0.9)
              : colors.surfaceContainerHigh);
    final fgColor = !enabled
        ? colors.onSurface.withValues(alpha: 0.35)
        : active
        ? colors.onPrimaryContainer
        : colors.onSurfaceVariant;
    final borderColor = !enabled
        ? colors.outlineVariant.withValues(alpha: 0.4)
        : active
        ? colors.primary.withValues(alpha: 0.7)
        : colors.outlineVariant;

    final pill = Material(
      color: bgColor,
      shape: StadiumBorder(side: BorderSide(color: borderColor, width: 1)),
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        key: action.buttonKey,
        onTap: enabled ? action.onTap : null,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(action.icon, size: 11, color: fgColor),
              const SizedBox(width: 4),
              Text(
                action.label,
                style: theme.textTheme.labelSmall?.copyWith(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  height: 1.15,
                  color: fgColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );

    final tooltip = action.tooltip;
    if (tooltip != null && tooltip.isNotEmpty) {
      return Tooltip(message: tooltip, child: pill);
    }
    return pill;
  }
}

/// Bannière de citation affichée en tête des pages [DesignLinksView],
/// [SpecLinksView] et [BuildLinksView].
class DesignQuoteBanner extends StatelessWidget {
  /// Crée une bannière de citation avec son [quoteText], son [quoteAuthor]
  /// et une illustration optionnelle ([illustrationSvg] ou
  /// [illustrationAssetPath]).
  const DesignQuoteBanner({
    required this.quoteText,
    required this.quoteAuthor,
    this.illustrationSvg,
    this.illustrationAssetPath,
    this.illustrationKey,
    this.illustrationSemanticLabel,
    super.key,
  });

  /// Texte de la citation à afficher.
  final String quoteText;

  /// Auteur de la citation (préfixé automatiquement par `— `).
  final String quoteAuthor;

  /// Code SVG inline optionnel de l'illustration monochrome (recolorée avec
  /// `colorScheme.primary`). Privilégié sur [illustrationAssetPath].
  final String? illustrationSvg;

  /// Chemin d'asset optionnel de l'illustration affichée à côté de la citation.
  final String? illustrationAssetPath;

  /// Clé optionnelle appliquée au cadre de l'illustration.
  final Key? illustrationKey;

  /// Libellé sémantique optionnel décrivant l'illustration.
  final String? illustrationSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final inlineSvg = illustrationSvg;
    final assetPath = illustrationAssetPath;
    final hasInlineSvg = inlineSvg != null && inlineSvg.trim().isNotEmpty;
    final hasAsset = assetPath != null && assetPath.isNotEmpty;
    final hasIllustration = hasInlineSvg || hasAsset;

    Widget buildIllustration() {
      final tint = ColorFilter.mode(colors.primary, BlendMode.srcIn);
      if (hasInlineSvg) {
        return SvgPicture.string(
          inlineSvg,
          fit: BoxFit.contain,
          semanticsLabel: illustrationSemanticLabel,
          colorFilter: tint,
        );
      }
      if (assetPath!.toLowerCase().endsWith('.svg')) {
        return SvgPicture.asset(
          assetPath,
          fit: BoxFit.contain,
          semanticsLabel: illustrationSemanticLabel,
          colorFilter: tint,
          errorBuilder: (context, error, stackTrace) => Center(
            child: Icon(
              Icons.auto_awesome_outlined,
              size: 28,
              color: colors.primary,
            ),
          ),
        );
      }
      return Image.asset(
        assetPath,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.medium,
        semanticLabel: illustrationSemanticLabel,
        errorBuilder: (context, error, stackTrace) => ColoredBox(
          color: colors.primaryContainer.withValues(alpha: 0.45),
          child: Center(
            child: Icon(
              Icons.auto_awesome_outlined,
              size: 28,
              color: colors.primary,
            ),
          ),
        ),
      );
    }

    return Container(
      constraints: BoxConstraints(maxWidth: hasIllustration ? 880 : 780),
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(width: 4, color: colors.primary),
            Expanded(
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 14,
                ),
                child: Center(
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 12,
                    children: [
                      Icon(
                        Icons.format_quote_rounded,
                        size: 24,
                        color: colors.primary,
                      ),
                      Expanded(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          crossAxisAlignment: CrossAxisAlignment.start,
                          spacing: 4,
                          children: [
                            Text(
                              quoteText,
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontStyle: FontStyle.italic,
                                fontWeight: FontWeight.w500,
                                height: 1.4,
                                color: colors.onSurface,
                              ),
                            ),
                            Text(
                              '— $quoteAuthor',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600,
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
            ),
            if (hasIllustration)
              Padding(
                padding: const EdgeInsets.fromLTRB(0, 10, 12, 10),
                child: Center(
                  child: Container(
                    key: illustrationKey,
                    width: 96,
                    height: 96,
                    padding: const EdgeInsets.all(4),
                    clipBehavior: Clip.antiAlias,
                    decoration: BoxDecoration(
                      color: colors.primary.withValues(
                        alpha: theme.brightness == Brightness.dark
                            ? 0.10
                            : 0.05,
                      ),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colors.primary.withValues(
                          alpha: theme.brightness == Brightness.dark
                              ? 0.22
                              : 0.14,
                        ),
                      ),
                    ),
                    child: buildIllustration(),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _QuoteLandingPageLinkCard extends StatefulWidget {
  const _QuoteLandingPageLinkCard({
    required this.keyPrefix,
    required this.onOpenLandingPage,
  });

  final String keyPrefix;
  final VoidCallback onOpenLandingPage;

  @override
  State<_QuoteLandingPageLinkCard> createState() =>
      _QuoteLandingPageLinkCardState();
}

class _QuoteLandingPageLinkCardState extends State<_QuoteLandingPageLinkCard> {
  bool _hovered = false;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    return MouseRegion(
      cursor: SystemMouseCursors.click,
      onEnter: (_) => setState(() => _hovered = true),
      onExit: (_) => setState(() => _hovered = false),
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 140),
        width: 276,
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(14),
          gradient: LinearGradient(
            begin: Alignment.topLeft,
            end: Alignment.bottomRight,
            colors: [
              Color.lerp(
                colors.surfaceContainerLow,
                colors.primary,
                _hovered ? (isDark ? 0.18 : 0.11) : (isDark ? 0.10 : 0.05),
              )!,
              colors.surfaceContainerLow,
            ],
          ),
          border: Border.all(
            color: colors.primary.withValues(
              alpha: _hovered ? 0.65 : (isDark ? 0.34 : 0.24),
            ),
          ),
          boxShadow: [
            BoxShadow(
              color: colors.shadow.withValues(alpha: isDark ? 0.20 : 0.05),
              blurRadius: _hovered ? 10 : 4,
              offset: const Offset(0, 2),
            ),
          ],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: SpecForgeTooltip(
            title: 'SpecForge · Présentation produit',
            message:
                'Ouvrir la landing page Flutter présentant les atouts, le parcours 360° et l’architecture de SpecForge.',
            icon: Icons.auto_awesome_rounded,
            tone: SpecForgeTooltipTone.accent,
            child: InkWell(
              key: ValueKey('${widget.keyPrefix}-quote-landing-link'),
              onTap: widget.onOpenLandingPage,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.all(6),
                          decoration: BoxDecoration(
                            color: colors.primaryContainer,
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Icon(
                            Icons.auto_awesome_rounded,
                            size: 16,
                            color: colors.onPrimaryContainer,
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'PRÉSENTATION',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: colors.primary,
                              fontWeight: FontWeight.w700,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                        Icon(
                          Icons.arrow_forward_rounded,
                          size: 18,
                          color: colors.primary,
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Découvrir SpecForge',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'Atouts, parcours 360° & architecture',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

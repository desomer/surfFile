/// Modèles déclaratifs de configuration de visibilité par page et par profil
/// (`Rôle × Niveau métier`) dans `super_spec_forge` ([SpecForgeProfileKey],
/// [PageVisibilityNotion], [SpecForgePageVisibilityDescriptor],
/// [SpecForgePageVisibilityOverrides], [SpecWizardNotions],
/// [SpecForgePageVisibilityCatalog]).
library;

import 'package:flutter/foundation.dart' show immutable;

import 'qa/qa_forge_stage.dart';
import 'spec_forge_prism.dart';
import 'spec_forge_stage.dart';

/// Clé immuable identifiant un profil métier (`Rôle × Niveau métier`),
/// par exemple `Product · Intermédiaire` ou `Architect · Expert`.
@immutable
class SpecForgeProfileKey {
  /// Crée une clé de profil métier.
  const SpecForgeProfileKey({required this.role, required this.roleLevel});

  /// Construit la clé de profil correspondant à [prism].
  factory SpecForgeProfileKey.fromPrism(SpecForgePrism prism) =>
      SpecForgeProfileKey(role: prism.role, roleLevel: prism.roleLevel);

  /// Rôle métier (`Product`, `Architect`, `Dev`).
  final SpecForgeRole role;

  /// Niveau de maîtrise (`Intermédiaire`, `Expert`).
  final SpecForgeRoleLevel roleLevel;

  /// Identifiant stable utilisé en persistance (`product.intermediate`, etc.).
  String get id => '${role.id}.${roleLevel.id}';

  /// Libellé lisible du profil (`Product · Intermédiaire`, etc.).
  String get label => '${role.label} · ${roleLevel.label}';

  /// Liste ordonnée de tous les profils configurables.
  static const List<SpecForgeProfileKey> all = <SpecForgeProfileKey>[
    SpecForgeProfileKey(
      role: SpecForgeRole.product,
      roleLevel: SpecForgeRoleLevel.intermediate,
    ),
    SpecForgeProfileKey(
      role: SpecForgeRole.product,
      roleLevel: SpecForgeRoleLevel.expert,
    ),
    SpecForgeProfileKey(
      role: SpecForgeRole.architect,
      roleLevel: SpecForgeRoleLevel.intermediate,
    ),
    SpecForgeProfileKey(
      role: SpecForgeRole.architect,
      roleLevel: SpecForgeRoleLevel.expert,
    ),
    SpecForgeProfileKey(
      role: SpecForgeRole.dev,
      roleLevel: SpecForgeRoleLevel.intermediate,
    ),
    SpecForgeProfileKey(
      role: SpecForgeRole.dev,
      roleLevel: SpecForgeRoleLevel.expert,
    ),
  ];

  /// Parse une clé persistée (`<roleId>.<roleLevelId>`), ou `null` si invalide.
  static SpecForgeProfileKey? tryParse(String raw) {
    final parts = raw.trim().split('.');
    if (parts.length != 2) return null;
    final roleMatch = SpecForgeRole.values
        .where((r) => r.id == parts[0])
        .firstOrNull;
    final levelMatch = SpecForgeRoleLevel.values
        .where((l) => l.id == parts[1])
        .firstOrNull;
    if (roleMatch == null || levelMatch == null) return null;
    return SpecForgeProfileKey(role: roleMatch, roleLevel: levelMatch);
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecForgeProfileKey &&
          other.role == role &&
          other.roleLevel == roleLevel;

  @override
  int get hashCode => Object.hash(role, roleLevel);

  @override
  String toString() => 'SpecForgeProfileKey($id)';
}

/// Notion ou élément d'interface paramétrable au sein d'une page donnée.
@immutable
class PageVisibilityNotion {
  /// Crée une notion configurable pour un écran.
  const PageVisibilityNotion({
    required this.id,
    required this.label,
    required this.description,
    required this.group,
    this.defaultHiddenProfileIds = const <String>{},
  });

  /// Identifiant stable de la notion au sein de la page.
  final String id;

  /// Libellé affiché dans l'onglet « Configuration Page en cours ».
  final String label;

  /// Explication courte de ce que masque ou affiche cette notion.
  final String description;

  /// Nom du groupe visuel dans le panneau de configuration.
  final String group;

  /// Identifiants [SpecForgeProfileKey.id] pour lesquels cette notion est
  /// masquée par défaut (tous les autres profils la voient par défaut).
  final Set<String> defaultHiddenProfileIds;

  /// Retourne la visibilité par défaut pour [profile].
  bool defaultVisibleFor(SpecForgeProfileKey profile) =>
      !defaultHiddenProfileIds.contains(profile.id);
}

/// Descripteur déclaratif d'une page dont les notions sont paramétrables par profil.
@immutable
class SpecForgePageVisibilityDescriptor {
  /// Crée un descripteur de configuration de page.
  const SpecForgePageVisibilityDescriptor({
    required this.pageId,
    required this.title,
    required this.subtitle,
    required this.notions,
  });

  /// Identifiant stable de la page (utilisé en persistance).
  final String pageId;

  /// Nom affiché en en-tête de l'onglet « Configuration Page en cours ».
  final String title;

  /// Description courte de la page configurée.
  final String subtitle;

  /// Liste ordonnée des notions paramétrables de la page.
  final List<PageVisibilityNotion> notions;

  /// Recherche une notion par son [notionId], ou `null` si absente.
  PageVisibilityNotion? findNotion(String notionId) {
    for (final notion in notions) {
      if (notion.id == notionId) return notion;
    }
    return null;
  }

  /// Regroupe les notions dans leur ordre d'apparition par [PageVisibilityNotion.group].
  Map<String, List<PageVisibilityNotion>> get groupedNotions {
    final map = <String, List<PageVisibilityNotion>>{};
    for (final notion in notions) {
      map.putIfAbsent(notion.group, () => <PageVisibilityNotion>[]).add(notion);
    }
    return map;
  }
}

/// Surcharges utilisateur persistées de visibilité par page, profil et notion.
///
/// Structure interne : `pageId -> profileId -> notionId -> visible`.
/// Seules les valeurs qui diffèrent du défaut déclaré dans le descripteur sont
/// conservées, afin que la détection de personnalisation et la réinitialisation
/// restent exactes.
@immutable
class SpecForgePageVisibilityOverrides {
  /// Crée un ensemble immuable de surcharges.
  SpecForgePageVisibilityOverrides([
    Map<String, Map<String, Map<String, bool>>>? pages,
  ]) : pages = Map<String, Map<String, Map<String, bool>>>.unmodifiable({
         if (pages != null)
           for (final pageEntry in pages.entries)
             pageEntry.key: Map<String, Map<String, bool>>.unmodifiable({
               for (final profileEntry in pageEntry.value.entries)
                 profileEntry.key: Map<String, bool>.unmodifiable(
                   profileEntry.value,
                 ),
             }),
       });

  /// Ensemble vide (aucune surcharge, tous les défauts s'appliquent).
  static final SpecForgePageVisibilityOverrides empty =
      SpecForgePageVisibilityOverrides();

  /// Surcharges indexées par `pageId -> profileId -> notionId -> visible`.
  final Map<String, Map<String, Map<String, bool>>> pages;

  /// Retourne la surcharge explicite éventuelle, ou `null` si la valeur par défaut s'applique.
  bool? overrideFor(
    String pageId,
    SpecForgeProfileKey profile,
    String notionId,
  ) => pages[pageId]?[profile.id]?[notionId];

  /// Indique si [notionId] a été personnalisé pour [profile] sur [pageId].
  bool isOverridden(
    String pageId,
    SpecForgeProfileKey profile,
    String notionId,
  ) => overrideFor(pageId, profile, notionId) != null;

  /// Résout la visibilité effective de [notionId] pour [profile] sur [descriptor].
  bool isVisible(
    SpecForgePageVisibilityDescriptor descriptor,
    String notionId,
    SpecForgeProfileKey profile,
  ) {
    final explicit = overrideFor(descriptor.pageId, profile, notionId);
    if (explicit != null) return explicit;
    return descriptor.findNotion(notionId)?.defaultVisibleFor(profile) ?? true;
  }

  /// Indique si au moins une surcharge existe pour [profile] sur [pageId].
  bool hasOverridesForProfile(String pageId, SpecForgeProfileKey profile) {
    final profileMap = pages[pageId]?[profile.id];
    return profileMap != null && profileMap.isNotEmpty;
  }

  /// Indique si au moins une surcharge existe sur [pageId] (tous profils confondus).
  bool hasOverridesForPage(String pageId) {
    final pageMap = pages[pageId];
    if (pageMap == null || pageMap.isEmpty) return false;
    return pageMap.values.any((m) => m.isNotEmpty);
  }

  /// Retourne une copie mettant à jour la visibilité de [notionId] pour [profile].
  ///
  /// Si [visible] correspond au défaut du descripteur, l'entrée de surcharge
  /// est automatiquement nettoyée.
  SpecForgePageVisibilityOverrides withOverride({
    required SpecForgePageVisibilityDescriptor descriptor,
    required SpecForgeProfileKey profile,
    required String notionId,
    required bool visible,
  }) {
    final defaultVisible =
        descriptor.findNotion(notionId)?.defaultVisibleFor(profile) ?? true;
    final nextPages = _deepMutableCopy();
    final pageMap = nextPages.putIfAbsent(
      descriptor.pageId,
      () => <String, Map<String, bool>>{},
    );
    final profileMap = pageMap.putIfAbsent(
      profile.id,
      () => <String, bool>{},
    );
    if (visible == defaultVisible) {
      profileMap.remove(notionId);
      if (profileMap.isEmpty) pageMap.remove(profile.id);
      if (pageMap.isEmpty) nextPages.remove(descriptor.pageId);
    } else {
      profileMap[notionId] = visible;
    }
    return SpecForgePageVisibilityOverrides(nextPages);
  }

  /// Supprime toutes les surcharges de [profile] sur [pageId].
  SpecForgePageVisibilityOverrides resetProfile(
    String pageId,
    SpecForgeProfileKey profile,
  ) {
    if (!hasOverridesForProfile(pageId, profile)) return this;
    final nextPages = _deepMutableCopy();
    final pageMap = nextPages[pageId];
    pageMap?.remove(profile.id);
    if (pageMap != null && pageMap.isEmpty) {
      nextPages.remove(pageId);
    }
    return SpecForgePageVisibilityOverrides(nextPages);
  }

  /// Supprime toutes les surcharges de [pageId] pour l'ensemble des profils.
  SpecForgePageVisibilityOverrides resetPage(String pageId) {
    if (!hasOverridesForPage(pageId)) return this;
    final nextPages = _deepMutableCopy()..remove(pageId);
    return SpecForgePageVisibilityOverrides(nextPages);
  }

  Map<String, Map<String, Map<String, bool>>> _deepMutableCopy() => {
    for (final pageEntry in pages.entries)
      pageEntry.key: {
        for (final profileEntry in pageEntry.value.entries)
          profileEntry.key: Map<String, bool>.from(profileEntry.value),
      },
  };

  /// Sérialise les surcharges en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'pages': {
      for (final pageEntry in pages.entries)
        pageEntry.key: {
          for (final profileEntry in pageEntry.value.entries)
            profileEntry.key: Map<String, bool>.from(profileEntry.value),
        },
    },
  };

  /// Désérialise un [SpecForgePageVisibilityOverrides] depuis JSON.
  factory SpecForgePageVisibilityOverrides.fromJson(
    Map<String, Object?>? json,
  ) {
    if (json == null) return empty;
    final rawPages = json['pages'];
    if (rawPages is! Map) return empty;
    final parsedPages = <String, Map<String, Map<String, bool>>>{};
    for (final pageEntry in rawPages.entries) {
      final pageId = pageEntry.key?.toString().trim() ?? '';
      final rawProfiles = pageEntry.value;
      if (pageId.isEmpty || rawProfiles is! Map) continue;
      final parsedProfiles = <String, Map<String, bool>>{};
      for (final profileEntry in rawProfiles.entries) {
        final profileId = profileEntry.key?.toString().trim() ?? '';
        final rawNotions = profileEntry.value;
        if (profileId.isEmpty || rawNotions is! Map) continue;
        final parsedNotions = <String, bool>{};
        for (final notionEntry in rawNotions.entries) {
          final notionId = notionEntry.key?.toString().trim() ?? '';
          final val = notionEntry.value;
          if (notionId.isNotEmpty && val is bool) {
            parsedNotions[notionId] = val;
          }
        }
        if (parsedNotions.isNotEmpty) {
          parsedProfiles[profileId] = parsedNotions;
        }
      }
      if (parsedProfiles.isNotEmpty) {
        parsedPages[pageId] = parsedProfiles;
      }
    }
    return SpecForgePageVisibilityOverrides(parsedPages);
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! SpecForgePageVisibilityOverrides) return false;
    if (pages.length != other.pages.length) return false;
    for (final pageEntry in pages.entries) {
      final otherPage = other.pages[pageEntry.key];
      if (otherPage == null || otherPage.length != pageEntry.value.length) {
        return false;
      }
      for (final profileEntry in pageEntry.value.entries) {
        final otherProfile = otherPage[profileEntry.key];
        if (otherProfile == null ||
            otherProfile.length != profileEntry.value.length) {
          return false;
        }
        for (final notionEntry in profileEntry.value.entries) {
          if (otherProfile[notionEntry.key] != notionEntry.value) return false;
        }
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hashAll([
    for (final pageEntry in pages.entries)
      Object.hash(
        pageEntry.key,
        Object.hashAll([
          for (final profileEntry in pageEntry.value.entries)
            Object.hash(
              profileEntry.key,
              Object.hashAll([
                for (final notionEntry in profileEntry.value.entries)
                  Object.hash(notionEntry.key, notionEntry.value),
              ]),
            ),
        ]),
      ),
  ]);
}

/// Constantes des identifiants de notions configurables de la page
/// `Spec › Wizard de spécification`.
abstract final class SpecWizardNotions {
  /// Identifiant de la page `Spec › Wizard de spécification`.
  static const String pageId = 'spec_wizard';

  /// Étape 1 : Cadrage & Acteurs.
  static const String stageVision = 'stage.vision';

  /// Étape 2 : Cahier d'exigence.
  static const String stageSpecifications = 'stage.specifications';

  /// Étape 3 : Event Storming.
  static const String stageEventStorming = 'stage.eventStorming';

  /// Étape 4 : Recherche d'impact.
  static const String stageImpactAnalysis = 'stage.impactAnalysis';

  /// Étape 5 : Objets métiers.
  static const String stageBusinessObjects = 'stage.businessObjects';

  /// Étape 6 : Example Mapping.
  static const String stageExampleMapping = 'stage.exampleMapping';

  /// Étape 7 : Règles de gestion.
  static const String stageBusinessRules = 'stage.businessRules';

  /// Étape 8 : Revue & Export.
  static const String stageReviewExport = 'stage.reviewExport';

  /// Panneau Chat IA spécialisé à gauche du wizard.
  static const String aiChatPane = 'wizard.ai_chat_pane';

  /// Sous-titre (nom de l'agent IA) dans chaque tuile du stepper.
  static const String stepperAgentSubtitle = 'wizard.stepper_agent_subtitle';

  /// Badges de compteurs d'éléments sur les étapes du stepper.
  static const String stepperCounts = 'wizard.stepper_counts';

  /// Raccourci « Lexique » dans l'AppBar du wizard.
  static const String appbarLexicon = 'wizard.appbar_lexicon';

  /// Sélecteur « Initiatives & Features » dans l'AppBar du wizard.
  static const String appbarFeatureSwitcher = 'wizard.appbar_feature_switcher';

  /// Sections Contraintes & Hors périmètre dans l'atelier Cadrage.
  static const String visionConstraintsOutOfScope =
      'spec.vision_constraints_out_of_scope';

  /// Onglet Exigences non fonctionnelles (ENF) dans le Cahier d'exigence.
  static const String cdcNfrTab = 'spec.cdc_nfr_tab';

  /// Critères d'acceptation détaillés dans le Cahier d'exigence.
  static const String cdcAcceptanceCriteria = 'spec.cdc_acceptance_criteria';

  /// Onglet Repositories (JSON Schema & Seed) dans Objets métiers.
  static const String objectsRepositoriesTab = 'spec.objects_repositories_tab';

  /// Onglet DSL (source YAML) dans Objets métiers.
  static const String objectsDslTab = 'spec.objects_dsl_tab';

  /// Noms techniques, jauge 200 attributs et aperçu JSON Schema dans Objets métiers.
  static const String objectsTechnicalNamesSchema =
      'spec.objects_technical_names_schema';

  /// Clauses formelles (Quand / Si / Alors / Message) dans Règles de gestion.
  static const String rulesFormalClauses = 'spec.rules_formal_clauses';

  /// Onglets d'exports techniques (Event Storming .es.yaml, YAML, JSON complet) dans Revue & Export.
  static const String reviewTechnicalExports = 'spec.review_technical_exports';

  /// Action « Promouvoir vers Design » et export super_designer dans Revue & Export.
  static const String reviewPromoteToDesign = 'spec.review_promote_to_design';

  /// Retourne l'identifiant de notion associé à une étape [SpecForgeStage],
  /// ou `null` pour le lexique transverse hors stepper.
  static String? forStage(SpecForgeStage stage) => switch (stage) {
    SpecForgeStage.vision => stageVision,
    SpecForgeStage.specifications => stageSpecifications,
    SpecForgeStage.eventStorming => stageEventStorming,
    SpecForgeStage.impactAnalysis => stageImpactAnalysis,
    SpecForgeStage.businessObjects => stageBusinessObjects,
    SpecForgeStage.exampleMapping => stageExampleMapping,
    SpecForgeStage.businessRules => stageBusinessRules,
    SpecForgeStage.reviewExport => stageReviewExport,
    SpecForgeStage.lexicon => null,
  };
}

/// Constantes des identifiants de notions configurables de la page
/// `Spec › Initiatives & Features` (wizard 2 étapes : Brief → Initiatives & Features).
abstract final class InitiativesPageNotions {
  /// Identifiant de la page `Spec › Initiatives & Features`.
  static const String pageId = 'spec_initiatives';

  /// Étape 1 : Brief (import de documents & questions via Chat).
  static const String stepBrief = 'step.brief';

  /// Étape 2 : Initiatives & Features.
  static const String stepInitiatives = 'step.initiatives';

  /// Panneau Chat IA (Découpage Produit IA & questions de brief).
  static const String aiChatPane = 'portfolio.ai_chat_pane';

  /// Actions rapides IA dans l'étape Brief (poser des questions, générer le découpage).
  static const String briefQuickAiActions = 'portfolio.brief_quick_ai_actions';

  /// Bouton d'inspection du contexte IA dans le chat.
  static const String aiContextInspector = 'portfolio.ai_context_inspector';

  /// Raccourci « Lexique du projet » dans l'en-tête.
  static const String sharedLexiconButton = 'portfolio.shared_lexicon_btn';

  /// Raccourci « Revue & Audit projet » dans l'en-tête.
  static const String projectAuditButton = 'portfolio.project_audit_btn';

  /// Carte « Étapes de spécification » par feature (activation des étapes optionnelles).
  static const String specStagesCard = 'portfolio.spec_stages_card';

  /// Carte « Objets métiers & Partage inter-features ».
  static const String sharedObjectsCard = 'portfolio.shared_objects_card';

  /// Carte de lancement « Wizard BDD / Gherkin & TDD » sur la fiche feature.
  static const String wizardQaCard = 'portfolio.wizard_qa_card';

  /// Carte de lancement « Estimation de coût IT » sur la fiche feature.
  static const String wizardCostCard = 'portfolio.wizard_cost_card';

  /// Statistique compteur d'objets métiers (`obj`) par feature.
  static const String featureStatsObjects = 'portfolio.stats.objects';

  /// Statistique compteur de règles de gestion (`RG`) par feature.
  static const String featureStatsRules = 'portfolio.stats.rules';

  /// Statistique compteur d'écrans UX (`écr.`) par feature.
  static const String featureStatsScreens = 'portfolio.stats.screens';

  /// Statistique compteur de scénarios BDD / Gherkin (`BDD`) par feature.
  static const String featureStatsBdd = 'portfolio.stats.bdd';
}

/// Constantes des identifiants de notions configurables de la page
/// `Spec › Wizard BDD / Gherkin & TDD` (`qa_wizard`).
abstract final class QaWizardNotions {
  /// Identifiant de la page `Spec › Wizard BDD / Gherkin & TDD`.
  static const String pageId = 'qa_wizard';

  /// Étape 1 : Jeux d'essais (fixtures & cas aux limites).
  static const String stageTestFixtures = 'stage.testFixtures';

  /// Étape 2 : Features Gherkin BDD (`.feature`).
  static const String stageGherkinFeatures = 'stage.gherkinFeatures';

  /// Étape 3 : Suites TDD unitaires & contrats.
  static const String stageTddSuites = 'stage.tddSuites';

  /// Étape 4 : Couverture 360° & Export BDD/TDD.
  static const String stageQaReviewExport = 'stage.qaReviewExport';

  /// Panneau Chat IA spécialisé à gauche du wizard BDD/TDD.
  static const String aiChatPane = 'qa.ai_chat_pane';

  /// Sous-titre (nom de l'agent IA) dans chaque tuile du stepper QA.
  static const String stepperAgentSubtitle = 'qa.stepper_agent_subtitle';

  /// Badges de compteurs d'éléments sur les étapes du stepper QA.
  static const String stepperCounts = 'qa.stepper_counts';

  /// Raccourci « Lexique » dans l'AppBar du wizard BDD/TDD.
  static const String appbarLexicon = 'qa.appbar_lexicon';

  /// Sélecteur « Initiatives & Features » dans l'AppBar du wizard BDD/TDD.
  static const String appbarFeatureSwitcher = 'qa.appbar_feature_switcher';

  /// Carte « Payload JSON » détaillée dans l'atelier Jeux d'essais.
  static const String fixturesJsonPayload = 'qa.fixtures_json_payload';

  /// Onglet « Aperçu .feature » dans l'atelier Gherkin BDD.
  static const String gherkinCodePreviewTab = 'qa.gherkin_code_preview_tab';

  /// Onglet « Catalogue d'étapes » dans l'atelier Gherkin BDD.
  static const String gherkinStepCatalogTab = 'qa.gherkin_step_catalog_tab';

  /// Tags, traçabilité (EXF/UC/RG/JRN/SCR/FIX) et barre de couverture BDD.
  static const String gherkinTraceability = 'qa.gherkin_traceability';

  /// Onglets d'exports techniques (Prompt Agent TDD, .feature, Fixtures JSON) dans Couverture & Export.
  static const String reviewTechnicalExports = 'qa.review_technical_exports';

  /// Bouton « Estimation de coût IT » dans Couverture & Export.
  static const String reviewCostHandoff = 'qa.review_cost_handoff';

  /// Retourne l'identifiant de notion associé à une étape [QaForgeStage].
  static String forStage(QaForgeStage stage) => switch (stage) {
    QaForgeStage.testFixtures => stageTestFixtures,
    QaForgeStage.gherkinFeatures => stageGherkinFeatures,
    QaForgeStage.tddSuites => stageTddSuites,
    QaForgeStage.qaReviewExport => stageQaReviewExport,
  };
}

/// Constantes des identifiants de notions configurables de la page
/// `Design › Urbanisme & Cartographie SI` (`context_map_wizard`).
abstract final class ContextMapWizardNotions {
  /// Identifiant de la page `Design › Urbanisme & Cartographie SI`.
  static const String pageId = 'context_map_wizard';

  /// Étape 1 : Capability Map (Capabilities, Fonctions, Produits, Value Streams).
  static const String stageCapabilityMap = 'stage.capabilityMap';

  /// Étape 2 : Bounded Contexts (Owner Team, APIs, Events).
  static const String stageBoundedContexts = 'stage.boundedContexts';

  /// Étape 3 : Context Map DDD (Relations stratégiques & Dépendances).
  static const String stageContextMap = 'stage.contextMap';

  /// Étape 4 : Applicatifs ↔ Bounded Contexts.
  static const String stageApplications = 'stage.applications';

  /// Étape 5 : Modèle C4 (System Context L1, Container L2, Component L3).
  static const String stageC4Model = 'stage.c4Model';

  /// Panneau Chat IA spécialisé à gauche du wizard.
  static const String aiChatPane = 'cm.ai_chat_pane';

  /// Sous-titre (nom de l'agent IA) dans chaque tuile du stepper.
  static const String stepperAgentSubtitle = 'cm.stepper_agent_subtitle';

  /// Badges de compteurs d'éléments sur les étapes du stepper.
  static const String stepperCounts = 'cm.stepper_counts';

  /// Bouton « Plus de filtres » (filtres techniques avancés) dans la barre globale.
  static const String filterBarAdvanced = 'cm.filter_bar_advanced';

  /// Bouton « Context » d'inspection du prompt IA dans le chat.
  static const String aiContextInspector = 'cm.ai_context_inspector';

  /// Sous-vues « Business Functions & Produits » et « Value Streams & Processus ».
  static const String capabilitySubViews = 'cm.capability_sub_views';

  /// Sections « API exposées » et « Events publiés » dans Bounded Contexts.
  static const String bcApisAndEvents = 'cm.bc_apis_and_events';

  /// Section « Relations DDD & Dépendances » dans la fiche Bounded Context.
  static const String bcRelationsSummary = 'cm.bc_relations_summary';

  /// Section « Dépendances techniques & externes » dans Context Map.
  static const String contextMapDependencies = 'cm.context_map_dependencies';

  /// Niveau L3 · Component Diagram et ajout de composants L3 dans Modèle C4.
  static const String c4ComponentLevel = 'cm.c4_component_level';

  /// Liste détaillée des flux & interactions C4 dans Modèle C4.
  static const String c4RelationsList = 'cm.c4_relations_list';

  /// Codes techniques (slugs), identifiants et métadonnées d'architecture.
  static const String technicalCodesAndIds = 'cm.technical_codes_and_ids';

  /// Retourne l'identifiant de notion associé au nom d'une étape
  /// (`ContextMapWizardStage.name`), ou `null` si inconnu.
  static String? forStageName(String stageName) => switch (stageName) {
    'capabilityMap' => stageCapabilityMap,
    'boundedContexts' => stageBoundedContexts,
    'contextMap' => stageContextMap,
    'applications' => stageApplications,
    'c4Model' => stageC4Model,
    _ => null,
  };
}

/// Catalogue centralisé des pages configurables via l'onglet
/// « Configuration Page en cours » de la molette Paramètres.
abstract final class SpecForgePageVisibilityCatalog {
  static const String _productIntermediate = 'product.intermediate';
  static const String _productExpert = 'product.expert';
  static const String _architectIntermediate = 'architect.intermediate';

  /// Descripteur complet de la page `Spec › Wizard de spécification`.
  static const SpecForgePageVisibilityDescriptor specWizard =
      SpecForgePageVisibilityDescriptor(
        pageId: SpecWizardNotions.pageId,
        title: 'Spec › Wizard de spécification',
        subtitle:
            'Choisissez les étapes, panneaux et notions techniques visibles selon le profil métier (Product, Architect, Dev × Intermédiaire / Expert).',
        notions: <PageVisibilityNotion>[
          // --- Groupe 1 : Étapes du Wizard ---
          PageVisibilityNotion(
            id: SpecWizardNotions.stageVision,
            label: 'Étape Cadrage & Acteurs',
            description:
                'Vision produit, objectifs, personas, contraintes et hors périmètre',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageSpecifications,
            label: 'Étape Cahier d’exigence',
            description:
                'Modules, exigences fonctionnelles (EXF), capacités fonctionnelles et ENF',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageEventStorming,
            label: 'Étape Event Storming',
            description:
                'Événements domaine, commandes, agrégats, politiques et hotspots',
            group: 'Étapes du Wizard',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageImpactAnalysis,
            label: 'Étape Recherche d’impact',
            description:
                'Analyse d’impact sur les domaines, services, capacités et objets existants',
            group: 'Étapes du Wizard',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageBusinessObjects,
            label: 'Étape Objets métiers',
            description: 'Entités, attributs typés, relations et cycles de vie',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageExampleMapping,
            label: 'Étape Example Mapping',
            description:
                'Stories, règles, exemples concrets et questions ouvertes',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageBusinessRules,
            label: 'Étape Règles de gestion',
            description: 'Règles métier (RG-xxx), déclencheurs et conditions',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stageReviewExport,
            label: 'Étape Revue & Export',
            description:
                'Synthèse de cohérence, validation et exports Markdown / JSON / Designer',
            group: 'Étapes du Wizard',
          ),
          // --- Groupe 2 : Espace de travail & Assistant IA ---
          PageVisibilityNotion(
            id: SpecWizardNotions.aiChatPane,
            label: 'Panneau Chat IA spécialisé',
            description:
                'Volet conversationnel IA à gauche de l’atelier de l’étape active',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stepperAgentSubtitle,
            label: 'Nom de l’agent IA dans le stepper',
            description:
                'Sous-titre indiquant le persona d’agent (Business Analyst, Domain Modeler…)',
            group: 'Espace de travail & Assistant IA',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.stepperCounts,
            label: 'Badges de compteurs sur les étapes',
            description:
                'Pastilles numériques indiquant le nombre d’éléments produits par étape',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.appbarLexicon,
            label: 'Raccourci « Lexique » dans l’AppBar',
            description:
                'Bouton d’accès rapide au référentiel transverse Lexique du projet / évolution',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.appbarFeatureSwitcher,
            label: 'Sélecteur « Initiatives & Features » dans l’AppBar',
            description:
                'Menu déroulant permettant de basculer entre les features du projet / évolution',
            group: 'Espace de travail & Assistant IA',
          ),
          // --- Groupe 3 : Notions des ateliers Spec ---
          PageVisibilityNotion(
            id: SpecWizardNotions.visionConstraintsOutOfScope,
            label: 'Contraintes & Hors périmètre (Cadrage)',
            description:
                'Blocs Contraintes et Hors périmètre dans l’atelier Cadrage & Acteurs',
            group: 'Notions des ateliers Spec',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.cdcNfrTab,
            label: 'Onglet « Non fonctionnel (ENF) »',
            description:
                'Exigences de performance, sécurité, résilience et conformité dans le Cahier d’exigence',
            group: 'Notions des ateliers Spec',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.cdcAcceptanceCriteria,
            label: 'Critères d’acceptation détaillés (EXF)',
            description:
                'Liste complète des critères « ✓ … » sur chaque exigence fonctionnelle',
            group: 'Notions des ateliers Spec',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.objectsRepositoriesTab,
            label: 'Onglet « Repositories » (JSON Schema & Seed)',
            description:
                'Vue JSON Schema, données d’exemple et documentation HTML des objets métiers',
            group: 'Notions des ateliers Spec',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.objectsDslTab,
            label: 'Onglet « DSL » (source YAML)',
            description:
                'Éditeur de code YAML DSL dans l’atelier Objets métiers',
            group: 'Notions des ateliers Spec',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.objectsTechnicalNamesSchema,
            label: 'Noms techniques, types DSL, jauge 200 & JSON Schema',
            description:
                'Identifiants techniques (technicalName, alias), types détaillés dans l’arbre, règle des 200 attributs, extensions x-* et aperçu JSON Schema',
            group: 'Notions des ateliers Spec',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.rulesFormalClauses,
            label: 'Clauses formelles des règles (Quand / Si / Alors)',
            description:
                'Détail structuré Déclencheur / Condition / Effet / Message sur les règles de gestion',
            group: 'Notions des ateliers Spec',
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.reviewTechnicalExports,
            label: 'Exports techniques (Revue & Export)',
            description:
                'Onglets Event Storming (.es.yaml), YAML super_designer et JSON complet dans Revue & Export',
            group: 'Notions des ateliers Spec',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          PageVisibilityNotion(
            id: SpecWizardNotions.reviewPromoteToDesign,
            label: 'Promotion vers Design & app super_designer (Revue & Export)',
            description:
                'Bouton « Promouvoir vers Design » et génération d’application sandbox super_designer dans Revue & Export',
            group: 'Notions des ateliers Spec',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
        ],
      );

  /// Descripteur de la page `Spec › Initiatives & Features` (wizard Brief → Initiatives).
  static const SpecForgePageVisibilityDescriptor initiatives =
      SpecForgePageVisibilityDescriptor(
        pageId: InitiativesPageNotions.pageId,
        title: 'Spec · Initiatives & Features',
        subtitle:
            'Personnalisez les étapes du wizard (Brief, Initiatives & Features), l’assistant IA et les sections affichées selon le profil métier.',
        notions: <PageVisibilityNotion>[
          // --- Groupe 1 : Étapes du wizard ---
          PageVisibilityNotion(
            id: InitiativesPageNotions.stepBrief,
            label: 'Étape 1 · Brief',
            description:
                'Import de documents de brief, notes de contexte et questions de cadrage IA',
            group: 'Étapes du wizard',
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.stepInitiatives,
            label: 'Étape 2 · Initiatives & Features',
            description:
                'Arbre des initiatives et features, filtres, fiches détail et lancement des 4 Wizards',
            group: 'Étapes du wizard',
          ),
          // --- Groupe 2 : Assistant IA & Cadrage ---
          PageVisibilityNotion(
            id: InitiativesPageNotions.aiChatPane,
            label: 'Panneau Chat IA (Découpage & questions de brief)',
            description:
                'Volet latéral de conversation avec l’assistant IA de cadrage et découpage produit',
            group: 'Assistant IA & Cadrage',
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.briefQuickAiActions,
            label: 'Actions rapides IA dans l’étape Brief',
            description:
                'Boutons « Analyser le brief & poser des questions » et « Générer Initiatives & Features »',
            group: 'Assistant IA & Cadrage',
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.aiContextInspector,
            label: 'Inspecteur de contexte IA',
            description:
                'Bouton permettant d’afficher le prompt et les instructions envoyés au modèle IA',
            group: 'Assistant IA & Cadrage',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          // --- Groupe 3 : Sections Initiatives & Features ---
          PageVisibilityNotion(
            id: InitiativesPageNotions.sharedLexiconButton,
            label: 'Raccourci « Lexique du projet / évolution »',
            description:
                'Bouton d’accès direct au référentiel transverse Lexique dans l’en-tête',
            group: 'Sections Initiatives & Features',
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.projectAuditButton,
            label: 'Raccourci « Revue & Audit projet / évolution »',
            description:
                'Bouton d’accès direct à l’audit transversal du projet / évolution dans l’en-tête',
            group: 'Sections Initiatives & Features',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.specStagesCard,
            label: 'Carte « Étapes de spécification » par feature',
            description:
                'Activation/désactivation des étapes optionnelles (Event Storming, Impact, Example Mapping)',
            group: 'Sections Initiatives & Features',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.sharedObjectsCard,
            label: 'Carte « Objets métiers & Partage inter-features »',
            description:
                'Synthèse des objets partagés entre features et alertes de divergence',
            group: 'Sections Initiatives & Features',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.wizardQaCard,
            label: 'Carte « Wizard BDD / Gherkin & TDD »',
            description:
                'Accès au wizard jeux d’essais, scénarios Gherkin et suites TDD dans la fiche feature',
            group: 'Sections Initiatives & Features',
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.wizardCostCard,
            label: 'Carte « Estimation de coût IT »',
            description:
                'Accès au wizard de chiffrage PERT (j/h), Build/Run et TCO dans la fiche feature',
            group: 'Sections Initiatives & Features',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          // --- Groupe 4 : Statistiques par feature ---
          PageVisibilityNotion(
            id: InitiativesPageNotions.featureStatsObjects,
            label: 'Statistique Objets métiers (obj)',
            description:
                'Affiche le compteur d’objets métiers (obj) dans l’arbre des features et les synthèses',
            group: 'Statistiques par feature',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.featureStatsRules,
            label: 'Statistique Règles de gestion (RG)',
            description:
                'Affiche le compteur de règles de gestion (RG) dans l’arbre des features et les synthèses',
            group: 'Statistiques par feature',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.featureStatsScreens,
            label: 'Statistique Écrans UX (écr.)',
            description:
                'Affiche le compteur d’écrans UX (écr.) dans l’arbre des features et les synthèses',
            group: 'Statistiques par feature',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: InitiativesPageNotions.featureStatsBdd,
            label: 'Statistique Scénarios BDD (BDD)',
            description:
                'Affiche le compteur de scénarios BDD / Gherkin (BDD) dans l’arbre des features et les synthèses',
            group: 'Statistiques par feature',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
        ],
      );

  /// Descripteur complet de la page `Spec › Wizard BDD / Gherkin & TDD`.
  static const SpecForgePageVisibilityDescriptor qaWizard =
      SpecForgePageVisibilityDescriptor(
        pageId: QaWizardNotions.pageId,
        title: 'Spec › Wizard BDD / Gherkin & TDD',
        subtitle:
            'Choisissez les étapes, panneaux et notions techniques visibles sur le wizard BDD/TDD selon le profil métier (Product, Architect, Dev × Intermédiaire / Expert).',
        notions: <PageVisibilityNotion>[
          // --- Groupe 1 : Étapes du Wizard ---
          PageVisibilityNotion(
            id: QaWizardNotions.stageTestFixtures,
            label: 'Étape Jeux d’essais',
            description:
                'Jeux de données concrets, cas aux limites JSON Schema et cas d’erreur métier',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.stageGherkinFeatures,
            label: 'Étape Gherkin BDD',
            description:
                'Fonctionnalités exécutables (.feature), contexte, scénarios et tables Exemples',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.stageTddSuites,
            label: 'Étape Suites TDD',
            description:
                'Suites unitaires techniques Arrange / Act / Assert en progression Red → Green → Refactor',
            group: 'Étapes du Wizard',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.stageQaReviewExport,
            label: 'Étape Couverture & Export',
            description:
                'Audit de couverture 360° Métier+UX↔Tests et exports BDD/Gherkin & TDD',
            group: 'Étapes du Wizard',
          ),
          // --- Groupe 2 : Espace de travail & Assistant IA ---
          PageVisibilityNotion(
            id: QaWizardNotions.aiChatPane,
            label: 'Panneau Chat IA spécialisé',
            description:
                'Volet conversationnel IA à gauche de l’atelier BDD/TDD actif',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.stepperAgentSubtitle,
            label: 'Nom de l’agent IA dans le stepper',
            description:
                'Sous-titre indiquant le persona d’agent (Test Strategist, BDD Architect, TDD Engineer…)',
            group: 'Espace de travail & Assistant IA',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.stepperCounts,
            label: 'Badges de compteurs sur les étapes',
            description:
                'Pastilles numériques indiquant le nombre d’éléments produits par étape QA',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.appbarLexicon,
            label: 'Raccourci « Lexique » dans l’AppBar',
            description:
                'Bouton d’accès rapide au référentiel transverse Lexique du projet / évolution',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.appbarFeatureSwitcher,
            label: 'Sélecteur « Initiatives & Features » dans l’AppBar',
            description:
                'Menu déroulant permettant de basculer entre les features du projet / évolution',
            group: 'Espace de travail & Assistant IA',
          ),
          // --- Groupe 3 : Notions des ateliers BDD / TDD ---
          PageVisibilityNotion(
            id: QaWizardNotions.fixturesJsonPayload,
            label: 'Payload JSON détaillé (Jeux d’essais)',
            description:
                'Bloc de code JSON brut et édition directe du payload sur chaque fixture QA',
            group: 'Notions des ateliers BDD / TDD',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.gherkinCodePreviewTab,
            label: 'Onglet « Aperçu .feature » (Gherkin BDD)',
            description:
                'Prévisualisation brute du fichier Gherkin .feature généré dans l’atelier BDD',
            group: 'Notions des ateliers BDD / TDD',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.gherkinStepCatalogTab,
            label: 'Onglet « Catalogue d’étapes » (Gherkin BDD)',
            description:
                'Référentiel paramétré des phrases d’étapes réutilisables et extraction automatique',
            group: 'Notions des ateliers BDD / TDD',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.gherkinTraceability,
            label: 'Tags, traçabilité & couverture BDD (Gherkin BDD)',
            description:
                'Barre de couverture BDD, tags (@smoke…) et liens EXF / UC / RG / JRN / SCR / FIX',
            group: 'Notions des ateliers BDD / TDD',
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.reviewTechnicalExports,
            label: 'Exports techniques (Couverture & Export)',
            description:
                'Onglets Prompt Agent TDD, fichiers .feature et Fixtures JSON dans Couverture & Export',
            group: 'Notions des ateliers BDD / TDD',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          PageVisibilityNotion(
            id: QaWizardNotions.reviewCostHandoff,
            label: 'Raccourci « Estimation de coût IT » (Couverture & Export)',
            description:
                'Bouton permettant d’enchaîner directement vers le wizard d’estimation de coût IT',
            group: 'Notions des ateliers BDD / TDD',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
        ],
      );

  /// Descripteur complet de la page `Design › Urbanisme & Cartographie SI`.
  static const SpecForgePageVisibilityDescriptor contextMapWizard =
      SpecForgePageVisibilityDescriptor(
        pageId: ContextMapWizardNotions.pageId,
        title: 'Design › Urbanisme & Cartographie SI',
        subtitle:
            'Choisissez les étapes, panneaux et notions d’urbanisme visibles selon le profil métier (Product, Architect, Dev × Intermédiaire / Expert).',
        notions: <PageVisibilityNotion>[
          // --- Groupe 1 : Étapes du Wizard ---
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stageCapabilityMap,
            label: 'Étape Capability Map',
            description:
                'Business Capabilities L1/L2, Fonctions Métier, Produits, Value Streams et Processus',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stageBoundedContexts,
            label: 'Étape Bounded Contexts',
            description:
                'Découpage stratégique DDD, Owner Team, APIs exposées et Events publiés',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stageContextMap,
            label: 'Étape Context Map',
            description:
                'Relations DDD (OHS/PL, ACL, Customer-Supplier…) et dépendances inter-systèmes',
            group: 'Étapes du Wizard',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stageApplications,
            label: 'Étape Applicatifs',
            description:
                'Inventaire des applicatifs et rattachement aux Bounded Contexts',
            group: 'Étapes du Wizard',
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stageC4Model,
            label: 'Étape Modèle C4',
            description:
                'Diagrammes C4 System Context (L1), Container (L2) et Component (L3)',
            group: 'Étapes du Wizard',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
          // --- Groupe 2 : Espace de travail & Assistant IA ---
          PageVisibilityNotion(
            id: ContextMapWizardNotions.aiChatPane,
            label: 'Panneau Chat IA Architecte',
            description:
                'Volet conversationnel IA spécialisé à gauche de l’atelier d’urbanisme',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stepperAgentSubtitle,
            label: 'Nom de l’agent IA dans le stepper',
            description:
                'Sous-titre indiquant le persona d’architecte (Business Architect, DDD Strategist…)',
            group: 'Espace de travail & Assistant IA',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.stepperCounts,
            label: 'Badges de compteurs sur les étapes',
            description:
                'Pastilles numériques indiquant le nombre d’éléments par étape d’urbanisme',
            group: 'Espace de travail & Assistant IA',
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.filterBarAdvanced,
            label: 'Filtres avancés (« Plus de filtres »)',
            description:
                'Maturité, pattern DDD, mode d’échange, criticité, type applicatif, type C4 et non rattachés',
            group: 'Espace de travail & Assistant IA',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.aiContextInspector,
            label: 'Inspecteur de contexte IA',
            description:
                'Bouton permettant d’inspecter le prompt et le contexte envoyés à l’architecte IA',
            group: 'Espace de travail & Assistant IA',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          // --- Groupe 3 : Notions des ateliers Urbanisme & Cartographie SI ---
          PageVisibilityNotion(
            id: ContextMapWizardNotions.capabilitySubViews,
            label: 'Sous-vues Fonctions, Produits & Value Streams',
            description:
                'Onglets secondaires Business Functions & Produits et Value Streams & Processus dans Capability Map',
            group: 'Notions des ateliers Urbanisme',
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.bcApisAndEvents,
            label: 'APIs exposées & Events publiés (Bounded Contexts)',
            description:
                'Sections techniques des contrats API synchrones et événements publiés d’un Bounded Context',
            group: 'Notions des ateliers Urbanisme',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.bcRelationsSummary,
            label: 'Résumé Relations DDD & Dépendances (Bounded Contexts)',
            description:
                'Bloc récapitulatif des relations DDD et dépendances connectées dans la fiche Bounded Context',
            group: 'Notions des ateliers Urbanisme',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.contextMapDependencies,
            label: 'Dépendances techniques & externes (Context Map)',
            description:
                'Section des dépendances techniques et systèmes externes dans la vue Context Map',
            group: 'Notions des ateliers Urbanisme',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.c4ComponentLevel,
            label: 'Niveau L3 · Component Diagram (Modèle C4)',
            description:
                'Vue C4 Niveau 3 (composants internes par conteneur) et action d’ajout de composant L3',
            group: 'Notions des ateliers Urbanisme',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
              _architectIntermediate,
            },
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.c4RelationsList,
            label: 'Liste détaillée des flux C4 (Modèle C4)',
            description:
                'Tableau complet des flux synchrones et asynchrones entre acteurs, conteneurs et systèmes C4',
            group: 'Notions des ateliers Urbanisme',
            defaultHiddenProfileIds: <String>{_productIntermediate},
          ),
          PageVisibilityNotion(
            id: ContextMapWizardNotions.technicalCodesAndIds,
            label: 'Codes techniques & slugs d’architecture',
            description:
                'Slugs kebab-case (code capability, code BC, serviceCode) et identifiants techniques sur les cartes',
            group: 'Notions des ateliers Urbanisme',
            defaultHiddenProfileIds: <String>{
              _productIntermediate,
              _productExpert,
            },
          ),
        ],
      );

  /// Retourne le descripteur associé à [pageId], ou `null` si non enregistré.
  static SpecForgePageVisibilityDescriptor? descriptorFor(String pageId) =>
      switch (pageId) {
        SpecWizardNotions.pageId => specWizard,
        InitiativesPageNotions.pageId => initiatives,
        QaWizardNotions.pageId => qaWizard,
        ContextMapWizardNotions.pageId => contextMapWizard,
        _ => null,
      };
}

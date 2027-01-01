/// Modèles de ciblage uniforme d'un atelier SpecForge pour le Party Mode et
/// l'Advanced Elicitation ([SpecWorkshopKind], [WorkshopCollabTarget]).
library;

import 'package:flutter/foundation.dart';

import '../run/codebase_source_root.dart';
import '../spec_ai_context_snapshot.dart';

/// Famille d'atelier IA SpecForge supportant Party Mode et Advanced Elicitation.
enum SpecWorkshopKind {
  /// Étape Spec 1 : Cadrage & Acteurs.
  specVision('spec_vision', 'Cadrage & Acteurs', 'Spec'),

  /// Étape Spec 2 : Lexique métier.
  specLexicon('spec_lexicon', 'Lexique métier', 'Spec'),

  /// Étape Spec 3 : Cahier d'exigence.
  specSpecifications('spec_specifications', 'Cahier d’exigence', 'Spec'),

  /// Étape Spec 4 : Event Storming.
  specEventStorming('spec_event_storming', 'Event Storming', 'Spec'),

  /// Étape Spec 5 : Analyse d'impact.
  specImpactAnalysis('spec_impact_analysis', 'Recherche d’impact', 'Spec'),

  /// Étape Spec 6 : Objets métiers.
  specBusinessObjects('spec_business_objects', 'Objets métiers', 'Spec'),

  /// Étape Spec 7 : Example Mapping.
  specExampleMapping('spec_example_mapping', 'Example Mapping', 'Spec'),

  /// Étape Spec 8 : Règles de gestion.
  specBusinessRules('spec_business_rules', 'Règles de gestion', 'Spec'),

  /// Étape Spec 9 : Revue & Export.
  specReviewExport('spec_review_export', 'Revue & Export Spec', 'Spec'),

  /// Dialogue de règle de gestion détaillée (`RG-xxx`).
  businessRuleDetail('business_rule_detail', 'Règle de gestion détaillée', 'Spec'),

  /// Wizard UX & Parcours (4 étapes).
  ux('ux', 'UX & Parcours', 'UX'),

  /// Wizard QA BDD / Gherkin & TDD (4 étapes).
  qa('qa', 'QA BDD & TDD', 'QA'),

  /// Wizard Chiffrage FinOps & TCO (4 étapes).
  cost('cost', 'Chiffrage FinOps & TCO', 'FinOps'),

  /// Portfolio : Brief & découpage Initiatives / Features.
  portfolio('portfolio', 'Portfolio · Brief & Initiatives', 'Portfolio'),

  /// Audit Projet 360° Go / No-Go.
  projectAudit('project_audit', 'Audit Projet 360°', 'Audit'),

  /// Recherche de failles de conception.
  securityDesign('security_design', 'Sécurité by design', 'Sécurité'),

  /// Décisions d'architecture (ADR MADR).
  adr('adr', 'Décisions d’architecture (ADR)', 'Design'),

  /// Urbanisme SI : Capability Map, Context Map DDD & C4.
  contextMap('context_map', 'Context Map, Capabilities & C4', 'Design'),

  /// Gouvernance et découpage des domaines applicatifs du workspace.
  domainManagement('domain_management', 'Domaines applicatifs', 'Design'),

  /// Modèles & Contrats d'un domaine applicatif.
  domainModel('domain_model', 'Modèles & Contrats', 'Design'),

  /// Couche Domain (8 volets DDD / Hexagonal).
  domainLayer('domain_layer', 'Couche Domain', 'Design'),

  /// Cas d'usage CQRS & Sagas / Compensations.
  useCaseOrchestration('usecase_orchestration', 'Cas d’usage & Sagas', 'Design'),

  /// Points d'entrée entrants (OpenAPI / AsyncAPI).
  inboundEndpoints('inbound_endpoints', 'Points d’entrée entrants', 'Design'),

  /// Mapping sortant & Anti-Corruption Layer (ACL).
  outboundMappings('outbound_mappings', 'Mapping sortant & ACL', 'Design'),

  /// Catalogue des Value Objects.
  valueObjects('value_objects', 'Value Objects', 'Design'),

  /// Conception Frontend (Design System, Écrans, Navigation & Guards).
  frontendDesign('frontend_design', 'Conception Frontend', 'Design'),

  /// Systèmes, applicatifs & services.
  systemsServices('systems_services', 'Applicatifs & Services', 'Design'),

  /// Capacités système.
  systemCapabilities('system_capabilities', 'Capacités système', 'Design'),

  /// Glossaire d'entreprise.
  glossary('glossary', 'Glossaire d’entreprise', 'Gouvernance'),

  /// Gouvernance du glossaire.
  glossaryGovernance('glossary_governance', 'Gouvernance du glossaire', 'Gouvernance'),

  /// Backlog des demandes Run & Build.
  runRequests('run_requests', 'Backlog Run & Build', 'Run'),

  /// Tâches récurrentes Run & SRE.
  runTasks('run_tasks', 'Tâches récurrentes Run', 'Run'),

  /// Wizard de découpage en User Stories.
  userStorySlicing('user_story_slicing', 'Découpage User Stories', 'Build'),

  /// Questions transverses sur le projet (lecture seule).
  globalQuestion('global_question', 'Questions transverses', 'Projet'),

  /// Recherche transversale multi-projets (lecture seule).
  projectSearch('project_search', 'Recherche multi-projets', 'Workspace');

  /// Construit une catégorie d'atelier.
  const SpecWorkshopKind(this.id, this.label, this.domainTag);

  /// Identifiant stable persisté en JSON.
  final String id;

  /// Libellé français affiché dans les titres et badges.
  final String label;

  /// Famille courte (`Spec`, `UX`, `QA`, `Design`, `Run`, …).
  final String domainTag;

  /// Désérialise depuis JSON avec repli sûr sur [specSpecifications].
  static SpecWorkshopKind fromId(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      final norm = raw.trim().toLowerCase();
      for (final value in values) {
        if (value.id == norm || value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    return SpecWorkshopKind.specSpecifications;
  }

  /// Liste ordonnée des identifiants de personas (`ThreeAmigosCatalog`)
  /// présélectionnés par défaut pour cet atelier en Party Mode.
  List<String> get recommendedParticipantIds => switch (this) {
    SpecWorkshopKind.specVision ||
    SpecWorkshopKind.portfolio => const <String>['po', 'business', 'architect'],
    SpecWorkshopKind.specLexicon ||
    SpecWorkshopKind.glossary ||
    SpecWorkshopKind.glossaryGovernance => const <String>['business', 'po', 'architect'],
    SpecWorkshopKind.specSpecifications ||
    SpecWorkshopKind.specExampleMapping ||
    SpecWorkshopKind.specBusinessRules ||
    SpecWorkshopKind.businessRuleDetail => const <String>['po', 'qa', 'dev'],
    SpecWorkshopKind.specEventStorming ||
    SpecWorkshopKind.specImpactAnalysis ||
    SpecWorkshopKind.specBusinessObjects => const <String>['architect', 'po', 'dev'],
    SpecWorkshopKind.specReviewExport ||
    SpecWorkshopKind.projectAudit => const <String>['architect', 'qa', 'security', 'po'],
    SpecWorkshopKind.securityDesign => const <String>['security', 'architect', 'sre', 'dev'],
    SpecWorkshopKind.ux ||
    SpecWorkshopKind.frontendDesign => const <String>['ux', 'po', 'qa'],
    SpecWorkshopKind.qa => const <String>['qa', 'dev', 'security'],
    SpecWorkshopKind.cost => const <String>['po', 'architect', 'sre', 'business'],
    SpecWorkshopKind.adr ||
    SpecWorkshopKind.contextMap ||
    SpecWorkshopKind.domainManagement ||
    SpecWorkshopKind.systemsServices ||
    SpecWorkshopKind.systemCapabilities => const <String>['architect', 'dev', 'security', 'sre'],
    SpecWorkshopKind.domainModel ||
    SpecWorkshopKind.domainLayer ||
    SpecWorkshopKind.valueObjects => const <String>['architect', 'dev', 'qa'],
    SpecWorkshopKind.useCaseOrchestration ||
    SpecWorkshopKind.inboundEndpoints ||
    SpecWorkshopKind.outboundMappings => const <String>['architect', 'dev', 'security', 'qa'],
    SpecWorkshopKind.runRequests ||
    SpecWorkshopKind.userStorySlicing => const <String>['po', 'dev', 'qa'],
    SpecWorkshopKind.runTasks => const <String>['sre', 'dev', 'security'],
    SpecWorkshopKind.globalQuestion ||
    SpecWorkshopKind.projectSearch => const <String>['architect', 'po', 'qa'],
  };
}

/// Descripteur d'un atelier cible sur lequel exécuter un Party Mode ou une
/// séance d'Advanced Elicitation.
@immutable
class WorkshopCollabTarget {
  /// Crée une cible collaborative pour un atelier SpecForge.
  WorkshopCollabTarget({
    required this.scopeKey,
    required this.workshopKind,
    required this.title,
    this.subtitle = '',
    this.supportsNativeApply = true,
    required this.contextInspectionBuilder,
    this.onApplyToNativeAgent,
    this.codebaseRootsResolver,
    List<String>? recommendedParticipantIds,
    List<String>? recommendedLensIds,
  }) : recommendedParticipantIds = List<String>.unmodifiable(
         recommendedParticipantIds ?? workshopKind.recommendedParticipantIds,
       ),
       recommendedLensIds = recommendedLensIds == null
           ? null
           : List<String>.unmodifiable(recommendedLensIds);

  /// Clé stable identifiant l'atelier / l'artefact (utilisée pour l'index `.local/`).
  final String scopeKey;

  /// Nature de l'atelier (conditionne les presets de personas et de lentilles).
  final SpecWorkshopKind workshopKind;

  /// Titre lisible affiché dans l'en-tête du dialogue collaboratif.
  final String title;

  /// Sous-titre contextuel optionnel (ex. projet, feature, domaine ou artefact focalisé).
  final String subtitle;

  /// Vrai si cet atelier supporte l'application sélective via son agent natif.
  final bool supportsNativeApply;

  /// Construit à la demande le contexte IA complet de l'atelier via `inspect*AiContext()`.
  final SpecAiContextInspection? Function() contextInspectionBuilder;

  /// Callback de handoff envoyant le prompt consolidé à l'agent natif de l'atelier.
  final Future<void> Function(String consolidatedPrompt)? onApplyToNativeAgent;

  /// Résout les éventuels dossiers codebase locaux pertinents pour cet atelier.
  final List<CodebaseSourceRoot> Function()? codebaseRootsResolver;

  /// Personas présélectionnés pour le Party Mode.
  final List<String> recommendedParticipantIds;

  /// Lentilles recommandées personnalisées (si `null`, calculées depuis `ElicitationCatalog`).
  final List<String>? recommendedLensIds;

  /// Indique si le handoff applicatif peut réellement être déclenché.
  bool get canApplyToNativeAgent =>
      supportsNativeApply && onApplyToNativeAgent != null;
}

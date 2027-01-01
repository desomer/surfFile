part of '../spec_app_tools.dart';

/// Résumé concis du résultat [result] de l'outil [call], affiché dans le chat.
String _summarizeToolResult(VibeToolCall call, VibeToolResult result) {
  final data = result.data;
  if (result.isError) {
    final err = data['error'];
    return err is String && err.trim().isNotEmpty ? err.trim() : 'Erreur';
  }
  switch (call.name) {
    case 'get_lexicon_and_synonyms':
      return '${data['termCount'] ?? 0} terme(s) lu(s)';
    case 'get_requirements_summary':
      return '${data['functionalRequirementCount'] ?? 0} EXF, ${data['useCaseCount'] ?? 0} capacité(s) fonctionnelle(s)';
    case 'get_event_storming':
      return '${data['documentCount'] ?? 0} contexte(s), ${data['totalStepCount'] ?? 0} étape(s), ${data['openHotspotCount'] ?? 0} hotspot(s) ouvert(s)';
    case 'get_impact_analysis':
      return '${data['findingCount'] ?? 0} impact(s), ${data['similarityCount'] ?? 0} similitude(s)';
    case 'inspect_business_object':
      if (data['object'] is Map) {
        final obj = data['object'] as Map;
        return '${obj['technicalName']} (${data['totalAttributeCount'] ?? 0}/200 attr.)';
      }
      return '${data['objectCount'] ?? 0} objet(s) métier(s)';
    case 'list_sibling_features_business_objects':
      return '${data['objectCount'] ?? 0} objet(s) métier trouvé(s) dans les features sœurs';
    case 'list_design_domain_models':
      final modelCount = data['modelCount'] ?? 0;
      final domainCount =
          data['matchedDomainCount'] ?? data['activeDomainCount'] ?? 0;
      final domainSuffix = domainCount is num && domainCount > 1
          ? 'domaines'
          : 'domaine';
      return '$modelCount modèle(s) Design trouvé(s) dans $domainCount $domainSuffix';
    case 'list_domain_systems_and_capabilities':
      final sysCount = data['systemCount'] ?? 0;
      final capCount = data['capabilityCount'] ?? 0;
      final subCount = data['subCapabilityCount'] ?? 0;
      final domCount = data['domainCount'] ?? 0;
      return '$sysCount système(s), $capCount cap. ($subCount sous-cap.) dans $domCount domaine(s)';
    case 'inspect_system_capabilities':
      if (data['system'] is Map) {
        final sys = data['system'] as Map;
        return '${sys['name'] ?? sys['serviceCode'] ?? 'Système'} (${data['capabilityCount'] ?? 0} cap., ${data['subCapabilityCount'] ?? 0} sous-cap.)';
      }
      return '${data['capabilityCount'] ?? 0} capability(ies)';
    case 'get_example_mapping':
      return '${data['storyCount'] ?? 0} story(ies), ${data['exampleCount'] ?? 0} exemple(s), ${data['openQuestionCount'] ?? 0} question(s) ouverte(s)';
    case 'get_business_rules':
      return '${data['ruleCount'] ?? 0} règle(s) RG';
    case 'get_debug_entries':
      return '${data['returnedCount'] ?? 0} entrée(s) debug';
    case 'run_coherence_audit':
      return '${data['issueCount'] ?? 0} point(s) (${data['errorCount'] ?? 0} erreur(s))';
    case 'validate_yaml_light_schema':
      return data['valid'] == true
          ? 'YAML valide (${data['objectCount'] ?? 0} objet(s))'
          : 'YAML invalide';
    case 'extract_array_to_business_object':
      return 'Extrait vers ${data['technicalName'] ?? 'objet dédié'}';
    case 'focus_stage_or_object':
      if (data['focusedAttribute'] is String) {
        return 'Sélection : ${data['focusedAttribute']}';
      }
      return 'Focus sur ${data['stage'] ?? 'étape'}';
    case 'filter_business_objects':
      final q = (data['query'] as String?) ?? '';
      if (q.isEmpty) return 'Filtre réinitialisé';
      return 'Filtre "$q" (${data['matchingObjectCount'] ?? 0} obj.)';
    case 'get_ux_overview':
      return '${data['journeyCount'] ?? 0} parcours, ${data['routeCount'] ?? 0} route(s), ${data['screenCount'] ?? 0} écran(s)';
    case 'inspect_ux_screen':
      if (data['screen'] is Map) {
        final scr = data['screen'] as Map;
        return 'Écran ${scr['code'] ?? ''} — ${scr['name'] ?? ''}'.trim();
      }
      if (data['journey'] is Map) {
        final jrn = data['journey'] as Map;
        return 'Parcours ${jrn['code'] ?? ''} — ${jrn['name'] ?? ''}'.trim();
      }
      return '${data['screenCount'] ?? 0} écran(s), ${data['journeyCount'] ?? 0} parcours';
    case 'run_ux_coherence_audit':
      return '${data['issueCount'] ?? 0} point(s) UX (${data['errorCount'] ?? 0} erreur(s))';
    case 'focus_ux_item':
      if (data['focusedScreenId'] is String) {
        final z = data['focusedZone'];
        return z is String
            ? 'Focus écran ${data['focusedScreenId']} ($z)'
            : 'Focus écran ${data['focusedScreenId']}';
      }
      if (data['focusedRouteId'] is String) {
        return 'Focus route ${data['focusedRouteId']}';
      }
      if (data['focusedJourneyId'] is String) {
        return 'Focus parcours ${data['focusedJourneyId']}';
      }
      return 'Focus UX ${data['stage'] ?? 'atelier'}';
    case 'get_qa_overview':
      return '${data['fixtureCount'] ?? 0} fixture(s), ${data['featureCount'] ?? 0} feature(s) (${data['scenarioCount'] ?? 0} scén.), ${data['tddSuiteCount'] ?? 0} suite(s) TDD';
    case 'inspect_qa_artifact':
      if (data['fixture'] is Map) {
        final fix = data['fixture'] as Map;
        return 'Fixture ${fix['code'] ?? ''} — ${fix['name'] ?? ''}'.trim();
      }
      if (data['scenario'] is Map) {
        final sc = data['scenario'] as Map;
        return 'Scénario ${sc['code'] ?? ''} — ${sc['title'] ?? ''}'.trim();
      }
      if (data['feature'] is Map) {
        final feat = data['feature'] as Map;
        return 'Feature ${feat['code'] ?? ''} — ${feat['title'] ?? ''}'.trim();
      }
      if (data['tddSuite'] is Map) {
        final suite = data['tddSuite'] as Map;
        return 'Suite ${suite['code'] ?? ''} — ${suite['name'] ?? ''}'.trim();
      }
      return '${data['fixtureCount'] ?? 0} fixture(s), ${data['featureCount'] ?? 0} feature(s), ${data['tddSuiteCount'] ?? 0} suite(s) TDD';
    case 'run_qa_coherence_audit':
      return '${data['issueCount'] ?? 0} point(s) QA (${data['errorCount'] ?? 0} erreur(s))';
    case 'focus_qa_item':
      if (data['focusedTddSuiteId'] is String) {
        return 'Focus suite TDD ${data['focusedTddSuiteId']}';
      }
      if (data['focusedScenarioId'] is String) {
        return 'Focus scénario ${data['focusedScenarioId']}';
      }
      if (data['focusedFeatureId'] is String) {
        return 'Focus feature ${data['focusedFeatureId']}';
      }
      if (data['focusedFixtureId'] is String) {
        return 'Focus fixture ${data['focusedFixtureId']}';
      }
      return 'Focus QA ${data['stage'] ?? 'atelier'}';
    case 'get_cost_overview':
      return '${data['wbsItemCount'] ?? 0} lot(s) WBS, ${data['runItemCount'] ?? 0} poste(s) Run, ${data['riskItemCount'] ?? 0} risque(s)';
    case 'inspect_cost_item':
      if (data['wbsItem'] is Map) {
        final wbs = data['wbsItem'] as Map;
        return 'Lot ${wbs['code'] ?? ''} — ${wbs['title'] ?? ''}'.trim();
      }
      if (data['runItem'] is Map) {
        final run = data['runItem'] as Map;
        return 'Poste ${run['code'] ?? ''} — ${run['name'] ?? ''}'.trim();
      }
      if (data['riskItem'] is Map) {
        final rsk = data['riskItem'] as Map;
        return 'Risque ${rsk['code'] ?? ''} — ${rsk['title'] ?? ''}'.trim();
      }
      if (data['profile'] is Map) {
        final prf = data['profile'] as Map;
        return 'Profil ${prf['code'] ?? ''} — ${prf['name'] ?? ''}'.trim();
      }
      return '${data['wbsItemCount'] ?? 0} WBS, ${data['runItemCount'] ?? 0} Run, ${data['riskItemCount'] ?? 0} risque(s)';
    case 'run_cost_coherence_audit':
      return '${data['issueCount'] ?? 0} point(s) FinOps (${data['errorCount'] ?? 0} erreur(s))';
    case 'seed_cost_from_project':
      final prefix = data['dryRun'] == true ? 'Aperçu amorçage' : 'Amorçage';
      return '$prefix : +${data['addedWbsCount'] ?? 0} WBS, +${data['addedRunCount'] ?? 0} Run, +${data['addedRiskCount'] ?? 0} risque(s)';
    case 'simulate_cost_scenario':
      final deltas = data['deltas'];
      if (deltas is Map && deltas['tco3Years'] is Map) {
        final tco3 = deltas['tco3Years'] as Map;
        final pct = tco3['deltaPct'];
        return 'Simulation TCO 3 ans : ${pct is num && pct >= 0 ? '+' : ''}${pct ?? 0} %';
      }
      return 'Simulation FinOps calculée';
    case 'get_enterprise_rate_card':
      final cmp = data['projectComparison'];
      if (cmp is Map && cmp['hasDivergence'] == true) {
        return 'Grille entreprise lue (écarts détectés avec le projet)';
      }
      return 'Grille tarifaire d’entreprise lue';
    case 'focus_cost_item':
      if (data['focusedWbsItemId'] is String) {
        return 'Focus lot WBS ${data['focusedWbsItemId']}';
      }
      if (data['focusedRunItemId'] is String) {
        return 'Focus poste Run ${data['focusedRunItemId']}';
      }
      if (data['focusedRiskItemId'] is String) {
        return 'Focus risque ${data['focusedRiskItemId']}';
      }
      if (data['focusedProfileId'] is String) {
        return 'Focus profil ${data['focusedProfileId']}';
      }
      return 'Focus Coûts ${data['stage'] ?? 'atelier'}';
    case 'inspect_adr':
      if (data['adr'] is Map) {
        final adr = data['adr'] as Map;
        return '${adr['code'] ?? ''} — ${adr['title'] ?? ''}'.trim();
      }
      return '${data['recordCount'] ?? 0} ADR lu(s)';
    case 'focus_adr':
      if (data['focusedAdrCode'] is String) {
        return 'Focus ${data['focusedAdrCode']} — ${data['focusedAdrTitle'] ?? ''}'
            .trim();
      }
      return 'Focus scope ADR (${data['activeScopeFilter'] ?? 'atelier'})';
    case 'list_workspace_projects':
      return '${data['matchedCount'] ?? 0} projet(s) sur ${data['totalCount'] ?? 0}';
    case 'search_across_projects':
      return '${data['matchedProjectCount'] ?? 0} projet(s), ${data['totalHitCount'] ?? 0} correspondance(s)';
    case 'semantic_search_workspace':
      final modeLabel = data['usedVectors'] == true ? 'Hybride' : 'FTS5';
      return '${data['hitCount'] ?? 0} résultat(s) ($modeLabel, ${data['durationMs'] ?? 0} ms)';
    case 'find_similar_workspace_items':
      return '${data['hitCount'] ?? 0} artefact(s) similaire(s)';
    case 'inspect_workspace_project':
      if (data['project'] is Map) {
        final proj = data['project'] as Map;
        return '${proj['name'] ?? proj['id'] ?? 'Projet'} (${proj['objectCount'] ?? 0} obj., ${proj['ruleCount'] ?? 0} RG)';
      }
      return 'Projet inspecté';
    case 'apply_project_search_filters':
      final resetPrefix = data['reset'] == true
          ? 'Filtres réinitialisés · '
          : '';
      return '$resetPrefix${data['visibleCount'] ?? 0} projet(s) affiché(s)';
    case 'open_workspace_project':
      return 'Ouverture de « ${data['projectName'] ?? ''} » (${data['destinationLabel'] ?? 'Spec'})';
    case 'rename_workspace_project':
      return data['unchanged'] == true
          ? 'Nom inchangé (« ${data['newName'] ?? ''} »)'
          : 'Renommé : « ${data['previousName'] ?? ''} » → « ${data['newName'] ?? ''} »';
    case 'list_business_capabilities':
      return '${data['matchedCount'] ?? 0} Business Capability(s) (${data['l1Count'] ?? 0} L1, ${data['l2Count'] ?? 0} L2)';
    case 'get_context_map_overview':
      if (data['counts'] is Map) {
        final c = data['counts'] as Map;
        return '${c['boundedContexts'] ?? 0} BC, ${c['relations'] ?? 0} relation(s), ${c['dependencies'] ?? 0} dépendance(s)';
      }
      return 'Context Map lu';
    case 'inspect_bounded_context':
      if (data['boundedContext'] is Map) {
        final bc = data['boundedContext'] as Map;
        return '${bc['name'] ?? bc['code'] ?? 'BC'} (${bc['strategicType'] ?? ''})';
      }
      return 'Bounded Context inspecté';
    case 'get_c4_architecture':
      return '${data['actorsCount'] ?? 0} acteur(s), ${data['containersCount'] ?? 0} conteneur(s), ${data['relationsCount'] ?? 0} flux C4';
    case 'get_interactive_plan_graph':
      final vs = data['viewState'] is Map ? data['viewState'] as Map : null;
      final sum = data['summary'] is Map ? data['summary'] as Map : null;
      final mode = vs?['groupingModeLabel'] ?? 'Plan';
      final depth = vs?['zoomDepth'] ?? 'L1';
      final nodes = sum?['returnedNodesCount'] ?? 0;
      final edges = sum?['visibleEdgesCount'] ?? 0;
      return '$mode ($depth) · $nodes nœud(s), $edges liaison(s)';
    case 'sync_context_map_from_catalog':
      final prefix = data['dryRun'] == true ? '[Aperçu] ' : '';
      return '$prefix${data['summary'] ?? 'Synchronisé'}';
    case 'run_context_map_coherence_audit':
      return '${data['totalIssues'] ?? 0} constat(s) (${data['errorCount'] ?? 0} err., ${data['warningCount'] ?? 0} avert.)';
    case 'focus_context_map_item':
      return 'Focus Context Map (${data['stage'] ?? 'filtres mis à jour'})';
    case 'list_run_tasks':
      return '${data['matchedCount'] ?? 0} tâche(s) Run sur ${data['totalCount'] ?? 0}';
    case 'inspect_run_task':
      if (data['task'] is Map) {
        final t = data['task'] as Map;
        return '${t['code'] ?? ''} ${t['title'] ?? 'Tâche Run'}'.trim();
      }
      return 'Tâche Run inspectée';
    case 'list_run_requests':
      return '${data['matchedCount'] ?? 0} demande(s) Run sur ${data['totalCount'] ?? 0}';
    case 'inspect_run_request':
      if (data['request'] is Map) {
        final r = data['request'] as Map;
        return '${r['code'] ?? ''} ${r['title'] ?? 'Demande Run'}'.trim();
      }
      return 'Demande Run inspectée';
    case 'list_value_objects':
      return '${data['matchedCount'] ?? 0} Value Object(s)';
    case 'inspect_domain_layer':
      if (data['technicalName'] != null) {
        return 'Domain Layer ${data['technicalName']}';
      }
      return '${data['count'] ?? 0} modèle(s) avec Couche Domain';
    case 'list_design_use_cases':
      return '${data['useCasesCount'] ?? 0} Use Case(s), ${data['sagasCount'] ?? 0} Saga(s)';
    case 'list_design_endpoints':
      return '${data['count'] ?? 0} point(s) d’entrée';
    case 'list_design_outbound_mappings':
      return '${data['count'] ?? 0} appel(s) sortant(s)';
    case 'get_frontend_design_overview':
      return '${data['domainsCount'] ?? 0} domaine(s) Frontend';
    case 'run_frontend_navigation_audit':
      return '${data['totalIssues'] ?? 0} diagnostic(s) navigation (${data['errorCount'] ?? 0} err.)';
    case 'list_tech_stacks_and_environments':
      return '${data['techStacksCount'] ?? 0} stack(s), ${data['environmentsCount'] ?? 0} environnement(s)';
    case 'inspect_domain_contracts_catalog':
      return '${data['matchedCount'] ?? 0}/${data['totalContracts'] ?? 0} contrat(s) inspecté(s)';
    case 'update_domain_contract_states':
      return '${data['updatedCount'] ?? 0} état(s) de contrat mis à jour';
    case 'audit_domain_contracts_catalog':
      return 'Audit catalogue : ${data['issueCount'] ?? 0} point(s) sur ${data['totalContracts'] ?? 0} contrat(s)';
    case 'get_company_glossary':
      return '${data['matchedTermsCount'] ?? 0}/${data['totalTermsCount'] ?? 0} terme(s) glossaire';
    case 'get_modeling_preferences_and_rules':
      return '${data['matchedRulesCount'] ?? 0}/${data['totalRulesCount'] ?? 0} règle(s) technique(s)';
    case 'list_domain_iterations':
      return '${data['iterationsCount'] ?? 0} itération(s) Design';
    case 'list_build_design_items':
      return '${data['itemsCount'] ?? 0} item(s) Build';
    case 'get_project_audit_report':
      return 'Audit projet : ${data['readinessScore'] ?? 0}/100 (${data['findingsCount'] ?? 0} constat(s))';
    case 'list_collab_sessions_and_stories':
      return '${data['collabSessionsCount'] ?? 0} session(s) collab, ${data['threeAmigosSessionsCount'] ?? 0} Three Amigos, ${data['userStoriesCount'] ?? 0} US';
    case 'prepare_reverse_spec_audit':
      return 'Prompt Reverse Spec prêt (${data['outputDirectory'] ?? 'reverse-spec'})';
    case 'prepare_reverse_design_backend_audit':
      return 'Prompt Reverse Design Backend prêt (${data['outputDirectory'] ?? 'reverse-design-backend'})';
    case 'validate_and_preview_reverse_spec_bundle':
      return '${(data['boundedContexts'] as List?)?.length ?? 0} BC validé(s)';
    case 'validate_and_preview_reverse_design_backend_bundle':
      return data['valid'] == true
          ? 'Bundle Backend valide'
          : '${(data['errors'] as List?)?.length ?? 0} erreur(s) bloquante(s)';
    case 'import_reverse_spec_bundle':
      return data['imported'] == false
          ? 'En attente de votre accord dans SpecForge'
          : 'Projet importé : ${data['projectName'] ?? ''}';
    case 'import_reverse_design_backend_bundle':
      return '${data['domainName'] ?? 'Domaine'} : ${data['summary'] ?? 'importé'}';
    case 'prepare_reverse_design_front_audit':
      return 'Prompt Reverse Design Front prêt (${data['outputDirectory'] ?? 'reverse-design-front'})';
    case 'validate_and_preview_reverse_design_front_bundle':
      return data['valid'] == true
          ? 'Audit Front valide'
          : '${data['errorsCount'] ?? 0} erreur(s) bloquante(s)';
    case 'import_reverse_design_front_bundle':
      return '${data['domainName'] ?? 'Domaine'} : ${data['summary'] ?? 'importé'}';
    case 'list_changes_since_reverse_audit':
      return data['upToDate'] == true
          ? 'Audit à jour'
          : '${data['changedFilesCount'] ?? 0} fichier(s) modifié(s), ${data['impactedCount'] ?? 0} constat(s) à revoir';
    case 'compare_reverse_spec_backend_objects':
      return '${data['gapsCount'] ?? 0} modèle(s) Backend sans objet Spec';
    case 'list_saved_reverse_imports':
      return '${data['count'] ?? 0} dossier(s) mémorisé(s)';
    case 'replay_reverse_import':
      return data['dryRun'] == true
          ? '[Aperçu rejeu] ${data['kind'] ?? ''}'
          : 'Rejeu effectué (${data['sourceLocation'] ?? ''})';
    case 'sync_reverse_design_backend_directory':
      return '${(data['writtenFiles'] as List?)?.length ?? 0} fichier(s) synchronisé(s)';
    case 'sync_reverse_spec_directory':
      return '${(data['updatedFiles'] as List?)?.length ?? 0} fichier(s) reverse-spec mis à jour';
    case 'list_moderation_queue':
      return '${data['totalPending'] ?? 0} en attente, ${data['matchedCount'] ?? 0} affiché(s)';
    case 'moderate_reverse_spec_artifacts':
      return 'Modération ${data['action'] ?? ''} (${data['processedCount'] ?? 'OK'})';
    case 'upsert_design_value_object':
    case 'delete_design_value_object':
    case 'upsert_design_contract_model':
    case 'upsert_design_use_case_or_saga':
    case 'upsert_design_inbound_endpoint':
    case 'upsert_design_outbound_mapping':
    case 'upsert_spec_business_rule':
    case 'update_qa_test_presence':
    case 'import_qa_test_report':
      return (data['summary'] as String?)?.trim().isNotEmpty == true
          ? data['summary'] as String
          : 'CRUD ${call.name} OK';
  }
  return BriefDocumentsToolExecutor.summarizeResult(result) ??
      CodebaseReadToolExecutor.summarizeResult(result) ??
      RunRequestsToolExecutor.summarizeResult(result) ??
      'OK';
}

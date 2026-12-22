/// Bibliothèque publique du package `super_backend_editor`.
///
/// Expose l'application Desktop ([SuperBackendEditorApp], [BackendEditorShell]),
/// le contrôleur d'atelier ([BackendEditorController]), les modèles immuables
/// de la spécification Design importée ([DomainDesignSpec]), de la surcouche
/// d'implémentation Backend ([BackendOverlayConfig]), des rapports de diff
/// incrémentaux ([DomainDesignDiff]), de l'audit de cohérence
/// ([BackendCoherenceIssue]), les services d'import/diff, de validation JSON
/// Schema Draft 2020-12, de provisioning SQLite `super_backend`, d'exécution
/// QuickJS, de serveur/routeur HTTP REST/CQRS + OpenAPI 3.1, de pont vers
/// `super_designer` et d'assistance IA Gemini.
library;

export 'ai/backend_ai_tools.dart';
export 'ai/backend_editor_ai_service.dart';
export 'main.dart' show SuperBackendEditorApp, main;
export 'models/backend_coherence_issue.dart';
export 'models/backend_domain_project.dart';
export 'models/backend_overlay_config.dart';
export 'models/domain_design_diff.dart';
export 'models/domain_design_spec.dart';
export 'services/backend_coherence_analyzer.dart';
export 'services/backend_editor_controller.dart';
export 'services/backend_workspace_store.dart';
export 'services/bridge/super_designer_backend_bridge.dart';
export 'services/http/backend_domain_http_router.dart';
export 'services/http/backend_local_http_server.dart';
export 'services/http/openapi_spec_builder.dart';
export 'services/importer/catalog_json_schema_synthesizer.dart';
export 'services/importer/domain_design_diff_engine.dart';
export 'services/importer/domain_design_importer.dart';
export 'services/runtime/backend_quickjs_engine.dart';
export 'services/runtime/provisioned_backend_service.dart';
export 'services/validation/json_schema_payload_validator.dart';
export 'widgets/ai/backend_ai_chat_pane.dart';
export 'widgets/backend_editor_shell.dart';
export 'widgets/dialogs/import_domain_design_dialog.dart';
export 'widgets/dialogs/reimport_diff_preview_dialog.dart';
export 'widgets/views/api_playground_view.dart';
export 'widgets/views/business_logic_studio_view.dart';
export 'widgets/views/data_studio_view.dart';
export 'widgets/views/design_explorer_view.dart';
export 'widgets/views/domain_overview_view.dart';
export 'widgets/views/super_designer_bridge_view.dart';

/// Outils IA dédiés exclusivement aux demandes Run (`RunRequest`) : pilotage
/// complet de l'interface (onglets, filtres, tri, vues rapides, sélection,
/// Kanban, Matrice) et exécution de toutes les actions manuelles sur les
/// demandes ([RunRequestsToolActions], [RunRequestsToolExecutor]).
library;

import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/domain_catalog.dart';
import '../models/run/run_recurring_task.dart';
import '../models/run/run_request.dart';
import '../models/run/run_requests_ui_state.dart';
import '../services/exporters/run_request_exporter.dart';
import 'run_requests_ai.dart';

/// Ensemble des callbacks d'exécution sur les demandes Run injectés par
/// `SpecForgeController` dans `SpecForgeToolRegistry`.
///
/// Tous ces callbacks opèrent strictement sur les demandes (`RunRequest`) et
/// l'état UI de l'atelier Demandes Run.
class RunRequestsToolActions {
  /// Construit le jeu de callbacks des outils Demandes Run.
  const RunRequestsToolActions({
    required this.readRunCatalog,
    required this.readUiState,
    required this.onUpdateUiState,
    required this.onUpsertRequest,
    required this.onDeleteRequest,
    required this.onUpdateStatus,
    required this.onAddComment,
    required this.onAddSubtask,
    required this.onToggleSubtask,
    required this.onDeleteSubtask,
    required this.onAddRelation,
    required this.onRemoveRelation,
    required this.onUpdateWipLimits,
    required this.onUpsertSavedView,
    required this.onDeleteSavedView,
    required this.onSeedDefaults,
  });

  /// Lit le catalogue Run courant (demandes, limites WIP, vues sauvegardées).
  final RunCatalog Function() readRunCatalog;

  /// Lit l'état UI courant de l'atelier Demandes Run.
  final RunRequestsUiState Function() readUiState;

  /// Applique un nouvel état UI (filtres, onglet, sélection, Kanban, Matrice).
  final void Function(RunRequestsUiState next) onUpdateUiState;

  /// Crée ou met à jour une demande Run.
  final Future<RunRequest> Function(RunRequest request, {String author})
  onUpsertRequest;

  /// Supprime une demande Run par identifiant.
  final Future<void> Function(String requestId) onDeleteRequest;

  /// Change le statut d'une demande Run.
  final Future<RunRequest?> Function(
    String requestId,
    RunRequestStatus status, {
    String? triageNotes,
    String author,
  })
  onUpdateStatus;

  /// Ajoute un commentaire de triage sur une demande Run.
  final Future<RunRequest?> Function(
    String requestId,
    String comment, {
    String author,
  })
  onAddComment;

  /// Ajoute une sous-tâche à une demande Run.
  final Future<RunRequest?> Function(
    String requestId,
    String title, {
    String owner,
  })
  onAddSubtask;

  /// Bascule l'état `done` d'une sous-tâche.
  final Future<RunRequest?> Function(String requestId, String subtaskId)
  onToggleSubtask;

  /// Supprime une sous-tâche.
  final Future<RunRequest?> Function(String requestId, String subtaskId)
  onDeleteSubtask;

  /// Crée un lien typé entre deux demandes Run.
  final Future<RunRequest?> Function(
    String sourceRequestId,
    String targetRequestId,
    RunRequestLinkKind kind,
  )
  onAddRelation;

  /// Supprime un lien typé entre deux demandes Run.
  final Future<void> Function(
    String sourceRequestId,
    String targetRequestId,
    RunRequestLinkKind kind,
  )
  onRemoveRelation;

  /// Met à jour les limites WIP Kanban.
  final Future<void> Function(Map<RunRequestStatus, int> limits)
  onUpdateWipLimits;

  /// Crée ou met à jour une vue rapide sauvegardée.
  final Future<void> Function(RunRequestSavedView view) onUpsertSavedView;

  /// Supprime une vue rapide sauvegardée.
  final Future<void> Function(String viewId) onDeleteSavedView;

  /// Pré-remplit les demandes d'exemple manquantes.
  final Future<int> Function() onSeedDefaults;
}

/// Déclarations, documentation et exécuteurs des outils IA opérant
/// exclusivement sur les demandes Run (`RunRequest`).
abstract final class RunRequestsToolExecutor {
  /// Noms des 12 outils de pilotage UI et d'actions sur les demandes Run.
  static const Set<String> actionToolNames = <String>{
    'control_run_requests_ui',
    'create_run_request',
    'update_run_request',
    'delete_run_request',
    'change_run_request_status',
    'manage_run_request_subtasks',
    'manage_run_request_relations',
    'add_run_request_comment',
    'manage_run_request_saved_views',
    'update_run_request_wip_limits',
    'export_run_request',
    'seed_default_run_requests',
  };

  /// Ensemble complet des outils demandes (lecture + actions + pilotage UI).
  static const Set<String> allRequestToolNames = <String>{
    'list_run_requests',
    'inspect_run_request',
    ...actionToolNames,
  };

  /// Entrées courtes pour le guide système des outils IA.
  static const List<(String, String)> guideEntries = <(String, String)>[
    (
      'control_run_requests_ui',
      'pilote en direct l’interface Demandes Run : bascule d’onglet (`masterDetail|kanban|matrix`), sélection d’une demande (`REQ-xxx`), filtres (recherche, type, statut, impact B/T, complexité, risque, bloquées, SLA, ADR, stagnantes), presets/vues sauvegardées, tri, masquer résolues en Kanban et axes de la Matrice.',
    ),
    (
      'create_run_request',
      'crée une nouvelle demande Run complète (type, statut, impact business/technique, complexité, risque, périmètre SI, sous-tâches, liens, SLA et champs contextuels `typeDetails`) et la sélectionne.',
    ),
    (
      'update_run_request',
      'modifie les champs d’une demande Run existante (`REQ-xxx` ou id) sans perdre les champs non transmis, avec journalisation automatique des requalifications.',
    ),
    (
      'delete_run_request',
      'supprime une demande Run (`REQ-xxx` ou id) et nettoie automatiquement les relations orphelines.',
    ),
    (
      'change_run_request_status',
      'effectue une transition de statut sur une demande Run (`newRequest|triage|qualified|planned|inProgress|resolved|rejected`) avec notes de triage optionnelles et suivi SLA/cycle.',
    ),
    (
      'manage_run_request_subtasks',
      'ajoute, coche/décoche (`toggle` / `set_done`) ou supprime une sous-tâche / item de checklist d’une demande Run.',
    ),
    (
      'manage_run_request_relations',
      'ajoute ou supprime un lien typé (`blocks|isBlockedBy|causes|causedBy|duplicates|relatesTo`) entre deux demandes Run.',
    ),
    (
      'add_run_request_comment',
      'ajoute un commentaire horodaté dans le journal d’activité et de triage d’une demande Run.',
    ),
    (
      'manage_run_request_saved_views',
      'sauvegarde les filtres courants en vue rapide (`save_current`), crée une vue rapide personnalisée (`create`) ou en supprime une (`delete`).',
    ),
    (
      'update_run_request_wip_limits',
      'configure les limites WIP par colonne Kanban (0 pour illimité, ou `resetDefaults: true`).',
    ),
    (
      'export_run_request',
      'génère l’export YAML ou Markdown d’une demande précise (`REQ-xxx`), ou la synthèse Markdown du backlog actuellement filtré.',
    ),
    (
      'seed_default_run_requests',
      'charge les 6 demandes Run d’exemple typiques manquantes (utile sur un backlog vide).',
    ),
  ];

  /// Déclarations OpenAPI/JSON Schema des 12 outils Demandes Run.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'control_run_requests_ui',
      description:
          'Pilote directement l’interface de l’atelier Demandes & Triage Run : changement d’onglet (Liste & Fiche, Kanban, Matrice), sélection d’une demande, activation/modification/réinitialisation de tous les filtres, presets rapides, vues sauvegardées, tri, options Kanban et axes Matrice.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'viewMode': <String, Object?>{
            'type': 'string',
            'description':
                'Onglet cible : "masterDetail" (Liste & Fiche), "kanban" ou "matrix".',
          },
          'selectRequest': <String, Object?>{
            'type': 'string',
            'description':
                'Code (REQ-xxx), id ou titre d’une demande à sélectionner dans l’atelier ("" pour désélectionner).',
          },
          'resetFilters': <String, Object?>{
            'type': 'boolean',
            'description':
                'Si true, réinitialise tous les filtres avant d’appliquer les autres paramètres.',
          },
          'quickView': <String, Object?>{
            'type': 'string',
            'description':
                'Applique un preset intégré (preset_critical_incidents, preset_quick_wins, preset_needs_adr, preset_blocked, preset_stagnant, preset_sla_breached) ou le nom/id d’une vue sauvegardée.',
          },
          'searchQuery': <String, Object?>{
            'type': 'string',
            'description': 'Texte de recherche ("" pour vider).',
          },
          'type': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre par type (incident, defect, productEnhancement, technicalEnhancement, technicalDebt, architecture, aiInitiative) ou "all"/"" pour tout afficher.',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre par statut (newRequest, triage, qualified, planned, inProgress, resolved, rejected) ou "all"/"" pour tout afficher.',
          },
          'onlyOpen': <String, Object?>{
            'type': 'boolean',
            'description': 'Limiter aux demandes ouvertes.',
          },
          'businessImpact': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre impact business (low, medium, high, critical) ou "all"/"".',
          },
          'technicalImpact': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre impact technique (low, medium, high, critical) ou "all"/"".',
          },
          'complexity': <String, Object?>{
            'type': 'string',
            'description':
                'Filtre complexité (low, medium, high) ou "all"/"".',
          },
          'risk': <String, Object?>{
            'type': 'string',
            'description': 'Filtre risque (low, medium, high) ou "all"/"".',
          },
          'onlyBlocked': <String, Object?>{
            'type': 'boolean',
            'description': 'N’afficher que les demandes bloquées.',
          },
          'onlySlaBreached': <String, Object?>{
            'type': 'boolean',
            'description': 'N’afficher que les demandes en dépassement SLA.',
          },
          'onlyMissingAdr': <String, Object?>{
            'type': 'boolean',
            'description': 'N’afficher que les demandes à arbitrer en ADR.',
          },
          'minStagnantDays': <String, Object?>{
            'type': 'integer',
            'description':
                'Seuil minimal de jours dans le statut courant (0 ou null pour désactiver).',
          },
          'sortMode': <String, Object?>{
            'type': 'string',
            'description': 'Tri : "priority", "code" ou "updated".',
          },
          'hideClosedKanban': <String, Object?>{
            'type': 'boolean',
            'description':
                'Masquer les colonnes Résolues et Rejetées en vue Kanban.',
          },
          'matrixImpactAxis': <String, Object?>{
            'type': 'string',
            'description':
                'Axe vertical de la matrice : "max", "business" ou "technical".',
          },
          'matrixHorizontalAxis': <String, Object?>{
            'type': 'string',
            'description':
                'Axe horizontal de la matrice : "complexity" ou "risk".',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'create_run_request',
      description:
          'Crée une nouvelle demande Run complète et la sélectionne dans l’atelier.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['title'],
        'properties': <String, Object?>{
          'code': <String, Object?>{
            'type': 'string',
            'description': 'Code optionnel (auto-incrémenté REQ-xxx si omis).',
          },
          'title': <String, Object?>{
            'type': 'string',
            'description': 'Titre clair de la demande.',
          },
          'description': <String, Object?>{'type': 'string'},
          'type': <String, Object?>{
            'type': 'string',
            'description':
                'incident, defect, productEnhancement, technicalEnhancement, technicalDebt, architecture ou aiInitiative.',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description':
                'newRequest, triage, qualified, planned, inProgress, resolved ou rejected.',
          },
          'impact': <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'business': <String, Object?>{'type': 'string'},
              'technical': <String, Object?>{'type': 'string'},
            },
          },
          'complexity': <String, Object?>{'type': 'string'},
          'risk': <String, Object?>{'type': 'string'},
          'requester': <String, Object?>{'type': 'string'},
          'ownerRole': <String, Object?>{'type': 'string'},
          'acceptanceCriteria': <String, Object?>{'type': 'string'},
          'triageNotes': <String, Object?>{'type': 'string'},
          'tags': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'slaTargetHours': <String, Object?>{'type': 'integer'},
          'scope': <String, Object?>{'type': 'object'},
          'links': <String, Object?>{'type': 'object'},
          'subtasks': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'object'},
          },
          'typeDetails': <String, Object?>{'type': 'object'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'update_run_request',
      description:
          'Met à jour une demande Run existante (par id, code REQ-xxx ou titre) en ne modifiant que les champs fournis.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Id, code (REQ-001) ou titre de la demande à modifier.',
          },
          'title': <String, Object?>{'type': 'string'},
          'description': <String, Object?>{'type': 'string'},
          'type': <String, Object?>{'type': 'string'},
          'status': <String, Object?>{'type': 'string'},
          'impact': <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'business': <String, Object?>{'type': 'string'},
              'technical': <String, Object?>{'type': 'string'},
            },
          },
          'complexity': <String, Object?>{'type': 'string'},
          'risk': <String, Object?>{'type': 'string'},
          'requester': <String, Object?>{'type': 'string'},
          'ownerRole': <String, Object?>{'type': 'string'},
          'acceptanceCriteria': <String, Object?>{'type': 'string'},
          'triageNotes': <String, Object?>{'type': 'string'},
          'tags': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'slaTargetHours': <String, Object?>{'type': 'integer'},
          'scope': <String, Object?>{'type': 'object'},
          'links': <String, Object?>{'type': 'object'},
          'subtasks': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'object'},
          },
          'typeDetails': <String, Object?>{'type': 'object'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'delete_run_request',
      description:
          'Supprime définitivement une demande Run par id, code REQ-xxx ou titre.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Id, code (REQ-001) ou titre de la demande.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'change_run_request_status',
      description:
          'Change le statut de cycle de vie d’une demande Run et enregistre la transition dans le journal d’activité.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode', 'status'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Id, code (REQ-001) ou titre de la demande.',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description':
                'newRequest, triage, qualified, planned, inProgress, resolved ou rejected.',
          },
          'triageNotes': <String, Object?>{
            'type': 'string',
            'description': 'Notes de triage mises à jour (optionnel).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'manage_run_request_subtasks',
      description:
          'Gère les sous-tâches / checklist de résolution d’une demande Run (add, toggle, set_done, delete).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode', 'action'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Id, code (REQ-001) ou titre de la demande.',
          },
          'action': <String, Object?>{
            'type': 'string',
            'description': '"add", "toggle", "set_done" ou "delete".',
          },
          'title': <String, Object?>{
            'type': 'string',
            'description':
                'Titre de la sous-tâche (requis pour "add", utilisable pour cibler une sous-tâche existante).',
          },
          'owner': <String, Object?>{
            'type': 'string',
            'description': 'Responsable optionnel pour "add".',
          },
          'subtaskId': <String, Object?>{
            'type': 'string',
            'description':
                'Identifiant de la sous-tâche pour "toggle", "set_done" ou "delete".',
          },
          'done': <String, Object?>{
            'type': 'boolean',
            'description': 'État cible pour action="set_done".',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'manage_run_request_relations',
      description:
          'Ajoute ou supprime un lien typé entre deux demandes Run (blocks, isBlockedBy, causes, causedBy, duplicates, relatesTo).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>[
          'action',
          'sourceIdOrCode',
          'targetIdOrCode',
          'kind',
        ],
        'properties': <String, Object?>{
          'action': <String, Object?>{
            'type': 'string',
            'description': '"add" ou "remove".',
          },
          'sourceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Demande source (id, code REQ-xxx ou titre).',
          },
          'targetIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Demande cible (id, code REQ-xxx ou titre).',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description':
                'blocks, isBlockedBy, causes, causedBy, duplicates ou relatesTo.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'add_run_request_comment',
      description:
          'Ajoute un commentaire horodaté dans le fil d’activité et de triage d’une demande Run.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['idOrCode', 'comment'],
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Id, code (REQ-001) ou titre de la demande.',
          },
          'comment': <String, Object?>{
            'type': 'string',
            'description': 'Contenu du commentaire de triage ou suivi.',
          },
          'author': <String, Object?>{
            'type': 'string',
            'description': 'Auteur affiché (défaut : "Assistant IA").',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'manage_run_request_saved_views',
      description:
          'Enregistre les filtres courants en vue rapide ("save_current"), crée une vue personnalisée ("create") ou supprime une vue sauvegardée ("delete").',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['action'],
        'properties': <String, Object?>{
          'action': <String, Object?>{
            'type': 'string',
            'description': '"save_current", "create" ou "delete".',
          },
          'name': <String, Object?>{
            'type': 'string',
            'description': 'Nom de la vue rapide (requis pour save_current/create).',
          },
          'idOrName': <String, Object?>{
            'type': 'string',
            'description': 'Id ou nom de la vue à supprimer (pour delete).',
          },
          'query': <String, Object?>{'type': 'string'},
          'type': <String, Object?>{'type': 'string'},
          'status': <String, Object?>{'type': 'string'},
          'onlyOpen': <String, Object?>{'type': 'boolean'},
          'businessImpact': <String, Object?>{'type': 'string'},
          'technicalImpact': <String, Object?>{'type': 'string'},
          'complexity': <String, Object?>{'type': 'string'},
          'risk': <String, Object?>{'type': 'string'},
          'onlyBlocked': <String, Object?>{'type': 'boolean'},
          'onlySlaBreached': <String, Object?>{'type': 'boolean'},
          'onlyMissingAdr': <String, Object?>{'type': 'boolean'},
          'minStagnantDays': <String, Object?>{'type': 'integer'},
          'activate': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true (défaut), active la vue juste après création.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'update_run_request_wip_limits',
      description:
          'Configure les limites WIP par colonne Kanban des demandes Run (valeur entière > 0, ou 0 pour supprimer la limite d’une colonne ; resetDefaults=true pour réinitialiser).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'resetDefaults': <String, Object?>{
            'type': 'boolean',
            'description':
                'Si true, réinitialise aux limites WIP par défaut (Triage=5, En cours=3).',
          },
          'limits': <String, Object?>{
            'type': 'object',
            'description':
                'Map statut -> limite entière (ex. {"triage": 4, "inProgress": 2, "planned": 0}).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'export_run_request',
      description:
          'Génère la représentation YAML ou Markdown d’une demande Run précise, ou la synthèse Markdown du backlog actuellement filtré.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'idOrCode': <String, Object?>{
            'type': 'string',
            'description':
                'Id, code (REQ-001) ou titre de la demande (requis pour yaml et markdown ; omis pour catalog_markdown).',
          },
          'format': <String, Object?>{
            'type': 'string',
            'description': '"yaml" (défaut), "markdown" ou "catalog_markdown".',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'seed_default_run_requests',
      description:
          'Pré-remplit le backlog Demandes Run avec les 6 demandes d’exemple typiques (sans dupliquer les codes déjà présents).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{},
      },
    ),
  ];

  /// Construit la map des exécuteurs pour les 12 outils Demandes Run.
  static Map<String, Future<VibeToolResult> Function(VibeToolCall)>
  buildExecutors({
    required RunRequestsToolActions actions,
    required DomainCatalog Function() readDomainCatalog,
    required AdrCatalog Function() readAdrCatalog,
  }) => <String, Future<VibeToolResult> Function(VibeToolCall)>{
    'control_run_requests_ui': (call) async => executeControlUi(
      call: call,
      actions: actions,
    ),
    'create_run_request': (call) async => executeCreateRequest(
      call: call,
      actions: actions,
      domainCatalog: readDomainCatalog(),
      adrCatalog: readAdrCatalog(),
    ),
    'update_run_request': (call) async => executeUpdateRequest(
      call: call,
      actions: actions,
      domainCatalog: readDomainCatalog(),
      adrCatalog: readAdrCatalog(),
    ),
    'delete_run_request': (call) async => executeDeleteRequest(
      call: call,
      actions: actions,
    ),
    'change_run_request_status': (call) async => executeChangeStatus(
      call: call,
      actions: actions,
    ),
    'manage_run_request_subtasks': (call) async => executeManageSubtasks(
      call: call,
      actions: actions,
    ),
    'manage_run_request_relations': (call) async => executeManageRelations(
      call: call,
      actions: actions,
    ),
    'add_run_request_comment': (call) async => executeAddComment(
      call: call,
      actions: actions,
    ),
    'manage_run_request_saved_views': (call) async => executeManageSavedViews(
      call: call,
      actions: actions,
    ),
    'update_run_request_wip_limits': (call) async => executeUpdateWipLimits(
      call: call,
      actions: actions,
    ),
    'export_run_request': (call) async => executeExportRequest(
      call: call,
      actions: actions,
      domainCatalog: readDomainCatalog(),
      adrCatalog: readAdrCatalog(),
    ),
    'seed_default_run_requests': (call) async => executeSeedDefaults(
      call: call,
      actions: actions,
    ),
  };

  /// Exécute `control_run_requests_ui`.
  static VibeToolResult executeControlUi({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) {
    final catalog = actions.readRunCatalog();
    var state = actions.readUiState();
    final args = call.arguments;

    if (args['resetFilters'] == true) {
      state = state.resetFilters();
    }

    if (args.containsKey('quickView')) {
      final rawQv = (args['quickView'] as String? ?? '').trim();
      if (rawQv.isEmpty || rawQv.toLowerCase() == 'none' || rawQv.toLowerCase() == 'all') {
        state = state.resetFilters();
      } else {
        final builtIn = RunRequestBuiltInQuickViews.resolveId(rawQv);
        if (builtIn != null) {
          state = state.applyBuiltInPreset(builtIn);
        } else {
          final saved = _findSavedView(catalog, rawQv);
          if (saved == null) {
            return VibeToolResult.error(
              callId: call.id,
              name: call.name,
              message: 'Vue rapide introuvable : "$rawQv".',
            );
          }
          state = state.applySavedView(saved);
        }
      }
    }

    if (args.containsKey('viewMode')) {
      final mode = RunRequestsViewMode.tryFromJson(args['viewMode']);
      if (mode == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Onglet inconnu : "${args['viewMode']}" (masterDetail, kanban ou matrix).',
        );
      }
      state = state.copyWith(viewMode: mode);
    }

    if (args.containsKey('selectRequest')) {
      final rawSel = (args['selectRequest'] as String? ?? '').trim();
      if (rawSel.isEmpty) {
        state = state.copyWith(clearSelectedRequestId: true);
      } else {
        final req = _findRequest(catalog, rawSel);
        if (req == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Demande Run introuvable pour sélection : "$rawSel".',
          );
        }
        state = state.copyWith(selectedRequestId: req.id);
      }
    }

    var manualFilterTouched = false;
    if (args.containsKey('searchQuery')) {
      state = state.copyWith(
        searchQuery: (args['searchQuery'] as String? ?? '').trim(),
      );
      manualFilterTouched = true;
    }
    if (args.containsKey('type')) {
      final raw = (args['type'] as String? ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'all') {
        state = state.copyWith(clearTypeFilter: true);
      } else {
        state = state.copyWith(typeFilter: RunRequestType.fromJson(raw));
      }
      manualFilterTouched = true;
    }
    if (args.containsKey('status')) {
      final raw = (args['status'] as String? ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'all') {
        state = state.copyWith(clearStatusFilter: true);
      } else {
        state = state.copyWith(statusFilter: RunRequestStatus.fromJson(raw));
      }
      manualFilterTouched = true;
    }
    if (args.containsKey('onlyOpen') && args['onlyOpen'] is bool) {
      state = state.copyWith(onlyOpen: args['onlyOpen'] as bool);
      manualFilterTouched = true;
    }
    if (args.containsKey('businessImpact')) {
      final raw = (args['businessImpact'] as String? ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'all') {
        state = state.copyWith(clearBusinessImpactFilter: true);
      } else {
        state = state.copyWith(
          businessImpactFilter: RunImpactLevel.fromJson(raw),
        );
      }
      manualFilterTouched = true;
    }
    if (args.containsKey('technicalImpact')) {
      final raw = (args['technicalImpact'] as String? ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'all') {
        state = state.copyWith(clearTechnicalImpactFilter: true);
      } else {
        state = state.copyWith(
          technicalImpactFilter: RunImpactLevel.fromJson(raw),
        );
      }
      manualFilterTouched = true;
    }
    if (args.containsKey('complexity')) {
      final raw = (args['complexity'] as String? ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'all') {
        state = state.copyWith(clearComplexityFilter: true);
      } else {
        state = state.copyWith(
          complexityFilter: RunRequestLevel.fromJson(raw),
        );
      }
      manualFilterTouched = true;
    }
    if (args.containsKey('risk')) {
      final raw = (args['risk'] as String? ?? '').trim();
      if (raw.isEmpty || raw.toLowerCase() == 'all') {
        state = state.copyWith(clearRiskFilter: true);
      } else {
        state = state.copyWith(riskFilter: RunRequestLevel.fromJson(raw));
      }
      manualFilterTouched = true;
    }
    if (args.containsKey('onlyBlocked') && args['onlyBlocked'] is bool) {
      state = state.copyWith(onlyBlocked: args['onlyBlocked'] as bool);
      manualFilterTouched = true;
    }
    if (args.containsKey('onlySlaBreached') &&
        args['onlySlaBreached'] is bool) {
      state = state.copyWith(onlySlaBreached: args['onlySlaBreached'] as bool);
      manualFilterTouched = true;
    }
    if (args.containsKey('onlyMissingAdr') && args['onlyMissingAdr'] is bool) {
      state = state.copyWith(onlyMissingAdr: args['onlyMissingAdr'] as bool);
      manualFilterTouched = true;
    }
    if (args.containsKey('minStagnantDays')) {
      final raw = args['minStagnantDays'];
      final days = raw is num ? raw.toInt() : null;
      if (days == null || days <= 0) {
        state = state.copyWith(clearMinStagnantDays: true);
      } else {
        state = state.copyWith(minStagnantDays: days);
      }
      manualFilterTouched = true;
    }
    if (manualFilterTouched && !args.containsKey('quickView')) {
      state = state.copyWith(
        clearActiveQuickViewId: true,
        quickWinsOnly: false,
        criticalIncidentsOnly: false,
      );
    }

    if (args.containsKey('sortMode')) {
      final sort = RunRequestSortMode.tryFromJson(args['sortMode']);
      if (sort == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Critère de tri inconnu : "${args['sortMode']}" (priority, code ou updated).',
        );
      }
      state = state.copyWith(sortMode: sort);
    }
    if (args.containsKey('hideClosedKanban') &&
        args['hideClosedKanban'] is bool) {
      state = state.copyWith(
        hideClosedKanban: args['hideClosedKanban'] as bool,
      );
    }
    if (args.containsKey('matrixImpactAxis')) {
      final axis = RunRequestMatrixImpactAxis.tryFromJson(
        args['matrixImpactAxis'],
      );
      if (axis == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Axe vertical matrice inconnu : "${args['matrixImpactAxis']}" (max, business ou technical).',
        );
      }
      state = state.copyWith(matrixImpactAxis: axis);
    }
    if (args.containsKey('matrixHorizontalAxis')) {
      final axis = RunRequestMatrixHorizontalAxis.tryFromJson(
        args['matrixHorizontalAxis'],
      );
      if (axis == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Axe horizontal matrice inconnu : "${args['matrixHorizontalAxis']}" (complexity ou risk).',
        );
      }
      state = state.copyWith(matrixHorizontalAxis: axis);
    }

    actions.onUpdateUiState(state);
    final visible = state.filterAndSort(catalog);

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'applied': true,
        'uiState': state.toJson(),
        'matchedCount': visible.length,
        'totalCount': catalog.requests.length,
        'matchedCodes': [for (final r in visible.take(20)) r.code],
      },
    );
  }

  /// Exécute `create_run_request`.
  static Future<VibeToolResult> executeCreateRequest({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
  }) async {
    final title = (call.arguments['title'] as String? ?? '').trim();
    if (title.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Le paramètre "title" est requis pour créer une demande Run.',
      );
    }
    final catalog = actions.readRunCatalog();
    final item = Map<String, Object?>.from(call.arguments)..remove('id');
    final applied = RunRequestsAiAgent.applyPatch(
      catalog,
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      patch: <String, Object?>{
        'requests': <Object?>[item],
      },
    );
    final created = applied.catalog.requestById(applied.lastAffectedRequestId);
    if (created == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Impossible de créer la demande Run.',
      );
    }
    final saved = await actions.onUpsertRequest(created, author: 'Assistant IA');
    actions.onUpdateUiState(
      actions.readUiState().copyWith(selectedRequestId: saved.id),
    );
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'created': true,
        'request': saved.toJson(),
        'priorityScore': saved.priorityScore,
      },
    );
  }

  /// Exécute `update_run_request`.
  static Future<VibeToolResult> executeUpdateRequest({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
  }) async {
    final key = (call.arguments['idOrCode'] as String? ?? '').trim();
    if (key.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "idOrCode" requis pour modifier une demande Run.',
      );
    }
    final catalog = actions.readRunCatalog();
    final existing = _findRequest(catalog, key);
    if (existing == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable : "$key".',
      );
    }
    final item = Map<String, Object?>.from(call.arguments)
      ..remove('idOrCode')
      ..['id'] = existing.id
      ..['code'] = existing.code;

    final applied = RunRequestsAiAgent.applyPatch(
      catalog,
      domainCatalog: domainCatalog,
      adrCatalog: adrCatalog,
      patch: <String, Object?>{
        'requests': <Object?>[item],
      },
    );
    final patched = applied.catalog.requestById(existing.id);
    if (patched == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Échec de mise à jour de la demande ${existing.code}.',
      );
    }
    // Conserver l'historique existant afin que `onUpsertRequest` journalise les deltas propres.
    final saved = await actions.onUpsertRequest(
      patched.copyWith(activities: existing.activities),
      author: 'Assistant IA',
    );
    actions.onUpdateUiState(
      actions.readUiState().copyWith(selectedRequestId: saved.id),
    );
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'updated': true,
        'request': saved.toJson(),
        'priorityScore': saved.priorityScore,
      },
    );
  }

  /// Exécute `delete_run_request`.
  static Future<VibeToolResult> executeDeleteRequest({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final key = (call.arguments['idOrCode'] as String? ?? '').trim();
    if (key.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "idOrCode" requis pour supprimer une demande Run.',
      );
    }
    final catalog = actions.readRunCatalog();
    final existing = _findRequest(catalog, key);
    if (existing == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable : "$key".',
      );
    }
    await actions.onDeleteRequest(existing.id);
    final ui = actions.readUiState();
    if (ui.selectedRequestId == existing.id) {
      actions.onUpdateUiState(ui.copyWith(clearSelectedRequestId: true));
    }
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'deleted': true,
        'id': existing.id,
        'code': existing.code,
        'title': existing.title,
      },
    );
  }

  /// Exécute `change_run_request_status`.
  static Future<VibeToolResult> executeChangeStatus({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final key = (call.arguments['idOrCode'] as String? ?? '').trim();
    final rawStatus = (call.arguments['status'] as String? ?? '').trim();
    if (key.isEmpty || rawStatus.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètres "idOrCode" et "status" requis.',
      );
    }
    final catalog = actions.readRunCatalog();
    final existing = _findRequest(catalog, key);
    if (existing == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable : "$key".',
      );
    }
    final nextStatus = RunRequestStatus.fromJson(rawStatus);
    final notes = call.arguments.containsKey('triageNotes')
        ? (call.arguments['triageNotes'] as String? ?? '').trim()
        : null;
    final updated = await actions.onUpdateStatus(
      existing.id,
      nextStatus,
      triageNotes: notes,
      author: 'Assistant IA',
    );
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'updated': true,
        'code': existing.code,
        'previousStatus': existing.status.name,
        'status': (updated ?? existing).status.name,
        'statusLabel': (updated ?? existing).status.label,
      },
    );
  }

  /// Exécute `manage_run_request_subtasks`.
  static Future<VibeToolResult> executeManageSubtasks({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final key = (call.arguments['idOrCode'] as String? ?? '').trim();
    final action =
        (call.arguments['action'] as String? ?? '').trim().toLowerCase();
    if (key.isEmpty || action.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètres "idOrCode" et "action" requis.',
      );
    }
    final catalog = actions.readRunCatalog();
    final existing = _findRequest(catalog, key);
    if (existing == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable : "$key".',
      );
    }

    if (action == 'add') {
      final title = (call.arguments['title'] as String? ?? '').trim();
      if (title.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "title" requis pour ajouter une sous-tâche.',
        );
      }
      final owner = (call.arguments['owner'] as String? ?? '').trim();
      final updated = await actions.onAddSubtask(
        existing.id,
        title,
        owner: owner,
      );
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'add',
          'code': existing.code,
          'subtasksCount': updated?.subtasks.length ?? existing.subtasks.length,
          'completedCount': updated?.completedSubtasksCount ?? 0,
        },
      );
    }

    final targetSub = _findSubtask(
      existing,
      subtaskId: (call.arguments['subtaskId'] as String?)?.trim(),
      title: (call.arguments['title'] as String?)?.trim(),
    );
    if (targetSub == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Sous-tâche introuvable sur ${existing.code}.',
      );
    }

    if (action == 'toggle') {
      final updated = await actions.onToggleSubtask(existing.id, targetSub.id);
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'toggle',
          'code': existing.code,
          'subtaskTitle': targetSub.title,
          'done': !targetSub.done,
          'completedCount': updated?.completedSubtasksCount ?? 0,
          'subtasksCount': updated?.subtasks.length ?? existing.subtasks.length,
        },
      );
    }

    if (action == 'set_done') {
      final desired = call.arguments['done'] == true;
      RunRequest? updated = existing;
      if (targetSub.done != desired) {
        updated = await actions.onToggleSubtask(existing.id, targetSub.id);
      }
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'set_done',
          'code': existing.code,
          'subtaskTitle': targetSub.title,
          'done': desired,
          'completedCount': updated?.completedSubtasksCount ?? 0,
          'subtasksCount': updated?.subtasks.length ?? existing.subtasks.length,
        },
      );
    }

    if (action == 'delete') {
      final updated = await actions.onDeleteSubtask(existing.id, targetSub.id);
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'delete',
          'code': existing.code,
          'deletedTitle': targetSub.title,
          'subtasksCount': updated?.subtasks.length ?? 0,
        },
      );
    }

    return VibeToolResult.error(
      callId: call.id,
      name: call.name,
      message:
          'Action sous-tâche inconnue : "$action" (add, toggle, set_done ou delete).',
    );
  }

  /// Exécute `manage_run_request_relations`.
  static Future<VibeToolResult> executeManageRelations({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final action =
        (call.arguments['action'] as String? ?? '').trim().toLowerCase();
    final sourceKey = (call.arguments['sourceIdOrCode'] as String? ?? '').trim();
    final targetKey = (call.arguments['targetIdOrCode'] as String? ?? '').trim();
    final rawKind = (call.arguments['kind'] as String? ?? '').trim();

    if (sourceKey.isEmpty || targetKey.isEmpty || rawKind.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Paramètres "action", "sourceIdOrCode", "targetIdOrCode" et "kind" requis.',
      );
    }
    final catalog = actions.readRunCatalog();
    final source = _findRequest(catalog, sourceKey);
    final target = _findRequest(catalog, targetKey);
    if (source == null || target == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: source == null
            ? 'Demande source introuvable : "$sourceKey".'
            : 'Demande cible introuvable : "$targetKey".',
      );
    }
    if (source.id == target.id) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Une demande ne peut pas être liée à elle-même.',
      );
    }
    final kind = RunRequestLinkKind.fromJson(rawKind);
    if (action == 'add') {
      await actions.onAddRelation(source.id, target.id, kind);
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'add',
          'sourceCode': source.code,
          'kind': kind.name,
          'kindLabel': kind.label,
          'targetCode': target.code,
        },
      );
    }
    if (action == 'remove' || action == 'delete') {
      await actions.onRemoveRelation(source.id, target.id, kind);
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'remove',
          'sourceCode': source.code,
          'kind': kind.name,
          'targetCode': target.code,
        },
      );
    }
    return VibeToolResult.error(
      callId: call.id,
      name: call.name,
      message: 'Action de relation inconnue : "$action" (add ou remove).',
    );
  }

  /// Exécute `add_run_request_comment`.
  static Future<VibeToolResult> executeAddComment({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final key = (call.arguments['idOrCode'] as String? ?? '').trim();
    final comment = (call.arguments['comment'] as String? ?? '').trim();
    final author = (call.arguments['author'] as String? ?? 'Assistant IA').trim();
    if (key.isEmpty || comment.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètres "idOrCode" et "comment" requis.',
      );
    }
    final catalog = actions.readRunCatalog();
    final existing = _findRequest(catalog, key);
    if (existing == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable : "$key".',
      );
    }
    final updated = await actions.onAddComment(
      existing.id,
      comment,
      author: author.isEmpty ? 'Assistant IA' : author,
    );
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'added': true,
        'code': existing.code,
        'activitiesCount': updated?.activities.length ?? existing.activities.length,
      },
    );
  }

  /// Exécute `manage_run_request_saved_views`.
  static Future<VibeToolResult> executeManageSavedViews({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final action =
        (call.arguments['action'] as String? ?? '').trim().toLowerCase();
    final catalog = actions.readRunCatalog();
    final args = call.arguments;

    if (action == 'delete' || action == 'remove') {
      final key = (args['idOrName'] ?? args['name'] ?? '').toString().trim();
      final target = _findSavedView(catalog, key);
      if (target == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Vue sauvegardée introuvable : "$key".',
        );
      }
      await actions.onDeleteSavedView(target.id);
      final ui = actions.readUiState();
      if (ui.activeQuickViewId == target.id) {
        actions.onUpdateUiState(ui.copyWith(clearActiveQuickViewId: true));
      }
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'action': 'delete',
          'id': target.id,
          'name': target.name,
        },
      );
    }

    final name = (args['name'] as String? ?? '').trim();
    if (name.isEmpty) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Paramètre "name" requis pour enregistrer une vue rapide.',
      );
    }

    final existingByName = _findSavedView(catalog, name);
    final id = existingByName?.id ?? 'view_${shortid.generate()}';
    final RunRequestSavedView view;
    if (action == 'save_current') {
      view = actions.readUiState().toSavedView(id: id, name: name);
    } else if (action == 'create') {
      final rawDays = args['minStagnantDays'];
      view = RunRequestSavedView(
        id: id,
        name: name,
        query: (args['query'] as String? ?? '').trim(),
        type: args['type'] is String && (args['type'] as String).trim().isNotEmpty
            ? RunRequestType.fromJson(args['type'])
            : null,
        status: args['status'] is String &&
                (args['status'] as String).trim().isNotEmpty
            ? RunRequestStatus.fromJson(args['status'])
            : null,
        onlyOpen: args['onlyOpen'] == true,
        businessImpact: args['businessImpact'] is String &&
                (args['businessImpact'] as String).trim().isNotEmpty
            ? RunImpactLevel.fromJson(args['businessImpact'])
            : null,
        technicalImpact: args['technicalImpact'] is String &&
                (args['technicalImpact'] as String).trim().isNotEmpty
            ? RunImpactLevel.fromJson(args['technicalImpact'])
            : null,
        complexity: args['complexity'] is String &&
                (args['complexity'] as String).trim().isNotEmpty
            ? RunRequestLevel.fromJson(args['complexity'])
            : null,
        risk: args['risk'] is String && (args['risk'] as String).trim().isNotEmpty
            ? RunRequestLevel.fromJson(args['risk'])
            : null,
        onlyBlocked: args['onlyBlocked'] == true,
        onlySlaBreached: args['onlySlaBreached'] == true,
        onlyMissingAdr: args['onlyMissingAdr'] == true,
        minStagnantDays:
            rawDays is num && rawDays.toInt() > 0 ? rawDays.toInt() : null,
      );
    } else {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message:
            'Action vue sauvegardée inconnue : "$action" (save_current, create ou delete).',
      );
    }

    await actions.onUpsertSavedView(view);
    if (args['activate'] != false) {
      actions.onUpdateUiState(actions.readUiState().applySavedView(view));
    }
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'action': action,
        'view': view.toJson(),
      },
    );
  }

  /// Exécute `update_run_request_wip_limits`.
  static Future<VibeToolResult> executeUpdateWipLimits({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final catalog = actions.readRunCatalog();
    final next = call.arguments['resetDefaults'] == true
        ? Map<RunRequestStatus, int>.from(RunCatalog.defaultKanbanWipLimits)
        : Map<RunRequestStatus, int>.from(catalog.kanbanWipLimits);

    final rawLimits = call.arguments['limits'];
    if (rawLimits is Map) {
      for (final entry in rawLimits.entries) {
        if (entry.key is! String) continue;
        final status = RunRequestStatus.fromJson(entry.key);
        final rawVal = entry.value;
        final parsed = rawVal is num ? rawVal.toInt() : null;
        if (parsed == null || parsed <= 0) {
          next.remove(status);
        } else {
          next[status] = parsed;
        }
      }
    }

    await actions.onUpdateWipLimits(next);
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'updated': true,
        'kanbanWipLimits': <String, int>{
          for (final e in next.entries) e.key.name: e.value,
        },
      },
    );
  }

  /// Exécute `export_run_request`.
  static VibeToolResult executeExportRequest({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
    required DomainCatalog domainCatalog,
    required AdrCatalog adrCatalog,
  }) {
    final catalog = actions.readRunCatalog();
    final format =
        (call.arguments['format'] as String? ?? 'yaml').trim().toLowerCase();
    if (format == 'catalog_markdown' || format == 'catalog') {
      final filtered = actions.readUiState().filterAndSort(catalog);
      final content = RunRequestExporter.catalogToMarkdown(
        filtered,
        domainCatalog: domainCatalog,
        runCatalog: catalog,
        adrCatalog: adrCatalog,
      );
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'format': 'catalog_markdown',
          'count': filtered.length,
          'content': content,
        },
      );
    }

    final key = (call.arguments['idOrCode'] as String? ?? '').trim();
    final req = key.isNotEmpty
        ? _findRequest(catalog, key)
        : catalog.requestById(actions.readUiState().selectedRequestId);
    if (req == null) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: 'Demande Run introuvable pour export : "$key".',
      );
    }
    final isMd = format == 'markdown' || format == 'md';
    final content = isMd
        ? RunRequestExporter.toMarkdown(
            req,
            domainCatalog: domainCatalog,
            runCatalog: catalog,
            adrCatalog: adrCatalog,
          )
        : RunRequestExporter.toYaml(
            req,
            domainCatalog: domainCatalog,
            runCatalog: catalog,
            adrCatalog: adrCatalog,
          );
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'format': isMd ? 'markdown' : 'yaml',
        'code': req.code,
        'content': content,
      },
    );
  }

  /// Exécute `seed_default_run_requests`.
  static Future<VibeToolResult> executeSeedDefaults({
    required VibeToolCall call,
    required RunRequestsToolActions actions,
  }) async {
    final added = await actions.onSeedDefaults();
    final total = actions.readRunCatalog().requests.length;
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'addedCount': added,
        'totalCount': total,
      },
    );
  }

  /// Retourne un résumé court pour la trace visuelle dans le chat IA.
  static String? summarizeResult(VibeToolResult result) {
    final data = result.data;
    return switch (result.name) {
      'control_run_requests_ui' =>
        'UI Demandes (${(data['uiState'] as Map?)?['viewMode'] ?? 'maj'}, ${data['matchedCount'] ?? 0} demande(s))',
      'create_run_request' =>
        'Demande créée : ${(data['request'] as Map?)?['code'] ?? ''}'.trim(),
      'update_run_request' =>
        'Demande mise à jour : ${(data['request'] as Map?)?['code'] ?? ''}'
            .trim(),
      'delete_run_request' => 'Demande supprimée : ${data['code'] ?? ''}'.trim(),
      'change_run_request_status' =>
        '${data['code'] ?? ''} → ${data['statusLabel'] ?? data['status'] ?? ''}'
            .trim(),
      'manage_run_request_subtasks' =>
        'Sous-tâche (${data['action'] ?? ''}) sur ${data['code'] ?? ''}'.trim(),
      'manage_run_request_relations' =>
        'Lien ${data['sourceCode'] ?? ''} ${data['kindLabel'] ?? data['kind'] ?? ''} ${data['targetCode'] ?? ''}'
            .trim(),
      'add_run_request_comment' =>
        'Commentaire ajouté sur ${data['code'] ?? ''}'.trim(),
      'manage_run_request_saved_views' =>
        'Vue rapide (${data['action'] ?? ''})',
      'update_run_request_wip_limits' => 'Limites WIP Kanban mises à jour',
      'export_run_request' =>
        'Export ${data['format'] ?? ''} ${data['code'] ?? ''}'.trim(),
      'seed_default_run_requests' =>
        '${data['addedCount'] ?? 0} exemple(s) ajouté(s)',
      _ => null,
    };
  }

  static RunRequest? _findRequest(RunCatalog catalog, String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    return catalog.requests
            .where(
              (r) =>
                  r.id == trimmed ||
                  r.code.toLowerCase() == lower ||
                  r.title.toLowerCase() == lower,
            )
            .firstOrNull ??
        catalog.requests
            .where((r) => r.title.toLowerCase().contains(lower))
            .firstOrNull;
  }

  static RunRequestSubtask? _findSubtask(
    RunRequest request, {
    String? subtaskId,
    String? title,
  }) {
    if (subtaskId != null && subtaskId.isNotEmpty) {
      final byId = request.subtasks
          .where((s) => s.id == subtaskId)
          .firstOrNull;
      if (byId != null) return byId;
    }
    if (title != null && title.isNotEmpty) {
      final lower = title.toLowerCase();
      return request.subtasks
              .where((s) => s.title.toLowerCase() == lower)
              .firstOrNull ??
          request.subtasks
              .where((s) => s.title.toLowerCase().contains(lower))
              .firstOrNull;
    }
    return null;
  }

  static RunRequestSavedView? _findSavedView(RunCatalog catalog, String key) {
    final trimmed = key.trim();
    if (trimmed.isEmpty) return null;
    final lower = trimmed.toLowerCase();
    return catalog.savedViews
        .where((v) => v.id == trimmed || v.name.toLowerCase() == lower)
        .firstOrNull;
  }
}

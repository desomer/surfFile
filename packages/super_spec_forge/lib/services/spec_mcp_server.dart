/// Serveur MCP (Model Context Protocol) local et contrôleur réactif exposant les
/// outils IA de `super_spec_forge` aux clients IA externes ([SpecMcpServerController]).
///
/// Implémente les transports MCP **Streamable HTTP** (`POST`/`GET`/`DELETE /mcp`,
/// spécification `2025-03-26`) et **HTTP + SSE hérité** (`GET /sse` +
/// `POST /message`, spécification `2024-11-05`) sur `127.0.0.1` uniquement,
/// avec protection contre le DNS rebinding, authentification Bearer optionnelle,
/// mode lecture seule par défaut et journal d'appels temps réel.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../ai/reverse_bff_audit_guide.dart';
import '../ai/reverse_design_backend_prompt.dart';
import '../ai/reverse_engineering_prompt.dart';
import '../ai/spec_app_tools.dart';
import '../models/domain_catalog.dart';
import '../models/run/codebase_source_root.dart';
import '../models/run/run_requests_ui_state.dart';
import '../widgets/design/reverse_design_backend_view.dart'
    show collectReverseDesignBackendPromptContext;
import '../widgets/design/reverse_engineering_dialog.dart'
    show collectReverseEngineeringPromptContext;
import 'cost_coherence_analyzer.dart';
import 'local_codebase_links_store.dart';
import 'qa_coherence_analyzer.dart';
import 'reverse_import_approval_controller.dart';
import 'spec_forge_controller.dart';
import 'ux_coherence_analyzer.dart';

/// Catégorie fonctionnelle d'un outil IA exposé par le serveur MCP SpecForge.
enum SpecMcpToolCategory {
  /// Exploration multi-projets et gestion du workspace.
  workspace('Workspace & Projets', 'workspace'),

  /// Spécification métier, lexique, exigences, objets, Event Storming & règles.
  spec('Spécification (Spec)', 'spec'),

  /// Architecture Design, modèles de domaine, services, capabilities & C4.
  design('Design & Architecture', 'design'),

  /// Architecture Decision Records (ADR).
  adr('Gouvernance ADR', 'adr'),

  /// Conception UX, parcours, routes et écrans.
  ux('UX & Parcours', 'ux'),

  /// QA BDD / Gherkin, fixtures et TDD.
  qa('QA BDD & TDD', 'qa'),

  /// FinOps, WBS, OPEX, TCO et grille tarifaire.
  cost('FinOps & Chiffrage', 'cost'),

  /// Tâches récurrentes et demandes Run.
  run('Run & Tickets', 'run'),

  /// Exploration locale en lecture seule des dossiers de code source rattachés.
  codebase('Codebase local', 'codebase'),

  /// Automatisation Reverse Spec, Reverse Design Backend, Rejeu, Sync & Modération.
  reverse('Reverse & Backend', 'reverse');

  const SpecMcpToolCategory(this.label, this.shortKey);

  /// Libellé lisible affiché dans l'UI.
  final String label;

  /// Clé technique courte.
  final String shortKey;
}

/// Type de client IA pour la génération d'extraits de configuration MCP.
enum SpecMcpClientSnippetKind {
  /// VS Code / GitHub Copilot (`.vscode/mcp.json`).
  vsCode('VS Code / Copilot'),

  /// Claude Code CLI (`claude mcp add`).
  claudeCode('Claude Code'),

  /// OpenCode (`opencode.json` / `opencode mcp add`).
  openCode('OpenCode'),

  /// Cursor (`.cursor/mcp.json`).
  cursor('Cursor'),

  /// JSON générique (Windsurf, clients MCP HTTP/SSE).
  genericJson('JSON générique'),

  /// Commande `curl` de diagnostic rapide.
  curl('cURL');

  const SpecMcpClientSnippetKind(this.label);

  /// Libellé de l'onglet de configuration.
  final String label;
}

/// Métadonnées descriptives d'un outil IA catalogué pour l'exposition MCP.
@immutable
class SpecMcpToolDescriptor {
  /// Construit une fiche descriptive d'outil MCP.
  const SpecMcpToolDescriptor({
    required this.declaration,
    required this.category,
    required this.isReadOnly,
    required this.isDestructive,
    required this.requiresActiveProject,
    this.requiresReverseAutomation = false,
  });

  /// Déclaration JSON Schema complète issue de [SpecForgeToolRegistry].
  final VibeToolDeclaration declaration;

  /// Catégorie fonctionnelle dans l'interface MCP.
  final SpecMcpToolCategory category;

  /// `true` pour les outils d'introspection/audit sans mutation ni pilotage UI.
  final bool isReadOnly;

  /// `true` si l'outil peut modifier des données persistées du projet/workspace.
  final bool isDestructive;

  /// `true` si l'outil nécessite qu'un projet Spec soit ouvert dans SpecForge.
  final bool requiresActiveProject;

  /// `true` si l'outil est contrôlé par l'interrupteur dédié Reverse & Backend.
  final bool requiresReverseAutomation;

  /// Nom technique de l'outil.
  String get name => declaration.name;

  /// Description fonctionnelle exposée aux clients MCP.
  String get description => declaration.description;

  /// Sérialise la déclaration au format `Tool` de la spécification MCP `2025-03-26`.
  Map<String, Object?> toMcpToolJson() => <String, Object?>{
    'name': declaration.name,
    'description': declaration.description,
    'inputSchema': declaration.parametersSchema,
    'annotations': <String, Object?>{
      'readOnlyHint': isReadOnly,
      'destructiveHint': isDestructive,
      'idempotentHint': isReadOnly,
      'openWorldHint': false,
    },
  };
}

/// Configuration persistée du serveur MCP local de `super_spec_forge`.
@immutable
class SpecMcpServerConfig {
  /// Port TCP local par défaut (loopback `127.0.0.1`).
  static const int defaultPort = 3847;

  /// Crée une configuration immuable du serveur MCP.
  SpecMcpServerConfig({
    this.port = defaultPort,
    this.requireAuth = false,
    this.authToken = '',
    this.allowMutatingTools = false,
    this.allowReverseAutomationTools = false,
    this.confirmReverseImports = true,
    this.autoStart = false,
    Set<String> disabledToolNames = const <String>{},
  }) : disabledToolNames = Set<String>.unmodifiable(disabledToolNames);

  /// Port TCP d'écoute sur `127.0.0.1` (`0` autorisé pour port éphémère en test).
  final int port;

  /// Exige un en-tête `Authorization: Bearer <token>` sur `/mcp`, `/sse`, `/message`.
  final bool requireAuth;

  /// Jeton Bearer secret utilisé lorsque [requireAuth] vaut `true`.
  final String authToken;

  /// Autorise les outils modifiant les données ou pilotant la sélection UI.
  final bool allowMutatingTools;

  /// Interrupteur dédié autorisant les outils d'écriture Reverse Spec,
  /// Reverse Design Backend (import, rejeu, sync disque, modération) et
  /// le CRUD direct Design Backend / Règles métier.
  final bool allowReverseAutomationTools;

  /// Soumet chaque import Reverse Spec demandé par MCP à l'accord de
  /// l'utilisateur dans SpecForge.
  final bool confirmReverseImports;

  /// Démarre automatiquement le serveur MCP au lancement de l'application.
  final bool autoStart;

  /// Noms d'outils explicitement désactivés par l'utilisateur.
  final Set<String> disabledToolNames;

  /// Retourne une copie modifiée.
  SpecMcpServerConfig copyWith({
    int? port,
    bool? requireAuth,
    String? authToken,
    bool? allowMutatingTools,
    bool? allowReverseAutomationTools,
    bool? confirmReverseImports,
    bool? autoStart,
    Set<String>? disabledToolNames,
  }) => SpecMcpServerConfig(
    port: port ?? this.port,
    requireAuth: requireAuth ?? this.requireAuth,
    authToken: authToken ?? this.authToken,
    allowMutatingTools: allowMutatingTools ?? this.allowMutatingTools,
    allowReverseAutomationTools:
        allowReverseAutomationTools ?? this.allowReverseAutomationTools,
    confirmReverseImports: confirmReverseImports ?? this.confirmReverseImports,
    autoStart: autoStart ?? this.autoStart,
    disabledToolNames: disabledToolNames ?? this.disabledToolNames,
  );

  /// Sérialise la configuration en JSON (pour persistance `SharedPreferences`).
  Map<String, Object?> toJson() => <String, Object?>{
    'port': port,
    'requireAuth': requireAuth,
    'authToken': authToken,
    'allowMutatingTools': allowMutatingTools,
    'allowReverseAutomationTools': allowReverseAutomationTools,
    'confirmReverseImports': confirmReverseImports,
    'autoStart': autoStart,
    'disabledToolNames': disabledToolNames.toList()..sort(),
  };

  /// Désérialise une configuration JSON en appliquant des bornes sûres.
  factory SpecMcpServerConfig.fromJson(Object? raw) {
    if (raw is! Map) return SpecMcpServerConfig();
    final rawPort = raw['port'];
    final parsedPort = rawPort is num
        ? rawPort.toInt().clamp(1024, 65535)
        : defaultPort;
    final rawDisabled = raw['disabledToolNames'];
    final disabled = <String>{
      if (rawDisabled is List)
        for (final item in rawDisabled)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    };
    return SpecMcpServerConfig(
      port: parsedPort,
      requireAuth: raw['requireAuth'] == true,
      authToken: (raw['authToken'] as String?)?.trim() ?? '',
      allowMutatingTools: raw['allowMutatingTools'] == true,
      allowReverseAutomationTools: raw['allowReverseAutomationTools'] == true,
      confirmReverseImports: raw['confirmReverseImports'] != false,
      autoStart: raw['autoStart'] == true,
      disabledToolNames: disabled,
    );
  }
}

/// Entrée du journal temps réel des requêtes et appels d'outils MCP.
@immutable
class SpecMcpCallLogEntry {
  /// Crée une entrée de journal MCP.
  SpecMcpCallLogEntry({
    required this.id,
    required this.timestamp,
    required this.method,
    this.toolName,
    Map<String, Object?> arguments = const <String, Object?>{},
    required this.durationMs,
    required this.isError,
    required this.summary,
    this.resultPreview,
    this.clientLabel,
  }) : arguments = Map<String, Object?>.unmodifiable(arguments);

  /// Identifiant unique de l'entrée.
  final String id;

  /// Horodatage UTC de l'appel.
  final DateTime timestamp;

  /// Méthode JSON-RPC (`initialize`, `tools/list`, `tools/call`, `manual_test`…).
  final String method;

  /// Nom de l'outil IA appelé (si `method == 'tools/call'` ou test manuel).
  final String? toolName;

  /// Arguments JSON transmis à l'outil.
  final Map<String, Object?> arguments;

  /// Durée d'exécution locale en millisecondes.
  final int durationMs;

  /// Indique si l'exécution a retourné une erreur.
  final bool isError;

  /// Résumé synthétique en une ligne.
  final String summary;

  /// Aperçu JSON formaté du résultat retourné au client MCP.
  final String? resultPreview;

  /// Nom/version du client MCP appelant (si identifié via `initialize`).
  final String? clientLabel;
}

/// Informations sur une session client MCP active.
@immutable
class SpecMcpClientSessionInfo {
  /// Crée un instantané d'une session client MCP.
  const SpecMcpClientSessionInfo({
    required this.sessionId,
    required this.clientName,
    this.clientVersion,
    required this.protocolVersion,
    required this.connectedAt,
    required this.lastSeenAt,
    required this.transport,
  });

  /// Identifiant de session MCP (`Mcp-Session-Id` ou `sessionId` SSE).
  final String sessionId;

  /// Nom déclaré par le client (`clientInfo.name`).
  final String clientName;

  /// Version déclarée par le client (`clientInfo.version`).
  final String? clientVersion;

  /// Version du protocole MCP négociée.
  final String protocolVersion;

  /// Date d'initialisation de la session.
  final DateTime connectedAt;

  /// Dernière activité enregistrée.
  final DateTime lastSeenAt;

  /// Transport utilisé (`streamable-http` ou `sse`).
  final String transport;

  /// Étiquette concise pour l'affichage UI.
  String get displayLabel {
    final ver = clientVersion?.trim() ?? '';
    return ver.isEmpty ? clientName : '$clientName $ver';
  }
}

class _ActiveMcpSession {
  _ActiveMcpSession({
    required this.sessionId,
    required this.transport,
    required this.connectedAt,
  }) : lastSeenAt = connectedAt;

  final String sessionId;
  final String transport;
  final DateTime connectedAt;
  String clientName = 'Client MCP';
  String? clientVersion;
  String protocolVersion = SpecMcpServerController.latestProtocolVersion;
  DateTime lastSeenAt;
  final List<HttpResponse> sseStreams = <HttpResponse>[];

  String get displayLabel {
    final ver = clientVersion?.trim() ?? '';
    return ver.isEmpty ? clientName : '$clientName $ver';
  }

  SpecMcpClientSessionInfo toInfo() => SpecMcpClientSessionInfo(
    sessionId: sessionId,
    clientName: clientName,
    clientVersion: clientVersion,
    protocolVersion: protocolVersion,
    connectedAt: connectedAt,
    lastSeenAt: lastSeenAt,
    transport: transport,
  );
}

/// Contrôleur réactif pilotant le serveur MCP local de `super_spec_forge`.
class SpecMcpServerController extends ChangeNotifier {
  /// Version principale du protocole MCP implémentée (Streamable HTTP).
  static const String latestProtocolVersion = '2025-03-26';

  /// Versions du protocole MCP acceptées lors de la négociation `initialize`.
  static const List<String> supportedProtocolVersions = <String>[
    '2025-03-26',
    '2024-11-05',
  ];

  /// Nom du serveur MCP annoncé dans `serverInfo`.
  static const String serverName = 'super-spec-forge';

  /// Version du serveur MCP annoncée dans `serverInfo`.
  static const String serverVersion = '0.1.9';

  /// Clé `SharedPreferences` stockant la configuration MCP.
  static const String prefsStorageKey = 'super_spec_forge.mcp_server_config.v1';

  static const int _maxCallLogEntries = 100;

  /// Ensemble des outils non lecture seule (mutation de données ou pilotage UI).
  static const Set<String> mutatingOrUiToolNames = <String>{
    'extract_array_to_business_object',
    'focus_stage_or_object',
    'filter_business_objects',
    'focus_ux_item',
    'focus_qa_item',
    'seed_cost_from_project',
    'focus_cost_item',
    'focus_adr',
    'apply_project_search_filters',
    'open_workspace_project',
    'rename_workspace_project',
    'sync_context_map_from_catalog',
    'focus_context_map_item',
  };

  /// Ensemble des outils d'automatisation Reverse Spec, Backend, Rejeu,
  /// Synchronisation disque, Modération et CRUD direct contrôlés par
  /// l'interrupteur dédié [SpecMcpServerConfig.allowReverseAutomationTools].
  static final Set<String> reverseAutomationMutatingToolNames = <String>{
    ...SpecForgeToolRegistry.reverseAutomationMutatingToolNames,
    ...SpecForgeToolRegistry.designBackendCrudToolNames,
  };

  /// Ensemble des outils capables de modifier des données persistées.
  static final Set<String> destructiveDataToolNames = <String>{
    'extract_array_to_business_object',
    'seed_cost_from_project',
    'rename_workspace_project',
    'sync_context_map_from_catalog',
    ...SpecForgeToolRegistry.reverseAutomationMutatingToolNames,
    ...SpecForgeToolRegistry.designBackendCrudToolNames,
  };

  /// Crée le contrôleur MCP connecté au [specController].
  SpecMcpServerController({
    required this.specController,
    SpecMcpServerConfig? initialConfig,
    this.persist = true,
    ReverseImportApprovalController? approvals,
  }) : approvals = approvals ?? ReverseImportApprovalController(),
       _config = _ensureToken(initialConfig ?? SpecMcpServerConfig()) {
    specController.addListener(_onSpecControllerChanged);
  }

  /// Contrôleur principal de `super_spec_forge` interrogé en direct par les outils MCP.
  final SpecForgeController specController;

  /// Indique si la configuration est persistée dans `SharedPreferences`.
  final bool persist;

  /// Imports Reverse Spec en attente de l'accord de l'utilisateur.
  final ReverseImportApprovalController approvals;

  SpecMcpServerConfig _config;
  HttpServer? _server;
  bool _starting = false;
  bool _disposed = false;
  String? _lastError;
  int? _boundPort;
  DateTime? _startedAt;
  int _totalRequestsCount = 0;
  int _totalToolCallsCount = 0;
  int _logSequence = 0;
  Timer? _heartbeatTimer;

  final Map<String, _ActiveMcpSession> _sessions =
      <String, _ActiveMcpSession>{};
  final List<SpecMcpCallLogEntry> _callLog = <SpecMcpCallLogEntry>[];

  static SpecMcpServerConfig _ensureToken(SpecMcpServerConfig cfg) {
    if (cfg.authToken.trim().isNotEmpty) return cfg;
    return cfg.copyWith(authToken: generateSecureToken());
  }

  /// Génère un jeton Bearer hexadécimal cryptographiquement sûr (32 caractères).
  static String generateSecureToken() {
    final rng = Random.secure();
    final bytes = List<int>.generate(16, (_) => rng.nextInt(256));
    return bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
  }

  /// Configuration courante du serveur MCP.
  SpecMcpServerConfig get config => _config;

  /// Vrai lorsque le serveur HTTP MCP écoute activement sur `127.0.0.1`.
  bool get isRunning => _server != null;

  /// Vrai pendant le démarrage asynchrone du socket HTTP.
  bool get isStarting => _starting;

  /// Dernier message d'erreur serveur (ex. port déjà occupé), ou `null`.
  String? get lastError => _lastError;

  /// Port effectivement lié (utile quand `config.port == 0` en tests).
  int get activePort => _boundPort ?? _config.port;

  /// Date de dernier démarrage du serveur.
  DateTime? get startedAt => _startedAt;

  /// Nombre total de requêtes JSON-RPC traitées depuis le démarrage.
  int get totalRequestsCount => _totalRequestsCount;

  /// Nombre total d'exécutions d'outils IA (`tools/call` + tests manuels).
  int get totalToolCallsCount => _totalToolCallsCount;

  /// URL complète de l'endpoint Streamable HTTP MCP (`/mcp`).
  String get mcpEndpointUrl => 'http://127.0.0.1:$activePort/mcp';

  /// URL complète de l'endpoint SSE hérité (`/sse`).
  String get sseEndpointUrl => 'http://127.0.0.1:$activePort/sse';

  /// URL de vérification de santé (`/health`).
  String get healthEndpointUrl => 'http://127.0.0.1:$activePort/health';

  /// Sessions clients MCP actuellement suivies.
  List<SpecMcpClientSessionInfo> get activeSessions =>
      List<SpecMcpClientSessionInfo>.unmodifiable(
        _sessions.values.map((s) => s.toInfo()),
      );

  /// Journal immuable des appels récents (du plus récent au plus ancien).
  List<SpecMcpCallLogEntry> get callLog =>
      List<SpecMcpCallLogEntry>.unmodifiable(_callLog);

  /// Catalogue complet de tous les outils IA gérables par le serveur MCP.
  List<SpecMcpToolDescriptor> get allToolDescriptors {
    final hasCodebaseRoots = _resolveCodebaseRoots().any(
      (r) => r.existsOnDisk,
    );
    final result = <SpecMcpToolDescriptor>[];
    for (final decl in SpecForgeToolRegistry.declarations) {
      if (SpecForgeToolRegistry.runRequestActionToolNames.contains(decl.name)) {
        // Les actions UI dédiées à la vue Tickets Run nécessitent un contexte
        // RunRequestsToolActions lié au widget actif et ne sont pas exposées en MCP.
        continue;
      }
      final category = _classifyCategory(decl.name);
      if (category == SpecMcpToolCategory.codebase && !hasCodebaseRoots) {
        continue;
      }
      final isReverseMutating = reverseAutomationMutatingToolNames.contains(
        decl.name,
      );
      final isMutating =
          isReverseMutating || mutatingOrUiToolNames.contains(decl.name);
      final isDestructive = destructiveDataToolNames.contains(decl.name);
      result.add(
        SpecMcpToolDescriptor(
          declaration: decl,
          category: category,
          isReadOnly: !isMutating,
          isDestructive: isDestructive,
          requiresActiveProject: _requiresActiveProject(decl.name, category),
          requiresReverseAutomation: isReverseMutating,
        ),
      );
    }
    return List<SpecMcpToolDescriptor>.unmodifiable(result);
  }

  /// Retourne `true` si l'outil [toolName] est actuellement exposé aux clients MCP.
  bool isToolEnabled(String toolName) {
    if (_config.disabledToolNames.contains(toolName)) return false;
    if (reverseAutomationMutatingToolNames.contains(toolName)) {
      return _config.allowReverseAutomationTools;
    }
    if (!_config.allowMutatingTools &&
        mutatingOrUiToolNames.contains(toolName)) {
      return false;
    }
    return true;
  }

  /// Liste ordonnée des outils actuellement actifs et exposés via `tools/list`.
  List<SpecMcpToolDescriptor> get enabledToolDescriptors =>
      List<SpecMcpToolDescriptor>.unmodifiable(
        allToolDescriptors.where((d) => isToolEnabled(d.name)),
      );

  /// Charge la configuration persistée depuis `SharedPreferences` et lance le
  /// serveur automatiquement si `autoStart` est activé.
  Future<void> load() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(prefsStorageKey);
      if (raw != null && raw.trim().isNotEmpty) {
        _config = _ensureToken(SpecMcpServerConfig.fromJson(jsonDecode(raw)));
      }
    } catch (_) {
      // Conserve les valeurs par défaut si le stockage est indisponible.
    }
    if (_disposed) return;
    notifyListeners();
    if (_config.autoStart && !isRunning) {
      await start();
    }
  }

  Future<void> _saveConfig() async {
    if (!persist) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(prefsStorageKey, jsonEncode(_config.toJson()));
    } catch (_) {
      // Ignore les erreurs de persistance en environnement sandbox/test.
    }
  }

  /// Démarre le serveur MCP sur `127.0.0.1:[config.port]`.
  Future<bool> start() async {
    if (_disposed || _starting) return false;
    if (_server != null) return true;
    _starting = true;
    _lastError = null;
    notifyListeners();
    try {
      final server = await HttpServer.bind(
        InternetAddress.loopbackIPv4,
        _config.port,
      );
      if (_disposed) {
        await server.close(force: true);
        return false;
      }
      _server = server;
      _boundPort = server.port;
      _startedAt = DateTime.now().toUtc();
      _starting = false;
      unawaited(_listenLoop(server));
      notifyListeners();
      return true;
    } catch (error) {
      _starting = false;
      _lastError = 'Impossible de démarrer sur 127.0.0.1:${_config.port} ($error)';
      notifyListeners();
      return false;
    }
  }

  /// Arrête proprement le serveur MCP et ferme les flux SSE ouverts.
  Future<void> stop() async {
    _heartbeatTimer?.cancel();
    _heartbeatTimer = null;

    final sessionsSnapshot = _sessions.values.toList(growable: false);
    _sessions.clear();
    for (final session in sessionsSnapshot) {
      final streamsSnapshot = List<HttpResponse>.from(session.sseStreams);
      session.sseStreams.clear();
      for (final stream in streamsSnapshot) {
        try {
          await stream.close();
        } catch (_) {}
      }
    }

    final server = _server;
    _server = null;
    _boundPort = null;
    _startedAt = null;
    if (server != null) {
      try {
        await server.close(force: true);
      } catch (_) {}
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  /// Redémarre le serveur (utile après changement de port).
  Future<bool> restart() async {
    await stop();
    return start();
  }

  /// Met à jour le port d'écoute (redémarre le serveur s'il était actif).
  Future<bool> updatePort(int nextPort) async {
    final clamped = nextPort == 0 ? 0 : nextPort.clamp(1024, 65535);
    if (clamped == _config.port) return true;
    final wasRunning = isRunning;
    _config = _config.copyWith(port: clamped);
    _lastError = null;
    await _saveConfig();
    notifyListeners();
    if (wasRunning) {
      return restart();
    }
    return true;
  }

  /// Active ou désactive le démarrage automatique du serveur MCP.
  Future<void> setAutoStart(bool value) async {
    if (_config.autoStart == value) return;
    _config = _config.copyWith(autoStart: value);
    await _saveConfig();
    notifyListeners();
  }

  /// Active ou désactive la protection par jeton Bearer.
  Future<void> setRequireAuth(bool value) async {
    if (_config.requireAuth == value) return;
    _config = _ensureToken(_config.copyWith(requireAuth: value));
    await _saveConfig();
    notifyListeners();
  }

  /// Régénère un nouveau jeton Bearer sécurisé.
  Future<void> regenerateAuthToken() async {
    _config = _config.copyWith(authToken: generateSecureToken());
    await _saveConfig();
    notifyListeners();
  }

  /// Active ou désactive l'exposition des outils de modification / pilotage UI.
  Future<void> setAllowMutatingTools(bool value) async {
    if (_config.allowMutatingTools == value) return;
    _config = _config.copyWith(allowMutatingTools: value);
    await _saveConfig();
    _broadcastToolsListChanged();
    notifyListeners();
  }

  /// Active ou désactive l'interrupteur dédié à l'automatisation Reverse Spec,
  /// Reverse Design Backend (imports, rejeu, sync disque, modération) et CRUD.
  Future<void> setAllowReverseAutomationTools(bool value) async {
    if (_config.allowReverseAutomationTools == value) return;
    _config = _config.copyWith(allowReverseAutomationTools: value);
    await _saveConfig();
    _broadcastToolsListChanged();
    notifyListeners();
  }

  /// Exige ou non l'accord de l'utilisateur avant un import Reverse Spec.
  Future<void> setConfirmReverseImports(bool value) async {
    if (_config.confirmReverseImports == value) return;
    _config = _config.copyWith(confirmReverseImports: value);
    await _saveConfig();
    notifyListeners();
  }

  /// Active ou désactive un outil individuel par son nom technique.
  Future<void> setToolEnabled(String toolName, bool enabled) async {
    final nextDisabled = Set<String>.from(_config.disabledToolNames);
    if (enabled) {
      nextDisabled.remove(toolName);
    } else {
      nextDisabled.add(toolName);
    }
    if (setEquals(nextDisabled, _config.disabledToolNames)) return;
    _config = _config.copyWith(disabledToolNames: nextDisabled);
    await _saveConfig();
    _broadcastToolsListChanged();
    notifyListeners();
  }

  /// Active ou désactive en masse tous les outils d'une [category].
  Future<void> setCategoryEnabled(
    SpecMcpToolCategory category,
    bool enabled,
  ) async {
    final nextDisabled = Set<String>.from(_config.disabledToolNames);
    for (final desc in allToolDescriptors) {
      if (desc.category != category) continue;
      if (enabled) {
        nextDisabled.remove(desc.name);
      } else {
        nextDisabled.add(desc.name);
      }
    }
    if (setEquals(nextDisabled, _config.disabledToolNames)) return;
    _config = _config.copyWith(disabledToolNames: nextDisabled);
    await _saveConfig();
    _broadcastToolsListChanged();
    notifyListeners();
  }

  /// Active tous les outils (en conservant la règle `allowMutatingTools`).
  Future<void> enableAllTools() async {
    if (_config.disabledToolNames.isEmpty) return;
    _config = _config.copyWith(disabledToolNames: const <String>{});
    await _saveConfig();
    _broadcastToolsListChanged();
    notifyListeners();
  }

  /// Vide l'historique des appels MCP affiché dans la vue.
  void clearCallLog() {
    if (_callLog.isEmpty) return;
    _callLog.clear();
    notifyListeners();
  }

  /// Génère un extrait de configuration prêt à copier pour le client [kind].
  String buildClientConfigSnippet(SpecMcpClientSnippetKind kind) {
    final url = mcpEndpointUrl;
    final token = _config.authToken;
    final withAuth = _config.requireAuth && token.isNotEmpty;

    switch (kind) {
      case SpecMcpClientSnippetKind.vsCode:
        final serverEntry = <String, Object?>{
          'type': 'http',
          'url': url,
          if (withAuth)
            'headers': <String, Object?>{'Authorization': 'Bearer $token'},
        };
        return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          'servers': <String, Object?>{'specforge': serverEntry},
        });
      case SpecMcpClientSnippetKind.claudeCode:
        if (withAuth) {
          return 'claude mcp add --transport http specforge $url '
              '--header "Authorization: Bearer $token"';
        }
        return 'claude mcp add --transport http specforge $url';
      case SpecMcpClientSnippetKind.openCode:
        final serverEntry = <String, Object?>{
          'type': 'remote',
          'url': url,
          'oauth': false,
          if (withAuth)
            'headers': <String, Object?>{'Authorization': 'Bearer $token'},
        };
        return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          r'$schema': 'https://opencode.ai/config.json',
          'mcp': <String, Object?>{
            'servers': <String, Object?>{'specforge': serverEntry},
          },
        });
      case SpecMcpClientSnippetKind.cursor:
        final serverEntry = <String, Object?>{
          'url': url,
          if (withAuth)
            'headers': <String, Object?>{'Authorization': 'Bearer $token'},
        };
        return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          'mcpServers': <String, Object?>{'specforge': serverEntry},
        });
      case SpecMcpClientSnippetKind.genericJson:
        final serverEntry = <String, Object?>{
          'transport': 'streamable-http',
          'url': url,
          'legacySseUrl': sseEndpointUrl,
          if (withAuth)
            'headers': <String, Object?>{'Authorization': 'Bearer $token'},
        };
        return const JsonEncoder.withIndent('  ').convert(<String, Object?>{
          'mcpServers': <String, Object?>{'specforge': serverEntry},
        });
      case SpecMcpClientSnippetKind.curl:
        final authHeader = withAuth
            ? ' \\\n  -H "Authorization: Bearer $token"'
            : '';
        return 'curl -X POST $url \\\n'
            '  -H "Content-Type: application/json" \\\n'
            '  -H "Accept: application/json, text/event-stream"$authHeader \\\n'
            '  -d \'{"jsonrpc":"2.0","id":1,"method":"tools/list"}\'';
    }
  }

  /// Génère un bloc d'instructions prêt à copier dans `AGENTS.md`,
  /// `CLAUDE.md`, `.github/copilot-instructions.md` ou `.cursorrules` pour
  /// tout client IA MCP.
  String buildAgentSyncInstructionsSnippet() => '''
## SuperSpecForge MCP — Règles d'automatisation Reverse Spec & Backend

1. **Workflow Reverse Spec (`reverse-spec/`)** :
   - Appelle `prepare_reverse_spec_audit` pour récupérer le référentiel SI/Spec/Glossaire existant et le contrat JSON exact ; lis toutes les parties des consignes (`promptId` + `part`) avant d'auditer.
   - Choisis d'abord le projet cible (`list_workspace_projects`) et passe `targetProjectIdOrName` (projet existant) ou `createNewProject: true` à l'audit puis à l'import.
   - Écris les JSON sous `reverse-spec/`, corrige les `errors` de `validate_and_preview_reverse_spec_bundle` jusqu'à `valid: true`, puis importe via `import_reverse_spec_bundle`.
2. **Workflow Reverse Design Backend (`reverse-design-backend/`)** :
   - Appelle `prepare_reverse_design_backend_audit` pour récupérer les VO, contrats, systèmes, Use Cases et règles Spec existants ; lis toutes les parties des consignes (`promptId` + `part`) avant d'auditer.
   - Écris les 6 fichiers JSON sous `reverse-design-backend/`, valide et prévisualise les conflits via `validate_and_preview_reverse_design_backend_bundle`, corrige toute erreur signalée, puis importe via `import_reverse_design_backend_bundle`.
   - Pour un BFF, ajoute `auditProfile: "bff"` à l'audit et écris sous `reverse-design-bff/` ; importe d'abord les microservices qu'il appelle.
3. **Workflow Reverse Design Front (`reverse-design-front/`)** :
   - Appelle `prepare_reverse_design_front_audit` avec `framework` (lu dans `package.json` ou `pubspec.yaml`), écris les 3 fichiers JSON, corrige les `errors` de `validate_and_preview_reverse_design_front_bundle` jusqu'à `valid: true`, puis importe via `import_reverse_design_front_bundle`.
   - L'import ne remplace rien : présente les `keptDifferences` à l'utilisateur. Les `pendingApiCalls` se relient d'eux-mêmes une fois le BFF importé dans le même domaine.
4. **Rejeu sans ré-analyse IA & Synchronisation disque lors du CRUD direct** :
   - Consulte `list_saved_reverse_imports` pour retrouver les dossiers déjà importés et `replay_reverse_import` pour les rejouer sans IA.
   - Après toute création/modification/suppression unitaire (`upsert_design_*`, `delete_design_*`, `upsert_spec_business_rule`), vérifie `syncedDirectories` dans la réponse. Si aucun dossier n'a été synchronisé automatiquement (`sync_reverse_design_backend_directory` / `sync_reverse_spec_directory`), mets à jour les fichiers JSON dans `linkedImportDirectories` puis valide via `validate_and_preview_*`.
''';

  /// Exécute directement un outil IA (utilisé par le serveur MCP et le bac à
  /// sable de test intégré dans la page MCP).
  Future<VibeToolResult> invokeTool(
    String toolName, {
    Map<String, Object?> arguments = const <String, Object?>{},
    String? clientLabel,
    bool bypassEnabledCheck = false,
  }) async {
    final stopwatch = Stopwatch()..start();
    final callId = 'mcp_${++_logSequence}';
    final call = VibeToolCall(id: callId, name: toolName, arguments: arguments);

    VibeToolResult result;
    if (!bypassEnabledCheck && !isToolEnabled(toolName)) {
      final isBlockedByReverse =
          !_config.allowReverseAutomationTools &&
          reverseAutomationMutatingToolNames.contains(toolName);
      final isBlockedByReadOnly =
          !_config.allowMutatingTools &&
          mutatingOrUiToolNames.contains(toolName);
      result = VibeToolResult.error(
        callId: callId,
        name: toolName,
        message: isBlockedByReverse
            ? 'Outil "$toolName" bloqué : activez « Automatisation Reverse Spec & Backend » dans la vue MCP.'
            : (isBlockedByReadOnly
                  ? 'Outil "$toolName" bloqué : le serveur MCP est en mode lecture seule.'
                  : 'Outil "$toolName" désactivé dans la configuration MCP de SpecForge.'),
      );
    } else {
      final registry = _buildLiveToolRegistry(
        onlyEnabled: !bypassEnabledCheck,
      );
      // Ces deux outils peuvent attendre l'accord de l'utilisateur : ils
      // réservent eux-mêmes la file au moment d'écrire.
      final reservesQueueItself =
          _config.confirmReverseImports &&
          const <String>{
            'import_reverse_spec_bundle',
            'replay_reverse_import',
          }.contains(toolName);
      final writes =
          mutatingOrUiToolNames.contains(toolName) ||
          reverseAutomationMutatingToolNames.contains(toolName);
      result = writes && !reservesQueueItself
          ? await approvals.runExclusive(() => registry.execute(call))
          : await registry.execute(call);
    }

    stopwatch.stop();
    final durationMs = result.durationMs ?? stopwatch.elapsedMilliseconds;
    final withDuration = result.withDurationMs(durationMs);
    final summary = SpecForgeToolRegistry.summarizeResult(call, withDuration);

    _totalToolCallsCount++;
    _recordLog(
      SpecMcpCallLogEntry(
        id: callId,
        timestamp: DateTime.now().toUtc(),
        method: bypassEnabledCheck ? 'manual_test' : 'tools/call',
        toolName: toolName,
        arguments: arguments,
        durationMs: durationMs,
        isError: withDuration.isError,
        summary: summary,
        resultPreview: _formatPreviewJson(withDuration.data),
        clientLabel: clientLabel ?? (bypassEnabledCheck ? 'Test local UI' : null),
      ),
    );
    return withDuration;
  }

  void _onSpecControllerChanged() {
    if (_disposed) return;
    notifyListeners();
  }

  void _ensureHeartbeatStarted() {
    if (_heartbeatTimer != null) return;
    _heartbeatTimer = Timer.periodic(const Duration(seconds: 25), (_) {
      var hasStreams = false;
      for (final session in _sessions.values) {
        final stale = <HttpResponse>[];
        for (final stream in session.sseStreams) {
          try {
            stream.write(': ping\n\n');
            hasStreams = true;
          } catch (_) {
            stale.add(stream);
          }
        }
        for (final dead in stale) {
          session.sseStreams.remove(dead);
        }
      }
      if (!hasStreams) {
        _heartbeatTimer?.cancel();
        _heartbeatTimer = null;
      }
    });
  }

  void _stopHeartbeatIfIdle() {
    final hasStreams = _sessions.values.any((s) => s.sseStreams.isNotEmpty);
    if (!hasStreams) {
      _heartbeatTimer?.cancel();
      _heartbeatTimer = null;
    }
  }

  void _broadcastToolsListChanged() {
    if (!isRunning || _sessions.isEmpty) return;
    final payload = jsonEncode(<String, Object?>{
      'jsonrpc': '2.0',
      'method': 'notifications/tools/list_changed',
    });
    for (final session in _sessions.values) {
      final stale = <HttpResponse>[];
      for (final stream in session.sseStreams) {
        try {
          stream.write('event: message\ndata: $payload\n\n');
        } catch (_) {
          stale.add(stream);
        }
      }
      for (final dead in stale) {
        session.sseStreams.remove(dead);
      }
    }
  }

  Future<void> _listenLoop(HttpServer server) async {
    await for (final request in server) {
      unawaited(_handleHttpRequest(request));
    }
  }

  Future<void> _handleHttpRequest(HttpRequest request) async {
    final response = request.response;
    try {
      // Protection DNS rebinding : rejette toute requête navigateur provenant
      // d'une origine externe non localhost.
      final origin = request.headers.value('origin');
      if (origin != null && origin.trim().isNotEmpty && !_isLocalOrigin(origin)) {
        _writeJsonResponse(
          response,
          HttpStatus.forbidden,
          <String, Object?>{
            'error': 'Origine HTTP non autorisée sur le serveur MCP local.',
          },
        );
        return;
      }

      if (origin != null && _isLocalOrigin(origin)) {
        response.headers
          ..set('Access-Control-Allow-Origin', origin)
          ..set('Access-Control-Allow-Methods', 'GET, POST, DELETE, OPTIONS')
          ..set(
            'Access-Control-Allow-Headers',
            'Content-Type, Accept, Authorization, Mcp-Session-Id, Mcp-Protocol-Version',
          )
          ..set('Access-Control-Expose-Headers', 'Mcp-Session-Id');
      }

      if (request.method == 'OPTIONS') {
        response.statusCode = HttpStatus.noContent;
        await response.close();
        return;
      }

      final path = request.uri.path;
      if (path == '/health' && request.method == 'GET') {
        _writeJsonResponse(response, HttpStatus.ok, <String, Object?>{
          'ok': true,
          'server': serverName,
          'version': serverVersion,
          'protocolVersion': latestProtocolVersion,
        });
        return;
      }

      if (!_isAuthorized(request)) {
        response.headers.set('WWW-Authenticate', 'Bearer realm="SpecForge MCP"');
        _writeJsonResponse(
          response,
          HttpStatus.unauthorized,
          <String, Object?>{
            'jsonrpc': '2.0',
            'id': null,
            'error': <String, Object?>{
              'code': -32001,
              'message':
                  'Authentification Bearer requise (en-tête Authorization: Bearer <token>).',
            },
          },
        );
        return;
      }

      if (path == '/mcp' || path == '/') {
        await _handleStreamableHttp(request);
        return;
      }

      if (path == '/sse' && request.method == 'GET') {
        await _handleLegacySseConnect(request);
        return;
      }

      if (path == '/message' && request.method == 'POST') {
        await _handleLegacySseMessage(request);
        return;
      }

      _writeJsonResponse(response, HttpStatus.notFound, <String, Object?>{
        'error': 'Endpoint MCP introuvable : $path (utilisez /mcp ou /sse).',
      });
    } catch (error) {
      try {
        _writeJsonResponse(
          response,
          HttpStatus.internalServerError,
          <String, Object?>{
            'jsonrpc': '2.0',
            'id': null,
            'error': <String, Object?>{
              'code': -32603,
              'message': 'Erreur interne du serveur MCP : $error',
            },
          },
        );
      } catch (_) {}
    }
  }

  Future<void> _handleStreamableHttp(HttpRequest request) async {
    final response = request.response;
    final sessionHeader = request.headers.value('mcp-session-id')?.trim();

    if (request.method == 'DELETE') {
      if (sessionHeader != null && sessionHeader.isNotEmpty) {
        final removed = _sessions.remove(sessionHeader);
        if (removed != null) {
          for (final stream in removed.sseStreams) {
            try {
              await stream.close();
            } catch (_) {}
          }
          notifyListeners();
        }
      }
      response.statusCode = HttpStatus.noContent;
      await response.close();
      return;
    }

    if (request.method == 'GET') {
      final session = _getOrCreateSession(
        sessionHeader,
        transport: 'streamable-http',
      );
      response.statusCode = HttpStatus.ok;
      response.headers
        ..set(HttpHeaders.contentTypeHeader, 'text/event-stream; charset=utf-8')
        ..set(HttpHeaders.cacheControlHeader, 'no-cache, no-transform')
        ..set(HttpHeaders.connectionHeader, 'keep-alive')
        ..set('Mcp-Session-Id', session.sessionId);
      response.bufferOutput = false;
      response.write(': connected\n\n');
      await response.flush();
      session.sseStreams.add(response);
      _ensureHeartbeatStarted();
      unawaited(
        response.done.whenComplete(() {
          session.sseStreams.remove(response);
          _stopHeartbeatIfIdle();
        }),
      );
      return;
    }

    if (request.method != 'POST') {
      response.headers.set(HttpHeaders.allowHeader, 'GET, POST, DELETE, OPTIONS');
      _writeJsonResponse(
        response,
        HttpStatus.methodNotAllowed,
        <String, Object?>{'error': 'Méthode HTTP non supportée sur /mcp.'},
      );
      return;
    }

    final rawBody = await utf8.decoder.bind(request).join();
    if (rawBody.trim().isEmpty) {
      _writeJsonResponse(response, HttpStatus.badRequest, _jsonRpcError(
        null,
        -32700,
        'Corps JSON-RPC vide.',
      ));
      return;
    }

    Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (error) {
      _writeJsonResponse(response, HttpStatus.badRequest, _jsonRpcError(
        null,
        -32700,
        'JSON invalide : $error',
      ));
      return;
    }

    if (decoded is List) {
      if (decoded.isEmpty) {
        _writeJsonResponse(response, HttpStatus.badRequest, _jsonRpcError(
          null,
          -32600,
          'Batch JSON-RPC vide.',
        ));
        return;
      }
      final responses = <Map<String, Object?>>[];
      String? assignedSessionId = sessionHeader;
      for (final item in decoded) {
        final outcome = await _dispatchJsonRpcMessage(
          item,
          sessionId: assignedSessionId,
          transport: 'streamable-http',
        );
        assignedSessionId ??= outcome.sessionId;
        if (outcome.response != null) {
          responses.add(outcome.response!);
        }
      }
      if (assignedSessionId != null && assignedSessionId.isNotEmpty) {
        response.headers.set('Mcp-Session-Id', assignedSessionId);
      }
      if (responses.isEmpty) {
        response.statusCode = HttpStatus.accepted;
        await response.close();
        return;
      }
      _writeJsonResponse(response, HttpStatus.ok, responses);
      return;
    }

    final outcome = await _dispatchJsonRpcMessage(
      decoded,
      sessionId: sessionHeader,
      transport: 'streamable-http',
    );
    if (outcome.sessionId != null && outcome.sessionId!.isNotEmpty) {
      response.headers.set('Mcp-Session-Id', outcome.sessionId!);
    }
    if (outcome.response == null) {
      response.statusCode = HttpStatus.accepted;
      await response.close();
      return;
    }
    _writeJsonResponse(response, HttpStatus.ok, outcome.response!);
  }

  Future<void> _handleLegacySseConnect(HttpRequest request) async {
    final response = request.response;
    final session = _getOrCreateSession(null, transport: 'sse');
    response.statusCode = HttpStatus.ok;
    response.headers
      ..set(HttpHeaders.contentTypeHeader, 'text/event-stream; charset=utf-8')
      ..set(HttpHeaders.cacheControlHeader, 'no-cache, no-transform')
      ..set(HttpHeaders.connectionHeader, 'keep-alive');
    response.bufferOutput = false;
    response.write('event: endpoint\n');
    response.write('data: /message?sessionId=${session.sessionId}\n\n');
    await response.flush();
    session.sseStreams.add(response);
    _ensureHeartbeatStarted();
    notifyListeners();
    unawaited(
      response.done.whenComplete(() {
        session.sseStreams.remove(response);
        if (session.sseStreams.isEmpty) {
          _sessions.remove(session.sessionId);
          if (!_disposed) notifyListeners();
        }
        _stopHeartbeatIfIdle();
      }),
    );
  }

  Future<void> _handleLegacySseMessage(HttpRequest request) async {
    final response = request.response;
    final sessionId = request.uri.queryParameters['sessionId']?.trim();
    if (sessionId == null ||
        sessionId.isEmpty ||
        !_sessions.containsKey(sessionId)) {
      _writeJsonResponse(response, HttpStatus.notFound, <String, Object?>{
        'error': 'Session SSE MCP introuvable ou expirée.',
      });
      return;
    }
    final rawBody = await utf8.decoder.bind(request).join();
    Object? decoded;
    try {
      decoded = jsonDecode(rawBody);
    } catch (error) {
      _writeJsonResponse(response, HttpStatus.badRequest, _jsonRpcError(
        null,
        -32700,
        'JSON invalide : $error',
      ));
      return;
    }

    final outcome = await _dispatchJsonRpcMessage(
      decoded,
      sessionId: sessionId,
      transport: 'sse',
    );
    final session = _sessions[sessionId];
    if (outcome.response != null && session != null) {
      final encoded = jsonEncode(outcome.response!);
      for (final stream in List<HttpResponse>.from(session.sseStreams)) {
        try {
          stream.write('event: message\ndata: $encoded\n\n');
          await stream.flush();
        } catch (_) {
          session.sseStreams.remove(stream);
        }
      }
    }
    response.statusCode = HttpStatus.accepted;
    await response.close();
  }

  Future<({Map<String, Object?>? response, String? sessionId})>
  _dispatchJsonRpcMessage(
    Object? rawMessage, {
    required String? sessionId,
    required String transport,
  }) async {
    if (rawMessage is! Map) {
      return (
        response: _jsonRpcError(null, -32600, 'Requête JSON-RPC invalide.'),
        sessionId: sessionId,
      );
    }

    final id = rawMessage['id'];
    final hasId = rawMessage.containsKey('id') && id != null;
    final method = rawMessage['method'];
    if (method is! String || method.trim().isEmpty) {
      if (!hasId) return (response: null, sessionId: sessionId);
      return (
        response: _jsonRpcError(id, -32600, 'Champ "method" manquant.'),
        sessionId: sessionId,
      );
    }

    final params = rawMessage['params'] is Map
        ? Map<String, Object?>.from(
            (rawMessage['params'] as Map).map(
              (k, v) => MapEntry(k.toString(), v),
            ),
          )
        : const <String, Object?>{};

    _totalRequestsCount++;

    final session = sessionId != null && _sessions.containsKey(sessionId)
        ? _sessions[sessionId]
        : null;
    if (session != null) {
      session.lastSeenAt = DateTime.now().toUtc();
    }

    // Notifications JSON-RPC (pas d'identifiant attendu en réponse).
    if (!hasId) {
      if (method == 'notifications/initialized' && session != null) {
        session.lastSeenAt = DateTime.now().toUtc();
        notifyListeners();
      }
      return (response: null, sessionId: sessionId);
    }

    switch (method) {
      case 'initialize':
        final sw = Stopwatch()..start();
        final activeSession = _getOrCreateSession(
          sessionId,
          transport: transport,
        );
        final requestedVersion =
            (params['protocolVersion'] as String?)?.trim() ?? '';
        final negotiatedVersion =
            supportedProtocolVersions.contains(requestedVersion)
            ? requestedVersion
            : latestProtocolVersion;
        final clientInfo = params['clientInfo'];
        if (clientInfo is Map) {
          final name = (clientInfo['name'] as String?)?.trim();
          final version = (clientInfo['version'] as String?)?.trim();
          if (name != null && name.isNotEmpty) {
            activeSession.clientName = name;
          }
          if (version != null && version.isNotEmpty) {
            activeSession.clientVersion = version;
          }
        }
        activeSession.protocolVersion = negotiatedVersion;
        activeSession.lastSeenAt = DateTime.now().toUtc();
        sw.stop();

        final result = <String, Object?>{
          'protocolVersion': negotiatedVersion,
          'capabilities': <String, Object?>{
            'tools': <String, Object?>{'listChanged': true},
            'prompts': <String, Object?>{'listChanged': false},
          },
          'serverInfo': <String, Object?>{
            'name': serverName,
            'version': serverVersion,
          },
          'instructions': _buildServerInstructions(),
        };
        _recordLog(
          SpecMcpCallLogEntry(
            id: 'mcp_${++_logSequence}',
            timestamp: DateTime.now().toUtc(),
            method: 'initialize',
            durationMs: sw.elapsedMilliseconds,
            isError: false,
            summary:
                'Session initialisée (${activeSession.displayLabel}, $negotiatedVersion)',
            resultPreview: _formatPreviewJson(result),
            clientLabel: activeSession.displayLabel,
          ),
        );
        return (
          response: _jsonRpcResult(id, result),
          sessionId: activeSession.sessionId,
        );

      case 'ping':
        return (
          response: _jsonRpcResult(id, const <String, Object?>{}),
          sessionId: sessionId,
        );

      case 'tools/list':
        final sw = Stopwatch()..start();
        final tools = enabledToolDescriptors
            .map((d) => d.toMcpToolJson())
            .toList(growable: false);
        sw.stop();
        _recordLog(
          SpecMcpCallLogEntry(
            id: 'mcp_${++_logSequence}',
            timestamp: DateTime.now().toUtc(),
            method: 'tools/list',
            durationMs: sw.elapsedMilliseconds,
            isError: false,
            summary: '${tools.length} outil(s) IA exposés',
            clientLabel: session?.displayLabel,
          ),
        );
        return (
          response: _jsonRpcResult(id, <String, Object?>{'tools': tools}),
          sessionId: sessionId,
        );

      case 'tools/call':
        final rawName = (params['name'] as String?)?.trim() ?? '';
        if (rawName.isEmpty) {
          return (
            response: _jsonRpcError(
              id,
              -32602,
              'Paramètre "name" obligatoire pour tools/call.',
            ),
            sessionId: sessionId,
          );
        }
        final rawArgs = params['arguments'];
        final arguments = rawArgs is Map
            ? Map<String, Object?>.from(
                rawArgs.map((k, v) => MapEntry(k.toString(), v)),
              )
            : const <String, Object?>{};

        final toolResult = await invokeTool(
          rawName,
          arguments: arguments,
          clientLabel: session?.displayLabel,
        );
        final mcpResult = _buildToolCallResult(toolResult);
        return (
          response: _jsonRpcResult(id, mcpResult),
          sessionId: sessionId,
        );

      case 'resources/list':
        return (
          response: _jsonRpcResult(id, const <String, Object?>{
            'resources': <Object?>[],
          }),
          sessionId: sessionId,
        );

      case 'prompts/list':
        return (
          response: _jsonRpcResult(id, <String, Object?>{
            'prompts': <Map<String, Object?>>[
              <String, Object?>{
                'name': 'reverse-spec-audit',
                'description':
                    'Génère le prompt d’audit Reverse Spec multi-fichiers (reverse-spec/) injecté avec le référentiel SI, le projet et le glossaire existants.',
                'arguments': <Map<String, Object?>>[
                  <String, Object?>{
                    'name': 'repository',
                    'description': 'Nom ou URL du dépôt cible (optionnel).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'outputDirectory',
                    'description': 'Dossier de sortie (défaut "reverse-spec").',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'includedPaths',
                    'description': 'Chemins à inclure (optionnel).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'excludedPaths',
                    'description': 'Chemins à exclure (optionnel).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'instructions',
                    'description': 'Consignes complémentaires (optionnel).',
                    'required': false,
                  },
                ],
              },
              <String, Object?>{
                'name': 'reverse-design-backend-audit',
                'description':
                    'Génère le prompt d’audit Reverse Design — API Backend (6 fichiers sous reverse-design-backend/) injecté avec le contexte Design et Spec existant.',
                'arguments': <Map<String, Object?>>[
                  <String, Object?>{
                    'name': 'domainIdOrCode',
                    'description': 'Identifiant, code ou nom du domaine Design cible (optionnel).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'serviceIdOrCode',
                    'description': 'Identifiant ou serviceCode du microservice backend cible (optionnel).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'outputDirectory',
                    'description': 'Dossier de sortie (défaut "reverse-design-backend", ou "reverse-design-bff" pour un BFF).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'auditProfile',
                    'description': '"bff" pour auditer un BFF (déduit de serviceIdOrCode s’il désigne un BFF).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'reverseSpecDirectory',
                    'description': 'Dossier reverse-spec/ de référence (optionnel).',
                    'required': false,
                  },
                  <String, Object?>{
                    'name': 'instructions',
                    'description': 'Consignes complémentaires (optionnel).',
                    'required': false,
                  },
                ],
              },
            ],
          }),
          sessionId: sessionId,
        );

      case 'prompts/get':
        final promptName = (params['name'] as String?)?.trim() ?? '';
        final rawPromptArgs = params['arguments'];
        final promptArgs = rawPromptArgs is Map
            ? Map<String, Object?>.from(
                rawPromptArgs.map((k, v) => MapEntry(k.toString(), v)),
              )
            : const <String, Object?>{};
        final builtPrompt = _buildMcpPromptGetResult(promptName, promptArgs);
        if (builtPrompt == null) {
          return (
            response: _jsonRpcError(
              id,
              -32602,
              'Prompt MCP inconnu : "$promptName".',
            ),
            sessionId: sessionId,
          );
        }
        return (
          response: _jsonRpcResult(id, builtPrompt),
          sessionId: sessionId,
        );

      default:
        return (
          response: _jsonRpcError(
            id,
            -32601,
            'Méthode MCP non supportée : $method',
          ),
          sessionId: sessionId,
        );
    }
  }

  String _buildServerInstructions() {
    final wsName = specController.workspaceMetadata?.name;
    final project = specController.project;
    final domainCount = specController.domainCatalog.domains.length;
    final modeParts = <String>[
      _config.allowMutatingTools ? 'écriture UI/Spec' : 'lecture seule UI/Spec',
      _config.allowReverseAutomationTools
          ? 'automatisation Reverse & Backend active'
          : 'automatisation Reverse & Backend en lecture seule',
    ];
    final wsPart = wsName != null && wsName.isNotEmpty
        ? 'Workspace actif : "$wsName". '
        : '';
    final projectPart = project != null
        ? 'Projet actif : "${project.name}" (id: ${project.id}). '
        : 'Aucun projet ouvert actuellement (utilisez list_workspace_projects ou les outils Design/ADR/Run). ';
    return 'Serveur MCP SpecForge (${modeParts.join(', ')}, $domainCount domaine(s) Design). '
        '$wsPart$projectPart'
        'Pour automatiser Reverse Spec / Reverse Design Backend : utilisez prepare_reverse_spec_audit '
        'ou prepare_reverse_design_backend_audit, validez avec validate_and_preview_*, puis importez '
        'avec import_* (ou list_saved_reverse_imports / replay_reverse_import pour rejouer sans IA). '
        'Lors de tout CRUD direct (upsert_design_*, delete_design_*, upsert_spec_business_rule), '
        'maintenez les dossiers reverse-design-backend/ et reverse-spec/ à jour sur disque '
        '(vérifiez syncedDirectories et linkedImportDirectories dans la réponse).';
  }

  /// Convertit [result] au format `tools/call`.
  ///
  /// Les consignes d'audit (`prompt`) sont livrées en Markdown brut, sans
  /// `structuredContent` : un client qui privilégie ce champ les afficherait
  /// en JSON échappé sur une seule ligne.
  static Map<String, Object?> _buildToolCallResult(VibeToolResult result) {
    const encoder = JsonEncoder.withIndent('  ');
    final data = result.data;
    final prompt = data['prompt'];
    if (prompt is String &&
        SpecForgeToolRegistry.reversePromptToolNames.contains(result.name)) {
      final metadata = <String, Object?>{
        for (final entry in data.entries)
          if (entry.key != 'prompt') entry.key: entry.value,
      };
      final header =
          '> **Consignes d’audit — partie ${data['part']}/${data['partsCount']}.** ${data['nextStep']}';
      return <String, Object?>{
        'content': <Map<String, Object?>>[
          <String, Object?>{
            'type': 'text',
            'text': '$header\n\n$prompt\n\n$header',
          },
          <String, Object?>{'type': 'text', 'text': encoder.convert(metadata)},
        ],
        'isError': result.isError,
      };
    }
    return <String, Object?>{
      'content': <Map<String, Object?>>[
        <String, Object?>{'type': 'text', 'text': encoder.convert(data)},
      ],
      'structuredContent': data,
      'isError': result.isError,
    };
  }

  Map<String, Object?>? _buildMcpPromptGetResult(
    String promptName,
    Map<String, Object?> args,
  ) {
    String argStr(String key) {
      final v = args[key];
      return v is String ? v.trim() : '';
    }

    if (promptName == 'reverse-spec-audit') {
      final ctx = collectReverseEngineeringPromptContext(
        catalog: specController.domainCatalog,
        companyGlossary: specController.companyGlossary,
        specProject: specController.project,
      );
      final promptText = buildReverseEngineeringPrompt(
        repository: argStr('repository'),
        revision: argStr('revision'),
        outputDirectory: argStr('outputDirectory'),
        includedPaths: argStr('includedPaths'),
        excludedPaths: argStr('excludedPaths'),
        instructions: argStr('instructions'),
        existingDomains: ctx.existingDomains,
        existingCapabilities: ctx.existingCapabilities,
        existingBoundedContexts: ctx.existingBoundedContexts,
        existingSystems: ctx.existingSystems,
        existingInitiatives: ctx.existingInitiatives,
        existingFeatures: ctx.existingFeatures,
        existingBusinessRules: ctx.existingBusinessRules,
        companyGlossaryTerms: ctx.companyGlossaryTerms,
      );
      return <String, Object?>{
        'description':
            'Prompt d’audit Reverse Spec contextualisé sur le workspace SpecForge actif.',
        'messages': <Map<String, Object?>>[
          <String, Object?>{
            'role': 'user',
            'content': <String, Object?>{
              'type': 'text',
              'text': promptText,
            },
          },
        ],
      };
    }

    if (promptName == 'reverse-design-backend-audit') {
      final catalog = specController.domainCatalog;
      final domRef = argStr('domainIdOrCode');
      final domain = domRef.isNotEmpty
          ? catalog.domains
                .where(
                  (d) =>
                      d.id == domRef ||
                      d.domainCode.toLowerCase() == domRef.toLowerCase() ||
                      d.name.trim().toLowerCase() == domRef.toLowerCase(),
                )
                .firstOrNull
          : specController.activeDesignDomain;
      final svcRef = argStr('serviceIdOrCode');
      final service = (domain != null && svcRef.isNotEmpty)
          ? catalog.backendServicesForDomain(domain.id).where((s) {
              return s.id == svcRef ||
                  s.serviceCode.toLowerCase() == svcRef.toLowerCase() ||
                  s.name.trim().toLowerCase() == svcRef.toLowerCase();
            }).firstOrNull
          : null;
      final ctx = collectReverseDesignBackendPromptContext(
        catalog: catalog,
        contextDomain: domain,
        contextService: service,
        specProject: specController.project,
      );
      final profile = argStr('auditProfile').toLowerCase();
      final isBff = profile.isEmpty
          ? service?.kind == DomainSystemKind.bff
          : profile == 'bff';
      final promptText = buildReverseDesignBackendPrompt(
        isBff: isBff,
        repository: argStr('repository'),
        revision: argStr('revision'),
        outputDirectory: argStr('outputDirectory').isEmpty && isBff
            ? defaultReverseDesignBffOutputDirectory
            : argStr('outputDirectory'),
        includedPaths: argStr('includedPaths'),
        excludedPaths: argStr('excludedPaths'),
        instructions: argStr('instructions'),
        targetDomainName: domain?.name ?? '',
        targetDomainCode: domain?.domainCode ?? '',
        targetServiceName: service?.name ?? '',
        targetServiceCode: service?.serviceCode ?? '',
        reverseSpecDirectory: argStr('reverseSpecDirectory'),
        existingValueObjects: ctx.existingValueObjects,
        existingSystems: ctx.existingSystems,
        existingBoundedContexts: ctx.existingBoundedContexts,
        existingApplicationFunctions: ctx.existingApplicationFunctions,
        existingContracts: ctx.existingContracts,
        specBusinessObjects: ctx.specBusinessObjects,
        specBusinessRules: ctx.specBusinessRules,
        specLexiconTerms: ctx.specLexiconTerms,
      );
      return <String, Object?>{
        'description':
            'Prompt d’audit Reverse Design — API Backend contextualisé.',
        'messages': <Map<String, Object?>>[
          <String, Object?>{
            'role': 'user',
            'content': <String, Object?>{
              'type': 'text',
              'text': promptText,
            },
          },
        ],
      };
    }

    return null;
  }

  VibeAppToolRegistry _buildLiveToolRegistry({required bool onlyEnabled}) {
    final codebaseRoots = _resolveCodebaseRoots();
    final allowedNames = onlyEnabled
        ? enabledToolDescriptors.map((d) => d.name).toSet()
        : allToolDescriptors.map((d) => d.name).toSet();
    final canMutateReverse = _config.allowReverseAutomationTools || !onlyEnabled;
    final canMutateGeneral = _config.allowMutatingTools || !onlyEnabled;

    return SpecForgeToolRegistry.build(
      readProject: () => specController.project,
      onUpdateProject: canMutateGeneral || canMutateReverse
          ? (updated) async {
              specController.ensureClosedFeaturesUntouched(updated);
              await specController.updateProject(updated);
            }
          : null,
      onNavigateStage: _config.allowMutatingTools || !onlyEnabled
          ? (stage) async {
              final current = specController.project;
              if (current == null) return;
              await specController.updateProject(
                current.moveToStage(stage),
                recordUndo: false,
              );
            }
          : null,
      onFocusObject: _config.allowMutatingTools || !onlyEnabled
          ? specController.focusBusinessObject
          : null,
      onFocusSelection: _config.allowMutatingTools || !onlyEnabled
          ? specController.focusBusinessSelection
          : null,
      onFocusEventStormFlow: _config.allowMutatingTools || !onlyEnabled
          ? specController.focusEventStormFlow
          : null,
      onFocusExampleStory: _config.allowMutatingTools || !onlyEnabled
          ? specController.focusExampleStory
          : null,
      onFilterBusinessObjects: _config.allowMutatingTools || !onlyEnabled
          ? specController.setBusinessObjectFilter
          : null,
      readCompanyGlossary: () => specController.companyGlossary,
      readGlossaryGovernance: () => specController.glossaryGovernance,
      readDomainCatalog: () => specController.domainCatalog,
      readModelPreferences: () => specController.modelPreferences,
      readEnterpriseRateCard: () => specController.enterpriseRateCard,
      onRunUxCoherenceAudit: (p) => UxCoherenceAnalyzer.analyze(
        p,
        companyGlossary: specController.companyGlossary,
      ),
      onFocusUxItem: _config.allowMutatingTools || !onlyEnabled
          ? ({stage, journeyId, routeId, screenId, documentId, zone}) {
              final current = specController.project;
              if (stage != null && current != null) {
                unawaited(
                  specController.updateProject(
                    current.copyWith(uxSpec: current.uxSpec.moveToStage(stage)),
                    recordUndo: false,
                  ),
                );
              }
              specController.focusUxItem(
                journeyId: journeyId,
                routeId: routeId,
                screenId: screenId,
                documentId: documentId,
                zone: zone,
              );
            }
          : null,
      onRunQaCoherenceAudit: (p) => QaCoherenceAnalyzer.analyze(
        p,
        companyGlossary: specController.companyGlossary,
      ),
      onFocusQaItem: _config.allowMutatingTools || !onlyEnabled
          ? ({stage, fixtureId, featureId, scenarioId, tddSuiteId}) {
              final current = specController.project;
              if (stage != null && current != null) {
                unawaited(
                  specController.updateProject(
                    current.copyWith(qaSpec: current.qaSpec.moveToStage(stage)),
                    recordUndo: false,
                  ),
                );
              }
              specController.focusQaItem(
                fixtureId: fixtureId,
                featureId: featureId,
                scenarioId: scenarioId,
                tddSuiteId: tddSuiteId,
              );
            }
          : null,
      onRunCostCoherenceAudit: CostCoherenceAnalyzer.analyze,
      onFocusCostItem: _config.allowMutatingTools || !onlyEnabled
          ? ({stage, profileId, wbsItemId, runItemId, riskItemId}) {
              final current = specController.project;
              if (stage != null && current != null) {
                unawaited(
                  specController.updateProject(
                    current.copyWith(
                      costSpec: current.costSpec.moveToStage(stage),
                    ),
                    recordUndo: false,
                  ),
                );
              }
              specController.focusCostItem(
                profileId: profileId,
                wbsItemId: wbsItemId,
                runItemId: runItemId,
                riskItemId: riskItemId,
              );
            }
          : null,
      readAdrCatalog: () => specController.adrCatalog,
      readAdrFocus: () => specController.adrFocusSnapshot,
      onFocusAdr: _config.allowMutatingTools || !onlyEnabled
          ? ({
              adrId,
              scope,
              updateScope = false,
              domainId,
              updateDomainId = false,
              kind,
              updateKind = false,
              status,
              updateStatus = false,
              category,
              updateCategory = false,
            }) {
              specController.focusAdr(
                adrId: adrId,
                scope: scope,
                updateScope: updateScope,
                domainId: domainId,
                updateDomainId: updateDomainId,
                kind: kind,
                updateKind: updateKind,
                status: status,
                updateStatus: updateStatus,
                category: category,
                updateCategory: updateCategory,
                fromAiTool: true,
              );
            }
          : null,
      readWorkspaceProjects: () => specController.recentProjects,
      onLoadWorkspaceProject: specController.loadWorkspaceProjectById,
      onHybridSearchWorkspace: specController.hybridSearchWorkspace,
      onFindSimilarWorkspaceItems: specController.findSimilarWorkspaceItems,
      readProjectSearchFilters: () => specController.projectSearchFilters,
      onApplyProjectSearchFilters: _config.allowMutatingTools || !onlyEnabled
          ? (next) => specController.updateProjectSearchFilters(
              next,
              fromAiTool: true,
            )
          : null,
      onOpenWorkspaceProject: _config.allowMutatingTools || !onlyEnabled
          ? (projectId, {destination = 'activate'}) async {
              await specController.openProject(projectId);
              return specController.project?.id == projectId;
            }
          : null,
      onRenameWorkspaceProject: _config.allowMutatingTools || !onlyEnabled
          ? ({projectId, required newName}) async {
              final targetId = projectId ?? specController.project?.id;
              if (targetId == null || targetId.trim().isEmpty) {
                return (
                  renamed: false,
                  previousName: '',
                  newName: newName.trim(),
                  projectId: '',
                );
              }
              final prev = specController.project?.id == targetId
                  ? specController.project!.name
                  : (specController.recentProjects
                            .where((p) => p.id == targetId)
                            .firstOrNull
                            ?.name ??
                        '');
              final ok = await specController.renameProject(
                projectId: targetId,
                name: newName,
              );
              return (
                renamed: ok,
                previousName: prev,
                newName: newName.trim(),
                projectId: targetId,
              );
            }
          : null,
      onUpdateDomainCatalog: canMutateGeneral || canMutateReverse
          ? specController.updateDomainCatalog
          : null,
      readActiveDesignDomainId: () => specController.activeDesignDomainId,
      readReverseImportHistory: () => specController.reverseImportHistory,
      onRecordReverseImport: canMutateReverse
          ? specController.recordReverseImportPath
          : null,
      onImportReverseSpecProject: canMutateReverse
          ? specController.importReverseSpecProject
          : null,
      onImportReverseSpecDesignCatalog: canMutateReverse
          ? specController.importReverseSpecDesignCatalog
          : null,
      reverseImportApprovals: _config.confirmReverseImports ? approvals : null,
      onSelectActiveDesignDomain: canMutateReverse
          ? specController.setActiveDesignDomainId
          : null,
      onSelectActiveDesignBackendService: canMutateReverse
          ? specController.setActiveDesignBackendServiceId
          : null,
      onModerateProjectArtifact: canMutateReverse
          ? specController.moderateReverseSpecArtifact
          : null,
      onApproveAllProjectArtifacts: canMutateReverse
          ? specController.approveAllReverseSpecArtifacts
          : null,
      onClearApprovedProjectArtifacts: canMutateReverse
          ? specController.clearApprovedReverseSpecArtifacts
          : null,
      onDismissProjectArtifact: canMutateReverse
          ? specController.dismissReverseSpecArtifact
          : null,
      onModerateDesignArtifact: canMutateReverse
          ? specController.moderateDesignReverseSpecArtifact
          : null,
      onApproveAllDesignArtifacts: canMutateReverse
          ? specController.approveAllDesignReverseSpecArtifacts
          : null,
      onClearApprovedDesignArtifacts: canMutateReverse
          ? specController.clearApprovedDesignReverseSpecArtifacts
          : null,
      onDismissDesignArtifact: canMutateReverse
          ? specController.dismissDesignReverseSpecArtifact
          : null,
      readContextMapFocus: () => specController.contextMapFocusSnapshot,
      readArchitecturePlanSnapshot: () =>
          specController.architecturePlanSnapshot,
      onFocusContextMap: _config.allowMutatingTools || !onlyEnabled
          ? ({
              stageName,
              domainId,
              updateDomainId = false,
              boundedContextId,
              updateBoundedContextId = false,
              strategicType,
              updateStrategicType = false,
              searchQuery,
              updateSearchQuery = false,
            }) {
              specController.focusContextMap(
                stageName: stageName,
                domainId: domainId,
                updateDomainId: updateDomainId,
                boundedContextId: boundedContextId,
                updateBoundedContextId: updateBoundedContextId,
                strategicType: strategicType,
                updateStrategicType: updateStrategicType,
                searchQuery: searchQuery,
                updateSearchQuery: updateSearchQuery,
                fromAiTool: true,
              );
            }
          : null,
      readRunCatalog: () => specController.runCatalog,
      readBuildCatalog: () =>
          specController.requestsCatalogFor(RequestsBacklogScope.build),
      readWorkshopCollabIndex: () => specController.workshopCollabIndex,
      readWorkshopCollabCache: () => specController.workshopCollabSessionsCache,
      codebaseRoots: codebaseRoots,
      toolNames: allowedNames,
      includeUxTools: true,
      includeQaTools: true,
      includeCostTools: true,
      includeAdrTools: true,
      includeProjectSearchTools: true,
      includeContextMapTools: true,
      includeDesignDeepTools: true,
      includeRunTools: true,
      includeRunRequestActionTools: false,
      includeCodebaseTools: codebaseRoots.any((r) => r.existsOnDisk),
      includeReverseAutomationTools: true,
      includeDesignBackendCrudTools: true,
    );
  }

  List<CodebaseSourceRoot> _resolveCodebaseRoots() {
    final links = specController.localCodebaseLinks;
    final rawPaths = <String>[
      ...links.serviceDirectories.values,
      for (final list in links.requestDirectories.values) ...list,
    ];
    if (rawPaths.isEmpty) return const <CodebaseSourceRoot>[];
    return LocalCodebaseLinksStore.fromRawPaths(rawPaths);
  }

  _ActiveMcpSession _getOrCreateSession(
    String? requestedId, {
    required String transport,
  }) {
    if (requestedId != null &&
        requestedId.isNotEmpty &&
        _sessions.containsKey(requestedId)) {
      return _sessions[requestedId]!;
    }
    final newId = (requestedId != null && requestedId.isNotEmpty)
        ? requestedId
        : generateSecureToken();
    final session = _ActiveMcpSession(
      sessionId: newId,
      transport: transport,
      connectedAt: DateTime.now().toUtc(),
    );
    _sessions[newId] = session;
    return session;
  }

  void _recordLog(SpecMcpCallLogEntry entry) {
    _callLog.insert(0, entry);
    if (_callLog.length > _maxCallLogEntries) {
      _callLog.removeRange(_maxCallLogEntries, _callLog.length);
    }
    if (!_disposed) {
      notifyListeners();
    }
  }

  bool _isAuthorized(HttpRequest request) {
    if (!_config.requireAuth) return true;
    final expected = _config.authToken.trim();
    if (expected.isEmpty) return true;
    final header = request.headers.value(HttpHeaders.authorizationHeader);
    if (header == null) return false;
    final trimmed = header.trim();
    if (!trimmed.toLowerCase().startsWith('bearer ')) return false;
    final provided = trimmed.substring(7).trim();
    return _constantTimeEquals(provided, expected);
  }

  static bool _constantTimeEquals(String a, String b) {
    if (a.length != b.length) return false;
    var diff = 0;
    for (var i = 0; i < a.length; i++) {
      diff |= a.codeUnitAt(i) ^ b.codeUnitAt(i);
    }
    return diff == 0;
  }

  static bool _isLocalOrigin(String origin) {
    final uri = Uri.tryParse(origin.trim());
    if (uri == null) return false;
    final host = uri.host.toLowerCase();
    return host == 'localhost' || host == '127.0.0.1' || host == '::1';
  }

  static Map<String, Object?> _jsonRpcResult(
    Object? id,
    Map<String, Object?> result,
  ) => <String, Object?>{'jsonrpc': '2.0', 'id': id, 'result': result};

  static Map<String, Object?> _jsonRpcError(
    Object? id,
    int code,
    String message,
  ) => <String, Object?>{
    'jsonrpc': '2.0',
    'id': id,
    'error': <String, Object?>{'code': code, 'message': message},
  };

  static void _writeJsonResponse(
    HttpResponse response,
    int statusCode,
    Object body,
  ) {
    response.statusCode = statusCode;
    response.headers.contentType = ContentType.json;
    response.write(jsonEncode(body));
    unawaited(response.close());
  }

  static String _formatPreviewJson(Map<String, Object?> data) {
    final encoded = const JsonEncoder.withIndent('  ').convert(data);
    if (encoded.length <= 4000) return encoded;
    return '${encoded.substring(0, 4000)}\n… (tronqué, ${encoded.length} caractères)';
  }

  static SpecMcpToolCategory _classifyCategory(String toolName) {
    if (SpecForgeToolRegistry.projectSearchToolNames.contains(toolName) ||
        SpecForgeToolRegistry.hybridSearchToolNames.contains(toolName)) {
      return SpecMcpToolCategory.workspace;
    }
    if (SpecForgeToolRegistry.adrToolNames.contains(toolName)) {
      return SpecMcpToolCategory.adr;
    }
    if (SpecForgeToolRegistry.uxToolNames.contains(toolName)) {
      return SpecMcpToolCategory.ux;
    }
    if (SpecForgeToolRegistry.qaToolNames.contains(toolName)) {
      return SpecMcpToolCategory.qa;
    }
    if (SpecForgeToolRegistry.costToolNames.contains(toolName)) {
      return SpecMcpToolCategory.cost;
    }
    if (SpecForgeToolRegistry.runToolNames.contains(toolName)) {
      return SpecMcpToolCategory.run;
    }
    if (SpecForgeToolRegistry.codebaseReadToolNames.contains(toolName)) {
      return SpecMcpToolCategory.codebase;
    }
    if (SpecForgeToolRegistry.workspaceGovernanceReadToolNames.contains(
      toolName,
    )) {
      return SpecMcpToolCategory.workspace;
    }
    if (SpecForgeToolRegistry.reverseAutomationToolNames.contains(toolName)) {
      return SpecMcpToolCategory.reverse;
    }
    if (SpecForgeToolRegistry.designBackendCrudOnlyToolNames.contains(
          toolName,
        ) ||
        SpecForgeToolRegistry.systemsCapabilitiesToolNames.contains(toolName) ||
        SpecForgeToolRegistry.contextMapWorkshopToolNames.contains(toolName) ||
        SpecForgeToolRegistry.designDeepReadToolNames.contains(toolName) ||
        toolName == 'list_design_domain_models') {
      return SpecMcpToolCategory.design;
    }
    return SpecMcpToolCategory.spec;
  }

  static bool _requiresActiveProject(
    String toolName,
    SpecMcpToolCategory category,
  ) {
    switch (category) {
      case SpecMcpToolCategory.workspace:
      case SpecMcpToolCategory.design:
      case SpecMcpToolCategory.adr:
      case SpecMcpToolCategory.run:
      case SpecMcpToolCategory.codebase:
        return false;
      case SpecMcpToolCategory.reverse:
        return toolName == 'sync_reverse_spec_directory';
      case SpecMcpToolCategory.spec:
        return toolName != 'get_debug_entries' &&
            toolName != 'validate_yaml_light_schema';
      case SpecMcpToolCategory.ux:
      case SpecMcpToolCategory.qa:
        return true;
      case SpecMcpToolCategory.cost:
        return toolName != 'get_enterprise_rate_card';
    }
  }

  @override
  void dispose() {
    _disposed = true;
    specController.removeListener(_onSpecControllerChanged);
    unawaited(stop());
    approvals.dispose();
    super.dispose();
  }
}

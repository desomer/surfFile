/// Vue interactive API Playground & Serveur HTTP local ([ApiPlaygroundView]) :
/// barre d'état et de contrôle du serveur TCP `127.0.0.1`, catalogue filtrable
/// des routes SCRUD/CQRS, compositeur de requêtes HTTP en processus, dialogue
/// OpenAPI 3.1.0 et journal de trafic temps réel.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../models/backend_domain_project.dart';
import '../../models/backend_overlay_config.dart';
import '../../models/domain_design_spec.dart';
import '../../services/http/backend_domain_http_router.dart';
import '../../services/http/backend_local_http_server.dart';

const JsonEncoder _prettyJson = JsonEncoder.withIndent('  ');

const List<String> _httpMethods = <String>[
  'GET',
  'POST',
  'PUT',
  'PATCH',
  'DELETE',
];

enum _EndpointFilter { all, scrud, cqrs }

Color _methodColor(String method) => switch (method.toUpperCase()) {
  'GET' => Colors.blue,
  'POST' => Colors.green,
  'PUT' => Colors.indigo,
  'PATCH' => Colors.orange,
  'DELETE' => Colors.red,
  _ => Colors.blueGrey,
};

Color _statusColor(int statusCode) {
  if (statusCode >= 200 && statusCode < 300) return Colors.green;
  if (statusCode >= 400 && statusCode < 500) return Colors.orange;
  if (statusCode >= 500) return Colors.red;
  return Colors.blueGrey;
}

String _formatBodyPretty(String rawBody) {
  final trimmed = rawBody.trim();
  if (trimmed.isEmpty) return '(Aucun corps)';
  try {
    return _prettyJson.convert(jsonDecode(trimmed));
  } on FormatException {
    return rawBody;
  }
}

Map<String, Object?> _sampleFromSchema(Map<String, Object?> schema) {
  final props = schema['properties'];
  if (props is! Map || props.isEmpty) return const <String, Object?>{};
  final out = <String, Object?>{};
  for (final entry in props.entries) {
    final key = '${entry.key}';
    final prop = entry.value;
    if (prop is! Map) {
      out[key] = 'sample';
      continue;
    }
    final enumVals = prop['enum'];
    if (enumVals is List && enumVals.isNotEmpty) {
      out[key] = enumVals.first;
      continue;
    }
    final rawType = prop['type'];
    final type = rawType is List
        ? rawType.whereType<String>().firstWhere(
            (t) => t != 'null',
            orElse: () => 'string',
          )
        : (rawType as String? ?? 'string');
    out[key] = switch (type) {
      'integer' => 1,
      'number' => 10.0,
      'boolean' => true,
      'array' => const <Object?>[],
      'object' => _sampleFromSchema(<String, Object?>{
        for (final e in prop.entries) '${e.key}': e.value,
      }),
      _ =>
        prop['format'] == 'date-time' ? '2026-01-15T10:00:00Z' : 'sample-$key',
    };
  }
  return out;
}

/// Atelier interactif de test des routes REST SCRUD et CQRS, de pilotage du
/// serveur HTTP local et d'inspection du trafic temps réel.
class ApiPlaygroundView extends StatefulWidget {
  /// Crée la vue API Playground pour [project], [router] et [httpServer].
  const ApiPlaygroundView({
    required this.project,
    required this.router,
    required this.httpServer,
    this.initialSelectedEndpointId,
    this.onUpdateServerConfig,
    this.onUpdateEndpointConfig,
    this.onToggleServer,
    super.key,
  });

  /// Projet de domaine complet courant (spécification Design et surcouche Backend).
  final BackendDomainProject project;

  /// Routeur HTTP métier en processus traitant les requêtes et le journal de trafic.
  final BackendDomainHttpRouter router;

  /// Serveur HTTP local `dart:io` exposant les routes sur une socket TCP.
  final BackendLocalHttpServer httpServer;

  /// Identifiant de l'endpoint sélectionné initialement.
  final String? initialSelectedEndpointId;

  /// Callback optionnel de mise à jour de la configuration [BackendServerConfig].
  final ValueChanged<BackendServerConfig>? onUpdateServerConfig;

  /// Callback optionnel de mise à jour d'un [BackendEndpointConfig].
  final ValueChanged<BackendEndpointConfig>? onUpdateEndpointConfig;

  /// Callback optionnel démarrant ou arrêtant le serveur HTTP local.
  final Future<void> Function()? onToggleServer;

  @override
  State<ApiPlaygroundView> createState() => _ApiPlaygroundViewState();
}

class _ApiPlaygroundViewState extends State<ApiPlaygroundView> {
  late BackendOverlayConfig _overlay;
  late final TextEditingController _portController;
  late final TextEditingController _pathController;
  late final TextEditingController _expectedVersionController;
  late final TextEditingController _bodyController;

  _EndpointFilter _kindFilter = _EndpointFilter.all;
  String? _selectedRouteId;
  String _selectedMethod = 'GET';
  int? _selectedScenarioIndex;
  bool _sending = false;
  bool _togglingServer = false;

  BackendHttpResponse? _lastResponse;
  int? _lastDurationMs;
  String? _serverBannerError;

  String get _cleanApiPrefix {
    final raw = _overlay.server.apiPrefix.trim();
    if (raw.isEmpty || raw == '/') return '';
    final withSlash = raw.startsWith('/') ? raw : '/$raw';
    return withSlash.replaceAll(RegExp(r'/+$'), '');
  }

  String get _healthPath => '$_cleanApiPrefix/health';
  String get _openApiPath => '$_cleanApiPrefix/openapi.json';

  @override
  void initState() {
    super.initState();
    _overlay = widget.project.overlay;
    _portController = TextEditingController(text: '${_overlay.server.port}');
    _pathController = TextEditingController();
    _expectedVersionController = TextEditingController();
    _bodyController = TextEditingController();

    final initialId =
        widget.initialSelectedEndpointId ??
        _overlay.endpoints.firstOrNull?.id ??
        'system:health';
    _applyRouteSelection(initialId);
  }

  @override
  void didUpdateWidget(covariant ApiPlaygroundView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.project.overlay != widget.project.overlay) {
      _overlay = widget.project.overlay;
      final nextPort = '${_overlay.server.port}';
      if (_portController.text != nextPort) {
        _portController.text = nextPort;
      }
    }
    if (oldWidget.initialSelectedEndpointId !=
            widget.initialSelectedEndpointId &&
        widget.initialSelectedEndpointId != null) {
      _applyRouteSelection(widget.initialSelectedEndpointId!);
    } else if (oldWidget.project.domainCode != widget.project.domainCode) {
      _applyRouteSelection(
        _overlay.endpoints.firstOrNull?.id ?? 'system:health',
      );
    }
  }

  @override
  void dispose() {
    _portController.dispose();
    _pathController.dispose();
    _expectedVersionController.dispose();
    _bodyController.dispose();
    super.dispose();
  }

  BackendEndpointConfig? get _selectedEndpoint {
    final id = _selectedRouteId;
    if (id == null || id.startsWith('system:')) return null;
    return _overlay.findEndpointById(id);
  }

  ImportedUseCaseSpec? get _selectedUseCase {
    final ep = _selectedEndpoint;
    if (ep?.useCaseId == null) return null;
    return widget.project.designSpec.findUseCaseById(ep!.useCaseId!);
  }

  Map<String, Object?> _defaultPayloadForEndpoint(BackendEndpointConfig ep) {
    final uc = ep.useCaseId != null
        ? widget.project.designSpec.findUseCaseById(ep.useCaseId!)
        : null;
    if (uc != null && uc.inputJsonSchema.isNotEmpty) {
      return _sampleFromSchema(uc.inputJsonSchema);
    }
    if (ep.inputContractEntryId != null) {
      final contract = widget.project.designSpec.findContractById(
        ep.inputContractEntryId!,
      );
      if (contract != null) {
        return widget.router.provisionedBackend.generateSampleEntity(contract);
      }
    }
    return const <String, Object?>{};
  }

  void _applyRouteSelection(String routeId) {
    _selectedRouteId = routeId;
    _selectedScenarioIndex = null;
    _expectedVersionController.clear();
    if (routeId == 'system:health') {
      _selectedMethod = 'GET';
      _pathController.text = _healthPath;
      _bodyController.clear();
      return;
    }
    if (routeId == 'system:openapi') {
      _selectedMethod = 'GET';
      _pathController.text = _openApiPath;
      _bodyController.clear();
      return;
    }
    final ep = _overlay.findEndpointById(routeId);
    if (ep == null) {
      _selectedRouteId = 'system:health';
      _selectedMethod = 'GET';
      _pathController.text = _healthPath;
      _bodyController.clear();
      return;
    }
    _selectedMethod = ep.method;
    _pathController.text = ep.path;
    if (_selectedMethod == 'GET' || _selectedMethod == 'DELETE') {
      _bodyController.clear();
    } else {
      _bodyController.text = _prettyJson.convert(
        _defaultPayloadForEndpoint(ep),
      );
    }
  }

  void _applyScenarioPreset(ImportedUseCaseSpec uc, int? scenarioIdx) {
    setState(() {
      _selectedScenarioIndex = scenarioIdx;
      var payload = _sampleFromSchema(uc.inputJsonSchema);
      if (scenarioIdx != null &&
          scenarioIdx >= 0 &&
          scenarioIdx < uc.scenarios.length) {
        final sc = uc.scenarios[scenarioIdx];
        final embedded = sc['input'] ?? sc['payload'];
        if (embedded is Map) {
          payload = <String, Object?>{
            for (final e in embedded.entries) '${e.key}': e.value,
          };
        } else if (sc['when'] is String) {
          final rawWhen = (sc['when'] as String).trim();
          if (rawWhen.startsWith('{') && rawWhen.endsWith('}')) {
            try {
              final parsed = jsonDecode(rawWhen);
              if (parsed is Map) {
                payload = <String, Object?>{
                  for (final e in parsed.entries) '${e.key}': e.value,
                };
              }
            } on FormatException {
              // Conserve le payload synthétisé depuis inputJsonSchema.
            }
          }
        }
      }
      if (_selectedMethod == 'GET') {
        final basePath = _selectedEndpoint?.path ?? _pathController.text;
        if (payload.isEmpty) {
          _pathController.text = basePath;
        } else {
          final qp = <String, String>{
            for (final e in payload.entries)
              if (e.value != null && e.value is! Map && e.value is! List)
                e.key: '${e.value}',
          };
          _pathController.text = Uri(
            path: basePath,
            queryParameters: qp.isEmpty ? null : qp,
          ).toString();
        }
      } else {
        _bodyController.text = _prettyJson.convert(payload);
      }
    });
  }

  void _updateServerConfig(BackendServerConfig nextServer) {
    try {
      nextServer.validate();
    } on FormatException {
      return;
    }
    final nextOverlay = _overlay.copyWith(server: nextServer);
    setState(() => _overlay = nextOverlay);
    widget.router.provisionedBackend.updateConfiguration(overlay: nextOverlay);
    widget.onUpdateServerConfig?.call(nextServer);
  }

  void _commitPortField(String raw) {
    final parsed = int.tryParse(raw.trim());
    if (parsed == null || parsed < 0 || parsed > 65535) return;
    if (parsed == _overlay.server.port) return;
    _updateServerConfig(_overlay.server.copyWith(port: parsed));
  }

  void _toggleEndpointEnabled(BackendEndpointConfig ep, bool enabled) {
    final updated = ep.copyWith(enabled: enabled);
    final nextEndpoints = <BackendEndpointConfig>[
      for (final item in _overlay.endpoints)
        if (item.id == ep.id) updated else item,
    ];
    final nextOverlay = _overlay.copyWith(endpoints: nextEndpoints);
    setState(() => _overlay = nextOverlay);
    widget.router.provisionedBackend.updateConfiguration(overlay: nextOverlay);
    widget.onUpdateEndpointConfig?.call(updated);
  }

  Future<void> _handleToggleServer() async {
    if (_togglingServer) return;
    _commitPortField(_portController.text);
    setState(() {
      _togglingServer = true;
      _serverBannerError = null;
    });
    try {
      if (widget.onToggleServer != null) {
        await widget.onToggleServer!();
      } else if (widget.httpServer.isRunning) {
        await widget.httpServer.stop();
      } else {
        await widget.httpServer.start(
          host: _overlay.server.host,
          port: _overlay.server.port,
        );
      }
    } on Object catch (error) {
      if (mounted) {
        setState(() => _serverBannerError = error.toString());
      }
    } finally {
      if (mounted) {
        setState(() => _togglingServer = false);
      }
    }
  }

  Future<void> _showOpenApiDialog() async {
    final spec = widget.router.buildOpenApiSpec(
      serverUriOverride: widget.httpServer.baseUri,
    );
    final formatted = _prettyJson.convert(spec);
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('OpenAPI 3.1.0 ($_openApiPath)'),
        content: SizedBox(
          width: 680,
          height: 460,
          child: SingleChildScrollView(
            child: SelectableText(
              formatted,
              style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
            ),
          ),
        ),
        actions: <Widget>[
          TextButton.icon(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: formatted));
              ScaffoldMessenger.maybeOf(context)?.showSnackBar(
                const SnackBar(
                  content: Text('Spécification OpenAPI 3.1 copiée.'),
                ),
              );
            },
            icon: const Icon(Icons.copy_rounded, size: 16),
            label: const Text('Copier JSON'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Fermer'),
          ),
        ],
      ),
    );
  }

  Future<void> _sendRequest() async {
    if (_sending) return;
    final rawPath = _pathController.text.trim();
    final normalized = rawPath.isEmpty
        ? '/'
        : (rawPath.startsWith('/') ? rawPath : '/$rawPath');
    final host = widget.httpServer.boundHost ?? _overlay.server.host;
    final port = widget.httpServer.boundPort ?? _overlay.server.port;
    final uri = Uri.parse('http://$host:$port$normalized');

    final headers = <String, String>{};
    final rawBody = _bodyController.text.trim();
    final sendBody = (_selectedMethod == 'GET' || rawBody.isEmpty)
        ? null
        : rawBody;
    if (sendBody != null) {
      headers['Content-Type'] = 'application/json';
    }
    final expectedVer = _expectedVersionController.text.trim();
    if (expectedVer.isNotEmpty) {
      headers['X-Expected-Version'] = expectedVer;
    }

    setState(() => _sending = true);
    final sw = Stopwatch()..start();
    final response = await widget.router.handle(
      BackendHttpRequest(
        method: _selectedMethod,
        uri: uri,
        headers: headers,
        body: sendBody,
      ),
    );
    sw.stop();
    if (!mounted) return;
    setState(() {
      _sending = false;
      _lastResponse = response;
      _lastDurationMs = sw.elapsedMilliseconds;
    });
  }

  void _inspectTrafficEntry(BackendHttpTrafficEntry entry) {
    setState(() {
      if (_httpMethods.contains(entry.method)) {
        _selectedMethod = entry.method;
      }
      _pathController.text = entry.query.isEmpty
          ? entry.path
          : '${entry.path}?${entry.query}';
      _bodyController.text = entry.requestBody ?? '';
      _lastResponse = BackendHttpResponse(
        statusCode: entry.statusCode,
        body: entry.responseBody ?? '',
      );
      _lastDurationMs = entry.durationMs;
    });
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _buildTopServerBar(context),
        const Divider(height: 1),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final maxWidth = constraints.maxWidth;
              if (maxWidth < 560) {
                return SingleChildScrollView(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: <Widget>[
                      SizedBox(height: 250, child: _buildLeftEndpointsPane()),
                      const Divider(height: 1),
                      SizedBox(height: 440, child: _buildCenterComposerPane()),
                      const Divider(height: 1),
                      SizedBox(height: 300, child: _buildRightTrafficPane()),
                    ],
                  ),
                );
              }
              final leftWidth = maxWidth >= 1040
                  ? 290.0
                  : (maxWidth * 0.28).clamp(180.0, 290.0);
              final rightWidth = maxWidth >= 1040
                  ? 320.0
                  : (maxWidth * 0.31).clamp(200.0, 320.0);
              return Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  SizedBox(width: leftWidth, child: _buildLeftEndpointsPane()),
                  const VerticalDivider(width: 1),
                  Expanded(child: _buildCenterComposerPane()),
                  const VerticalDivider(width: 1),
                  SizedBox(width: rightWidth, child: _buildRightTrafficPane()),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildTopServerBar(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return ListenableBuilder(
      listenable: widget.httpServer,
      builder: (context, _) {
        final running = widget.httpServer.isRunning;
        final liveUrl =
            'http://${widget.httpServer.boundHost ?? _overlay.server.host}:${widget.httpServer.boundPort ?? _overlay.server.port}';
        return Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Wrap(
            spacing: 10,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 6,
                ),
                decoration: BoxDecoration(
                  color: running
                      ? Colors.green.withValues(alpha: 0.15)
                      : colors.surfaceContainerHighest,
                  borderRadius: BorderRadius.circular(20),
                ),
                child: Text(
                  running ? 'En écoute sur $liveUrl' : 'Serveur arrêté',
                  style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: running ? Colors.green.shade700 : colors.onSurface,
                  ),
                ),
              ),
              SizedBox(
                width: 86,
                child: TextField(
                  controller: _portController,
                  enabled: !running,
                  keyboardType: TextInputType.number,
                  onSubmitted: _commitPortField,
                  onChanged: _commitPortField,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Port',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              FilterChip(
                label: const Text('CORS'),
                selected: _overlay.server.enableCors,
                onSelected: (val) => _updateServerConfig(
                  _overlay.server.copyWith(enableCors: val),
                ),
              ),
              FilledButton.tonalIcon(
                key: const ValueKey('playground-toggle-server-btn'),
                onPressed: _togglingServer ? null : _handleToggleServer,
                icon: Icon(
                  running ? Icons.stop_circle_outlined : Icons.play_arrow,
                  size: 18,
                ),
                label: Text(
                  running ? 'Arrêter le serveur' : 'Démarrer le serveur',
                ),
              ),
              OutlinedButton.icon(
                key: const ValueKey('playground-openapi-btn'),
                onPressed: _showOpenApiDialog,
                icon: const Icon(Icons.description_outlined, size: 16),
                label: const Text('Voir OpenAPI 3.1'),
              ),
              if (_serverBannerError != null)
                Text(
                  _serverBannerError!,
                  style: TextStyle(color: colors.error, fontSize: 12),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildLeftEndpointsPane() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final filtered = _overlay.endpoints
        .where((ep) {
          return switch (_kindFilter) {
            _EndpointFilter.all => true,
            _EndpointFilter.scrud =>
              ep.kind == BackendEndpointKind.scrudCollection,
            _EndpointFilter.cqrs =>
              ep.kind == BackendEndpointKind.cqrsCommand ||
                  ep.kind == BackendEndpointKind.cqrsQuery,
          };
        })
        .toList(growable: false);

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 10, 12, 8),
          child: Wrap(
            spacing: 6,
            runSpacing: 6,
            children: <Widget>[
              ChoiceChip(
                label: const Text('Tous'),
                selected: _kindFilter == _EndpointFilter.all,
                onSelected: (_) =>
                    setState(() => _kindFilter = _EndpointFilter.all),
              ),
              ChoiceChip(
                label: const Text('SCRUD'),
                selected: _kindFilter == _EndpointFilter.scrud,
                onSelected: (_) =>
                    setState(() => _kindFilter = _EndpointFilter.scrud),
              ),
              ChoiceChip(
                label: const Text('CQRS'),
                selected: _kindFilter == _EndpointFilter.cqrs,
                onSelected: (_) =>
                    setState(() => _kindFilter = _EndpointFilter.cqrs),
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: ListView(
            children: <Widget>[
              if (_kindFilter == _EndpointFilter.all) ...[
                _buildSystemEndpointTile(
                  id: 'system:health',
                  path: _healthPath,
                  summary: 'Sonde de santé',
                  colors: colors,
                ),
                _buildSystemEndpointTile(
                  id: 'system:openapi',
                  path: _openApiPath,
                  summary: 'Document OpenAPI 3.1',
                  colors: colors,
                ),
                const Divider(height: 1),
              ],
              for (final ep in filtered)
                ListTile(
                  dense: true,
                  selected: _selectedRouteId == ep.id,
                  selectedTileColor: colors.primaryContainer.withValues(
                    alpha: 0.45,
                  ),
                  leading: _buildMethodBadge(ep.method),
                  title: Text(
                    ep.path,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontFamily: 'Consolas',
                      fontSize: 12,
                    ),
                  ),
                  subtitle: Text(
                    ep.summary.isNotEmpty ? ep.summary : ep.kind.label,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.bodySmall?.copyWith(fontSize: 11),
                  ),
                  trailing: Switch(
                    value: ep.enabled,
                    onChanged: (val) => _toggleEndpointEnabled(ep, val),
                  ),
                  onTap: () => setState(() => _applyRouteSelection(ep.id)),
                ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildSystemEndpointTile({
    required String id,
    required String path,
    required String summary,
    required ColorScheme colors,
  }) => ListTile(
    dense: true,
    selected: _selectedRouteId == id,
    selectedTileColor: colors.primaryContainer.withValues(alpha: 0.45),
    leading: _buildMethodBadge('GET'),
    title: Text(
      path,
      style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
    ),
    subtitle: Text(summary, style: const TextStyle(fontSize: 11)),
    onTap: () => setState(() => _applyRouteSelection(id)),
  );

  Widget _buildMethodBadge(String method) {
    final color = _methodColor(method);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(4),
      ),
      child: Text(
        method,
        style: TextStyle(
          fontFamily: 'Consolas',
          fontSize: 10.5,
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildCenterComposerPane() {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final uc = _selectedUseCase;
    final ep = _selectedEndpoint;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Row(
            children: <Widget>[
              DropdownButton<String>(
                value: _selectedMethod,
                items: <DropdownMenuItem<String>>[
                  for (final m in _httpMethods)
                    DropdownMenuItem<String>(value: m, child: Text(m)),
                ],
                onChanged: (next) {
                  if (next == null) return;
                  setState(() {
                    _selectedMethod = next;
                    if (ep != null &&
                        next != 'GET' &&
                        next != 'DELETE' &&
                        _bodyController.text.trim().isEmpty) {
                      _bodyController.text = _prettyJson.convert(
                        _defaultPayloadForEndpoint(ep),
                      );
                    }
                  });
                },
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const ValueKey('playground-path-field'),
                  controller: _pathController,
                  style: const TextStyle(fontFamily: 'Consolas', fontSize: 13),
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'Chemin / Query URL',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                key: const ValueKey('playground-send-btn'),
                onPressed: _sending ? null : _sendRequest,
                icon: const Icon(Icons.send_rounded, size: 16),
                label: const Text('Envoyer'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              SizedBox(
                width: 190,
                child: TextField(
                  controller: _expectedVersionController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    isDense: true,
                    labelText: 'X-Expected-Version (opt.)',
                    border: OutlineInputBorder(),
                  ),
                ),
              ),
              if (uc != null) ...[
                ActionChip(
                  label: const Text('Payload schéma'),
                  onPressed: () => _applyScenarioPreset(uc, null),
                ),
                for (var i = 0; i < uc.scenarios.length; i++)
                  ChoiceChip(
                    label: Text(
                      (uc.scenarios[i]['title'] as String?)
                                  ?.trim()
                                  .isNotEmpty ==
                              true
                          ? (uc.scenarios[i]['title'] as String).trim()
                          : 'Scénario ${i + 1}',
                    ),
                    selected: _selectedScenarioIndex == i,
                    onSelected: (_) => _applyScenarioPreset(uc, i),
                  ),
              ],
            ],
          ),
          if (uc != null &&
              _selectedScenarioIndex != null &&
              _selectedScenarioIndex! < uc.scenarios.length) ...[
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: colors.surfaceContainerLow,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                'Given: ${uc.scenarios[_selectedScenarioIndex!]['given'] ?? '-'} | '
                'When: ${uc.scenarios[_selectedScenarioIndex!]['when'] ?? '-'} | '
                'Then: ${uc.scenarios[_selectedScenarioIndex!]['then'] ?? '-'}',
                style: theme.textTheme.bodySmall,
              ),
            ),
          ],
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('playground-body-field'),
            controller: _bodyController,
            minLines: 5,
            maxLines: 8,
            style: const TextStyle(fontFamily: 'Consolas', fontSize: 12.5),
            decoration: const InputDecoration(
              labelText: 'Corps JSON de requête',
              alignLabelWithHint: true,
              border: OutlineInputBorder(),
            ),
          ),
          const SizedBox(height: 14),
          _buildResponseCard(theme, colors),
        ],
      ),
    );
  }

  Widget _buildResponseCard(ThemeData theme, ColorScheme colors) {
    final resp = _lastResponse;
    if (resp == null) {
      return Text(
        'Cliquez sur « Envoyer » pour exécuter la requête en processus.',
        style: theme.textTheme.bodySmall,
      );
    }
    final badgeColor = _statusColor(resp.statusCode);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Chip(
                visualDensity: VisualDensity.compact,
                backgroundColor: badgeColor.withValues(alpha: 0.16),
                label: Text(
                  'HTTP ${resp.statusCode}',
                  style: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: badgeColor,
                  ),
                ),
              ),
              if (_lastDurationMs != null)
                Text('$_lastDurationMs ms', style: theme.textTheme.labelMedium),
              for (final h in resp.headers.entries)
                Text(
                  '${h.key}: ${h.value}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontFamily: 'Consolas',
                  ),
                ),
            ],
          ),
          const Divider(height: 16),
          SelectableText(
            _formatBodyPretty(resp.body),
            style: const TextStyle(fontFamily: 'Consolas', fontSize: 12),
          ),
        ],
      ),
    );
  }

  Widget _buildRightTrafficPane() {
    final theme = Theme.of(context);
    return ListenableBuilder(
      listenable: widget.router,
      builder: (context, _) {
        final entries = widget.router.trafficLog.reversed.toList(
          growable: false,
        );
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 8, 8, 6),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Trafic HTTP (${entries.length})',
                      style: theme.textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  TextButton.icon(
                    key: const ValueKey('playground-clear-traffic-btn'),
                    onPressed: entries.isEmpty
                        ? null
                        : widget.router.clearTrafficLog,
                    icon: const Icon(Icons.delete_sweep_outlined, size: 16),
                    label: const Text('Vider'),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: entries.isEmpty
                  ? Center(
                      child: Text(
                        'Aucune requête enregistrée.',
                        style: theme.textTheme.bodySmall,
                      ),
                    )
                  : ListView.separated(
                      itemCount: entries.length,
                      separatorBuilder: (_, _) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final item = entries[index];
                        final color = _statusColor(item.statusCode);
                        return ListTile(
                          dense: true,
                          leading: Text(
                            '${item.statusCode}',
                            style: TextStyle(
                              fontFamily: 'Consolas',
                              fontWeight: FontWeight.w700,
                              color: color,
                            ),
                          ),
                          title: Text(
                            '${item.method} ${item.path}',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Consolas',
                              fontSize: 12,
                            ),
                          ),
                          trailing: Text(
                            '${item.durationMs} ms',
                            style: theme.textTheme.labelSmall,
                          ),
                          onTap: () => _inspectTrafficEntry(item),
                        );
                      },
                    ),
            ),
          ],
        );
      },
    );
  }
}

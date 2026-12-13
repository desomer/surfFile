/// Modèles immuables de machines à états / statecharts au format standard
/// **XState v5 JSON** ([AppStateMachineCatalog], [StateMachineConfig],
/// [StateNodeConfig], [StateTransitionConfig], [RouteGuardBinding]).
///
/// Représente à plat par identifiant les machines à états applicatives et les
/// gardes de navigation (`canActivate`, `canDeactivate`, `resolve`) persistées
/// dans `Appearance.stateMachines`. Compatible avec l'import/export W3C SCXML
/// (`ScxmlCodec`) et les patches incrémentaux Vibe IA (`AppearanceCodec`).
library;

import 'package:flutter/foundation.dart'
    show immutable, listEquals, mapEquals;

const Object _keepValue = Object();

final RegExp _stateMachineIdPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_.-]{0,63}$');
final RegExp _stateNodeIdPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_-]{0,63}$');

Object? _freezeJsonValue(Object? value) {
  if (value is Map) {
    return Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in value.entries)
        entry.key.toString(): _freezeJsonValue(entry.value),
    });
  }
  if (value is List) {
    return List<Object?>.unmodifiable(<Object?>[
      for (final item in value) _freezeJsonValue(item),
    ]);
  }
  return value;
}

Map<String, Object?> _freezeJsonMap(Map<String, Object?> source) =>
    Map<String, Object?>.unmodifiable(<String, Object?>{
      for (final entry in source.entries)
        entry.key: _freezeJsonValue(entry.value),
    });

bool _deepJsonEquals(Object? a, Object? b) {
  if (identical(a, b)) return true;
  if (a is Map && b is Map) {
    if (a.length != b.length) return false;
    for (final entry in a.entries) {
      if (!b.containsKey(entry.key) ||
          !_deepJsonEquals(entry.value, b[entry.key])) {
        return false;
      }
    }
    return true;
  }
  if (a is List && b is List) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!_deepJsonEquals(a[i], b[i])) return false;
    }
    return true;
  }
  return a == b;
}

int _deepJsonHash(Object? value) {
  if (value is Map) {
    return Object.hashAllUnordered(<int>[
      for (final entry in value.entries)
        Object.hash(entry.key, _deepJsonHash(entry.value)),
    ]);
  }
  if (value is List) {
    return Object.hashAll(<int>[for (final item in value) _deepJsonHash(item)]);
  }
  return value.hashCode;
}

/// Type structurel d'un nœud d'état conforme au standard XState v5 / SCXML.
enum StateNodeType {
  /// État simple sans sous-états.
  atomic('atomic', 'Atomique'),

  /// État composite contenant des sous-états exclusifs et un état initial.
  compound('compound', 'Composite'),

  /// État parallèle dont toutes les régions enfants sont actives simultanément.
  parallel('parallel', 'Parallèle'),

  /// État terminal (aucune transition sortante attendue).
  finalNode('final', 'Final');

  /// Construit un type structurel d'état.
  const StateNodeType(this.jsonName, this.label);

  /// Nom canonique XState v5 / SCXML (`atomic`, `compound`, `parallel`, `final`).
  final String jsonName;

  /// Libellé français pour l'éditeur.
  final String label;

  /// Résout un [StateNodeType] depuis sa représentation JSON.
  static StateNodeType fromJson(Object? raw) {
    if (raw == null) return StateNodeType.atomic;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in StateNodeType.values) {
        if (value.jsonName == norm || value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    throw FormatException('Type de nœud d’état invalide : $raw.');
  }
}

/// Nature sémantique front-end d'un état (stockée dans `meta.kind`).
enum StateSemanticKind {
  /// État stable d'écran ou de flux (ex. `idle`, `authenticated`, `dashboard`).
  stable('stable', 'Stable'),

  /// État transitoire borné dans le temps (ex. `submitting_credentials`, `loading_context`).
  transient('transient', 'Transitoire'),

  /// État d'erreur ou d'expiration récupérable (ex. `auth_error`, `timed_out`).
  error('error', 'Erreur / Timeout'),

  /// État d'interception / confirmation utilisateur (ex. `confirming_exit`).
  confirming('confirming', 'Confirmation / Garde');

  /// Construit une nature sémantique d'état.
  const StateSemanticKind(this.jsonName, this.label);

  /// Nom canonique sérialisé dans `meta.kind`.
  final String jsonName;

  /// Libellé français affiché dans l'éditeur.
  final String label;

  /// Résout une nature sémantique depuis JSON (défaut [stable]).
  static StateSemanticKind fromJson(Object? raw) {
    if (raw == null) return StateSemanticKind.stable;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in StateSemanticKind.values) {
        if (value.jsonName == norm || value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    return StateSemanticKind.stable;
  }
}

/// Nature d'une garde nommée dans une machine à états.
enum StateGuardKind {
  /// Expression booléenne sur le `context` et le payload d'événement (ex. `context.attempts < 3`).
  contextExpression('contextExpression', 'Expression de contexte'),

  /// Vérification d'un attribut dans un repository JSON.
  repositoryBinding('repositoryBinding', 'Attribut de repository'),

  /// Vérification de la valeur d'un composant monté.
  componentValue('componentValue', 'Valeur de composant'),

  /// Expression JavaScript évaluée via QuickJS `(context, event) => bool`.
  jsExpression('jsExpression', 'Expression JavaScript');

  /// Construit un type de garde.
  const StateGuardKind(this.jsonName, this.label);

  /// Nom JSON canonique.
  final String jsonName;

  /// Libellé français.
  final String label;

  /// Résout un [StateGuardKind] depuis JSON.
  static StateGuardKind fromJson(Object? raw) {
    if (raw == null) return StateGuardKind.contextExpression;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in StateGuardKind.values) {
        if (value.jsonName.toLowerCase() == norm ||
            value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    throw FormatException('Type de garde invalide : $raw.');
  }
}

/// Type d'acteur asynchrone invoqué par un état (`invoke`).
enum StateActorKind {
  /// Acteur simulé temporisé (idéal pour prototypage, démos et simulateur).
  delayMock('delayMock', 'Simulation temporisée'),

  /// Appel d'une Datasource configurée dans SuperDesigner.
  datasource('datasource', 'Datasource'),

  /// Appel d'un DataProvider HTTP configuré dans SuperDesigner.
  httpProvider('httpProvider', 'Provider HTTP'),

  /// Script JavaScript exécuté via QuickJS retournant un résultat ou une erreur.
  jsAsync('jsAsync', 'Script JavaScript');

  /// Construit un type d'acteur.
  const StateActorKind(this.jsonName, this.label);

  /// Nom JSON canonique.
  final String jsonName;

  /// Libellé français.
  final String label;

  /// Résout un [StateActorKind] depuis JSON.
  static StateActorKind fromJson(Object? raw) {
    if (raw == null) return StateActorKind.delayMock;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in StateActorKind.values) {
        if (value.jsonName.toLowerCase() == norm ||
            value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    throw FormatException('Type d’acteur invalide : $raw.');
  }
}

/// Type d'action exécutée en `entry`, `exit` ou sur une transition.
enum StateActionKind {
  /// Met à jour une ou plusieurs clés du `context` (XState `assign`).
  assign('assign', 'Assigner au contexte'),

  /// Déclenche une navigation vers une route (`pagePath`).
  navigate('navigate', 'Naviguer vers une page'),

  /// Surcharge runtime `disabled` / `readOnly` d'un composant.
  setComponentState('setComponentState', 'Changer état composant'),

  /// Surcharge runtime de visibilité d'un composant.
  setComponentVisibility('setComponentVisibility', 'Changer visibilité'),

  /// Publie un événement sur le [SuperEventBus].
  emitEvent('emitEvent', 'Émettre événement bus'),

  /// Affiche un message utilisateur (SnackBar).
  showMessage('showMessage', 'Afficher message'),

  /// Écrit une valeur dans un repository JSON.
  writeRepository('writeRepository', 'Écrire dans repository'),

  /// Exécute un script JavaScript QuickJS.
  runJavaScript('runJavaScript', 'Exécuter JavaScript'),

  /// Envoie un événement vers une autre machine à états (`sendTo`).
  sendTo('sendTo', 'Envoyer à une machine');

  /// Construit un type d'action.
  const StateActionKind(this.jsonName, this.label);

  /// Nom canonique XState v5.
  final String jsonName;

  /// Libellé français.
  final String label;

  /// Résout un [StateActionKind] depuis JSON.
  static StateActionKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in StateActionKind.values) {
        if (value.jsonName.toLowerCase() == norm ||
            value.name.toLowerCase() == norm) {
          return value;
        }
      }
      switch (norm) {
        case 'gotopage':
        case 'redirect':
          return StateActionKind.navigate;
        case 'setstate':
          return StateActionKind.setComponentState;
        case 'setvisibility':
          return StateActionKind.setComponentVisibility;
        case 'raise':
        case 'send':
          return StateActionKind.sendTo;
      }
    }
    throw FormatException('Type d’action de machine invalide : $raw.');
  }
}

/// Moment du cycle de vie de navigation intercepté par une garde de route.
enum RouteGuardPhase {
  /// Garde d'entrée : vérifie le droit d'accès avant d'ouvrir la route cible.
  canActivate('canActivate', 'Entrée (canActivate)'),

  /// Garde de sortie : intercepte le départ de la route courante (ex. formulaire modifié).
  canDeactivate('canDeactivate', 'Sortie (canDeactivate)'),

  /// Garde de résolution : attend le chargement de données critiques avant de finaliser.
  resolve('resolve', 'Résolution (resolve)');

  /// Construit une phase de garde de route.
  const RouteGuardPhase(this.jsonName, this.label);

  /// Nom canonique JSON.
  final String jsonName;

  /// Libellé français.
  final String label;

  /// Résout une phase depuis JSON.
  static RouteGuardPhase fromJson(Object? raw) {
    if (raw == null) return RouteGuardPhase.canActivate;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in RouteGuardPhase.values) {
        if (value.jsonName.toLowerCase() == norm ||
            value.name.toLowerCase() == norm) {
          return value;
        }
      }
    }
    throw FormatException('Phase de garde de route invalide : $raw.');
  }
}

/// Décision rendue par une garde de route.
enum RouteGuardDecision {
  /// Autorise la transition vers la route cible.
  allow('allow', 'Autoriser (allow)'),

  /// Bloque/annule la transition et reste sur l'écran courant.
  deny('deny', 'Bloquer (deny)'),

  /// Redirige vers une route alternative (ex. `/login?returnUrl=...`).
  redirect('redirect', 'Rediriger (redirect)');

  /// Construit une décision de garde.
  const RouteGuardDecision(this.jsonName, this.label);

  /// Nom canonique JSON.
  final String jsonName;

  /// Libellé français.
  final String label;

  /// Résout une décision depuis JSON.
  static RouteGuardDecision fromJson(Object? raw) {
    if (raw == null) return RouteGuardDecision.deny;
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final value in RouteGuardDecision.values) {
        if (value.jsonName == norm || value.name == norm) {
          return value;
        }
      }
      if (norm == 'abort' || norm == 'block') return RouteGuardDecision.deny;
    }
    throw FormatException('Décision de garde invalide : $raw.');
  }
}

/// Coordonnées visuelles `(x, y)` d'un nœud d'état sur le canvas de l'éditeur.
@immutable
class StateNodePosition {
  /// Crée une position de nœud.
  const StateNodePosition(this.x, this.y);

  /// Abscisse logique sur le canvas.
  final double x;

  /// Ordonnée logique sur le canvas.
  final double y;

  /// Copie immuable.
  StateNodePosition copyWith({double? x, double? y}) =>
      StateNodePosition(x ?? this.x, y ?? this.y);

  /// Sérialise en objet JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'x': double.parse(x.toStringAsFixed(1)),
    'y': double.parse(y.toStringAsFixed(1)),
  };

  /// Décode depuis JSON.
  factory StateNodePosition.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Position de nœud invalide.');
    }
    final x = raw['x'];
    final y = raw['y'];
    if (x is! num || y is! num) {
      throw const FormatException('Coordonnées x/y numériques requises.');
    }
    return StateNodePosition(x.toDouble(), y.toDouble());
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateNodePosition && other.x == x && other.y == y;

  @override
  int get hashCode => Object.hash(x, y);
}

/// Définition d'une garde nommée réutilisable dans les transitions (`guard`).
@immutable
class StateGuardDefinition {
  /// Crée une garde nommée.
  StateGuardDefinition({
    required String id,
    String? name,
    this.description = '',
    this.kind = StateGuardKind.contextExpression,
    this.expression = '',
    this.repositoryId = '',
    this.repositoryPath = '',
    this.componentId = '',
    this.expectedValue,
  }) : id = id.trim(),
       name = (name == null || name.trim().isEmpty) ? id.trim() : name.trim();

  /// Identifiant technique référencé dans `StateTransitionConfig.guard`.
  final String id;

  /// Libellé lisible dans l'éditeur.
  final String name;

  /// Description métier de la condition.
  final String description;

  /// Mode d'évaluation de la garde.
  final StateGuardKind kind;

  /// Expression booléenne (`context.attempts < 3`, `event.role == 'admin'`) ou code JS.
  final String expression;

  /// Identifiant de repository optionnel (pour [StateGuardKind.repositoryBinding]).
  final String repositoryId;

  /// Chemin JSON d'attribut (pour [StateGuardKind.repositoryBinding]).
  final String repositoryPath;

  /// Identifiant de composant (pour [StateGuardKind.componentValue]).
  final String componentId;

  /// Valeur attendue optionnelle pour comparaison directe.
  final Object? expectedValue;

  /// Valide les invariants de la garde.
  void validate() {
    if (id.isEmpty || !_stateNodeIdPattern.hasMatch(id)) {
      throw FormatException('Identifiant de garde invalide : "$id".');
    }
  }

  /// Copie immuable.
  StateGuardDefinition copyWith({
    String? id,
    String? name,
    String? description,
    StateGuardKind? kind,
    String? expression,
    String? repositoryId,
    String? repositoryPath,
    String? componentId,
    Object? expectedValue = _keepValue,
  }) => StateGuardDefinition(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    kind: kind ?? this.kind,
    expression: expression ?? this.expression,
    repositoryId: repositoryId ?? this.repositoryId,
    repositoryPath: repositoryPath ?? this.repositoryPath,
    componentId: componentId ?? this.componentId,
    expectedValue: identical(expectedValue, _keepValue)
        ? this.expectedValue
        : expectedValue,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (name != id) 'name': name,
    if (description.isNotEmpty) 'description': description,
    'kind': kind.jsonName,
    if (expression.isNotEmpty) 'expression': expression,
    if (repositoryId.isNotEmpty) 'repositoryId': repositoryId,
    if (repositoryPath.isNotEmpty) 'repositoryPath': repositoryPath,
    if (componentId.isNotEmpty) 'componentId': componentId,
    if (expectedValue != null) 'expectedValue': expectedValue,
  };

  /// Décode depuis JSON.
  factory StateGuardDefinition.fromJson(
    Object? raw, {
    String? fallbackId,
  }) {
    if (raw is String) {
      final id = fallbackId ?? raw.trim();
      return StateGuardDefinition(id: id, expression: raw.trim());
    }
    if (raw is! Map) {
      throw const FormatException('Définition de garde invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final id = (map['id'] as String?)?.trim() ?? fallbackId?.trim() ?? '';
    final result = StateGuardDefinition(
      id: id,
      name: map['name'] as String?,
      description: (map['description'] as String?)?.trim() ?? '',
      kind: StateGuardKind.fromJson(map['kind']),
      expression: (map['expression'] as String?)?.trim() ?? '',
      repositoryId: (map['repositoryId'] as String?)?.trim() ?? '',
      repositoryPath: (map['repositoryPath'] as String?)?.trim() ?? '',
      componentId: (map['componentId'] as String?)?.trim() ?? '',
      expectedValue: _freezeJsonValue(map['expectedValue']),
    );
    result.validate();
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateGuardDefinition &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.kind == kind &&
          other.expression == expression &&
          other.repositoryId == repositoryId &&
          other.repositoryPath == repositoryPath &&
          other.componentId == componentId &&
          _deepJsonEquals(other.expectedValue, expectedValue);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    kind,
    expression,
    repositoryId,
    repositoryPath,
    componentId,
    _deepJsonHash(expectedValue),
  );
}

/// Définition d'un acteur asynchrone (`invoke.src`) déclaré sur une machine.
@immutable
class StateActorDefinition {
  /// Crée un acteur asynchrone nommé.
  StateActorDefinition({
    required String id,
    String? name,
    this.description = '',
    this.kind = StateActorKind.delayMock,
    this.datasourceId = '',
    this.providerId = '',
    this.operation = '',
    this.jsCode = '',
    this.delayMs = 1200,
    Map<String, Object?> mockOutput = const <String, Object?>{},
    this.mockShouldFail = false,
    this.mockErrorMessage = '',
  }) : id = id.trim(),
       name = (name == null || name.trim().isEmpty) ? id.trim() : name.trim(),
       mockOutput = _freezeJsonMap(mockOutput);

  /// Identifiant technique référencé par `StateInvokeConfig.src`.
  final String id;

  /// Libellé lisible dans l'éditeur.
  final String name;

  /// Description de la tâche asynchrone.
  final String description;

  /// Mode d'exécution de l'acteur.
  final StateActorKind kind;

  /// Identifiant de datasource (pour [StateActorKind.datasource]).
  final String datasourceId;

  /// Identifiant de provider HTTP (pour [StateActorKind.httpProvider]).
  final String providerId;

  /// Nom d'opération ou chemin d'endpoint.
  final String operation;

  /// Code JavaScript QuickJS (pour [StateActorKind.jsAsync]).
  final String jsCode;

  /// Délai simulé en millisecondes (pour [StateActorKind.delayMock]).
  final int delayMs;

  /// Payload de succès simulé (pour [StateActorKind.delayMock]).
  final Map<String, Object?> mockOutput;

  /// Si `true`, l'acteur simulé rejette avec [mockErrorMessage].
  final bool mockShouldFail;

  /// Message d'erreur simulé en cas de rejet.
  final String mockErrorMessage;

  /// Valide les invariants de l'acteur.
  void validate() {
    if (id.isEmpty || !_stateNodeIdPattern.hasMatch(id)) {
      throw FormatException('Identifiant d’acteur invalide : "$id".');
    }
    if (delayMs < 0) {
      throw RangeError.value(delayMs, 'delayMs', 'Doit être >= 0.');
    }
  }

  /// Copie immuable.
  StateActorDefinition copyWith({
    String? id,
    String? name,
    String? description,
    StateActorKind? kind,
    String? datasourceId,
    String? providerId,
    String? operation,
    String? jsCode,
    int? delayMs,
    Map<String, Object?>? mockOutput,
    bool? mockShouldFail,
    String? mockErrorMessage,
  }) => StateActorDefinition(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    kind: kind ?? this.kind,
    datasourceId: datasourceId ?? this.datasourceId,
    providerId: providerId ?? this.providerId,
    operation: operation ?? this.operation,
    jsCode: jsCode ?? this.jsCode,
    delayMs: delayMs ?? this.delayMs,
    mockOutput: mockOutput ?? this.mockOutput,
    mockShouldFail: mockShouldFail ?? this.mockShouldFail,
    mockErrorMessage: mockErrorMessage ?? this.mockErrorMessage,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    if (name != id) 'name': name,
    if (description.isNotEmpty) 'description': description,
    'kind': kind.jsonName,
    if (datasourceId.isNotEmpty) 'datasourceId': datasourceId,
    if (providerId.isNotEmpty) 'providerId': providerId,
    if (operation.isNotEmpty) 'operation': operation,
    if (jsCode.isNotEmpty) 'jsCode': jsCode,
    if (kind == StateActorKind.delayMock || delayMs != 1200) 'delayMs': delayMs,
    if (mockOutput.isNotEmpty) 'mockOutput': mockOutput,
    if (mockShouldFail) 'mockShouldFail': mockShouldFail,
    if (mockErrorMessage.isNotEmpty) 'mockErrorMessage': mockErrorMessage,
  };

  /// Décode depuis JSON.
  factory StateActorDefinition.fromJson(
    Object? raw, {
    String? fallbackId,
  }) {
    if (raw is! Map) {
      throw const FormatException('Définition d’acteur invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final id = (map['id'] as String?)?.trim() ?? fallbackId?.trim() ?? '';
    final rawOutput = map['mockOutput'];
    final result = StateActorDefinition(
      id: id,
      name: map['name'] as String?,
      description: (map['description'] as String?)?.trim() ?? '',
      kind: StateActorKind.fromJson(map['kind']),
      datasourceId: (map['datasourceId'] as String?)?.trim() ?? '',
      providerId: (map['providerId'] as String?)?.trim() ?? '',
      operation: (map['operation'] as String?)?.trim() ?? '',
      jsCode: (map['jsCode'] as String?)?.trim() ?? '',
      delayMs: (map['delayMs'] as num?)?.toInt() ?? 1200,
      mockOutput: rawOutput is Map
          ? Map<String, Object?>.from(rawOutput)
          : const <String, Object?>{},
      mockShouldFail: map['mockShouldFail'] == true,
      mockErrorMessage: (map['mockErrorMessage'] as String?)?.trim() ?? '',
    );
    result.validate();
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateActorDefinition &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.kind == kind &&
          other.datasourceId == datasourceId &&
          other.providerId == providerId &&
          other.operation == operation &&
          other.jsCode == jsCode &&
          other.delayMs == delayMs &&
          _deepJsonEquals(other.mockOutput, mockOutput) &&
          other.mockShouldFail == mockShouldFail &&
          other.mockErrorMessage == mockErrorMessage;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    kind,
    datasourceId,
    providerId,
    operation,
    jsCode,
    delayMs,
    _deepJsonHash(mockOutput),
    mockShouldFail,
    mockErrorMessage,
  );
}

/// Action XState v5 exécutée lors de `entry`, `exit` ou d'une transition.
@immutable
class StateActionConfig {
  /// Crée une action de machine à états.
  StateActionConfig({
    required this.type,
    Map<String, Object?> params = const <String, Object?>{},
    this.description = '',
  }) : params = _freezeJsonMap(params);

  /// Raccourci pour créer une action `assign` mettant à jour le `context`.
  factory StateActionConfig.assign(
    Map<String, Object?> values, {
    String description = '',
  }) => StateActionConfig(
    type: StateActionKind.assign,
    params: <String, Object?>{'values': values},
    description: description,
  );

  /// Raccourci pour créer une action de navigation vers [pagePath].
  factory StateActionConfig.navigate(
    String pagePath, {
    String description = '',
  }) => StateActionConfig(
    type: StateActionKind.navigate,
    params: <String, Object?>{'pagePath': pagePath},
    description: description,
  );

  /// Raccourci pour créer une action d'affichage de message utilisateur.
  factory StateActionConfig.showMessage(
    String message, {
    String description = '',
  }) => StateActionConfig(
    type: StateActionKind.showMessage,
    params: <String, Object?>{'message': message},
    description: description,
  );

  /// Type d'action.
  final StateActionKind type;

  /// Paramètres structurés de l'action (format XState v5 `{ type, params }`).
  final Map<String, Object?> params;

  /// Description optionnelle.
  final String description;

  /// Résumé lisible pour l'éditeur.
  String get summary {
    if (description.isNotEmpty) return description;
    return switch (type) {
      StateActionKind.assign =>
        'assign(${((params['values'] as Map?)?.keys ?? const <Object>[]).join(', ')})',
      StateActionKind.navigate => 'navigate(${params['pagePath'] ?? ''})',
      StateActionKind.showMessage => 'message("${params['message'] ?? ''}")',
      StateActionKind.sendTo =>
        'sendTo(${params['machineId'] ?? ''}, ${params['event'] ?? ''})',
      StateActionKind.emitEvent => 'emit(${params['eventName'] ?? ''})',
      StateActionKind.setComponentState =>
        'state(${params['componentId'] ?? ''})',
      StateActionKind.setComponentVisibility =>
        'visibility(${params['componentId'] ?? ''})',
      StateActionKind.writeRepository =>
        'writeRepo(${params['path'] ?? ''})',
      StateActionKind.runJavaScript => 'js(...)',
    };
  }

  /// Copie immuable.
  StateActionConfig copyWith({
    StateActionKind? type,
    Map<String, Object?>? params,
    String? description,
  }) => StateActionConfig(
    type: type ?? this.type,
    params: params ?? this.params,
    description: description ?? this.description,
  );

  /// Sérialise en JSON conforme XState v5 (`{ type, params }`).
  Map<String, Object?> toJson() => <String, Object?>{
    'type': type.jsonName,
    if (params.isNotEmpty) 'params': params,
    if (description.isNotEmpty) 'description': description,
  };

  /// Décode une action (forme objet `{ type, params }` ou chaîne courte).
  factory StateActionConfig.fromJson(Object? raw) {
    if (raw is String && raw.trim().isNotEmpty) {
      final trimmed = raw.trim();
      try {
        return StateActionConfig(type: StateActionKind.fromJson(trimmed));
      } on FormatException {
        return StateActionConfig(
          type: StateActionKind.emitEvent,
          params: <String, Object?>{'eventName': trimmed},
          description: trimmed,
        );
      }
    }
    if (raw is! Map) {
      throw const FormatException('Action de machine à états invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final rawParams = map['params'];
    final params = <String, Object?>{
      if (rawParams is Map) ...Map<String, Object?>.from(rawParams),
    };
    // Accepte également les paramètres à plat (ex. { type: 'navigate', pagePath: '/home' }).
    for (final entry in map.entries) {
      if (entry.key == 'type' ||
          entry.key == 'params' ||
          entry.key == 'description') {
        continue;
      }
      params.putIfAbsent(entry.key, () => entry.value);
    }
    return StateActionConfig(
      type: StateActionKind.fromJson(map['type']),
      params: params,
      description: (map['description'] as String?)?.trim() ?? '',
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateActionConfig &&
          other.type == type &&
          _deepJsonEquals(other.params, params) &&
          other.description == description;

  @override
  int get hashCode => Object.hash(type, _deepJsonHash(params), description);
}

/// Transition entre états au format XState v5 (`target`, `guard`, `actions`, `reenter`).
@immutable
class StateTransitionConfig {
  /// Crée une transition.
  StateTransitionConfig({
    String? target,
    String? guard,
    List<StateActionConfig> actions = const <StateActionConfig>[],
    this.reenter = false,
    this.description = '',
  }) : target = (target == null || target.trim().isEmpty)
           ? null
           : target.trim(),
       guard = (guard == null || guard.trim().isEmpty) ? null : guard.trim(),
       actions = List<StateActionConfig>.unmodifiable(actions);

  /// Identifiant ou chemin de l'état cible (`null` = transition interne sans changement d'état).
  final String? target;

  /// Identifiant de garde nommée (ou expression inline) autorisant la transition.
  final String? guard;

  /// Actions exécutées lors du franchissement de la transition.
  final List<StateActionConfig> actions;

  /// Force la ré-entrée (`exit` + `entry`) même sur une transition vers soi-même.
  final bool reenter;

  /// Description optionnelle.
  final String description;

  /// Copie immuable.
  StateTransitionConfig copyWith({
    Object? target = _keepValue,
    Object? guard = _keepValue,
    List<StateActionConfig>? actions,
    bool? reenter,
    String? description,
  }) => StateTransitionConfig(
    target: identical(target, _keepValue) ? this.target : target as String?,
    guard: identical(guard, _keepValue) ? this.guard : guard as String?,
    actions: actions ?? this.actions,
    reenter: reenter ?? this.reenter,
    description: description ?? this.description,
  );

  /// Sérialise en objet JSON XState v5.
  Map<String, Object?> toJson() => <String, Object?>{
    if (target != null) 'target': target,
    if (guard != null) 'guard': guard,
    if (actions.isNotEmpty)
      'actions': <Object?>[for (final action in actions) action.toJson()],
    if (reenter) 'reenter': reenter,
    if (description.isNotEmpty) 'description': description,
  };

  /// Sérialisation compacte XState v5 (chaîne directe si uniquement `target`).
  Object toCompactJson() {
    if (target != null &&
        guard == null &&
        actions.isEmpty &&
        !reenter &&
        description.isEmpty) {
      return target!;
    }
    return toJson();
  }

  /// Décode une transition (chaîne cible courte ou objet JSON complet).
  factory StateTransitionConfig.fromJson(Object? raw) {
    if (raw is String) {
      return StateTransitionConfig(target: raw);
    }
    if (raw is! Map) {
      throw const FormatException('Transition de machine à états invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final rawActions = map['actions'];
    final actions = <StateActionConfig>[];
    if (rawActions is List) {
      for (final item in rawActions) {
        actions.add(StateActionConfig.fromJson(item));
      }
    } else if (rawActions != null) {
      actions.add(StateActionConfig.fromJson(rawActions));
    }
    final rawGuard = map['guard'] ?? map['cond'];
    String? guard;
    if (rawGuard is String) {
      guard = rawGuard;
    } else if (rawGuard is Map && rawGuard['type'] is String) {
      guard = rawGuard['type'] as String;
    }
    return StateTransitionConfig(
      target: map['target'] as String?,
      guard: guard,
      actions: actions,
      reenter: map['reenter'] == true,
      description: (map['description'] as String?)?.trim() ?? '',
    );
  }

  /// Décode une liste ou une entrée unique de transitions au format XState v5.
  static List<StateTransitionConfig> listFromJson(Object? raw) {
    if (raw == null) return const <StateTransitionConfig>[];
    if (raw is List) {
      return List<StateTransitionConfig>.unmodifiable(<StateTransitionConfig>[
        for (final item in raw) StateTransitionConfig.fromJson(item),
      ]);
    }
    return List<StateTransitionConfig>.unmodifiable(<StateTransitionConfig>[
      StateTransitionConfig.fromJson(raw),
    ]);
  }

  /// Sérialise une liste de transitions au format XState v5 compact ou complet.
  static Object? listToJson(
    List<StateTransitionConfig> transitions, {
    bool compact = false,
  }) {
    if (transitions.length == 1) {
      return compact
          ? transitions.first.toCompactJson()
          : transitions.first.toJson();
    }
    return <Object?>[
      for (final transition in transitions)
        compact ? transition.toCompactJson() : transition.toJson(),
    ];
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateTransitionConfig &&
          other.target == target &&
          other.guard == guard &&
          listEquals(other.actions, actions) &&
          other.reenter == reenter &&
          other.description == description;

  @override
  int get hashCode =>
      Object.hash(target, guard, Object.hashAll(actions), reenter, description);
}

/// Invocation d'un acteur asynchrone lié au cycle de vie d'un état (`invoke`).
@immutable
class StateInvokeConfig {
  /// Crée une configuration d'invocation asynchrone.
  StateInvokeConfig({
    required String src,
    String? id,
    Map<String, Object?> input = const <String, Object?>{},
    List<StateTransitionConfig> onDone = const <StateTransitionConfig>[],
    List<StateTransitionConfig> onError = const <StateTransitionConfig>[],
  }) : src = src.trim(),
       id = (id == null || id.trim().isEmpty) ? src.trim() : id.trim(),
       input = _freezeJsonMap(input),
       onDone = List<StateTransitionConfig>.unmodifiable(onDone),
       onError = List<StateTransitionConfig>.unmodifiable(onError);

  /// Identifiant local de l'invocation.
  final String id;

  /// Identifiant de l'acteur dans `StateMachineConfig.actors`.
  final String src;

  /// Données d'entrée transmises à l'acteur.
  final Map<String, Object?> input;

  /// Transitions déclenchées à la résolution réussie de l'acteur.
  final List<StateTransitionConfig> onDone;

  /// Transitions déclenchées en cas d'échec/exception de l'acteur.
  final List<StateTransitionConfig> onError;

  /// Valide l'invocation.
  void validate() {
    if (src.isEmpty) {
      throw const FormatException('La source (src) de invoke est requise.');
    }
  }

  /// Copie immuable.
  StateInvokeConfig copyWith({
    String? id,
    String? src,
    Map<String, Object?>? input,
    List<StateTransitionConfig>? onDone,
    List<StateTransitionConfig>? onError,
  }) => StateInvokeConfig(
    id: id ?? this.id,
    src: src ?? this.src,
    input: input ?? this.input,
    onDone: onDone ?? this.onDone,
    onError: onError ?? this.onError,
  );

  /// Sérialise en JSON XState v5.
  Map<String, Object?> toJson({bool compact = false}) => <String, Object?>{
    if (id != src) 'id': id,
    'src': src,
    if (input.isNotEmpty) 'input': input,
    if (onDone.isNotEmpty)
      'onDone': StateTransitionConfig.listToJson(onDone, compact: compact),
    if (onError.isNotEmpty)
      'onError': StateTransitionConfig.listToJson(onError, compact: compact),
  };

  /// Décode depuis JSON.
  factory StateInvokeConfig.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Configuration invoke invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final rawInput = map['input'];
    final result = StateInvokeConfig(
      id: map['id'] as String?,
      src: (map['src'] as String?) ?? '',
      input: rawInput is Map
          ? Map<String, Object?>.from(rawInput)
          : const <String, Object?>{},
      onDone: StateTransitionConfig.listFromJson(map['onDone']),
      onError: StateTransitionConfig.listFromJson(map['onError']),
    );
    result.validate();
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateInvokeConfig &&
          other.id == id &&
          other.src == src &&
          _deepJsonEquals(other.input, input) &&
          listEquals(other.onDone, onDone) &&
          listEquals(other.onError, onError);

  @override
  int get hashCode => Object.hash(
    id,
    src,
    _deepJsonHash(input),
    Object.hashAll(onDone),
    Object.hashAll(onError),
  );
}

/// Nœud d'état d'un statechart conforme XState v5 (`atomic`, `compound`, `parallel`, `final`).
@immutable
class StateNodeConfig {
  /// Crée un nœud d'état.
  StateNodeConfig({
    this.type = StateNodeType.atomic,
    this.kind = StateSemanticKind.stable,
    this.description = '',
    List<String> tags = const <String>[],
    String? initial,
    Map<String, StateNodeConfig> states = const <String, StateNodeConfig>{},
    Map<String, List<StateTransitionConfig>> on =
        const <String, List<StateTransitionConfig>>{},
    List<StateTransitionConfig> always = const <StateTransitionConfig>[],
    Map<int, List<StateTransitionConfig>> after =
        const <int, List<StateTransitionConfig>>{},
    List<StateInvokeConfig> invoke = const <StateInvokeConfig>[],
    List<StateActionConfig> entry = const <StateActionConfig>[],
    List<StateActionConfig> exit = const <StateActionConfig>[],
    String? routePath,
    String? blockingMessage,
    this.cancellable = false,
    Map<String, Object?> meta = const <String, Object?>{},
  }) : tags = List<String>.unmodifiable(<String>[
         for (final tag in tags)
           if (tag.trim().isNotEmpty) tag.trim(),
       ]),
       initial = (initial == null || initial.trim().isEmpty)
           ? null
           : initial.trim(),
       states = Map<String, StateNodeConfig>.unmodifiable(states),
       on = Map<String, List<StateTransitionConfig>>.unmodifiable(<
         String,
         List<StateTransitionConfig>
       >{
         for (final entry in on.entries)
           entry.key.trim(): List<StateTransitionConfig>.unmodifiable(
             entry.value,
           ),
       }),
       always = List<StateTransitionConfig>.unmodifiable(always),
       after = Map<int, List<StateTransitionConfig>>.unmodifiable(<
         int,
         List<StateTransitionConfig>
       >{
         for (final entry in after.entries)
           entry.key: List<StateTransitionConfig>.unmodifiable(entry.value),
       }),
       invoke = List<StateInvokeConfig>.unmodifiable(invoke),
       entry = List<StateActionConfig>.unmodifiable(entry),
       exit = List<StateActionConfig>.unmodifiable(exit),
       routePath = (routePath == null || routePath.trim().isEmpty)
           ? null
           : routePath.trim(),
       blockingMessage =
           (blockingMessage == null || blockingMessage.trim().isEmpty)
           ? null
           : blockingMessage.trim(),
       meta = _freezeJsonMap(meta);

  /// Type structurel XState v5 (`atomic`, `compound`, `parallel`, `final`).
  final StateNodeType type;

  /// Nature sémantique front-end (`stable`, `transient`, `error`, `confirming`).
  final StateSemanticKind kind;

  /// Description fonctionnelle de l'état.
  final String description;

  /// Étiquettes XState (`tags`, ex. `['loading', 'blocking', 'canCancel']`).
  final List<String> tags;

  /// Sous-état initial (requis lorsque [type] vaut [StateNodeType.compound]).
  final String? initial;

  /// Sous-états imbriqués (pour `compound` et `parallel`).
  final Map<String, StateNodeConfig> states;

  /// Transitions déclenchées par événement (`EVENT -> transitions`).
  final Map<String, List<StateTransitionConfig>> on;

  /// Transitions sans événement évaluées immédiatement à l'entrée (`always`).
  final List<StateTransitionConfig> always;

  /// Transitions temporisées en millisecondes (`after`), annulées à la sortie.
  final Map<int, List<StateTransitionConfig>> after;

  /// Acteurs asynchrones liés au cycle de vie de l'état (`invoke`).
  final List<StateInvokeConfig> invoke;

  /// Actions d'entrée (`entry`).
  final List<StateActionConfig> entry;

  /// Actions de sortie (`exit`).
  final List<StateActionConfig> exit;

  /// Route d'écran optionnelle associée à cet état (stockée dans `meta.routePath`).
  final String? routePath;

  /// Message d'attente optionnel pour les états transitoires bloquants (`meta.blockingMessage`).
  final String? blockingMessage;

  /// Indique si cet état transitoire autorise une annulation utilisateur (`meta.cancellable`).
  final bool cancellable;

  /// Métadonnées libres additionnelles (`meta`).
  final Map<String, Object?> meta;

  /// Indique si cet état possède au moins une sortie bornée (`after`, `invoke` avec `onDone`/`onError` ou `always`).
  bool get hasBoundedExit =>
      after.isNotEmpty ||
      always.isNotEmpty ||
      invoke.any((inv) => inv.onDone.isNotEmpty || inv.onError.isNotEmpty);

  /// Valide la cohérence structurelle du nœud et de ses enfants.
  void validate({required String stateId}) {
    if (stateId.isEmpty || !_stateNodeIdPattern.hasMatch(stateId)) {
      throw FormatException('Identifiant d’état invalide : "$stateId".');
    }
    if (type == StateNodeType.compound && states.isNotEmpty) {
      if (initial == null || !states.containsKey(initial)) {
        throw FormatException(
          'L’état composite "$stateId" doit déclarer un sous-état initial valide.',
        );
      }
    }
    if (type == StateNodeType.finalNode && states.isNotEmpty) {
      throw FormatException(
        'L’état final "$stateId" ne peut pas contenir de sous-états.',
      );
    }
    for (final delay in after.keys) {
      if (delay < 0) {
        throw FormatException(
          'Délai after négatif ($delay ms) dans l’état "$stateId".',
        );
      }
    }
    for (final inv in invoke) {
      inv.validate();
    }
    for (final child in states.entries) {
      child.value.validate(stateId: child.key);
    }
  }

  /// Copie immuable.
  StateNodeConfig copyWith({
    StateNodeType? type,
    StateSemanticKind? kind,
    String? description,
    List<String>? tags,
    Object? initial = _keepValue,
    Map<String, StateNodeConfig>? states,
    Map<String, List<StateTransitionConfig>>? on,
    List<StateTransitionConfig>? always,
    Map<int, List<StateTransitionConfig>>? after,
    List<StateInvokeConfig>? invoke,
    List<StateActionConfig>? entry,
    List<StateActionConfig>? exit,
    Object? routePath = _keepValue,
    Object? blockingMessage = _keepValue,
    bool? cancellable,
    Map<String, Object?>? meta,
  }) => StateNodeConfig(
    type: type ?? this.type,
    kind: kind ?? this.kind,
    description: description ?? this.description,
    tags: tags ?? this.tags,
    initial: identical(initial, _keepValue) ? this.initial : initial as String?,
    states: states ?? this.states,
    on: on ?? this.on,
    always: always ?? this.always,
    after: after ?? this.after,
    invoke: invoke ?? this.invoke,
    entry: entry ?? this.entry,
    exit: exit ?? this.exit,
    routePath: identical(routePath, _keepValue)
        ? this.routePath
        : routePath as String?,
    blockingMessage: identical(blockingMessage, _keepValue)
        ? this.blockingMessage
        : blockingMessage as String?,
    cancellable: cancellable ?? this.cancellable,
    meta: meta ?? this.meta,
  );

  /// Sérialise le nœud au format standard XState v5 JSON.
  Map<String, Object?> toJson({bool compact = false}) {
    final effectiveMeta = <String, Object?>{
      ...meta,
      if (kind != StateSemanticKind.stable) 'kind': kind.jsonName,
      if (routePath != null) 'routePath': routePath,
      if (blockingMessage != null) 'blockingMessage': blockingMessage,
      if (cancellable) 'cancellable': true,
    };
    return <String, Object?>{
      if (type != StateNodeType.atomic || !compact) 'type': type.jsonName,
      if (description.isNotEmpty) 'description': description,
      if (tags.isNotEmpty) 'tags': tags,
      if (initial != null) 'initial': initial,
      if (entry.isNotEmpty)
        'entry': <Object?>[for (final action in entry) action.toJson()],
      if (exit.isNotEmpty)
        'exit': <Object?>[for (final action in exit) action.toJson()],
      if (invoke.isNotEmpty)
        'invoke': invoke.length == 1
            ? invoke.first.toJson(compact: compact)
            : <Object?>[
                for (final inv in invoke) inv.toJson(compact: compact),
              ],
      if (always.isNotEmpty)
        'always': StateTransitionConfig.listToJson(always, compact: compact),
      if (after.isNotEmpty)
        'after': <String, Object?>{
          for (final item in after.entries)
            item.key.toString(): StateTransitionConfig.listToJson(
              item.value,
              compact: compact,
            ),
        },
      if (on.isNotEmpty)
        'on': <String, Object?>{
          for (final item in on.entries)
            item.key: StateTransitionConfig.listToJson(
              item.value,
              compact: compact,
            ),
        },
      if (states.isNotEmpty)
        'states': <String, Object?>{
          for (final child in states.entries)
            child.key: child.value.toJson(compact: compact),
        },
      if (effectiveMeta.isNotEmpty) 'meta': effectiveMeta,
    };
  }

  /// Décode un nœud d'état depuis un objet JSON XState v5.
  factory StateNodeConfig.fromJson(Object? raw, {required String stateId}) {
    if (raw is! Map) {
      throw FormatException('Nœud d’état "$stateId" invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final rawStates = map['states'];
    final states = <String, StateNodeConfig>{};
    if (rawStates is Map) {
      for (final entry in rawStates.entries) {
        final childId = entry.key.toString().trim();
        states[childId] = StateNodeConfig.fromJson(
          entry.value,
          stateId: childId,
        );
      }
    }

    final rawType = map['type'];
    final type = rawType != null
        ? StateNodeType.fromJson(rawType)
        : (states.isNotEmpty ? StateNodeType.compound : StateNodeType.atomic);

    final rawTags = map['tags'];
    final tags = <String>[
      if (rawTags is String && rawTags.trim().isNotEmpty) rawTags.trim(),
      if (rawTags is List)
        for (final item in rawTags)
          if (item is String && item.trim().isNotEmpty) item.trim(),
    ];

    final rawOn = map['on'];
    final on = <String, List<StateTransitionConfig>>{};
    if (rawOn is Map) {
      for (final entry in rawOn.entries) {
        final eventName = entry.key.toString().trim();
        if (eventName.isEmpty) continue;
        on[eventName] = StateTransitionConfig.listFromJson(entry.value);
      }
    }

    final rawAfter = map['after'];
    final after = <int, List<StateTransitionConfig>>{};
    if (rawAfter is Map) {
      for (final entry in rawAfter.entries) {
        final delay = int.tryParse(entry.key.toString().trim());
        if (delay == null || delay < 0) {
          throw FormatException(
            'Clé after invalide "${entry.key}" dans l’état "$stateId".',
          );
        }
        after[delay] = StateTransitionConfig.listFromJson(entry.value);
      }
    }

    final rawInvoke = map['invoke'];
    final invoke = <StateInvokeConfig>[];
    if (rawInvoke is List) {
      for (final item in rawInvoke) {
        invoke.add(StateInvokeConfig.fromJson(item));
      }
    } else if (rawInvoke is Map) {
      invoke.add(StateInvokeConfig.fromJson(rawInvoke));
    }

    List<StateActionConfig> decodeActions(Object? rawValue) {
      if (rawValue == null) return const <StateActionConfig>[];
      if (rawValue is List) {
        return <StateActionConfig>[
          for (final item in rawValue) StateActionConfig.fromJson(item),
        ];
      }
      return <StateActionConfig>[StateActionConfig.fromJson(rawValue)];
    }

    final rawMeta = map['meta'];
    final extraMeta = <String, Object?>{};
    StateSemanticKind kind = StateSemanticKind.stable;
    String? routePath;
    String? blockingMessage;
    bool cancellable = false;
    if (rawMeta is Map) {
      for (final entry in rawMeta.entries) {
        final key = entry.key.toString();
        switch (key) {
          case 'kind':
            kind = StateSemanticKind.fromJson(entry.value);
          case 'routePath':
            routePath = entry.value?.toString();
          case 'blockingMessage':
            blockingMessage = entry.value?.toString();
          case 'cancellable':
            cancellable = entry.value == true;
          default:
            extraMeta[key] = entry.value;
        }
      }
    }

    final node = StateNodeConfig(
      type: type,
      kind: kind,
      description: (map['description'] as String?)?.trim() ?? '',
      tags: tags,
      initial: map['initial'] as String?,
      states: states,
      on: on,
      always: StateTransitionConfig.listFromJson(map['always']),
      after: after,
      invoke: invoke,
      entry: decodeActions(map['entry']),
      exit: decodeActions(map['exit']),
      routePath: routePath,
      blockingMessage: blockingMessage,
      cancellable: cancellable,
      meta: extraMeta,
    );
    node.validate(stateId: stateId);
    return node;
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! StateNodeConfig) return false;
    if (other.type != type ||
        other.kind != kind ||
        other.description != description ||
        !listEquals(other.tags, tags) ||
        other.initial != initial ||
        !mapEquals(other.states, states) ||
        !listEquals(other.always, always) ||
        !listEquals(other.invoke, invoke) ||
        !listEquals(other.entry, entry) ||
        !listEquals(other.exit, exit) ||
        other.routePath != routePath ||
        other.blockingMessage != blockingMessage ||
        other.cancellable != cancellable ||
        !_deepJsonEquals(other.meta, meta)) {
      return false;
    }
    if (other.on.length != on.length || other.after.length != after.length) {
      return false;
    }
    for (final item in on.entries) {
      if (!listEquals(other.on[item.key], item.value)) return false;
    }
    for (final item in after.entries) {
      if (!listEquals(other.after[item.key], item.value)) return false;
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    type,
    kind,
    description,
    Object.hashAll(tags),
    initial,
    Object.hashAllUnordered(<int>[
      for (final item in states.entries) Object.hash(item.key, item.value),
    ]),
    Object.hashAllUnordered(<int>[
      for (final item in on.entries)
        Object.hash(item.key, Object.hashAll(item.value)),
    ]),
    Object.hashAll(always),
    Object.hashAllUnordered(<int>[
      for (final item in after.entries)
        Object.hash(item.key, Object.hashAll(item.value)),
    ]),
    Object.hashAll(invoke),
    Object.hashAll(entry),
    Object.hashAll(exit),
    routePath,
    blockingMessage,
    cancellable,
    _deepJsonHash(meta),
  );
}

/// Configuration complète d'une machine à états au format canonique XState v5 JSON.
@immutable
class StateMachineConfig {
  /// Crée une machine à états.
  StateMachineConfig({
    required String id,
    String? name,
    this.description = '',
    this.type = StateNodeType.compound,
    String? initial,
    Map<String, Object?> context = const <String, Object?>{},
    Map<String, StateNodeConfig> states = const <String, StateNodeConfig>{},
    Map<String, StateGuardDefinition> guards =
        const <String, StateGuardDefinition>{},
    Map<String, StateActorDefinition> actors =
        const <String, StateActorDefinition>{},
    Map<String, StateNodePosition> editorLayout =
        const <String, StateNodePosition>{},
    Map<String, Object?> meta = const <String, Object?>{},
  }) : id = id.trim(),
       name = (name == null || name.trim().isEmpty) ? id.trim() : name.trim(),
       initial = (initial == null || initial.trim().isEmpty)
           ? null
           : initial.trim(),
       context = _freezeJsonMap(context),
       states = Map<String, StateNodeConfig>.unmodifiable(states),
       guards = Map<String, StateGuardDefinition>.unmodifiable(guards),
       actors = Map<String, StateActorDefinition>.unmodifiable(actors),
       editorLayout = Map<String, StateNodePosition>.unmodifiable(editorLayout),
       meta = _freezeJsonMap(meta);

  /// Identifiant unique de la machine (ex. `authFlow`, `formExitGuard`).
  final String id;

  /// Nom lisible affiché dans l'éditeur.
  final String name;

  /// Description du flux métier modélisé.
  final String description;

  /// Type racine (`compound` par défaut, ou `parallel` pour régions concurrentes).
  final StateNodeType type;

  /// Identifiant de l'état initial (requis lorsque [type] != [StateNodeType.parallel]).
  final String? initial;

  /// Données étendues initiales (`context`).
  final Map<String, Object?> context;

  /// États racines de la machine.
  final Map<String, StateNodeConfig> states;

  /// Registre des gardes nommées.
  final Map<String, StateGuardDefinition> guards;

  /// Registre des acteurs asynchrones nommés (`invoke`).
  final Map<String, StateActorDefinition> actors;

  /// Positions visuelles `(x, y)` des nœuds sur le canvas (sérialisées dans `meta._editor`).
  final Map<String, StateNodePosition> editorLayout;

  /// Métadonnées libres additionnelles.
  final Map<String, Object?> meta;

  /// Collecte tous les chemins d'états valides (racines et imbriqués `parent.child`).
  Set<String> collectStatePaths() {
    final paths = <String>{};
    void visit(Map<String, StateNodeConfig> map, String prefix) {
      for (final entry in map.entries) {
        final path = prefix.isEmpty ? entry.key : '$prefix.${entry.key}';
        paths.add(path);
        if (entry.value.states.isNotEmpty) {
          visit(entry.value.states, path);
        }
      }
    }

    visit(states, '');
    return paths;
  }

  /// Collecte l'ensemble des noms d'événements déclarés dans la machine.
  Set<String> collectEventNames() {
    final events = <String>{};
    void visit(Map<String, StateNodeConfig> map) {
      for (final node in map.values) {
        events.addAll(node.on.keys);
        if (node.states.isNotEmpty) {
          visit(node.states);
        }
      }
    }

    visit(states);
    return events;
  }

  /// Valide les invariants structurels de la machine.
  void validate() {
    if (id.isEmpty || !_stateMachineIdPattern.hasMatch(id)) {
      throw FormatException('Identifiant de machine invalide : "$id".');
    }
    if (type != StateNodeType.compound && type != StateNodeType.parallel) {
      throw FormatException(
        'Le type racine de la machine "$id" doit être compound ou parallel.',
      );
    }
    if (states.isEmpty) {
      throw FormatException(
        'La machine "$id" doit déclarer au moins un état.',
      );
    }
    if (type != StateNodeType.parallel) {
      if (initial == null || !states.containsKey(initial)) {
        throw FormatException(
          'L’état initial "$initial" de la machine "$id" est introuvable.',
        );
      }
    }
    for (final entry in states.entries) {
      entry.value.validate(stateId: entry.key);
    }
    for (final guard in guards.values) {
      guard.validate();
    }
    for (final actor in actors.values) {
      actor.validate();
    }
  }

  /// Copie immuable.
  StateMachineConfig copyWith({
    String? id,
    String? name,
    String? description,
    StateNodeType? type,
    Object? initial = _keepValue,
    Map<String, Object?>? context,
    Map<String, StateNodeConfig>? states,
    Map<String, StateGuardDefinition>? guards,
    Map<String, StateActorDefinition>? actors,
    Map<String, StateNodePosition>? editorLayout,
    Map<String, Object?>? meta,
  }) => StateMachineConfig(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    type: type ?? this.type,
    initial: identical(initial, _keepValue) ? this.initial : initial as String?,
    context: context ?? this.context,
    states: states ?? this.states,
    guards: guards ?? this.guards,
    actors: actors ?? this.actors,
    editorLayout: editorLayout ?? this.editorLayout,
    meta: meta ?? this.meta,
  );

  /// Sérialise la machine au format standard XState v5 JSON.
  Map<String, Object?> toJson({bool compact = false}) {
    final mergedMeta = <String, Object?>{
      ...meta,
      if (name != id) 'name': name,
      if (guards.isNotEmpty)
        'guards': <String, Object?>{
          for (final entry in guards.entries) entry.key: entry.value.toJson(),
        },
      if (actors.isNotEmpty)
        'actors': <String, Object?>{
          for (final entry in actors.entries) entry.key: entry.value.toJson(),
        },
      if (editorLayout.isNotEmpty)
        '_editor': <String, Object?>{
          'positions': <String, Object?>{
            for (final entry in editorLayout.entries)
              entry.key: entry.value.toJson(),
          },
        },
    };
    return <String, Object?>{
      'id': id,
      if (description.isNotEmpty) 'description': description,
      if (type == StateNodeType.parallel) 'type': 'parallel',
      if (initial != null && type != StateNodeType.parallel) 'initial': initial,
      if (context.isNotEmpty) 'context': context,
      'states': <String, Object?>{
        for (final entry in states.entries)
          entry.key: entry.value.toJson(compact: compact),
      },
      if (mergedMeta.isNotEmpty) 'meta': mergedMeta,
    };
  }

  /// Sérialisation compacte XState v5 JSON.
  Map<String, Object?> toCompactJson() => toJson(compact: true);

  /// Décode une machine à états depuis un document XState v5 JSON.
  factory StateMachineConfig.fromJson(
    Object? raw, {
    String? fallbackId,
  }) {
    if (raw is! Map) {
      throw const FormatException('Document de machine à états invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final id = (map['id'] as String?)?.trim() ?? fallbackId?.trim() ?? '';

    final rawStates = map['states'];
    final states = <String, StateNodeConfig>{};
    if (rawStates is Map) {
      for (final entry in rawStates.entries) {
        final stateId = entry.key.toString().trim();
        states[stateId] = StateNodeConfig.fromJson(
          entry.value,
          stateId: stateId,
        );
      }
    }

    final rawMeta = map['meta'];
    final extraMeta = <String, Object?>{};
    String? name = map['name'] as String?;
    final guards = <String, StateGuardDefinition>{};
    final actors = <String, StateActorDefinition>{};
    final editorLayout = <String, StateNodePosition>{};

    void parseGuards(Object? source) {
      if (source is Map) {
        for (final entry in source.entries) {
          final key = entry.key.toString().trim();
          guards[key] = StateGuardDefinition.fromJson(
            entry.value,
            fallbackId: key,
          );
        }
      }
    }

    void parseActors(Object? source) {
      if (source is Map) {
        for (final entry in source.entries) {
          final key = entry.key.toString().trim();
          actors[key] = StateActorDefinition.fromJson(
            entry.value,
            fallbackId: key,
          );
        }
      }
    }

    parseGuards(map['guards']);
    parseActors(map['actors']);

    if (rawMeta is Map) {
      for (final entry in rawMeta.entries) {
        final key = entry.key.toString();
        switch (key) {
          case 'name':
            name ??= entry.value?.toString();
          case 'guards':
            parseGuards(entry.value);
          case 'actors':
            parseActors(entry.value);
          case '_editor':
            if (entry.value is Map) {
              final positions = (entry.value as Map)['positions'];
              if (positions is Map) {
                for (final pos in positions.entries) {
                  editorLayout[pos.key.toString()] =
                      StateNodePosition.fromJson(pos.value);
                }
              }
            }
          default:
            extraMeta[key] = entry.value;
        }
      }
    }

    final rawContext = map['context'];
    final context = rawContext is Map
        ? Map<String, Object?>.from(rawContext)
        : const <String, Object?>{};

    final rawType = map['type'];
    final type = rawType == 'parallel'
        ? StateNodeType.parallel
        : StateNodeType.compound;

    final machine = StateMachineConfig(
      id: id,
      name: name,
      description: (map['description'] as String?)?.trim() ?? '',
      type: type,
      initial: (map['initial'] as String?) ??
          (type == StateNodeType.parallel || states.isEmpty
              ? null
              : states.keys.first),
      context: context,
      states: states,
      guards: guards,
      actors: actors,
      editorLayout: editorLayout,
      meta: extraMeta,
    );
    machine.validate();
    return machine;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is StateMachineConfig &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.type == type &&
          other.initial == initial &&
          _deepJsonEquals(other.context, context) &&
          mapEquals(other.states, states) &&
          mapEquals(other.guards, guards) &&
          mapEquals(other.actors, actors) &&
          mapEquals(other.editorLayout, editorLayout) &&
          _deepJsonEquals(other.meta, meta);

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    type,
    initial,
    _deepJsonHash(context),
    Object.hashAllUnordered(<int>[
      for (final item in states.entries) Object.hash(item.key, item.value),
    ]),
    Object.hashAllUnordered(<int>[
      for (final item in guards.entries) Object.hash(item.key, item.value),
    ]),
    Object.hashAllUnordered(<int>[
      for (final item in actors.entries) Object.hash(item.key, item.value),
    ]),
    Object.hashAllUnordered(<int>[
      for (final item in editorLayout.entries)
        Object.hash(item.key, item.value),
    ]),
    _deepJsonHash(meta),
  );
}

/// Liaison déclarative d'une garde de navigation (`canActivate`, `canDeactivate`, `resolve`)
/// reliant une route ou un motif de route à une machine à états applicative.
@immutable
class RouteGuardBinding {
  /// Crée une garde de navigation.
  RouteGuardBinding({
    required String id,
    required String name,
    this.description = '',
    required String routePattern,
    this.phase = RouteGuardPhase.canActivate,
    required String machineId,
    String? triggerEvent,
    List<String> allowStates = const <String>[],
    List<String> denyStates = const <String>[],
    List<String> redirectStates = const <String>[],
    String? redirectPath,
    this.appendReturnUrl = true,
    this.timeoutMs = 10000,
    this.fallbackDecision = RouteGuardDecision.deny,
    this.enabled = true,
  }) : id = id.trim(),
       name = name.trim(),
       routePattern = routePattern.trim(),
       machineId = machineId.trim(),
       triggerEvent = (triggerEvent == null || triggerEvent.trim().isEmpty)
           ? null
           : triggerEvent.trim(),
       allowStates = List<String>.unmodifiable(<String>[
         for (final s in allowStates)
           if (s.trim().isNotEmpty) s.trim(),
       ]),
       denyStates = List<String>.unmodifiable(<String>[
         for (final s in denyStates)
           if (s.trim().isNotEmpty) s.trim(),
       ]),
       redirectStates = List<String>.unmodifiable(<String>[
         for (final s in redirectStates)
           if (s.trim().isNotEmpty) s.trim(),
       ]),
       redirectPath = (redirectPath == null || redirectPath.trim().isEmpty)
           ? null
           : redirectPath.trim();

  /// Identifiant unique de la garde de route.
  final String id;

  /// Nom lisible (ex. `Authentification requise`).
  final String name;

  /// Description métier de la règle d'interception.
  final String description;

  /// Route exacte ou motif glob (`*`, `/admin/*`, `/dashboard`).
  final String routePattern;

  /// Phase du cycle de vie (`canActivate`, `canDeactivate`, `resolve`).
  final RouteGuardPhase phase;

  /// Identifiant de la machine à états qui gouverne cette garde.
  final String machineId;

  /// Événement optionnel envoyé à la machine lors de la tentative de navigation
  /// (mode asynchrone / confirmation ; `null` = évaluation synchrone immédiate).
  final String? triggerEvent;

  /// États de la machine produisant la décision [RouteGuardDecision.allow].
  final List<String> allowStates;

  /// États de la machine produisant la décision [RouteGuardDecision.deny].
  final List<String> denyStates;

  /// États de la machine produisant la décision [RouteGuardDecision.redirect].
  final List<String> redirectStates;

  /// Route de redirection (ex. `/login`) lorsque la décision vaut `redirect`.
  final String? redirectPath;

  /// Ajoute `?returnUrl=<targetPath>` à [redirectPath] lors d'une redirection.
  final bool appendReturnUrl;

  /// Délai maximal (ms) d'attente d'une garde asynchrone avant [fallbackDecision].
  final int timeoutMs;

  /// Décision de repli si l'état ne correspond à aucune liste ou en cas de timeout.
  final RouteGuardDecision fallbackDecision;

  /// Active ou suspend la garde.
  final bool enabled;

  /// Vérifie si [path] correspond à [routePattern] (exact, préfixe `/foo/*` ou `*`).
  bool matchesPath(String path) {
    final normalized = path.trim().isEmpty ? '/' : path.trim();
    final pattern = routePattern;
    if (pattern == '*' || pattern == '/*') return true;
    if (pattern.endsWith('/*')) {
      final prefix = pattern.substring(0, pattern.length - 2);
      return normalized == prefix || normalized.startsWith('$prefix/');
    }
    if (pattern.endsWith('*')) {
      final prefix = pattern.substring(0, pattern.length - 1);
      return normalized.startsWith(prefix);
    }
    return normalized == pattern;
  }

  /// Valide la configuration de la garde.
  void validate() {
    if (id.isEmpty) {
      throw const FormatException('Identifiant de garde de route requis.');
    }
    if (name.isEmpty) {
      throw FormatException('Nom requis pour la garde de route "$id".');
    }
    if (routePattern.isEmpty) {
      throw FormatException(
        'Motif de route requis pour la garde "$id".',
      );
    }
    if (machineId.isEmpty) {
      throw FormatException(
        'Machine associée requise pour la garde "$id".',
      );
    }
    if (timeoutMs < 0) {
      throw FormatException(
        'Le timeout de la garde "$id" doit être >= 0.',
      );
    }
  }

  /// Copie immuable.
  RouteGuardBinding copyWith({
    String? id,
    String? name,
    String? description,
    String? routePattern,
    RouteGuardPhase? phase,
    String? machineId,
    Object? triggerEvent = _keepValue,
    List<String>? allowStates,
    List<String>? denyStates,
    List<String>? redirectStates,
    Object? redirectPath = _keepValue,
    bool? appendReturnUrl,
    int? timeoutMs,
    RouteGuardDecision? fallbackDecision,
    bool? enabled,
  }) => RouteGuardBinding(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    routePattern: routePattern ?? this.routePattern,
    phase: phase ?? this.phase,
    machineId: machineId ?? this.machineId,
    triggerEvent: identical(triggerEvent, _keepValue)
        ? this.triggerEvent
        : triggerEvent as String?,
    allowStates: allowStates ?? this.allowStates,
    denyStates: denyStates ?? this.denyStates,
    redirectStates: redirectStates ?? this.redirectStates,
    redirectPath: identical(redirectPath, _keepValue)
        ? this.redirectPath
        : redirectPath as String?,
    appendReturnUrl: appendReturnUrl ?? this.appendReturnUrl,
    timeoutMs: timeoutMs ?? this.timeoutMs,
    fallbackDecision: fallbackDecision ?? this.fallbackDecision,
    enabled: enabled ?? this.enabled,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (description.isNotEmpty) 'description': description,
    'routePattern': routePattern,
    'phase': phase.jsonName,
    'machineId': machineId,
    if (triggerEvent != null) 'triggerEvent': triggerEvent,
    if (allowStates.isNotEmpty) 'allowStates': allowStates,
    if (denyStates.isNotEmpty) 'denyStates': denyStates,
    if (redirectStates.isNotEmpty) 'redirectStates': redirectStates,
    if (redirectPath != null) 'redirectPath': redirectPath,
    if (!appendReturnUrl) 'appendReturnUrl': appendReturnUrl,
    if (timeoutMs != 10000) 'timeoutMs': timeoutMs,
    if (fallbackDecision != RouteGuardDecision.deny)
      'fallbackDecision': fallbackDecision.jsonName,
    if (!enabled) 'enabled': enabled,
  };

  /// Décode depuis JSON.
  factory RouteGuardBinding.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Garde de route invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    List<String> stringList(Object? value) {
      if (value is String && value.trim().isNotEmpty) return <String>[value];
      if (value is List) {
        return <String>[
          for (final item in value)
            if (item is String && item.trim().isNotEmpty) item.trim(),
        ];
      }
      return const <String>[];
    }

    final guard = RouteGuardBinding(
      id: (map['id'] as String?) ?? '',
      name: (map['name'] as String?) ?? (map['id'] as String?) ?? '',
      description: (map['description'] as String?)?.trim() ?? '',
      routePattern: (map['routePattern'] as String?) ?? '',
      phase: RouteGuardPhase.fromJson(map['phase']),
      machineId: (map['machineId'] as String?) ?? '',
      triggerEvent: map['triggerEvent'] as String?,
      allowStates: stringList(map['allowStates']),
      denyStates: stringList(map['denyStates']),
      redirectStates: stringList(map['redirectStates']),
      redirectPath: map['redirectPath'] as String?,
      appendReturnUrl: map['appendReturnUrl'] != false,
      timeoutMs: (map['timeoutMs'] as num?)?.toInt() ?? 10000,
      fallbackDecision: RouteGuardDecision.fromJson(map['fallbackDecision']),
      enabled: map['enabled'] != false,
    );
    guard.validate();
    return guard;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is RouteGuardBinding &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.routePattern == routePattern &&
          other.phase == phase &&
          other.machineId == machineId &&
          other.triggerEvent == triggerEvent &&
          listEquals(other.allowStates, allowStates) &&
          listEquals(other.denyStates, denyStates) &&
          listEquals(other.redirectStates, redirectStates) &&
          other.redirectPath == redirectPath &&
          other.appendReturnUrl == appendReturnUrl &&
          other.timeoutMs == timeoutMs &&
          other.fallbackDecision == fallbackDecision &&
          other.enabled == enabled;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    routePattern,
    phase,
    machineId,
    triggerEvent,
    Object.hashAll(allowStates),
    Object.hashAll(denyStates),
    Object.hashAll(redirectStates),
    redirectPath,
    appendReturnUrl,
    timeoutMs,
    fallbackDecision,
    enabled,
  );
}

/// Catalogue applicatif plat de toutes les machines à états ([machines]) et
/// gardes de navigation ([routeGuards]) persisté dans `Appearance.stateMachines`.
@immutable
class AppStateMachineCatalog {
  /// Crée un catalogue de machines à états.
  AppStateMachineCatalog({
    Map<String, StateMachineConfig> machines =
        const <String, StateMachineConfig>{},
    List<RouteGuardBinding> routeGuards = const <RouteGuardBinding>[],
  }) : machines = Map<String, StateMachineConfig>.unmodifiable(machines),
       routeGuards = List<RouteGuardBinding>.unmodifiable(routeGuards);

  /// Catalogue vide constant.
  const AppStateMachineCatalog.empty()
    : machines = const <String, StateMachineConfig>{},
      routeGuards = const <RouteGuardBinding>[];

  /// Machines à états indexées à plat par identifiant (`id`).
  final Map<String, StateMachineConfig> machines;

  /// Gardes de navigation déclarées sur les routes de l'application.
  final List<RouteGuardBinding> routeGuards;

  /// Indique si aucune machine ni garde n'est définie.
  bool get isEmpty => machines.isEmpty && routeGuards.isEmpty;

  /// Indique si au moins une machine ou garde est présente.
  bool get isNotEmpty => !isEmpty;

  /// Retourne la machine d'identifiant [id], ou `null`.
  StateMachineConfig? machine(String id) => machines[id];

  /// Valide toutes les machines et gardes du catalogue.
  void validate() {
    for (final entry in machines.entries) {
      if (entry.key != entry.value.id) {
        throw FormatException(
          'Clé de machine "${entry.key}" incohérente avec id "${entry.value.id}".',
        );
      }
      entry.value.validate();
    }
    final seenGuardIds = <String>{};
    for (final guard in routeGuards) {
      guard.validate();
      if (!seenGuardIds.add(guard.id)) {
        throw FormatException(
          'Identifiant de garde de route dupliqué : "${guard.id}".',
        );
      }
    }
  }

  /// Ajoute ou remplace [machine] dans le catalogue.
  AppStateMachineCatalog withMachine(StateMachineConfig machine) {
    final next = Map<String, StateMachineConfig>.from(machines);
    next[machine.id] = machine;
    return AppStateMachineCatalog(machines: next, routeGuards: routeGuards);
  }

  /// Supprime la machine [machineId] (et optionnellement ses gardes liées).
  AppStateMachineCatalog withoutMachine(
    String machineId, {
    bool removeLinkedGuards = true,
  }) {
    if (!machines.containsKey(machineId)) return this;
    final next = Map<String, StateMachineConfig>.from(machines)
      ..remove(machineId);
    final nextGuards = removeLinkedGuards
        ? <RouteGuardBinding>[
            for (final guard in routeGuards)
              if (guard.machineId != machineId) guard,
          ]
        : routeGuards;
    return AppStateMachineCatalog(machines: next, routeGuards: nextGuards);
  }

  /// Ajoute ou met à jour une garde de route.
  AppStateMachineCatalog withRouteGuard(RouteGuardBinding guard) {
    final next = <RouteGuardBinding>[];
    var replaced = false;
    for (final existing in routeGuards) {
      if (existing.id == guard.id) {
        next.add(guard);
        replaced = true;
      } else {
        next.add(existing);
      }
    }
    if (!replaced) next.add(guard);
    return AppStateMachineCatalog(machines: machines, routeGuards: next);
  }

  /// Supprime la garde de route d'identifiant [guardId].
  AppStateMachineCatalog withoutRouteGuard(String guardId) {
    final next = <RouteGuardBinding>[
      for (final guard in routeGuards)
        if (guard.id != guardId) guard,
    ];
    if (next.length == routeGuards.length) return this;
    return AppStateMachineCatalog(machines: machines, routeGuards: next);
  }

  /// Copie immuable.
  AppStateMachineCatalog copyWith({
    Map<String, StateMachineConfig>? machines,
    List<RouteGuardBinding>? routeGuards,
  }) => AppStateMachineCatalog(
    machines: machines ?? this.machines,
    routeGuards: routeGuards ?? this.routeGuards,
  );

  /// Sérialise le catalogue en JSON.
  Map<String, Object?> toJson({bool compact = false}) => <String, Object?>{
    if (machines.isNotEmpty || !compact)
      'machines': <String, Object?>{
        for (final entry in machines.entries)
          entry.key: entry.value.toJson(compact: compact),
      },
    if (routeGuards.isNotEmpty || !compact)
      'routeGuards': <Object?>[for (final guard in routeGuards) guard.toJson()],
  };

  /// Sérialisation compacte.
  Map<String, Object?> toCompactJson() => toJson(compact: true);

  /// Décode un catalogue depuis JSON.
  factory AppStateMachineCatalog.fromJson(Object? raw) {
    if (raw == null) return const AppStateMachineCatalog.empty();
    if (raw is! Map) {
      throw const FormatException('Section stateMachines invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final rawMachines = map['machines'];
    final machines = <String, StateMachineConfig>{};
    if (rawMachines is Map) {
      for (final entry in rawMachines.entries) {
        final key = entry.key.toString().trim();
        final machine = StateMachineConfig.fromJson(
          entry.value,
          fallbackId: key,
        );
        machines[machine.id] = machine;
      }
    }
    final rawGuards = map['routeGuards'];
    final guards = <RouteGuardBinding>[];
    if (rawGuards is List) {
      for (final item in rawGuards) {
        guards.add(RouteGuardBinding.fromJson(item));
      }
    }
    final catalog = AppStateMachineCatalog(
      machines: machines,
      routeGuards: guards,
    );
    catalog.validate();
    return catalog;
  }

  /// Applique un patch incrémental JSON (fusionne `machines` par ID, `null` supprime,
  /// met à jour `routeGuards` par ID ou remplace si liste fournie).
  AppStateMachineCatalog patchFromJson(Object? raw) {
    if (raw == null) return const AppStateMachineCatalog.empty();
    if (raw is! Map) {
      throw const FormatException('Patch stateMachines invalide.');
    }
    final map = Map<String, Object?>.from(raw);
    final nextMachines = Map<String, StateMachineConfig>.of(machines);
    if (map.containsKey('machines')) {
      final rawMachines = map['machines'];
      if (rawMachines == null) {
        nextMachines.clear();
      } else if (rawMachines is Map) {
        for (final entry in rawMachines.entries) {
          final key = entry.key.toString().trim();
          if (key.isEmpty) continue;
          if (entry.value == null) {
            nextMachines.remove(key);
          } else {
            final parsed = StateMachineConfig.fromJson(
              entry.value,
              fallbackId: key,
            );
            nextMachines[parsed.id] = parsed;
          }
        }
      } else {
        throw const FormatException('Section stateMachines.machines invalide.');
      }
    }

    var nextGuards = List<RouteGuardBinding>.of(routeGuards);
    if (map.containsKey('routeGuards')) {
      final rawGuards = map['routeGuards'];
      if (rawGuards == null) {
        nextGuards = <RouteGuardBinding>[];
      } else if (rawGuards is List) {
        final byId = <String, RouteGuardBinding>{
          for (final g in nextGuards) g.id: g,
        };
        for (final item in rawGuards) {
          if (item is Map && item['delete'] == true && item['id'] is String) {
            byId.remove((item['id'] as String).trim());
          } else {
            final parsed = RouteGuardBinding.fromJson(item);
            byId[parsed.id] = parsed;
          }
        }
        nextGuards = byId.values.toList(growable: false);
      } else {
        throw const FormatException(
          'Section stateMachines.routeGuards invalide.',
        );
      }
    }

    final result = AppStateMachineCatalog(
      machines: nextMachines,
      routeGuards: nextGuards,
    );
    result.validate();
    return result;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppStateMachineCatalog &&
          mapEquals(other.machines, machines) &&
          listEquals(other.routeGuards, routeGuards);

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(<int>[
      for (final item in machines.entries) Object.hash(item.key, item.value),
    ]),
    Object.hashAll(routeGuards),
  );
}

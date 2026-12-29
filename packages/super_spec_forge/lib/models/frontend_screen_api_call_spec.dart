/// Appel API déclenché par un écran Frontend ([FrontendScreenApiCallSpec]),
/// maillon entre la conception d'un écran et les points d'entrée d'un BFF ou
/// d'un service.
library;

import 'package:flutter/foundation.dart';

/// Moment où un écran déclenche un appel API.
enum FrontendApiCallTrigger {
  /// À l'ouverture de l'écran.
  load('Chargement'),

  /// À l'envoi d'un formulaire.
  submit('Envoi'),

  /// Sur une autre action (bouton, filtre, défilement, minuterie…).
  action('Action');

  const FrontendApiCallTrigger(this.label);

  /// Libellé français.
  final String label;

  /// Désérialise un déclencheur ([load] si absent, [action] si inconnu).
  static FrontendApiCallTrigger fromJson(Object? raw) {
    if (raw is! String || raw.trim().isEmpty) return load;
    final norm = raw.trim().toLowerCase();
    return values.where((v) => v.name == norm).firstOrNull ?? action;
  }
}

/// Appel API d'un écran, décrit par sa méthode et sa route.
///
/// Le point d'entrée correspondant n'est pas mémorisé : il est retrouvé à la
/// demande, ce qui permet d'importer le front avant son BFF.
@immutable
class FrontendScreenApiCallSpec {
  /// Crée un appel API en normalisant [method] et [path].
  FrontendScreenApiCallSpec({
    required String method,
    required String path,
    this.purpose = '',
    this.trigger = FrontendApiCallTrigger.load,
    this.boundContractName = '',
    this.sourceRef = '',
  }) : method = method.trim().toUpperCase(),
       path = normalizePath(path, method: method);

  static const Set<String> _httpMethods = <String>{
    'GET',
    'POST',
    'PUT',
    'PATCH',
    'DELETE',
    'HEAD',
    'OPTIONS',
  };

  static const Set<String> _graphQlMethods = <String>{
    'QUERY',
    'MUTATION',
    'SUBSCRIPTION',
  };

  /// Méthode HTTP, ou `QUERY` / `MUTATION` / `SUBSCRIPTION` en GraphQL.
  final String method;

  /// Route (`/orders/{id}`), ou nom de l'opération GraphQL.
  final String path;

  /// Rôle de l'appel dans l'écran.
  final String purpose;

  /// Moment du déclenchement.
  final FrontendApiCallTrigger trigger;

  /// Nom du DTO reçu ou envoyé, tel qu'écrit dans le code.
  final String boundContractName;

  /// Emplacement de l'appel dans le code (`chemin:ligne`).
  final String sourceRef;

  /// Vrai pour une opération GraphQL.
  bool get isGraphQl => _graphQlMethods.contains(method);

  /// Signature lisible (`GET /orders/{id}`).
  String get signature => '$method $path';

  /// Clé de comparaison, indépendante du nom des paramètres.
  String get matchKey => '$method ${pathKey(path)}';

  /// Ramène une route à la forme `/orders/{id}` : sans hôte ni requête, et
  /// avec des paramètres entre accolades (`:id`, `[id]`, `$id` et `${id}` acceptés).
  static String normalizePath(String raw, {String method = 'GET'}) {
    var path = raw.trim();
    if (path.isEmpty) return '';
    if (_graphQlMethods.contains(method.trim().toUpperCase())) return path;
    path = path.replaceFirst(RegExp(r'^[A-Za-z][A-Za-z0-9+.-]*://[^/]*'), '');
    path = path.replaceAllMapped(RegExp(r'\$\{([^}]*)\}'), (match) {
      final names = RegExp(r'[A-Za-z_]\w*').allMatches(match[1]!);
      final last = names.map((m) => m[0]!).where((n) => n != 'value');
      return '{${last.lastOrNull ?? 'param'}}';
    });
    // Interpolation Dart ou Kotlin sans accolades : `/orders/$id`.
    path = path.replaceAllMapped(
      RegExp(r'\$([A-Za-z_]\w*)'),
      (m) => '{${m[1]}}',
    );
    path = path.split(RegExp('[?#]')).first;
    path = path
        .replaceAllMapped(
          RegExp(r'\[+(?:\.\.\.)?(\w+)\]+'),
          (m) => '{${m[1]}}',
        )
        .replaceAllMapped(RegExp(r'/:(\w+)'), (m) => '/{${m[1]}}');
    path = '/$path'.replaceAll(RegExp('/+'), '/');
    return path.length > 1 && path.endsWith('/')
        ? path.substring(0, path.length - 1)
        : path;
  }

  /// Route dont les paramètres sont anonymisés (`/orders/{}`).
  static String pathKey(String path) =>
      path.replaceAll(RegExp(r'\{[^}]*\}'), '{}');

  /// Vérifie les invariants de l'appel.
  void validate() {
    if (!_httpMethods.contains(method) && !_graphQlMethods.contains(method)) {
      throw FormatException('Méthode d’appel API inconnue : « $method ».');
    }
    if (path.isEmpty) {
      throw const FormatException('La route d’un appel API est obligatoire.');
    }
  }

  /// Copie modifiée.
  FrontendScreenApiCallSpec copyWith({
    String? method,
    String? path,
    String? purpose,
    FrontendApiCallTrigger? trigger,
    String? boundContractName,
    String? sourceRef,
  }) => FrontendScreenApiCallSpec(
    method: method ?? this.method,
    path: path ?? this.path,
    purpose: purpose ?? this.purpose,
    trigger: trigger ?? this.trigger,
    boundContractName: boundContractName ?? this.boundContractName,
    sourceRef: sourceRef ?? this.sourceRef,
  );

  /// Sérialise l'appel en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'method': method,
    'path': path,
    if (purpose.isNotEmpty) 'purpose': purpose,
    'trigger': trigger.name,
    if (boundContractName.isNotEmpty) 'boundContractName': boundContractName,
    if (sourceRef.isNotEmpty) 'sourceRef': sourceRef,
  };

  /// Désérialise un appel depuis JSON.
  factory FrontendScreenApiCallSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Un appel API doit être un objet JSON.');
    }
    String read(String key) => switch (raw[key]) {
      null => '',
      final String text => text.trim(),
      _ => throw FormatException('Appel API : « $key » doit être un texte.'),
    };
    final method = read('method');
    final call = FrontendScreenApiCallSpec(
      method: method.isEmpty ? 'GET' : method,
      path: read('path'),
      purpose: read('purpose'),
      trigger: FrontendApiCallTrigger.fromJson(raw['trigger']),
      boundContractName: read('boundContractName'),
      sourceRef: read('sourceRef'),
    );
    call.validate();
    return call;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendScreenApiCallSpec &&
          other.method == method &&
          other.path == path &&
          other.purpose == purpose &&
          other.trigger == trigger &&
          other.boundContractName == boundContractName &&
          other.sourceRef == sourceRef;

  @override
  int get hashCode =>
      Object.hash(method, path, purpose, trigger, boundContractName, sourceRef);
}

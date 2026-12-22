/// Contrat JSON du bundle livré par le mini-serveur HTTP (`GET /api/app/bundle`)
/// et consommé en mémoire par `super_designer_web`.
library;

import 'package:flutter/foundation.dart' show immutable;
import 'package:super_container_layout/super_container_layout_runtime.dart';

/// Description sérialisable d'un repository JSON inclus dans le bundle Web.
@immutable
class SuperDesignerWebRepositoryPayload {
  /// Crée un payload de repository en mémoire.
  const SuperDesignerWebRepositoryPayload({
    required this.id,
    required this.name,
    required this.document,
    this.calculatedAttributes = const <CalculatedAttributeDefinition>[],
    this.jsonSchema,
  });

  /// Identifiant canonique du repository (32 hex ou identifiant logique).
  final String id;

  /// Nom lisible du repository.
  final String name;

  /// Document JSON racine (objet JSON).
  final Map<String, Object?> document;

  /// Attributs calculés JavaScript associés à ce repository.
  final List<CalculatedAttributeDefinition> calculatedAttributes;

  /// JSON Schema optionnel du repository.
  final Map<String, Object?>? jsonSchema;

  /// Décode un payload depuis un objet JSON.
  factory SuperDesignerWebRepositoryPayload.fromJson(
    Map<String, dynamic> json,
  ) {
    final id = (json['id'] as String?)?.trim() ?? '';
    final name = (json['name'] as String?)?.trim() ?? id;
    final rawDoc = json['document'];
    final document = rawDoc is Map
        ? rawDoc.map((key, value) => MapEntry(key.toString(), value))
        : <String, Object?>{};
    final rawCalcs = json['calculatedAttributes'];
    final calculatedAttributes = <CalculatedAttributeDefinition>[];
    if (rawCalcs is List) {
      for (final item in rawCalcs) {
        if (item is Map) {
          calculatedAttributes.add(
            CalculatedAttributeDefinition.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
    }
    final rawSchema = json['jsonSchema'];
    final jsonSchema = rawSchema is Map
        ? rawSchema.map((key, value) => MapEntry(key.toString(), value))
        : null;
    return SuperDesignerWebRepositoryPayload(
      id: id,
      name: name,
      document: document,
      calculatedAttributes: List<CalculatedAttributeDefinition>.unmodifiable(
        calculatedAttributes,
      ),
      jsonSchema: jsonSchema,
    );
  }

  /// Sérialise le payload en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'document': document,
    if (calculatedAttributes.isNotEmpty)
      'calculatedAttributes': [
        for (final attr in calculatedAttributes) attr.toJson(),
      ],
    if (jsonSchema != null) 'jsonSchema': jsonSchema,
  };
}

/// Bundle complet d'une application `SuperDesigner` chargée en lecture seule
/// dans le lecteur Web/WASM (strictement en mémoire, sans `super_backend`).
@immutable
class SuperDesignerWebBundle {
  /// Crée un bundle applicatif complet.
  const SuperDesignerWebBundle({
    required this.appName,
    required this.appearanceJson,
    this.initialLocation,
    this.repositories = const <SuperDesignerWebRepositoryPayload>[],
    this.version = 1,
  });

  /// Version du format de bundle.
  final int version;

  /// Titre de l'application affichée dans l'onglet navigateur.
  final String appName;

  /// Route initiale souhaitée (`'/'` par défaut).
  final String? initialLocation;

  /// Document JSON complet de l'[Appearance] (incluant toutes les pages fusionnées).
  final Map<String, dynamic> appearanceJson;

  /// Liste des repositories JSON à hydrater strictement en mémoire.
  final List<SuperDesignerWebRepositoryPayload> repositories;

  /// Décode un bundle complet depuis JSON.
  factory SuperDesignerWebBundle.fromJson(Map<String, dynamic> json) {
    final appName = (json['appName'] as String?)?.trim();
    final initialLocation = (json['initialLocation'] as String?)?.trim();
    final rawAppearance = json['appearance'];
    if (rawAppearance is! Map) {
      throw const FormatException(
        'Le bundle applicatif ne contient pas de document "appearance" valide.',
      );
    }
    final appearanceJson = rawAppearance.map(
      (key, value) => MapEntry(key.toString(), value),
    );
    final rawRepos = json['repositories'];
    final repositories = <SuperDesignerWebRepositoryPayload>[];
    if (rawRepos is List) {
      for (final item in rawRepos) {
        if (item is Map) {
          repositories.add(
            SuperDesignerWebRepositoryPayload.fromJson(
              item.map((k, v) => MapEntry(k.toString(), v)),
            ),
          );
        }
      }
    }
    return SuperDesignerWebBundle(
      version: (json['version'] as int?) ?? 1,
      appName: (appName == null || appName.isEmpty) ? 'SuperDesigner' : appName,
      initialLocation: (initialLocation == null || initialLocation.isEmpty)
          ? null
          : initialLocation,
      appearanceJson: appearanceJson,
      repositories: List<SuperDesignerWebRepositoryPayload>.unmodifiable(
        repositories,
      ),
    );
  }

  /// Sérialise le bundle en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'version': version,
    'appName': appName,
    if (initialLocation != null) 'initialLocation': initialLocation,
    'appearance': appearanceJson,
    'repositories': [for (final repo in repositories) repo.toJson()],
  };
}

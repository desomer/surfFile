/// Modèles immuables des dossiers de code source locaux rattachés en lecture
/// seule aux services SI et tickets ([CodebaseSourceRoot], [LocalCodebaseLinks]).
///
/// Les chemins absolus machine sont stockés exclusivement dans
/// `<workspace>/.local/codebase_links.json` (ignoré par Git) afin de ne jamais
/// versionner de chemins spécifiques à un poste développeur.
library;

import 'package:flutter/foundation.dart';

/// Racine de code source locale exposée en lecture seule aux outils IA
/// (ex. atelier Three Amigos).
@immutable
class CodebaseSourceRoot {
  /// Crée une racine de code source locale.
  const CodebaseSourceRoot({
    required this.id,
    required this.label,
    required this.path,
    this.serviceId,
    this.serviceName,
    this.isFromServiceMapping = false,
    this.existsOnDisk = true,
    this.isGitRepo = false,
  });

  /// Identifiant court stable utilisé par les outils IA (`rootId`, ex. `svc_billing` ou `dir_1`).
  final String id;

  /// Nom lisible affiché dans l'UI et les prompts (jamais le chemin machine complet si non requis).
  final String label;

  /// Chemin absolu sur le disque local.
  final String path;

  /// Identifiant du service SI du catalogue associé (`Microservice.id`), si applicable.
  final String? serviceId;

  /// Nom du service SI associé, si applicable.
  final String? serviceName;

  /// Indique si cette racine provient du mapping local Service SI → dossier.
  final bool isFromServiceMapping;

  /// Indique si [path] existe actuellement sur le disque local.
  final bool existsOnDisk;

  /// Indique si un dépôt Git (`.git`) a été détecté à la racine [path].
  final bool isGitRepo;

  /// Copie modifiée.
  CodebaseSourceRoot copyWith({
    String? id,
    String? label,
    String? path,
    String? serviceId,
    bool clearServiceId = false,
    String? serviceName,
    bool clearServiceName = false,
    bool? isFromServiceMapping,
    bool? existsOnDisk,
    bool? isGitRepo,
  }) => CodebaseSourceRoot(
    id: id ?? this.id,
    label: label ?? this.label,
    path: path ?? this.path,
    serviceId: clearServiceId ? null : (serviceId ?? this.serviceId),
    serviceName: clearServiceName ? null : (serviceName ?? this.serviceName),
    isFromServiceMapping: isFromServiceMapping ?? this.isFromServiceMapping,
    existsOnDisk: existsOnDisk ?? this.existsOnDisk,
    isGitRepo: isGitRepo ?? this.isGitRepo,
  );

  @override
  bool operator ==(Object other) =>
      other is CodebaseSourceRoot &&
      other.id == id &&
      other.label == label &&
      other.path == path &&
      other.serviceId == serviceId &&
      other.serviceName == serviceName &&
      other.isFromServiceMapping == isFromServiceMapping &&
      other.existsOnDisk == existsOnDisk &&
      other.isGitRepo == isGitRepo;

  @override
  int get hashCode => Object.hash(
    id,
    label,
    path,
    serviceId,
    serviceName,
    isFromServiceMapping,
    existsOnDisk,
    isGitRepo,
  );
}

/// Table locale (hors Git) associant les services SI et les tickets à leurs
/// dossiers de code source sur la machine courante.
@immutable
class LocalCodebaseLinks {
  /// Crée une table immuable de liaisons locales.
  LocalCodebaseLinks({
    Map<String, String> serviceDirectories = const <String, String>{},
    Map<String, List<String>> requestDirectories =
        const <String, List<String>>{},
  }) : serviceDirectories = Map<String, String>.unmodifiable(<String, String>{
         for (final entry in serviceDirectories.entries)
           if (entry.key.trim().isNotEmpty && entry.value.trim().isNotEmpty)
             entry.key.trim(): entry.value.trim(),
       }),
       requestDirectories = Map<String, List<String>>.unmodifiable(
         <String, List<String>>{
           for (final entry in requestDirectories.entries)
             if (entry.key.trim().isNotEmpty)
               if (_cleanPaths(entry.value).isNotEmpty)
                 entry.key.trim(): List<String>.unmodifiable(
                   _cleanPaths(entry.value),
                 ),
         },
       );

  /// Table vide.
  static final LocalCodebaseLinks empty = LocalCodebaseLinks();

  /// Format logique du fichier `.local/codebase_links.json`.
  static const String formatId = 'super_spec_forge.local_codebase_links';

  /// Version du format JSON.
  static const int formatVersion = 1;

  /// Mapping `serviceId` (`Microservice.id`) → chemin absolu local du dossier source.
  final Map<String, String> serviceDirectories;

  /// Mapping `requestId` (`RunRequest.id`) → chemins absolus locaux attachés au ticket.
  final Map<String, List<String>> requestDirectories;

  /// Retourne le dossier local mappé pour [serviceId], ou `null`.
  String? directoryForService(String serviceId) =>
      serviceDirectories[serviceId.trim()];

  /// Retourne la liste des dossiers explicitement attachés au ticket [requestId].
  List<String> directoriesForRequest(String requestId) =>
      requestDirectories[requestId.trim()] ?? const <String>[];

  /// Retourne une copie mettant à jour (ou supprimant si vide/`null`) le dossier de [serviceId].
  LocalCodebaseLinks withServiceDirectory(String serviceId, String? path) {
    final key = serviceId.trim();
    if (key.isEmpty) return this;
    final next = Map<String, String>.from(serviceDirectories);
    final trimmed = path?.trim() ?? '';
    if (trimmed.isEmpty) {
      next.remove(key);
    } else {
      next[key] = trimmed;
    }
    return LocalCodebaseLinks(
      serviceDirectories: next,
      requestDirectories: requestDirectories,
    );
  }

  /// Retourne une copie remplaçant la liste des dossiers du ticket [requestId].
  LocalCodebaseLinks withRequestDirectories(
    String requestId,
    List<String> paths,
  ) {
    final key = requestId.trim();
    if (key.isEmpty) return this;
    final next = Map<String, List<String>>.from(requestDirectories);
    final cleaned = _cleanPaths(paths);
    if (cleaned.isEmpty) {
      next.remove(key);
    } else {
      next[key] = cleaned;
    }
    return LocalCodebaseLinks(
      serviceDirectories: serviceDirectories,
      requestDirectories: next,
    );
  }

  /// Sérialise en JSON pour `.local/codebase_links.json`.
  Map<String, Object?> toJson() => <String, Object?>{
    'format': formatId,
    'version': formatVersion,
    'serviceDirectories': serviceDirectories,
    'requestDirectories': requestDirectories,
  };

  /// Désérialise depuis JSON (tolérant aux entrées malformées).
  factory LocalCodebaseLinks.fromJson(Object? raw) {
    if (raw is! Map) return empty;
    final rawServices = raw['serviceDirectories'];
    final services = <String, String>{};
    if (rawServices is Map) {
      for (final entry in rawServices.entries) {
        final key = entry.key.toString().trim();
        final value = entry.value is String
            ? (entry.value as String).trim()
            : '';
        if (key.isNotEmpty && value.isNotEmpty) {
          services[key] = value;
        }
      }
    }
    final rawRequests = raw['requestDirectories'];
    final requests = <String, List<String>>{};
    if (rawRequests is Map) {
      for (final entry in rawRequests.entries) {
        final key = entry.key.toString().trim();
        if (key.isEmpty || entry.value is! List) continue;
        final cleaned = _cleanPaths([
          for (final item in entry.value as List)
            if (item is String) item,
        ]);
        if (cleaned.isNotEmpty) {
          requests[key] = cleaned;
        }
      }
    }
    return LocalCodebaseLinks(
      serviceDirectories: services,
      requestDirectories: requests,
    );
  }

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    if (other is! LocalCodebaseLinks) return false;
    if (!mapEquals(other.serviceDirectories, serviceDirectories)) return false;
    if (other.requestDirectories.length != requestDirectories.length) {
      return false;
    }
    for (final entry in requestDirectories.entries) {
      final otherList = other.requestDirectories[entry.key];
      if (otherList == null || !listEquals(otherList, entry.value)) {
        return false;
      }
    }
    return true;
  }

  @override
  int get hashCode => Object.hash(
    Object.hashAllUnordered(
      serviceDirectories.entries.map((e) => Object.hash(e.key, e.value)),
    ),
    Object.hashAllUnordered(
      requestDirectories.entries.map(
        (e) => Object.hash(e.key, Object.hashAll(e.value)),
      ),
    ),
  );

  static List<String> _cleanPaths(Iterable<String> rawPaths) {
    final result = <String>[];
    final seen = <String>{};
    for (final raw in rawPaths) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) continue;
      final key = normalizeCodebasePathKey(trimmed);
      if (seen.add(key)) {
        result.add(trimmed);
      }
    }
    return result;
  }
}

/// Normalise un chemin de dossier pour la déduplication (insensible à la casse
/// et aux séparateurs finaux sur Windows).
String normalizeCodebasePathKey(String rawPath) {
  var p = rawPath.trim().replaceAll('/', '\\');
  while (p.length > 3 && p.endsWith('\\')) {
    p = p.substring(0, p.length - 1);
  }
  return p.toLowerCase();
}

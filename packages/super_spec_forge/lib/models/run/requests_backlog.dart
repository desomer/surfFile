/// Modèles immuables de registre et de cycle de vie des backlogs de demandes
/// Build et Run ([RequestsBacklogStatus], [RequestsBacklogDescriptor],
/// [RequestsBacklogRegistry]).
library;

import 'package:flutter/foundation.dart';

import 'run_requests_ui_state.dart';

/// Statut de cycle de vie d'un backlog de demandes.
enum RequestsBacklogStatus {
  /// Backlog actif, affiché en priorité dans le fil d'Ariane et les compteurs.
  active('Actif'),

  /// Backlog archivé, conservé pour consultation ou restauration ultérieure.
  archived('Archivé');

  /// Construit un statut de backlog.
  const RequestsBacklogStatus(this.label);

  /// Libellé français affiché dans l'UI.
  final String label;

  /// Vrai si le backlog est actif.
  bool get isActive => this == RequestsBacklogStatus.active;

  /// Vrai si le backlog est archivé.
  bool get isArchived => this == RequestsBacklogStatus.archived;

  /// Désérialise depuis JSON.
  static RequestsBacklogStatus fromJson(Object? raw) {
    if (raw is String && raw.trim().toLowerCase() == 'archived') {
      return RequestsBacklogStatus.archived;
    }
    return RequestsBacklogStatus.active;
  }
}

/// Descripteur immuable d'un backlog de demandes (Run ou Build).
@immutable
class RequestsBacklogDescriptor {
  /// Identifiant réservé du backlog racine rétrocompatible.
  static const String defaultId = 'default';

  /// Crée un descripteur de backlog.
  RequestsBacklogDescriptor({
    required this.id,
    required this.name,
    this.description = '',
    this.status = RequestsBacklogStatus.active,
    this.folderSlug,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? archivedAt,
  }) : createdAt = (createdAt ?? DateTime.now()).toUtc(),
       updatedAt = (updatedAt ?? createdAt ?? DateTime.now()).toUtc(),
       archivedAt = archivedAt?.toUtc();

  /// Crée le descripteur par défaut pour un [scope] (`run` ou `build`).
  factory RequestsBacklogDescriptor.defaultForScope(
    RequestsBacklogScope scope,
  ) => RequestsBacklogDescriptor(
    id: defaultId,
    name: scope == RequestsBacklogScope.build
        ? 'Backlog principal'
        : 'Backlog Run principal',
    description: scope == RequestsBacklogScope.build
        ? 'Backlog principal des évolutions, chantiers techniques et stories Build.'
        : 'Backlog principal des incidents, anomalies et demandes d’exploitation Run.',
    status: RequestsBacklogStatus.active,
    folderSlug: null,
  );

  /// Identifiant stable (`'default'` ou `'bkl_...'`).
  final String id;

  /// Nom lisible affiché dans le fil d'Ariane et les dialogues.
  final String name;

  /// Description optionnelle du périmètre ou de l'objectif du backlog.
  final String description;

  /// Statut dans le cycle de vie (`active` ou `archived`).
  final RequestsBacklogStatus status;

  /// Sous-dossier relatif sous `<folder>/backlogs/<folderSlug>/` (`null` pour le
  /// backlog racine stocké directement sous `<folder>/requests/`).
  final String? folderSlug;

  /// Date UTC de création.
  final DateTime createdAt;

  /// Date UTC de dernière mise à jour.
  final DateTime updatedAt;

  /// Date UTC d'archivage (`null` lorsque actif).
  final DateTime? archivedAt;

  /// Indique si ce backlog correspond au stockage racine rétrocompatible.
  bool get usesRootStorage =>
      folderSlug == null || folderSlug!.trim().isEmpty;

  /// Indique si ce backlog est actif.
  bool get isActive => status.isActive;

  /// Indique si ce backlog est archivé.
  bool get isArchived => status.isArchived;

  /// Copie modifiée.
  RequestsBacklogDescriptor copyWith({
    String? id,
    String? name,
    String? description,
    RequestsBacklogStatus? status,
    String? folderSlug,
    bool clearFolderSlug = false,
    DateTime? createdAt,
    DateTime? updatedAt,
    DateTime? archivedAt,
    bool clearArchivedAt = false,
  }) => RequestsBacklogDescriptor(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    status: status ?? this.status,
    folderSlug: clearFolderSlug ? null : (folderSlug ?? this.folderSlug),
    createdAt: createdAt ?? this.createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
    archivedAt: clearArchivedAt ? null : (archivedAt ?? this.archivedAt),
  );

  /// Valide les invariants métier.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException('Identifiant de backlog requis.');
    }
    if (name.trim().isEmpty) {
      throw const FormatException('Le nom du backlog est requis.');
    }
  }

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    if (description.trim().isNotEmpty) 'description': description.trim(),
    'status': status.name,
    if (folderSlug != null && folderSlug!.trim().isNotEmpty)
      'folderSlug': folderSlug!.trim(),
    'createdAt': createdAt.toUtc().toIso8601String(),
    'updatedAt': updatedAt.toUtc().toIso8601String(),
    if (archivedAt != null) 'archivedAt': archivedAt!.toUtc().toIso8601String(),
  };

  /// Désérialise depuis JSON.
  factory RequestsBacklogDescriptor.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Descripteur de backlog JSON invalide.');
    }
    final now = DateTime.now().toUtc();
    DateTime parseDate(Object? v, DateTime fallback) =>
        v is String && v.trim().isNotEmpty
            ? (DateTime.tryParse(v)?.toUtc() ?? fallback)
            : fallback;
    DateTime? parseNullableDate(Object? v) =>
        v is String && v.trim().isNotEmpty
            ? DateTime.tryParse(v)?.toUtc()
            : null;
    final created = parseDate(raw['createdAt'], now);
    final updated = parseDate(raw['updatedAt'], created);
    final rawSlug = (raw['folderSlug'] as String?)?.trim();
    return RequestsBacklogDescriptor(
      id: (raw['id'] as String? ?? '').trim(),
      name: (raw['name'] as String? ?? '').trim(),
      description: (raw['description'] as String? ?? '').trim(),
      status: RequestsBacklogStatus.fromJson(raw['status']),
      folderSlug: (rawSlug == null || rawSlug.isEmpty) ? null : rawSlug,
      createdAt: created,
      updatedAt: updated,
      archivedAt: parseNullableDate(raw['archivedAt']),
    );
  }

  @override
  bool operator ==(Object other) =>
      other is RequestsBacklogDescriptor &&
      other.id == id &&
      other.name == name &&
      other.description == description &&
      other.status == status &&
      other.folderSlug == folderSlug &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt &&
      other.archivedAt == archivedAt;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    description,
    status,
    folderSlug,
    createdAt,
    updatedAt,
    archivedAt,
  );
}

/// Registre immuable de l'ensemble des backlogs d'un espace (`run` ou `build`)
/// et de l'identifiant du backlog actuellement sélectionné.
@immutable
class RequestsBacklogRegistry {
  /// Crée un registre de backlogs.
  RequestsBacklogRegistry({
    required List<RequestsBacklogDescriptor> backlogs,
    required this.activeBacklogId,
  }) : backlogs = List<RequestsBacklogDescriptor>.unmodifiable(backlogs);

  /// Crée le registre initial contenant uniquement le backlog racine par défaut.
  factory RequestsBacklogRegistry.defaultForScope(RequestsBacklogScope scope) {
    final root = RequestsBacklogDescriptor.defaultForScope(scope);
    return RequestsBacklogRegistry(
      backlogs: <RequestsBacklogDescriptor>[root],
      activeBacklogId: root.id,
    );
  }

  /// Liste ordonnée de tous les backlogs (actifs et archivés).
  final List<RequestsBacklogDescriptor> backlogs;

  /// Identifiant du backlog actuellement sélectionné dans l'UI.
  final String activeBacklogId;

  /// Backlogs actuellement actifs.
  List<RequestsBacklogDescriptor> get activeBacklogs =>
      backlogs.where((b) => b.isActive).toList(growable: false);

  /// Backlogs archivés.
  List<RequestsBacklogDescriptor> get archivedBacklogs =>
      backlogs.where((b) => b.isArchived).toList(growable: false);

  /// Recherche un backlog par [id], ou `null`.
  RequestsBacklogDescriptor? byId(String? id) {
    if (id == null || id.trim().isEmpty) return null;
    for (final item in backlogs) {
      if (item.id == id) return item;
    }
    return null;
  }

  /// Backlog effectivement actif (ou premier actif / premier disponible en repli).
  RequestsBacklogDescriptor get effectiveActiveBacklog =>
      byId(activeBacklogId) ?? activeBacklogs.firstOrNull ?? backlogs.first;

  /// Indique si le backlog [id] peut être archivé (au moins un autre actif requis).
  bool canArchive(String id) {
    final target = byId(id);
    if (target == null || target.isArchived) return false;
    return activeBacklogs.length > 1;
  }

  /// Indique si le backlog [id] peut être supprimé (au moins un autre actif requis
  /// lorsque [id] est actif, ou toujours supprimable s'il est déjà archivé et qu'un
  /// backlog actif existe).
  bool canDelete(String id) {
    final target = byId(id);
    if (target == null || backlogs.length <= 1) return false;
    if (target.isArchived) return activeBacklogs.isNotEmpty;
    return activeBacklogs.length > 1;
  }

  /// Retourne une copie avec [descriptor] ajouté ou remplacé.
  RequestsBacklogRegistry upsert(
    RequestsBacklogDescriptor descriptor, {
    String? nextActiveId,
  }) {
    final idx = backlogs.indexWhere((b) => b.id == descriptor.id);
    final next = List<RequestsBacklogDescriptor>.from(backlogs);
    if (idx >= 0) {
      next[idx] = descriptor;
    } else {
      next.add(descriptor);
    }
    return RequestsBacklogRegistry(
      backlogs: next,
      activeBacklogId: nextActiveId ?? activeBacklogId,
    );
  }

  /// Retourne une copie sans le backlog [id], en ajustant [activeBacklogId] si besoin.
  RequestsBacklogRegistry remove(String id) {
    final next = backlogs.where((b) => b.id != id).toList();
    if (next.isEmpty) return this;
    final nextActive = activeBacklogId == id
        ? (next.where((b) => b.isActive).firstOrNull ?? next.first).id
        : activeBacklogId;
    return RequestsBacklogRegistry(
      backlogs: next,
      activeBacklogId: nextActive,
    );
  }

  /// Retourne une copie avec un nouvel [activeBacklogId].
  RequestsBacklogRegistry withActive(String id) => RequestsBacklogRegistry(
    backlogs: backlogs,
    activeBacklogId: byId(id)?.id ?? activeBacklogId,
  );

  /// Valide les invariants du registre.
  void validate() {
    if (backlogs.isEmpty) {
      throw const FormatException(
        'Le registre de backlogs doit contenir au moins un backlog.',
      );
    }
    final ids = <String>{};
    for (final b in backlogs) {
      b.validate();
      if (!ids.add(b.id)) {
        throw FormatException('Doublon d’identifiant de backlog : ${b.id}');
      }
    }
    if (activeBacklogs.isEmpty) {
      throw const FormatException(
        'Au moins un backlog actif doit exister dans le registre.',
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      other is RequestsBacklogRegistry &&
      listEquals(other.backlogs, backlogs) &&
      other.activeBacklogId == activeBacklogId;

  @override
  int get hashCode => Object.hash(Object.hashAll(backlogs), activeBacklogId);
}

/// Modèles immuables des filtres transverses et des profils de vue sauvegardés
/// de l'atelier « Design > Urbanisation & Context Map »
/// ([ContextMapFilterState], [ContextMapViewProfile]).
library;

import 'package:flutter/foundation.dart';

import 'c4_architecture_spec.dart';
import 'context_map_spec.dart';
import 'domain_catalog.dart';
import 'system_capability.dart';

/// État immuable des filtres transverses de l'atelier Urbanisation & Context Map.
///
/// Tous les filtres sélectifs supportent la multi-sélection :
/// - logique **OU** au sein d'un même filtre (ensemble vide = aucune restriction) ;
/// - logique **ET** entre filtres distincts.
@immutable
class ContextMapFilterState {
  /// Crée un état de filtres.
  const ContextMapFilterState({
    this.searchQuery = '',
    this.domainIds = const <String>{},
    this.boundedContextIds = const <String>{},
    this.strategicTypes = const <CapabilityStrategicType>{},
    this.ownerTeams = const <String>{},
    this.maturities = const <CapabilityMaturity>{},
    this.relationTypes = const <DddRelationType>{},
    this.dependencyModes = const <ContextDependencyMode>{},
    this.criticalities = const <ContextDependencyCriticality>{},
    this.systemKinds = const <DomainSystemKind>{},
    this.c4ContainerKinds = const <C4ContainerKind>{},
    this.unlinkedOnly = false,
    this.onlyPendingModeration = false,
  });

  /// État sans aucun filtre actif.
  static const ContextMapFilterState empty = ContextMapFilterState();

  /// Requête de recherche libre (nom, code, équipe, technologie, description).
  final String searchQuery;

  /// Identifiants des domaines applicatifs filtrés (multi-sélection, vide = tous).
  final Set<String> domainIds;

  /// Identifiants des Bounded Contexts filtrés (multi-sélection, vide = tous).
  final Set<String> boundedContextIds;

  /// Classifications stratégiques DDD (`Core`, `Supporting`, `Generic`), vide = toutes.
  final Set<CapabilityStrategicType> strategicTypes;

  /// Équipes responsables (`ownerTeam`), vide = toutes.
  final Set<String> ownerTeams;

  /// Maturités / cycles de vie (`Cible`, `Existante`, `En évolution`, `À décommissionner`).
  final Set<CapabilityMaturity> maturities;

  /// Patterns stratégiques DDD de relation (`OHS/PL`, `ACL`, `CS`, `SK`…).
  final Set<DddRelationType> relationTypes;

  /// Modes d'échange techniques (`API Synchrone`, `Événement Asynchrone`, `DB`…).
  final Set<ContextDependencyMode> dependencyModes;

  /// Criticités opérationnelles d'une relation ou dépendance.
  final Set<ContextDependencyCriticality> criticalities;

  /// Catégories d'urbanisme d'applicatifs filtrées (multi-sélection, vide = toutes).
  final Set<DomainSystemKind> systemKinds;

  /// Catégories techniques de conteneurs C4 (`Web`, `API`, `DB`, `Broker`…).
  final Set<C4ContainerKind> c4ContainerKinds;

  /// N'affiche que les éléments non rattachés / orphelins selon l'étape.
  final bool unlinkedOnly;

  /// N'affiche que les éléments ajoutés ou modifiés (IA / Reverse Spec /
  /// Reverse Design) en attente de validation (`pendingReview`).
  final bool onlyPendingModeration;

  /// Domaine unique lorsqu'un seul domaine est sélectionné, sinon `null`.
  String? get singleDomainId => domainIds.length == 1 ? domainIds.first : null;

  /// Bounded Context unique lorsqu'un seul contexte est sélectionné, sinon `null`.
  String? get singleBoundedContextId =>
      boundedContextIds.length == 1 ? boundedContextIds.first : null;

  /// Classification stratégique unique lorsqu'une seule est sélectionnée, sinon `null`.
  CapabilityStrategicType? get singleStrategicType =>
      strategicTypes.length == 1 ? strategicTypes.first : null;

  /// Vrai si [team] correspond au filtre [ownerTeams] (insensible à la casse).
  bool matchesOwnerTeam(String team) {
    if (ownerTeams.isEmpty) return true;
    final folded = team.trim().toLowerCase();
    if (folded.isEmpty) return false;
    return ownerTeams.any((t) => t.trim().toLowerCase() == folded);
  }

  /// Vrai si une recherche textuelle non vide est saisie.
  bool get hasSearch => searchQuery.trim().isNotEmpty;

  /// Vrai si au moins un filtre avancé (2e ligne) est actif.
  bool get hasAdvancedFilter => advancedActiveCount > 0;

  /// Nombre de sélections actives dans les filtres avancés (2e ligne).
  int get advancedActiveCount =>
      maturities.length +
      relationTypes.length +
      dependencyModes.length +
      criticalities.length +
      systemKinds.length +
      c4ContainerKinds.length +
      (unlinkedOnly ? 1 : 0);

  /// Nombre total de sélections de filtres actives (principaux + avancés).
  int get activeCount =>
      (hasSearch ? 1 : 0) +
      domainIds.where((id) => id.isNotEmpty).length +
      boundedContextIds.where((id) => id.isNotEmpty).length +
      strategicTypes.length +
      ownerTeams.where((t) => t.trim().isNotEmpty).length +
      (onlyPendingModeration ? 1 : 0) +
      advancedActiveCount;

  /// Vrai si au moins un filtre est actif.
  bool get hasAnyFilter => activeCount > 0;

  /// Vrai si un filtre structurel portant sur les Bounded Contexts est actif.
  bool get hasBoundedContextScopeFilter =>
      domainIds.any((id) => id.isNotEmpty) ||
      boundedContextIds.any((id) => id.isNotEmpty) ||
      strategicTypes.isNotEmpty ||
      ownerTeams.any((t) => t.trim().isNotEmpty);

  /// Résumé compact lisible des filtres actifs (enrichi des noms du [catalog] si fourni).
  String describeSummary({DomainCatalog? catalog}) {
    if (!hasAnyFilter) return 'Vue complète (sans filtre)';
    final parts = <String>[];
    if (domainIds.isNotEmpty) {
      if (domainIds.length == 1 && catalog != null) {
        final dom = catalog.domains
            .where((d) => d.id == domainIds.first)
            .firstOrNull;
        parts.add(dom?.name ?? '1 domaine');
      } else {
        parts.add(
          '${domainIds.length} domaine${domainIds.length > 1 ? 's' : ''}',
        );
      }
    }
    if (boundedContextIds.isNotEmpty) {
      if (boundedContextIds.length == 1 && catalog != null) {
        final bc = catalog.boundedContextById(boundedContextIds.first);
        parts.add(bc?.name ?? '1 BC');
      } else {
        parts.add('${boundedContextIds.length} BC');
      }
    }
    if (strategicTypes.isNotEmpty) {
      parts.add(
        [
          for (final t in CapabilityStrategicType.values)
            if (strategicTypes.contains(t)) t.label,
        ].join(', '),
      );
    }
    if (ownerTeams.isNotEmpty) {
      parts.add(
        ownerTeams.length == 1
            ? ownerTeams.first
            : '${ownerTeams.length} équipes',
      );
    }
    if (maturities.isNotEmpty) {
      parts.add(
        [
          for (final m in CapabilityMaturity.values)
            if (maturities.contains(m)) m.label,
        ].join(', '),
      );
    }
    if (relationTypes.isNotEmpty) {
      parts.add(
        [
          for (final r in DddRelationType.values)
            if (relationTypes.contains(r)) r.shortCode,
        ].join(', '),
      );
    }
    if (dependencyModes.isNotEmpty) {
      parts.add(
        [
          for (final m in ContextDependencyMode.values)
            if (dependencyModes.contains(m)) m.shortLabel,
        ].join(', '),
      );
    }
    if (criticalities.isNotEmpty) {
      parts.add(
        [
          for (final c in ContextDependencyCriticality.values)
            if (criticalities.contains(c)) c.label,
        ].join(', '),
      );
    }
    if (systemKinds.isNotEmpty) {
      final labels = [
        for (final k in DomainSystemKind.values)
          if (systemKinds.contains(k)) k.shortLabel,
      ];
      parts.add(
        labels.length <= 2 ? labels.join(', ') : '${labels.length} types app.',
      );
    }
    if (c4ContainerKinds.isNotEmpty) {
      final labels = [
        for (final k in C4ContainerKind.values)
          if (c4ContainerKinds.contains(k)) k.shortLabel,
      ];
      parts.add(
        labels.length <= 2 ? labels.join(', ') : '${labels.length} types C4',
      );
    }
    if (unlinkedOnly) parts.add('Non rattachés');
    if (onlyPendingModeration) parts.add('À modérer');
    if (hasSearch) parts.add('« ${searchQuery.trim()} »');
    return parts.join(' · ');
  }

  /// Extrait la liste triée des équipes (`ownerTeam`) distinctes du [catalog].
  static List<String> availableOwnerTeams(DomainCatalog catalog) {
    final byFold = <String, String>{};
    void collect(String raw) {
      final trimmed = raw.trim();
      if (trimmed.isEmpty) return;
      byFold.putIfAbsent(trimmed.toLowerCase(), () => trimmed);
    }

    for (final cap in catalog.enterpriseCapabilities) {
      collect(cap.ownerTeam);
    }
    for (final bc in catalog.boundedContexts) {
      collect(bc.ownerTeam);
    }
    for (final fn in catalog.businessFunctions) {
      collect(fn.ownerTeam);
    }
    for (final vs in catalog.valueStreams) {
      collect(vs.ownerTeam);
    }
    for (final proc in catalog.businessProcesses) {
      collect(proc.ownerTeam);
    }
    final list = byFold.values.toList()
      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
    return list;
  }

  /// Retourne une copie cohérente vis-à-vis des entités présentes dans [catalog].
  ContextMapFilterState sanitizedFor(DomainCatalog catalog) {
    final catalogDomainIds = <String>{for (final d in catalog.domains) d.id};
    final validDomainIds = <String>{
      for (final id in domainIds)
        if (catalogDomainIds.contains(id)) id,
    };
    final validBcIds = <String>{
      for (final id in boundedContextIds)
        if (catalog.boundedContexts.any(
          (bc) =>
              bc.id == id &&
              (validDomainIds.isEmpty || validDomainIds.contains(bc.domainId)),
        ))
          id,
    };
    final teamsByFold = <String, String>{
      for (final t in availableOwnerTeams(catalog)) t.toLowerCase(): t,
    };
    final validTeams = <String>{
      for (final t in ownerTeams)
        if (teamsByFold.containsKey(t.trim().toLowerCase()))
          teamsByFold[t.trim().toLowerCase()]!,
    };
    if (setEquals(validDomainIds, domainIds) &&
        setEquals(validBcIds, boundedContextIds) &&
        setEquals(validTeams, ownerTeams)) {
      return this;
    }
    return copyWith(
      domainIds: validDomainIds,
      clearDomainIds: validDomainIds.isEmpty,
      boundedContextIds: validBcIds,
      clearBoundedContextIds: validBcIds.isEmpty,
      ownerTeams: validTeams,
      clearOwnerTeams: validTeams.isEmpty,
    );
  }

  static Set<T> _normalizeEnumSet<T extends Enum>(
    Set<T>? next,
    bool clear,
    Set<T> current,
    List<T> allValues,
  ) {
    if (clear) return Set<T>.unmodifiable(const <Never>{});
    if (next == null) return current;
    if (next.isEmpty || next.length >= allValues.length) {
      return Set<T>.unmodifiable(const <Never>{});
    }
    return Set<T>.unmodifiable(next);
  }

  static Set<String> _normalizeStringSet(
    Set<String>? next,
    bool clear,
    Set<String> current,
  ) {
    if (clear) return const <String>{};
    if (next == null) return current;
    final cleaned = <String>{
      for (final item in next)
        if (item.trim().isNotEmpty) item,
    };
    if (cleaned.isEmpty) return const <String>{};
    return Set<String>.unmodifiable(cleaned);
  }

  /// Retourne une copie modifiée de l'état des filtres.
  ContextMapFilterState copyWith({
    String? searchQuery,
    Set<String>? domainIds,
    bool clearDomainIds = false,
    Set<String>? boundedContextIds,
    bool clearBoundedContextIds = false,
    Set<CapabilityStrategicType>? strategicTypes,
    bool clearStrategicTypes = false,
    Set<String>? ownerTeams,
    bool clearOwnerTeams = false,
    Set<CapabilityMaturity>? maturities,
    bool clearMaturities = false,
    Set<DddRelationType>? relationTypes,
    bool clearRelationTypes = false,
    Set<ContextDependencyMode>? dependencyModes,
    bool clearDependencyModes = false,
    Set<ContextDependencyCriticality>? criticalities,
    bool clearCriticalities = false,
    Set<DomainSystemKind>? systemKinds,
    bool clearSystemKinds = false,
    Set<C4ContainerKind>? c4ContainerKinds,
    bool clearC4ContainerKinds = false,
    bool? unlinkedOnly,
    bool? onlyPendingModeration,
  }) => ContextMapFilterState(
    searchQuery: searchQuery ?? this.searchQuery,
    domainIds: _normalizeStringSet(domainIds, clearDomainIds, this.domainIds),
    boundedContextIds: _normalizeStringSet(
      boundedContextIds,
      clearBoundedContextIds,
      this.boundedContextIds,
    ),
    strategicTypes: _normalizeEnumSet(
      strategicTypes,
      clearStrategicTypes,
      this.strategicTypes,
      CapabilityStrategicType.values,
    ),
    ownerTeams: _normalizeStringSet(
      ownerTeams,
      clearOwnerTeams,
      this.ownerTeams,
    ),
    maturities: _normalizeEnumSet(
      maturities,
      clearMaturities,
      this.maturities,
      CapabilityMaturity.values,
    ),
    relationTypes: _normalizeEnumSet(
      relationTypes,
      clearRelationTypes,
      this.relationTypes,
      DddRelationType.values,
    ),
    dependencyModes: _normalizeEnumSet(
      dependencyModes,
      clearDependencyModes,
      this.dependencyModes,
      ContextDependencyMode.values,
    ),
    criticalities: _normalizeEnumSet(
      criticalities,
      clearCriticalities,
      this.criticalities,
      ContextDependencyCriticality.values,
    ),
    systemKinds: _normalizeEnumSet(
      systemKinds,
      clearSystemKinds,
      this.systemKinds,
      DomainSystemKind.values,
    ),
    c4ContainerKinds: _normalizeEnumSet(
      c4ContainerKinds,
      clearC4ContainerKinds,
      this.c4ContainerKinds,
      C4ContainerKind.values,
    ),
    unlinkedOnly: unlinkedOnly ?? this.unlinkedOnly,
    onlyPendingModeration:
        onlyPendingModeration ?? this.onlyPendingModeration,
  );

  /// Sérialise les filtres actifs en JSON compact déterministe.
  Map<String, Object?> toJson() {
    List<String> sortedStrings(Set<String> items) => items.toList()..sort();
    List<String> sortedEnumNames<T extends Enum>(Set<T> items) =>
        [for (final item in items) item.name]..sort();

    return <String, Object?>{
      if (searchQuery.trim().isNotEmpty) 'searchQuery': searchQuery,
      if (domainIds.isNotEmpty) 'domainIds': sortedStrings(domainIds),
      if (boundedContextIds.isNotEmpty)
        'boundedContextIds': sortedStrings(boundedContextIds),
      if (strategicTypes.isNotEmpty)
        'strategicTypes': sortedEnumNames(strategicTypes),
      if (ownerTeams.isNotEmpty) 'ownerTeams': sortedStrings(ownerTeams),
      if (maturities.isNotEmpty) 'maturities': sortedEnumNames(maturities),
      if (relationTypes.isNotEmpty)
        'relationTypes': sortedEnumNames(relationTypes),
      if (dependencyModes.isNotEmpty)
        'dependencyModes': sortedEnumNames(dependencyModes),
      if (criticalities.isNotEmpty)
        'criticalities': sortedEnumNames(criticalities),
      if (systemKinds.isNotEmpty) 'systemKinds': sortedEnumNames(systemKinds),
      if (c4ContainerKinds.isNotEmpty)
        'c4ContainerKinds': sortedEnumNames(c4ContainerKinds),
      if (unlinkedOnly) 'unlinkedOnly': true,
      if (onlyPendingModeration) 'onlyPendingModeration': true,
    };
  }

  /// Désérialise un état de filtres depuis JSON (tolérant aux valeurs inconnues).
  factory ContextMapFilterState.fromJson(Object? raw) {
    if (raw is! Map) return ContextMapFilterState.empty;
    Set<String> parseStrings(Object? value) {
      if (value is! List) return const <String>{};
      return Set<String>.unmodifiable({
        for (final item in value)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      });
    }

    Set<T> parseEnums<T extends Enum>(Object? value, List<T> enumValues) {
      if (value is! List) return Set<T>.unmodifiable(<T>{});
      final byName = <String, T>{for (final v in enumValues) v.name: v};
      final parsed = <T>{
        for (final item in value)
          if (item is String && byName.containsKey(item.trim()))
            byName[item.trim()]!,
      };
      if (parsed.length >= enumValues.length) {
        return Set<T>.unmodifiable(<T>{});
      }
      return Set<T>.unmodifiable(parsed);
    }

    return ContextMapFilterState(
      searchQuery: (raw['searchQuery'] as String?) ?? '',
      domainIds: parseStrings(raw['domainIds']),
      boundedContextIds: parseStrings(raw['boundedContextIds']),
      strategicTypes: parseEnums(
        raw['strategicTypes'],
        CapabilityStrategicType.values,
      ),
      ownerTeams: parseStrings(raw['ownerTeams']),
      maturities: parseEnums(raw['maturities'], CapabilityMaturity.values),
      relationTypes: parseEnums(raw['relationTypes'], DddRelationType.values),
      dependencyModes: parseEnums(
        raw['dependencyModes'],
        ContextDependencyMode.values,
      ),
      criticalities: parseEnums(
        raw['criticalities'],
        ContextDependencyCriticality.values,
      ),
      systemKinds: parseEnums(raw['systemKinds'], DomainSystemKind.values),
      c4ContainerKinds: parseEnums(
        raw['c4ContainerKinds'],
        C4ContainerKind.values,
      ),
      unlinkedOnly: raw['unlinkedOnly'] == true,
      onlyPendingModeration: raw['onlyPendingModeration'] == true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextMapFilterState &&
          other.searchQuery == searchQuery &&
          setEquals(other.domainIds, domainIds) &&
          setEquals(other.boundedContextIds, boundedContextIds) &&
          setEquals(other.strategicTypes, strategicTypes) &&
          setEquals(other.ownerTeams, ownerTeams) &&
          setEquals(other.maturities, maturities) &&
          setEquals(other.relationTypes, relationTypes) &&
          setEquals(other.dependencyModes, dependencyModes) &&
          setEquals(other.criticalities, criticalities) &&
          setEquals(other.systemKinds, systemKinds) &&
          setEquals(other.c4ContainerKinds, c4ContainerKinds) &&
          other.unlinkedOnly == unlinkedOnly &&
          other.onlyPendingModeration == onlyPendingModeration;

  @override
  int get hashCode => Object.hash(
    searchQuery,
    Object.hashAllUnordered(domainIds),
    Object.hashAllUnordered(boundedContextIds),
    Object.hashAllUnordered(strategicTypes),
    Object.hashAllUnordered(ownerTeams),
    Object.hashAllUnordered(maturities),
    Object.hashAllUnordered(relationTypes),
    Object.hashAllUnordered(dependencyModes),
    Object.hashAllUnordered(criticalities),
    Object.hashAllUnordered(systemKinds),
    Object.hashAllUnordered(c4ContainerKinds),
    unlinkedOnly,
    onlyPendingModeration,
  );
}

/// Profil de vue sauvegardé pour l'atelier « Design > Urbanisation & Context Map ».
///
/// Capture de manière immuable l'ensemble des filtres transverses afin de le
/// réappliquer en un clic sur les 5 étapes du wizard et de le partager dans le
/// workspace Git (`domains/architecture/context_map_view_profiles.json`).
@immutable
class ContextMapViewProfile {
  /// Crée un profil de vue Urbanisation & Context Map.
  ContextMapViewProfile({
    required this.id,
    required this.name,
    this.description = '',
    this.filters = ContextMapFilterState.empty,
    this.isDefault = false,
    DateTime? updatedAt,
  }) : updatedAt = updatedAt?.toUtc();

  /// Identifiant unique stable du profil.
  final String id;

  /// Nom lisible du profil (ex. `Core · Backend`, `Squad Finance`).
  final String name;

  /// Description ou contexte d'usage optionnel.
  final String description;

  /// État complet des filtres transverses capturés par le profil.
  final ContextMapFilterState filters;

  /// Vrai si ce profil est chargé automatiquement à l'ouverture de l'atelier.
  final bool isDefault;

  /// Date UTC de dernière modification.
  final DateTime? updatedAt;

  /// Vérifie les invariants du profil.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'L’identifiant du profil de vue Context Map est requis.',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'Le nom du profil de vue Context Map est requis.',
      );
    }
  }

  /// Indique si ce profil correspond exactement aux [filters] courants.
  bool matchesState({
    required ContextMapFilterState filters,
    DomainCatalog? catalog,
  }) {
    final expectedFilters = catalog != null
        ? this.filters.sanitizedFor(catalog)
        : this.filters;
    final actualFilters = catalog != null
        ? filters.sanitizedFor(catalog)
        : filters;
    return expectedFilters == actualFilters;
  }

  /// Résumé compact lisible des principaux filtres du profil.
  String get summaryLine => filters.describeSummary();

  /// Résumé enrichi avec les libellés résolus depuis [catalog].
  String describeSummary({DomainCatalog? catalog}) =>
      filters.describeSummary(catalog: catalog);

  /// Retourne une copie modifiée du profil.
  ContextMapViewProfile copyWith({
    String? id,
    String? name,
    String? description,
    ContextMapFilterState? filters,
    bool? isDefault,
    DateTime? updatedAt,
  }) => ContextMapViewProfile(
    id: id ?? this.id,
    name: name ?? this.name,
    description: description ?? this.description,
    filters: filters ?? this.filters,
    isDefault: isDefault ?? this.isDefault,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  /// Sérialise le profil en JSON déterministe.
  Map<String, Object?> toJson() {
    final filterJson = filters.toJson();
    return <String, Object?>{
      'id': id,
      'name': name,
      if (description.trim().isNotEmpty) 'description': description.trim(),
      if (filterJson.isNotEmpty) 'filters': filterJson,
      if (isDefault) 'isDefault': true,
      if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
    };
  }

  /// Désérialise et valide un profil depuis JSON.
  factory ContextMapViewProfile.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('Profil de vue Context Map invalide.');
    }
    final rawDate = raw['updatedAt'];
    final profile = ContextMapViewProfile(
      id: (raw['id'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      description: (raw['description'] as String?)?.trim() ?? '',
      filters: ContextMapFilterState.fromJson(raw['filters']),
      isDefault: raw['isDefault'] == true,
      updatedAt: rawDate is String ? DateTime.tryParse(rawDate)?.toUtc() : null,
    );
    profile.validate();
    return profile;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is ContextMapViewProfile &&
          other.id == id &&
          other.name == name &&
          other.description == description &&
          other.filters == filters &&
          other.isDefault == isDefault &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode =>
      Object.hash(id, name, description, filters, isDefault, updatedAt);
}

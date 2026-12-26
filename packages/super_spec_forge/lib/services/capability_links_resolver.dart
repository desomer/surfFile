/// Résolveur unifié des Règles de gestion (RG Spec et promues en Design) et
/// des Use Cases (Design) liables aux Fonctions applicatives ([CapabilityLinksResolver]).
library;

import 'package:flutter/foundation.dart';

import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/spec_forge_project.dart';
import '../models/usecase_orchestration_spec.dart';

/// Filtre d'affichage des règles de gestion selon leur statut de promotion Design.
enum BusinessRulePromotionFilter {
  /// Toutes les règles de gestion (promues et non promues).
  all('Toutes'),

  /// Uniquement les règles promues dans un contrat Design.
  promoted('Promues'),

  /// Uniquement les règles présentes côté Spec et non encore promues en Design.
  unpromoted('Non promues');

  /// Construit un filtre de promotion.
  const BusinessRulePromotionFilter(this.label);

  /// Libellé affiché dans les filtres.
  final String label;
}

/// Emplacement Design où une règle de gestion a été promue (domaine + contrat).
@immutable
class CapabilityBusinessRulePromotionLocation {
  /// Crée un emplacement de promotion Design.
  const CapabilityBusinessRulePromotionLocation({
    required this.domainId,
    required this.domainName,
    required this.entryId,
    required this.entryName,
  });

  /// Identifiant du domaine Design.
  final String domainId;

  /// Nom du domaine Design.
  final String domainName;

  /// Identifiant de l'entrée de contrat (`JsonNode.id`).
  final String entryId;

  /// Nom technique/affiché du contrat Design portant la règle.
  final String entryName;

  /// Libellé synthétique (`Contrat · Domaine`).
  String get label => '$entryName · $domainName';

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is CapabilityBusinessRulePromotionLocation &&
          other.domainId == domainId &&
          other.domainName == domainName &&
          other.entryId == entryId &&
          other.entryName == entryName;

  @override
  int get hashCode => Object.hash(domainId, domainName, entryId, entryName);
}

/// Règle de gestion candidate au lien sur une fonction ou sous-fonction applicative.
@immutable
class CapabilityBusinessRuleOption {
  /// Crée une option de règle de gestion.
  CapabilityBusinessRuleOption({
    required this.rule,
    required this.isPromoted,
    this.specProjectId,
    this.specProjectName = '',
    this.specFeatureId,
    this.specFeatureName = '',
    List<CapabilityBusinessRulePromotionLocation> promotedLocations =
        const <CapabilityBusinessRulePromotionLocation>[],
  }) : promotedLocations =
           List<CapabilityBusinessRulePromotionLocation>.unmodifiable(
             promotedLocations,
           );

  /// Règle de gestion résolue.
  final BusinessRuleSpec rule;

  /// Vrai si cette règle est présente dans au moins un contrat Design.
  final bool isPromoted;

  /// Identifiant du projet Spec d'origine (`null` si règle créée uniquement côté Design).
  final String? specProjectId;

  /// Nom du projet Spec d'origine.
  final String specProjectName;

  /// Identifiant de la feature Spec d'origine.
  final String? specFeatureId;

  /// Nom de la feature Spec d'origine.
  final String specFeatureName;

  /// Emplacements Design (contrats) dans lesquels cette règle est promue.
  final List<CapabilityBusinessRulePromotionLocation> promotedLocations;

  /// Vrai si la règle possède une origine Spec navigable.
  bool get hasSpecOrigin =>
      specProjectId != null && specProjectId!.trim().isNotEmpty;

  /// Libellé synthétique de provenance Spec (`Projet · Feature`).
  String get specOriginLabel {
    if (!hasSpecOrigin) return '';
    if (specFeatureName.trim().isEmpty) return specProjectName;
    return '$specProjectName · $specFeatureName';
  }

  /// Vrai si la règle correspond au filtre de promotion [filter].
  bool matchesPromotionFilter(BusinessRulePromotionFilter filter) =>
      switch (filter) {
        BusinessRulePromotionFilter.all => true,
        BusinessRulePromotionFilter.promoted => isPromoted,
        BusinessRulePromotionFilter.unpromoted => !isPromoted,
      };
}

/// Use Case Design candidat au lien sur une fonction ou sous-fonction applicative.
@immutable
class CapabilityUseCaseOption {
  /// Crée une option de Use Case Design.
  const CapabilityUseCaseOption({
    required this.useCase,
    required this.domainId,
    required this.domainName,
    required this.matchesCurrentService,
    this.serviceName = '',
  });

  /// Spécification du Use Case applicatif.
  final ApplicationUseCaseSpec useCase;

  /// Identifiant du domaine propriétaire.
  final String domainId;

  /// Nom du domaine propriétaire.
  final String domainName;

  /// Vrai si ce Use Case appartient au service courant ou est partagé sur le domaine.
  final bool matchesCurrentService;

  /// Nom de l'applicatif propriétaire si le Use Case est rattaché à un service précis.
  final String serviceName;
}

/// Catalogue résolu des RG et Use Cases disponibles pour un applicatif donné.
@immutable
class CapabilityLinksCatalog {
  /// Crée un catalogue résolu.
  CapabilityLinksCatalog({
    required List<CapabilityBusinessRuleOption> businessRules,
    required List<CapabilityUseCaseOption> useCases,
  }) : businessRules = List<CapabilityBusinessRuleOption>.unmodifiable(
         businessRules,
       ),
       useCases = List<CapabilityUseCaseOption>.unmodifiable(useCases),
       _rulesById = Map<String, CapabilityBusinessRuleOption>.unmodifiable({
         for (final item in businessRules) item.rule.id: item,
       }),
       _useCasesById = Map<String, CapabilityUseCaseOption>.unmodifiable({
         for (final item in useCases) item.useCase.id: item,
       });

  /// Catalogue vide.
  static final CapabilityLinksCatalog empty = CapabilityLinksCatalog(
    businessRules: const <CapabilityBusinessRuleOption>[],
    useCases: const <CapabilityUseCaseOption>[],
  );

  /// Toutes les RG disponibles (Spec + promues en Design).
  final List<CapabilityBusinessRuleOption> businessRules;

  /// Tous les Use Cases Design du domaine.
  final List<CapabilityUseCaseOption> useCases;

  final Map<String, CapabilityBusinessRuleOption> _rulesById;
  final Map<String, CapabilityUseCaseOption> _useCasesById;

  /// Recherche une RG résolue par son `id`.
  CapabilityBusinessRuleOption? ruleById(String id) => _rulesById[id];

  /// Recherche un Use Case résolu par son `id`.
  CapabilityUseCaseOption? useCaseById(String id) => _useCasesById[id];

  /// Nombre de RG promues.
  int get promotedRulesCount =>
      businessRules.where((item) => item.isPromoted).length;

  /// Nombre de RG non promues.
  int get unpromotedRulesCount =>
      businessRules.where((item) => !item.isPromoted).length;

  /// Résout une liste brute d'identifiants ou codes RG (ex. depuis un patch IA)
  /// vers leurs `BusinessRuleSpec.id` canoniques.
  List<String> resolveBusinessRuleIds(Object? raw) {
    if (raw is! List) return const <String>[];
    final resolved = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      final token = (entry?.toString() ?? '').trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      final byId = _rulesById[token];
      final match =
          byId ??
          businessRules
              .where(
                (opt) =>
                    opt.rule.id.toLowerCase() == lower ||
                    opt.rule.code.trim().toLowerCase() == lower ||
                    opt.rule.title.trim().toLowerCase() == lower,
              )
              .firstOrNull;
      if (match != null && seen.add(match.rule.id)) {
        resolved.add(match.rule.id);
      }
    }
    return resolved;
  }

  /// Résout une liste brute d'identifiants, codes ou noms de Use Cases (ex. depuis un patch IA)
  /// vers leurs `ApplicationUseCaseSpec.id` canoniques.
  List<String> resolveUseCaseIds(Object? raw) {
    if (raw is! List) return const <String>[];
    final resolved = <String>[];
    final seen = <String>{};
    for (final entry in raw) {
      final token = (entry?.toString() ?? '').trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      final byId = _useCasesById[token];
      final match =
          byId ??
          useCases
              .where(
                (opt) =>
                    opt.useCase.id.toLowerCase() == lower ||
                    opt.useCase.code.trim().toLowerCase() == lower ||
                    opt.useCase.name.trim().toLowerCase() == lower ||
                    opt.useCase.title.trim().toLowerCase() == lower,
              )
              .firstOrNull;
      if (match != null && seen.add(match.useCase.id)) {
        resolved.add(match.useCase.id);
      }
    }
    return resolved;
  }
}

/// Construit un [CapabilityLinksCatalog] à partir du catalogue Design et des projets Spec.
abstract final class CapabilityLinksResolver {
  /// Résout l'ensemble des RG (promues & non promues) et des Use Cases Design
  /// disponibles pour [service] (ou pour tout le [domain] si [service] est `null`).
  static CapabilityLinksCatalog build({
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    Microservice? service,
    String? serviceId,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
  }) {
    final targetServiceId = service?.id ?? serviceId;
    // 1. Indexation de toutes les RG promues dans les contrats Design du catalogue
    final promotedLocationsById =
        <String, List<CapabilityBusinessRulePromotionLocation>>{};
    final promotedRuleById = <String, BusinessRuleSpec>{};
    final promotedCodeTitleToId = <String, String>{};

    for (final dom in catalog.domains) {
      final contracts = dom.contracts;
      if (contracts == null || contracts.businessRules.isEmpty) continue;
      final entryNames = <String, String>{};
      for (final group in contracts.groups) {
        for (final entry in group.children) {
          final obj = contracts.objects[entry.id];
          entryNames[entry.id] =
              (obj?.technicalName.trim().isNotEmpty ?? false)
              ? obj!.technicalName.trim()
              : entry.name;
        }
      }
      for (final mapEntry in contracts.businessRules.entries) {
        final entryId = mapEntry.key;
        final entryName = entryNames[entryId] ?? entryId;
        final loc = CapabilityBusinessRulePromotionLocation(
          domainId: dom.id,
          domainName: dom.name,
          entryId: entryId,
          entryName: entryName,
        );
        for (final rule in mapEntry.value) {
          promotedRuleById.putIfAbsent(rule.id, () => rule);
          final list = promotedLocationsById.putIfAbsent(
            rule.id,
            () => <CapabilityBusinessRulePromotionLocation>[],
          );
          if (!list.contains(loc)) {
            list.add(loc);
          }
          final codeNorm = rule.code.trim().toLowerCase();
          final titleNorm = rule.title.trim().toLowerCase();
          if (codeNorm.isNotEmpty && titleNorm.isNotEmpty) {
            promotedCodeTitleToId.putIfAbsent(
              '$codeNorm::$titleNorm',
              () => rule.id,
            );
          }
        }
      }
    }

    // 2. Déduplication des projets Spec (le projet actif est prioritaire)
    final orderedProjects = <SpecForgeProject>[];
    final seenProjectIds = <String>{};
    if (activeProject != null && seenProjectIds.add(activeProject.id)) {
      orderedProjects.add(activeProject);
    }
    for (final project in workspaceProjects) {
      if (seenProjectIds.add(project.id)) {
        orderedProjects.add(project);
      }
    }

    // 3. Collecte de toutes les RG Spec (initiatives -> features -> businessRules)
    final ruleOptions = <CapabilityBusinessRuleOption>[];
    final seenRuleIds = <String>{};
    final matchedPromotedIds = <String>{};

    for (final project in orderedProjects) {
      for (final initiative in project.initiatives) {
        for (final feature in initiative.features) {
          for (final rule in feature.businessRules) {
            if (!seenRuleIds.add(rule.id)) continue;
            var locations = promotedLocationsById[rule.id];
            if (locations == null) {
              final codeNorm = rule.code.trim().toLowerCase();
              final titleNorm = rule.title.trim().toLowerCase();
              final fallbackPromotedId =
                  promotedCodeTitleToId['$codeNorm::$titleNorm'];
              if (fallbackPromotedId != null) {
                locations = promotedLocationsById[fallbackPromotedId];
                matchedPromotedIds.add(fallbackPromotedId);
              }
            } else {
              matchedPromotedIds.add(rule.id);
            }
            ruleOptions.add(
              CapabilityBusinessRuleOption(
                rule: rule,
                isPromoted: locations != null && locations.isNotEmpty,
                specProjectId: project.id,
                specProjectName: project.name,
                specFeatureId: feature.id,
                specFeatureName: feature.name,
                promotedLocations:
                    locations ??
                    const <CapabilityBusinessRulePromotionLocation>[],
              ),
            );
          }
        }
      }
    }

    // 4. Ajout des RG promues présentes uniquement dans les contrats Design
    for (final entry in promotedRuleById.entries) {
      final ruleId = entry.key;
      if (seenRuleIds.contains(ruleId) || matchedPromotedIds.contains(ruleId)) {
        continue;
      }
      seenRuleIds.add(ruleId);
      ruleOptions.add(
        CapabilityBusinessRuleOption(
          rule: entry.value,
          isPromoted: true,
          promotedLocations:
              promotedLocationsById[ruleId] ??
              const <CapabilityBusinessRulePromotionLocation>[],
        ),
      );
    }

    ruleOptions.sort((a, b) {
      final codeCmp = _naturalCompare(a.rule.code, b.rule.code);
      if (codeCmp != 0) return codeCmp;
      return a.rule.title.toLowerCase().compareTo(b.rule.title.toLowerCase());
    });

    // 5. Collecte des Use Cases Design du domaine courant
    final serviceNameById = <String, String>{
      for (final svc in catalog.microservices)
        if (svc.domainId == domain.id) svc.id: svc.name,
    };
    final rawUseCases =
        domain.useCaseOrchestration?.useCases ??
        const <ApplicationUseCaseSpec>[];
    final useCaseOptions = <CapabilityUseCaseOption>[
      for (final uc in rawUseCases)
        CapabilityUseCaseOption(
          useCase: uc,
          domainId: domain.id,
          domainName: domain.name,
          matchesCurrentService: uc.matchesService(targetServiceId),
          serviceName: uc.serviceId == null
              ? ''
              : (serviceNameById[uc.serviceId!] ?? uc.serviceId!),
        ),
    ];

    useCaseOptions.sort((a, b) {
      int rank(CapabilityUseCaseOption opt) {
        if (targetServiceId != null &&
            opt.useCase.serviceId == targetServiceId) {
          return 0;
        }
        if (opt.useCase.serviceId == null) return 1;
        return 2;
      }

      final rankCmp = rank(a).compareTo(rank(b));
      if (rankCmp != 0) return rankCmp;
      final codeCmp = _naturalCompare(a.useCase.code, b.useCase.code);
      if (codeCmp != 0) return codeCmp;
      return a.useCase.name.toLowerCase().compareTo(
        b.useCase.name.toLowerCase(),
      );
    });

    return CapabilityLinksCatalog(
      businessRules: ruleOptions,
      useCases: useCaseOptions,
    );
  }

  static final RegExp _chunkPattern = RegExp(r'(\d+|\D+)');

  static int _naturalCompare(String a, String b) {
    final chunksA = _chunkPattern.allMatches(a.trim().toLowerCase()).toList();
    final chunksB = _chunkPattern.allMatches(b.trim().toLowerCase()).toList();
    final len = chunksA.length < chunksB.length
        ? chunksA.length
        : chunksB.length;
    for (var i = 0; i < len; i++) {
      final sa = chunksA[i].group(0)!;
      final sb = chunksB[i].group(0)!;
      final na = int.tryParse(sa);
      final nb = int.tryParse(sb);
      final cmp = (na != null && nb != null)
          ? na.compareTo(nb)
          : sa.compareTo(sb);
      if (cmp != 0) return cmp;
    }
    return chunksA.length.compareTo(chunksB.length);
  }
}

/// Résolveur unifié des dépendances **Use Cases & Règles de gestion (RG)**
/// associées à un point d'entrée entrant (`Inbound`) ou à un appel sortant
/// (`Outbound`), combinant les liens persistés (`linkedUseCaseIds`,
/// `linkedBusinessRuleIds`) et les dépendances détectées automatiquement depuis
/// les ports, routes, événements, modèles et règles de Use Cases
/// ([EndpointUseCaseLinksResolver]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/spec_forge_project.dart';
import '../models/usecase_orchestration_spec.dart';
import 'capability_links_resolver.dart';

/// Use Case associé à un endpoint Inbound ou un appel Outbound, avec son mode
/// de rattachement (lien persisté explicite et/ou motifs de détection auto).
@immutable
class EndpointLinkedUseCase {
  /// Crée une dépendance résolue vers un Use Case.
  EndpointLinkedUseCase({
    required this.option,
    required this.isExplicit,
    List<String> autoReasons = const <String>[],
  }) : autoReasons = List<String>.unmodifiable(autoReasons);

  /// Entrée catalogue du Use Case Design.
  final CapabilityUseCaseOption option;

  /// Vrai si le Use Case est explicitement persisté dans `linkedUseCaseIds`.
  final bool isExplicit;

  /// Raisons de détection automatique (vide si uniquement manuel).
  final List<String> autoReasons;

  /// Spécification du Use Case.
  ApplicationUseCaseSpec get useCase => option.useCase;

  /// Vrai si ce lien a été détecté automatiquement.
  bool get isAutoDetected => autoReasons.isNotEmpty;
}

/// Règle de gestion (RG) associée à un endpoint Inbound ou un appel Outbound,
/// avec provenance (Spec / promue Design) et mode de rattachement.
@immutable
class EndpointLinkedBusinessRule {
  /// Crée une dépendance résolue vers une règle de gestion du catalogue.
  EndpointLinkedBusinessRule({
    required this.option,
    required this.isExplicit,
    List<String> autoReasons = const <String>[],
  }) : autoReasons = List<String>.unmodifiable(autoReasons);

  /// Entrée catalogue de la règle de gestion (Spec et/ou Design promue).
  final CapabilityBusinessRuleOption option;

  /// Vrai si la RG est explicitement persistée dans `linkedBusinessRuleIds`.
  final bool isExplicit;

  /// Raisons de détection automatique (ex. `Via UC-001`, `Modèle Order`).
  final List<String> autoReasons;

  /// Spécification de la règle de gestion.
  BusinessRuleSpec get rule => option.rule;

  /// Vrai si cette règle a été détectée automatiquement.
  bool get isAutoDetected => autoReasons.isNotEmpty;
}

/// Règle métier en texte libre déclarée directement sur un Use Case lié
/// (`useCase.businessRules`) lorsqu'elle ne correspond pas à une fiche
/// [BusinessRuleSpec] du catalogue.
@immutable
class EndpointInlineUseCaseRule {
  /// Crée une règle inline rattachée à un Use Case lié.
  const EndpointInlineUseCaseRule({
    required this.useCaseId,
    required this.useCaseCode,
    required this.useCaseName,
    required this.text,
  });

  /// Identifiant du Use Case porteur.
  final String useCaseId;

  /// Code du Use Case (ex. `UC-067`).
  final String useCaseCode;

  /// Nom technique du Use Case.
  final String useCaseName;

  /// Libellé de la règle métier.
  final String text;
}

/// Synthèse complète des Use Cases et RG associés à un endpoint Inbound ou un
/// appel Outbound, accompagnée du catalogue complet pour l'édition des liens.
@immutable
class EndpointDependenciesSummary {
  /// Crée une synthèse immuable des dépendances Use Cases & RG.
  EndpointDependenciesSummary({
    required this.catalog,
    required List<EndpointLinkedUseCase> useCases,
    required List<EndpointLinkedBusinessRule> businessRules,
    List<EndpointInlineUseCaseRule> inlineUseCaseRules =
        const <EndpointInlineUseCaseRule>[],
  }) : useCases = List<EndpointLinkedUseCase>.unmodifiable(useCases),
       businessRules = List<EndpointLinkedBusinessRule>.unmodifiable(
         businessRules,
       ),
       inlineUseCaseRules = List<EndpointInlineUseCaseRule>.unmodifiable(
         inlineUseCaseRules,
       );

  /// Catalogue complet des UC et RG disponibles pour le domaine/workspace.
  final CapabilityLinksCatalog catalog;

  /// Use Cases associés (manuels et/ou auto-détectés).
  final List<EndpointLinkedUseCase> useCases;

  /// Règles de gestion cataloguées associées (manuelles et/ou auto-détectées).
  final List<EndpointLinkedBusinessRule> businessRules;

  /// Règles inline des Use Cases liés ne correspondant à aucune fiche RG du catalogue.
  final List<EndpointInlineUseCaseRule> inlineUseCaseRules;

  /// Nombre total de règles de gestion visibles (cataloguées + inline UC).
  int get totalRulesCount => businessRules.length + inlineUseCaseRules.length;
}

/// Moteur déterministe de résolution des liens **Use Cases & RG** pour
/// les points d'entrée entrants (`Inbound`) et les appels sortants (`Outbound`).
abstract final class EndpointUseCaseLinksResolver {
  static final RegExp _rgCodeRegex = RegExp(
    r'\bRG[-_ ]?(\d+)\b',
    caseSensitive: false,
  );

  /// Résout les Use Cases et RG associés à un appel sortant [call] / [details].
  static EndpointDependenciesSummary resolveForOutbound({
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    required JsonNode call,
    required OutboundCallDetails details,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    Set<String> externalTypes = const <String>{},
  }) {
    final linksCatalog = CapabilityLinksResolver.build(
      catalog: catalog,
      domain: domain,
      serviceId: details.serviceId,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
    );

    final method = DomainOutboundMappings.methodOf(call);
    final openApiPath = DomainOutboundMappings.openApiPathOf(call);
    final isAsync = DomainOutboundMappings.isAsyncCall(call);
    final explicitUcIds = details.linkedUseCaseIds.toSet();
    final explicitRuleIds = details.linkedBusinessRuleIds.toSet();

    final autoUcReasons = <String, List<String>>{};
    for (final opt in linksCatalog.useCases) {
      final reasons = _detectOutboundUseCaseReasons(
        uc: opt.useCase,
        method: method,
        openApiPath: openApiPath,
        isAsync: isAsync,
        details: details,
      );
      if (reasons.isNotEmpty) {
        autoUcReasons[opt.useCase.id] = reasons;
      }
    }

    final linkedUseCases = _mergeUseCases(
      linksCatalog: linksCatalog,
      explicitIds: explicitUcIds,
      autoReasonsById: autoUcReasons,
    );

    // Collecte des contrats/modèles liés (Aller, Retour et types DSL utilisés).
    final contractReasonsByEntryId = <String, List<String>>{};
    void addContractEntry(String? entryId, String reason) {
      if (entryId == null || entryId.trim().isEmpty || entryId.startsWith('vo:')) {
        return;
      }
      final list = contractReasonsByEntryId.putIfAbsent(
        entryId,
        () => <String>[],
      );
      if (!list.contains(reason)) list.add(reason);
    }

    final contracts = domain.contracts;
    if (contracts != null) {
      if (details.requestDomainEntryId != null &&
          !details.requestDomainEntryId!.startsWith('vo:')) {
        final entry = contracts.entryById(details.requestDomainEntryId!);
        final label = entry != null
            ? DomainContracts.technicalNameOf(entry)
            : details.requestDomainEntryId!;
        addContractEntry(details.requestDomainEntryId, 'Modèle Aller ($label)');
      }
      if (details.responseDomainEntryId != null &&
          !details.responseDomainEntryId!.startsWith('vo:')) {
        final entry = contracts.entryById(details.responseDomainEntryId!);
        final label = entry != null
            ? DomainContracts.technicalNameOf(entry)
            : details.responseDomainEntryId!;
        addContractEntry(
          details.responseDomainEntryId,
          'Modèle Retour ($label)',
        );
      }
      _collectDslContractEntries(
        contracts: contracts,
        yamlSource: details.requestSource,
        externalTypes: externalTypes,
        reasonPrefix: 'Contrat Requête',
        target: contractReasonsByEntryId,
      );
      _collectDslContractEntries(
        contracts: contracts,
        yamlSource: details.responsesSource,
        externalTypes: externalTypes,
        reasonPrefix: 'Contrat Réponse',
        target: contractReasonsByEntryId,
      );
    }

    return _buildSummary(
      domain: domain,
      linksCatalog: linksCatalog,
      linkedUseCases: linkedUseCases,
      explicitRuleIds: explicitRuleIds,
      contractReasonsByEntryId: contractReasonsByEntryId,
    );
  }

  /// Résout les Use Cases et RG associés à un point d'entrée entrant
  /// [endpoint] / [details].
  static EndpointDependenciesSummary resolveForInbound({
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    required JsonNode endpoint,
    required EndpointDetails details,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    Set<String> externalTypes = const <String>{},
  }) {
    final linksCatalog = CapabilityLinksResolver.build(
      catalog: catalog,
      domain: domain,
      serviceId: details.serviceId,
      activeProject: activeProject,
      workspaceProjects: workspaceProjects,
    );

    final method = DomainInboundEndpoints.methodOf(endpoint);
    final openApiPath = DomainInboundEndpoints.openApiPathOf(endpoint);
    final isAsync = DomainInboundEndpoints.isAsyncEndpoint(endpoint);
    final explicitUcIds = details.linkedUseCaseIds.toSet();
    final explicitRuleIds = details.linkedBusinessRuleIds.toSet();

    final autoUcReasons = <String, List<String>>{};
    for (final opt in linksCatalog.useCases) {
      final reasons = _detectInboundUseCaseReasons(
        uc: opt.useCase,
        method: method,
        openApiPath: openApiPath,
        isAsync: isAsync,
        details: details,
      );
      if (reasons.isNotEmpty) {
        autoUcReasons[opt.useCase.id] = reasons;
      }
    }

    final linkedUseCases = _mergeUseCases(
      linksCatalog: linksCatalog,
      explicitIds: explicitUcIds,
      autoReasonsById: autoUcReasons,
    );

    final contractReasonsByEntryId = <String, List<String>>{};
    final contracts = domain.contracts;
    if (contracts != null) {
      _collectDslContractEntries(
        contracts: contracts,
        yamlSource: details.requestSource,
        externalTypes: externalTypes,
        reasonPrefix: 'Contrat Requête',
        target: contractReasonsByEntryId,
      );
      _collectDslContractEntries(
        contracts: contracts,
        yamlSource: details.responsesSource,
        externalTypes: externalTypes,
        reasonPrefix: 'Contrat Réponse',
        target: contractReasonsByEntryId,
      );
    }

    return _buildSummary(
      domain: domain,
      linksCatalog: linksCatalog,
      linkedUseCases: linkedUseCases,
      explicitRuleIds: explicitRuleIds,
      contractReasonsByEntryId: contractReasonsByEntryId,
    );
  }

  /// Résout une liste brute de références Use Cases (`id`, `code`, `name` ou
  /// `title`) vers leurs identifiants canoniques [ApplicationUseCaseSpec.id]
  /// dans [domain]. Conserve les identifiants bruts inconnus uniquement si
  /// [keepUnresolved] vaut `true`.
  static List<String> resolveUseCaseIds(
    Iterable<String> rawRefs, {
    required FunctionalDomain? domain,
    bool keepUnresolved = false,
  }) {
    final useCases =
        domain?.useCaseOrchestration?.useCases ??
        const <ApplicationUseCaseSpec>[];
    final out = <String>[];
    final seen = <String>{};
    for (final raw in rawRefs) {
      final token = raw.trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      final match = useCases
          .where(
            (uc) =>
                uc.id.toLowerCase() == lower ||
                uc.code.trim().toLowerCase() == lower ||
                uc.name.trim().toLowerCase() == lower ||
                uc.title.trim().toLowerCase() == lower,
          )
          .firstOrNull;
      if (match != null) {
        if (seen.add(match.id)) out.add(match.id);
      } else if (keepUnresolved && seen.add(token)) {
        out.add(token);
      }
    }
    return out;
  }

  /// Résout une liste brute de références Sagas (`id`, `code`, `name` ou
  /// `title`) vers leurs identifiants canoniques [OrchestrationSagaSpec.id].
  static List<String> resolveSagaIds(
    Iterable<String> rawRefs, {
    required FunctionalDomain? domain,
    bool keepUnresolved = false,
  }) {
    final sagas =
        domain?.useCaseOrchestration?.sagas ?? const <OrchestrationSagaSpec>[];
    final out = <String>[];
    final seen = <String>{};
    for (final raw in rawRefs) {
      final token = raw.trim();
      if (token.isEmpty) continue;
      final lower = token.toLowerCase();
      final match = sagas
          .where(
            (saga) =>
                saga.id.toLowerCase() == lower ||
                saga.code.trim().toLowerCase() == lower ||
                saga.name.trim().toLowerCase() == lower ||
                saga.title.trim().toLowerCase() == lower,
          )
          .firstOrNull;
      if (match != null) {
        if (seen.add(match.id)) out.add(match.id);
      } else if (keepUnresolved && seen.add(token)) {
        out.add(token);
      }
    }
    return out;
  }

  /// Résout une liste brute de références Règles de gestion (`id`, `code` ou
  /// `title`) vers leurs identifiants canoniques [BusinessRuleSpec.id] à partir
  /// du catalogue Design et des projets Spec optionnels.
  static List<String> resolveBusinessRuleIds(
    Iterable<String> rawRefs, {
    required FunctionalDomain? domain,
    DomainCatalog? catalog,
    SpecForgeProject? activeProject,
    Iterable<SpecForgeProject> workspaceProjects = const <SpecForgeProject>[],
    bool keepUnresolved = false,
  }) {
    final effectiveCatalog =
        catalog ??
        (domain == null
            ? null
            : DomainCatalog(domains: <FunctionalDomain>[domain]));
    final linksCatalog = (domain != null && effectiveCatalog != null)
        ? CapabilityLinksResolver.build(
            catalog: effectiveCatalog,
            domain: domain,
            activeProject: activeProject,
            workspaceProjects: workspaceProjects,
          )
        : CapabilityLinksCatalog.empty;

    final out = <String>[];
    final seen = <String>{};
    for (final raw in rawRefs) {
      final token = raw.trim();
      if (token.isEmpty) continue;
      final normalizedCode = _normalizeRgCode(token);
      final lower = token.toLowerCase();
      final match =
          linksCatalog.ruleById(token) ??
          linksCatalog.businessRules
              .where(
                (opt) =>
                    opt.rule.id.toLowerCase() == lower ||
                    opt.rule.code.trim().toLowerCase() == lower ||
                    (normalizedCode != null &&
                        _normalizeRgCode(opt.rule.code) == normalizedCode) ||
                    opt.rule.title.trim().toLowerCase() == lower,
              )
              .firstOrNull;
      if (match != null) {
        if (seen.add(match.rule.id)) out.add(match.rule.id);
      } else if (keepUnresolved && seen.add(token)) {
        out.add(token);
      }
    }
    return out;
  }

  static List<String> _detectOutboundUseCaseReasons({
    required ApplicationUseCaseSpec uc,
    required String method,
    required String openApiPath,
    required bool isAsync,
    required OutboundCallDetails details,
  }) {
    final reasons = <String>[];
    void addReason(String label) {
      if (!reasons.contains(label)) reasons.add(label);
    }

    final portName = details.outboundPortName.trim();
    final portMethod = details.outboundPortMethod.trim();
    final portSig = details.portSignature.trim();

    if (portName.isNotEmpty) {
      final portNorm = _compactToken(portName);
      final sigNorm = _compactToken(portSig);
      for (final ucPort in uc.outboundPorts) {
        final rawPort = ucPort.trim();
        if (rawPort.isEmpty) continue;
        final basePort = rawPort.split('.').first.trim();
        final ucPortNorm = _compactToken(rawPort);
        final ucBaseNorm = _compactToken(basePort);
        if (ucPortNorm == portNorm ||
            ucBaseNorm == portNorm ||
            (sigNorm.isNotEmpty && ucPortNorm == sigNorm) ||
            (portNorm.length >= 4 && _containsWord(rawPort, portName))) {
          addReason('Port $portName');
          break;
        }
      }
      if (reasons.isEmpty &&
          portName.length >= 5 &&
          _mentionsInProcessOrGoal(uc, portName)) {
        addReason('Port $portName (processus)');
      }
    }

    if (portMethod.isNotEmpty &&
        portName.isNotEmpty &&
        reasons.isEmpty &&
        _mentionsInProcessOrGoal(uc, '$portName.$portMethod')) {
      addReason('Port $portName.$portMethod');
    }

    if (isAsync) {
      final msgName = details.messageName.trim();
      for (final evt in uc.emittedEvents) {
        final evtTrim = evt.trim();
        if (evtTrim.isEmpty) continue;
        if (evtTrim.toLowerCase() == openApiPath.toLowerCase() ||
            (msgName.isNotEmpty &&
                evtTrim.toLowerCase() == msgName.toLowerCase())) {
          addReason('Événement $evtTrim');
          break;
        }
      }
    }

    final opId = details.operationId.trim();
    if (opId.length >= 4 && _mentionsInUcText(uc, opId)) {
      addReason('Opération $opId');
    }

    if (openApiPath.length >= 4 &&
        openApiPath != '/' &&
        _mentionsPathInUcText(uc, method, openApiPath)) {
      addReason('Route $openApiPath');
    }

    final callDocText = '${details.title} ${details.description}'.trim();
    if (callDocText.isNotEmpty) {
      if (uc.code.trim().isNotEmpty && _containsWord(callDocText, uc.code)) {
        addReason('Référencé (${uc.code})');
      } else if (uc.name.trim().length >= 5 &&
          _containsWord(callDocText, uc.name)) {
        addReason('Référencé (${uc.name})');
      }
    }

    return reasons;
  }

  static List<String> _detectInboundUseCaseReasons({
    required ApplicationUseCaseSpec uc,
    required String method,
    required String openApiPath,
    required bool isAsync,
    required EndpointDetails details,
  }) {
    final reasons = <String>[];
    void addReason(String label) {
      if (!reasons.contains(label)) reasons.add(label);
    }

    final inboundPort = uc.inboundPort.trim();
    final opId = details.operationId.trim();
    final msgName = details.messageName.trim();
    final epDocText = '${details.title} ${details.description}'.trim();

    if (inboundPort.isNotEmpty) {
      final portCore = _stripUseCaseSuffix(inboundPort);
      if (opId.isNotEmpty &&
          (_compactToken(inboundPort) == _compactToken(opId) ||
              (portCore.length >= 4 &&
                  portCore == _stripUseCaseSuffix(opId)))) {
        addReason('Port entrant ($inboundPort)');
      } else if (openApiPath.length >= 4 &&
          openApiPath != '/' &&
          inboundPort.toLowerCase().contains(openApiPath.toLowerCase())) {
        addReason('Port entrant ($inboundPort)');
      } else if (isAsync &&
          msgName.isNotEmpty &&
          inboundPort.toLowerCase().contains(msgName.toLowerCase())) {
        addReason('Message $msgName');
      }
    }

    if (opId.isNotEmpty &&
        reasons.isEmpty &&
        (_compactToken(uc.name) == _compactToken(opId) ||
            (_stripUseCaseSuffix(uc.name).length >= 4 &&
                _stripUseCaseSuffix(uc.name) == _stripUseCaseSuffix(opId)))) {
      addReason('Opération $opId');
    }

    if (isAsync && msgName.isNotEmpty && reasons.isEmpty) {
      if (_mentionsInProcessOrGoal(uc, msgName) ||
          _mentionsInProcessOrGoal(uc, openApiPath)) {
        addReason('Canal $openApiPath');
      }
    } else if (!isAsync &&
        openApiPath.length >= 4 &&
        openApiPath != '/' &&
        _mentionsPathInUcText(uc, method, openApiPath)) {
      addReason('Route $openApiPath');
    }

    if (epDocText.isNotEmpty) {
      if (uc.code.trim().isNotEmpty && _containsWord(epDocText, uc.code)) {
        addReason('Référencé (${uc.code})');
      } else if (uc.name.trim().length >= 5 &&
          _containsWord(epDocText, uc.name)) {
        addReason('Référencé (${uc.name})');
      }
    }

    return reasons;
  }

  static List<EndpointLinkedUseCase> _mergeUseCases({
    required CapabilityLinksCatalog linksCatalog,
    required Set<String> explicitIds,
    required Map<String, List<String>> autoReasonsById,
  }) {
    final result = <EndpointLinkedUseCase>[];
    for (final opt in linksCatalog.useCases) {
      final isExplicit = explicitIds.contains(opt.useCase.id);
      final reasons = autoReasonsById[opt.useCase.id] ?? const <String>[];
      if (!isExplicit && reasons.isEmpty) continue;
      result.add(
        EndpointLinkedUseCase(
          option: opt,
          isExplicit: isExplicit,
          autoReasons: reasons,
        ),
      );
    }
    return result;
  }

  static EndpointDependenciesSummary _buildSummary({
    required FunctionalDomain domain,
    required CapabilityLinksCatalog linksCatalog,
    required List<EndpointLinkedUseCase> linkedUseCases,
    required Set<String> explicitRuleIds,
    required Map<String, List<String>> contractReasonsByEntryId,
  }) {
    final autoRuleReasons = <String, List<String>>{};
    final inlineRules = <EndpointInlineUseCaseRule>[];
    final seenInlineKeys = <String>{};

    void addRuleReason(String ruleId, String reason) {
      final list = autoRuleReasons.putIfAbsent(ruleId, () => <String>[]);
      if (!list.contains(reason)) list.add(reason);
    }

    // Index rapide par code normalisé (`RG-001` -> options) et par id.
    final ruleOptionsByNormCode = <String, List<CapabilityBusinessRuleOption>>{};
    for (final opt in linksCatalog.businessRules) {
      final norm = _normalizeRgCode(opt.rule.code);
      if (norm != null) {
        ruleOptionsByNormCode
            .putIfAbsent(norm, () => <CapabilityBusinessRuleOption>[])
            .add(opt);
      }
    }

    // 1. RG issues des Use Cases liés (`linkedSpecRefs` + `businessRules`).
    for (final linkedUc in linkedUseCases) {
      final uc = linkedUc.useCase;
      final ucLabel = uc.code.trim().isNotEmpty ? uc.code.trim() : uc.name;
      final reason = 'Via $ucLabel';

      for (final ref in uc.linkedSpecRefs) {
        final direct = linksCatalog.ruleById(ref.trim());
        if (direct != null) {
          addRuleReason(direct.rule.id, reason);
          continue;
        }
        final normCode = _normalizeRgCode(ref);
        if (normCode != null) {
          for (final opt
              in ruleOptionsByNormCode[normCode] ??
                  const <CapabilityBusinessRuleOption>[]) {
            addRuleReason(opt.rule.id, reason);
          }
        }
      }

      for (final rawRuleText in uc.businessRules) {
        final trimmed = rawRuleText.trim();
        if (trimmed.isEmpty) continue;
        var matchedCatalog = false;
        for (final match in _rgCodeRegex.allMatches(trimmed)) {
          final normCode = _normalizeRgCode(match.group(0)!);
          if (normCode == null) continue;
          final opts = ruleOptionsByNormCode[normCode];
          if (opts != null && opts.isNotEmpty) {
            matchedCatalog = true;
            for (final opt in opts) {
              addRuleReason(opt.rule.id, reason);
            }
          }
        }
        if (!matchedCatalog) {
          final key = '${uc.id}::${trimmed.toLowerCase()}';
          if (seenInlineKeys.add(key)) {
            inlineRules.add(
              EndpointInlineUseCaseRule(
                useCaseId: uc.id,
                useCaseCode: uc.code,
                useCaseName: uc.name,
                text: trimmed,
              ),
            );
          }
        }
      }
    }

    // 2. RG portées par les modèles / contrats Design utilisés.
    final contracts = domain.contracts;
    if (contracts != null && contractReasonsByEntryId.isNotEmpty) {
      for (final MapEntry(key: entryId, value: reasons)
          in contractReasonsByEntryId.entries) {
        final entryNode = contracts.entryById(entryId);
        if (entryNode == null) continue;
        final contractRules = contracts.businessRulesFor(entryNode);
        for (final rule in contractRules) {
          final catalogOpt =
              linksCatalog.ruleById(rule.id) ??
              (_normalizeRgCode(rule.code) != null
                  ? (ruleOptionsByNormCode[_normalizeRgCode(rule.code)!]
                        ?.where(
                          (o) =>
                              o.rule.title.trim().toLowerCase() ==
                              rule.title.trim().toLowerCase(),
                        )
                        .firstOrNull)
                  : null);
          if (catalogOpt != null) {
            for (final r in reasons) {
              addRuleReason(catalogOpt.rule.id, r);
            }
          }
        }
      }
    }

    // 3. Fusion des RG explicites et auto-détectées.
    final linkedRules = <EndpointLinkedBusinessRule>[];
    for (final opt in linksCatalog.businessRules) {
      final isExplicit = explicitRuleIds.contains(opt.rule.id);
      final reasons = autoRuleReasons[opt.rule.id] ?? const <String>[];
      if (!isExplicit && reasons.isEmpty) continue;
      linkedRules.add(
        EndpointLinkedBusinessRule(
          option: opt,
          isExplicit: isExplicit,
          autoReasons: reasons,
        ),
      );
    }

    return EndpointDependenciesSummary(
      catalog: linksCatalog,
      useCases: linkedUseCases,
      businessRules: linkedRules,
      inlineUseCaseRules: inlineRules,
    );
  }

  static void _collectDslContractEntries({
    required DomainContracts contracts,
    required String yamlSource,
    required Set<String> externalTypes,
    required String reasonPrefix,
    required Map<String, List<String>> target,
  }) {
    if (yamlSource.trim().isEmpty) return;
    final entryByTechLower = <String, ({String id, String techName})>{};
    for (final group in contracts.groups) {
      for (final entry in group.children) {
        final tech = DomainContracts.technicalNameOf(entry);
        entryByTechLower[tech.toLowerCase()] = (id: entry.id, techName: tech);
        entryByTechLower[entry.name.toLowerCase()] = (
          id: entry.id,
          techName: tech,
        );
      }
    }
    if (entryByTechLower.isEmpty) return;

    final effectiveExternalTypes = <String>{
      ...externalTypes,
      for (final item in entryByTechLower.values) item.techName,
    };

    List<JsonNode> roots;
    try {
      roots = Yaml2JsonSchemasParser(
        externalTypes: effectiveExternalTypes,
      ).parse(yamlSource);
    } on FormatException {
      return;
    }

    void visit(JsonNode node) {
      final rawType = node.type.trim();
      if (rawType.isNotEmpty) {
        for (final part in rawType.split('|')) {
          final clean = part
              .trim()
              .replaceAll(RegExp(r'[\[\]!?]+$'), '')
              .trim()
              .toLowerCase();
          final matched = entryByTechLower[clean];
          if (matched != null) {
            final reason = '$reasonPrefix (${matched.techName})';
            final list = target.putIfAbsent(matched.id, () => <String>[]);
            if (!list.contains(reason)) list.add(reason);
          }
        }
      }
      for (final child in node.children) {
        visit(child);
      }
    }

    for (final root in roots) {
      visit(root);
    }
  }

  static String? _normalizeRgCode(String raw) {
    final match = _rgCodeRegex.firstMatch(raw);
    if (match == null) return null;
    final digits = int.tryParse(match.group(1)!);
    if (digits == null) return null;
    return 'RG-$digits';
  }

  static String _compactToken(String raw) =>
      raw.trim().toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '');

  static String _stripUseCaseSuffix(String raw) {
    var compact = _compactToken(raw);
    for (final suffix in const <String>[
      'usecase',
      'commandhandler',
      'queryhandler',
      'handler',
      'command',
      'query',
      'service',
      'port',
    ]) {
      if (compact.endsWith(suffix) && compact.length > suffix.length + 2) {
        compact = compact.substring(0, compact.length - suffix.length);
        break;
      }
    }
    return compact;
  }

  static bool _containsWord(String haystack, String needle) {
    final clean = needle.trim();
    if (clean.isEmpty) return false;
    final pattern = RegExp(
      '(^|[^A-Za-z0-9_])${RegExp.escape(clean)}(?=[^A-Za-z0-9_]|\\z)',
      caseSensitive: false,
    );
    return pattern.hasMatch(haystack);
  }

  static bool _mentionsInProcessOrGoal(
    ApplicationUseCaseSpec uc,
    String needle,
  ) {
    final hay = '${uc.businessGoal}\n${uc.detailedProcess.join('\n')}';
    return _containsWord(hay, needle);
  }

  static bool _mentionsInUcText(ApplicationUseCaseSpec uc, String needle) {
    final hay = [
      uc.inboundPort,
      ...uc.outboundPorts,
      ...uc.emittedEvents,
      uc.businessGoal,
      ...uc.detailedProcess,
    ].join('\n');
    return _containsWord(hay, needle);
  }

  static bool _mentionsPathInUcText(
    ApplicationUseCaseSpec uc,
    String method,
    String openApiPath,
  ) {
    final hay = [
      uc.inboundPort,
      ...uc.outboundPorts,
      ...uc.emittedEvents,
      uc.businessGoal,
      ...uc.detailedProcess,
    ].join('\n').toLowerCase();
    final lowerPath = openApiPath.toLowerCase();
    if (hay.contains(lowerPath)) return true;
    final sig = '${method.toLowerCase()} $lowerPath';
    return hay.contains(sig);
  }
}

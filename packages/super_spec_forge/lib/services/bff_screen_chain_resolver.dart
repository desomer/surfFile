/// Reconstitue, en lecture seule, la chaîne écran → point d'entrée du BFF →
/// cas d'usage → appels sortants → microservices ([BffScreenChainResolver]).
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/frontend_design_spec.dart';
import '../models/frontend_screen_api_call_spec.dart';
import '../models/usecase_orchestration_spec.dart';
import 'frontend_api_call_resolver.dart';

/// Maillon manquant dans la chaîne d'un appel d'écran.
enum BffChainGap {
  /// Aucun point d'entrée unique ne correspond à l'appel du front.
  endpoint('Point d’entrée à créer'),

  /// Le point d'entrée n'est lié à aucun cas d'usage.
  useCase('Cas d’usage à relier'),

  /// Aucun appel sortant n'est lié aux cas d'usage.
  outbound('Appel sortant à relier'),

  /// Un appel sortant ne dit pas quel système il vise.
  target('Microservice à préciser');

  const BffChainGap(this.label);

  /// Libellé français.
  final String label;
}

/// Système appelé (colonne de la matrice).
@immutable
class BffChainTarget {
  /// Crée une cible ; [service] est `null` si elle n'est pas précisée.
  const BffChainTarget({required this.key, required this.name, this.service});

  /// Clé stable de regroupement.
  final String key;

  /// Nom affiché.
  final String name;

  /// Système du catalogue.
  final Microservice? service;

  @override
  bool operator ==(Object other) => other is BffChainTarget && other.key == key;

  @override
  int get hashCode => key.hashCode;
}

/// Appel sortant composé par le BFF pour répondre à un écran.
@immutable
class BffChainOutboundCall {
  /// Crée un appel sortant résolu.
  const BffChainOutboundCall({
    required this.node,
    required this.details,
    required this.target,
    required this.useCases,
  });

  /// Nœud DSL de l'appel.
  final JsonNode node;

  /// Détails de conception de l'appel.
  final OutboundCallDetails details;

  /// Système visé.
  final BffChainTarget target;

  /// Cas d'usage qui déclenchent l'appel.
  final List<ApplicationUseCaseSpec> useCases;

  /// Signature lisible (`GET /orders`).
  String get signature =>
      '${DomainOutboundMappings.methodOf(node)} ${DomainOutboundMappings.openApiPathOf(node)}';
}

/// Chaîne complète d'un appel API déclenché par un écran.
@immutable
class BffEndpointChain {
  /// Crée une chaîne résolue.
  const BffEndpointChain({
    required this.call,
    required this.match,
    required this.owner,
    required this.contractNames,
    required this.useCases,
    required this.outboundCalls,
    required this.gaps,
  });

  /// Appel décrit côté front.
  final FrontendScreenApiCallSpec call;

  /// Point d'entrée correspondant, ou `null`.
  final FrontendApiCallMatch? match;

  /// Service propriétaire du point d'entrée, s'il est précisé.
  final Microservice? owner;

  /// Contrats renvoyés (à défaut, celui cité par le front).
  final List<String> contractNames;

  /// Cas d'usage liés au point d'entrée.
  final List<ApplicationUseCaseSpec> useCases;

  /// Appels sortants de ces cas d'usage.
  final List<BffChainOutboundCall> outboundCalls;

  /// Maillons manquants.
  final List<BffChainGap> gaps;

  /// Identifiant du point d'entrée correspondant.
  String? get endpointId => match?.endpoint.id;

  /// Vrai si l'écran appelle un service sans passer par un BFF.
  bool get isDirect => owner != null && owner!.kind != DomainSystemKind.bff;

  /// Vrai si les systèmes appelés ne sont pas connus.
  bool get isUnknown => !isDirect && outboundCalls.isEmpty;

  /// Systèmes sollicités, sans doublon.
  List<BffChainTarget> get targets => <BffChainTarget>{
    if (isDirect)
      BffChainTarget(key: owner!.id, name: owner!.name, service: owner),
    for (final outbound in outboundCalls) outbound.target,
  }.toList(growable: false);

  /// Appels sortants vers [target].
  List<BffChainOutboundCall> callsTo(BffChainTarget target) =>
      <BffChainOutboundCall>[
        for (final outbound in outboundCalls)
          if (outbound.target == target) outbound,
      ];
}

/// Écran et chaînes de ses appels API.
@immutable
class BffScreenChain {
  /// Crée la chaîne d'un écran.
  const BffScreenChain({required this.screen, required this.endpoints});

  /// Écran concerné.
  final FrontendScreenDesignSpec screen;

  /// Une chaîne par appel API, dans l'ordre de l'écran.
  final List<BffEndpointChain> endpoints;

  /// Nombre de maillons manquants.
  int get gapsCount => endpoints.fold(0, (sum, e) => sum + e.gaps.length);
}

/// Vue d'ensemble d'un domaine : lignes (écrans) et colonnes (systèmes).
@immutable
class BffAggregationOverview {
  /// Crée la vue d'ensemble.
  const BffAggregationOverview({required this.screens, required this.targets});

  /// Écrans et leurs chaînes.
  final List<BffScreenChain> screens;

  /// Systèmes appelés, du plus utilisé au moins utilisé.
  final List<BffChainTarget> targets;

  /// Vrai si au moins un écran décrit ses appels API.
  bool get hasCalls => screens.any((s) => s.endpoints.isNotEmpty);

  /// Écrans dont au moins un appel sollicite [target].
  List<BffScreenChain> screensUsing(BffChainTarget target) => <BffScreenChain>[
    for (final screen in screens)
      if (screen.endpoints.any((e) => e.targets.contains(target))) screen,
  ];

  /// Autres écrans que [screenId] qui appellent le même point d'entrée.
  List<BffScreenChain> screensSharing(String? endpointId, String screenId) =>
      <BffScreenChain>[
        if (endpointId != null)
          for (final screen in screens)
            if (screen.screen.id != screenId &&
                screen.endpoints.any((e) => e.endpointId == endpointId))
              screen,
      ];
}

/// Calcule les chaînes à partir des ateliers existants, sans rien enregistrer.
abstract final class BffScreenChainResolver {
  static final RegExp _identifierPattern = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');

  /// Analyse [domain]. Avec [bffId], ignore les points d'entrée d'un autre BFF
  /// et les écrans qui n'appellent que ceux-là.
  static BffAggregationOverview resolve(
    FunctionalDomain domain, {
    required DomainCatalog catalog,
    String? bffId,
  }) {
    final screens = <BffScreenChain>[];
    for (final screen
        in domain.frontendDesign?.screens ??
            const <FrontendScreenDesignSpec>[]) {
      final chains = <BffEndpointChain>[
        for (final call in screen.apiCalls) _chain(domain, catalog, call),
      ];
      final visible = <BffEndpointChain>[
        for (final chain in chains)
          if (bffId == null ||
              chain.owner?.kind != DomainSystemKind.bff ||
              chain.owner!.id == bffId)
            chain,
      ];
      if (chains.isNotEmpty && visible.isEmpty) continue;
      screens.add(
        BffScreenChain(
          screen: screen,
          endpoints: List<BffEndpointChain>.unmodifiable(visible),
        ),
      );
    }

    final usage = <BffChainTarget, int>{};
    for (final screen in screens) {
      for (final target in <BffChainTarget>{
        for (final chain in screen.endpoints) ...chain.targets,
      }) {
        usage[target] = (usage[target] ?? 0) + 1;
      }
    }
    final targets = usage.keys.toList()
      ..sort((a, b) {
        final byUsage = usage[b]!.compareTo(usage[a]!);
        return byUsage != 0
            ? byUsage
            : a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    return BffAggregationOverview(
      screens: List<BffScreenChain>.unmodifiable(screens),
      targets: List<BffChainTarget>.unmodifiable(targets),
    );
  }

  /// Vrai si l'appel sortant décrit par [details] sert [useCase] : lien
  /// explicite, ou port sortant déclaré par le cas d'usage.
  static bool servesUseCase(
    OutboundCallDetails details,
    ApplicationUseCaseSpec useCase,
  ) {
    if (details.linkedUseCaseIds.contains(useCase.id)) return true;
    final port = details.outboundPortName.trim();
    return port.isNotEmpty &&
        useCase.outboundPorts.any((p) => p.trim().split('.').first == port);
  }

  static BffEndpointChain _chain(
    FunctionalDomain domain,
    DomainCatalog catalog,
    FrontendScreenApiCallSpec call,
  ) {
    final match = FrontendApiCallResolver.resolve(
      domain,
      call,
      catalog: catalog,
    );
    final cited = call.boundContractName.trim();
    if (match == null) {
      return BffEndpointChain(
        call: call,
        match: null,
        owner: null,
        contractNames: <String>[if (cited.isNotEmpty) cited],
        useCases: const <ApplicationUseCaseSpec>[],
        outboundCalls: const <BffChainOutboundCall>[],
        gaps: const <BffChainGap>[BffChainGap.endpoint],
      );
    }

    final details = domain.inboundEndpoints!.detailsFor(match.endpoint.id);
    final owner = catalog.serviceById(details.serviceId);
    final returned = _contractsIn(domain, details.responsesSource);
    final useCases = <ApplicationUseCaseSpec>[
      for (final useCase
          in domain.useCaseOrchestration?.useCases ??
              const <ApplicationUseCaseSpec>[])
        if (details.linkedUseCaseIds.contains(useCase.id)) useCase,
    ];
    final direct = owner != null && owner.kind != DomainSystemKind.bff;
    final outbound = direct
        ? const <BffChainOutboundCall>[]
        : _outboundCalls(domain, catalog, owner, useCases);
    return BffEndpointChain(
      call: call,
      match: match,
      owner: owner,
      contractNames: returned.isNotEmpty
          ? returned
          : <String>[if (cited.isNotEmpty) cited],
      useCases: List<ApplicationUseCaseSpec>.unmodifiable(useCases),
      outboundCalls: outbound,
      gaps: <BffChainGap>[
        if (!direct)
          if (useCases.isEmpty)
            BffChainGap.useCase
          else if (outbound.isEmpty)
            BffChainGap.outbound
          else if (outbound.any((o) => o.target.service == null))
            BffChainGap.target,
      ],
    );
  }

  static List<BffChainOutboundCall> _outboundCalls(
    FunctionalDomain domain,
    DomainCatalog catalog,
    Microservice? owner,
    List<ApplicationUseCaseSpec> useCases,
  ) {
    final doc = domain.outboundMappings;
    if (doc == null || useCases.isEmpty) return const <BffChainOutboundCall>[];
    final result = <BffChainOutboundCall>[];
    for (final node in doc.calls) {
      final details = doc.detailsFor(node.id);
      if (!details.matchesService(owner?.id)) continue;
      final serving = <ApplicationUseCaseSpec>[
        for (final useCase in useCases)
          if (servesUseCase(details, useCase)) useCase,
      ];
      if (serving.isEmpty) continue;
      final service = catalog.serviceById(details.targetServiceId);
      final name = service?.name ?? node.parent?.name ?? 'Non précisé';
      result.add(
        BffChainOutboundCall(
          node: node,
          details: details,
          target: BffChainTarget(
            key: service?.id ?? 'unresolved:$name',
            name: name,
            service: service,
          ),
          useCases: List<ApplicationUseCaseSpec>.unmodifiable(serving),
        ),
      );
    }
    return List<BffChainOutboundCall>.unmodifiable(result);
  }

  static List<String> _contractsIn(FunctionalDomain domain, String source) {
    final contracts = domain.contracts;
    if (contracts == null || source.trim().isEmpty) return const <String>[];
    final known = <String>{
      for (final group in contracts.groups)
        for (final node in group.children) ...<String>[
          node.name,
          DomainContracts.technicalNameOf(node),
        ],
    };
    return <String>{
      for (final match in _identifierPattern.allMatches(source))
        if (known.contains(match[0])) match[0]!,
    }.toList(growable: false);
  }
}

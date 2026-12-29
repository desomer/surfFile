/// Sections Markdown injectant la conception réelle d'un **BFF** (points
/// d'entrée, ViewModels, cas d'usage, appels downstream) dans ses prompts Build
/// ([BffDesignPromptSections]).
library;

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../../models/build_design_item.dart';
import '../../../models/build_tech_stack_profile.dart';
import '../../../models/business_object_model_preferences.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/domain_contracts.dart';
import '../../../models/domain_inbound_endpoints.dart';
import '../../../models/domain_outbound_mappings.dart';
import '../../../models/usecase_orchestration_spec.dart';
import '../../frontend_api_call_resolver.dart';
import 'domain_outbound_prompt_builders.dart';
import 'model_prompt_context.dart';
import 'prompt_generator_models.dart';
import 'prompt_json_schema_builder.dart';

/// Rédige, pour chaque section de stack BFF, les artefacts Design du BFF ciblé.
abstract final class BffDesignPromptSections {
  static const Set<String> _dtoTypes = <String>{
    'createxdto',
    'updatexdto',
    'xresponsedto',
    'xlistitemdto',
    'xquerydto',
  };

  static final RegExp _identifierPattern = RegExp(r'[A-Za-z_][A-Za-z0-9_]*');
  static final RegExp _declaredFieldPattern = RegExp(
    r'^[ \t]+[^\s#]',
    multiLine: true,
  );

  /// Écrit la conception du BFF correspondant à [section] (sans effet pour une
  /// section non BFF).
  ///
  /// Le périmètre est [targetService] ; à défaut, les BFF déclarés dans le
  /// domaine ; à défaut encore, le domaine entier.
  static void writeSection(
    StringBuffer buf, {
    required FunctionalDomain domain,
    required BuildTechStackSection section,
    required BuildHexaPromptRole role,
    DomainCatalog? catalog,
    Microservice? targetService,
    BusinessObjectModelPreferences? modelPreferences,
  }) {
    final writer = _BffDesignWriter(
      buf,
      domain: domain,
      catalog: catalog,
      targetService: targetService,
      modelPreferences: modelPreferences,
    );
    switch (section) {
      case BuildTechStackSection.bffContracts:
        writer.writeContracts(role);
      case BuildTechStackSection.bffOrchestration:
        writer.writeOrchestration(role);
      case BuildTechStackSection.bffDownstream:
        writer.writeDownstream();
      case BuildTechStackSection.bffAuthSession:
        writer.writeAuthSession();
      default:
        return;
    }
  }
}

class _BffDesignWriter {
  _BffDesignWriter(
    this.buf, {
    required this.domain,
    required this.catalog,
    required Microservice? targetService,
    required this.modelPreferences,
  }) : bffs = targetService != null
           ? <Microservice>[targetService]
           : <Microservice>[
               for (final service
                   in catalog?.microservices ?? const <Microservice>[])
                 if (service.domainId == domain.id &&
                     service.kind == DomainSystemKind.bff)
                   service,
             ];

  final StringBuffer buf;
  final FunctionalDomain domain;
  final DomainCatalog? catalog;
  final BusinessObjectModelPreferences? modelPreferences;

  /// BFF couverts par le prompt (vide = domaine entier).
  final List<Microservice> bffs;

  late final List<(JsonNode, EndpointDetails)> endpoints = () {
    final doc = domain.inboundEndpoints;
    return <(JsonNode, EndpointDetails)>[
      if (doc != null)
        for (final node in doc.endpoints)
          if (_inScope(doc.detailsFor(node.id).serviceId))
            (node, doc.detailsFor(node.id)),
    ];
  }();

  late final List<(JsonNode, OutboundCallDetails)> calls = () {
    final doc = domain.outboundMappings;
    return <(JsonNode, OutboundCallDetails)>[
      if (doc != null)
        for (final node in doc.calls)
          if (_inScope(doc.detailsFor(node.id).serviceId))
            (node, doc.detailsFor(node.id)),
    ];
  }();

  late final List<ApplicationUseCaseSpec> useCases = <ApplicationUseCaseSpec>[
    for (final useCase
        in domain.useCaseOrchestration?.useCases ??
            const <ApplicationUseCaseSpec>[])
      if (_inScope(useCase.serviceId)) useCase,
  ];

  /// Un élément sans service propriétaire est partagé par tout le domaine.
  bool _inScope(String? serviceId) =>
      bffs.isEmpty || serviceId == null || bffs.any((b) => b.id == serviceId);

  void writeContracts(BuildHexaPromptRole role) {
    _heading('Points d’entrée & ViewModels du BFF');
    if (endpoints.isEmpty) {
      _missing('Aucun point d’entrée', 'Points d’entrée entrants');
    }
    for (final (node, detail) in endpoints) {
      buf.writeln(
        '### `${_endpointSignature(node)}`${_suffix(detail.title)}${_unassigned(detail.serviceId)}',
      );
      if (detail.deprecated) buf.writeln('- **Déprécié**');
      if (detail.description.trim().isNotEmpty) {
        buf.writeln(detail.description.trim());
      }
      if (detail.operationId.trim().isNotEmpty) {
        buf.writeln('- **operationId** : `${detail.operationId.trim()}`');
      }
      final linked = _useCasesOfEndpoint(detail);
      if (linked.isNotEmpty) {
        buf.writeln(
          '- **Cas d’usage délégué** : ${linked.map(_useCaseLabel).join(', ')}',
        );
      }
      final screens = FrontendApiCallResolver.screensCalling(
        domain,
        node.id,
        catalog: catalog,
      );
      if (screens.isNotEmpty) {
        buf.writeln(
          '- **Écrans consommateurs** : ${screens.map((s) => '`${s.technicalName}`').join(', ')}',
        );
      }
      _dslBlock('Requête', detail.requestSource);
      _dslBlock('Réponses', detail.responsesSource);
      buf.writeln();
    }

    final dtos = _dtos();
    if (dtos.isEmpty) return;
    buf.writeln('### DTO & ViewModels');
    for (final node in dtos) {
      final name = DomainContracts.technicalNameOf(node);
      final title = domain.contracts?.details[node.id]?.title ?? '';
      buf.writeln('- `$name` (`${node.type}`)${_suffix(title)}');
      if (role != BuildHexaPromptRole.implementation) continue;
      final ctx = ModelPromptContext.resolve(
        domain: domain,
        item: BuildDesignItem(
          domainId: domain.id,
          id: node.id,
          kind: BuildDesignItemKind.model,
          name: name,
          subtitle: title,
          primaryBadge: node.type,
        ),
        catalog: catalog,
        modelPreferences: modelPreferences,
      );
      buf.writeln();
      PromptJsonSchemaBuilder.writeJsonSchemaBlock(
        buf,
        PromptJsonSchemaBuilder.buildModelSchema(ctx),
      );
      buf.writeln();
    }
  }

  void writeOrchestration(BuildHexaPromptRole role) {
    _heading('Cas d’usage d’agrégation du BFF');
    if (useCases.isEmpty) {
      _missing('Aucun cas d’usage', 'Cas d’usage & orchestration');
    }
    for (final useCase in useCases) {
      buf.writeln(
        '### ${_useCaseLabel(useCase)} (${useCase.cqrsType.label})${_suffix(useCase.title)}${_unassigned(useCase.serviceId)}',
      );
      if (useCase.businessGoal.trim().isNotEmpty) {
        buf.writeln('- **Objectif** : ${useCase.businessGoal.trim()}');
      }
      final served = <String>[
        for (final (node, detail) in endpoints)
          if (detail.linkedUseCaseIds.contains(useCase.id))
            '`${_endpointSignature(node)}`',
      ];
      if (served.isNotEmpty) {
        buf.writeln('- **Endpoints servis** : ${served.join(', ')}');
      }
      final linkedCalls = <String>[
        for (final (node, detail) in calls)
          if (_callServes(detail, useCase)) _callLabel(node, detail),
      ];
      if (linkedCalls.isNotEmpty) {
        buf.writeln('- **Appels downstream à composer** :');
        for (final call in linkedCalls) {
          buf.writeln('  - $call');
        }
      }
      if (useCase.detailedProcess.isNotEmpty) {
        buf.writeln('- **Déroulé** :');
        for (final (index, step) in useCase.detailedProcess.indexed) {
          buf.writeln('  ${index + 1}. $step');
        }
      }
      if (useCase.outputs.isNotEmpty) {
        buf.writeln(
          '- **Sortie** : ${useCase.outputs.map((f) => '`${f.name}: ${f.type}${f.isArray ? '[]' : ''}`').join(', ')}',
        );
      }
      if (useCase.possibleErrors.isNotEmpty) {
        buf.writeln(
          '- **Erreurs possibles** : ${useCase.possibleErrors.map((e) => '`$e`').join(', ')}',
        );
      }
      if (role == BuildHexaPromptRole.unitTest &&
          useCase.scenarios.isNotEmpty) {
        buf.writeln('- **Scénarios à couvrir** :');
        for (final scenario in useCase.scenarios) {
          buf.writeln(
            '  - ${scenario.name} — Given ${scenario.given.join(' ; ')} / When ${scenario.when.join(' ; ')} / Then ${scenario.then.join(' ; ')}',
          );
        }
      }
      buf.writeln();
    }

    final orphans = <String>[
      for (final (node, detail) in calls)
        if (!useCases.any((useCase) => _callServes(detail, useCase)))
          _callLabel(node, detail),
    ];
    if (orphans.isEmpty) return;
    buf.writeln('### Appels downstream sans cas d’usage lié');
    for (final call in orphans) {
      buf.writeln('- $call');
    }
  }

  void writeDownstream() {
    _heading('Appels downstream du BFF');
    if (calls.isEmpty) {
      _missing('Aucun appel sortant', 'Mapping sortant');
      return;
    }
    for (final (node, detail) in calls) {
      writeOutboundCallSpec(
        buf,
        domain: domain,
        catalog: catalog,
        call: node,
        details: detail,
      );
      if (detail.serviceId == null && bffs.isNotEmpty) {
        buf.writeln('- **Service émetteur** : non précisé, à vérifier');
      }
      _dslBlock('Requête downstream', detail.requestSource);
      _dslBlock('Réponses downstream', detail.responsesSource);
      buf.writeln();
    }
  }

  void writeAuthSession() {
    _heading('Sécurité déclarée par endpoint du BFF');
    if (endpoints.isEmpty) {
      _missing('Aucun point d’entrée', 'Points d’entrée entrants');
      return;
    }
    for (final (node, detail) in endpoints) {
      final security = switch (detail.security.trim()) {
        '' => 'non précisée (route protégée par défaut)',
        'public' => '`public` (aucune authentification)',
        final scheme => '`$scheme`',
      };
      buf.writeln(
        '- `${_endpointSignature(node)}` : $security${_unassigned(detail.serviceId)}',
      );
    }
  }

  void _heading(String title) {
    buf
      ..writeln()
      ..writeln('## $title');
    if (bffs.isNotEmpty) {
      buf.writeln(
        '- **BFF** : ${bffs.map((b) => '${b.name} (`${b.serviceCode}`)').join(', ')}',
      );
    }
    buf.writeln();
  }

  void _missing(String what, String workshop) => buf.writeln(
    '- $what décrit pour ce BFF dans **Design › $workshop**. N’en invente pas : demande les informations manquantes avant de coder.',
  );

  void _dslBlock(String label, String source) {
    if (!BffDesignPromptSections._declaredFieldPattern.hasMatch(source)) {
      return;
    }
    buf
      ..writeln('- **$label** :')
      ..writeln()
      ..writeln('```yaml')
      ..writeln(source.trim())
      ..writeln('```');
  }

  /// DTO rattachés explicitement au BFF ou cités par ses points d'entrée.
  List<JsonNode> _dtos() {
    final contracts = domain.contracts;
    if (contracts == null) return const <JsonNode>[];
    final cited = <String>{
      for (final (_, detail) in endpoints)
        for (final source in <String>[
          detail.requestSource,
          detail.responsesSource,
        ])
          for (final match
              in BffDesignPromptSections._identifierPattern.allMatches(source))
            match[0]!,
    };
    return <JsonNode>[
      for (final group in contracts.groups)
        for (final node in group.children)
          if (cited.contains(node.name) ||
              cited.contains(DomainContracts.technicalNameOf(node)) ||
              (BffDesignPromptSections._dtoTypes.contains(node.type) &&
                  _ownedByBff(contracts.details[node.id]?.serviceId)))
            node,
    ];
  }

  bool _ownedByBff(String? serviceId) =>
      bffs.isEmpty || bffs.any((b) => b.id == serviceId);

  List<ApplicationUseCaseSpec> _useCasesOfEndpoint(EndpointDetails detail) =>
      <ApplicationUseCaseSpec>[
        for (final useCase in useCases)
          if (detail.linkedUseCaseIds.contains(useCase.id)) useCase,
      ];

  /// Lien explicite, ou port sortant déclaré par le cas d'usage.
  static bool _callServes(
    OutboundCallDetails detail,
    ApplicationUseCaseSpec useCase,
  ) {
    if (detail.linkedUseCaseIds.contains(useCase.id)) return true;
    final port = detail.outboundPortName.trim();
    return port.isNotEmpty &&
        useCase.outboundPorts.any((p) => p.trim().split('.').first == port);
  }

  static String _endpointSignature(JsonNode node) =>
      '${DomainInboundEndpoints.methodOf(node)} ${DomainInboundEndpoints.openApiPathOf(node)}';

  String _callLabel(JsonNode node, OutboundCallDetails detail) {
    final target =
        catalog?.serviceById(detail.targetServiceId)?.name ??
        node.parent?.name ??
        'externe';
    final port = detail.portSignature;
    return '`${DomainOutboundMappings.methodOf(node)} ${DomainOutboundMappings.openApiPathOf(node)}` → `$target`'
        '${port.isEmpty ? '' : ' via `$port`'}';
  }

  static String _useCaseLabel(ApplicationUseCaseSpec useCase) =>
      '`${useCase.code}` · `${useCase.name}`';

  static String _suffix(String text) =>
      text.trim().isEmpty ? '' : ' — ${text.trim()}';

  String _unassigned(String? serviceId) =>
      serviceId == null && bffs.isNotEmpty
      ? ' _(service non précisé, à vérifier)_'
      : '';
}

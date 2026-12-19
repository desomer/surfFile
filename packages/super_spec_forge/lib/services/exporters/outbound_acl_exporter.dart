/// Générateur de spécification externe (OpenAPI 3.0.3 / AsyncAPI 3.0.0 /
/// GraphQL SDL) et de fiche Markdown d'Anti-Corruption Layer (ACL) pour un
/// appel sortant ([OutboundAclExporter]).
library;

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../../models/domain_catalog.dart';
import '../../models/domain_contracts.dart';
import '../../models/domain_outbound_mappings.dart';
import '../../models/value_object_spec.dart';
import 'endpoint_asyncapi_exporter.dart';
import 'endpoint_graphql_exporter.dart';
import 'endpoint_openapi_exporter.dart';

/// Exporte un appel sortant sous forme de contrat OpenAPI 3.0.3 / AsyncAPI 3.0.0
/// / GraphQL SDL ou de spécification Markdown d'Anti-Corruption Layer (ACL).
abstract final class OutboundAclExporter {
  /// Construit le document OpenAPI 3.0.3 (REST) ou AsyncAPI 3.0.0 (`PUBLISH`/`SEND`)
  /// décrivant le contrat externe ciblé par [call].
  static Map<String, Object?> buildExternalContractDocument({
    required JsonNode call,
    required OutboundCallDetails details,
    required List<JsonNode> requestSections,
    required List<JsonNode> responseSections,
    FunctionalDomain? domain,
    LogicalEnvironment? environment,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
  }) {
    final endpointCompat = details.toEndpointDetails();
    if (DomainOutboundMappings.isAsyncCall(call)) {
      return EndpointAsyncApiExporter.buildDocument(
        endpoint: call,
        details: endpointCompat,
        messageSections: requestSections,
        replySections: responseSections,
        domain: domain,
        environment: environment,
        valueObjects: valueObjects,
      );
    }
    return EndpointOpenApiExporter.buildDocument(
      endpoint: call,
      details: endpointCompat,
      requestSections: requestSections,
      responseSections: responseSections,
      domain: domain,
      environment: environment,
      valueObjects: valueObjects,
    );
  }

  /// Construit le schéma GraphQL SDL (`.graphql`) décrivant le contrat externe
  /// d'un appel GraphQL sortant (`QUERY` / `MUTATION` / `SUBSCRIPTION`).
  static String buildGraphQlSdl({
    required JsonNode call,
    required OutboundCallDetails details,
    required List<JsonNode> requestSections,
    required List<JsonNode> responseSections,
    FunctionalDomain? domain,
    LogicalEnvironment? environment,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    List<JsonNode> sharedTypes = const <JsonNode>[],
  }) => EndpointGraphQlExporter.buildOperationSdl(
    endpoint: call,
    details: details.toEndpointDetails(),
    requestSections: requestSections,
    responseSections: responseSections,
    domain: domain,
    environment: environment,
    valueObjects: valueObjects,
    sharedTypes: sharedTypes,
  );

  /// Construit le document d'opération cliente GraphQL (`query` / `mutation` /
  /// `subscription`) pour un appel GraphQL sortant.
  static String buildGraphQlClientOperation({
    required JsonNode call,
    required OutboundCallDetails details,
    required List<JsonNode> requestSections,
    required List<JsonNode> responseSections,
    FunctionalDomain? domain,
    List<ValueObjectSpec> valueObjects = const <ValueObjectSpec>[],
    List<JsonNode> sharedTypes = const <JsonNode>[],
  }) => EndpointGraphQlExporter.buildClientOperationDocument(
    endpoint: call,
    details: details.toEndpointDetails(),
    requestSections: requestSections,
    responseSections: responseSections,
    domain: domain,
    valueObjects: valueObjects,
    sharedTypes: sharedTypes,
  );

  /// Génère la fiche Markdown complète de l'Anti-Corruption Layer (ACL) d'un appel sortant.
  static String toAclMarkdown({
    required JsonNode call,
    required OutboundCallDetails details,
    FunctionalDomain? domain,
    DomainCatalog? catalog,
  }) {
    final method = DomainOutboundMappings.methodOf(call);
    final path = DomainOutboundMappings.openApiPathOf(call);
    final isAsync = DomainOutboundMappings.isAsyncCall(call);
    final isGraphQl = DomainOutboundMappings.isGraphQlCall(call);
    final service = _resolveService(details.targetServiceId, catalog);
    final reqModelName = _resolveModelLabel(details.requestDomainEntryId, domain, catalog);
    final resModelName = _resolveModelLabel(details.responseDomainEntryId, domain, catalog);
    final res = details.resilience;

    final buf = StringBuffer()
      ..writeln('# Anti-Corruption Layer — `$method $path`')
      ..writeln();
    if (details.title.trim().isNotEmpty) {
      buf
        ..writeln('> **${details.title.trim()}** *(v${details.version})*')
        ..writeln();
    }
    if (details.description.trim().isNotEmpty) {
      buf
        ..writeln(details.description.trim())
        ..writeln();
    }

    final protocolLabel = isAsync
        ? 'AsyncAPI 3.0.0 (`${details.asyncProtocol.isEmpty ? 'kafka' : details.asyncProtocol}`)'
        : (isGraphQl
              ? 'GraphQL (`${details.effectiveGraphQlEndpoint}`)'
              : 'HTTP / REST (OpenAPI 3.0.3)');

    buf
      ..writeln('## 1. Rattachement Architecture Hexagonale')
      ..writeln(
        '- **Système cible** : ${service != null ? '`${service.name}` (${service.kind.shortLabel}${service.vendor.isNotEmpty ? ' · ${service.vendor}' : ''})' : (call.parent?.name != null ? '`${call.parent!.name}`' : '_Non rattaché_')}',
      )
      ..writeln('- **Protocole** : $protocolLabel')
      ..writeln(
        '- **Port sortant (`Driven Port`)** : ${details.portSignature.isNotEmpty ? '`${details.portSignature}`' : '_Non renseigné_'}',
      )
      ..writeln(
        '- **Modèle Domaine (Aller)** : ${reqModelName ?? '_Aucun / Primitifs_'}',
      )
      ..writeln(
        '- **Modèle Domaine (Retour)** : ${resModelName ?? '_Aucun / Void_'}',
      )
      ..writeln();

    buf.writeln('## 2. Mapping Aller (`Domaine → API externe`)');
    if (details.requestMappings.isEmpty) {
      buf.writeln('_Aucune règle de mapping aller définie._');
    } else {
      buf
        ..writeln('| Origine | Source Domaine | Transformation | Cible API externe | Notes |')
        ..writeln('|---|---|---|---|---|');
      for (final r in details.requestMappings) {
        buf.writeln(
          '| ${r.sourceKind.shortLabel} | `${r.sourcePath}` | `${_escapeCell(r.transformationSummary)}` | `${r.targetPath}` | ${_escapeCell(r.notes)} |',
        );
      }
    }
    buf.writeln();

    buf.writeln('## 3. Mapping Retour (`API externe → Domaine`)');
    if (details.responseMappings.isEmpty) {
      buf.writeln('_Aucune règle de mapping retour définie._');
    } else {
      buf
        ..writeln('| Source Réponse externe | Transformation | Cible Modèle Domaine | Notes |')
        ..writeln('|---|---|---|---|');
      for (final r in details.responseMappings) {
        buf.writeln(
          '| `${r.sourcePath}` | `${_escapeCell(r.transformationSummary)}` | `${r.targetPath}` | ${_escapeCell(r.notes)} |',
        );
      }
    }
    buf.writeln();

    buf.writeln('## 4. Traduction des Erreurs Externes (`ACL Error Mapping`)');
    if (details.errorMappings.isEmpty) {
      buf.writeln('_Aucune règle de traduction d’erreur définie._');
    } else {
      buf
        ..writeln('| Code / Statut externe | Erreur Métier Domaine | Retryable | Stratégie de repli | Description |')
        ..writeln('|---|---|---|---|---|');
      for (final e in details.errorMappings) {
        final targetError = e.domainErrorName.trim().isEmpty
            ? '_Repli uniquement_'
            : '`${e.domainErrorName}`';
        buf.writeln(
          '| `${e.externalStatusOrCode}` | $targetError | ${e.retryable ? 'Oui' : 'Non'} | ${_escapeCell(e.fallbackStrategy)} | ${_escapeCell(e.description)} |',
        );
      }
    }
    buf.writeln();

    buf
      ..writeln('## 5. Résilience & Authentification Cliente')
      ..writeln(
        '- **Authentification** : `${res.authScheme}`'
        '${res.authHeaderOrParam.isNotEmpty && res.authScheme != 'none' ? ' via `${res.authHeaderOrParam}`' : ''}'
        '${res.secretConfigKey.isNotEmpty ? ' (Secret / Config : `${res.secretConfigKey}`)' : ''}',
      )
      ..writeln(
        '- **Timeout** : ${res.timeoutMs == 0 ? '_Non configuré (`0 ms`)_' : '`${res.timeoutMs} ms`'}',
      )
      ..writeln(
        '- **Retry** : `${res.maxRetries}` tentative(s) (`${res.backoffStrategy}`)',
      )
      ..writeln(
        '- **Circuit Breaker** : ${res.circuitBreakerEnabled ? 'Activé (seuil `${res.failureThreshold}` échecs)' : 'Désactivé'}',
      );
    if (res.idempotencyKeySource.isNotEmpty) {
      buf.writeln('- **Clé d’idempotence** : `${res.idempotencyKeySource}`');
    }

    return buf.toString();
  }

  static Microservice? _resolveService(String? id, DomainCatalog? catalog) {
    if (id == null || id.isEmpty || catalog == null) return null;
    return catalog.microservices.where((s) => s.id == id).firstOrNull;
  }

  static String? _resolveModelLabel(
    String? entryId,
    FunctionalDomain? domain,
    DomainCatalog? catalog,
  ) {
    if (entryId == null || entryId.trim().isEmpty) return null;
    if (entryId.startsWith('vo:')) {
      final voId = entryId.substring(3);
      if (domain != null && catalog != null) {
        for (final resolved in catalog.resolvedValueObjectsForDomain(domain.id)) {
          if (resolved.spec.id == voId) {
            return '`${resolved.spec.technicalName}` (Value Object)';
          }
        }
      }
      return '`$voId`';
    }
    final contracts = domain?.contracts;
    final entry = contracts?.entryById(entryId);
    if (entry != null) {
      return '`${DomainContracts.technicalNameOf(entry)}` (`${entry.type}`)';
    }
    return '`$entryId`';
  }

  static String _escapeCell(String text) =>
      text.replaceAll('|', r'\|').replaceAll('\n', ' ').trim();
}

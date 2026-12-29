/// Rapproche les appels API des écrans Frontend des points d'entrée du domaine
/// ([FrontendApiCallResolver]).
library;

import 'package:super_schema_dsl/super_schema_dsl.dart';

import '../models/domain_catalog.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/frontend_design_spec.dart';
import '../models/frontend_screen_api_call_spec.dart';

/// Point d'entrée retrouvé pour un appel. `exact` est faux si seul un préfixe
/// diffère (`/api/home` appelé, `/home` déclaré).
typedef FrontendApiCallMatch = ({JsonNode endpoint, bool exact});

/// Retrouve les liens écran ↔ point d'entrée sans rien mémoriser.
abstract final class FrontendApiCallResolver {
  /// Point d'entrée de [domain] visé par [call], ou `null` s'il est absent ou
  /// si plusieurs conviennent. Ceux d'un BFF du [catalog] sont prioritaires.
  static FrontendApiCallMatch? resolve(
    FunctionalDomain domain,
    FrontendScreenApiCallSpec call, {
    DomainCatalog? catalog,
  }) {
    final doc = domain.inboundEndpoints;
    if (doc == null) return null;
    final wanted = FrontendScreenApiCallSpec.pathKey(call.path);
    final exact = <JsonNode>[];
    final close = <JsonNode>[];
    for (final node in doc.endpoints) {
      if (DomainInboundEndpoints.isAsyncEndpoint(node) ||
          DomainInboundEndpoints.methodOf(node) != call.method) {
        continue;
      }
      if (call.isGraphQl) {
        if (DomainInboundEndpoints.operationNameOf(node) == call.path) {
          exact.add(node);
        }
        continue;
      }
      final declared = FrontendScreenApiCallSpec.pathKey(
        DomainInboundEndpoints.openApiPathOf(node),
      );
      if (declared == wanted) {
        exact.add(node);
      } else if (_differsByPrefix(declared, wanted)) {
        close.add(node);
      }
    }
    JsonNode? pick(List<JsonNode> nodes) {
      if (nodes.length < 2) return nodes.firstOrNull;
      final ofBff = <JsonNode>[
        for (final node in nodes)
          if (catalog?.serviceById(doc.detailsFor(node.id).serviceId)?.kind ==
              DomainSystemKind.bff)
            node,
      ];
      return ofBff.length == 1 ? ofBff.single : null;
    }

    if (exact.isNotEmpty) {
      final node = pick(exact);
      return node == null ? null : (endpoint: node, exact: true);
    }
    final node = pick(close);
    return node == null ? null : (endpoint: node, exact: false);
  }

  /// Écrans de [domain] qui appellent le point d'entrée [endpointId].
  static List<FrontendScreenDesignSpec> screensCalling(
    FunctionalDomain domain,
    String endpointId, {
    DomainCatalog? catalog,
  }) => <FrontendScreenDesignSpec>[
    for (final screen
        in domain.frontendDesign?.screens ?? const <FrontendScreenDesignSpec>[])
      if (screen.apiCalls.any(
        (call) =>
            resolve(domain, call, catalog: catalog)?.endpoint.id == endpointId,
      ))
        screen,
  ];

  /// Vrai si l'une des routes est l'autre précédée d'un préfixe fixe.
  static bool _differsByPrefix(String a, String b) {
    final (short, long) = a.length < b.length ? (a, b) : (b, a);
    // Une route entièrement paramétrée (`/{}`) conviendrait à presque tout.
    if (!short.contains(RegExp(r'/[^/{]'))) return false;
    if (!long.endsWith(short)) return false;
    return !long.substring(0, long.length - short.length).contains('{');
  }
}

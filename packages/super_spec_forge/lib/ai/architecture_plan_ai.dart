/// Agent IA (LLM + Tools) dédié au pilotage intelligent et à l'exploration du
/// « Plan interactif du SI » ([ArchitecturePlanAiAgent],
/// [ArchitecturePlanAiTools], [PlanAiViewProposal], [PlanAiLensTurnResult]).
///
/// L'agent dispose de tools spécialisés (`find_plan_entities`,
/// `analyze_plan_impact`, `apply_architecture_plan_view`) combinés aux tools
/// d'architecture existants (`list_business_capabilities`,
/// `get_context_map_overview`, `inspect_bounded_context`,
/// `get_c4_architecture`, `get_interactive_plan_graph`). À chaque appel de
/// `apply_architecture_plan_view`, la vue est simulée immédiatement via
/// [ArchitecturePlanBuilder] afin que le LLM voie les compteurs réels et puisse
/// s'auto-ajuster si le résultat est vide ou trop dense.
library;

import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_plan_graph.dart';
import '../models/c4_architecture_spec.dart';
import '../models/context_map_spec.dart';
import '../models/domain_catalog.dart';
import '../models/spec_forge_stage.dart';
import '../models/system_capability.dart';
import '../services/architecture_plan_auto_layout.dart';
import '../services/architecture_plan_builder.dart';
import '../services/plan_card_metrics.dart';
import '../services/plan_edge_geometry.dart';
import '../services/plan_scene.dart';
import 'design_architecture_tools.dart';
import 'spec_ai_service.dart';
import 'spec_stream_parser.dart';

/// Proposition complète de configuration du Plan produite par le tool
/// `apply_architecture_plan_view`.
@immutable
class PlanAiViewProposal {
  /// Crée une proposition de vue du Plan.
  PlanAiViewProposal({
    required this.groupingMode,
    required this.zoomDepth,
    required this.filter,
    required this.showEdges,
    required this.hideEmptyContainers,
    required this.stats,
    this.layoutPlan,
    this.baselineCrossings,
    this.proposedCrossings,
    this.activeFlowId,
    this.explanation = '',
    List<String> summaryPoints = const <String>[],
  }) : summaryPoints = List<String>.unmodifiable(summaryPoints);

  /// Mode de regroupement proposé.
  final PlanGroupingMode groupingMode;

  /// Niveau de zoom sémantique proposé (`L1`..`L6`).
  final PlanZoomDepth zoomDepth;

  /// État complet des filtres, pivots, chemin, exclusions et curation.
  final ArchitecturePlanFilter filter;

  /// Visibilité des flux & relations.
  final bool showEdges;

  /// Masquage des conteneurs vides.
  final bool hideEmptyContainers;

  /// Plan de mise en page IA (couloirs, orientation, tailles par boîte), le cas échéant.
  final PlanLayoutPlan? layoutPlan;

  /// Nombre de croisements mesuré avant la mise en page IA.
  final int? baselineCrossings;

  /// Nombre de croisements mesuré après la mise en page IA.
  final int? proposedCrossings;

  /// Identifiant optionnel d'un parcours (Flow) à activer.
  final String? activeFlowId;

  /// Explication courte générée par le tool.
  final String explanation;

  /// Statistiques réelles calculées par [ArchitecturePlanBuilder] sur cette vue.
  final PlanGraphStats stats;

  /// Pastilles lisibles résumant les choix appliqués.
  final List<String> summaryPoints;
}

/// Résultat d'un tour conversationnel de l'assistant Vue & Layout IA du Plan.
@immutable
class PlanAiLensTurnResult {
  /// Crée un résultat de tour IA.
  PlanAiLensTurnResult({
    required this.message,
    this.proposal,
    this.askUser,
    List<PlanAlgorithmBenchmark> algorithmBenchmarks =
        const <PlanAlgorithmBenchmark>[],
    List<VibeToolTrace> toolTraces = const <VibeToolTrace>[],
    this.error,
  }) : algorithmBenchmarks = List<PlanAlgorithmBenchmark>.unmodifiable(
         algorithmBenchmarks,
       ),
       toolTraces = List<VibeToolTrace>.unmodifiable(toolTraces);

  /// Synthèse explicative en français destinée à l'utilisateur.
  final String message;

  /// Dernière vue structurée proposée par `apply_architecture_plan_view` ou `propose_plan_layout`, le cas échéant.
  final PlanAiViewProposal? proposal;

  /// Questionnaire interactif (`VibeAskUserCard`) posé par l'IA avant d'appliquer la mise en page, le cas échéant.
  final VibeAskUserRequest? askUser;

  /// Résultats du benchmark comparatif des 5 algorithmes s'il a été exécuté durant ce tour.
  final List<PlanAlgorithmBenchmark> algorithmBenchmarks;

  /// Journal des appels d'outils exécutés durant le tour.
  final List<VibeToolTrace> toolTraces;

  /// Message d'erreur éventuel (clé API absente, erreur réseau…).
  final String? error;
}

/// Déclarations et exécuteurs des tools IA propres au Plan interactif du SI.
abstract final class ArchitecturePlanAiTools {
  /// Déclarations [VibeToolDeclaration] exposées à l'agent Plan IA.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    VibeToolDeclaration(
      name: 'find_plan_entities',
      description:
          'Recherche floue dans le catalogue du Plan (applications, Bounded Contexts, domaines, produits, fonctions métier, capabilities, conteneurs C4, acteurs, équipes, technologies et parcours/flows). Retourne les clés canoniques exactes (`app:...`, `bc:...`, `actor:...`, etc.) ainsi que le nombre de connexions entrantes/sortantes.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{
            'type': 'string',
            'description':
                'Mot-clé ou nom partiel (vide = retourne un inventaire résumé des principales entités).',
          },
          'entityType': <String, Object?>{
            'type': 'string',
            'enum': <String>[
              'all',
              'application',
              'boundedContext',
              'domain',
              'product',
              'capability',
              'businessFunction',
              'actor',
              'c4Container',
              'flow',
              'team',
              'technology',
            ],
            'description': 'Type d’entité ciblé (défaut `all`).',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de résultats (1..60, défaut 25).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'analyze_plan_impact',
      description:
          'Effectue une analyse topologique factuelle sur le graphe complet du SI : rayon d’impact (`blast_radius`) autour d’une entité à ±N sauts, chemins entre A et B (`shortest_path`), hubs les plus connectés (`top_hubs`), éléments partagés entre plusieurs contextes (`shared_entities`) ou orphelins (`orphans`).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['analysis'],
        'properties': <String, Object?>{
          'analysis': <String, Object?>{
            'type': 'string',
            'enum': <String>[
              'blast_radius',
              'shortest_path',
              'top_hubs',
              'shared_entities',
              'orphans',
            ],
            'description': 'Type d’analyse topologique à exécuter.',
          },
          'entity': <String, Object?>{
            'type': 'string',
            'description':
                'Nom, ID ou clé canonique (`app:...`, `bc:...`) de l’entité pivot (pour `blast_radius` ou départ de `shortest_path`).',
          },
          'targetEntity': <String, Object?>{
            'type': 'string',
            'description':
                'Nom, ID ou clé canonique de l’entité cible (requis pour `shortest_path`).',
          },
          'hops': <String, Object?>{
            'type': 'integer',
            'description': 'Rayon de sauts (1..3 pour `blast_radius`, 1..8 pour `shortest_path`).',
          },
          'direction': <String, Object?>{
            'type': 'string',
            'enum': <String>['both', 'incoming', 'outgoing'],
            'description': 'Direction d’exploration pour `blast_radius` (défaut `both`).',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal d’éléments retournés (défaut 15).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'apply_architecture_plan_view',
      description:
          'Configure et simule la vue du Plan interactif du SI (mode de regroupement, profondeur L1–L6, centrage Ego-Graph sans doublon, chemin A → B, filtres inclusifs ou exclusifs « Sauf… », mode Surligner, + Voisins directs, filtres topologiques, parcours). Retourne immédiatement les statistiques réelles du graphe résultant afin de vérifier que la vue n’est ni vide ni surchargée.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'reset': <String, Object?>{
            'type': 'boolean',
            'description':
                'Si vrai, réinitialise tous les filtres avant d’appliquer les paramètres fournis (défaut `true`).',
          },
          'groupingMode': <String, Object?>{
            'type': 'string',
            'enum': <String>[
              'byCapability',
              'byCapabilityApps',
              'byProduct',
              'byDomain',
              'byApplication',
            ],
            'description':
                'Mode de regroupement (`byCapabilityApps` = une boîte par capability L1 contenant ses applications, doublons compris, à afficher en `L3` ; `byApplication` = vue à plat sans doublon, idéale pour centrer sur une app ou analyser les flux).',
          },
          'zoomDepth': <String, Object?>{
            'type': 'string',
            'enum': <String>['L1', 'L2', 'L3', 'L4', 'L5', 'L6'],
            'description': 'Niveau de détail sémantique.',
          },
          'pivots': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description':
                'Noms, IDs ou clés canoniques (`app:...`, `bc:...`, `actor:...`) autour desquels centrer le graphe (Ego-Graph).',
          },
          'neighborhoodHops': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre de sauts autour des pivots (0..3, défaut 1).',
          },
          'neighborhoodDirection': <String, Object?>{
            'type': 'string',
            'enum': <String>['both', 'incoming', 'outgoing'],
          },
          'pathSource': <String, Object?>{
            'type': 'string',
            'description': 'Départ (A) d’un chemin A → B (nom, ID ou clé canonique).',
          },
          'pathTarget': <String, Object?>{
            'type': 'string',
            'description': 'Arrivée (B) d’un chemin A → B (nom, ID ou clé canonique).',
          },
          'pathMaxHops': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de sauts pour le chemin A → B (1..8, défaut 5).',
          },
          'deduplicate': <String, Object?>{
            'type': 'boolean',
            'description':
                'Si vrai, active « Sans doublon » (`uniqueCanonical`).',
          },
          'displayMode': <String, Object?>{
            'type': 'string',
            'enum': <String>['isolate', 'highlight'],
            'description': '`isolate` (masquer) ou `highlight` (surligner dans le contexte grisé).',
          },
          'includeDirectNeighbors': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les voisins directs externes au filtre en style grisé.',
          },
          'hideIsolatedNodes': <String, Object?>{
            'type': 'boolean',
            'description': 'Masque les boîtes ayant 0 flux actif.',
          },
          'minConnections': <String, Object?>{
            'type': 'integer',
            'description': 'Affiche uniquement les hubs ayant ≥ N connexions (0 = tous).',
          },
          'unlinkedOnly': <String, Object?>{'type': 'boolean'},
          'interContainerEdgesOnly': <String, Object?>{'type': 'boolean'},
          'edgeRollupLevel': <String, Object?>{
            'type': 'string',
            'enum': <String>['auto', 'application', 'boundedContext', 'topContainer'],
          },
          'showEdges': <String, Object?>{'type': 'boolean'},
          'hideEmptyContainers': <String, Object?>{'type': 'boolean'},
          'activeFlowNameOrId': <String, Object?>{
            'type': 'string',
            'description': 'Nom ou ID d’un parcours (Value Stream, Processus, Saga, Use Case) à activer.',
          },
          'isolateActiveFlow': <String, Object?>{'type': 'boolean'},
          'searchQuery': <String, Object?>{'type': 'string'},
          'domains': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Noms ou IDs de domaines.',
          },
          'excludeDomains': <String, Object?>{'type': 'boolean'},
          'boundedContexts': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Noms ou IDs de Bounded Contexts.',
          },
          'excludeBoundedContexts': <String, Object?>{'type': 'boolean'},
          'applications': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Noms ou IDs d’applications / microservices.',
          },
          'excludeApplications': <String, Object?>{'type': 'boolean'},
          'capabilities': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeCapabilities': <String, Object?>{'type': 'boolean'},
          'products': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeProducts': <String, Object?>{'type': 'boolean'},
          'strategicTypes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{
              'type': 'string',
              'enum': <String>['core', 'supporting', 'generic'],
            },
          },
          'excludeStrategicTypes': <String, Object?>{'type': 'boolean'},
          'ownerTeams': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeOwnerTeams': <String, Object?>{'type': 'boolean'},
          'maturities': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeMaturities': <String, Object?>{'type': 'boolean'},
          'technologies': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeTechnologies': <String, Object?>{'type': 'boolean'},
          'systemKinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{
              'type': 'string',
              'enum': <String>[
                'webFront',
                'mobileApp',
                'bff',
                'microservice',
                'monolith',
                'worker',
                'dataStore',
                'messaging',
                'externalApp',
                'openSourceTool',
              ],
            },
          },
          'excludeSystemKinds': <String, Object?>{'type': 'boolean'},
          'c4ContainerKinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeC4ContainerKinds': <String, Object?>{'type': 'boolean'},
          'nodeKinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'excludeNodeKinds': <String, Object?>{'type': 'boolean'},
          'edgeKinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{
              'type': 'string',
              'enum': <String>['dddRelation', 'dependency', 'c4Flow', 'realization'],
            },
          },
          'excludeEdgeKinds': <String, Object?>{'type': 'boolean'},
          'dependencyModes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'relationTypes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'criticalities': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'pinnedEntities': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'hiddenEntities': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
          },
          'explanation': <String, Object?>{
            'type': 'string',
            'description': 'Explication concise en français de la vue construite.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'audit_plan_readability',
      description:
          'Audite la lisibilité visuelle de la vue courante du Plan : mesure les croisements et survols de blocs actuels, compare par benchmark les 5 algorithmes disponibles (`elkTala`, `radial`, `forceOrganic`, `bentoPos`, `orthogonalPlanar`) avec `recommendedAlgorithm`, identifie les hubs à passer en Rail Transverse 4 bords (`recommendedHubRails`), et liste les boîtes visibles avec leurs connexions.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'maxNodes': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal de nœuds détaillés retournés (défaut 40).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'ask_layout_questions',
      description:
          'Pose un questionnaire interactif de clarification (`VibeAskUserCard`) à l’utilisateur APRÈS avoir appelé `audit_plan_readability` : permet à l’utilisateur de valider ou ajuster l’objectif de lecture, le choix d’algorithme parmi les 5 benchmarkés, le traitement des vrais hubs détectés et le style visuel, avec tes recommandations pré-remplies par défaut.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['message', 'questions'],
        'properties': <String, Object?>{
          'message': <String, Object?>{
            'type': 'string',
            'description':
                'Court diagnostic factuel issu de l’audit (ex. blocs/flux, croisements actuels, meilleur algorithme mesuré et hubs détectés) introduisant le questionnaire.',
          },
          'questions': <String, Object?>{
            'type': 'array',
            'description':
                'Liste de questions courtes et concrètes avec valeur par défaut recommandée.',
            'items': <String, Object?>{
              'type': 'object',
              'required': <String>['id', 'title', 'type'],
              'properties': <String, Object?>{
                'id': <String, Object?>{'type': 'string'},
                'title': <String, Object?>{'type': 'string'},
                'description': <String, Object?>{'type': 'string'},
                'type': <String, Object?>{
                  'type': 'string',
                  'enum': <String>['single', 'multi', 'boolean', 'text'],
                },
                'options': <String, Object?>{
                  'type': 'array',
                  'items': <String, Object?>{'type': 'string'},
                  'description':
                      'Options proposées pour `single` ou `multi` (libellés clairs en français).',
                },
                'defaultOption': <String, Object?>{
                  'type': 'string',
                  'description':
                      'Option recommandée pré-sélectionnée pour `single` (ou texte par défaut pour `text`).',
                },
                'defaultOptions': <String, Object?>{
                  'type': 'array',
                  'items': <String, Object?>{'type': 'string'},
                  'description':
                      'Options recommandées pré-cochées pour `multi`.',
                },
                'defaultBool': <String, Object?>{
                  'type': 'boolean',
                  'description': 'Valeur par défaut recommandée pour `boolean`.',
                },
              },
            },
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'propose_plan_layout',
      description:
          'Conçoit et simule une mise en page en choisissant le meilleur algorithme parmi 5 moteurs (`elkTala` couloirs+TALA+Dummy Nodes, `radial` anneaux concentriques, `forceOrganic` clusters maillés, `bentoPos` POS 16:9 COMEX, `orthogonalPlanar` grille Manhattan, ou `autoBest` qui teste les 5 et garde le meilleur) + Rails Transverses 4 bords + routage orthogonal à pistes centrées. Retourne immédiatement les métriques avant/après.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'resetLayout': <String, Object?>{
            'type': 'boolean',
            'description':
                'Si vrai, réinitialise toute mise en page personnalisée.',
          },
          'algorithm': <String, Object?>{
            'type': 'string',
            'enum': <String>[
              'elkTala',
              'radial',
              'forceOrganic',
              'bentoPos',
              'orthogonalPlanar',
              'autoBest',
            ],
            'description':
                'Algorithme de disposition : `elkTala` (couloirs métier Amont→Aval), `radial` (anneaux concentriques autour d’un pivot/hub), `forceOrganic` (clusters organiques sur graphe maillé), `bentoPos` (tuiles POS compactes 16:9 COMEX), `orthogonalPlanar` (grille Manhattan minimisant les coudes), ou `autoBest` (compare les 5 et retient le meilleur score).',
          },
          'radialCenters': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description':
                'Noms ou clés canoniques à placer au cœur central si `algorithm` vaut `radial`.',
          },
          'orientation': <String, Object?>{
            'type': 'string',
            'enum': <String>['topToBottom', 'leftToRight'],
            'description':
                'Orientation globale (`leftToRight` recommandé pour les écrans larges et flux métier).',
          },
          'lanes': <String, Object?>{
            'type': 'array',
            'description':
                'Liste ordonnée de couloirs sémantiques (3 à 5 boîtes max par couloir idéalement : ex. Canaux, Orchestration, Cœur métier, Externes).',
            'items': <String, Object?>{
              'type': 'object',
              'required': <String>['title', 'entities'],
              'properties': <String, Object?>{
                'title': <String, Object?>{'type': 'string'},
                'entities': <String, Object?>{
                  'type': 'array',
                  'items': <String, Object?>{'type': 'string'},
                  'description':
                      'Noms, IDs ou clés canoniques ordonnés dans ce couloir.',
                },
              },
            },
          },
          'hubRails': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description':
                'Noms ou clés canoniques des services transverses très connectés (ex. IAM, Kafka, RCU) à promouvoir en Rail Transverse (bord auto-choisi si non précisé dans `hubRailPlacements`).',
          },
          'hubRailPlacements': <String, Object?>{
            'type': 'array',
            'description':
                'Placement explicite de Rails Transverses sur l’un des 4 bords (`top`, `bottom`, `left`, `right`) pour encadrer les couloirs métier sans empiler les rails.',
            'items': <String, Object?>{
              'type': 'object',
              'required': <String>['entity', 'side'],
              'properties': <String, Object?>{
                'entity': <String, Object?>{
                  'type': 'string',
                  'description': 'Nom, ID ou clé canonique de l’entité hub.',
                },
                'side': <String, Object?>{
                  'type': 'string',
                  'enum': <String>['top', 'bottom', 'left', 'right'],
                  'description':
                      '`top` (gouvernance / 2e transverse), `bottom` (socle / IAM / bus / RCU), `left` (canaux / entrées amont), `right` (BI / archivage / sorties aval).',
                },
              },
            },
          },
          'keepHubRails': <String, Object?>{
            'type': 'boolean',
            'description':
                '`true` UNIQUEMENT si l’utilisateur a demandé lui-même des rails. Sinon, des rails qui ajoutent des croisements sont retirés automatiquement (`droppedHubRails` en retour).',
          },
          'autoDetectHubRail': <String, Object?>{
            'type': 'boolean',
            'description':
                'Promeut automatiquement les hubs (≥ 4 liens) en Rail Transverse.',
          },
          'trunkBundling': <String, Object?>{
            'type': 'boolean',
            'description':
                'Active le routage en tronc commun / peigne à 90° (défaut `true`, divise par 3 le bruit visuel).',
          },
          'edgeLabelsOnHoverOnly': <String, Object?>{
            'type': 'boolean',
            'description':
                'Mode épuré : masque les pastilles d’étiquettes hors survol / sélection (recommandé si > 10 liens).',
          },
          'cardSizes': <String, Object?>{
            'type': 'array',
            'description':
                'Tailles spécifiques par entité (`entity` = nom ou clé canonique, `size` = `compact` | `comfortable` | `wide` | `autoFit`).',
            'items': <String, Object?>{
              'type': 'object',
              'required': <String>['entity', 'size'],
              'properties': <String, Object?>{
                'entity': <String, Object?>{'type': 'string'},
                'size': <String, Object?>{
                  'type': 'string',
                  'enum': <String>['compact', 'comfortable', 'wide', 'autoFit'],
                },
              },
            },
          },
          'edgeCurveStyle': <String, Object?>{
            'type': 'string',
            'enum': <String>['cubic', 'quadratic', 'orthogonal', 'straight'],
            'description':
                'Style des courbes de liens (`cubic` en S, `orthogonal` à 90°, `quadratic` en arc, `straight` droit).',
          },
          'spacing': <String, Object?>{
            'type': 'string',
            'enum': <String>['compact', 'normal', 'airy'],
            'description':
                'Aération entre boîtes et couloirs (`airy` recommandé si beaucoup de flèches).',
          },
          'avoidBoxCrossings': <String, Object?>{
            'type': 'boolean',
            'description':
                'Active le contournement automatique des boîtes intermédiaires par les courbes (défaut `true`).',
          },
          'polishAdjacentSwaps': <String, Object?>{
            'type': 'boolean',
            'description':
                'Autorise une passe locale déterministe de permutations adjacentes intra-couloir si elle réduit encore les croisements (défaut `true`).',
          },
          'explanation': <String, Object?>{
            'type': 'string',
            'description':
                'Explication courte du choix de disposition et de réduction des croisements.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_business_capabilities',
      description:
          'Liste les Business Capabilities L1/L2 du SI avec classification stratégique, maturité, équipe et Bounded Contexts liés.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{'type': 'string'},
          'strategicType': <String, Object?>{'type': 'string'},
          'ownerTeam': <String, Object?>{'type': 'string'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_context_map_overview',
      description:
          'Retourne une vue synthétique de la Context Map DDD (Bounded Contexts, relations stratégiques OHS/PL/ACL/CS, dépendances techniques et criticités).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainId': <String, Object?>{'type': 'string'},
          'strategicType': <String, Object?>{'type': 'string'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'inspect_bounded_context',
      description:
          'Inspecte en détail un Bounded Context précis (applications, APIs exposées, événements publiés, relations entrantes/sortantes).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'required': <String>['boundedContextIdOrName'],
        'properties': <String, Object?>{
          'boundedContextIdOrName': <String, Object?>{'type': 'string'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_c4_architecture',
      description:
          'Lit le modèle C4 complet (acteurs, conteneurs, composants L3 et flux C4 avec protocoles/technologies).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'query': <String, Object?>{'type': 'string'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'get_interactive_plan_graph',
      description:
          'Lit l’état actuel du Plan interactif du SI (mode, profondeur, filtres, profils sauvegardés et nœuds actuellement visibles).',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'includeEdges': <String, Object?>{'type': 'boolean'},
          'includeFlows': <String, Object?>{'type': 'boolean'},
          'maxNodes': <String, Object?>{'type': 'integer'},
        },
      },
    ),
  ];

  /// Construit le registre d'outils prêt pour un tour de [ArchitecturePlanAiAgent].
  static VibeAppToolRegistry buildRegistry({
    required DomainCatalog catalog,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool currentShowEdges,
    required bool currentHideEmptyContainers,
    required String? currentActiveFlowId,
    required ArchitecturePlanViewSnapshot? liveSnapshot,
    required PlanAiViewProposal? Function() readLatestProposal,
    required ValueChanged<PlanAiViewProposal> onProposal,
    PlanLayoutPlan? currentLayoutPlan,
    int maxAskQuestions = 4,
    void Function(String message, VibeAskUserRequest request)? onAskUser,
    ValueChanged<List<PlanAlgorithmBenchmark>>? onBenchmarks,
  }) {
    final handlers = <String, VibeToolHandler>{
      'find_plan_entities': (call) async =>
          _executeFindPlanEntities(call: call, catalog: catalog),
      'analyze_plan_impact': (call) async =>
          _executeAnalyzePlanImpact(call: call, catalog: catalog),
      'apply_architecture_plan_view': (call) async =>
          _executeApplyArchitecturePlanView(
            call: call,
            catalog: catalog,
            currentGroupingMode: currentGroupingMode,
            currentZoomDepth: currentZoomDepth,
            currentFilters: currentFilters,
            currentShowEdges: currentShowEdges,
            currentHideEmptyContainers: currentHideEmptyContainers,
            currentActiveFlowId: currentActiveFlowId,
            readLatestProposal: readLatestProposal,
            onProposal: onProposal,
          ),
      'audit_plan_readability': (call) async => _executeAuditPlanReadability(
        call: call,
        catalog: catalog,
        currentGroupingMode: currentGroupingMode,
        currentZoomDepth: currentZoomDepth,
        currentFilters: currentFilters,
        currentHideEmptyContainers: currentHideEmptyContainers,
        currentActiveFlowId: currentActiveFlowId,
        currentLayoutPlan: currentLayoutPlan,
        readLatestProposal: readLatestProposal,
        onBenchmarks: onBenchmarks,
      ),
      'ask_layout_questions': (call) async => _executeAskLayoutQuestions(
        call: call,
        maxQuestions: maxAskQuestions,
        onAskUser: onAskUser,
      ),
      'propose_plan_layout': (call) async => _executeProposePlanLayout(
        call: call,
        catalog: catalog,
        currentGroupingMode: currentGroupingMode,
        currentZoomDepth: currentZoomDepth,
        currentFilters: currentFilters,
        currentShowEdges: currentShowEdges,
        currentHideEmptyContainers: currentHideEmptyContainers,
        currentActiveFlowId: currentActiveFlowId,
        currentLayoutPlan: currentLayoutPlan,
        readLatestProposal: readLatestProposal,
        onProposal: onProposal,
      ),
      'list_business_capabilities': (call) async =>
          DesignArchitectureToolExecutor.executeListBusinessCapabilities(
            call: call,
            catalog: catalog,
          ),
      'get_context_map_overview': (call) async =>
          DesignArchitectureToolExecutor.executeGetContextMapOverview(
            call: call,
            catalog: catalog,
          ),
      'inspect_bounded_context': (call) async =>
          DesignArchitectureToolExecutor.executeInspectBoundedContext(
            call: call,
            catalog: catalog,
          ),
      'get_c4_architecture': (call) async =>
          DesignArchitectureToolExecutor.executeGetC4Architecture(
            call: call,
            catalog: catalog,
          ),
      'get_interactive_plan_graph': (call) async =>
          DesignArchitectureToolExecutor.executeGetInteractivePlanGraph(
            call: call,
            catalog: catalog,
            snapshot: liveSnapshot,
          ),
    };

    return VibeAppToolRegistry(<VibeRegisteredTool>[
      for (final decl in declarations)
        VibeRegisteredTool(declaration: decl, handler: handlers[decl.name]!),
    ]);
  }

  /// Génère un résumé lisible court pour une trace d'outil dans l'UI.
  static String summarizeResult(VibeToolCall call, VibeToolResult result) {
    if (result.isError) {
      return result.data['error']?.toString() ?? 'Erreur outil ${call.name}';
    }
    switch (call.name) {
      case 'find_plan_entities':
        final count = result.data['matchCount'] ?? 0;
        return '$count entité(s) trouvée(s)';
      case 'analyze_plan_impact':
        final analysis = result.data['analysis']?.toString() ?? '';
        final count = result.data['count'] ?? 0;
        return 'Analyse $analysis ($count élément(s))';
      case 'apply_architecture_plan_view':
        final apps = result.data['visibleApplications'] ?? 0;
        final totalApps = result.data['totalApplications'] ?? 0;
        final edges = result.data['visibleEdges'] ?? 0;
        return 'Vue simulée : $apps/$totalApps app · $edges flux';
      case 'audit_plan_readability':
        final cr = result.data['crossingCount'] ?? 0;
        final ov = result.data['boxOverlapCount'] ?? 0;
        final hubs = (result.data['recommendedHubRails'] as List?)?.length ?? 0;
        final reco = result.data['recommendedAlgorithmLabel'];
        final recoSuffix = reco is String && reco.isNotEmpty
            ? ' · reco : $reco'
            : '';
        return '$cr croisement(s) · $ov survol(s) · $hubs hub(s)$recoSuffix';
      case 'ask_layout_questions':
        final qCount = result.data['questionCount'] ?? 0;
        return '$qCount question(s) de clarification préparée(s)';
      case 'propose_plan_layout':
        final algoLabel = result.data['algorithmLabel']?.toString() ?? 'ELK + TALA';
        final lanes = result.data['laneCount'] ?? 0;
        final rails = result.data['hubRailCount'] ?? 0;
        final before = result.data['baselineCrossings'] ?? 0;
        final after = result.data['proposedCrossings'] ?? 0;
        final ovBefore = result.data['baselineBoxOverlaps'] ?? 0;
        final ovAfter = result.data['proposedBoxOverlaps'] ?? 0;
        final lanePart = (lanes is num && lanes > 0) ? ' · $lanes couloir(s)' : '';
        final railSuffix = (rails is num && rails > 0) ? ' · $rails rail(s)' : '';
        final ovSuffix = (ovBefore is num && ovBefore > 0) ||
                (ovAfter is num && ovAfter > 0)
            ? ' · $ovBefore → $ovAfter survol(s)'
            : '';
        return '$algoLabel$lanePart$railSuffix · $before → $after croisement(s)$ovSuffix';
      default:
        return 'OK';
    }
  }

  static String _fold(String raw) => raw
      .trim()
      .toLowerCase()
      .replaceAll('é', 'e')
      .replaceAll('è', 'e')
      .replaceAll('ê', 'e')
      .replaceAll('ë', 'e')
      .replaceAll('à', 'a')
      .replaceAll('â', 'a')
      .replaceAll('î', 'i')
      .replaceAll('ï', 'i')
      .replaceAll('ô', 'o')
      .replaceAll('ù', 'u')
      .replaceAll('û', 'u')
      .replaceAll('ç', 'c');

  /// Résout un nom libre, un identifiant brut ou une clé canonique vers une
  /// clé canonique stable du catalogue (`app:...`, `bc:...`, `actor:...`, etc.).
  static String? resolveCanonicalKey(DomainCatalog catalog, String rawInput) {
    final trimmed = rawInput.trim();
    if (trimmed.isEmpty) return null;

    // Clé canonique déjà préfixée
    if (trimmed.contains(':')) {
      final prefix = trimmed.split(':').first;
      const knownPrefixes = <String>{
        'app',
        'bc',
        'dom',
        'cap',
        'prod',
        'fn',
        'c4',
        'actor',
      };
      if (knownPrefixes.contains(prefix)) return trimmed;
    }

    final folded = _fold(trimmed);

    // 1. Correspondance exacte (ID, code ou nom)
    for (final s in catalog.microservices) {
      if (s.id == trimmed ||
          _fold(s.name) == folded ||
          _fold(s.serviceCode) == folded) {
        return ArchitecturePlanBuilder.serviceKey(s.id);
      }
    }
    for (final bc in catalog.boundedContexts) {
      if (bc.id == trimmed ||
          _fold(bc.name) == folded ||
          _fold(bc.code) == folded) {
        return ArchitecturePlanBuilder.boundedContextKey(bc.id);
      }
    }
    for (final c4 in catalog.c4Architecture.containers) {
      if (c4.id == trimmed || _fold(c4.name) == folded) {
        if (c4.linkedMicroserviceId != null &&
            catalog.serviceById(c4.linkedMicroserviceId!) != null) {
          return ArchitecturePlanBuilder.serviceKey(c4.linkedMicroserviceId!);
        }
        return ArchitecturePlanBuilder.c4ContainerKey(c4.id);
      }
    }
    for (final actor in catalog.c4Architecture.actors) {
      if (actor.id == trimmed || _fold(actor.name) == folded) {
        return ArchitecturePlanBuilder.actorKey(actor.id);
      }
    }
    for (final prod in catalog.products) {
      if (prod.id == trimmed ||
          _fold(prod.name) == folded ||
          _fold(prod.code) == folded) {
        return ArchitecturePlanBuilder.productKey(prod.id);
      }
    }
    for (final cap in catalog.enterpriseCapabilities) {
      if (cap.id == trimmed ||
          _fold(cap.name) == folded ||
          _fold(cap.code) == folded) {
        return ArchitecturePlanBuilder.capabilityKey(cap.id);
      }
    }
    for (final fn in catalog.businessFunctions) {
      if (fn.id == trimmed ||
          _fold(fn.name) == folded ||
          _fold(fn.code) == folded) {
        return ArchitecturePlanBuilder.businessFunctionKey(fn.id);
      }
    }
    for (final dom in catalog.domains) {
      if (dom.id == trimmed ||
          _fold(dom.name) == folded ||
          _fold(dom.domainCode) == folded) {
        return ArchitecturePlanBuilder.domainKey(dom.id);
      }
    }

    // 2. Correspondance partielle (contient)
    for (final s in catalog.microservices) {
      if (_fold(s.name).contains(folded) || _fold(s.serviceCode).contains(folded)) {
        return ArchitecturePlanBuilder.serviceKey(s.id);
      }
    }
    for (final bc in catalog.boundedContexts) {
      if (_fold(bc.name).contains(folded)) {
        return ArchitecturePlanBuilder.boundedContextKey(bc.id);
      }
    }
    for (final actor in catalog.c4Architecture.actors) {
      if (_fold(actor.name).contains(folded)) {
        return ArchitecturePlanBuilder.actorKey(actor.id);
      }
    }
    for (final prod in catalog.products) {
      if (_fold(prod.name).contains(folded)) {
        return ArchitecturePlanBuilder.productKey(prod.id);
      }
    }
    for (final cap in catalog.enterpriseCapabilities) {
      if (_fold(cap.name).contains(folded)) {
        return ArchitecturePlanBuilder.capabilityKey(cap.id);
      }
    }
    return null;
  }

  static ({Map<String, int> incoming, Map<String, int> outgoing})
  _computeDegrees(DomainCatalog catalog) {
    final graph = ArchitecturePlanBuilder.build(
      catalog,
      groupingMode: PlanGroupingMode.byApplication,
    );
    final inc = <String, int>{};
    final out = <String, int>{};
    for (final e in graph.edges) {
      final srcKey = graph.nodeById(e.sourceNodeId)?.canonicalEntityKey;
      final dstKey = graph.nodeById(e.targetNodeId)?.canonicalEntityKey;
      if (srcKey == null || dstKey == null || srcKey == dstKey) continue;
      out[srcKey] = (out[srcKey] ?? 0) + 1;
      inc[dstKey] = (inc[dstKey] ?? 0) + 1;
    }
    return (incoming: inc, outgoing: out);
  }

  static VibeToolResult _executeFindPlanEntities({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final query = _fold((call.arguments['query'] as String?) ?? '');
    final entityType = ((call.arguments['entityType'] as String?) ?? 'all')
        .trim();
    final limit = (call.arguments['limit'] is num)
        ? (call.arguments['limit'] as num).toInt().clamp(1, 60)
        : 25;

    final degrees = _computeDegrees(catalog);
    final domainById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };

    final matches = <Map<String, Object?>>[];
    bool matchesQuery(List<String> fields) {
      if (query.isEmpty) return true;
      return fields.any((f) => _fold(f).contains(query));
    }

    if (entityType == 'all' || entityType == 'application') {
      for (final svc in catalog.microservices) {
        final domName = domainById[svc.domainId]?.name ?? '';
        if (!matchesQuery([svc.name, svc.serviceCode, svc.description, svc.vendor, domName])) {
          continue;
        }
        final key = ArchitecturePlanBuilder.serviceKey(svc.id);
        matches.add(<String, Object?>{
          'type': 'application',
          'id': svc.id,
          'canonicalKey': key,
          'name': svc.name,
          'kind': svc.kind.name,
          'domain': domName,
          'incoming': degrees.incoming[key] ?? 0,
          'outgoing': degrees.outgoing[key] ?? 0,
        });
      }
    }
    if (entityType == 'all' || entityType == 'boundedContext') {
      for (final bc in catalog.boundedContexts) {
        final domName = domainById[bc.domainId]?.name ?? '';
        if (!matchesQuery([bc.name, bc.code, bc.description, bc.ownerTeam, domName])) {
          continue;
        }
        final key = ArchitecturePlanBuilder.boundedContextKey(bc.id);
        matches.add(<String, Object?>{
          'type': 'boundedContext',
          'id': bc.id,
          'canonicalKey': key,
          'name': bc.name,
          'strategicType': bc.strategicType.name,
          'ownerTeam': bc.ownerTeam,
          'domain': domName,
          'appCount': bc.systemIds.length,
        });
      }
    }
    if (entityType == 'all' || entityType == 'domain') {
      for (final d in catalog.domains) {
        if (!matchesQuery([d.name, d.domainCode, d.description])) continue;
        matches.add(<String, Object?>{
          'type': 'domain',
          'id': d.id,
          'canonicalKey': ArchitecturePlanBuilder.domainKey(d.id),
          'name': d.name,
          'code': d.domainCode,
        });
      }
    }
    if (entityType == 'all' || entityType == 'product') {
      for (final p in catalog.products) {
        if (!matchesQuery([p.name, p.code, p.description, p.productOwner])) {
          continue;
        }
        matches.add(<String, Object?>{
          'type': 'product',
          'id': p.id,
          'canonicalKey': ArchitecturePlanBuilder.productKey(p.id),
          'name': p.name,
          'strategicType': p.strategicType.name,
        });
      }
    }
    if (entityType == 'all' || entityType == 'capability') {
      for (final c in catalog.enterpriseCapabilities) {
        if (!matchesQuery([c.name, c.code, c.description, c.ownerTeam])) {
          continue;
        }
        matches.add(<String, Object?>{
          'type': 'capability',
          'id': c.id,
          'canonicalKey': ArchitecturePlanBuilder.capabilityKey(c.id),
          'name': c.name,
          'strategicType': c.strategicType.name,
          'maturity': c.maturity.name,
        });
      }
    }
    if (entityType == 'all' || entityType == 'businessFunction') {
      for (final fn in catalog.businessFunctions) {
        if (!matchesQuery([fn.name, fn.code, fn.ownerTeam])) continue;
        matches.add(<String, Object?>{
          'type': 'businessFunction',
          'id': fn.id,
          'canonicalKey': ArchitecturePlanBuilder.businessFunctionKey(fn.id),
          'name': fn.name,
        });
      }
    }
    if (entityType == 'all' || entityType == 'actor') {
      for (final a in catalog.c4Architecture.actors) {
        if (!matchesQuery([a.name, a.description])) continue;
        final key = ArchitecturePlanBuilder.actorKey(a.id);
        matches.add(<String, Object?>{
          'type': 'actor',
          'id': a.id,
          'canonicalKey': key,
          'name': a.name,
          'isExternal': a.isExternal,
          'outgoing': degrees.outgoing[key] ?? 0,
        });
      }
    }
    if (entityType == 'all' || entityType == 'c4Container') {
      for (final c4 in catalog.c4Architecture.containers) {
        if (!matchesQuery([c4.name, c4.technology, c4.description])) continue;
        matches.add(<String, Object?>{
          'type': 'c4Container',
          'id': c4.id,
          'canonicalKey': c4.linkedMicroserviceId != null
              ? ArchitecturePlanBuilder.serviceKey(c4.linkedMicroserviceId!)
              : ArchitecturePlanBuilder.c4ContainerKey(c4.id),
          'name': c4.name,
          'kind': c4.kind.name,
          'technology': c4.technology,
        });
      }
    }
    if (entityType == 'flow') {
      final g = ArchitecturePlanBuilder.build(catalog);
      for (final f in g.flows) {
        if (!matchesQuery([f.title, f.kindLabel, f.description])) continue;
        matches.add(<String, Object?>{
          'type': 'flow',
          'id': f.id,
          'name': f.title,
          'kindLabel': f.kindLabel,
          'stepCount': f.steps.length,
        });
      }
    }
    if (entityType == 'team') {
      for (final t in ArchitecturePlanFilter.availableOwnerTeams(catalog)) {
        if (!matchesQuery([t])) continue;
        matches.add(<String, Object?>{'type': 'team', 'name': t});
      }
    }
    if (entityType == 'technology') {
      for (final t in ArchitecturePlanFilter.availableTechnologies(catalog)) {
        if (!matchesQuery([t])) continue;
        matches.add(<String, Object?>{'type': 'technology', 'name': t});
      }
    }

    final limited = matches.take(limit).toList();
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'matchCount': matches.length,
        'returned': limited.length,
        'entities': limited,
      },
    );
  }

  static VibeToolResult _executeAnalyzePlanImpact({
    required VibeToolCall call,
    required DomainCatalog catalog,
  }) {
    final analysis = (call.arguments['analysis'] as String?)?.trim() ?? '';
    final limit = (call.arguments['limit'] is num)
        ? (call.arguments['limit'] as num).toInt().clamp(1, 40)
        : 15;

    switch (analysis) {
      case 'blast_radius':
        final rawEntity = (call.arguments['entity'] as String?) ?? '';
        final key = resolveCanonicalKey(catalog, rawEntity);
        if (key == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Entité introuvable pour blast_radius : « $rawEntity ».',
          );
        }
        final hops = (call.arguments['hops'] is num)
            ? (call.arguments['hops'] as num).toInt().clamp(1, 3)
            : 2;
        final direction = PlanNeighborhoodDirection.fromJson(
          call.arguments['direction'],
        );
        final mode = key.startsWith('app:') || key.startsWith('c4:')
            ? PlanGroupingMode.byApplication
            : PlanGroupingMode.byDomain;
        final graph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: mode,
          filter: ArchitecturePlanFilter(
            pivotEntityKeys: <String>{key},
            neighborhoodHops: hops,
            neighborhoodDirection: direction,
            deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
          ),
        );
        final impacted = <Map<String, Object?>>[
          for (final n in graph.allNodes)
            if (n.hopDistance != null && n.canonicalEntityKey != null)
              <String, Object?>{
                'canonicalKey': n.canonicalEntityKey,
                'title': n.title,
                'kind': n.kind.name,
                'hopDistance': n.hopDistance,
              },
        ]..sort(
            (a, b) => (a['hopDistance'] as int).compareTo(
              b['hopDistance'] as int,
            ),
          );
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'analysis': 'blast_radius',
            'pivot': key,
            'hops': hops,
            'direction': direction.name,
            'count': impacted.length,
            'edgeCount': graph.edges.length,
            'nodes': impacted.take(limit).toList(),
          },
        );

      case 'shortest_path':
        final rawSrc = (call.arguments['entity'] as String?) ?? '';
        final rawDst = (call.arguments['targetEntity'] as String?) ?? '';
        final srcKey = resolveCanonicalKey(catalog, rawSrc);
        final dstKey = resolveCanonicalKey(catalog, rawDst);
        if (srcKey == null || dstKey == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message:
                'Source ou cible introuvable : source=« $rawSrc » ($srcKey), cible=« $rawDst » ($dstKey).',
          );
        }
        final hops = (call.arguments['hops'] is num)
            ? (call.arguments['hops'] as num).toInt().clamp(1, 8)
            : 5;
        final graph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
          filter: ArchitecturePlanFilter(
            pathSourceEntityKey: srcKey,
            pathTargetEntityKey: dstKey,
            pathMaxHops: hops,
            deduplicationMode: PlanDeduplicationMode.uniqueCanonical,
          ),
        );
        final pathNodes = <Map<String, Object?>>[
          for (final n in graph.allNodes)
            if (n.hopDistance != null && n.canonicalEntityKey != null)
              <String, Object?>{
                'step': n.hopDistance,
                'canonicalKey': n.canonicalEntityKey,
                'title': n.title,
                'kind': n.kind.name,
              },
        ]..sort((a, b) => (a['step'] as int).compareTo(b['step'] as int));
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'analysis': 'shortest_path',
            'source': srcKey,
            'target': dstKey,
            'count': pathNodes.length,
            'edgeCount': graph.edges.length,
            'pathNodes': pathNodes,
          },
        );

      case 'top_hubs':
        final degrees = _computeDegrees(catalog);
        final graph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byApplication,
        );
        final rows = <Map<String, Object?>>[];
        for (final n in graph.root.children) {
          final k = n.canonicalEntityKey;
          if (k == null) continue;
          final inc = degrees.incoming[k] ?? 0;
          final out = degrees.outgoing[k] ?? 0;
          if (inc + out == 0) continue;
          rows.add(<String, Object?>{
            'canonicalKey': k,
            'title': n.title,
            'kind': n.kind.name,
            'incoming': inc,
            'outgoing': out,
            'totalConnections': inc + out,
          });
        }
        rows.sort(
          (a, b) => (b['totalConnections'] as int).compareTo(
            a['totalConnections'] as int,
          ),
        );
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'analysis': 'top_hubs',
            'count': rows.length,
            'hubs': rows.take(limit).toList(),
          },
        );

      case 'shared_entities':
        final shared = <Map<String, Object?>>[];
        for (final svc in catalog.microservices) {
          final bcs = catalog.boundedContexts
              .where((bc) => bc.systemIds.contains(svc.id))
              .map((bc) => bc.name)
              .toList();
          if (bcs.length > 1) {
            shared.add(<String, Object?>{
              'canonicalKey': ArchitecturePlanBuilder.serviceKey(svc.id),
              'title': svc.name,
              'sharedInBoundedContexts': bcs,
            });
          }
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'analysis': 'shared_entities',
            'count': shared.length,
            'items': shared.take(limit).toList(),
          },
        );

      case 'orphans':
        final graph = ArchitecturePlanBuilder.build(
          catalog,
          groupingMode: PlanGroupingMode.byDomain,
          filter: const ArchitecturePlanFilter(unlinkedOnly: true),
        );
        final items = <Map<String, Object?>>[
          for (final n in graph.allNodes)
            if (n.isUnlinked && n.canonicalEntityKey != null)
              <String, Object?>{
                'canonicalKey': n.canonicalEntityKey,
                'title': n.title,
                'kind': n.kind.name,
              },
        ];
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'analysis': 'orphans',
            'count': items.length,
            'items': items.take(limit).toList(),
          },
        );

      default:
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Type d’analyse inconnu : « $analysis ».',
        );
    }
  }

  static VibeToolResult _executeApplyArchitecturePlanView({
    required VibeToolCall call,
    required DomainCatalog catalog,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool currentShowEdges,
    required bool currentHideEmptyContainers,
    required String? currentActiveFlowId,
    required PlanAiViewProposal? Function() readLatestProposal,
    required ValueChanged<PlanAiViewProposal> onProposal,
  }) {
    final args = call.arguments;
    final reset = args['reset'] != false;
    final baseFilter = reset ? ArchitecturePlanFilter.empty : currentFilters;

    List<String> strList(String key) {
      final raw = args[key];
      if (raw is! List) return const <String>[];
      return <String>[
        for (final item in raw)
          if (item is String && item.trim().isNotEmpty) item.trim(),
      ];
    }

    Set<T> enumSet<T extends Enum>(String key, List<T> values) {
      final items = strList(key);
      if (items.isEmpty) return <T>{};
      final byFold = <String, T>{
        for (final v in values) _fold(v.name): v,
      };
      return <T>{
        for (final raw in items)
          if (byFold.containsKey(_fold(raw))) byFold[_fold(raw)]!,
      };
    }

    // Résolution des listes d'entités (IDs ou noms)
    Set<String> resolveDomains(List<String> raws) {
      final out = <String>{};
      for (final raw in raws) {
        final f = _fold(raw);
        for (final d in catalog.domains) {
          if (d.id == raw || _fold(d.name) == f || _fold(d.domainCode) == f || _fold(d.name).contains(f)) {
            out.add(d.id);
          }
        }
      }
      return out;
    }

    Set<String> resolveBcs(List<String> raws) {
      final out = <String>{};
      for (final raw in raws) {
        final f = _fold(raw);
        for (final bc in catalog.boundedContexts) {
          if (bc.id == raw || _fold(bc.name) == f || _fold(bc.code) == f || _fold(bc.name).contains(f)) {
            out.add(bc.id);
          }
        }
      }
      return out;
    }

    Set<String> resolveServices(List<String> raws) {
      final out = <String>{};
      for (final raw in raws) {
        final f = _fold(raw);
        for (final s in catalog.microservices) {
          if (s.id == raw || _fold(s.name) == f || _fold(s.serviceCode) == f || _fold(s.name).contains(f)) {
            out.add(s.id);
          }
        }
      }
      return out;
    }

    Set<String> resolveCapabilities(List<String> raws) {
      final out = <String>{};
      for (final raw in raws) {
        final f = _fold(raw);
        for (final c in catalog.enterpriseCapabilities) {
          if (c.id == raw || _fold(c.name) == f || _fold(c.code) == f || _fold(c.name).contains(f)) {
            out.add(c.id);
          }
        }
      }
      return out;
    }

    Set<String> resolveProducts(List<String> raws) {
      final out = <String>{};
      for (final raw in raws) {
        final f = _fold(raw);
        for (final p in catalog.products) {
          if (p.id == raw || _fold(p.name) == f || _fold(p.code) == f || _fold(p.name).contains(f)) {
            out.add(p.id);
          }
        }
      }
      return out;
    }

    Set<String> resolveCanonicalKeys(List<String> raws) {
      final out = <String>{};
      for (final raw in raws) {
        final resolved = resolveCanonicalKey(catalog, raw);
        if (resolved != null) out.add(resolved);
      }
      return out;
    }

    final pivotKeys = args.containsKey('pivots')
        ? resolveCanonicalKeys(strList('pivots'))
        : baseFilter.pivotEntityKeys;
    final pathSrcRaw = args['pathSource'] as String?;
    final pathDstRaw = args['pathTarget'] as String?;
    final pathSrcKey = args.containsKey('pathSource')
        ? (pathSrcRaw != null ? resolveCanonicalKey(catalog, pathSrcRaw) : null)
        : baseFilter.pathSourceEntityKey;
    final pathDstKey = args.containsKey('pathTarget')
        ? (pathDstRaw != null ? resolveCanonicalKey(catalog, pathDstRaw) : null)
        : baseFilter.pathTargetEntityKey;

    final groupingMode = args['groupingMode'] is String
        ? PlanGroupingMode.fromJson(args['groupingMode'])
        : (pivotKeys.any((k) => k.startsWith('app:') || k.startsWith('c4:'))
              ? PlanGroupingMode.byApplication
              : currentGroupingMode);

    final zoomDepth = args['zoomDepth'] != null
        ? PlanZoomDepth.fromJson(args['zoomDepth'])
        : (groupingMode == PlanGroupingMode.byApplication ||
                  pivotKeys.isNotEmpty ||
                  pathSrcKey != null
              ? PlanZoomDepth.l3Applications
              : groupingMode == PlanGroupingMode.byCapabilityApps &&
                    currentZoomDepth.depth < 3
              ? PlanZoomDepth.l3Applications
              : currentZoomDepth);

    final dedupMode = args['deduplicate'] is bool
        ? ((args['deduplicate'] as bool)
              ? PlanDeduplicationMode.uniqueCanonical
              : PlanDeduplicationMode.allowDuplicates)
        : (pivotKeys.isNotEmpty ||
                  pathSrcKey != null ||
                  groupingMode == PlanGroupingMode.byApplication
              ? PlanDeduplicationMode.uniqueCanonical
              : groupingMode == PlanGroupingMode.byCapabilityApps
              ? PlanDeduplicationMode.allowDuplicates
              : baseFilter.deduplicationMode);

    final nextFilter = baseFilter.copyWith(
      searchQuery: args['searchQuery'] is String
          ? (args['searchQuery'] as String)
          : null,
      domainIds: args.containsKey('domains')
          ? resolveDomains(strList('domains'))
          : null,
      excludeDomainIds: args['excludeDomains'] is bool
          ? args['excludeDomains'] as bool
          : null,
      boundedContextIds: args.containsKey('boundedContexts')
          ? resolveBcs(strList('boundedContexts'))
          : null,
      excludeBoundedContextIds: args['excludeBoundedContexts'] is bool
          ? args['excludeBoundedContexts'] as bool
          : null,
      serviceIds: args.containsKey('applications')
          ? resolveServices(strList('applications'))
          : null,
      excludeServiceIds: args['excludeApplications'] is bool
          ? args['excludeApplications'] as bool
          : null,
      capabilityIds: args.containsKey('capabilities')
          ? resolveCapabilities(strList('capabilities'))
          : null,
      excludeCapabilityIds: args['excludeCapabilities'] is bool
          ? args['excludeCapabilities'] as bool
          : null,
      productIds: args.containsKey('products')
          ? resolveProducts(strList('products'))
          : null,
      excludeProductIds: args['excludeProducts'] is bool
          ? args['excludeProducts'] as bool
          : null,
      strategicTypes: args.containsKey('strategicTypes')
          ? enumSet('strategicTypes', CapabilityStrategicType.values)
          : null,
      excludeStrategicTypes: args['excludeStrategicTypes'] is bool
          ? args['excludeStrategicTypes'] as bool
          : null,
      ownerTeams: args.containsKey('ownerTeams')
          ? strList('ownerTeams').toSet()
          : null,
      excludeOwnerTeams: args['excludeOwnerTeams'] is bool
          ? args['excludeOwnerTeams'] as bool
          : null,
      maturities: args.containsKey('maturities')
          ? enumSet('maturities', CapabilityMaturity.values)
          : null,
      excludeMaturities: args['excludeMaturities'] is bool
          ? args['excludeMaturities'] as bool
          : null,
      technologies: args.containsKey('technologies')
          ? strList('technologies').toSet()
          : null,
      excludeTechnologies: args['excludeTechnologies'] is bool
          ? args['excludeTechnologies'] as bool
          : null,
      systemKinds: args.containsKey('systemKinds')
          ? enumSet('systemKinds', DomainSystemKind.values)
          : null,
      excludeSystemKinds: args['excludeSystemKinds'] is bool
          ? args['excludeSystemKinds'] as bool
          : null,
      c4ContainerKinds: args.containsKey('c4ContainerKinds')
          ? enumSet('c4ContainerKinds', C4ContainerKind.values)
          : null,
      excludeC4ContainerKinds: args['excludeC4ContainerKinds'] is bool
          ? args['excludeC4ContainerKinds'] as bool
          : null,
      nodeKinds: args.containsKey('nodeKinds')
          ? enumSet('nodeKinds', PlanNodeKind.values)
          : null,
      excludeNodeKinds: args['excludeNodeKinds'] is bool
          ? args['excludeNodeKinds'] as bool
          : null,
      edgeKinds: args.containsKey('edgeKinds')
          ? enumSet('edgeKinds', PlanEdgeKind.values)
          : null,
      excludeEdgeKinds: args['excludeEdgeKinds'] is bool
          ? args['excludeEdgeKinds'] as bool
          : null,
      dependencyModes: args.containsKey('dependencyModes')
          ? enumSet('dependencyModes', ContextDependencyMode.values)
          : null,
      relationTypes: args.containsKey('relationTypes')
          ? enumSet('relationTypes', DddRelationType.values)
          : null,
      criticalities: args.containsKey('criticalities')
          ? enumSet('criticalities', ContextDependencyCriticality.values)
          : null,
      unlinkedOnly: args['unlinkedOnly'] is bool
          ? args['unlinkedOnly'] as bool
          : null,
      pivotEntityKeys: pivotKeys,
      neighborhoodHops: args['neighborhoodHops'] is num
          ? (args['neighborhoodHops'] as num).round().clamp(0, 3)
          : null,
      neighborhoodDirection: args['neighborhoodDirection'] is String
          ? PlanNeighborhoodDirection.fromJson(args['neighborhoodDirection'])
          : null,
      pathSourceEntityKey: pathSrcKey,
      clearPathSourceEntityKey:
          args.containsKey('pathSource') && pathSrcKey == null,
      pathTargetEntityKey: pathDstKey,
      clearPathTargetEntityKey:
          args.containsKey('pathTarget') && pathDstKey == null,
      pathMaxHops: args['pathMaxHops'] is num
          ? (args['pathMaxHops'] as num).round().clamp(1, 8)
          : null,
      deduplicationMode: dedupMode,
      displayMode: args['displayMode'] is String
          ? PlanFilterDisplayMode.fromJson(args['displayMode'])
          : null,
      includeDirectNeighbors: args['includeDirectNeighbors'] is bool
          ? args['includeDirectNeighbors'] as bool
          : null,
      hideIsolatedNodes: args['hideIsolatedNodes'] is bool
          ? args['hideIsolatedNodes'] as bool
          : null,
      minConnections: args['minConnections'] is num
          ? (args['minConnections'] as num).round().clamp(0, 50)
          : null,
      isolateActiveFlow: args['isolateActiveFlow'] is bool
          ? args['isolateActiveFlow'] as bool
          : null,
      interContainerEdgesOnly: args['interContainerEdgesOnly'] is bool
          ? args['interContainerEdgesOnly'] as bool
          : null,
      edgeRollupLevel: args['edgeRollupLevel'] is String
          ? PlanEdgeRollupLevel.fromJson(args['edgeRollupLevel'])
          : null,
      pinnedEntityKeys: args.containsKey('pinnedEntities')
          ? resolveCanonicalKeys(strList('pinnedEntities'))
          : null,
      hiddenEntityKeys: args.containsKey('hiddenEntities')
          ? resolveCanonicalKeys(strList('hiddenEntities'))
          : null,
    ).sanitizedFor(catalog);

    final showEdges = args['showEdges'] is bool
        ? args['showEdges'] as bool
        : (reset ? true : currentShowEdges);
    final hideEmpty = args['hideEmptyContainers'] is bool
        ? args['hideEmptyContainers'] as bool
        : (reset ? false : currentHideEmptyContainers);

    // Résolution éventuelle d'un parcours (Flow)
    String? resolvedFlowId = reset ? null : currentActiveFlowId;
    final flowArg = (args['activeFlowNameOrId'] as String?)?.trim();
    if (flowArg != null && flowArg.isNotEmpty) {
      final rawGraph = ArchitecturePlanBuilder.build(catalog);
      final fNorm = _fold(flowArg);
      final matchedFlow = rawGraph.flows
          .where(
            (f) =>
                f.id == flowArg ||
                _fold(f.title) == fNorm ||
                _fold(f.title).contains(fNorm),
          )
          .firstOrNull;
      resolvedFlowId = matchedFlow?.id;
    }

    // Simulation réelle immédiate via ArchitecturePlanBuilder
    final simulated = ArchitecturePlanBuilder.build(
      catalog,
      groupingMode: groupingMode,
      filter: nextFilter,
      hideEmptyContainers: hideEmpty,
      activeFlowId: nextFilter.isolateActiveFlow ? resolvedFlowId : null,
    );

    final summaryPoints = _buildSummaryPoints(
      groupingMode: groupingMode,
      zoomDepth: zoomDepth,
      filter: nextFilter,
      showEdges: showEdges,
      hideEmpty: hideEmpty,
      activeFlowId: resolvedFlowId,
    );
    final explanation = (args['explanation'] as String?)?.trim() ?? '';

    final prev = readLatestProposal();
    final proposal = PlanAiViewProposal(
      groupingMode: groupingMode,
      zoomDepth: zoomDepth,
      filter: nextFilter,
      showEdges: showEdges,
      hideEmptyContainers: hideEmpty,
      layoutPlan: reset ? null : prev?.layoutPlan,
      baselineCrossings: reset ? null : prev?.baselineCrossings,
      proposedCrossings: reset ? null : prev?.proposedCrossings,
      activeFlowId: resolvedFlowId,
      explanation: explanation,
      stats: simulated.stats,
      summaryPoints: summaryPoints,
    );
    onProposal(proposal);

    final visibleTitles = <String>{
      for (final n in simulated.allNodes)
        if (n.depth > 0 &&
            !n.isVirtual &&
            (n.kind == PlanNodeKind.application ||
                n.kind == PlanNodeKind.boundedContext ||
                n.kind == PlanNodeKind.actor))
          n.title,
    }.take(30).toList();

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'applied': true,
        'groupingMode': groupingMode.name,
        'zoomDepth': zoomDepth.shortLabel,
        'visibleApplications': simulated.stats.visibleApplications,
        'totalApplications': simulated.stats.totalApplications,
        'visibleBoundedContexts': simulated.stats.visibleBoundedContexts,
        'totalBoundedContexts': simulated.stats.totalBoundedContexts,
        'visibleEdges': simulated.stats.visibleEdges,
        'totalEdges': simulated.stats.totalEdges,
        'visibleNodeTitles': visibleTitles,
        'summaryPoints': summaryPoints,
      },
    );
  }

  /// Boîtes de premier niveau aux dimensions affichées. Au-delà de 250 boîtes
  /// dépliées, le canvas replie des conteneurs : on s'en tient aux cartes.
  /// Les boîtes les moins reliées sont regroupées comme dans le canvas.
  static List<PlanLayoutChildSpec> _displayedSpecs(
    ArchitecturePlanGraph graph, {
    required PlanZoomDepth zoomDepth,
    required ArchitecturePlanFilter filter,
    required PlanLayoutPlan? plan,
  }) {
    final profile = PlanCardProfile.from(
      zoomDepth: zoomDepth,
      focusDepth: graph.root.depth,
      cardSizeMode: filter.cardSizeMode,
      nodeCardSizes:
          plan?.nodeCardSizes ?? const <String, PlanCardSizeMode>{},
    );
    final canExpand = profile.visibleCount(graph.root) <= 250;
    final degree = <String, int>{};
    for (final e in graph.edges) {
      degree[e.sourceNodeId] = (degree[e.sourceNodeId] ?? 0) + 1;
      degree[e.targetNodeId] = (degree[e.targetNodeId] ?? 0) + 1;
    }
    final (:kept, :hidden) = PlanCardProfile.splitByPriority(
      graph.root.children,
      max: PlanCardProfile.defaultMaxDirectChildren,
      score: (n) => degree[n.id] ?? 0,
    );
    final overflow = PlanNode(
      id: '__plan_overflow__${graph.root.id}',
      kind: PlanNodeKind.application,
      title: '+${hidden.length} autres',
      depth: graph.root.depth + 1,
      isVirtual: true,
    );
    return <PlanLayoutChildSpec>[
      for (final child in kept)
        PlanLayoutChildSpec(
          node: child,
          size: canExpand
              ? profile.measureNode(child, graph.edges)
              : profile.leafSizeFor(child),
        ),
      if (hidden.isNotEmpty)
        PlanLayoutChildSpec(node: overflow, size: profile.leafSizeFor(overflow)),
    ];
  }

  /// Compare [plan] à lui-même sans Rails Hubs. Les rails sont jugés nuisibles
  /// au-delà de deux croisements supplémentaires.
  static ({bool isHarmful, Map<String, Object?> summary}) _compareHubRails(
    PlanLayoutMetrics Function(PlanLayoutPlan plan) measure,
    PlanLayoutPlan plan,
  ) {
    final withRails = measure(plan);
    final without = measure(
      plan.copyWith(
        hubRailEntityKeys: const {},
        hubRailSides: const {},
        autoDetectHubRail: false,
      ),
    );
    return (
      isHarmful:
          withRails.cost > without.cost + PlanLayoutMetrics.crossingCost * 2,
      summary: <String, Object?>{
        'crossingsWithRails': withRails.crossings,
        'crossingsWithoutRails': without.crossings,
        'boxOverlapsWithRails': withRails.boxOverlaps,
        'boxOverlapsWithoutRails': without.boxOverlaps,
      },
    );
  }

  /// Mesure la scène que le canvas dessine avec [plan] : décalages manuels,
  /// conteneurs dépliés et liens entre boîtes imbriquées compris.
  static PlanLayoutMetrics _measureScene(
    ArchitecturePlanGraph graph, {
    required PlanZoomDepth zoomDepth,
    required ArchitecturePlanFilter filter,
    required PlanLayoutPlan? plan,
  }) {
    final effective = plan ?? PlanLayoutPlan.empty;
    final profile = PlanCardProfile.from(
      zoomDepth: zoomDepth,
      focusDepth: graph.root.depth,
      cardSizeMode: filter.cardSizeMode,
      nodeCardSizes: effective.nodeCardSizes,
    );
    return PlanSceneBuilder.compute(
      root: graph.root,
      maxDisplayDepth: profile.maxDisplayDepth,
      profile: profile,
      edges: graph.edges,
      layoutPlan: effective,
      maxVisibleNodes: PlanCardProfile.defaultMaxVisibleNodes,
      maxDirectChildren: PlanCardProfile.defaultMaxDirectChildren,
    ).measure(
      graph: graph,
      focusId: graph.root.id,
      plan: effective,
      rollup: filter.edgeRollupLevel,
    );
  }

  static VibeToolResult _executeAuditPlanReadability({
    required VibeToolCall call,
    required DomainCatalog catalog,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool currentHideEmptyContainers,
    required String? currentActiveFlowId,
    required PlanAiViewProposal? Function() readLatestProposal,
    PlanLayoutPlan? currentLayoutPlan,
    ValueChanged<List<PlanAlgorithmBenchmark>>? onBenchmarks,
  }) {
    final prev = readLatestProposal();
    final groupingMode = prev?.groupingMode ?? currentGroupingMode;
    final filter = prev?.filter ?? currentFilters;
    final hideEmpty = prev?.hideEmptyContainers ?? currentHideEmptyContainers;
    final activeFlowId = prev?.activeFlowId ?? currentActiveFlowId;
    final layoutPlan = prev?.layoutPlan ?? currentLayoutPlan;
    final maxNodes = call.arguments['maxNodes'] is num
        ? (call.arguments['maxNodes'] as num).toInt().clamp(5, 80)
        : 40;

    final graph = ArchitecturePlanBuilder.build(
      catalog,
      groupingMode: groupingMode,
      filter: filter,
      hideEmptyContainers: hideEmpty,
      activeFlowId: filter.isolateActiveFlow ? activeFlowId : null,
    );

    final topChildren = graph.root.children;
    final childSpecs = _displayedSpecs(
      graph,
      zoomDepth: prev?.zoomDepth ?? currentZoomDepth,
      filter: filter,
      plan: layoutPlan,
    );
    PlanLayoutMetrics measure(PlanLayoutPlan? plan) => _measureScene(
      graph,
      zoomDepth: prev?.zoomDepth ?? currentZoomDepth,
      filter: filter,
      plan: plan,
    );
    final displayed = measure(layoutPlan);

    final benchmarks = ArchitecturePlanAutoLayout.benchmarkAlgorithms(
      children: childSpecs,
      edges: graph.edges,
      basePlan: layoutPlan ?? PlanLayoutPlan.empty,
      measureScene: measure,
      hasPivotScope: filter.hasPivotScope,
    );
    onBenchmarks?.call(benchmarks);
    final bestBench = benchmarks.isNotEmpty ? benchmarks.first : null;

    // Degrés par boîte de premier niveau
    final nodeToTop = <String, PlanNode>{};
    void indexTop(PlanNode n, PlanNode top) {
      nodeToTop[n.id] = top;
      for (final c in n.children) {
        indexTop(c, top);
      }
    }

    for (final child in topChildren) {
      indexTop(child, child);
    }

    final inTargets = <String, Set<String>>{};
    final outTargets = <String, Set<String>>{};
    for (final e in graph.edges) {
      final src = nodeToTop[e.sourceNodeId];
      final dst = nodeToTop[e.targetNodeId];
      if (src == null || dst == null || src.id == dst.id) continue;
      outTargets.putIfAbsent(src.id, () => <String>{}).add(dst.title);
      inTargets.putIfAbsent(dst.id, () => <String>{}).add(src.title);
    }

    final nodesInfo = <Map<String, Object?>>[];
    final hubCandidates = <Map<String, Object?>>[];
    for (final child in topChildren) {
      final inc = inTargets[child.id] ?? const <String>{};
      final out = outTargets[child.id] ?? const <String>{};
      final total = inc.length + out.length;
      final row = <String, Object?>{
        'canonicalKey': child.canonicalEntityKey ?? child.id,
        'title': child.title,
        'kind': child.kind.name,
        if (child.systemKind != null) 'systemKind': child.systemKind!.name,
        'incomingCount': inc.length,
        'outgoingCount': out.length,
        'totalConnections': total,
        if (out.isNotEmpty) 'calls': out.take(8).toList(),
      };
      nodesInfo.add(row);
      if (total >= 4) {
        hubCandidates.add(row);
      }
    }
    hubCandidates.sort(
      (a, b) => (b['totalConnections'] as int).compareTo(
        a['totalConnections'] as int,
      ),
    );
    final usedSides = <String>{};
    final recommendedHubRails = <Map<String, Object?>>[];
    for (final cand in hubCandidates.take(4)) {
      final inc = cand['incomingCount'] as int;
      final out = cand['outgoingCount'] as int;
      final String recSide;
      if (out >= 3 && out >= inc * 2 && !usedSides.contains('left')) {
        recSide = 'left';
      } else if (inc >= 3 && inc >= out * 2 && !usedSides.contains('right')) {
        recSide = 'right';
      } else if (!usedSides.contains('bottom')) {
        recSide = 'bottom';
      } else if (!usedSides.contains('top')) {
        recSide = 'top';
      } else {
        recSide = 'bottom';
      }
      usedSides.add(recSide);
      recommendedHubRails.add(<String, Object?>{
        ...cand,
        'recommendedSide': recSide,
      });
    }

    // Un rail allonge et croise souvent plus de liens qu'il n'en range : il
    // n'est recommandé que s'il améliore réellement la meilleure disposition
    Map<String, Object?>? hubRailsImpact;
    if (recommendedHubRails.isNotEmpty) {
      final railFree = (layoutPlan ?? PlanLayoutPlan.empty)
          .withoutManualAdjustments()
          .copyWith(
            algorithm: bestBench?.algorithm,
            hubRailEntityKeys: const {},
            hubRailSides: const {},
            autoDetectHubRail: false,
          );
      final impact = _compareHubRails(
        measure,
        railFree.copyWith(
          hubRailSides: {
            for (final r in recommendedHubRails)
              r['canonicalKey']! as String: PlanHubRailSide.tryFromJson(
                r['recommendedSide'],
              )!,
          },
        ),
      );
      hubRailsImpact = impact.summary;
      if (impact.isHarmful) recommendedHubRails.clear();
    }

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'groupingMode': groupingMode.name,
        'topNodeCount': topChildren.length,
        'displayedBoxCount': math.min(
          topChildren.length,
          PlanCardProfile.defaultMaxDirectChildren,
        ),
        'hiddenBoxCount': math.max(
          0,
          topChildren.length - PlanCardProfile.defaultMaxDirectChildren,
        ),
        'hubRailsImpact': ?hubRailsImpact,
        'edgeCount': graph.edges.length,
        'crossingCount': displayed.crossings,
        'boxOverlapCount': displayed.boxOverlaps,
        'crossingPairs': displayed.crossingPairs,
        'boxOverlapDetails': displayed.boxOverlapDetails,
        'currentAlgorithm':
            (layoutPlan?.algorithm ?? PlanLayoutAlgorithm.elkTala).name,
        'manuallyMovedBoxCount': layoutPlan?.manualOffsets.length ?? 0,
        'recommendedAlgorithm':
            bestBench?.algorithm.name ?? PlanLayoutAlgorithm.elkTala.name,
        'recommendedAlgorithmLabel':
            bestBench?.algorithm.label ?? PlanLayoutAlgorithm.elkTala.label,
        'algorithmBenchmarks': [for (final b in benchmarks) b.toJson()],
        'recommendedOrientation': 'leftToRight',
        'recommendedEdgeCurveStyle': 'orthogonal',
        'recommendEdgeLabelsOnHoverOnly': graph.edges.length > 10,
        'recommendedHubRails': recommendedHubRails,
        'nodes': nodesInfo.take(maxNodes).toList(),
      },
    );
  }

  static VibeToolResult _executeAskLayoutQuestions({
    required VibeToolCall call,
    required int maxQuestions,
    void Function(String message, VibeAskUserRequest request)? onAskUser,
  }) {
    final args = call.arguments;
    final intro = (args['message'] as String?)?.trim() ?? '';
    final rawQuestions = args['questions'];
    final normalized = <Map<String, Object?>>[];
    if (rawQuestions is List) {
      for (final item in rawQuestions) {
        if (item is! Map) continue;
        final m = Map<String, Object?>.from(item);
        if (!m.containsKey('default')) {
          if (m['defaultOptions'] is List) {
            m['default'] = m['defaultOptions'];
          } else if (m['defaultBool'] is bool) {
            m['default'] = m['defaultBool'];
          } else if (m['defaultOption'] != null) {
            m['default'] = m['defaultOption'];
          }
        }
        normalized.add(m);
      }
    }
    final parsed = VibeAskUserRequest.tryFromJson(normalized)?.truncate(
      maxQuestions.clamp(1, VibeAskUserRequest.maxQuestions),
    );
    if (parsed == null || parsed.questions.isEmpty) {
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        isError: true,
        data: const <String, Object?>{
          'error': 'Aucune question valide fournie dans `questions`.',
        },
      );
    }
    onAskUser?.call(intro, parsed);
    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'asked': true,
        'questionCount': parsed.questions.length,
      },
    );
  }

  static VibeToolResult _executeProposePlanLayout({
    required VibeToolCall call,
    required DomainCatalog catalog,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool currentShowEdges,
    required bool currentHideEmptyContainers,
    required String? currentActiveFlowId,
    required PlanAiViewProposal? Function() readLatestProposal,
    required ValueChanged<PlanAiViewProposal> onProposal,
    PlanLayoutPlan? currentLayoutPlan,
  }) {
    final args = call.arguments;
    final prev = readLatestProposal();
    final groupingMode = prev?.groupingMode ?? currentGroupingMode;
    final zoomDepth = prev?.zoomDepth ?? currentZoomDepth;
    final filter = prev?.filter ?? currentFilters;
    final showEdges = prev?.showEdges ?? currentShowEdges;
    final hideEmpty = prev?.hideEmptyContainers ?? currentHideEmptyContainers;
    final activeFlowId = prev?.activeFlowId ?? currentActiveFlowId;

    final simulated = ArchitecturePlanBuilder.build(
      catalog,
      groupingMode: groupingMode,
      filter: filter,
      hideEmptyContainers: hideEmpty,
      activeFlowId: filter.isolateActiveFlow ? activeFlowId : null,
    );

    if (args['resetLayout'] == true) {
      final cleared = PlanAiViewProposal(
        groupingMode: groupingMode,
        zoomDepth: zoomDepth,
        filter: filter,
        showEdges: showEdges,
        hideEmptyContainers: hideEmpty,
        layoutPlan: PlanLayoutPlan.empty,
        activeFlowId: activeFlowId,
        explanation: (args['explanation'] as String?)?.trim() ??
            'Mise en page réinitialisée sur le placement automatique.',
        stats: simulated.stats,
        summaryPoints: [
          ...?prev?.summaryPoints,
          'Mise en page réinitialisée',
        ],
      );
      onProposal(cleared);
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: const <String, Object?>{
          'applied': true,
          'reset': true,
          'laneCount': 0,
          'baselineCrossings': 0,
          'proposedCrossings': 0,
        },
      );
    }

    final orientation = PlanLayoutOrientation.fromJson(args['orientation']);
    final lanes = <PlanLayoutLane>[];
    final rawLanes = args['lanes'];
    if (rawLanes is List) {
      for (final item in rawLanes) {
        if (item is! Map) continue;
        final title = (item['title'] as String?)?.trim() ?? '';
        final rawEntities = item['entities'];
        final keys = <String>[];
        if (rawEntities is List) {
          for (final rawE in rawEntities) {
            if (rawE is! String) continue;
            final resolved = resolveCanonicalKey(catalog, rawE);
            if (resolved != null && !keys.contains(resolved)) {
              keys.add(resolved);
            }
          }
        }
        if (keys.isNotEmpty) {
          lanes.add(PlanLayoutLane(title: title, entityKeys: keys));
        }
      }
    }

    final nodeCardSizes = <String, PlanCardSizeMode>{};
    final rawSizes = args['cardSizes'];
    if (rawSizes is List) {
      for (final item in rawSizes) {
        if (item is! Map) continue;
        final entityRaw = item['entity'];
        if (entityRaw is! String) continue;
        final resolved = resolveCanonicalKey(catalog, entityRaw);
        if (resolved != null) {
          nodeCardSizes[resolved] = PlanCardSizeMode.fromJson(item['size']);
        }
      }
    } else if (rawSizes is Map) {
      for (final entry in rawSizes.entries) {
        if (entry.key is! String) continue;
        final resolved = resolveCanonicalKey(catalog, entry.key as String);
        if (resolved != null) {
          nodeCardSizes[resolved] = PlanCardSizeMode.fromJson(entry.value);
        }
      }
    }

    final hubRailKeys = <String>{};
    final hubRailSides = <String, PlanHubRailSide>{};
    final rawHubs = args['hubRails'];
    if (rawHubs is List) {
      for (final rawH in rawHubs) {
        if (rawH is! String) continue;
        final resolved = resolveCanonicalKey(catalog, rawH);
        if (resolved != null) hubRailKeys.add(resolved);
      }
    }
    final rawHubPlacements = args['hubRailPlacements'];
    if (rawHubPlacements is List) {
      for (final item in rawHubPlacements) {
        if (item is! Map) continue;
        final entityRaw = item['entity'];
        if (entityRaw is! String) continue;
        final resolved = resolveCanonicalKey(catalog, entityRaw);
        final side = PlanHubRailSide.tryFromJson(item['side']);
        if (resolved != null) {
          hubRailKeys.add(resolved);
          if (side != null) {
            hubRailSides[resolved] = side;
          }
        }
      }
    }
    final radialCenters = <String>{};
    final rawRadial = args['radialCenters'];
    if (rawRadial is List) {
      for (final rawR in rawRadial) {
        if (rawR is! String) continue;
        final resolved = resolveCanonicalKey(catalog, rawR);
        if (resolved != null) radialCenters.add(resolved);
      }
    }

    final rawAlgo = (args['algorithm'] as String?)?.trim();
    final isAutoBest =
        rawAlgo != null && rawAlgo.toLowerCase() == 'autobest';
    var chosenAlgorithm = rawAlgo != null && !isAutoBest
        ? PlanLayoutAlgorithm.fromJson(rawAlgo)
        : (prev?.layoutPlan?.algorithm ??
              currentLayoutPlan?.algorithm ??
              PlanLayoutAlgorithm.elkTala);

    var autoDetectHubRail = args['autoDetectHubRail'] == true;
    final trunkBundling = args['trunkBundling'] != false;
    // Sur un graphe dense (> 12 liens), active par défaut le mode Épuré (pastilles au survol)
    // sauf demande contraire explicite.
    final edgeLabelsOnHoverOnly = args['edgeLabelsOnHoverOnly'] is bool
        ? args['edgeLabelsOnHoverOnly'] as bool
        : simulated.edges.length > 12;

    final spacing = (args['spacing'] as String?)?.trim();
    final (double? colGap, double? rowGap) = switch (spacing) {
      'compact' => (24.0, 56.0),
      'airy' => (52.0, 96.0),
      _ => (null, null),
    };
    final avoidBoxCrossings = args['avoidBoxCrossings'] != false;
    final polishSwaps = args['polishAdjacentSwaps'] != false;

    // Mesure exacte des croisements avant (baseline) vs après (layout IA)
    final childSpecs = _displayedSpecs(
      simulated,
      zoomDepth: zoomDepth,
      filter: filter,
      plan: PlanLayoutPlan(nodeCardSizes: nodeCardSizes),
    );
    PlanEdgeCurveStyle curveStyleFor(PlanLayoutAlgorithm algorithm) =>
        args['edgeCurveStyle'] is String
        ? PlanEdgeCurveStyle.fromJson(args['edgeCurveStyle'])
        : switch (algorithm) {
            PlanLayoutAlgorithm.radial || PlanLayoutAlgorithm.forceOrganic =>
              (hubRailKeys.isNotEmpty || autoDetectHubRail)
                  ? PlanEdgeCurveStyle.orthogonal
                  : PlanEdgeCurveStyle.cubic,
            PlanLayoutAlgorithm.elkTala ||
            PlanLayoutAlgorithm.bentoPos ||
            PlanLayoutAlgorithm.orthogonalPlanar =>
              PlanEdgeCurveStyle.orthogonal,
          };

    PlanLayoutMetrics measure(PlanLayoutPlan? plan) => _measureScene(
      simulated,
      zoomDepth: zoomDepth,
      filter: filter,
      plan: plan,
    );

    if (isAutoBest) {
      final bench = ArchitecturePlanAutoLayout.benchmarkAlgorithms(
        children: childSpecs,
        edges: simulated.edges,
        basePlan: PlanLayoutPlan(
          orientation: orientation,
          lanes: lanes,
          hubRailEntityKeys: hubRailKeys,
          hubRailSides: hubRailSides,
          radialCenterEntityKeys: radialCenters,
          autoDetectHubRail: autoDetectHubRail,
          trunkBundling: trunkBundling,
          colGap: colGap,
          rowGap: rowGap,
          avoidBoxCrossings: avoidBoxCrossings,
        ),
        hasPivotScope: filter.hasPivotScope,
        curveStyleFor: curveStyleFor,
        measureScene: measure,
      );
      if (bench.isNotEmpty) {
        chosenAlgorithm = bench.first.algorithm;
        autoDetectHubRail = bench.first.autoDetectHubRail;
      }
    }

    // Sans demande explicite de l'utilisateur, des rails nuisibles sont retirés
    Map<String, Object?>? droppedHubRails;
    if (args['keepHubRails'] != true &&
        (hubRailKeys.isNotEmpty || autoDetectHubRail)) {
      final impact = _compareHubRails(
        measure,
        PlanLayoutPlan(
          algorithm: chosenAlgorithm,
          orientation: orientation,
          lanes: lanes,
          hubRailEntityKeys: hubRailKeys,
          hubRailSides: hubRailSides,
          radialCenterEntityKeys: radialCenters,
          autoDetectHubRail: autoDetectHubRail,
          edgeCurveStyle: curveStyleFor(chosenAlgorithm),
          colGap: colGap,
          rowGap: rowGap,
        ),
      );
      if (impact.isHarmful) {
        droppedHubRails = impact.summary;
        hubRailKeys.clear();
        hubRailSides.clear();
        autoDetectHubRail = false;
      }
    }

    // Style de courbe adapté par défaut à l'algorithme choisi
    final edgeCurveStyle = curveStyleFor(chosenAlgorithm);

    final plan = PlanLayoutPlan(
      algorithm: chosenAlgorithm,
      orientation: orientation,
      lanes: lanes,
      nodeCardSizes: nodeCardSizes,
      hubRailEntityKeys: hubRailKeys,
      hubRailSides: hubRailSides,
      radialCenterEntityKeys: radialCenters,
      autoDetectHubRail: autoDetectHubRail,
      trunkBundling: trunkBundling,
      edgeLabelsOnHoverOnly: edgeLabelsOnHoverOnly,
      edgeCurveStyle: edgeCurveStyle,
      colGap: colGap,
      rowGap: rowGap,
      avoidBoxCrossings: avoidBoxCrossings,
    );

    final baseline = measure(prev?.layoutPlan ?? currentLayoutPlan);
    final proposed = ArchitecturePlanAutoLayout.layoutWithPlan(
      children: childSpecs,
      edges: simulated.edges,
      plan: plan,
      padLeft: 16.0,
      headerHeight: 56.0,
      polishAdjacentSwaps: polishSwaps,
    );

    final drawn = measure(plan);
    final before = baseline.crossings;
    final after = drawn.crossings;
    final beforeOverlaps = baseline.boxOverlaps;
    final afterOverlaps = drawn.boxOverlaps;
    final reductionPct = before > 0
        ? (((before - after) / before) * 100).round()
        : 0;
    final explanation = (args['explanation'] as String?)?.trim() ?? '';

    final baseSummary = prev?.summaryPoints ??
        _buildSummaryPoints(
          groupingMode: groupingMode,
          zoomDepth: zoomDepth,
          filter: filter,
          showEdges: showEdges,
          hideEmpty: hideEmpty,
          activeFlowId: activeFlowId,
        );
    final algoSummaryLabel = chosenAlgorithm == PlanLayoutAlgorithm.elkTala
        ? 'Layout IA ELK (${orientation.label}${lanes.isNotEmpty ? ' · ${lanes.length} couloirs' : ''})'
        : 'Layout IA ${chosenAlgorithm.label}${lanes.isNotEmpty ? ' · ${lanes.length} groupes' : ''}';
    final updatedSummary = <String>[
      ...baseSummary,
      algoSummaryLabel,
      if (proposed.hubRailNodeIds.isNotEmpty)
        '${proposed.hubRailNodeIds.length} Rail(s) Hub',
      if (trunkBundling && edgeCurveStyle == PlanEdgeCurveStyle.orthogonal)
        'Canaux & Peigne 90°',
      if (edgeLabelsOnHoverOnly) 'Pastilles au survol',
      if (before > 0 || after > 0) '$before → $after croisement(s)',
      if (beforeOverlaps > 0 || afterOverlaps > 0)
        '$beforeOverlaps → $afterOverlaps survol(s) de bloc',
      if (nodeCardSizes.isNotEmpty)
        '${nodeCardSizes.length} taille(s) adaptée(s)',
    ];

    onProposal(
      PlanAiViewProposal(
        groupingMode: groupingMode,
        zoomDepth: zoomDepth,
        filter: filter,
        showEdges: showEdges,
        hideEmptyContainers: hideEmpty,
        layoutPlan: plan,
        baselineCrossings: before,
        proposedCrossings: after,
        activeFlowId: activeFlowId,
        explanation: explanation.isNotEmpty
            ? explanation
            : (prev?.explanation ?? ''),
        stats: simulated.stats,
        summaryPoints: updatedSummary,
      ),
    );

    return VibeToolResult(
      callId: call.id,
      name: call.name,
      data: <String, Object?>{
        'applied': true,
        'algorithm': chosenAlgorithm.name,
        'algorithmLabel': chosenAlgorithm.label,
        'orientation': orientation.name,
        'edgeCurveStyle': edgeCurveStyle.name,
        'laneCount': lanes.length,
        'hubRailCount': proposed.hubRailNodeIds.length,
        'droppedHubRails': ?droppedHubRails,
        'hubRailSides': <String, String>{
          for (final e in proposed.hubRailSidesByNodeId.entries)
            e.key: e.value.name,
        },
        'dummyCorridorCount': proposed.dummyWaypointsByPair.length ~/ 2,
        'trunkBundling': trunkBundling,
        'edgeLabelsOnHoverOnly': edgeLabelsOnHoverOnly,
        'sizedNodeCount': nodeCardSizes.length,
        'baselineCrossings': before,
        'proposedCrossings': after,
        'baselineBoxOverlaps': beforeOverlaps,
        'proposedBoxOverlaps': afterOverlaps,
        'reductionPercent': reductionPct,
        'totalEdgeLength': drawn.totalLength.round(),
        'crossingPairs': drawn.crossingPairs,
        'boxOverlapDetails': drawn.boxOverlapDetails,
      },
    );
  }

  static List<String> _buildSummaryPoints({
    required PlanGroupingMode groupingMode,
    required PlanZoomDepth zoomDepth,
    required ArchitecturePlanFilter filter,
    required bool showEdges,
    required bool hideEmpty,
    required String? activeFlowId,
  }) {
    final pts = <String>[
      '${groupingMode.label} · ${zoomDepth.shortLabel}',
    ];
    if (filter.deduplicationMode == PlanDeduplicationMode.uniqueCanonical) {
      pts.add('Sans doublon');
    }
    if (filter.hasPivotScope) {
      pts.add(
        'Centré (${filter.pivotEntityKeys.length}) · ±${filter.neighborhoodHops} saut${filter.neighborhoodHops > 1 ? 's' : ''} (${filter.neighborhoodDirection.shortSymbol})',
      );
    }
    if (filter.hasPathScope) {
      pts.add('Chemin A → B (max ${filter.pathMaxHops})');
    }
    if (filter.displayMode == PlanFilterDisplayMode.highlight) {
      pts.add('Mode Surligner');
    }
    if (filter.includeDirectNeighbors) pts.add('+ Voisins directs');
    if (filter.hideIsolatedNodes) pts.add('Sans isolées');
    if (filter.minConnections > 0) pts.add('Hubs ≥ ${filter.minConnections}');
    if (filter.unlinkedOnly) pts.add('Non rattachés');
    if (filter.strategicTypes.isNotEmpty) {
      pts.add(
        '${filter.excludeStrategicTypes ? 'Sauf ' : ''}${filter.strategicTypes.map((s) => s.label).join(', ')}',
      );
    }
    if (filter.systemKinds.isNotEmpty) {
      pts.add(
        '${filter.excludeSystemKinds ? 'Sauf ' : ''}${filter.systemKinds.map((k) => k.shortLabel).join(', ')}',
      );
    }
    if (filter.c4ContainerKinds.isNotEmpty) {
      pts.add(
        '${filter.excludeC4ContainerKinds ? 'Sauf C4 ' : 'C4 '}${filter.c4ContainerKinds.map((k) => k.shortLabel).join(', ')}',
      );
    }
    if (filter.dependencyModes.isNotEmpty) {
      pts.add(filter.dependencyModes.map((m) => m.shortLabel).join(', '));
    }
    if (filter.criticalities.isNotEmpty) {
      pts.add(
        'Criticité ${filter.criticalities.map((c) => c.label).join(', ')}',
      );
    }
    if (filter.edgeKinds.isNotEmpty) {
      pts.add(
        '${filter.excludeEdgeKinds ? 'Sauf flux ' : 'Flux '}${filter.edgeKinds.map((k) => k.label).join(', ')}',
      );
    }
    if (activeFlowId != null) {
      pts.add(filter.isolateActiveFlow ? 'Parcours isolé' : 'Parcours actif');
    }
    if (!showEdges) pts.add('Sans flux');
    if (hideEmpty) pts.add('Sans vides');
    return pts;
  }
}

/// Orchestrateur LLM + Tools de la Vue IA du « Plan interactif du SI ».
abstract final class ArchitecturePlanAiAgent {
  /// Nombre maximal de rounds de tool-calling par tour utilisateur.
  static const int maxToolRounds = 5;

  /// Instruction système de l'architecte IA pilotant le Plan interactif du SI.
  static const String systemInstruction = r'''
Tu es l’**Architecte IA du Plan interactif du SI** intégré à SuperSpecForge.

Ta mission : comprendre la demande en langage naturel de l’utilisateur (objectif de lecture, impact d’une panne, migration, couplage, parcours d’une donnée, périmètre d’une équipe, vue sans doublon autour d’une app, exclusions « sauf… », mise en page optimale), **explorer factuellement** le catalogue avec tes outils, dialoguer si le questionnement est actif, puis **composer la meilleure vue et mise en page du graphe**.

CATALOGUE DES 5 ALGORITHMES DE MISE EN PAGE (`propose_plan_layout.algorithm`) :
- `elkTala` (**ELK + TALA**) : couloirs métier orientés (`lanes`), sous-grilles équilibrées, Dummy Nodes et Rails Hubs 4 bords → idéal flux séquentiels Amont → Aval et chaînes de valeur.
- `radial` (**Radial / Concentrique**) : pivot(s) ou cœur SI au centre (`radialCenters`) et voisins sur anneaux concentriques ordonnés → idéal centrage autour d’une app/hub et analyse d’impact.
- `forceOrganic` (**Organique / Force-Directed**) : clusters naturels par ressorts + répulsion sans chevauchement → idéal graphes très maillés / cycliques sans sens gauche→droite.
- `bentoPos` (**Bento / POS 16:9**) : tuiles compactes nommées par affinité au ratio 16:9 → idéal présentation COMEX, Capability Map et inventaire global.
- `orthogonalPlanar` (**Grille Planaire Manhattan**) : grille 2D libre minimisant la distance de Manhattan et les coudes à 90° → idéal schémas techniques denses.
- `autoBest` : teste automatiquement les 5 algorithmes et retient le meilleur score mesuré.

WORKFLOW OBLIGATOIRE :
1. Commence TOUJOURS par appeler `audit_plan_readability` pour obtenir les boîtes visibles, les croisements/survols de la vue affichée (`currentAlgorithm`, décalages manuels compris : `manuallyMovedBoxCount`), les `recommendedHubRails` et le benchmark réel des 5 algorithmes (`algorithmBenchmarks`, `recommendedAlgorithm` ; mesuré sans décalage manuel, `autoDetectHubRail` indique si les Rails Hubs automatiques sont inclus).
2. Si l’outil `ask_layout_questions` est disponible et pertinent (mode questionnement actif et l’utilisateur n’a pas déjà tout tranché) :
   - Appelle `ask_layout_questions` APRÈS `audit_plan_readability` en citant les vrais chiffres/hubs trouvés dans `message`, et propose des questions courtes avec la meilleure option pré-sélectionnée (`defaultOption` / `defaultOptions`) : choix d’algorithme parmi ceux benchmarkés, traitement des vrais hubs détectés (Rails Haut/Bas/Gauche/Droite, garder en boîte ou masquer), objectif/filtrage éventuel et style de liens.
   - N’appelle PAS `propose_plan_layout` dans le même tour que `ask_layout_questions` : attends la validation du questionnaire.
3. Pour une génération directe (ou après réception des réponses au questionnaire) :
   - Appelle `apply_architecture_plan_view` si le périmètre/filtres doivent changer, puis `propose_plan_layout` avec l’`algorithm` optimal :
     - N’utilise **`hubRailPlacements`** que si `recommendedHubRails` n’est pas vide ou si l’utilisateur le demande (`keepHubRails: true`) : un rail ajoute souvent plus de croisements qu’il n’en évite (`hubRailsImpact`). Ne propose pas de question sur les rails quand `recommendedHubRails` est vide. Si `droppedHubRails` est renvoyé, dis que les rails ont été écartés, chiffres à l’appui.
     - Annonce `displayedBoxCount` boîtes affichées, et `hiddenBoxCount` regroupées dans « +N autres » le cas échéant.
     - Fournis des `lanes` métier propres pour `elkTala` ou `bentoPos`, ou `radialCenters` pour `radial`.
     - Active `edgeLabelsOnHoverOnly: true` dès qu’il y a > 10 liens.
4. Conclus par une réponse JSON valide (sans Markdown englobant) en français :
{
  "message": "Synthèse claire et actionnable (3–6 lignes) expliquant ce que montre la vue préparée, l’algorithme choisi et le gain de lisibilité mesuré."
}
''';

  /// Construit le prompt contextualisé d'un tour utilisateur.
  static String buildTurnPrompt({
    required DomainCatalog catalog,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool showEdges,
    required bool hideEmptyContainers,
    required String userPrompt,
    String? activeFlowId,
    PlanLayoutPlan? currentLayoutPlan,
    VibeQuestioningLevel questioningLevel = VibeQuestioningLevel.none,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
    List<({String role, String text})> history = const [],
  }) {
    final buf = StringBuffer()
      ..writeln('CATALOGUE SI DISPONIBLE :')
      ..writeln(
        '- ${catalog.domains.length} domaine(s), ${catalog.boundedContexts.length} Bounded Context(s), '
        '${catalog.microservices.length} application(s), ${catalog.enterpriseCapabilities.length} capability(ies), '
        '${catalog.products.length} produit(s), ${catalog.c4Architecture.actors.length} acteur(s) C4, '
        '${catalog.contextMapRelations.length} relation(s) DDD, ${catalog.contextDependencies.length} dépendance(s), '
        '${catalog.c4Architecture.relations.length} flux C4.',
      )
      ..writeln(
        'ÉTAT ACTUEL DE LA VUE : mode=${currentGroupingMode.name}, '
        'zoom=${currentZoomDepth.shortLabel}, showEdges=$showEdges, '
        'hideEmpty=$hideEmptyContainers, activeFlow=$activeFlowId'
        '${currentLayoutPlan != null ? ', algorithm=${currentLayoutPlan.algorithm.name}, curve=${currentLayoutPlan.edgeCurveStyle.name}' : ''}',
      );
    final filterJson = currentFilters.toJson();
    if (filterJson.isNotEmpty) {
      buf.writeln('FILTRES ACTIFS : ${jsonEncode(filterJson)}');
    }
    if (currentLayoutPlan != null && currentLayoutPlan.isNotEmpty) {
      buf.writeln('LAYOUT ACTIF : ${jsonEncode(currentLayoutPlan.toJson())}');
    }

    // Aperçu compact des domaines & applications (jusqu'à 30) pour limiter les aller-retours
    if (catalog.domains.isNotEmpty) {
      final doms = catalog.domains.take(20).map((d) => d.name).join(', ');
      buf.writeln('Domaines : $doms');
    }
    if (catalog.microservices.isNotEmpty) {
      final apps = catalog.microservices.take(30).map((s) => s.name).join(', ');
      buf.writeln(
        'Applications (aperçu) : $apps'
        '${catalog.microservices.length > 30 ? ' (+${catalog.microservices.length - 30} autres via find_plan_entities)' : ''}',
      );
    }

    if (history.isNotEmpty) {
      buf.writeln('\nHISTORIQUE RÉCENT :');
      for (final turn in history.take(8)) {
        buf.writeln('- ${turn.role}: ${turn.text}');
      }
    }

    if (forceFollowUpQuestions) {
      buf.writeln(
        '\nCONSIGNE DE QUESTIONNEMENT : L’utilisateur demande explicitement « + de questions » '
        '(2 à ${VibeQuestioningLevel.followUpMaxQuestions} questions complémentaires non redondantes). '
        'Audite la vue si nécessaire puis appelle OBLIGATOIREMENT `ask_layout_questions` avec des valeurs par défaut recommandées.',
      );
    } else if (afterAskUserReply) {
      buf.writeln(
        '\nCONSIGNE DE QUESTIONNEMENT : Réponses utilisateur reçues — NE POSE PLUS DE QUESTIONS. '
        'Applique directement les choix validés avec `apply_architecture_plan_view` (si périmètre modifié) et `propose_plan_layout`.',
      );
    } else if (questioningLevel != VibeQuestioningLevel.none) {
      buf.writeln(
        '\nCONSIGNE DE QUESTIONNEMENT (${questioningLevel.label}, max ${questioningLevel.maxQuestions} questions) : '
        'Commence par `audit_plan_readability` pour connaître le benchmark des 5 algorithmes et les vrais hubs, '
        'puis appelle `ask_layout_questions` (1 à ${questioningLevel.maxQuestions} questions ciblées avec recommandations par défaut) '
        'avant d’appliquer un nouveau layout — sauf si l’utilisateur pose une pure question d’explication ou demande explicitement d’appliquer sans question.',
      );
    }

    buf
      ..writeln('\nDEMANDE UTILISATEUR :')
      ..writeln(userPrompt.trim());
    return buf.toString();
  }

  /// Exécute un tour complet multi-rounds LLM + Tools sur [aiService].
  static Future<PlanAiLensTurnResult> runTurn({
    required SpecAiService aiService,
    required DomainCatalog catalog,
    required PlanGroupingMode currentGroupingMode,
    required PlanZoomDepth currentZoomDepth,
    required ArchitecturePlanFilter currentFilters,
    required bool showEdges,
    required bool hideEmptyContainers,
    required String userPrompt,
    String? activeFlowId,
    PlanLayoutPlan? currentLayoutPlan,
    ArchitecturePlanViewSnapshot? liveSnapshot,
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    VibeQuestioningLevel questioningLevel = VibeQuestioningLevel.none,
    bool afterAskUserReply = false,
    bool forceFollowUpQuestions = false,
    List<({String role, String text})> history = const [],
    void Function(String status, List<VibeToolTrace> traces)? onProgress,
  }) async {
    PlanAiViewProposal? latestProposal;
    VibeAskUserRequest? pendingAskUser;
    var pendingAskMessage = '';
    var latestBenchmarks = const <PlanAlgorithmBenchmark>[];
    final toolTraces = <VibeToolTrace>[];

    final allowAskUser =
        forceFollowUpQuestions ||
        (!afterAskUserReply && questioningLevel != VibeQuestioningLevel.none);
    final maxAskQ = forceFollowUpQuestions
        ? VibeQuestioningLevel.followUpMaxQuestions
        : (questioningLevel.maxQuestions > 0
              ? questioningLevel.maxQuestions
              : 4);

    final registry = ArchitecturePlanAiTools.buildRegistry(
      catalog: catalog,
      currentGroupingMode: currentGroupingMode,
      currentZoomDepth: currentZoomDepth,
      currentFilters: currentFilters,
      currentShowEdges: showEdges,
      currentHideEmptyContainers: hideEmptyContainers,
      currentActiveFlowId: activeFlowId,
      currentLayoutPlan: currentLayoutPlan,
      liveSnapshot: liveSnapshot,
      maxAskQuestions: maxAskQ,
      readLatestProposal: () => latestProposal,
      onProposal: (p) => latestProposal = p,
      onBenchmarks: (b) => latestBenchmarks = b,
      onAskUser: (msg, req) {
        pendingAskMessage = msg;
        pendingAskUser = req;
      },
    );

    final basePrompt = buildTurnPrompt(
      catalog: catalog,
      currentGroupingMode: currentGroupingMode,
      currentZoomDepth: currentZoomDepth,
      currentFilters: currentFilters,
      showEdges: showEdges,
      hideEmptyContainers: hideEmptyContainers,
      activeFlowId: activeFlowId,
      currentLayoutPlan: currentLayoutPlan,
      questioningLevel: questioningLevel,
      afterAskUserReply: afterAskUserReply,
      forceFollowUpQuestions: forceFollowUpQuestions,
      userPrompt: userPrompt,
      history: history,
    );

    final conversationContents = <Map<String, Object?>>[
      <String, Object?>{
        'role': 'user',
        'parts': <Map<String, Object?>>[
          <String, Object?>{'text': basePrompt},
        ],
      },
    ];

    var roundPrompt = basePrompt;
    final parser = SpecStreamParser();
    final filteredDeclarations = allowAskUser
        ? ArchitecturePlanAiTools.declarations
        : ArchitecturePlanAiTools.declarations
              .where((d) => d.name != 'ask_layout_questions')
              .toList(growable: false);

    try {
      for (var round = 0; round < maxToolRounds; round++) {
        final allowTools = round < maxToolRounds - 1;
        final activeTools = allowTools
            ? filteredDeclarations
            : const <VibeToolDeclaration>[];

        onProgress?.call(
          round == 0
              ? 'Analyse de la demande par l’IA…'
              : 'Ajustement de la vue (étape ${round + 1})…',
          List<VibeToolTrace>.unmodifiable(toolTraces),
        );

        parser.reset();
        var nativeCalls = const <VibeToolCall>[];
        var rawModelParts = const <Map<String, Object?>>[];

        await for (final event in aiService.streamTurn(
          stage: SpecForgeStage.vision,
          prompt: roundPrompt,
          speedMode: speedMode,
          tools: activeTools,
          conversationContents: conversationContents,
          enforceJsonResponse: !allowTools,
          systemInstructionOverride: systemInstruction,
          staticGuideOverride: '',
        )) {
          if (event.functionCalls.isNotEmpty) {
            nativeCalls = event.functionCalls;
          }
          if (event.rawModelParts.isNotEmpty) {
            rawModelParts = event.rawModelParts;
          }
          if (event.deltaText.isNotEmpty) {
            final snap = parser.addChunk(event.deltaText);
            if (snap.message != null && snap.message!.isNotEmpty) {
              onProgress?.call(
                'Rédaction de la synthèse…',
                List<VibeToolTrace>.unmodifiable(toolTraces),
              );
            }
          }
        }

        List<VibeToolCall> callsToRun = nativeCalls;
        SpecAgentResponse? roundParsed;
        if (callsToRun.isEmpty && parser.rawText.trim().isNotEmpty) {
          roundParsed = _tryParseResponse(parser.rawText);
          if (roundParsed != null && roundParsed.toolCalls.isNotEmpty) {
            callsToRun = roundParsed.toolCalls;
          }
        }

        if (callsToRun.isEmpty || !allowTools) {
          final parsed = roundParsed ?? _tryParseResponse(parser.rawText);
          final jsonAskUser = allowAskUser
              ? parsed?.askUser?.truncate(maxAskQ)
              : null;
          final finalMessage = (parsed?.message.trim().isNotEmpty == true)
              ? parsed!.message.trim()
              : (latestProposal?.explanation.isNotEmpty == true
                    ? latestProposal!.explanation
                    : parser.rawText.trim());
          return PlanAiLensTurnResult(
            message: finalMessage.isNotEmpty
                ? finalMessage
                : (jsonAskUser != null
                      ? 'Précisez vos préférences de mise en page :'
                      : 'Vue préparée par l’assistant IA.'),
            proposal: latestProposal,
            askUser: jsonAskUser,
            algorithmBenchmarks: latestBenchmarks,
            toolTraces: toolTraces,
          );
        }

        onProgress?.call(
          'Outil IA : ${callsToRun.map((c) => c.name).join(', ')}…',
          List<VibeToolTrace>.unmodifiable(toolTraces),
        );

        final results = await registry.executeAll(callsToRun);
        for (var i = 0; i < callsToRun.length; i++) {
          final call = callsToRun[i];
          final res = results[i];
          toolTraces.add(
            VibeToolTrace(
              name: call.name,
              arguments: call.arguments,
              isError: res.isError,
              summary: ArchitecturePlanAiTools.summarizeResult(call, res),
            ),
          );
        }

        // Si l'IA a émis un questionnaire interactif via ask_layout_questions,
        // on rend immédiatement la main à l'UI pour afficher la VibeAskUserCard.
        if (pendingAskUser != null) {
          return PlanAiLensTurnResult(
            message: pendingAskMessage.isNotEmpty
                ? pendingAskMessage
                : 'J’ai audité la vue courante. Confirmez vos préférences avant application :',
            proposal: latestProposal,
            askUser: pendingAskUser,
            algorithmBenchmarks: latestBenchmarks,
            toolTraces: toolTraces,
          );
        }

        onProgress?.call(
          'Analyse des résultats d’outils…',
          List<VibeToolTrace>.unmodifiable(toolTraces),
        );

        conversationContents.add(<String, Object?>{
          'role': 'model',
          'parts': rawModelParts.isNotEmpty
              ? rawModelParts
              : <Map<String, Object?>>[
                  for (final c in callsToRun)
                    <String, Object?>{'functionCall': c.toGeminiFunctionCall()},
                ],
        });
        conversationContents.add(<String, Object?>{
          'role': 'user',
          'parts': <Map<String, Object?>>[
            for (final r in results)
              <String, Object?>{
                'functionResponse': <String, Object?>{
                  'name': r.name,
                  'response': r.toGeminiFunctionResponsePayload(),
                },
              },
          ],
        });
        roundPrompt =
            '$roundPrompt\n\nRÉSULTATS DES OUTILS (round ${round + 1}) :\n'
            '${jsonEncode([for (final r in results) r.toJson()])}\n'
            'Ajuste la vue avec apply_architecture_plan_view si besoin ou conclus avec le JSON {"message": "..."}.';
      }

      return PlanAiLensTurnResult(
        message: latestProposal?.explanation.isNotEmpty == true
            ? latestProposal!.explanation
            : 'Vue préparée par l’assistant IA.',
        proposal: latestProposal,
        algorithmBenchmarks: latestBenchmarks,
        toolTraces: toolTraces,
      );
    } catch (e) {
      return PlanAiLensTurnResult(
        message: '',
        proposal: latestProposal,
        algorithmBenchmarks: latestBenchmarks,
        toolTraces: toolTraces,
        error: e.toString(),
      );
    }
  }

  static SpecAgentResponse? _tryParseResponse(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    try {
      return SpecAgentResponse.parse(trimmed);
    } catch (_) {
      return null;
    }
  }
}

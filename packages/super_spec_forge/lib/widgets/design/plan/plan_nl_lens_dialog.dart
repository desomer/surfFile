/// Assistant rapide en langage naturel pour composer une vue du Plan
/// interactif du SI : analyse instantanément une requête métier en français
/// (ex. « Centrer autour de App OMS à 2 sauts sans doublon, uniquement async »)
/// et produit un état structuré [PlanNlQueryResult] prévisualisable avant
/// application ([PlanNlQueryParser], [showPlanNlLensDialog]).
library;

import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../../../ai/architecture_plan_ai.dart';
import '../../../models/architecture_plan_graph.dart';
import '../../../models/c4_architecture_spec.dart';
import '../../../models/context_map_spec.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/system_capability.dart';
import '../../../services/architecture_plan_builder.dart';
import '../../spec_forge_glass.dart';

/// Callback d'exécution d'un tour conversationnel LLM + Tools depuis le dialogue.
typedef PlanNlAskAiCallback =
    Future<PlanAiLensTurnResult> Function({
      required String prompt,
      required List<({String role, String text})> history,
      required void Function(String status, List<VibeToolTrace> traces)
      onProgress,
    });

/// Résultat structuré produit par [PlanNlQueryParser] ou par [ArchitecturePlanAiAgent].
@immutable
class PlanNlQueryResult {
  /// Crée un résultat d'analyse en langage naturel.
  PlanNlQueryResult({
    required this.groupingMode,
    required this.zoomDepth,
    required this.filter,
    this.layoutPlan,
    this.showEdges,
    this.hideEmptyContainers,
    this.activeFlowId,
    this.clearActiveFlowId = false,
    this.aiMessage,
    List<String> summaryPoints = const <String>[],
  }) : summaryPoints = List<String>.unmodifiable(summaryPoints);

  /// Construit un [PlanNlQueryResult] à partir d'une [PlanAiViewProposal] IA.
  factory PlanNlQueryResult.fromAiProposal(
    PlanAiViewProposal proposal, {
    String? aiMessage,
  }) => PlanNlQueryResult(
    groupingMode: proposal.groupingMode,
    zoomDepth: proposal.zoomDepth,
    filter: proposal.filter,
    layoutPlan: proposal.layoutPlan,
    showEdges: proposal.showEdges,
    hideEmptyContainers: proposal.hideEmptyContainers,
    activeFlowId: proposal.activeFlowId,
    clearActiveFlowId: proposal.activeFlowId == null,
    aiMessage: aiMessage ?? proposal.explanation,
    summaryPoints: proposal.summaryPoints,
  );

  /// Mode de regroupement recommandé.
  final PlanGroupingMode groupingMode;

  /// Niveau de zoom sémantique recommandé.
  final PlanZoomDepth zoomDepth;

  /// Filtres et paramètres topologiques déduits.
  final ArchitecturePlanFilter filter;

  /// Plan de mise en page IA proposé (couloirs, orientation, tailles par boîte).
  final PlanLayoutPlan? layoutPlan;

  /// Visibilité optionnelle des flux & relations.
  final bool? showEdges;

  /// Masquage optionnel des conteneurs vides.
  final bool? hideEmptyContainers;

  /// Identifiant optionnel d'un parcours à activer.
  final String? activeFlowId;

  /// Si vrai, désactive le parcours actif.
  final bool clearActiveFlowId;

  /// Explication synthétique retournée par l'IA, le cas échéant.
  final String? aiMessage;

  /// Résumé lisible des règles comprises par l'analyseur.
  final List<String> summaryPoints;
}

/// Analyseur déterministe de requêtes en français pour le Plan interactif du SI.
abstract final class PlanNlQueryParser {
  static String _fold(String raw) {
    return raw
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
  }

  /// Interprète [rawPrompt] vis-à-vis du [catalog] et retourne la configuration
  /// de vue correspondante.
  static PlanNlQueryResult parse(
    String rawPrompt,
    DomainCatalog catalog, {
    PlanGroupingMode currentGroupingMode = PlanGroupingMode.byCapability,
    PlanZoomDepth currentZoomDepth = PlanZoomDepth.l3Applications,
  }) {
    final prompt = rawPrompt.trim();
    if (prompt.isEmpty) {
      return PlanNlQueryResult(
        groupingMode: currentGroupingMode,
        zoomDepth: currentZoomDepth,
        filter: ArchitecturePlanFilter.empty,
      );
    }

    final folded = _fold(prompt);
    var grouping = currentGroupingMode;
    var depth = currentZoomDepth;
    final summary = <String>[];

    // Détection explicite du mode de regroupement
    var explicitGrouping = false;
    if (RegExp(r'\b(par\s+application|a\s+plat|vue\s+applicative|paysage\s+applicatif)\b')
        .hasMatch(folded)) {
      grouping = PlanGroupingMode.byApplication;
      depth = PlanZoomDepth.l3Applications;
      explicitGrouping = true;
      summary.add('Vue : Par Application (à plat)');
    } else if (RegExp(r'\bpar\s+domaine\b').hasMatch(folded)) {
      grouping = PlanGroupingMode.byDomain;
      explicitGrouping = true;
      summary.add('Vue : Par Domaine');
    } else if (RegExp(r'\bpar\s+(produit|fonction)\b').hasMatch(folded)) {
      grouping = PlanGroupingMode.byProduct;
      explicitGrouping = true;
      summary.add('Vue : Par Fonction & Produit');
    } else if (RegExp(r'\bpar\s+capability\b').hasMatch(folded)) {
      grouping = PlanGroupingMode.byCapability;
      explicitGrouping = true;
      summary.add('Vue : Par Capability Map');
    }

    // Déduplication
    var dedup = PlanDeduplicationMode.allowDuplicates;
    if (RegExp(r'\b(sans\s+doublon|unique|dedupliqu|non\s+dupliqu)\b')
        .hasMatch(folded)) {
      dedup = PlanDeduplicationMode.uniqueCanonical;
      summary.add('Sans doublon activé');
    }

    // Mode Isoler vs Surligner
    var displayMode = PlanFilterDisplayMode.isolate;
    if (RegExp(r'\b(surlign|mettre\s+en\s+(evidence|avant)|griser)\b')
        .hasMatch(folded)) {
      displayMode = PlanFilterDisplayMode.highlight;
      summary.add('Mode : Surligner dans le contexte');
    }

    // Index des entités du catalogue (triées par longueur décroissante pour matcher les noms longs d'abord)
    final entities = <({String key, String name, String foldedName, String kind})>[
      for (final svc in catalog.microservices)
        (
          key: ArchitecturePlanBuilder.serviceKey(svc.id),
          name: svc.name,
          foldedName: _fold(svc.name),
          kind: 'app',
        ),
      for (final bc in catalog.boundedContexts)
        (
          key: ArchitecturePlanBuilder.boundedContextKey(bc.id),
          name: bc.name,
          foldedName: _fold(bc.name),
          kind: 'bc',
        ),
      for (final actor in catalog.c4Architecture.actors)
        (
          key: ArchitecturePlanBuilder.actorKey(actor.id),
          name: actor.name,
          foldedName: _fold(actor.name),
          kind: 'actor',
        ),
      for (final prod in catalog.products)
        (
          key: ArchitecturePlanBuilder.productKey(prod.id),
          name: prod.name,
          foldedName: _fold(prod.name),
          kind: 'prod',
        ),
      for (final cap in catalog.enterpriseCapabilities)
        (
          key: ArchitecturePlanBuilder.capabilityKey(cap.id),
          name: cap.name,
          foldedName: _fold(cap.name),
          kind: 'cap',
        ),
      for (final dom in catalog.domains)
        (
          key: ArchitecturePlanBuilder.domainKey(dom.id),
          name: dom.name,
          foldedName: _fold(dom.name),
          kind: 'dom',
        ),
    ]..sort((a, b) => b.foldedName.length.compareTo(a.foldedName.length));

    // Recherche des entités mentionnées avec leur position dans le texte
    final matchedEntities =
        <({int pos, String key, String name, String kind})>[];
    final usedRanges = <(int, int)>[];
    for (final e in entities) {
      if (e.foldedName.length < 3) continue;
      final idx = folded.indexOf(e.foldedName);
      if (idx < 0) continue;
      final end = idx + e.foldedName.length;
      final overlaps = usedRanges.any((r) => idx < r.$2 && end > r.$1);
      if (overlaps) continue;
      usedRanges.add((idx, end));
      matchedEntities.add((pos: idx, key: e.key, name: e.name, kind: e.kind));
    }
    matchedEntities.sort((a, b) => a.pos.compareTo(b.pos));

    // 1. Chemin A -> B
    String? pathSrc;
    String? pathDst;
    final isPathIntent = RegExp(
      r'\b(chemin|parcours\s+entre|liaison\s+entre|comment\s+.+\s+communique|entre\s+.+\s+et\s+|de\s+.+\s+(vers|->))\b',
    ).hasMatch(folded);
    if (isPathIntent && matchedEntities.length >= 2) {
      pathSrc = matchedEntities[0].key;
      pathDst = matchedEntities[1].key;
      dedup = PlanDeduplicationMode.uniqueCanonical;
      if (!explicitGrouping &&
          (matchedEntities[0].kind == 'app' ||
              matchedEntities[1].kind == 'app')) {
        grouping = PlanGroupingMode.byApplication;
        depth = PlanZoomDepth.l3Applications;
      }
      summary.add(
        'Chemin : ${matchedEntities[0].name} → ${matchedEntities[1].name}',
      );
    }

    // 2. Centrage / Ego-Graph (pivots ±N sauts)
    final pivotKeys = <String>{};
    var hops = 1;
    var direction = PlanNeighborhoodDirection.both;
    final isCenterIntent = RegExp(
      r'\b(centr|autour\s+de|focus|voisin|impact\s+de|rayon|saut)\b',
    ).hasMatch(folded);

    if (pathSrc == null && isCenterIntent && matchedEntities.isNotEmpty) {
      for (final m in matchedEntities) {
        if (m.kind == 'app' ||
            m.kind == 'bc' ||
            m.kind == 'actor' ||
            m.kind == 'prod' ||
            m.kind == 'cap') {
          pivotKeys.add(m.key);
        }
      }
      if (pivotKeys.isNotEmpty) {
        dedup = PlanDeduplicationMode.uniqueCanonical;
        if (!explicitGrouping &&
            matchedEntities.any((m) => m.kind == 'app')) {
          grouping = PlanGroupingMode.byApplication;
          depth = PlanZoomDepth.l3Applications;
        }
        final hopMatch = RegExp(r'(?:±|\+\/-)?\s*([0-3])\s*saut|±\s*([0-3])')
            .firstMatch(folded);
        if (hopMatch != null) {
          final parsed = int.tryParse(hopMatch.group(1) ?? hopMatch.group(2) ?? '');
          if (parsed != null) hops = parsed.clamp(0, 3);
        }
        if (RegExp(r'\b(amont|entrant|appelant)\b').hasMatch(folded)) {
          direction = PlanNeighborhoodDirection.incoming;
        } else if (RegExp(r'\b(aval|sortant|appele)\b').hasMatch(folded)) {
          direction = PlanNeighborhoodDirection.outgoing;
        }
        final names = matchedEntities
            .where((m) => pivotKeys.contains(m.key))
            .map((m) => m.name)
            .join(', ');
        summary.add(
          'Centré sur : $names (±$hops saut${hops > 1 ? 's' : ''}, ${direction.label})',
        );
      }
    }

    // 3. Filtres directs sur Domaine / BC / App si pas de pivot/chemin
    final domainIds = <String>{};
    final bcIds = <String>{};
    final serviceIds = <String>{};
    if (pivotKeys.isEmpty && pathSrc == null) {
      for (final m in matchedEntities) {
        switch (m.kind) {
          case 'dom':
            domainIds.add(m.key.substring(4));
            summary.add('Domaine : ${m.name}');
          case 'bc':
            bcIds.add(m.key.substring(3));
            summary.add('Bounded Context : ${m.name}');
          case 'app':
            serviceIds.add(m.key.substring(4));
            summary.add('Application : ${m.name}');
        }
      }
    }

    // 4. Classification stratégique DDD
    final strategic = <CapabilityStrategicType>{};
    if (RegExp(r'\bcore\b').hasMatch(folded)) {
      strategic.add(CapabilityStrategicType.core);
    }
    if (RegExp(r'\bsupporting\b').hasMatch(folded)) {
      strategic.add(CapabilityStrategicType.supporting);
    }
    if (RegExp(r'\b(generic|generique)\b').hasMatch(folded)) {
      strategic.add(CapabilityStrategicType.generic);
    }
    if (strategic.isNotEmpty) {
      summary.add('DDD : ${strategic.map((s) => s.label).join(', ')}');
    }

    // 5. Modes d'échange
    final depModes = <ContextDependencyMode>{};
    if (RegExp(r'\b(async|asynchrone|evenement|event)\b').hasMatch(folded)) {
      depModes.add(ContextDependencyMode.asyncEvent);
    }
    if (RegExp(r'\b(sync|synchrone|rest|grpc)\b').hasMatch(folded)) {
      depModes.add(ContextDependencyMode.syncApi);
    }
    if (depModes.isNotEmpty) {
      summary.add('Échanges : ${depModes.map((m) => m.label).join(', ')}');
    }

    // 6. Criticités
    final criticalities = <ContextDependencyCriticality>{};
    if (RegExp(r'\bcritique').hasMatch(folded)) {
      criticalities.add(ContextDependencyCriticality.critical);
    }
    if (RegExp(r'\b(haute|eleve|fort)').hasMatch(folded)) {
      criticalities.add(ContextDependencyCriticality.high);
    }
    if (criticalities.isNotEmpty) {
      summary.add(
        'Criticité : ${criticalities.map((c) => c.label).join(', ')}',
      );
    }

    // 7. Exclusions « sans ... » / « sauf ... » sur types d'applicatif / C4
    final systemKinds = <DomainSystemKind>{};
    var excludeSystemKinds = false;
    final c4Kinds = <C4ContainerKind>{};
    var excludeC4Kinds = false;

    final hasExclusionClause = RegExp(
      r'\b(sans|sauf|hors|masquer)\b',
    ).hasMatch(folded);
    if (hasExclusionClause) {
      final afterExcl = folded.substring(
        RegExp(r'\b(sans|sauf|hors|masquer)\b').firstMatch(folded)!.start,
      );
      if (RegExp(r'\b(bdd|bases?\s+de\s+donnees?|databases?|db)\b')
          .hasMatch(afterExcl)) {
        c4Kinds.add(C4ContainerKind.database);
        excludeC4Kinds = true;
        systemKinds.add(DomainSystemKind.dataStore);
        excludeSystemKinds = true;
        summary.add('Exclure : Bases de données');
      }
      if (RegExp(r'\b(externes?|tiers|saas)\b').hasMatch(afterExcl)) {
        systemKinds.add(DomainSystemKind.externalApp);
        excludeSystemKinds = true;
        summary.add('Exclure : Externes / SaaS');
      }
      if (RegExp(r'\bfronts?').hasMatch(afterExcl)) {
        systemKinds.addAll(const <DomainSystemKind>[
          DomainSystemKind.webFront,
          DomainSystemKind.mobileApp,
        ]);
        excludeSystemKinds = true;
        summary.add('Exclure : Fronts Web / Mobile');
      }
      if (RegExp(r'\b(brokers?|kafka|queues?)\b').hasMatch(afterExcl)) {
        c4Kinds.add(C4ContainerKind.messageBroker);
        excludeC4Kinds = true;
        systemKinds.add(DomainSystemKind.messaging);
        excludeSystemKinds = true;
        summary.add('Exclure : Broker / Bus');
      }
    }

    // 8. Topologie & options
    final includeNeighbors = RegExp(
      r'\b(avec\s+voisin|voisins\s+directs|contexte\s+externe)\b',
    ).hasMatch(folded);
    if (includeNeighbors) summary.add('+ Voisins directs (contexte grisé)');

    final hideIsolated = RegExp(
      r'\b(sans\s+isole|masquer\s+.*isole|connecte\s+uniquement)\b',
    ).hasMatch(folded);
    if (hideIsolated) summary.add('Masquer les boîtes isolées');

    var minConnections = 0;
    final hubMatch = RegExp(r'(?:hub|>=|au\s+moins)\s*([2-9])')
        .firstMatch(folded);
    if (hubMatch != null) {
      minConnections = int.tryParse(hubMatch.group(1)!) ?? 3;
      summary.add('Hubs ≥ $minConnections connexions');
    } else if (RegExp(r'\bhub').hasMatch(folded)) {
      minConnections = 3;
      summary.add('Hubs ≥ 3 connexions');
    }

    final unlinkedOnly = RegExp(r'\b(orphelin|non\s+rattache)\b')
        .hasMatch(folded);
    if (unlinkedOnly) summary.add('Non rattachés uniquement');

    // Si aucun critère structuré n'a été reconnu, basculer sur la recherche libre
    final fallbackQuery = summary.isEmpty ? prompt : '';
    if (fallbackQuery.isNotEmpty) {
      summary.add('Recherche libre : « $prompt »');
    }

    return PlanNlQueryResult(
      groupingMode: grouping,
      zoomDepth: depth,
      summaryPoints: summary,
      filter: ArchitecturePlanFilter(
        searchQuery: fallbackQuery,
        domainIds: domainIds,
        boundedContextIds: bcIds,
        serviceIds: serviceIds,
        strategicTypes: strategic,
        dependencyModes: depModes,
        criticalities: criticalities,
        systemKinds: systemKinds,
        excludeSystemKinds: excludeSystemKinds,
        c4ContainerKinds: c4Kinds,
        excludeC4ContainerKinds: excludeC4Kinds,
        unlinkedOnly: unlinkedOnly,
        pivotEntityKeys: pivotKeys,
        neighborhoodHops: hops,
        neighborhoodDirection: direction,
        pathSourceEntityKey: pathSrc,
        pathTargetEntityKey: pathDst,
        deduplicationMode: dedup,
        displayMode: displayMode,
        includeDirectNeighbors: includeNeighbors,
        hideIsolatedNodes: hideIsolated,
        minConnections: minConnections,
      ),
    );
  }
}

/// Ouvre le dialogue d'assistant hybride (analyse instantanée + LLM avec tools)
/// pour composer une vue du Plan interactif du SI.
Future<PlanNlQueryResult?> showPlanNlLensDialog({
  required BuildContext context,
  required DomainCatalog catalog,
  required PlanGroupingMode currentGroupingMode,
  required PlanZoomDepth currentZoomDepth,
  PlanNlAskAiCallback? onAskAi,
  String? initialPrompt,
  bool autoSubmitAi = false,
}) {
  return showDialog<PlanNlQueryResult>(
    context: context,
    builder: (dialogContext) => _PlanNlLensDialog(
      catalog: catalog,
      currentGroupingMode: currentGroupingMode,
      currentZoomDepth: currentZoomDepth,
      onAskAi: onAskAi,
      initialPrompt: initialPrompt,
      autoSubmitAi: autoSubmitAi,
    ),
  );
}

class _PlanNlLensDialog extends StatefulWidget {
  const _PlanNlLensDialog({
    required this.catalog,
    required this.currentGroupingMode,
    required this.currentZoomDepth,
    this.onAskAi,
    this.initialPrompt,
    this.autoSubmitAi = false,
  });

  final DomainCatalog catalog;
  final PlanGroupingMode currentGroupingMode;
  final PlanZoomDepth currentZoomDepth;
  final PlanNlAskAiCallback? onAskAi;
  final String? initialPrompt;
  final bool autoSubmitAi;

  @override
  State<_PlanNlLensDialog> createState() => _PlanNlLensDialogState();
}

class _PlanNlLensDialogState extends State<_PlanNlLensDialog> {
  final TextEditingController _ctrl = TextEditingController();
  final List<({String role, String text})> _history = [];

  PlanNlQueryResult? _localPreview;
  PlanAiLensTurnResult? _aiResult;
  String? _aiResultPrompt;
  bool _isRunningAi = false;
  String _aiStatus = '';
  List<VibeToolTrace> _liveTraces = const <VibeToolTrace>[];

  @override
  void initState() {
    super.initState();
    final init = widget.initialPrompt?.trim() ?? '';
    if (init.isNotEmpty) {
      _ctrl.text = init;
      _localPreview = PlanNlQueryParser.parse(
        init,
        widget.catalog,
        currentGroupingMode: widget.currentGroupingMode,
        currentZoomDepth: widget.currentZoomDepth,
      );
      if (widget.autoSubmitAi && widget.onAskAi != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _askAi();
        });
      }
    }
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  void _updatePreview(String raw) {
    final trimmed = raw.trim();
    final staleAi = _aiResultPrompt != null && trimmed != _aiResultPrompt;
    if (trimmed.isEmpty) {
      setState(() {
        _localPreview = null;
        if (staleAi) {
          _aiResult = null;
          _aiResultPrompt = null;
        }
      });
      return;
    }
    setState(() {
      if (staleAi) {
        _aiResult = null;
        _aiResultPrompt = null;
      }
      _localPreview = PlanNlQueryParser.parse(
        trimmed,
        widget.catalog,
        currentGroupingMode: widget.currentGroupingMode,
        currentZoomDepth: widget.currentZoomDepth,
      );
    });
  }

  Future<void> _askAi() async {
    final askAi = widget.onAskAi;
    final prompt = _ctrl.text.trim();
    if (askAi == null || prompt.isEmpty || _isRunningAi) return;

    setState(() {
      _isRunningAi = true;
      _aiStatus = 'Initialisation de l’architecte IA…';
      _liveTraces = const <VibeToolTrace>[];
    });

    final result = await askAi(
      prompt: prompt,
      history: List.of(_history),
      onProgress: (status, traces) {
        if (!mounted) return;
        setState(() {
          _aiStatus = status;
          _liveTraces = traces;
        });
      },
    );
    if (!mounted) return;
    setState(() {
      _isRunningAi = false;
      _aiResult = result;
      _aiResultPrompt = prompt;
      _liveTraces = result.toolTraces;
      if (result.error == null) {
        _history.add((role: 'user', text: prompt));
        if (result.message.trim().isNotEmpty) {
          _history.add((role: 'assistant', text: result.message.trim()));
        }
      }
    });
  }

  PlanNlQueryResult? get _effectiveResult {
    final aiProp = _aiResult?.proposal;
    if (aiProp != null) {
      return PlanNlQueryResult.fromAiProposal(
        aiProp,
        aiMessage: _aiResult?.message,
      );
    }
    return _localPreview;
  }

  List<String> _buildExamples() {
    final firstApp = widget.catalog.microservices.firstOrNull?.name;
    final secondApp = widget.catalog.microservices.length > 1
        ? widget.catalog.microservices[1].name
        : null;
    return <String>[
      'Optimise la mise en page en couloirs (Gauche→Droite) pour limiter les croisements',
      if (firstApp != null)
        'Quels services sont impactés si $firstApp tombe ? (sans doublon)',
      if (firstApp != null)
        'Centrer autour de $firstApp (±1 saut, sans doublon)',
      if (firstApp != null && secondApp != null)
        'Chemin de $firstApp vers $secondApp',
      'Core avec voisins directs sans doublon',
      'Par application uniquement async sans isolés',
      'Par application sans bdd ni externes',
      'Hubs >= 3 connexions par application',
    ];
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final examples = _buildExamples();
    final hasAi = widget.onAskAi != null;
    final effective = _effectiveResult;
    final aiProposal = _aiResult?.proposal;

    return AlertDialog(
      title: Row(
        children: [
          Icon(Icons.auto_awesome_rounded, size: 20, color: colors.primary),
          const SizedBox(width: 8),
          const Expanded(child: Text('Vue IA · Composer le graphe')),
          if (hasAi)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(
                color: colors.primaryContainer.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                'LLM + Tools',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onPrimaryContainer,
                ),
              ),
            ),
        ],
      ),
      content: SizedBox(
        width: 620,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                hasAi
                    ? 'Posez une question métier ou d’architecture : l’IA explore votre catalogue avec ses outils (entités, rayon d’impact, chemins, C4, Context Map) et prépare la vue optimale. Un aperçu rapide local est aussi disponible instantanément.'
                    : 'Décrivez ce que vous souhaitez voir (centrage sur une app, rayon en sauts, chemin A → B, exclusions « sans… », async, hubs…).',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('plan-nl-query-field'),
                      controller: _ctrl,
                      autofocus: true,
                      enabled: !_isRunningAi,
                      decoration: InputDecoration(
                        prefixIcon: const Icon(
                          Icons.auto_awesome_outlined,
                          size: 18,
                        ),
                        hintText:
                            'Ex : Montre l’impact d’une panne sur App OMS à 2 sauts, sans BDD ni doublon',
                        border: const OutlineInputBorder(),
                        suffixIcon: _ctrl.text.isEmpty || _isRunningAi
                            ? null
                            : IconButton(
                                icon: const Icon(Icons.close_rounded, size: 16),
                                onPressed: () {
                                  _ctrl.clear();
                                  _updatePreview('');
                                },
                              ),
                      ),
                      onChanged: _updatePreview,
                      onSubmitted: (_) {
                        if (hasAi) {
                          _askAi();
                        } else if (effective != null) {
                          Navigator.of(context).pop(effective);
                        }
                      },
                    ),
                  ),
                  if (hasAi) ...[
                    const SizedBox(width: 8),
                    SizedBox(
                      height: 48,
                      child: FilledButton.tonalIcon(
                        key: const ValueKey('plan-nl-ask-ai-btn'),
                        onPressed:
                            _isRunningAi || _ctrl.text.trim().isEmpty
                                ? null
                                : _askAi,
                        icon: _isRunningAi
                            ? const SizedBox(
                                width: 15,
                                height: 15,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.psychology_rounded, size: 18),
                        label: Text(
                          _isRunningAi ? 'Analyse…' : 'Demander à l’IA',
                        ),
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Exemples cliquables',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final ex in examples)
                    ActionChip(
                      visualDensity: VisualDensity.compact,
                      label: Text(ex, style: const TextStyle(fontSize: 11.5)),
                      onPressed: _isRunningAi
                          ? null
                          : () {
                              _ctrl.text = ex;
                              _updatePreview(ex);
                            },
                    ),
                ],
              ),

              // Progression live + traces d'outils IA
              if (_isRunningAi || _liveTraces.isNotEmpty) ...[
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('plan-nl-ai-traces-box'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest.withValues(
                      alpha: 0.45,
                    ),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: colors.outlineVariant),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 6,
                    children: [
                      if (_isRunningAi)
                        Row(
                          children: [
                            const SizedBox(
                              width: 14,
                              height: 14,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                _aiStatus,
                                style: theme.textTheme.labelMedium?.copyWith(
                                  fontWeight: FontWeight.w600,
                                  color: colors.primary,
                                ),
                              ),
                            ),
                          ],
                        ),
                      if (_liveTraces.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final t in _liveTraces)
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: t.isError
                                      ? colors.errorContainer.withValues(
                                          alpha: 0.6,
                                        )
                                      : colors.secondaryContainer.withValues(
                                          alpha: 0.65,
                                        ),
                                  borderRadius: BorderRadius.circular(8),
                                ),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Icon(
                                      t.isError
                                          ? Icons.error_outline_rounded
                                          : Icons.build_circle_outlined,
                                      size: 13,
                                      color: t.isError
                                          ? colors.onErrorContainer
                                          : colors.onSecondaryContainer,
                                    ),
                                    const SizedBox(width: 4),
                                    Text(
                                      '${t.name}${t.summary.isNotEmpty ? ' · ${t.summary}' : ''}',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 11,
                                            color: t.isError
                                                ? colors.onErrorContainer
                                                : colors.onSecondaryContainer,
                                          ),
                                    ),
                                  ],
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ],

              // Erreur LLM éventuelle
              if (_aiResult?.error != null) ...[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.errorContainer.withValues(alpha: 0.35),
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.error.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Text(
                    'Appel LLM indisponible (${_aiResult!.error}). Vous pouvez tout de même appliquer l’aperçu local instantané ci-dessous.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colors.onErrorContainer,
                    ),
                  ),
                ),
              ],

              // Réponse IA + Vue proposée par le tool apply_architecture_plan_view
              if (_aiResult != null && _aiResult!.error == null) ...[
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('plan-nl-ai-response-box'),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.25),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.5),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    spacing: 8,
                    children: [
                      Row(
                        children: [
                          Icon(
                            Icons.auto_awesome_rounded,
                            size: 15,
                            color: colors.primary,
                          ),
                          const SizedBox(width: 6),
                          Expanded(
                            child: Text(
                              'Synthèse de l’architecte IA',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                                color: colors.primary,
                              ),
                            ),
                          ),
                          if (aiProposal != null)
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: SpecForgeGlass.fill(colors),
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: colors.primary.withValues(alpha: 0.4),
                                ),
                              ),
                              child: Text(
                                '${aiProposal.stats.visibleApplications}/${aiProposal.stats.totalApplications} app · '
                                '${aiProposal.stats.visibleEdges}/${aiProposal.stats.totalEdges} flux',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontFamily: 'monospace',
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                        ],
                      ),
                      if (_aiResult!.message.isNotEmpty)
                        Text(
                          _aiResult!.message,
                          style: theme.textTheme.bodySmall?.copyWith(
                            height: 1.4,
                          ),
                        ),
                      if (aiProposal != null &&
                          aiProposal.summaryPoints.isNotEmpty)
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            for (final pt in aiProposal.summaryPoints)
                              Chip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.shrinkWrap,
                                label: Text(
                                  pt,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                          ],
                        ),
                    ],
                  ),
                ),
              ] else if (_localPreview != null &&
                  _localPreview!.summaryPoints.isNotEmpty) ...[
                // Aperçu rapide local pendant la frappe
                const SizedBox(height: 12),
                Container(
                  key: const ValueKey('plan-nl-preview-box'),
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer.withValues(alpha: 0.22),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: colors.primary.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Aperçu rapide local (instantané) :',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: [
                          for (final pt in _localPreview!.summaryPoints)
                            Chip(
                              visualDensity: VisualDensity.compact,
                              materialTapTargetSize:
                                  MaterialTapTargetSize.shrinkWrap,
                              label: Text(
                                pt,
                                style: const TextStyle(fontSize: 11.5),
                              ),
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
        FilledButton.icon(
          key: const ValueKey('plan-nl-apply-btn'),
          onPressed: _isRunningAi || effective == null
              ? null
              : () => Navigator.of(context).pop(effective),
          icon: const Icon(Icons.check_rounded, size: 16),
          label: Text(
            aiProposal != null
                ? 'Appliquer la vue IA'
                : 'Appliquer (instantané)',
          ),
        ),
      ],
    );
  }
}

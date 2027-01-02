/// Modèles immuables du moteur de recherche hybride (SQLite FTS5 + vecteurs)
/// pour le workspace `super_spec_forge` ([HybridEntityKind],
/// [HybridDocumentChunk], [HybridSearchQuery], [HybridSearchHit],
/// [HybridSearchResponse], [WorkspaceIndexStatus], [EmbeddingSettings]).
library;

import 'package:flutter/foundation.dart';

/// Nature exacte d'un artefact du workspace indexé dans SQLite hybride.
enum HybridEntityKind {
  /// Métadonnées générales d'un projet / évolution.
  projectMeta('project_meta', 'metadata', 'Projet'),

  /// Initiative ou feature du portefeuille projet.
  initiative('initiative', 'initiatives', 'Initiative / Feature'),

  /// Cadrage, vision, personas, objectifs et contraintes.
  vision('vision', 'vision', 'Cadrage & Vision'),

  /// Terme du lexique projet.
  lexiconTerm('lexicon_term', 'lexicon', 'Lexique projet'),

  /// Exigence fonctionnelle/non-fonctionnelle ou capacité du cahier des charges.
  requirement('requirement', 'requirements', 'Exigence / Capacité'),

  /// Flux ou carte Event Storming.
  eventStorming('event_storming', 'eventStorming', 'Event Storming'),

  /// Constat ou similitude d'analyse d'impact.
  impactFinding('impact_finding', 'impactAnalysis', 'Analyse d’impact'),

  /// Objet métier Spec et ses attributs/relations.
  businessObject('business_object', 'businessObjects', 'Objet métier'),

  /// Tableau Example Mapping (story, règles, exemples, questions).
  exampleMapping('example_mapping', 'exampleMapping', 'Example Mapping'),

  /// Règle de gestion (`RG-xxx`) incluant sa spécification détaillée Markdown.
  businessRule('business_rule', 'businessRules', 'Règle de gestion'),

  /// Parcours utilisateur UX (`JRN-xxx`).
  uxJourney('ux_journey', 'ux', 'Parcours UX'),

  /// Écran UX (`SCR-xxx`), ses zones et blocs.
  uxScreen('ux_screen', 'ux', 'Écran UX'),

  /// Document imprimable UX (`DOC-xxx`) et ses sections.
  uxDocument('ux_document', 'ux', 'Document UX'),

  /// Route de la navigation UX (architecture de l'information).
  uxRoute('ux_route', 'ux', 'Route UX'),

  /// Jeu de données / fixture QA (`FIX-xxx`).
  qaFixture('qa_fixture', 'qa', 'Fixture QA'),

  /// Feature Gherkin BDD (`BDD-xxx`).
  qaFeature('qa_feature', 'qa', 'Feature Gherkin'),

  /// Suite de tests TDD (`TDD-xxx`).
  qaTddSuite('qa_tdd_suite', 'qa', 'Suite TDD'),

  /// Step réutilisable du catalogue BDD.
  qaStep('qa_bdd_step', 'qa', 'Step BDD'),

  /// Lot WBS, poste Run OPEX ou risque budgétaire Coûts IT.
  costItem('cost_item', 'cost', 'Coûts IT'),

  /// Clôture (livraison ou abandon) d'une feature et ses verdicts.
  featureClosure('feature_closure', 'closure', 'Clôture de feature'),

  /// Fragment paginé par lignes d'un document de brief (ou résumé d'image).
  briefChunk('brief_chunk', 'briefs', 'Document de brief'),

  /// Domaine fonctionnel du catalogue Design.
  domain('domain', 'design', 'Domaine Design'),

  /// Applicatif / microservice / système externe du catalogue Design.
  service('service', 'design', 'Service / Applicatif'),

  /// Capacité métier/système portée par un service Design.
  capability('capability', 'design', 'Capacité système'),

  /// Modèle ou contrat DSL d'un domaine Design.
  designContract('design_contract', 'design', 'Modèle / Contrat Design'),

  /// Value Object (Shared Kernel ou domaine Design).
  valueObject('value_object', 'design', 'Value Object'),

  /// Point d'entrée (REST, AsyncAPI, GraphQL) exposé par un domaine Design.
  inboundEndpoint('inbound_endpoint', 'design', 'Point d’entrée'),

  /// Appel sortant d'un domaine Design vers un système tiers.
  outboundCall('outbound_call', 'design', 'Appel sortant'),

  /// Use Case applicatif (CQRS) de l'orchestration d'un domaine.
  useCase('use_case', 'design', 'Use Case applicatif'),

  /// Saga d'orchestration et sa matrice de compensation.
  saga('saga', 'design', 'Saga'),

  /// Composant UI du design system front d'un domaine.
  frontComponent('front_component', 'design', 'Composant UI front'),

  /// Écran front (présentation) d'un domaine.
  frontScreen('front_screen', 'design', 'Écran front'),

  /// Shell, route, garde ou deep link de la navigation front.
  frontNavigation('front_navigation', 'design', 'Navigation front'),

  /// Bounded Context de l'architecture métier.
  boundedContext('bounded_context', 'architecture', 'Bounded Context'),

  /// Relation DDD ou dépendance de la Context Map.
  contextMapRelation(
    'context_map_relation',
    'architecture',
    'Relation Context Map',
  ),

  /// Capacité d'entreprise (Business Capability).
  enterpriseCapability(
    'enterprise_capability',
    'architecture',
    'Capacité d’entreprise',
  ),

  /// Fonction métier (Business Function).
  businessFunction('business_function', 'architecture', 'Fonction métier'),

  /// Produit du portefeuille.
  product('product', 'architecture', 'Produit'),

  /// Chaîne de valeur (Value Stream) et ses étapes.
  valueStream('value_stream', 'architecture', 'Chaîne de valeur'),

  /// Processus métier et ses étapes.
  businessProcess('business_process', 'architecture', 'Processus métier'),

  /// Acteur, conteneur ou composant du modèle C4.
  c4Element('c4_element', 'architecture', 'Élément C4'),

  /// Architecture Decision Record (`ADR-xxx`).
  adr('adr', 'adr', 'ADR'),

  /// Terme canonique du glossaire d'entreprise.
  glossaryTerm('glossary_term', 'glossary', 'Glossaire entreprise'),

  /// Demande Run / ticket (`REQ-xxx`).
  runRequest('run_request', 'run', 'Demande Run'),

  /// Tâche récurrente Run.
  runRecurringTask('run_recurring_task', 'run', 'Tâche récurrente Run');

  const HybridEntityKind(this.id, this.scope, this.label);

  /// Identifiant technique stable stocké en base SQLite.
  final String id;

  /// Périmètre logique compatible avec les filtres `scopes` des outils IA.
  final String scope;

  /// Libellé lisible en français.
  final String label;

  /// Résout un [HybridEntityKind] depuis son [id] ou son nom Dart.
  static HybridEntityKind? tryFromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return null;
    final normalized = raw.trim();
    for (final value in HybridEntityKind.values) {
      if (value.id == normalized || value.name == normalized) {
        return value;
      }
    }
    return null;
  }
}

/// Mode d'exécution demandé pour une requête de recherche.
enum HybridSearchMode {
  /// Combine SQLite FTS5 (BM25) et similarité cosinus vectorielle via RRF.
  hybrid('hybrid', 'Hybride (FTS5 + Vecteurs)'),

  /// Recherche plein texte SQLite FTS5 / BM25 uniquement (hors-ligne, 0 appel API).
  lexical('lexical', 'Lexical (FTS5)'),

  /// Recherche vectorielle par similarité cosinus uniquement.
  semantic('semantic', 'Sémantique (Vecteurs)');

  const HybridSearchMode(this.id, this.label);

  /// Identifiant sérialisé.
  final String id;

  /// Libellé lisible en français.
  final String label;

  /// Résout un [HybridSearchMode] depuis [raw] (repli sur [hybrid]).
  static HybridSearchMode fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return HybridSearchMode.hybrid;
    final normalized = raw.trim().toLowerCase();
    for (final value in HybridSearchMode.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    if (normalized == 'exact' || normalized == 'fts') {
      return HybridSearchMode.lexical;
    }
    return HybridSearchMode.hybrid;
  }
}

/// Origine de la correspondance pour un résultat individuel.
enum HybridMatchKind {
  /// Trouvé à la fois par FTS5 et par proximité vectorielle.
  hybrid('hybrid', 'Hybride'),

  /// Trouvé uniquement par proximité vectorielle (concept / synonyme implicite).
  semantic('semantic', 'Sémantique'),

  /// Trouvé uniquement par correspondance lexicale FTS5.
  lexical('lexical', 'Lexical');

  const HybridMatchKind(this.id, this.label);

  /// Identifiant JSON.
  final String id;

  /// Libellé court affiché dans les badges UI.
  final String label;
}

/// Stratégie de résolution du fournisseur d'embeddings vectoriels.
enum EmbeddingProviderMode {
  /// Suit automatiquement le fournisseur IA actif (Gemini / OpenAI-Compatible)
  /// avec repli FTS5 seul sous Claude API/CLI et garde de confidentialité locale.
  auto(
    'auto',
    'Automatique (selon fournisseur IA)',
    'Utilise Gemini ou OpenAI/Compatible actif ; repli FTS5 seul sous Claude ou si indisponible.',
  ),

  /// Désactive totalement la vectorisation (SQLite FTS5 BM25 uniquement).
  disabled(
    'disabled',
    'Désactivé (FTS5 uniquement)',
    'Indexation plein texte locale SQLite FTS5 uniquement, sans aucun appel d’embeddings.',
  ),

  /// Force l'utilisation de l'API Google Gemini Embeddings.
  gemini(
    'gemini',
    'Google Gemini Embeddings',
    'Force l’endpoint REST Gemini batchEmbedContents (utile même avec Claude comme chat IA).',
  ),

  /// Force l'utilisation d'un endpoint OpenAI ou serveur local compatible (Ollama, llama.cpp…).
  openAiCompatible(
    'openai_compatible',
    'OpenAI / Serveur local compatible',
    'Force un endpoint /v1/embeddings dédié (ex. Ollama, llama.cpp, LM Studio ou OpenAI).',
  );

  const EmbeddingProviderMode(this.id, this.label, this.description);

  /// Identifiant persisté dans les préférences.
  final String id;

  /// Libellé affiché dans Paramètres.
  final String label;

  /// Description explicative affichée dans Paramètres.
  final String description;

  /// Résout un [EmbeddingProviderMode] depuis [raw] (repli sur [auto]).
  static EmbeddingProviderMode fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return EmbeddingProviderMode.auto;
    final normalized = raw.trim().toLowerCase();
    for (final value in EmbeddingProviderMode.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return EmbeddingProviderMode.auto;
  }
}

/// Type d'usage transmis aux API d'embeddings qui distinguent document et requête.
enum EmbeddingTaskType {
  /// Fragment de connaissance indexé en base.
  document,

  /// Requête de recherche utilisateur ou agent.
  query,
}

/// Configuration persistée de la couche d'embeddings vectoriels.
@immutable
class EmbeddingSettings {
  /// Modèle Gemini Embeddings par défaut.
  static const String defaultGeminiModel = 'gemini-embedding-001';

  /// Modèle OpenAI Embeddings par défaut.
  static const String defaultOpenAiModel = 'text-embedding-3-small';

  /// Dimension cible par défaut (bon compromis précision / empreinte disque).
  static const int defaultOutputDimensionality = 768;

  /// Construit une configuration d'embeddings immuable.
  const EmbeddingSettings({
    this.mode = EmbeddingProviderMode.auto,
    this.geminiModel = defaultGeminiModel,
    this.openAiBaseUrl = '',
    this.openAiModel = '',
    this.outputDimensionality = defaultOutputDimensionality,
  });

  /// Configuration par défaut (`auto`).
  static const EmbeddingSettings defaults = EmbeddingSettings();

  /// Stratégie de résolution du provider d'embeddings.
  final EmbeddingProviderMode mode;

  /// Modèle Gemini utilisé (ex. `gemini-embedding-001` ou `text-embedding-004`).
  final String geminiModel;

  /// URL dédiée optionnelle pour un endpoint `/v1/embeddings` OpenAI / Ollama / llama.cpp.
  final String openAiBaseUrl;

  /// Modèle d'embeddings OpenAI / local dédié (ex. `nomic-embed-text`, `text-embedding-3-small`).
  final String openAiModel;

  /// Dimension souhaitée pour les modèles supportant Matryoshka (`outputDimensionality`).
  final int outputDimensionality;

  /// Vérifie la validité des bornes de configuration.
  void validate() {
    if (outputDimensionality < 64 || outputDimensionality > 4096) {
      throw const FormatException(
        'outputDimensionality doit être compris entre 64 et 4096.',
      );
    }
  }

  /// Retourne une copie modifiée.
  EmbeddingSettings copyWith({
    EmbeddingProviderMode? mode,
    String? geminiModel,
    String? openAiBaseUrl,
    String? openAiModel,
    int? outputDimensionality,
  }) => EmbeddingSettings(
    mode: mode ?? this.mode,
    geminiModel: geminiModel ?? this.geminiModel,
    openAiBaseUrl: openAiBaseUrl ?? this.openAiBaseUrl,
    openAiModel: openAiModel ?? this.openAiModel,
    outputDimensionality: outputDimensionality ?? this.outputDimensionality,
  );

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'mode': mode.id,
    'geminiModel': geminiModel,
    'openAiBaseUrl': openAiBaseUrl,
    'openAiModel': openAiModel,
    'outputDimensionality': outputDimensionality,
  };

  /// Désérialise depuis JSON.
  factory EmbeddingSettings.fromJson(Object? raw) {
    if (raw is! Map) return EmbeddingSettings.defaults;
    final rawDim = raw['outputDimensionality'];
    final dim = rawDim is num
        ? rawDim.toInt().clamp(64, 4096)
        : defaultOutputDimensionality;
    final geminiModel = (raw['geminiModel'] as String?)?.trim() ?? '';
    return EmbeddingSettings(
      mode: EmbeddingProviderMode.fromId(raw['mode'] as String?),
      geminiModel: geminiModel.isEmpty ? defaultGeminiModel : geminiModel,
      openAiBaseUrl: (raw['openAiBaseUrl'] as String?)?.trim() ?? '',
      openAiModel: (raw['openAiModel'] as String?)?.trim() ?? '',
      outputDimensionality: dim,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is EmbeddingSettings &&
          other.mode == mode &&
          other.geminiModel == geminiModel &&
          other.openAiBaseUrl == openAiBaseUrl &&
          other.openAiModel == openAiModel &&
          other.outputDimensionality == outputDimensionality;

  @override
  int get hashCode => Object.hash(
    mode,
    geminiModel,
    openAiBaseUrl,
    openAiModel,
    outputDimensionality,
  );
}

/// Fragment unitaire indexable dans le store SQLite hybride.
@immutable
class HybridDocumentChunk {
  /// Construit un fragment indexable immuable.
  HybridDocumentChunk({
    required this.docId,
    required this.sourceKey,
    required this.entityKind,
    required this.entityId,
    required this.title,
    required this.body,
    required this.fingerprint,
    String? scope,
    this.projectId = '',
    this.projectName = '',
    this.featureId = '',
    this.featureName = '',
    this.domainId = '',
    this.domainName = '',
    this.code = '',
    Map<String, Object?> metadata = const <String, Object?>{},
  }) : scope = (scope == null || scope.trim().isEmpty)
           ? entityKind.scope
           : scope.trim(),
       metadata = Map<String, Object?>.unmodifiable(metadata);

  /// Identifiant primaire unique du fragment en base SQLite.
  final String docId;

  /// Clé logique du propriétaire permettant la synchronisation par lot
  /// (ex. `project:<id>`, `domains`, `adrs`, `glossary`, `run`).
  final String sourceKey;

  /// Catégorie fine de l'artefact.
  final HybridEntityKind entityKind;

  /// Périmètre de filtrage (`metadata`, `businessRules`, `briefs`, `design`, `adr`, `run`, `glossary`…).
  final String scope;

  /// Identifiant métier de l'artefact source (ex. ID de la RG, de l'objet, de l'ADR, du ticket Run).
  final String entityId;

  /// Identifiant du projet propriétaire (vide pour les artefacts globaux workspace).
  final String projectId;

  /// Nom lisible du projet propriétaire.
  final String projectName;

  /// Identifiant de la feature propriétaire (le cas échéant).
  final String featureId;

  /// Nom lisible de la feature propriétaire.
  final String featureName;

  /// Identifiant du domaine Design associé (le cas échéant).
  final String domainId;

  /// Nom lisible du domaine Design associé.
  final String domainName;

  /// Code court métier (ex. `RG-001`, `EXF-012`, `ADR-004`, `REQ-009`, `JRN-001`).
  final String code;

  /// Intitulé principal du fragment.
  final String title;

  /// Contenu textuel complet indexé par FTS5 et vectorisé.
  final String body;

  /// Empreinte déterministe du contenu pour éviter toute ré-indexation ou re-vectorisation inutile.
  final String fingerprint;

  /// Métadonnées complémentaires JSON (ex. `fileName`, `startLine`, `endLine`, `sectionHeading`, `status`).
  final Map<String, Object?> metadata;

  /// Texte consolidé envoyé au modèle d'embedding.
  String get embeddingText {
    final parts = <String>[
      if (code.trim().isNotEmpty) code.trim(),
      if (title.trim().isNotEmpty) title.trim(),
      if (domainName.trim().isNotEmpty) 'Domaine: ${domainName.trim()}',
      if (projectName.trim().isNotEmpty) 'Projet: ${projectName.trim()}',
      if (body.trim().isNotEmpty) body.trim(),
    ];
    final joined = parts.join('\n');
    return joined.length <= 2400 ? joined : joined.substring(0, 2400);
  }

  /// Valide les invariants obligatoires du fragment.
  void validate() {
    if (docId.trim().isEmpty) {
      throw const FormatException('HybridDocumentChunk.docId est requis.');
    }
    if (sourceKey.trim().isEmpty) {
      throw const FormatException('HybridDocumentChunk.sourceKey est requis.');
    }
    if (fingerprint.trim().isEmpty) {
      throw const FormatException(
        'HybridDocumentChunk.fingerprint est requis.',
      );
    }
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HybridDocumentChunk &&
          other.docId == docId &&
          other.sourceKey == sourceKey &&
          other.entityKind == entityKind &&
          other.scope == scope &&
          other.entityId == entityId &&
          other.projectId == projectId &&
          other.projectName == projectName &&
          other.featureId == featureId &&
          other.featureName == featureName &&
          other.domainId == domainId &&
          other.domainName == domainName &&
          other.code == code &&
          other.title == title &&
          other.body == body &&
          other.fingerprint == fingerprint &&
          mapEquals(other.metadata, metadata);

  @override
  int get hashCode => Object.hash(
    docId,
    sourceKey,
    entityKind,
    scope,
    entityId,
    projectId,
    projectName,
    featureId,
    featureName,
    domainId,
    domainName,
    code,
    title,
    body,
    fingerprint,
    Object.hashAll(metadata.entries.map((e) => Object.hash(e.key, e.value))),
  );
}

/// Requête structurée envoyée au moteur de recherche hybride.
@immutable
class HybridSearchQuery {
  /// Construit une requête de recherche hybride.
  HybridSearchQuery({
    required this.query,
    Set<String> scopes = const <String>{},
    Set<HybridEntityKind> entityKinds = const <HybridEntityKind>{},
    Set<String> projectIds = const <String>{},
    Set<String> domainIds = const <String>{},
    Set<String> excludeDocIds = const <String>{},
    this.mode = HybridSearchMode.hybrid,
    this.limit = 20,
    this.minScore = 0.0,
  }) : scopes = Set<String>.unmodifiable(scopes),
       entityKinds = Set<HybridEntityKind>.unmodifiable(entityKinds),
       projectIds = Set<String>.unmodifiable(projectIds),
       domainIds = Set<String>.unmodifiable(domainIds),
       excludeDocIds = Set<String>.unmodifiable(excludeDocIds);

  /// Texte de recherche libre ou conceptuel.
  final String query;

  /// Filtre optionnel par périmètres (`scopes`). Vide = tous les périmètres.
  final Set<String> scopes;

  /// Filtre optionnel par natures exactes ([HybridEntityKind]).
  final Set<HybridEntityKind> entityKinds;

  /// Filtre optionnel par identifiants de projets.
  final Set<String> projectIds;

  /// Filtre optionnel par identifiants de domaines Design.
  final Set<String> domainIds;

  /// Identifiants de documents à exclure (utile pour `findSimilar`).
  final Set<String> excludeDocIds;

  /// Mode demandé (`hybrid`, `lexical` ou `semantic`).
  final HybridSearchMode mode;

  /// Nombre maximal de résultats retournés.
  final int limit;

  /// Seuil minimal de score normalisé (`0.0..100.0`).
  final double minScore;
}

/// Résultat classé retourné par le moteur de recherche hybride.
@immutable
class HybridSearchHit {
  /// Construit un résultat immuable.
  HybridSearchHit({
    required this.docId,
    required this.sourceKey,
    required this.entityKind,
    required this.scope,
    required this.entityId,
    required this.title,
    required this.snippet,
    required this.score,
    required this.matchKind,
    this.projectId = '',
    this.projectName = '',
    this.featureId = '',
    this.featureName = '',
    this.domainId = '',
    this.domainName = '',
    this.code = '',
    this.lexicalScore = 0.0,
    this.semanticScore = 0.0,
    Map<String, Object?> metadata = const <String, Object?>{},
  }) : metadata = Map<String, Object?>.unmodifiable(metadata);

  /// Identifiant primaire du fragment en base SQLite.
  final String docId;

  /// Clé logique source.
  final String sourceKey;

  /// Nature exacte de l'artefact.
  final HybridEntityKind entityKind;

  /// Périmètre logique.
  final String scope;

  /// Identifiant métier de l'artefact.
  final String entityId;

  /// Identifiant du projet associé (vide si artefact global).
  final String projectId;

  /// Nom du projet associé.
  final String projectName;

  /// Identifiant de la feature associée.
  final String featureId;

  /// Nom de la feature associée.
  final String featureName;

  /// Identifiant du domaine Design associé.
  final String domainId;

  /// Nom du domaine Design associé.
  final String domainName;

  /// Code métier éventuel (`RG-001`, `ADR-002`, `REQ-010`…).
  final String code;

  /// Titre de l'artefact.
  final String title;

  /// Extrait court mis en contexte.
  final String snippet;

  /// Score global normalisé sur `[0..100]`.
  final double score;

  /// Score lexical normalisé sur `[0..1]`.
  final double lexicalScore;

  /// Score sémantique cosinus normalisé sur `[0..1]`.
  final double semanticScore;

  /// Origine de la détection (`hybrid`, `semantic`, `lexical`).
  final HybridMatchKind matchKind;

  /// Métadonnées complémentaires (ex. `fileName`, `startLine`, `endLine`).
  final Map<String, Object?> metadata;

  /// Sérialise le résultat pour les retours d'outils IA / MCP.
  Map<String, Object?> toToolJson() => <String, Object?>{
    'docId': docId,
    'entityKind': entityKind.id,
    'entityLabel': entityKind.label,
    'scope': scope,
    'entityId': entityId,
    if (projectId.isNotEmpty) 'projectId': projectId,
    if (projectName.isNotEmpty) 'projectName': projectName,
    if (featureId.isNotEmpty) 'featureId': featureId,
    if (featureName.isNotEmpty) 'featureName': featureName,
    if (domainId.isNotEmpty) 'domainId': domainId,
    if (domainName.isNotEmpty) 'domainName': domainName,
    if (code.isNotEmpty) 'code': code,
    'title': title,
    'snippet': snippet,
    'score': double.parse(score.toStringAsFixed(1)),
    'lexicalScore': double.parse(lexicalScore.toStringAsFixed(3)),
    'semanticScore': double.parse(semanticScore.toStringAsFixed(3)),
    'matchKind': matchKind.id,
    if (metadata.isNotEmpty) 'metadata': metadata,
  };
}

/// Réponse complète d'une recherche hybride avec diagnostics d'exécution.
@immutable
class HybridSearchResponse {
  /// Construit une réponse immuable de recherche hybride.
  HybridSearchResponse({
    required this.query,
    required this.effectiveMode,
    required this.usedVectors,
    required this.modelKey,
    required this.totalIndexedDocs,
    required this.totalVectorizedDocs,
    required this.durationMs,
    List<HybridSearchHit> hits = const <HybridSearchHit>[],
  }) : hits = List<HybridSearchHit>.unmodifiable(hits);

  /// Requête exécutée.
  final String query;

  /// Mode réellement utilisé (ex. repli sur `lexical` si aucun vecteur actif).
  final HybridSearchMode effectiveMode;

  /// Vrai si la passe vectorielle a contribué au classement.
  final bool usedVectors;

  /// Identifiant du modèle d'embedding utilisé (vide si FTS5 seul).
  final String modelKey;

  /// Nombre total de fragments présents dans l'index.
  final int totalIndexedDocs;

  /// Nombre total de fragments disposant d'un vecteur à jour pour [modelKey].
  final int totalVectorizedDocs;

  /// Durée totale d'exécution en millisecondes.
  final int durationMs;

  /// Liste ordonnée des résultats pertinents.
  final List<HybridSearchHit> hits;

  /// Réponse vide par défaut.
  static final HybridSearchResponse empty = HybridSearchResponse(
    query: '',
    effectiveMode: HybridSearchMode.lexical,
    usedVectors: false,
    modelKey: '',
    totalIndexedDocs: 0,
    totalVectorizedDocs: 0,
    durationMs: 0,
  );
}

/// Phase courante du service d'indexation en arrière-plan.
enum WorkspaceIndexPhase {
  /// Index prêt et en attente.
  idle('Prêt'),

  /// Mise à jour de l'index plein texte SQLite FTS5.
  indexingFts('Indexation texte…'),

  /// Génération des vecteurs d'embeddings en arrière-plan.
  indexingVectors('Vectorisation…'),

  /// Dernière passe terminée avec une erreur non bloquante.
  error('Erreur d’indexation');

  const WorkspaceIndexPhase(this.label);

  /// Libellé lisible en français.
  final String label;
}

/// Instantané observable de l'état de l'index hybride du workspace.
@immutable
class WorkspaceIndexStatus {
  /// Construit un instantané de statut immuable.
  const WorkspaceIndexStatus({
    this.phase = WorkspaceIndexPhase.idle,
    this.totalDocs = 0,
    this.vectorizedDocs = 0,
    this.pendingVectorDocs = 0,
    this.modelKey = '',
    this.providerLabel = 'FTS5 seul',
    this.vectorsActive = false,
    this.lastIndexedAt,
    this.lastError,
  });

  /// Statut initial avant ouverture de l'index.
  static const WorkspaceIndexStatus initial = WorkspaceIndexStatus();

  /// Phase courante.
  final WorkspaceIndexPhase phase;

  /// Nombre total de fragments indexés dans FTS5.
  final int totalDocs;

  /// Nombre de fragments disposant d'un vecteur compatible avec [modelKey].
  final int vectorizedDocs;

  /// Nombre de fragments restant à vectoriser dans la passe en cours.
  final int pendingVectorDocs;

  /// Clé technique du modèle d'embeddings courant (vide si FTS5 seul).
  final String modelKey;

  /// Libellé humain du moteur actif (ex. `Gemini (gemini-embedding-001)` ou `FTS5 seul`).
  final String providerLabel;

  /// Indique si la recherche vectorielle est actuellement active.
  final bool vectorsActive;

  /// Horodatage UTC de la dernière synchronisation terminée.
  final DateTime? lastIndexedAt;

  /// Dernier message d'erreur non bloquant, ou `null`.
  final String? lastError;

  /// Pourcentage de couverture vectorielle (`0.0..1.0`).
  double get vectorCoverage =>
      totalDocs <= 0 ? 0.0 : (vectorizedDocs / totalDocs).clamp(0.0, 1.0);

  /// Copie modifiée.
  WorkspaceIndexStatus copyWith({
    WorkspaceIndexPhase? phase,
    int? totalDocs,
    int? vectorizedDocs,
    int? pendingVectorDocs,
    String? modelKey,
    String? providerLabel,
    bool? vectorsActive,
    DateTime? lastIndexedAt,
    String? lastError,
    bool clearError = false,
  }) => WorkspaceIndexStatus(
    phase: phase ?? this.phase,
    totalDocs: totalDocs ?? this.totalDocs,
    vectorizedDocs: vectorizedDocs ?? this.vectorizedDocs,
    pendingVectorDocs: pendingVectorDocs ?? this.pendingVectorDocs,
    modelKey: modelKey ?? this.modelKey,
    providerLabel: providerLabel ?? this.providerLabel,
    vectorsActive: vectorsActive ?? this.vectorsActive,
    lastIndexedAt: lastIndexedAt ?? this.lastIndexedAt,
    lastError: clearError ? null : (lastError ?? this.lastError),
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is WorkspaceIndexStatus &&
          other.phase == phase &&
          other.totalDocs == totalDocs &&
          other.vectorizedDocs == vectorizedDocs &&
          other.pendingVectorDocs == pendingVectorDocs &&
          other.modelKey == modelKey &&
          other.providerLabel == providerLabel &&
          other.vectorsActive == vectorsActive &&
          other.lastIndexedAt == lastIndexedAt &&
          other.lastError == lastError;

  @override
  int get hashCode => Object.hash(
    phase,
    totalDocs,
    vectorizedDocs,
    pendingVectorDocs,
    modelKey,
    providerLabel,
    vectorsActive,
    lastIndexedAt,
    lastError,
  );
}

/// Résumé par projet des fragments et vecteurs stockés dans SQLite.
@immutable
class HybridProjectIndexSummary {
  /// Construit un résumé d'indexation pour un projet (ou référentiel global).
  const HybridProjectIndexSummary({
    required this.projectId,
    required this.projectName,
    required this.docCount,
    required this.vectorCount,
  });

  /// Identifiant du projet (vide pour les référentiels transverses Design/ADR/Glossaire/Run).
  final String projectId;

  /// Nom lisible du projet ou du référentiel.
  final String projectName;

  /// Nombre de fragments FTS5 pour ce projet.
  final int docCount;

  /// Nombre de vecteurs à jour pour ce projet.
  final int vectorCount;

  /// Pourcentage de couverture vectorielle (`0.0..1.0`).
  double get vectorCoverage =>
      docCount <= 0 ? 0.0 : (vectorCount / docCount).clamp(0.0, 1.0);

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is HybridProjectIndexSummary &&
          other.projectId == projectId &&
          other.projectName == projectName &&
          other.docCount == docCount &&
          other.vectorCount == vectorCount;

  @override
  int get hashCode => Object.hash(projectId, projectName, docCount, vectorCount);
}

/// Résultat d'une vérification d'intégrité SQLite (`PRAGMA quick_check`) et FTS5.
@immutable
class HybridIntegrityCheckResult {
  /// Construit un résultat de contrôle d'intégrité.
  const HybridIntegrityCheckResult({
    required this.isOk,
    required this.sqliteMessage,
    required this.ftsOk,
    required this.durationMs,
    this.ftsMessage = '',
  });

  /// Vrai si SQLite et la table virtuelle FTS5 sont intégralement sains.
  final bool isOk;

  /// Réponse de `PRAGMA quick_check` (ex. `ok`).
  final String sqliteMessage;

  /// Vrai si le contrôle `integrity-check` FTS5 a réussi.
  final bool ftsOk;

  /// Détail éventuel d'anomalie FTS5.
  final String ftsMessage;

  /// Durée de vérification en millisecondes.
  final int durationMs;

  /// Résumé humain concis affiché dans l'UI.
  String get summary => isOk
      ? 'Intégrité OK (SQLite: $sqliteMessage, FTS5: OK — $durationMs ms).'
      : 'Anomalie détectée (SQLite: $sqliteMessage${ftsOk ? '' : ', FTS5: $ftsMessage'}).';
}

/// Résultat d'une optimisation FTS5 + `WAL checkpoint` + `VACUUM`.
@immutable
class HybridOptimizeResult {
  /// Construit un résultat d'optimisation SQLite.
  const HybridOptimizeResult({
    required this.sizeBeforeBytes,
    required this.sizeAfterBytes,
    required this.freelistBefore,
    required this.freelistAfter,
    required this.durationMs,
  });

  /// Taille disque totale avant compaction (en octets).
  final int sizeBeforeBytes;

  /// Taille disque totale après compaction (en octets).
  final int sizeAfterBytes;

  /// Nombre de pages libres avant `VACUUM`.
  final int freelistBefore;

  /// Nombre de pages libres après `VACUUM`.
  final int freelistAfter;

  /// Durée d'exécution en millisecondes.
  final int durationMs;

  /// Octets libérés sur disque (`>= 0`).
  int get reclaimedBytes =>
      sizeBeforeBytes > sizeAfterBytes ? sizeBeforeBytes - sizeAfterBytes : 0;
}

/// Instantané complet des statistiques et métadonnées de la base SQLite hybride.
@immutable
class HybridIndexDiagnostics {
  /// Construit un rapport de diagnostics SQLite immuable.
  HybridIndexDiagnostics({
    required this.databasePath,
    required this.isOpen,
    required this.schemaVersion,
    required this.journalMode,
    required this.fileSizeBytes,
    required this.pageCount,
    required this.pageSizeBytes,
    required this.freelistCount,
    required this.totalDocs,
    required this.vectorizedDocs,
    required this.pendingVectorDocs,
    required this.orphanVectorDocs,
    required this.vectorDimension,
    required this.distinctSourcesCount,
    required this.activeModelKey,
    required this.providerLabel,
    this.lastUpdatedAt,
    Map<HybridEntityKind, int> countByEntityKind =
        const <HybridEntityKind, int>{},
    Map<String, int> countByScope = const <String, int>{},
    List<HybridProjectIndexSummary> projectSummaries =
        const <HybridProjectIndexSummary>[],
  }) : countByEntityKind = Map<HybridEntityKind, int>.unmodifiable(
         countByEntityKind,
       ),
       countByScope = Map<String, int>.unmodifiable(countByScope),
       projectSummaries = List<HybridProjectIndexSummary>.unmodifiable(
         projectSummaries,
       );

  /// Rapport vide lorsque la base n'est pas encore ouverte.
  static final HybridIndexDiagnostics empty = HybridIndexDiagnostics(
    databasePath: '',
    isOpen: false,
    schemaVersion: 0,
    journalMode: '—',
    fileSizeBytes: 0,
    pageCount: 0,
    pageSizeBytes: 0,
    freelistCount: 0,
    totalDocs: 0,
    vectorizedDocs: 0,
    pendingVectorDocs: 0,
    orphanVectorDocs: 0,
    vectorDimension: 0,
    distinctSourcesCount: 0,
    activeModelKey: '',
    providerLabel: 'FTS5 seul',
  );

  /// Chemin complet du fichier SQLite (ou `:memory:`).
  final String databasePath;

  /// Indique si la connexion SQLite est ouverte.
  final bool isOpen;

  /// Version du schéma SQLite interne.
  final int schemaVersion;

  /// Mode de journalisation actif (`wal`, `delete`, `memory`…).
  final String journalMode;

  /// Taille cumulée sur disque (`.sqlite` + `-wal` + `-shm`) en octets.
  final int fileSizeBytes;

  /// Nombre total de pages SQLite (`PRAGMA page_count`).
  final int pageCount;

  /// Taille d'une page SQLite en octets (`PRAGMA page_size`).
  final int pageSizeBytes;

  /// Nombre de pages libres récupérables par `VACUUM` (`PRAGMA freelist_count`).
  final int freelistCount;

  /// Nombre total de fragments indexés dans `documents` / FTS5.
  final int totalDocs;

  /// Nombre de fragments vectorisés pour [activeModelKey].
  final int vectorizedDocs;

  /// Nombre de fragments restant à vectoriser pour [activeModelKey].
  final int pendingVectorDocs;

  /// Nombre de vecteurs stockés appartenant à un autre modèle que [activeModelKey].
  final int orphanVectorDocs;

  /// Dimension des vecteurs actifs (`0` si aucun vecteur stocké).
  final int vectorDimension;

  /// Nombre de `source_key` distincts (projets + référentiels globaux).
  final int distinctSourcesCount;

  /// Clé technique du modèle d'embeddings actif.
  final String activeModelKey;

  /// Libellé humain du moteur actif.
  final String providerLabel;

  /// Horodatage UTC du fragment le plus récemment mis à jour en base.
  final DateTime? lastUpdatedAt;

  /// Ventilation du nombre de fragments par [HybridEntityKind].
  final Map<HybridEntityKind, int> countByEntityKind;

  /// Ventilation du nombre de fragments par `scope`.
  final Map<String, int> countByScope;

  /// Ventilation des fragments et vecteurs par projet / référentiel.
  final List<HybridProjectIndexSummary> projectSummaries;

  /// Pourcentage de couverture vectorielle (`0.0..1.0`).
  double get vectorCoverage =>
      totalDocs <= 0 ? 0.0 : (vectorizedDocs / totalDocs).clamp(0.0, 1.0);

  /// Espace estimé récupérable via `VACUUM` en octets.
  int get reclaimableBytes => freelistCount * pageSizeBytes;
}

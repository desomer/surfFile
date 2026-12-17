/// Contrôleurs réactifs et persistants du fournisseur IA actif (`Gemini`,
/// `Claude API`, `Claude Code CLI`, `OpenAI / Compatible`) et des clés API
/// Anthropic et OpenAI ([SpecAiProvider], [SpecAiProviderSettings],
/// [SpecAiProviderSettingsController], [ClaudeFallbackApiKeyController],
/// [OpenAiFallbackApiKeyController]).
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/hybrid_search_models.dart';
import '../models/spec_forge_prism.dart';
import 'gemini_fallback_api_key_controller.dart';

/// Fournisseur IA sélectionnable dans `super_spec_forge`.
enum SpecAiProvider {
  /// API REST Google Gemini (`GEMINI_API_KEY`).
  gemini(
    id: 'gemini',
    label: 'Gemini',
    shortLabel: 'Gemini',
    description: 'Google Gemini REST (GEMINI_API_KEY)',
  ),

  /// API REST Anthropic Messages (`ANTHROPIC_API_KEY`).
  claudeApi(
    id: 'claude_api',
    label: 'Claude API',
    shortLabel: 'Claude API',
    description: 'API REST Anthropic (ANTHROPIC_API_KEY)',
  ),

  /// CLI locale Claude Code (`claude -p`, abonnement Pro/Max).
  claudeCli(
    id: 'claude_cli',
    label: 'Claude Code CLI',
    shortLabel: 'Claude CLI',
    description: 'CLI locale `claude` (abonnement Pro/Max)',
  ),

  /// API REST OpenAI ou serveur compatible (`llama.cpp`, Ollama, LM Studio, vLLM…).
  openAi(
    id: 'openai',
    label: 'OpenAI / Compatible',
    shortLabel: 'OpenAI',
    description:
        'API REST OpenAI ou serveur compatible (llama.cpp, Ollama, LM Studio…)',
  );

  const SpecAiProvider({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
  });

  /// Identifiant stable persisté en préférences.
  final String id;

  /// Libellé complet affiché dans les paramètres.
  final String label;

  /// Libellé compact affiché dans l'AppBar.
  final String shortLabel;

  /// Description concise du mode d'exécution.
  final String description;

  /// Résout un [SpecAiProvider] depuis son [id], avec repli sur [gemini].
  static SpecAiProvider fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SpecAiProvider.gemini;
    final normalized = raw.trim();
    for (final value in SpecAiProvider.values) {
      if (value.id == normalized || value.name == normalized) {
        return value;
      }
    }
    return SpecAiProvider.gemini;
  }
}

/// Profil métier de l'interlocuteur pour adapter le vocabulaire et l'angle des
/// questions posées par les chats IA.
enum SpecAiChatRole {
  /// Profil polyvalent équilibrant vision produit et précision technique.
  general(
    id: 'general',
    label: 'Polyvalent',
    description: 'Équilibre produit, métier et technique (par défaut)',
    promptGuidance:
        'Profil polyvalent (produit & technique) : équilibre clarté métier et '
        'précision fonctionnelle/technique.',
  ),

  /// Interlocuteur métier / sponsor non technique.
  business(
    id: 'business',
    label: 'Métier / Sponsor',
    description: 'Enjeux business, valeur et processus sans jargon technique',
    promptGuidance:
        'Interlocuteur Métier / Sponsor : formule les questions autour de la '
        'valeur métier, des processus, des priorités et des résultats attendus, '
        'en évitant tout jargon technique (API, base de données, patterns).',
  ),

  /// Product Owner / Business Analyst.
  productOwner(
    id: 'product_owner',
    label: 'Product Owner / BA',
    description: 'Parcours utilisateurs, règles métier et critères d’acceptation',
    promptGuidance:
        'Interlocuteur Product Owner / Business Analyst : centre les questions '
        'sur les parcours utilisateurs, les règles métier, les capacités fonctionnelles et '
        'les critères d’acceptation.',
  ),

  /// UX / UI Designer.
  uxDesigner(
    id: 'ux_designer',
    label: 'UX / UI Designer',
    description: 'Ergonomie, flux écrans, interactions et accessibilité',
    promptGuidance:
        'Interlocuteur UX / UI Designer : privilégie les questions sur les '
        'parcours écrans, l’ergonomie, la hiérarchie d’information, les états '
        'd’interface et l’accessibilité.',
  ),

  /// Architecte logiciel / Tech Lead.
  architect(
    id: 'architect',
    label: 'Architecte / Tech Lead',
    description: 'DDD, contrats API, sécurité, scalabilité et compromis',
    promptGuidance:
        'Interlocuteur Architecte / Tech Lead : pose des questions précises '
        'sur les frontières de domaine (DDD), les contrats d’interface, la '
        'sécurité, la résilience, la scalabilité et les compromis d’architecture.',
  ),

  /// Développeur.
  developer(
    id: 'developer',
    label: 'Développeur',
    description: 'Modèles de données, cas limites, implémentation et tests',
    promptGuidance:
        'Interlocuteur Développeur : oriente les questions vers les structures '
        'de données, les invariants, les cas limites, la gestion d’erreurs et '
        'la testabilité.',
  ),

  /// QA / Testeur.
  qa(
    id: 'qa',
    label: 'QA / Testeur',
    description: 'Scénarios Gherkin, cas limites, jeux de données et non-régression',
    promptGuidance:
        'Interlocuteur QA / Testeur : concentre les questions sur les critères '
        'de validation, les scénarios nominaux et d’erreur, les jeux de données '
        'et les risques de régression.',
  );

  const SpecAiChatRole({
    required this.id,
    required this.label,
    required this.description,
    required this.promptGuidance,
  });

  /// Identifiant stable persisté en préférences.
  final String id;

  /// Libellé court affiché dans les paramètres.
  final String label;

  /// Description concise du profil métier.
  final String description;

  /// Consigne injectée dans le prompt IA.
  final String promptGuidance;

  /// Résout un [SpecAiChatRole] depuis son [id], avec repli sur [general].
  static SpecAiChatRole fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SpecAiChatRole.general;
    final normalized = raw.trim();
    for (final value in SpecAiChatRole.values) {
      if (value.id == normalized || value.name == normalized) {
        return value;
      }
    }
    return SpecAiChatRole.general;
  }
}

/// Niveau d'expertise de l'interlocuteur pour calibrer la pédagogie et la
/// technicité des questions du chat IA.
enum SpecAiChatLevel {
  /// Niveau débutant : questions pédagogiques, accessibles et guidées.
  beginner(
    id: 'beginner',
    label: 'Débutant',
    description: 'Vocabulaire simple, questions guidées et pédagogiques',
    promptGuidance:
        'Niveau Débutant / Découverte : utilise un langage simple et '
        'pédagogique, évite les sigles non expliqués, et propose des options '
        'concrètes et faciles à trancher.',
  ),

  /// Niveau intermédiaire (par défaut).
  intermediate(
    id: 'intermediate',
    label: 'Intermédiaire',
    description: 'Clair, structuré et équilibré (par défaut)',
    promptGuidance:
        'Niveau Intermédiaire : questions claires, structurées et directes, '
        'équilibrant contexte métier et précision.',
  ),

  /// Niveau expert : questions directes, pointues et terminologie avancée.
  expert(
    id: 'expert',
    label: 'Expert',
    description: 'Questions directes, pointues et arbitrages avancés',
    promptGuidance:
        'Niveau Expert / Senior : va droit au but avec une terminologie '
        'précise, concentre les questions sur les arbitrages fins, invariants '
        'et cas limites sans sur-expliquer les bases.',
  );

  const SpecAiChatLevel({
    required this.id,
    required this.label,
    required this.description,
    required this.promptGuidance,
  });

  /// Identifiant stable persisté en préférences.
  final String id;

  /// Libellé court affiché dans les paramètres.
  final String label;

  /// Description concise du niveau.
  final String description;

  /// Consigne injectée dans le prompt IA.
  final String promptGuidance;

  /// Résout un [SpecAiChatLevel] depuis son [id], avec repli sur [intermediate].
  static SpecAiChatLevel fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SpecAiChatLevel.intermediate;
    final normalized = raw.trim();
    for (final value in SpecAiChatLevel.values) {
      if (value.id == normalized || value.name == normalized) {
        return value;
      }
    }
    return SpecAiChatLevel.intermediate;
  }
}

/// Configuration immuable du fournisseur IA, du chemin CLI Claude Code, des
/// paramètres OpenAI / compatibles (`llama.cpp`, Ollama, LM Studio…) et du
/// profil métier/niveau utilisé pour calibrer les questions des chats IA.
@immutable
class SpecAiProviderSettings {
  /// Crée une configuration immuable de paramètres IA.
  const SpecAiProviderSettings({
    this.provider = SpecAiProvider.gemini,
    this.geminiModel = '',
    this.claudeCliPath = '',
    this.openAiBaseUrl = '',
    this.openAiModel = '',
    this.chatRole = SpecAiChatRole.general,
    this.chatLevel = SpecAiChatLevel.intermediate,
    this.embeddingSettings = EmbeddingSettings.defaults,
  });

  /// Fournisseur IA actif.
  final SpecAiProvider provider;

  /// Identifiant de modèle Gemini optionnel (vide = sélection automatique selon
  /// le niveau IA ou `GEMINI_MODEL`).
  final String geminiModel;

  /// Chemin personnalisé optionnel vers le binaire `claude` (vide = `PATH`).
  final String claudeCliPath;

  /// URL de base optionnelle pour OpenAI / serveur compatible
  /// (vide = `https://api.openai.com/v1`, ou ex. `http://127.0.0.1:8080/v1` pour `llama.cpp`).
  final String openAiBaseUrl;

  /// Identifiant de modèle optionnel pour OpenAI / serveur compatible
  /// (vide = sélection automatique selon le mode de vitesse ou découverte `/models`).
  final String openAiModel;

  /// Profil métier ciblé pour les questions et réponses des chats IA.
  final SpecAiChatRole chatRole;

  /// Niveau d'expertise ciblé pour les questions et réponses des chats IA.
  final SpecAiChatLevel chatLevel;

  /// Configuration de la couche d'embeddings vectoriels (mode auto, override ou FTS5 seul).
  final EmbeddingSettings embeddingSettings;

  /// Construit la directive de prompt complète adaptant les questions `askUser`
  /// et les formulations au prisme actif ([SpecForgePrism] : rôle Product /
  /// Architect / Dev, niveau métier et niveau d'information) ainsi qu'au
  /// paramétrage Chat IA ([role], [level]).
  static String buildAudienceDirective({
    required SpecAiChatRole role,
    required SpecAiChatLevel level,
    SpecForgePrism? prism,
  }) {
    final activePrism = prism ?? SpecForgePrism.defaultPrism;
    final prismRoleConstraints = switch (activePrism.role) {
      SpecForgeRole.product =>
        'Contraintes Prisme Product : privilégie la valeur métier, les '
            'parcours utilisateurs, les exigences fonctionnelles, les priorités '
            'MVP et le chiffrage. Évite le jargon d’implémentation, les détails '
            'DSL/JSON techniques et l’infrastructure bas niveau.',
      SpecForgeRole.architect =>
        'Contraintes Prisme Architect : privilégie l’urbanisation, les '
            'frontières de domaines (DDD), les contrats API/événements, les '
            'arbitrages d’architecture (ADR), la qualité transversale, la '
            'sécurité et le coût global (TCO).',
      SpecForgeRole.dev =>
        'Contraintes Prisme Dev : privilégie les modèles de données précis, '
            'les invariants, le DSL/JSON, l’orchestration, les cas limites, '
            'les contrats techniques, le Build, les tests (TDD/Gherkin) et le Run.',
    };
    final prismRoleLevelConstraints = switch (activePrism.roleLevel) {
      SpecForgeRoleLevel.intermediate =>
        'Niveau Prisme Intermédiaire : donne des repères guidés, un vocabulaire '
            'accessible pour ce rôle et des options de réponse concrètes et '
            'faciles à arbitrer.',
      SpecForgeRoleLevel.expert =>
        'Niveau Prisme Expert : utilise une terminologie avancée propre au '
            'rôle choisi, va droit aux arbitrages complexes et évite les '
            'rappels de base.',
    };
    final prismInfoLevelConstraints = switch (activePrism.infoLevel) {
      SpecForgeInfoLevel.light =>
        'Richesse d’information Light : réponses et questions très synthétiques, '
            'centrées sur l’essentiel sans surcharge technique.',
      SpecForgeInfoLevel.normal =>
        'Richesse d’information Normal : équilibre entre synthèse claire et '
            'détails opérationnels utiles.',
      SpecForgeInfoLevel.expert =>
        'Richesse d’information Expert : niveau de détail complet incluant '
            'identifiants, contraintes, cas limites et métadonnées pertinentes.',
    };

    return 'PROFIL INTERLOCUTEUR — MÉTIER / NIVEAU & CONTRAINTES DU PRISME :\n'
        '1. Prisme actif de l’application :\n'
        '   - Rôle Prisme : ${activePrism.role.label} (${activePrism.role.description})\n'
        '     → $prismRoleConstraints\n'
        '   - Niveau du Prisme : ${activePrism.roleLevel.label} (${activePrism.roleLevel.description})\n'
        '     → $prismRoleLevelConstraints\n'
        '   - Niveau d’information : ${activePrism.infoLevel.label} (${activePrism.infoLevel.description})\n'
        '     → $prismInfoLevelConstraints\n'
        '2. Paramétrage spécifique des chats IA :\n'
        '   - Métier / Rôle Chat : ${role.label} — ${role.promptGuidance}\n'
        '   - Niveau d’expertise Chat : ${level.label} — ${level.promptGuidance}\n'
        '3. Règles d’application obligatoires :\n'
        '   - Adapte le vocabulaire, l’angle métier/technique et la profondeur '
        'de toutes les questions ("askUser") et de leurs options à ces contraintes.\n'
        '   - Formule des choix ("options") et valeurs par défaut ("default") '
        'directement compréhensibles et arbitrables par ce profil.\n'
        '   - Ajoute toujours `"allowOther": true` sur toutes les questions à choix '
        '("single", "multi", "boolean") afin que l’option « Autre… » soit '
        'systématiquement disponible pour l’utilisateur (sans ajouter d’option '
        '"Autre" statique dans "options").';
  }

  /// Retourne la directive de prompt pour cette configuration.
  String buildChatAudienceDirective({SpecForgePrism? prism}) =>
      buildAudienceDirective(role: chatRole, level: chatLevel, prism: prism);

  /// Retourne une copie modifiée.
  SpecAiProviderSettings copyWith({
    SpecAiProvider? provider,
    String? geminiModel,
    String? claudeCliPath,
    String? openAiBaseUrl,
    String? openAiModel,
    SpecAiChatRole? chatRole,
    SpecAiChatLevel? chatLevel,
    EmbeddingSettings? embeddingSettings,
  }) => SpecAiProviderSettings(
    provider: provider ?? this.provider,
    geminiModel: geminiModel ?? this.geminiModel,
    claudeCliPath: claudeCliPath ?? this.claudeCliPath,
    openAiBaseUrl: openAiBaseUrl ?? this.openAiBaseUrl,
    openAiModel: openAiModel ?? this.openAiModel,
    chatRole: chatRole ?? this.chatRole,
    chatLevel: chatLevel ?? this.chatLevel,
    embeddingSettings: embeddingSettings ?? this.embeddingSettings,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecAiProviderSettings &&
          other.provider == provider &&
          other.geminiModel == geminiModel &&
          other.claudeCliPath == claudeCliPath &&
          other.openAiBaseUrl == openAiBaseUrl &&
          other.openAiModel == openAiModel &&
          other.chatRole == chatRole &&
          other.chatLevel == chatLevel &&
          other.embeddingSettings == embeddingSettings;

  @override
  int get hashCode => Object.hash(
    provider,
    geminiModel,
    claudeCliPath,
    openAiBaseUrl,
    openAiModel,
    chatRole,
    chatLevel,
    embeddingSettings,
  );
}

/// Contrôleur réactif des réglages de fournisseur IA persistés dans `SharedPreferences`.
class SpecAiProviderSettingsController
    extends ValueNotifier<SpecAiProviderSettings> {
  /// Crée le contrôleur de fournisseur IA.
  SpecAiProviderSettingsController({
    SpecAiProvider initialProvider = SpecAiProvider.gemini,
    String initialGeminiModel = '',
    String initialClaudeCliPath = '',
    String initialOpenAiBaseUrl = '',
    String initialOpenAiModel = '',
    SpecAiChatRole initialChatRole = SpecAiChatRole.general,
    SpecAiChatLevel initialChatLevel = SpecAiChatLevel.intermediate,
    EmbeddingSettings initialEmbeddingSettings = EmbeddingSettings.defaults,
    this.storageKeyPrefix = defaultStorageKeyPrefix,
    this.persist = true,
  }) : _hasExplicitProvider = initialProvider != SpecAiProvider.gemini,
       _hasExplicitGeminiModel = initialGeminiModel.trim().isNotEmpty,
       _hasExplicitCliPath = initialClaudeCliPath.trim().isNotEmpty,
       _hasExplicitOpenAiBaseUrl = initialOpenAiBaseUrl.trim().isNotEmpty,
       _hasExplicitOpenAiModel = initialOpenAiModel.trim().isNotEmpty,
       _hasExplicitChatRole = initialChatRole != SpecAiChatRole.general,
       _hasExplicitChatLevel = initialChatLevel != SpecAiChatLevel.intermediate,
       _hasExplicitEmbeddingSettings =
           initialEmbeddingSettings != EmbeddingSettings.defaults,
       super(
         SpecAiProviderSettings(
           provider: initialProvider,
           geminiModel: initialGeminiModel.trim(),
           claudeCliPath: initialClaudeCliPath.trim(),
           openAiBaseUrl: initialOpenAiBaseUrl.trim(),
           openAiModel: initialOpenAiModel.trim(),
           chatRole: initialChatRole,
           chatLevel: initialChatLevel,
           embeddingSettings: initialEmbeddingSettings,
         ),
       ) {
    GeminiRestClient.setConfiguredModel(value.geminiModel);
    ClaudeCliClient.setConfiguredExecutablePath(value.claudeCliPath);
    OpenAiRestClient.setConfiguredBaseUrl(value.openAiBaseUrl);
    OpenAiRestClient.setConfiguredModel(value.openAiModel);
  }

  /// Préfixe par défaut des clés `SharedPreferences`.
  static const String defaultStorageKeyPrefix = 'super_spec_forge.ai';

  /// Préfixe de stockage utilisé pour lire et écrire les préférences.
  final String? storageKeyPrefix;

  /// Active la persistance via `SharedPreferences`.
  final bool persist;

  final bool _hasExplicitProvider;
  final bool _hasExplicitGeminiModel;
  final bool _hasExplicitCliPath;
  final bool _hasExplicitOpenAiBaseUrl;
  final bool _hasExplicitOpenAiModel;
  final bool _hasExplicitChatRole;
  final bool _hasExplicitChatLevel;
  final bool _hasExplicitEmbeddingSettings;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  SpecAiProviderSettings? _pendingSave;

  String get _providerKey => '${storageKeyPrefix!}.provider';
  String get _geminiModelKey => '${storageKeyPrefix!}.gemini_model';
  String get _cliPathKey => '${storageKeyPrefix!}.claude_cli_path';
  String get _openAiBaseUrlKey => '${storageKeyPrefix!}.openai_base_url';
  String get _openAiModelKey => '${storageKeyPrefix!}.openai_model';
  String get _chatRoleKey => '${storageKeyPrefix!}.chat_role';
  String get _chatLevelKey => '${storageKeyPrefix!}.chat_level';
  String get _embeddingSettingsKey => '${storageKeyPrefix!}.embedding_settings';

  /// Charge les préférences persistées depuis `SharedPreferences`.
  Future<void> load() async {
    if (!persist || storageKeyPrefix == null || storageKeyPrefix!.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || _dirty) return;
      final storedProvider = _hasExplicitProvider
          ? null
          : prefs.getString(_providerKey);
      final storedGeminiModel = _hasExplicitGeminiModel
          ? null
          : prefs.getString(_geminiModelKey);
      final storedCliPath = _hasExplicitCliPath
          ? null
          : prefs.getString(_cliPathKey);
      final storedOpenAiBaseUrl = _hasExplicitOpenAiBaseUrl
          ? null
          : prefs.getString(_openAiBaseUrlKey);
      final storedOpenAiModel = _hasExplicitOpenAiModel
          ? null
          : prefs.getString(_openAiModelKey);
      final storedChatRole = _hasExplicitChatRole
          ? null
          : prefs.getString(_chatRoleKey);
      final storedChatLevel = _hasExplicitChatLevel
          ? null
          : prefs.getString(_chatLevelKey);
      final storedEmbeddingRaw = _hasExplicitEmbeddingSettings
          ? null
          : prefs.getString(_embeddingSettingsKey);
      if (storedProvider == null &&
          storedGeminiModel == null &&
          storedCliPath == null &&
          storedOpenAiBaseUrl == null &&
          storedOpenAiModel == null &&
          storedChatRole == null &&
          storedChatLevel == null &&
          storedEmbeddingRaw == null) {
        return;
      }
      EmbeddingSettings? parsedEmbedding;
      if (storedEmbeddingRaw != null && storedEmbeddingRaw.trim().isNotEmpty) {
        try {
          parsedEmbedding = EmbeddingSettings.fromJson(
            jsonDecode(storedEmbeddingRaw),
          );
        } catch (_) {
          parsedEmbedding = null;
        }
      }
      final next = value.copyWith(
        provider: storedProvider == null
            ? null
            : SpecAiProvider.fromId(storedProvider),
        geminiModel: storedGeminiModel?.trim(),
        claudeCliPath: storedCliPath?.trim(),
        openAiBaseUrl: storedOpenAiBaseUrl?.trim(),
        openAiModel: storedOpenAiModel?.trim(),
        chatRole: storedChatRole == null
            ? null
            : SpecAiChatRole.fromId(storedChatRole),
        chatLevel: storedChatLevel == null
            ? null
            : SpecAiChatLevel.fromId(storedChatLevel),
        embeddingSettings: parsedEmbedding,
      );
      value = next;
      GeminiRestClient.setConfiguredModel(next.geminiModel);
      ClaudeCliClient.setConfiguredExecutablePath(next.claudeCliPath);
      OpenAiRestClient.setConfiguredBaseUrl(next.openAiBaseUrl);
      OpenAiRestClient.setConfiguredModel(next.openAiModel);
    } catch (_) {
      // Environnements de test ou stockage indisponible.
    }
  }

  /// Met à jour le fournisseur IA actif et sauvegarde.
  void setProvider(SpecAiProvider provider) {
    if (value.provider == provider) return;
    _update(value.copyWith(provider: provider));
  }

  /// Met à jour le modèle Gemini explicite (vide = sélection automatique) et sauvegarde.
  void setGeminiModel(String model) {
    final trimmed = model.trim();
    if (value.geminiModel == trimmed) return;
    _update(value.copyWith(geminiModel: trimmed));
  }

  /// Met à jour le chemin personnalisé de la CLI `claude` et sauvegarde.
  void setClaudeCliPath(String path) {
    final trimmed = path.trim();
    if (value.claudeCliPath == trimmed) return;
    _update(value.copyWith(claudeCliPath: trimmed));
  }

  /// Met à jour l'URL de base OpenAI / compatible (ex. `http://127.0.0.1:8080/v1`)
  /// et sauvegarde.
  void setOpenAiBaseUrl(String baseUrl) {
    final trimmed = baseUrl.trim();
    if (value.openAiBaseUrl == trimmed) return;
    _update(value.copyWith(openAiBaseUrl: trimmed));
  }

  /// Met à jour le modèle OpenAI / compatible personnalisé et sauvegarde.
  void setOpenAiModel(String model) {
    final trimmed = model.trim();
    if (value.openAiModel == trimmed) return;
    _update(value.copyWith(openAiModel: trimmed));
  }

  /// Met à jour atomiquement l'URL de base et/ou le modèle OpenAI / compatible.
  void setOpenAiConfig({String? baseUrl, String? model}) {
    final nextBaseUrl = baseUrl == null ? value.openAiBaseUrl : baseUrl.trim();
    final nextModel = model == null ? value.openAiModel : model.trim();
    if (nextBaseUrl == value.openAiBaseUrl && nextModel == value.openAiModel) {
      return;
    }
    _update(
      value.copyWith(openAiBaseUrl: nextBaseUrl, openAiModel: nextModel),
    );
  }

  /// Met à jour le profil métier ciblé pour les questions du chat IA.
  void setChatRole(SpecAiChatRole role) {
    if (value.chatRole == role) return;
    _update(value.copyWith(chatRole: role));
  }

  /// Met à jour le niveau d'expertise ciblé pour les questions du chat IA.
  void setChatLevel(SpecAiChatLevel level) {
    if (value.chatLevel == level) return;
    _update(value.copyWith(chatLevel: level));
  }

  /// Met à jour la configuration de la couche d'embeddings vectoriels et sauvegarde.
  void setEmbeddingSettings(EmbeddingSettings settings) {
    settings.validate();
    if (value.embeddingSettings == settings) return;
    _update(value.copyWith(embeddingSettings: settings));
  }

  void _update(SpecAiProviderSettings next) {
    _dirty = true;
    value = next;
    GeminiRestClient.setConfiguredModel(next.geminiModel);
    ClaudeCliClient.setConfiguredExecutablePath(next.claudeCliPath);
    OpenAiRestClient.setConfiguredBaseUrl(next.openAiBaseUrl);
    OpenAiRestClient.setConfiguredModel(next.openAiModel);
    _scheduleSave(next);
  }

  void _scheduleSave(SpecAiProviderSettings settings) {
    if (!persist || storageKeyPrefix == null || storageKeyPrefix!.isEmpty) {
      return;
    }
    _pendingSave = settings;
    if (_isSaving) return;
    _isSaving = true;
    unawaited(_drainSaveQueue());
  }

  Future<void> _drainSaveQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      while (_pendingSave != null) {
        final next = _pendingSave!;
        _pendingSave = null;
        await prefs.setString(_providerKey, next.provider.id);
        if (next.geminiModel.isEmpty) {
          await prefs.remove(_geminiModelKey);
        } else {
          await prefs.setString(_geminiModelKey, next.geminiModel);
        }
        if (next.claudeCliPath.isEmpty) {
          await prefs.remove(_cliPathKey);
        } else {
          await prefs.setString(_cliPathKey, next.claudeCliPath);
        }
        if (next.openAiBaseUrl.isEmpty) {
          await prefs.remove(_openAiBaseUrlKey);
        } else {
          await prefs.setString(_openAiBaseUrlKey, next.openAiBaseUrl);
        }
        if (next.openAiModel.isEmpty) {
          await prefs.remove(_openAiModelKey);
        } else {
          await prefs.setString(_openAiModelKey, next.openAiModel);
        }
        await prefs.setString(_chatRoleKey, next.chatRole.id);
        await prefs.setString(_chatLevelKey, next.chatLevel.id);
        await prefs.setString(
          _embeddingSettingsKey,
          jsonEncode(next.embeddingSettings.toJson()),
        );
      }
    } catch (_) {
      _pendingSave = null;
    } finally {
      _isSaving = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Adaptateur du coffre sécurisé natif pour la clé API Anthropic (`ANTHROPIC_API_KEY`).
class SecureClaudeApiKeyStorage implements GeminiApiKeyStorage {
  /// Crée l'adaptateur appuyé sur `FlutterSecureStorage`.
  const SecureClaudeApiKeyStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _storageKey = 'super_spec_forge.claude.api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readKey() => _storage.read(key: _storageKey);

  @override
  Future<void> writeKey(String apiKey) =>
      _storage.write(key: _storageKey, value: apiKey);

  @override
  Future<void> deleteKey() => _storage.delete(key: _storageKey);
}

/// Contrôleur réactif et persistant de la clé API Anthropic (utilisée
/// directement si `ANTHROPIC_API_KEY` est absente ou en repli si elle échoue).
class ClaudeFallbackApiKeyController extends ValueNotifier<String> {
  /// Crée le contrôleur avec un stockage injectable et une valeur initiale optionnelle.
  ClaudeFallbackApiKeyController({
    GeminiApiKeyStorage? storage,
    String initialKey = '',
    this.persist = true,
  }) : _storage = storage ?? const SecureClaudeApiKeyStorage(),
       _hasExplicitInitialKey = initialKey.trim().isNotEmpty,
       super(initialKey.trim()) {
    if (value.isNotEmpty) {
      setClaudeFallbackApiKey(value);
    }
  }

  /// Active la lecture et l'écriture dans le stockage persistant.
  final bool persist;

  final GeminiApiKeyStorage _storage;
  final bool _hasExplicitInitialKey;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  String? _pendingSave;

  /// Indique si une clé API Anthropic non vide est enregistrée.
  bool get hasKey => value.trim().isNotEmpty;

  /// Charge la clé persistée si aucune modification utilisateur n'a déjà eu lieu.
  Future<void> load() async {
    if (!persist) return;
    try {
      final stored = (await _storage.readKey())?.trim() ?? '';
      if (_disposed || _dirty || _hasExplicitInitialKey) return;
      if (stored.isEmpty) return;
      value = stored;
      setClaudeFallbackApiKey(stored);
    } catch (_) {
      // Environnements de test ou stockage natif indisponible.
    }
  }

  /// Met à jour la clé API Anthropic en mémoire, notifie `call_claude` et persiste.
  void setApiKey(String rawKey) {
    final normalized = rawKey.trim();
    _dirty = true;
    setClaudeFallbackApiKey(normalized);
    if (value != normalized) {
      value = normalized;
    }
    _scheduleSave(normalized);
  }

  /// Supprime la clé API Anthropic enregistrée.
  void clear() => setApiKey('');

  void _scheduleSave(String key) {
    if (!persist) return;
    _pendingSave = key;
    if (_isSaving) return;
    _isSaving = true;
    unawaited(_drainSaveQueue());
  }

  Future<void> _drainSaveQueue() async {
    try {
      while (_pendingSave != null) {
        final next = _pendingSave!;
        _pendingSave = null;
        if (next.isEmpty) {
          await _storage.deleteKey();
        } else {
          await _storage.writeKey(next);
        }
      }
    } catch (_) {
      _pendingSave = null;
    } finally {
      _isSaving = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Adaptateur du coffre sécurisé natif pour la clé API OpenAI / compatible (`OPENAI_API_KEY`).
class SecureOpenAiApiKeyStorage implements GeminiApiKeyStorage {
  /// Crée l'adaptateur appuyé sur `FlutterSecureStorage`.
  const SecureOpenAiApiKeyStorage({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const String _storageKey = 'super_spec_forge.openai.api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readKey() => _storage.read(key: _storageKey);

  @override
  Future<void> writeKey(String apiKey) =>
      _storage.write(key: _storageKey, value: apiKey);

  @override
  Future<void> deleteKey() => _storage.delete(key: _storageKey);
}

/// Contrôleur réactif et persistant de la clé API OpenAI / serveur compatible
/// (utilisée directement pour les endpoints personnalisés ou en repli si
/// `OPENAI_API_KEY` est absente ou échoue ; optionnelle pour `llama.cpp` local).
class OpenAiFallbackApiKeyController extends ValueNotifier<String> {
  /// Crée le contrôleur avec un stockage injectable et une valeur initiale optionnelle.
  OpenAiFallbackApiKeyController({
    GeminiApiKeyStorage? storage,
    String initialKey = '',
    this.persist = true,
  }) : _storage = storage ?? const SecureOpenAiApiKeyStorage(),
       _hasExplicitInitialKey = initialKey.trim().isNotEmpty,
       super(initialKey.trim()) {
    if (value.isNotEmpty) {
      setOpenAiFallbackApiKey(value);
    }
  }

  /// Active la lecture et l'écriture dans le stockage persistant.
  final bool persist;

  final GeminiApiKeyStorage _storage;
  final bool _hasExplicitInitialKey;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  String? _pendingSave;

  /// Indique si une clé API OpenAI / compatible non vide est enregistrée.
  bool get hasKey => value.trim().isNotEmpty;

  /// Charge la clé persistée si aucune modification utilisateur n'a déjà eu lieu.
  Future<void> load() async {
    if (!persist) return;
    try {
      final stored = (await _storage.readKey())?.trim() ?? '';
      if (_disposed || _dirty || _hasExplicitInitialKey) return;
      if (stored.isEmpty) return;
      value = stored;
      setOpenAiFallbackApiKey(stored);
    } catch (_) {
      // Environnements de test ou stockage natif indisponible.
    }
  }

  /// Met à jour la clé API OpenAI en mémoire, notifie `call_openai` et persiste.
  void setApiKey(String rawKey) {
    final normalized = rawKey.trim();
    _dirty = true;
    setOpenAiFallbackApiKey(normalized);
    if (value != normalized) {
      value = normalized;
    }
    _scheduleSave(normalized);
  }

  /// Supprime la clé API OpenAI enregistrée.
  void clear() => setApiKey('');

  void _scheduleSave(String key) {
    if (!persist) return;
    _pendingSave = key;
    if (_isSaving) return;
    _isSaving = true;
    unawaited(_drainSaveQueue());
  }

  Future<void> _drainSaveQueue() async {
    try {
      while (_pendingSave != null) {
        final next = _pendingSave!;
        _pendingSave = null;
        if (next.isEmpty) {
          await _storage.deleteKey();
        } else {
          await _storage.writeKey(next);
        }
      }
    } catch (_) {
      _pendingSave = null;
    } finally {
      _isSaving = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

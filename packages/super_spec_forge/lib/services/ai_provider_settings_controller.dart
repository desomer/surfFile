/// Contrôleurs réactifs et persistants du fournisseur IA actif (`Gemini`,
/// `Claude API`, `Claude Code CLI`) et de la clé API Anthropic
/// ([SpecAiProvider], [SpecAiProviderSettings], [SpecAiProviderSettingsController],
/// [ClaudeFallbackApiKeyController]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';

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

/// Configuration immuable du fournisseur IA et du chemin CLI Claude Code.
@immutable
class SpecAiProviderSettings {
  /// Crée une configuration immuable de fournisseur IA.
  const SpecAiProviderSettings({
    this.provider = SpecAiProvider.gemini,
    this.claudeCliPath = '',
  });

  /// Fournisseur IA actif.
  final SpecAiProvider provider;

  /// Chemin personnalisé optionnel vers le binaire `claude` (vide = `PATH`).
  final String claudeCliPath;

  /// Retourne une copie modifiée.
  SpecAiProviderSettings copyWith({
    SpecAiProvider? provider,
    String? claudeCliPath,
  }) => SpecAiProviderSettings(
    provider: provider ?? this.provider,
    claudeCliPath: claudeCliPath ?? this.claudeCliPath,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecAiProviderSettings &&
          other.provider == provider &&
          other.claudeCliPath == claudeCliPath;

  @override
  int get hashCode => Object.hash(provider, claudeCliPath);
}

/// Contrôleur réactif des réglages de fournisseur IA persistés dans `SharedPreferences`.
class SpecAiProviderSettingsController
    extends ValueNotifier<SpecAiProviderSettings> {
  /// Crée le contrôleur de fournisseur IA.
  SpecAiProviderSettingsController({
    SpecAiProvider initialProvider = SpecAiProvider.gemini,
    String initialClaudeCliPath = '',
    this.storageKeyPrefix = defaultStorageKeyPrefix,
    this.persist = true,
  }) : _hasExplicitProvider = initialProvider != SpecAiProvider.gemini,
       _hasExplicitCliPath = initialClaudeCliPath.trim().isNotEmpty,
       super(
         SpecAiProviderSettings(
           provider: initialProvider,
           claudeCliPath: initialClaudeCliPath.trim(),
         ),
       ) {
    ClaudeCliClient.setConfiguredExecutablePath(value.claudeCliPath);
  }

  /// Préfixe par défaut des clés `SharedPreferences`.
  static const String defaultStorageKeyPrefix = 'super_spec_forge.ai';

  /// Préfixe de stockage utilisé pour lire et écrire les préférences.
  final String? storageKeyPrefix;

  /// Active la persistance via `SharedPreferences`.
  final bool persist;

  final bool _hasExplicitProvider;
  final bool _hasExplicitCliPath;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  SpecAiProviderSettings? _pendingSave;

  String get _providerKey => '${storageKeyPrefix!}.provider';
  String get _cliPathKey => '${storageKeyPrefix!}.claude_cli_path';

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
      final storedCliPath = _hasExplicitCliPath
          ? null
          : prefs.getString(_cliPathKey);
      if (storedProvider == null && storedCliPath == null) return;
      final next = value.copyWith(
        provider: storedProvider == null
            ? null
            : SpecAiProvider.fromId(storedProvider),
        claudeCliPath: storedCliPath?.trim(),
      );
      value = next;
      ClaudeCliClient.setConfiguredExecutablePath(next.claudeCliPath);
    } catch (_) {
      // Environnements de test ou stockage indisponible.
    }
  }

  /// Met à jour le fournisseur IA actif et sauvegarde.
  void setProvider(SpecAiProvider provider) {
    if (value.provider == provider) return;
    _update(value.copyWith(provider: provider));
  }

  /// Met à jour le chemin personnalisé de la CLI `claude` et sauvegarde.
  void setClaudeCliPath(String path) {
    final trimmed = path.trim();
    if (value.claudeCliPath == trimmed) return;
    _update(value.copyWith(claudeCliPath: trimmed));
  }

  void _update(SpecAiProviderSettings next) {
    _dirty = true;
    value = next;
    ClaudeCliClient.setConfiguredExecutablePath(next.claudeCliPath);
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
        if (next.claudeCliPath.isEmpty) {
          await prefs.remove(_cliPathKey);
        } else {
          await prefs.setString(_cliPathKey, next.claudeCliPath);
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

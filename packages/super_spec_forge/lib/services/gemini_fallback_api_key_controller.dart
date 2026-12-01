/// Contrôleur réactif et persistant pour la clé API Gemini de repli
/// ([GeminiFallbackApiKeyController], [GeminiApiKeyStorage]).
///
/// La clé stockée n'est utilisée par `GeminiRestClient` qu'en repli lorsque
/// la variable d'environnement `GEMINI_API_KEY` est absente ou en échec.
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:super_container_layout/super_container_layout.dart';

/// Contrat minimal du stockage persistant de la clé API Gemini de repli.
abstract interface class GeminiApiKeyStorage {
  /// Lit la clé de repli persistée, ou `null` si aucune clé n'est enregistrée.
  Future<String?> readKey();

  /// Persiste la clé de repli [apiKey].
  Future<void> writeKey(String apiKey);

  /// Supprime la clé de repli persistée.
  Future<void> deleteKey();
}

/// Adaptateur du stockage sécurisé natif (`FlutterSecureStorage`) pour la clé
/// API Gemini de repli.
class SecureGeminiApiKeyStorage implements GeminiApiKeyStorage {
  /// Crée l'adaptateur appuyé sur `FlutterSecureStorage`.
  const SecureGeminiApiKeyStorage({
    FlutterSecureStorage? storage,
  }) : _storage = storage ?? const FlutterSecureStorage();

  static const String _storageKey = 'super_spec_forge.gemini.fallback_api_key';

  final FlutterSecureStorage _storage;

  @override
  Future<String?> readKey() => _storage.read(key: _storageKey);

  @override
  Future<void> writeKey(String apiKey) =>
      _storage.write(key: _storageKey, value: apiKey);

  @override
  Future<void> deleteKey() => _storage.delete(key: _storageKey);
}

/// Gère la clé API Gemini de repli saisie dans les paramètres de `super_spec_forge`,
/// synchronisée avec [setGeminiFallbackApiKey] et persistée dans le coffre sécurisé.
class GeminiFallbackApiKeyController extends ValueNotifier<String> {
  /// Crée le contrôleur avec un stockage injectable et une valeur initiale optionnelle.
  GeminiFallbackApiKeyController({
    GeminiApiKeyStorage? storage,
    String initialKey = '',
    this.persist = true,
  }) : _storage = storage ?? const SecureGeminiApiKeyStorage(),
       _hasExplicitInitialKey = initialKey.trim().isNotEmpty,
       super(initialKey.trim()) {
    if (value.isNotEmpty) {
      setGeminiFallbackApiKey(value);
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

  /// Indique si une clé API de repli non vide est actuellement configurée.
  bool get hasFallbackKey => value.trim().isNotEmpty;

  /// Masque une clé API pour l'affichage diagnostic (conserve au plus 4 débuts et 4 fins).
  static String maskApiKey(String rawKey) {
    final trimmed = rawKey.trim();
    if (trimmed.isEmpty) return '';
    if (trimmed.length <= 8) {
      return '••••${trimmed.substring(trimmed.length > 2 ? trimmed.length - 2 : 0)}';
    }
    return '${trimmed.substring(0, 4)}••••${trimmed.substring(trimmed.length - 4)}';
  }

  /// Charge la clé persistée si aucune modification utilisateur n'a déjà eu lieu.
  Future<void> load() async {
    if (!persist) return;
    try {
      final stored = (await _storage.readKey())?.trim() ?? '';
      if (_disposed || _dirty || _hasExplicitInitialKey) return;
      if (stored.isEmpty) return;
      value = stored;
      setGeminiFallbackApiKey(stored);
    } catch (_) {
      // Environnements de test ou stockage natif indisponible : on ignore.
    }
  }

  /// Met à jour la clé de repli en mémoire, notifie `call_gemini` et persiste.
  void setApiKey(String rawKey) {
    final normalized = rawKey.trim();
    _dirty = true;
    setGeminiFallbackApiKey(normalized);
    if (value != normalized) {
      value = normalized;
    }
    _scheduleSave(normalized);
  }

  /// Supprime la clé API de repli configurée.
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

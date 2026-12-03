/// Contrôleur réactif et persistant du prisme de visualisation/utilisation
/// de `super_spec_forge` ([SpecForgePrismController]).
library;

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/spec_forge_prism.dart';

/// Gère le prisme actif ([SpecForgeRole] × [SpecForgeInfoLevel]) avec
/// persistance locale via `SharedPreferences`.
class SpecForgePrismController extends ValueNotifier<SpecForgePrism> {
  /// Crée un contrôleur de prisme initialisé à [initialPrism] (ou [SpecForgePrism.defaultPrism]).
  SpecForgePrismController({
    SpecForgePrism? initialPrism,
    this.storageKeyPrefix = defaultStorageKeyPrefix,
    this.persist = true,
  }) : _hasExplicitInitialPrism = initialPrism != null,
       super(initialPrism ?? SpecForgePrism.defaultPrism);

  /// Préfixe par défaut des clés `SharedPreferences`.
  static const String defaultStorageKeyPrefix = 'super_spec_forge.prism';

  /// Préfixe de stockage utilisé pour sauvegarder rôle et niveau d'information.
  final String? storageKeyPrefix;

  /// Active la lecture et l'écriture dans `SharedPreferences`.
  final bool persist;

  final bool _hasExplicitInitialPrism;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  SpecForgePrism? _pendingSave;

  String get _roleKey => '${storageKeyPrefix!}.role';
  String get _roleLevelKey => '${storageKeyPrefix!}.role_level';
  String get _infoLevelKey => '${storageKeyPrefix!}.info_level';
  String get _interactionModeKey => '${storageKeyPrefix!}.interaction_mode';
  String get _showAiChatKey => '${storageKeyPrefix!}.show_ai_chat';

  /// Rôle actuellement sélectionné.
  SpecForgeRole get role => value.role;

  /// Niveau d'expertise métier actuellement sélectionné.
  SpecForgeRoleLevel get roleLevel => value.roleLevel;

  /// Niveau d'information actuellement sélectionné.
  SpecForgeInfoLevel get infoLevel => value.infoLevel;

  /// Mode d'utilisation actuellement sélectionné (`Lecteur` ou `Éditeur`).
  SpecForgeInteractionMode get interactionMode => value.interactionMode;

  /// Indique si le mode lecture seule (`Lecteur`) est actif.
  bool get isReadOnly => value.isReadOnly;

  /// Indique si le mode édition (`Éditeur`) est actif.
  bool get canEdit => value.canEdit;

  /// Indique si le prisme courant correspond au défaut (`Architect`, `Intermédiaire`, `Normal`, `Éditeur`).
  bool get isDefault => value.isDefault;

  /// Charge le prisme persisté depuis `SharedPreferences` si aucune modification
  /// explicite n'a déjà eu lieu.
  Future<void> load() async {
    if (!persist || storageKeyPrefix == null || storageKeyPrefix!.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || _dirty || _hasExplicitInitialPrism) return;
      final storedRole = prefs.getString(_roleKey);
      final storedRoleLevel = prefs.getString(_roleLevelKey);
      final storedLevel = prefs.getString(_infoLevelKey);
      final storedMode = prefs.getString(_interactionModeKey);
      final storedShowAiChat = prefs.getBool(_showAiChatKey);
      if (storedRole == null &&
          storedRoleLevel == null &&
          storedLevel == null &&
          storedMode == null &&
          storedShowAiChat == null) {
        return;
      }
      final next = SpecForgePrism(
        role: storedRole == null ? value.role : SpecForgeRole.fromId(storedRole),
        roleLevel: storedRoleLevel == null
            ? value.roleLevel
            : SpecForgeRoleLevel.fromId(storedRoleLevel),
        infoLevel: storedLevel == null
            ? value.infoLevel
            : SpecForgeInfoLevel.fromId(storedLevel),
        interactionMode: storedMode == null
            ? value.interactionMode
            : SpecForgeInteractionMode.fromId(storedMode),
        showAiChat: storedShowAiChat ?? value.showAiChat,
      );
      if (next != value) {
        value = next;
      }
    } catch (_) {
      // Environnements de test ou stockage indisponible : on conserve le défaut.
    }
  }

  /// Met à jour uniquement le rôle actif et sauvegarde localement.
  void setRole(SpecForgeRole role) {
    if (value.role == role) return;
    setPrism(value.copyWith(role: role));
  }

  /// Met à jour uniquement le niveau métier actif (`Intermédiaire` / `Expert`) et sauvegarde.
  void setRoleLevel(SpecForgeRoleLevel roleLevel) {
    if (value.roleLevel == roleLevel) return;
    setPrism(value.copyWith(roleLevel: roleLevel));
  }

  /// Met à jour uniquement le niveau d'information actif et sauvegarde localement.
  void setInfoLevel(SpecForgeInfoLevel level) {
    if (value.infoLevel == level) return;
    setPrism(value.copyWith(infoLevel: level));
  }

  /// Met à jour uniquement le mode d'utilisation (`Lecteur` / `Éditeur`) et sauvegarde.
  void setInteractionMode(SpecForgeInteractionMode mode) {
    if (value.interactionMode == mode) return;
    setPrism(value.copyWith(interactionMode: mode));
  }

  /// Affiche ou masque les chats IA et sauvegarde le réglage localement.
  void setShowAiChat(bool show) {
    if (value.showAiChat == show) return;
    setPrism(value.copyWith(showAiChat: show));
  }

  /// Met à jour simultanément toutes les dimensions du prisme.
  void setPrism(SpecForgePrism next) {
    _dirty = true;
    if (value == next) return;
    value = next;
    _scheduleSave(next);
  }

  /// Réinitialise le prisme sur sa valeur par défaut (`Architect`, `Intermédiaire`, `Normal`, `Éditeur`).
  void reset() => setPrism(SpecForgePrism.defaultPrism);

  void _scheduleSave(SpecForgePrism prism) {
    if (!persist || storageKeyPrefix == null || storageKeyPrefix!.isEmpty) {
      return;
    }
    _pendingSave = prism;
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
        await prefs.setString(_roleKey, next.role.id);
        await prefs.setString(_roleLevelKey, next.roleLevel.id);
        await prefs.setString(_infoLevelKey, next.infoLevel.id);
        await prefs.setString(_interactionModeKey, next.interactionMode.id);
        await prefs.setBool(_showAiChatKey, next.showAiChat);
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

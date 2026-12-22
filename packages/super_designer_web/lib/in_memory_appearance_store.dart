/// Magasin d'[Appearance] strictement en mémoire (lecture seule) pour `super_designer_web`.
library;

import 'dart:convert';

import 'package:super_container_layout/super_container_layout_runtime.dart';

/// Implémentation d'[AppearanceStore] hydratée depuis un document JSON déjà
/// chargé en mémoire, sans persistance ni écriture disque/SharedPreferences.
class InMemoryAppearanceStore extends AppearanceStore {
  /// Crée un store en mémoire à partir du document JSON décodé [appearanceJson].
  InMemoryAppearanceStore(
    Map<String, dynamic> appearanceJson, {
    super.codec = const AppearanceCodec(),
  }) : _appearanceJson = appearanceJson;

  final Map<String, dynamic> _appearanceJson;

  @override
  Future<Appearance> load() async {
    final normalizedJson = JsonNumbers.normalizeMap(_appearanceJson);
    final result = codec.fromJson(normalizedJson);
    codec.restoreAdditional(jsonEncode(normalizedJson));
    return result;
  }

  @override
  Future<void> save(Appearance appearance) async {
    // Mode lecteur strictement en mémoire : aucune persistance.
  }

  @override
  Future<void> saveEncoded(String encoded) async {
    // Mode lecteur strictement en mémoire : aucune persistance.
  }
}

/// Exportateur du dossier de specs par page **Construire › Application no code** vers
/// `super_designer` ([FrontNoCodeSpecFolderExporter]).
library;

import 'dart:io';

import 'package:flutter/foundation.dart' show immutable;
import 'package:super_container_layout/super_container_layout.dart';

import '../../models/business_object_model_preferences.dart';
import '../../models/domain_catalog.dart';
import '../../models/front_nocode_bridge_config.dart';
import '../front_nocode_bridge_resolver.dart';
import '../frontend_mockup_store.dart';

/// Résultat d'une initialisation / synchronisation du dossier de specs Front NoCode.
@immutable
class FrontNoCodeFolderExportResult {
  /// Crée un résultat d'export.
  const FrontNoCodeFolderExportResult({
    required this.outputDirectory,
    required this.bundle,
    required this.exportedAt,
  });

  /// Dossier racine sur disque contenant le manifeste, `repositories/` et `pages/<slug>/`.
  final Directory outputDirectory;

  /// Bundle écrit sur disque.
  final SpecBridgeBundle bundle;

  /// Horodatage UTC de l'export.
  final DateTime exportedAt;

  /// Nombre de pages exportées (sous-dossiers créés sous `pages/`).
  int get pageCount => bundle.pages.length;

  /// Nombre de repositories JSON / JSON Schemas exportés.
  int get repositoryCount => bundle.repositories.length;
}

/// Orchestre la résolution et l'écriture atomique sur disque d'un dossier de specs
/// par page chargeable dans `super_designer`.
abstract final class FrontNoCodeSpecFolderExporter {
  /// Résout et écrit le dossier de specs pour [domain] (et [applicationId] optionnel)
  /// dans [targetDirectory].
  static Future<FrontNoCodeFolderExportResult> exportToDirectory({
    required FunctionalDomain domain,
    required DomainCatalog catalog,
    required Directory targetDirectory,
    String? applicationId,
    FrontNoCodeBridgeConfig? configOverride,
    BusinessObjectModelPreferences? modelPreferences,
    FrontendMockupStore? mockupStore,
    SpecBridgeFolderStore? folderStore,
    DateTime? now,
  }) async {
    final exportedAt = (now ?? DateTime.now()).toUtc();
    final resolved = FrontNoCodeBridgeResolver.resolve(
      domain: domain,
      catalog: catalog,
      applicationId: applicationId,
      configOverride: configOverride,
      modelPreferences: modelPreferences,
      mockupStore: mockupStore,
      now: exportedAt,
    );

    final store = folderStore ?? const SpecBridgeFolderStore();
    final writtenDir = await store.writeBundle(
      targetDirectory,
      resolved.bundle,
      mockupFilesByPageSlug: resolved.mockupFilesByPageSlug,
    );

    return FrontNoCodeFolderExportResult(
      outputDirectory: writtenDir,
      bundle: resolved.bundle,
      exportedAt: exportedAt,
    );
  }
}

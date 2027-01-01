/// Persistance chiffrée du jeton Figma dans l'état local du workspace.
library;

import 'dart:async';
import 'dart:io';

import 'package:cryptography/cryptography.dart';
import 'package:flutter/services.dart';

import 'domain_secret_cipher.dart';
import 'spec_storage_slug.dart';

/// Erreur de stockage affichable sans divulguer le secret ni le chemin local.
class FigmaTokenStoreException implements Exception {
  /// Crée une erreur présentant l'opération qui a échoué.
  const FigmaTokenStoreException(this.message);

  /// Message à afficher.
  final String message;
}

/// Stocke un jeton par workspace, sans garder sa valeur en cache.
class FigmaTokenStore {
  /// Ouvre le stockage local rattaché à [workspace].
  FigmaTokenStore(Directory workspace)
    : _file = File.fromUri(workspace.uri.resolve('.local/figma_token.enc'));

  static final _cipher = DomainSecretCipher(
    keyStorage: FlutterDomainSecretKeyStorage(
      keyName: 'super_spec_forge.figma.aes256gcm',
    ),
  );
  static int _tmpSerial = DateTime.now().microsecondsSinceEpoch;
  static Future<void> _pendingMutation = Future<void>.value();
  final File _file;

  /// Renvoie le jeton enregistré, ou `null` s'il n'y en a pas.
  Future<String?> load() => _protect(
    () async {
      final String encrypted;
      try {
        encrypted = await _file.readAsString();
      } on PathNotFoundException {
        return null;
      }
      return _cipher.decrypt(encrypted);
    },
    'Impossible de lire le jeton Figma enregistré. Saisissez un jeton pour le remplacer.',
  );

  /// Enregistre le jeton accepté par Figma, jamais en clair.
  Future<void> save(String token) => _mutate(() async {
    final encrypted = await _cipher.encrypt(token);
    await SpecStorageIo.writeTextAtomicallyIfChanged(
      _file,
      encrypted,
      nextTmpId: () => _tmpSerial++,
      skipExistsCheck: true,
    );
  }, 'Impossible d’enregistrer le jeton Figma dans le workspace.');

  /// Retire le jeton rejeté si le workspace n'a pas déjà reçu un autre jeton.
  Future<void> removeIfMatches(String rejectedToken) => _mutate(
    () async {
      if (await load() != rejectedToken) return;
      try {
        await _file.delete();
      } on PathNotFoundException {
        // Le fichier a déjà été retiré.
      }
    },
    'Impossible de retirer le jeton Figma enregistré. Remplacez-le manuellement.',
  );

  // Les espaces partagent la même clé de chiffrement ; sa création et les
  // remplacements/retraits concurrents sont ordonnés dans le processus.
  static Future<void> _mutate(
    Future<void> Function() operation,
    String message,
  ) async {
    final previous = _pendingMutation;
    final done = Completer<void>();
    _pendingMutation = done.future;
    try {
      await previous;
      await _protect(operation, message);
    } finally {
      done.complete();
    }
  }

  static Future<T> _protect<T>(
    Future<T> Function() operation,
    String message,
  ) async {
    try {
      return await operation();
    } catch (error) {
      switch (error) {
        case FileSystemException() ||
            PlatformException() ||
            MissingPluginException() ||
            FormatException() ||
            ArgumentError() ||
            StateError() ||
            SecretBoxAuthenticationError() ||
            FigmaTokenStoreException():
          throw FigmaTokenStoreException(message);
        default:
          rethrow;
      }
    }
  }
}

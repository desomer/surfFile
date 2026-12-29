/// Modèles d'un audit **Reverse Design Front** : application, écrans,
/// navigation, preuves et anomalies ([ReverseDesignFrontBundle]).
library;

import 'package:flutter/foundation.dart';

import 'domain_catalog.dart';
import 'frontend_design_spec.dart';

/// Anomalie relevée dans un audit Front.
@immutable
class ReverseFrontIssue {
  /// Crée une anomalie bloquante.
  const ReverseFrontIssue.error(this.path, this.message) : isError = true;

  /// Crée un avertissement non bloquant.
  const ReverseFrontIssue.warning(this.path, this.message) : isError = false;

  /// Vrai si l'anomalie empêche l'import.
  final bool isError;

  /// Emplacement dans les fichiers (`screens.json → screens[2]`).
  final String path;

  /// Explication exploitable pour corriger l'audit.
  final String message;

  /// Texte complet.
  String format() => '$path : $message';

  /// Sérialise l'anomalie en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'path': path,
    'message': message,
  };
}

/// Élément audité accompagné des références de code qui le prouvent.
///
/// L'identifiant de [spec] et ses références vers d'autres éléments sont des
/// noms techniques ; l'import les remplace par des identifiants stables.
@immutable
class ReverseFrontItem<T> {
  /// Crée un élément audité.
  ReverseFrontItem(this.spec, {List<String> evidenceRefs = const <String>[]})
    : evidenceRefs = List<String>.unmodifiable(evidenceRefs);

  /// Conception relevée dans le code.
  final T spec;

  /// Références `chemin:ligne`.
  final List<String> evidenceRefs;
}

/// Application Front auditée.
@immutable
class ReverseFrontApplication {
  /// Crée une description d'application.
  const ReverseFrontApplication({
    this.serviceCode = '',
    this.name = '',
    this.kind = DomainSystemKind.webFront,
    this.framework = '',
    this.description = '',
  });

  /// Code `kebab-case` de l'applicatif.
  final String serviceCode;

  /// Nom lisible.
  final String name;

  /// Front Web ou application mobile.
  final DomainSystemKind kind;

  /// Technologie et version (`nuxt 3.12`).
  final String framework;

  /// Rôle de l'application.
  final String description;
}

/// Audit Reverse Design Front chargé et contrôlé.
@immutable
class ReverseDesignFrontBundle {
  /// Crée un audit immuable.
  ReverseDesignFrontBundle({
    this.sourceLocation = '',
    this.repository = '',
    this.revision = '',
    this.generatedAt = '',
    this.summary = '',
    this.application = const ReverseFrontApplication(),
    List<ReverseFrontItem<FrontendScreenDesignSpec>> screens = const [],
    List<ReverseFrontItem<FrontendShellSpec>> shells = const [],
    List<ReverseFrontItem<FrontendRouteSpec>> routes = const [],
    List<ReverseFrontItem<FrontendRouteGuardSpec>> guards = const [],
    List<String> serverRoutes = const [],
    List<String> uncoveredAreas = const [],
    List<String> openQuestions = const [],
    List<ReverseFrontIssue> issues = const [],
  }) : screens = List.unmodifiable(screens),
       shells = List.unmodifiable(shells),
       routes = List.unmodifiable(routes),
       guards = List.unmodifiable(guards),
       serverRoutes = List.unmodifiable(serverRoutes),
       uncoveredAreas = List.unmodifiable(uncoveredAreas),
       openQuestions = List.unmodifiable(openQuestions),
       issues = List.unmodifiable(issues);

  /// Dossier d'origine, vide pour un audit fourni en mémoire.
  final String sourceLocation;

  /// Dépôt audité.
  final String repository;

  /// Branche ou commit audité.
  final String revision;

  /// Date et heure ISO 8601 du début de l'audit.
  final String generatedAt;

  /// Synthèse de l'audit.
  final String summary;

  /// Application auditée.
  final ReverseFrontApplication application;

  /// Écrans.
  final List<ReverseFrontItem<FrontendScreenDesignSpec>> screens;

  /// Shells (layouts).
  final List<ReverseFrontItem<FrontendShellSpec>> shells;

  /// Routes.
  final List<ReverseFrontItem<FrontendRouteSpec>> routes;

  /// Guards.
  final List<ReverseFrontItem<FrontendRouteGuardSpec>> guards;

  /// Routes serveur du projet Front (`server/api/`), BFF probable.
  final List<String> serverRoutes;

  /// Zones du dépôt non ou partiellement lues.
  final List<String> uncoveredAreas;

  /// Questions laissées ouvertes par l'audit.
  final List<String> openQuestions;

  /// Anomalies relevées au chargement.
  final List<ReverseFrontIssue> issues;

  /// Anomalies bloquantes.
  List<ReverseFrontIssue> get errors => [
    for (final issue in issues)
      if (issue.isError) issue,
  ];

  /// Avertissements.
  List<ReverseFrontIssue> get warnings => [
    for (final issue in issues)
      if (!issue.isError) issue,
  ];

  /// Nombre total d'appels API relevés.
  int get apiCallsCount =>
      screens.fold(0, (sum, s) => sum + s.spec.apiCalls.length);
}

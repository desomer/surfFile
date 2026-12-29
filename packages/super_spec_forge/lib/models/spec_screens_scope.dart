/// Présence d'écrans et de parcours dans un projet ou une feature
/// ([SpecScreensScope]).
library;

/// Indique si des écrans sont à concevoir.
enum SpecScreensScope {
  /// Pas encore déclaré.
  undecided('À préciser'),

  /// Des écrans sont à concevoir.
  inScope('Avec écrans'),

  /// Aucun écran (service, API, traitement).
  outOfScope('Sans écran');

  const SpecScreensScope(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Lit un périmètre ; une valeur absente ou inconnue revient à [undecided].
  static SpecScreensScope fromJson(Object? raw) =>
      SpecScreensScope.values.where((value) => value.name == raw).firstOrNull ??
      undecided;
}

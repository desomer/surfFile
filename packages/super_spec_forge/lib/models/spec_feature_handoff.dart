/// Relais d'une feature entre métiers : qui a la main
/// ([SpecFeatureHandoff], [SpecFeatureHandoffStep]).
///
/// Le relais est indicatif : il ne modifie ni le statut de la feature ni les
/// droits d'édition.
library;

import 'package:flutter/foundation.dart';

import 'spec_forge_prism.dart';

/// Position d'une feature dans le relais Produit → Architecte → Dev.
enum SpecFeatureHandoffStep {
  /// Produit spécifie la feature.
  product('Produit', 'à Produit', SpecForgeRole.product),

  /// L'architecte la conçoit.
  architect('Architecte', 'à l’Architecte', SpecForgeRole.architect),

  /// Le développeur la reçoit.
  dev('Dev', 'au Dev', SpecForgeRole.dev),

  /// Le développeur l'a prise en charge.
  taken('Prise en charge', 'au Dev', null);

  const SpecFeatureHandoffStep(this.label, this.recipient, this.role);

  /// Libellé court.
  final String label;

  /// Libellé précédé de sa préposition (« Transmettre … »).
  final String recipient;

  /// Rôle qui a la main, ou `null` une fois la feature prise en charge.
  final SpecForgeRole? role;

  /// Position suivante, ou `null` à la fin du relais.
  SpecFeatureHandoffStep? get next =>
      index + 1 < values.length ? values[index + 1] : null;

  /// Position précédente, ou `null` au début du relais.
  SpecFeatureHandoffStep? get previous => index > 0 ? values[index - 1] : null;
}

/// État du relais d'une feature ; à [SpecFeatureHandoffStep.product] par défaut.
@immutable
class SpecFeatureHandoff {
  /// Crée un état de relais.
  const SpecFeatureHandoff({
    this.step = SpecFeatureHandoffStep.product,
    this.updatedAt,
  });

  /// Lit un relais ; une valeur absente ou inconnue revient à [initial], ce qui
  /// couvre les projets enregistrés avant son introduction.
  factory SpecFeatureHandoff.fromJson(Object? raw) {
    if (raw is! Map) return initial;
    final step = SpecFeatureHandoffStep.values
        .where((value) => value.name == raw['step'])
        .firstOrNull;
    if (step == null) return initial;
    final updatedAt = raw['updatedAt'];
    return SpecFeatureHandoff(
      step: step,
      updatedAt: updatedAt is String ? DateTime.tryParse(updatedAt) : null,
    );
  }

  /// Relais jamais transmis.
  static const SpecFeatureHandoff initial = SpecFeatureHandoff();

  /// Position courante.
  final SpecFeatureHandoffStep step;

  /// Date UTC de la dernière transmission.
  final DateTime? updatedAt;

  /// Vrai si le relais n'a jamais été utilisé (rien à enregistrer).
  bool get isInitial => this == initial;

  /// Sérialise en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'step': step.name,
    if (updatedAt != null) 'updatedAt': updatedAt!.toUtc().toIso8601String(),
  };

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecFeatureHandoff &&
          other.step == step &&
          other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(step, updatedAt);
}

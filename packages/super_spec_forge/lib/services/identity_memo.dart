/// Mémorisation d'un calcul tant que ses entrées sont les mêmes instances
/// ([IdentityMemo]).
library;

/// Garde le dernier résultat d'une analyse coûteuse.
///
/// Les modèles étant immuables, une entrée inchangée est la même instance : la
/// comparer par identité suffit et ne coûte rien, même sur un gros projet.
class IdentityMemo<T> {
  List<Object?>? _inputs;
  late T _value;

  /// Résultat de [compute], recalculé seulement si une des [inputs] a changé.
  T resolve(List<Object?> inputs, T Function() compute) {
    final previous = _inputs;
    if (previous != null && _sameInstances(previous, inputs)) return _value;
    final value = compute();
    _inputs = List<Object?>.of(inputs);
    return _value = value;
  }

  static bool _sameInstances(List<Object?> a, List<Object?> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (!identical(a[i], b[i])) return false;
    }
    return true;
  }
}

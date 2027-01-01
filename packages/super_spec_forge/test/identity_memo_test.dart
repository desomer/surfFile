/// Une analyse n'est refaite que si ses entrées ont changé.
library;

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/services/identity_memo.dart';

void main() {
  test('recalcule seulement quand une entrée change d’instance', () {
    final memo = IdentityMemo<int>();
    var runs = 0;
    int compute() => ++runs;
    final project = Object();

    expect(memo.resolve([project, null], compute), 1);
    expect(memo.resolve([project, null], compute), 1);
    expect(memo.resolve([project, Object()], compute), 2);
    expect(memo.resolve([Object(), null], compute), 3);
  });

  test('un résultat nul est mémorisé, un échec ne l’est pas', () {
    final memo = IdentityMemo<int?>();
    var runs = 0;
    final input = [Object()];
    expect(
      () => memo.resolve(input, () => throw StateError('échec')),
      throwsStateError,
    );
    for (var i = 0; i < 2; i++) {
      memo.resolve(input, () {
        runs++;
        return null;
      });
    }
    expect(runs, 1);
  });
}

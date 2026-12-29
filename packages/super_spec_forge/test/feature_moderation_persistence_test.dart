/// Tests de persistance du registre de modération propre à chaque feature.
library;

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

ReverseSpecModerationRegistry _registry(
  String id, {
  ReverseSpecModerationStatus status = ReverseSpecModerationStatus.pendingReview,
}) => ReverseSpecModerationRegistry.fromEntries([
  ReverseSpecModerationEntry(
    artifactKind: ReverseSpecArtifactKind.requirement,
    artifactId: id,
    status: status,
    evidenceRefs: const ['lib/a.ts:1-9'],
  ),
]);

void main() {
  late Directory dir;
  setUp(() async => dir = await Directory.systemTemp.createTemp('moder_'));
  tearDown(() => dir.delete(recursive: true));

  Future<SpecForgeProject> reload(SpecForgeProject project) async {
    await SpecProjectStore(dir).saveProject(project);
    return (await SpecProjectStore(dir).loadProject(project.id))!;
  }

  test('le registre de chaque feature survit aux enregistrements', () async {
    final base = SpecForgeProject.fromIdea(idea: 'x', name: 'OMS', id: 'p');
    final init = base.initiatives.first;
    final seed = init.features.first;
    final first = _registry('r1');
    final second = _registry('r2', status: ReverseSpecModerationStatus.approved);
    final loaded = await reload(
      base.copyWith(
        activeFeatureId: 'f1',
        initiatives: [
          init.copyWith(
            features: [
              seed.copyWith(id: 'f1', name: 'Un', reverseSpecModeration: first),
              seed.copyWith(id: 'f2', name: 'Deux', reverseSpecModeration: second),
            ],
          ),
        ],
      ),
    );
    expect(loaded.featureById('f1')!.reverseSpecModeration, first);
    expect(loaded.featureById('f2')!.reverseSpecModeration, second);

    // Réécrire les métadonnées ne doit plus effacer le registre.
    final loadedInit = loaded.initiatives.first;
    final again = await reload(
      loaded.copyWith(
        initiatives: [
          loadedInit.copyWith(
            features: [
              for (final f in loadedInit.features)
                f.copyWith(description: 'Modifiée'),
            ],
          ),
        ],
      ),
    );
    expect(again.featureById('f1')!.description, 'Modifiée');
    expect(again.featureById('f1')!.reverseSpecModeration, first);
    expect(again.featureById('f2')!.reverseSpecModeration, second);
  });

  test('la feature initiale garde son registre, distinct du projet', () async {
    final project = SpecForgeProject.fromIdea(idea: 'x', name: 'OMS', id: 'p')
        .copyWith(
          reverseSpecModeration: _registry('projet'),
          activeFeatureReverseSpecModeration: _registry('feature'),
        );
    expect(project.hasSingleDefaultFeature, isTrue);
    final loaded = await reload(project);
    expect(loaded.reverseSpecModeration, project.reverseSpecModeration);
    expect(
      loaded.activeFeature.reverseSpecModeration,
      project.activeFeature.reverseSpecModeration,
    );

    // Une simple décision de modération suffit à déclencher l'écriture.
    final store = SpecProjectStore(dir);
    final current = (await store.loadProject('p'))!;
    await store.saveProject(
      current.copyWith(
        activeFeatureReverseSpecModeration: _registry(
          'feature',
          status: ReverseSpecModerationStatus.approved,
        ),
      ),
    );
    final approved = (await SpecProjectStore(dir).loadProject('p'))!;
    expect(approved.activeFeature.reverseSpecModeration.pendingCount, 0);
    expect(approved.activeFeature.reverseSpecModeration.isNotEmpty, isTrue);
  });
}

/// Tests unitaires et widgets du lecteur Web/WASM en lecture seule `super_designer_web`.
library;

import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:super_container_layout/super_container_layout_runtime.dart';
import 'package:super_designer_web/super_designer_web.dart';

void main() {
  test('SuperDesignerWebBundle sérialise et désérialise apparence et repositories', () {
    const repoId = '0123456789abcdef0123456789abcdef';
    final bundle = SuperDesignerWebBundle(
      appName: 'OMS Preview',
      initialLocation: '/',
      appearanceJson: <String, dynamic>{
        'version': 1,
        'mode': 'dark',
      },
      repositories: <SuperDesignerWebRepositoryPayload>[
        SuperDesignerWebRepositoryPayload(
          id: repoId,
          name: 'orders',
          document: const <String, Object?>{'title': 'Commandes clients'},
          calculatedAttributes: <CalculatedAttributeDefinition>[
            CalculatedAttributeDefinition(
              name: 'upperTitle',
              code: 'return String(doc.title || "").toUpperCase();',
            ),
          ],
          jsonSchema: const <String, Object?>{
            'type': 'object',
            'properties': <String, Object?>{
              'title': <String, Object?>{'type': 'string'},
            },
          },
        ),
      ],
    );

    final roundTripped = SuperDesignerWebBundle.fromJson(
      bundle.toJson().map((k, v) => MapEntry(k, v)),
    );

    expect(roundTripped.appName, 'OMS Preview');
    expect(roundTripped.initialLocation, '/');
    expect(roundTripped.repositories, hasLength(1));
    expect(roundTripped.repositories.single.id, repoId);
    expect(
      roundTripped.repositories.single.document['title'],
      'Commandes clients',
    );
    expect(
      roundTripped.repositories.single.calculatedAttributes.single.name,
      'upperTitle',
    );
    expect(roundTripped.repositories.single.jsonSchema, isNotNull);
  });

  testWidgets(
    'SuperDesignerWebApp rend en lecture seule en mémoire sans bannière ni raccourcis Fx',
    (tester) async {
      const repoId = '0123456789abcdef0123456789abcdef';
      final appearance = Appearance()
          .withLayout(
            'mainLayout',
            const SuperLayoutConfig(
              placements: <SuperLayoutZone, List<String>>{
                SuperLayoutZone.center: <String>['title_value'],
              },
              slotTypes: <String, String>{'title_value': 'Value'},
            ),
          )
          .withValueComponent(
            'title_value',
            const SuperValueConfig(
              initialText: 'Texte de secours',
              binding: JsonTextBinding(
                repositoryId: repoId,
                path: 'headline',
              ),
            ),
          );

      final appearanceJson = const AppearanceCodec().toJson(appearance);
      final bundle = SuperDesignerWebBundle(
        appName: 'Demo Lecture Seule',
        appearanceJson: appearanceJson,
        repositories: const <SuperDesignerWebRepositoryPayload>[
          SuperDesignerWebRepositoryPayload(
            id: repoId,
            name: 'demo',
            document: <String, Object?>{'headline': 'Bonjour depuis la mémoire'},
          ),
        ],
      );

      await tester.pumpWidget(SuperDesignerWebApp(initialBundle: bundle));
      await tester.pumpAndSettle();

      // La donnée du repository en mémoire est bien affichée.
      expect(find.text('Bonjour depuis la mémoire'), findsOneWidget);

      // Aucune barre d'outils flottante ni raccourci éditeur monté.
      expect(find.byType(FloatingAppearanceToolbar), findsNothing);
      expect(find.byType(FloatingRepositoryShortcut), findsNothing);

      // Appuyer sur F1 ou F2 ne bascule pas en mode édition ni n'ouvre le chat IA.
      await tester.sendKeyEvent(LogicalKeyboardKey.f1);
      await tester.pumpAndSettle();
      await tester.sendKeyEvent(LogicalKeyboardKey.f2);
      await tester.pumpAndSettle();

      final scope = tester.widget<StyleEditScope>(find.byType(StyleEditScope));
      expect(scope.notifier!.value, isFalse);
      expect(find.text('Bonjour depuis la mémoire'), findsOneWidget);
    },
  );

  testWidgets(
    'SuperDesignerWebApp recharge le bundle à chaud lors d’une nouvelle version',
    (tester) async {
      const repoId = '0123456789abcdef0123456789abcdef';
      SuperDesignerWebBundle buildBundle(String text) {
        final appearance = Appearance()
            .withLayout(
              'mainLayout',
              const SuperLayoutConfig(
                placements: <SuperLayoutZone, List<String>>{
                  SuperLayoutZone.center: <String>['title_value'],
                },
                slotTypes: <String, String>{'title_value': 'Value'},
              ),
            )
            .withValueComponent(
              'title_value',
              SuperValueConfig(
                initialText: 'Fallback',
                binding: JsonTextBinding(
                  repositoryId: repoId,
                  path: 'headline',
                ),
              ),
            );
        return SuperDesignerWebBundle(
          appName: 'Live Sync Test',
          appearanceJson: const AppearanceCodec().toJson(appearance),
          repositories: <SuperDesignerWebRepositoryPayload>[
            SuperDesignerWebRepositoryPayload(
              id: repoId,
              name: 'demo',
              document: <String, Object?>{'headline': text},
            ),
          ],
        );
      }

      var currentVersion = 1;
      var currentHeadline = 'Version 1';
      final versionController = StreamController<int>.broadcast();
      final mockClient = MockClient((request) async {
        final payload = buildBundle(currentHeadline).toJson();
        return http.Response(
          jsonEncode(payload),
          200,
          headers: <String, String>{
            'content-type': 'application/json',
            'x-bundle-version': '$currentVersion',
          },
        );
      });

      await tester.pumpWidget(
        SuperDesignerWebApp(
          bundleUri: Uri.parse('http://127.0.0.1:9999/api/app/bundle'),
          httpClient: mockClient,
          versionUpdates: versionController.stream,
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Version 1'), findsOneWidget);

      currentVersion = 2;
      currentHeadline = 'Version 2 en direct';
      versionController.add(2);
      await tester.pumpAndSettle();

      expect(find.text('Version 2 en direct'), findsOneWidget);
      expect(find.text('Version 1'), findsNothing);

      await versionController.close();
    },
  );
}

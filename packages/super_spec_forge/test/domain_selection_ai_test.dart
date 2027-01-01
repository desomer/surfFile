import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

BusinessObjectSpec _object(String id, String name, {String? ref}) =>
    BusinessObjectSpec(
      id: id,
      name: name,
      technicalName: name,
      attributes: [
        BusinessAttribute(id: '$id-id', name: 'id'),
        if (ref != null)
          BusinessAttribute(
            id: '$id-ref',
            name: 'lien',
            type: BusinessAttributeType.reference,
            referenceObjectId: ref,
          ),
      ],
    );

SpecForgeProject _project(
  String id,
  List<BusinessObjectSpec> objects, {
  Map<String, ImplementationState> states = const {},
}) => SpecForgeProject(
  id: id,
  name: 'Projet $id',
  initialIdea: 'Idée',
  createdAt: DateTime.utc(2026),
  updatedAt: DateTime.utc(2026),
  businessObjects: objects,
).copyWith(implementationStates: states);

/// Ventes : Commande, Facture (→ Commande) et Client, avec un cas d'usage et
/// deux routes dont une seule concerne Commande.
DomainCatalog _catalog() {
  final source = _project('source', [
    _object('o1', 'Commande'),
    _object('o2', 'Facture', ref: 'o1'),
    _object('o3', 'Client'),
  ]);
  final catalog = SpecDesignPromoter.promote(
    project: source,
    catalog: DomainCatalog(
      domains: [
        FunctionalDomain(id: 'sales', domainCode: 'sales', name: 'Ventes'),
      ],
    ),
    choices: [
      for (final object in source.businessObjects)
        ObjectPromotionChoice(
          objectId: object.id,
          domainId: 'sales',
          contractType: 'model',
        ),
    ],
  ).updatedCatalog;
  var inbound = DomainInboundEndpoints.parse(
    'rest:\n  POST /commandes:\n  GET /meteo:\n',
  );
  final route = inbound.roots.single.children.first;
  inbound = inbound.withDetails(
    route.id,
    (inbound.details[route.id] ?? EndpointDetails()).copyWith(
      linkedUseCaseIds: const ['uc1'],
    ),
  );
  return catalog.copyWith(
    domains: [
      catalog.domains.single.copyWith(
        inboundEndpoints: inbound,
        useCaseOrchestration: UseCaseOrchestrationSpec(
          useCases: [
            ApplicationUseCaseSpec(
              id: 'uc1',
              code: 'UC-001',
              name: 'PasserCommande',
              targetAggregate: 'Commande',
            ),
            ApplicationUseCaseSpec(
              id: 'uc2',
              code: 'UC-002',
              name: 'InscrireClient',
              targetAggregate: 'Client',
            ),
          ],
        ),
      ),
    ],
  );
}

DomainEntryKey _key(DomainCatalog catalog, String name) => (
  domainId: 'sales',
  entryId: SpecDesignPromoter.findExistingEntry(
    catalog.domains.single.contracts,
    name,
  )!.id,
);

/// Service IA qui rend les réponses préparées, et garde les prompts reçus.
class _FakeAi implements SpecAiService {
  final prompts = <String>[];
  final answers = <Map<String, Object?>>[];

  /// Retient la réponse tant qu'il n'est pas terminé.
  Completer<void>? gate;

  @override
  Stream<GeminiStreamEvent> streamTurn({
    required SpecForgeStage stage,
    required String prompt,
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
    List<Map<String, Object?>>? conversationContents,
    bool enforceJsonResponse = true,
    String? systemInstructionOverride,
    String? staticGuideOverride,
  }) async* {
    prompts.add(prompt);
    await gate?.future;
    if (answers.isEmpty) throw StateError('service indisponible');
    final text = jsonEncode(answers.removeAt(0));
    yield GeminiStreamEvent(
      deltaText: text,
      accumulatedText: text,
      isDone: true,
      usedContextCache: false,
    );
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

Map<String, Object?> _answer(String message, Map<String, String> objects) => {
  'message': message,
  'specPatch': {
    'objects': [
      for (final MapEntry(:key, :value) in objects.entries)
        {'ref': key, 'reason': value},
    ],
    'features': <Object?>[],
  },
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('le prompt décrit le patrimoine, sans ce que le projet a déjà', () {
    final catalog = _catalog();
    final prompt = DomainSelectionAiAgent.buildPrompt(
      need: 'Gérer les retours',
      choices: DomainSelectionChoices.of(
        catalog,
        present: {_key(catalog, 'Client')},
      ),
    );
    expect(prompt, contains('Gérer les retours'));
    expect(prompt, contains('"ref":"O1"'));
    expect(prompt, contains('"technicalName":"Facture"'));
    expect(prompt, contains('"attributes":["id","lien"]'));
    expect(prompt, isNot(contains('"Client"')));
  });

  test('ignore les références inventées et les réponses mal formées', () {
    final catalog = _catalog();
    final choices = DomainSelectionChoices.of(catalog);
    final proposal = DomainSelectionAiAgent.parse(
      message: ' Voici ',
      patch: {
        'objects': [
          {'ref': 'o1', 'reason': ' À faire évoluer '},
          'O2',
          {'ref': 'O99', 'reason': 'inventé'},
          {'reason': 'sans référence'},
          42,
        ],
        'features': 'aucune',
      },
      choices: choices,
    );
    expect(proposal.message, 'Voici');
    expect(proposal.objects, {
      _key(catalog, 'Commande'): 'À faire évoluer',
      _key(catalog, 'Facture'): '',
    });
    expect(proposal.features, isEmpty);
    expect(
      DomainSelectionAiAgent.parse(
        message: '',
        patch: null,
        choices: choices,
      ).objects,
      isEmpty,
    );
  });

  testWidgets('proposer, ajuster, reproposer, arrêter, échouer', (
    tester,
  ) async {
    Finder key(String value) => find.byKey(ValueKey(value));
    await tester.binding.setSurfaceSize(const Size(1280, 1000));
    addTearDown(() => tester.binding.setSurfaceSize(null));
    SharedPreferences.setMockInitialValues({});
    final ai = _FakeAi();
    late SpecForgeController controller;
    await tester.runAsync(() async {
      final root = Directory.systemTemp.createTempSync('domain_proposal_');
      controller = SpecForgeController(
        store: SpecProjectStore(root),
        domainCatalogStore: DomainCatalogStore(root),
        aiService: ai,
      );
      await controller.updateDomainCatalog(_catalog());
    });
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(home: Scaffold(body: IdeaLauncherView(controller: controller))),
    );
    await tester.pumpAndSettle();
    await tester.ensureVisible(key('idea-launcher-from-domains-btn'));
    await tester.tap(key('idea-launcher-from-domains-btn'));
    await tester.pumpAndSettle();
    Future<void> propose() async {
      await tester.tap(key('project-from-domains-propose'));
      await tester.pumpAndSettle();
    }

    String status() =>
        tester.widget<Text>(key('project-from-domains-proposal')).data!;
    bool enabled(String value) =>
        tester.widget<ButtonStyleButton>(key(value)).enabled;

    // Le client est choisi à la main.
    expect(enabled('project-from-domains-propose'), isFalse);
    await tester.tap(find.text('Client'));
    await tester.enterText(
      key('project-from-domains-need'),
      'Gérer les retours',
    );
    await tester.pumpAndSettle();

    ai.answers.add(
      _answer('Je propose la facture.', {
        'O2': 'Porte le remboursement',
        'O3': 'Demande le retour',
      }),
    );
    await propose();
    expect(ai.prompts.single, contains('Gérer les retours'));
    expect(status(), 'Je propose la facture.');
    expect(find.text('IA : Porte le remboursement'), findsOneWidget);
    // Facture entraîne Commande, qu'elle référence.
    expect(find.text('3 objets, dont 0 existant'), findsOneWidget);

    // Reproposer remplace la facture, pas le client choisi à la main.
    ai.answers.add(_answer('Plutôt rien.', const {}));
    await propose();
    expect(find.text('1 objet, dont 0 existant'), findsOneWidget);

    // Arrêter ignore la réponse qui arrive ensuite.
    final gate = ai.gate = Completer<void>();
    ai.answers.add(_answer('Trop tard.', {'O1': 'x'}));
    await tester.tap(key('project-from-domains-propose'));
    await tester.pump();
    expect(enabled('project-from-domains-next'), isFalse);
    await tester.tap(key('project-from-domains-stop'));
    await tester.pump();
    gate.complete();
    await tester.pumpAndSettle();
    expect(status(), 'Plutôt rien.');
    expect(find.text('1 objet, dont 0 existant'), findsOneWidget);

    // Une panne laisse la sélection et la saisie intactes.
    ai.gate = null;
    ai.answers.clear();
    await propose();
    expect(status(), contains('service indisponible'));
    expect(find.text('1 objet, dont 0 existant'), findsOneWidget);

    // Le besoin est repris à l'étape Évolution.
    await tester.tap(key('project-from-domains-next'));
    await tester.pumpAndSettle();
    expect(find.text('Gérer les retours'), findsOneWidget);
  });
}

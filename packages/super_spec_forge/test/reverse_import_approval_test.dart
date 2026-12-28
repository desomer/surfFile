/// Tests de l'accord demandé dans SpecForge avant un import Reverse Spec lancé
/// par MCP.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _NoopAiService implements SpecAiService {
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
  }) => const Stream<GeminiStreamEvent>.empty();

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

final Map<String, Object?> _files = {
  'index.json': jsonEncode({
    'audit': {'repository': 'shop', 'status': 'complete'},
    'domains': [
      {'id': 'dom-shop', 'name': 'Boutique'},
    ],
    'initiatives': [
      {'id': 'init-shop', 'name': 'Vendre'},
    ],
    'boundedContexts': [
      {
        'id': 'bc-order',
        'slug': 'order',
        'name': 'Commandes',
        'domainIds': ['dom-shop'],
        'contextFilePath': 'bounded-contexts/order.json',
        'status': 'complete',
      },
    ],
  }),
  'bounded-contexts/order.json': jsonEncode({
    'audit': {'boundedContextId': 'bc-order', 'slug': 'order'},
    'features': [
      {'id': 'feat-order', 'name': 'Commander', 'initiativeId': 'init-shop'},
    ],
    'businessObjects': [
      {
        'id': 'obj-order',
        'name': 'Commande',
        'technicalNames': ['Order'],
        'kind': 'aggregateRoot',
        'attributes': ['id'],
      },
    ],
  }),
};

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late SpecForgeController spec;
  late SpecMcpServerController mcp;
  late ReverseImportApprovalController approvals;

  void build({
    Duration timeout = const Duration(minutes: 10),
    Duration replyDelay = const Duration(seconds: 25),
    bool confirm = true,
  }) {
    SharedPreferences.setMockInitialValues(const <String, Object>{});
    // Un espace temporaire : ne jamais écrire dans celui de l'utilisateur.
    final workspace = Directory.systemTemp.createTempSync('approval_ws_');
    spec = SpecForgeController(
      store: SpecProjectStore(workspace),
      aiService: _NoopAiService(),
    );
    approvals = ReverseImportApprovalController(
      timeout: timeout,
      replyDelay: replyDelay,
    );
    mcp = SpecMcpServerController(
      specController: spec,
      persist: false,
      approvals: approvals,
      initialConfig: SpecMcpServerConfig(
        allowReverseAutomationTools: true,
        confirmReverseImports: confirm,
      ),
    );
    addTearDown(() {
      mcp.dispose();
      spec.dispose();
      workspace.deleteSync(recursive: true);
    });
  }

  Future<VibeToolResult> import([Map<String, Object?>? arguments]) =>
      mcp.invokeTool(
        'import_reverse_spec_bundle',
        arguments: arguments ?? {'files': _files},
      );
  Map<String, Object?> data(VibeToolResult result) =>
      (result.data as Map).cast<String, Object?>();

  /// Attend que l'import soit présenté à l'utilisateur.
  Future<ReverseImportApprovalTicket> asked() async {
    while (approvals.current == null) {
      await Future<void>.delayed(const Duration(milliseconds: 2));
    }
    return approvals.current!;
  }

  test('rien n’est enregistré avant l’accord', () async {
    build();
    approvals.attachHost();
    final pending = import();
    final ticket = await asked();
    expect(spec.project, isNull);
    await approvals.accept(ticket.id);
    final result = await pending;
    expect(result.isError, isFalse);
    expect(data(result)['approvalStatus'], 'accepted');
    expect(data(result)['projectId'], spec.project!.id);
  });

  test('un refus renvoie le commentaire et le rapport à l’IA', () async {
    build();
    approvals.attachHost();
    final pending = import();
    approvals.reject((await asked()).id, comment: 'Il manque les clients.');
    final result = await pending;
    expect(result.isError, isTrue);
    expect(data(result)['userComment'], 'Il manque les clients.');
    expect(data(result)['correctionReport'], contains('Corrige l’audit'));
    expect(spec.project, isNull);
  });

  test('sans réponse, l’import est annulé', () async {
    build(timeout: const Duration(milliseconds: 30));
    approvals.attachHost();
    final result = await import();
    expect(data(result)['approvalStatus'], 'expired');
    expect(spec.project, isNull);
    expect(approvals.current, isNull);
  });

  test('un client pressé reprend la demande sans doublon', () async {
    build(replyDelay: const Duration(milliseconds: 30));
    approvals.attachHost();
    final first = await import();
    expect(first.isError, isFalse);
    expect(data(first)['approvalStatus'], 'awaitingUserApproval');
    expect(data(first)['imported'], isFalse);
    final id = data(first)['approvalId']! as String;
    final again = await import({'approvalId': id});
    expect(data(again)['approvalStatus'], 'awaitingUserApproval');
    expect(approvals.current!.id, id);
    await approvals.accept(id);
    final done = await import({'approvalId': id});
    expect(data(done)['imported'], isTrue);
    expect(spec.recentProjects, hasLength(1));
    expect((await import({'approvalId': 'inconnu'})).isError, isTrue);
  });

  test('une nouvelle demande du même audit remplace la précédente', () async {
    build();
    approvals.attachHost();
    final first = import();
    final old = await asked();
    final second = import();
    expect(data(await first)['approvalStatus'], 'superseded');
    final next = await asked();
    expect(next.id, isNot(old.id));
    expect(await approvals.accept(old.id), isNull);
    await approvals.accept(next.id);
    expect(data(await second)['imported'], isTrue);
  });

  test('sans fenêtre l’import est bloqué, sauf réglage désactivé', () async {
    build();
    final blocked = await import();
    expect(blocked.isError, isTrue);
    expect(spec.project, isNull);
    await mcp.setConfirmReverseImports(false);
    expect((await import()).isError, isFalse);
    expect(spec.project, isNotNull);
  });

  test('le réglage est actif par défaut et conservé', () {
    expect(SpecMcpServerConfig.fromJson(const {}).confirmReverseImports, isTrue);
    expect(
      SpecMcpServerConfig.fromJson(
        SpecMcpServerConfig(confirmReverseImports: false).toJson(),
      ).confirmReverseImports,
      isFalse,
    );
  });

  group('Fenêtre', () {
    final dialog = find.byKey(const ValueKey('reverse-import-approval-dialog'));

    Future<ReverseImportApprovalTicket> ask(
      WidgetTester tester, {
      Future<Map<String, Object?>> Function()? onAccepted,
    }) async {
      final bundle = ReverseSpecBundleLoader.loadFromInMemoryFiles(
        _files.cast<String, String>(),
      );
      final ticket = approvals.submit(
        bundle: bundle,
        plan: ReverseSpecProjectImporter.buildDefaultPlan(
          bundle,
          selectedBoundedContextIds: const {'bc-order'},
        ),
        options: const ReverseSpecImportOptions(),
        existingProject: null,
        onAccepted: (_) async =>
            await onAccepted?.call() ?? {'projectName': 'Boutique'},
      );
      await tester.pumpAndSettle();
      return ticket;
    }

    Future<void> show(WidgetTester tester, {Duration? timeout}) async {
      tester.view.physicalSize = const Size(1100, 1000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      approvals = ReverseImportApprovalController(
        timeout: timeout ?? const Duration(minutes: 10),
      );
      await tester.pumpWidget(
        MaterialApp(
          home: ReverseImportApprovalHost(
            approvals: approvals,
            child: const Scaffold(body: Text('Accueil')),
          ),
        ),
      );
    }

    testWidgets('s’ouvre seule, montre le contrôle et accepte', (tester) async {
      await show(tester);
      expect(dialog, findsNothing);
      var imported = 0;
      await ask(
        tester,
        onAccepted: () async {
          imported++;
          return {'projectName': 'Boutique'};
        },
      );
      expect(dialog, findsOneWidget);
      expect(find.text('Contrôle avant import'), findsOneWidget);
      expect(find.text('1 objet(s) métier ajouté(s)'), findsOneWidget);
      expect(imported, 0);
      await tester.tap(
        find.byKey(const ValueKey('reverse-import-approval-accept')),
      );
      await tester.pumpAndSettle();
      expect(imported, 1);
      expect(dialog, findsNothing);
      expect(find.text('Import terminé : « Boutique ».'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('refuse avec un commentaire', (tester) async {
      await show(tester);
      final ticket = await ask(tester);
      await tester.enterText(
        find.byKey(const ValueKey('reverse-import-approval-comment')),
        'Trop de features.',
      );
      await tester.tap(
        find.byKey(const ValueKey('reverse-import-approval-reject')),
      );
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(ticket.status, ReverseImportApprovalStatus.rejected);
      expect((await ticket.outcome).comment, 'Trop de features.');
    });

    testWidgets('se ferme à l’expiration, et suit une demande remplacée', (
      tester,
    ) async {
      await show(tester, timeout: const Duration(minutes: 1));
      final first = await ask(tester);
      final second = await ask(tester);
      expect(first.status, ReverseImportApprovalStatus.superseded);
      expect(dialog, findsOneWidget);
      await tester.pump(const Duration(minutes: 1));
      await tester.pumpAndSettle();
      expect(second.status, ReverseImportApprovalStatus.expired);
      expect(dialog, findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

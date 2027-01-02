import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemoryStore extends SpecProjectStore {
  _MemoryStore() : super(Directory('memory_rule_detail_store'));

  final Map<String, SpecForgeProject> _projects = {};

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<String?> getLastActiveProjectId() async => null;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {}
}

void main() {
  BusinessRuleSpec sampleRule({
    String detailedSpec = '',
    List<VibeChatAttachment> attachments = const <VibeChatAttachment>[],
  }) => BusinessRuleSpec(
    id: 'rule_1',
    code: 'RG-001',
    title: 'Montant positif',
    description: 'Une commande doit avoir un montant strictement positif',
    detailedSpec: detailedSpec,
    detailAttachments: attachments,
  );

  final png = VibeChatAttachment.image(
    name: 'schema.png',
    bytes: Uint8List.fromList(<int>[0x89, 0x50, 0x4E, 0x47, 1, 2, 3]),
  );
  final xlsx = VibeChatAttachment(
    name: 'calcul.xlsx',
    mimeType:
        'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet',
    bytes: Uint8List.fromList(<int>[0x50, 0x4B, 3, 4, 9, 9]),
    textContent: '## Feuille : Tarifs\n\n| A | B |\n| --- | --- |\n| 1 | 2 |',
  );

  group('BusinessRuleSpec · règle détaillée', () {
    test('JSON round-trip preserves detail, attachments bytes and chat', () {
      final rule =
          sampleRule(
            detailedSpec: '# Objectif\n\n![](attachment:schema.png)',
            attachments: <VibeChatAttachment>[png, xlsx],
          ).copyWith(
            detailChatMessages: <SpecChatMessage>[
              SpecChatMessage(id: 'm1', isUser: true, text: 'Rédige'),
            ],
          );
      expect(rule.hasDetail, isTrue);

      final decoded = BusinessRuleSpec.fromJson(
        jsonDecode(jsonEncode(rule.toJson())) as Map<String, Object?>,
      );
      expect(decoded, rule);
      expect(decoded.detailAttachments[0].bytes, png.bytes);
      expect(decoded.detailAttachments[1].bytes, xlsx.bytes);
      expect(decoded.detailAttachments[1].textContent, xlsx.textContent);
      expect(decoded.detailChatMessages.single.text, 'Rédige');
    });

    test('toJson omits empty detail fields', () {
      final json = sampleRule().toJson();
      expect(json.containsKey('detailedSpec'), isFalse);
      expect(json.containsKey('detailAttachments'), isFalse);
      expect(json.containsKey('detailChatMessages'), isFalse);
    });

    test('toAiJson truncates detail and lists attachment names only', () {
      final rule = sampleRule(
        detailedSpec: 'x' * 50,
        attachments: <VibeChatAttachment>[xlsx],
      );
      final ai = rule.toAiJson(maxDetailChars: 10);
      final encoded = jsonEncode(ai);
      expect(encoded, contains('calcul.xlsx'));
      expect(encoded, isNot(contains('bytesBase64')));
      expect(encoded, isNot(contains('detailChatMessages')));
      expect(encoded, isNot(contains('x' * 11)));
    });
  });

  group('BusinessRuleDetailAiAgent.applyPatch', () {
    test('replaces detailedSpec and ignores blank values', () {
      final rule = sampleRule(detailedSpec: 'Ancien');
      final applied = BusinessRuleDetailAiAgent.applyPatch(rule, {
        'detailedSpec': '# Nouveau\n\nContenu\n',
      });
      expect(applied.hasChanges, isTrue);
      expect(applied.rule.detailedSpec, '# Nouveau\n\nContenu');

      final unchanged = BusinessRuleDetailAiAgent.applyPatch(rule, {
        'detailedSpec': '   ',
      });
      expect(unchanged.hasChanges, isFalse);
      expect(unchanged.rule.detailedSpec, 'Ancien');
    });
  });

  test('SpecPatchApplier keeps detail fields when AI rewrites a rule', () {
    final now = DateTime(2026, 1, 1);
    final project = SpecForgeProject(
      id: 'p',
      name: 'P',
      initialIdea: 'Idée',
      createdAt: now,
      updatedAt: now,
      businessRules: <BusinessRuleSpec>[
        sampleRule(
          detailedSpec: '# Détail',
          attachments: <VibeChatAttachment>[xlsx],
        ),
      ],
    );
    final result = SpecPatchApplier.apply(project, {
      'businessRules': [
        {
          'id': 'rule_1',
          'code': 'RG-001',
          'title': 'Montant strictement positif',
        },
      ],
    });
    final rule = result.project.businessRules.single;
    expect(rule.title, 'Montant strictement positif');
    expect(rule.detailedSpec, '# Détail');
    expect(rule.detailAttachments.single.name, 'calcul.xlsx');
  });

  group('Dialogue « Règle détaillée »', () {
    setUp(() {
      SharedPreferences.setMockInitialValues(<String, Object>{});
    });

    testWidgets(
      'opens from the rule card, edits Markdown with preview and attachments',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 1100);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime(2026, 1, 1);
        final store = _MemoryStore();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(
            SpecForgeProject(
              id: 'proj_rule_detail',
              name: 'Projet',
              initialIdea: 'Gestion de commandes',
              createdAt: now,
              updatedAt: now,
              businessRules: <BusinessRuleSpec>[sampleRule()],
            ),
          );
          await controller.openProject('proj_rule_detail');
        });

        final prism = SpecForgePrismController(persist: false);
        addTearDown(prism.dispose);
        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prism,
              child: Scaffold(
                body: BusinessRulesEditorView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Panneau étroit : le titre garde sa propre ligne sous les pastilles.
        tester.view.physicalSize = const Size(760, 1100);
        await tester.pumpAndSettle();
        expect(
          tester.getSize(find.text('Montant positif')).height,
          lessThan(30),
        );
        tester.view.physicalSize = const Size(1600, 1100);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('rule-detail-open-rule_1')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('rule-detail-dialog')),
          findsOneWidget,
        );
        expect(
          find.text('Règle détaillée · RG-001 — Montant positif'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rule-detail-chat-pane')),
          findsOneWidget,
        );
        await tester.tap(find.byKey(const ValueKey('rule-detail-close')));
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('rule-detail-dialog')), findsNothing);

        // Réouverture avec un sélecteur de fichiers factice.
        unawaited(
          showBusinessRuleDetailDialog(
            tester.element(find.byType(BusinessRulesEditorView)),
            controller: controller,
            ruleId: 'rule_1',
            pickAttachments: () async => <VibeChatAttachment>[png],
          ),
        );
        await tester.pumpAndSettle();

        // Saisie Markdown + mise en forme depuis la barre d'outils.
        await tester.enterText(
          find.byKey(const ValueKey('rule-detail-editor')),
          'Seuil',
        );
        await tester.tap(find.byKey(const ValueKey('rule-detail-tool-h2')));
        await tester.pump();
        final editor = tester.widget<TextField>(
          find.byKey(const ValueKey('rule-detail-editor')),
        );
        expect(editor.controller!.text, '## Seuil');

        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 700)),
        );
        await tester.pump(const Duration(milliseconds: 700));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 50)),
        );
        await tester.pump();
        expect(controller.businessRuleById('rule_1')!.detailedSpec, '## Seuil');

        // Import d'une pièce jointe image puis insertion dans le document.
        await tester.tap(find.byKey(const ValueKey('rule-detail-import')));
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump();
        }
        expect(
          find.byKey(const ValueKey('rule-detail-attachment-0')),
          findsOneWidget,
        );
        expect(
          controller.businessRuleById('rule_1')!.detailAttachments.single.name,
          'schema.png',
        );

        await tester.tap(
          find.byKey(const ValueKey('rule-detail-attachment-insert-0')),
        );
        await tester.pump();
        expect(
          editor.controller!.text,
          '## Seuil\n\n![schema](attachment:schema.png)\n',
        );
        expect(
          find.byKey(const ValueKey('rule-detail-preview')),
          findsOneWidget,
        );

        await tester.tap(find.byKey(const ValueKey('rule-detail-close')));
        for (var i = 0; i < 5; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 30)),
          );
          await tester.pump(const Duration(milliseconds: 100));
        }
        await tester.pump(const Duration(milliseconds: 500));
        expect(find.byKey(const ValueKey('rule-detail-dialog')), findsNothing);
        expect(
          controller.businessRuleById('rule_1')!.detailedSpec,
          '## Seuil\n\n![schema](attachment:schema.png)\n',
        );
        expect(
          find.byKey(const ValueKey('rule-detail-open-rule_1')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'BusinessRulesEditorView renders Quand/Si/Alors/Message as structured clause tiles',
      (tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final now = DateTime(2026, 1, 1);
        final store = _MemoryStore();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(
            SpecForgeProject(
              id: 'proj_rule_clauses',
              name: 'Projet clauses',
              initialIdea: 'Règles',
              createdAt: now,
              updatedAt: now,
              businessRules: <BusinessRuleSpec>[
                BusinessRuleSpec(
                  id: 'rule_full',
                  code: 'RG-001',
                  title: 'Interdiction de modification',
                  trigger: 'Lors de la mise à jour',
                  condition: 'enhancementDone == true',
                  effect: 'Rejeter avec erreur de conflit',
                  errorMessage: 'Commande déjà terminée.',
                ),
                BusinessRuleSpec(
                  id: 'rule_partial',
                  code: 'RG-002',
                  title: 'Calcul délai',
                  condition: 'expeditionDate != null',
                  effect: 'Calculer scheduledDate',
                ),
              ],
            ),
          );
          await controller.openProject('proj_rule_clauses');
        });

        final prism = SpecForgePrismController(persist: false);
        addTearDown(prism.dispose);
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData.dark(useMaterial3: true),
            home: SpecForgePrismScope(
              controller: prism,
              child: Scaffold(
                body: BusinessRulesEditorView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('rule-clause-rule_full-trigger')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rule-clause-rule_full-condition')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rule-clause-rule_full-effect')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rule-clause-rule_full-errorMessage')),
          findsOneWidget,
        );
        expect(find.text('Quand'), findsOneWidget);
        expect(find.text('Si'), findsNWidgets(2));
        expect(find.text('Alors'), findsNWidgets(2));
        expect(find.text('Message'), findsOneWidget);
        expect(find.text('enhancementDone == true'), findsOneWidget);
        expect(find.text('Commande déjà terminée.'), findsOneWidget);

        // Les badges courts/moyens (Quand, Si, Alors) partagent la même colonne grâce au minWidth uniforme.
        final triggerValueLeft = tester
            .getTopLeft(find.text('Lors de la mise à jour'))
            .dx;
        final conditionValueLeft = tester
            .getTopLeft(find.text('enhancementDone == true'))
            .dx;
        final effectValueLeft = tester
            .getTopLeft(find.text('Rejeter avec erreur de conflit'))
            .dx;
        final messageValueLeft = tester
            .getTopLeft(find.text('Commande déjà terminée.'))
            .dx;
        expect(conditionValueLeft, closeTo(triggerValueLeft, 0.5));
        expect(effectValueLeft, closeTo(triggerValueLeft, 0.5));
        expect(messageValueLeft, greaterThanOrEqualTo(triggerValueLeft - 0.5));

        // Les clauses vides de rule_partial ne sont pas rendues.
        expect(
          find.byKey(const ValueKey('rule-clause-rule_partial-trigger')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('rule-clause-rule_partial-errorMessage')),
          findsNothing,
        );
      },
    );
  });
}

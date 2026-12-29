import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/main.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:super_spec_forge/widgets/design/domain_contracts_editor.dart';
import 'package:super_spec_forge/widgets/spec_split_handle.dart';
import 'package:super_spec_forge/widgets/workspace/business_objects/business_object_tree_tooltip_card.dart';

void main() {
  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues(<String, Object>{});
    tempDir = await Directory.systemTemp.createTemp('ssf_prism_test_');
  });

  tearDown(() async {
    if (await tempDir.exists()) {
      await tempDir.delete(recursive: true);
    }
  });

  group('SpecForgePrism model & controller', () {
    test('defaults, matching helpers and JSON round-trip', () {
      const prism = SpecForgePrism.defaultPrism;
      expect(prism.role, SpecForgeRole.architect);
      expect(prism.roleLevel, SpecForgeRoleLevel.intermediate);
      expect(prism.infoLevel, SpecForgeInfoLevel.normal);
      expect(prism.interactionMode, SpecForgeInteractionMode.editor);
      expect(prism.canEdit, isTrue);
      expect(prism.isReadOnly, isFalse);
      expect(prism.isDefault, isTrue);
      expect(prism.showAiChat, isTrue);
      expect(prism.compactLabel, 'Architect · Normal');

      expect(prism.matchesLevel(SpecForgeInfoLevel.light), isTrue);
      expect(prism.matchesLevel(SpecForgeInfoLevel.normal), isTrue);
      expect(prism.matchesLevel(SpecForgeInfoLevel.expert), isFalse);
      expect(prism.matchesRoleLevel(SpecForgeRoleLevel.intermediate), isTrue);
      expect(prism.matchesRoleLevel(SpecForgeRoleLevel.expert), isFalse);
      expect(prism.matchesRole(const <SpecForgeRole>{}), isTrue);
      expect(prism.matchesRole(const {SpecForgeRole.architect}), isTrue);
      expect(prism.matchesRole(const {SpecForgeRole.product}), isFalse);
      expect(prism.matches(requireEdit: true), isTrue);

      final custom = prism.copyWith(
        role: SpecForgeRole.dev,
        roleLevel: SpecForgeRoleLevel.expert,
        infoLevel: SpecForgeInfoLevel.expert,
        interactionMode: SpecForgeInteractionMode.reader,
        showAiChat: false,
      );
      expect(custom.isDefault, isFalse);
      expect(custom.isReadOnly, isTrue);
      expect(custom.canEdit, isFalse);
      expect(custom.matches(requireEdit: true), isFalse);
      expect(custom.matchesRoleLevel(SpecForgeRoleLevel.expert), isTrue);
      expect(custom.compactLabel, 'Dev (Exp.) · Expert · Lecteur');
      expect(SpecForgePrism.fromJson(custom.toJson()), custom);
      expect(custom.toArchitectExpert().showAiChat, isFalse);
      expect(custom.copyWith(role: SpecForgeRole.product).showAiChat, isFalse);
      expect(
        SpecForgePrism.fromJson(<String, Object?>{'role': 'product'}).showAiChat,
        isTrue,
      );
      expect(SpecForgePrism.fromJson(null), SpecForgePrism.defaultPrism);
    });

    test('SpecForgePrismController persists and restores via SharedPreferences', () async {
      final writer = SpecForgePrismController();
      addTearDown(writer.dispose);

      writer.setRole(SpecForgeRole.product);
      writer.setRoleLevel(SpecForgeRoleLevel.expert);
      writer.setInfoLevel(SpecForgeInfoLevel.light);
      writer.setInteractionMode(SpecForgeInteractionMode.reader);
      writer.setShowAiChat(false);
      expect(writer.value, const SpecForgePrism(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.expert,
        infoLevel: SpecForgeInfoLevel.light,
        interactionMode: SpecForgeInteractionMode.reader,
        showAiChat: false,
      ));

      // Attend la fin de l'écriture asynchrone.
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final reader = SpecForgePrismController();
      addTearDown(reader.dispose);
      await reader.load();
      expect(reader.role, SpecForgeRole.product);
      expect(reader.roleLevel, SpecForgeRoleLevel.expert);
      expect(reader.infoLevel, SpecForgeInfoLevel.light);
      expect(reader.interactionMode, SpecForgeInteractionMode.reader);
      expect(reader.isReadOnly, isTrue);
      expect(reader.value.showAiChat, isFalse);

      reader.reset();
      expect(reader.isDefault, isTrue);
      expect(reader.canEdit, isTrue);
      expect(reader.value.showAiChat, isTrue);
    });

    test('restores a chat-only preference and supports older preferences',
        () async {
      SharedPreferences.setMockInitialValues(<String, Object>{
        'super_spec_forge.prism.show_ai_chat': false,
      });
      final chatOnly = SpecForgePrismController();
      addTearDown(chatOnly.dispose);
      await chatOnly.load();
      expect(chatOnly.value.showAiChat, isFalse);
      expect(chatOnly.isDefault, isFalse);

      SharedPreferences.setMockInitialValues(<String, Object>{
        'super_spec_forge.prism.interaction_mode': 'reader',
      });
      final legacy = SpecForgePrismController();
      addTearDown(legacy.dispose);
      await legacy.load();
      expect(legacy.isReadOnly, isTrue);
      expect(legacy.value.showAiChat, isTrue);
    });
  });

  group('SpecForgePrism AppBar popover & navigation views', () {
    testWidgets(
      'Chat AI toggle hides left chats and collapsed rails without losing state',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_chat_visibility',
          name: 'Chat Visibility',
          initialIdea: 'Tester la visibilité des chats',
          currentStage: SpecForgeStage.vision,
          createdAt: now,
          updatedAt: now,
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });
        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);
        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
            prismController: prismController,
            restoreLastProject: false,
            persistPageVisibility: false,
          ),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('spec-link-wizard')));
        await tester.pumpAndSettle();

        final chat = find.byType(StageAiChatPane);
        final chatState = tester.state(chat);
        final split = find.byType(SpecChatSplitRow);
        Finder workspace() {
          final row = tester.widget<Row>(
            find.descendant(of: split, matching: find.byType(Row)).first,
          );
          return find.byWidget(row.children.last);
        }
        final initialWidth = tester.getSize(workspace()).width;

        Future<void> toggleChat() async {
          await tester.tap(
            find.byKey(const ValueKey('spec-forge-prism-btn')),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('spec-forge-prism-chat-ai-toggle')),
          );
          await tester.pumpAndSettle();
          await tester.tap(
            find.byKey(const ValueKey('spec-forge-prism-close-btn')),
          );
          await tester.pumpAndSettle();
        }

        await toggleChat();
        expect(prismController.value.showAiChat, isFalse);
        expect(chat, findsNothing);
        expect(find.byType(SpecSplitHandle), findsNothing);
        expect(tester.getSize(workspace()).width, tester.getSize(split).width);
        expect(tester.getSize(workspace()).width, greaterThan(initialWidth));

        await toggleChat();
        expect(tester.state(chat), same(chatState));
        expect(tester.getSize(workspace()).width, initialWidth);

        final cycle = find.byKey(const ValueKey('spec-chat-cycle-size-btn'));
        await tester.tap(cycle);
        await tester.pumpAndSettle();
        await tester.tap(cycle);
        await tester.pumpAndSettle();
        final collapsed = find.byKey(
          const ValueKey('spec-chat-collapsed-bar'),
        );
        expect(collapsed, findsOneWidget);
        await toggleChat();
        expect(collapsed, findsNothing);
        expect(find.byType(SpecSplitHandle), findsNothing);
        await toggleChat();
        expect(collapsed, findsOneWidget);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: CompanyGlossaryView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final glossaryChat = find.byKey(
          const ValueKey('company-glossary-chat-pane'),
        );
        expect(glossaryChat, findsOneWidget);
        prismController.setShowAiChat(false);
        await tester.pumpAndSettle();
        expect(glossaryChat, findsNothing);
        expect(find.byType(SpecSplitHandle), findsNothing);
        prismController.setInteractionMode(SpecForgeInteractionMode.reader);
        prismController.setRole(SpecForgeRole.product);
        await tester.pumpAndSettle();
        expect(glossaryChat, findsNothing);
        prismController.reset();
        await tester.pumpAndSettle();
        expect(glossaryChat, findsOneWidget);
      },
    );

    testWidgets(
      'AppBar button opens popover, updates role/level live, persists and resets',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final controller = SpecForgeController(
          store: SpecProjectStore(tempDir),
        );
        addTearDown(controller.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
            restoreLastProject: false,
          ),
        );
        await tester.pumpAndSettle();

        final prismBtn = find.byKey(const ValueKey('spec-forge-prism-btn'));
        expect(prismBtn, findsOneWidget);
        expect(find.text('Architect · Normal'), findsOneWidget);

        // Ouvre le popover de prisme.
        await tester.tap(prismBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-prism-popover')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-forge-prism-reset-btn')),
          findsNothing,
        );

        // Choisit Product + Expert métier + Light + Lecteur dans le même popover.
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-prism-role-product')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-prism-role-level-expert')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-prism-level-light')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-prism-mode-reader')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Product (Exp.) · Light · Lecteur'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-forge-prism-reader-icon')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-forge-prism-reset-btn')),
          findsOneWidget,
        );

        // En mode Light sur SpecLinksView, la bannière citation est masquée et
        // les vues hors rôle Product (ex. Promouvoir les objets métier, Reverse
        // spec) sont regroupées dans la section repliée « Autres vues », tandis
        // que Gherkin (qa_wizard) et Estimation de coût IT (cost_wizard, en
        // Product Expert) restent visibles.
        expect(find.byKey(const ValueKey('spec-quote-banner')), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-prism-other-roles-section')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-qa_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-cost_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('spec-section-header-spec_promote_to_design'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-user_story_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-promote_to_design')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-link-reverse_spec')),
          findsNothing,
        );

        // En Product · Intermédiaire : Gherkin (qa_wizard) reste visible, mais
        // Estimation de coût IT (cost_wizard) est retiré du prisme principal.
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-prism-role-level-intermediate')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-link-qa_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-cost_wizard')),
          findsNothing,
        );

        // Réinitialisation -> retour à Architect · Normal (Intermédiaire) :
        // qa_wizard et cost_wizard sont tous deux visibles.
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-prism-reset-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Architect · Normal'), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-quote-banner')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-prism-other-roles-section')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-link-qa_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-cost_wizard')),
          findsOneWidget,
        );
        expect(
          find.byKey(
            const ValueKey('spec-section-header-spec_promote_to_design'),
          ),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-promote_to_design')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-link-reverse_spec')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'DesignLinksView collapses out-of-role views and lets user expand them',
      (WidgetTester tester) async {
        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);

        String? tappedId;
        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: DesignLinksView(
                  onLinkTap: (item) => tappedId = item.id,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Pour Product : Domaines et Écrans restent visibles en principal.
        expect(
          find.byKey(const ValueKey('design-link-domain_management')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('design-link-front_presentation')),
          findsOneWidget,
        );
        // Modèles & Contrats (Backend) est replié sous « Autres vues ».
        expect(
          find.byKey(const ValueKey('design-link-models_contracts')),
          findsNothing,
        );
        final otherHeader = find.byKey(
          const ValueKey('design-prism-other-roles-section'),
        );
        expect(otherHeader, findsOneWidget);

        // Dépliage : l'accès reste complet en un clic.
        await tester.ensureVisible(otherHeader);
        await tester.tap(otherHeader);
        await tester.pumpAndSettle();

        final modelsCard = find.byKey(
          const ValueKey('design-link-models_contracts'),
        );
        expect(modelsCard, findsOneWidget);
        await tester.ensureVisible(modelsCard);
        await tester.tap(modelsCard);
        expect(tappedId, 'models_contracts');

        // Passage en Expert : expose l'ID technique des sections/cartes.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            infoLevel: SpecForgeInfoLevel.expert,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('design-prism-other-roles-section')),
          findsNothing,
        );
        expect(find.textContaining('models_contracts ·'), findsOneWidget);
      },
    );
  });

  group('Key editors adapt to Light / Normal / Expert', () {
    SpecForgeProject buildSampleProject() {
      final now = DateTime(2026, 1, 1);
      return SpecForgeProject(
        id: 'proj_prism',
        name: 'Projet Prisme',
        initialIdea: 'Application de gestion de commandes clients',
        createdAt: now,
        updatedAt: now,
        vision: SpecVision(
          ideaSummary: 'Synthèse idée',
          objectives: const <String>['Objectif 1'],
          constraints: const <String>['Contrainte RGPD'],
          outOfScope: const <String>['App native watchOS'],
        ),
        cahierDesCharges: SpecCahierDesCharges(
          functionalRequirements: <FunctionalRequirement>[
            FunctionalRequirement(
              id: 'req_1',
              code: 'EXF-001',
              title: 'Créer une commande',
              description: 'Permet de saisir une nouvelle commande client',
              acceptanceCriteria: const <String>[
                'Le total TTC est recalculé',
                'Un numéro unique est attribué',
              ],
            ),
          ],
        ),
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_order',
            name: 'Commande',
            technicalName: 'order',
            description: 'Commande client',
            attributes: <BusinessAttribute>[
              BusinessAttribute(
                id: 'attr_code',
                name: 'code',
                type: BusinessAttributeType.string,
              ),
            ],
          ),
        ],
        businessRules: <BusinessRuleSpec>[
          BusinessRuleSpec(
            id: 'rule_1',
            code: 'RG-001',
            title: 'Montant positif',
            description: 'Une commande doit avoir un montant strictement positif',
            trigger: 'À la validation',
            condition: 'total <= 0',
            effect: 'Refuser la validation',
            errorMessage: 'Le montant doit être > 0',
            targetObjectIds: const <String>['obj_order'],
          ),
        ],
      );
    }

    testWidgets(
      'BusinessObjectsEditorView hides Repositories/DSL tabs in Light and restores in Normal',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final project = buildSampleProject();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: BusinessObjectsEditorView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Normal : les 3 onglets sont présents.
        expect(find.byKey(const ValueKey('spec-objects-tree-tab')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-objects-schema-tab')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('spec-objects-dsl-tab')), findsOneWidget);

        // Light : seul l'onglet Objets est visible.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('spec-objects-tree-tab')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-objects-schema-tab')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('spec-objects-dsl-tab')), findsNothing);

        // Expert : les 3 onglets reviennent proprement.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-objects-schema-tab')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('spec-objects-dsl-tab')), findsOneWidget);
      },
    );

    testWidgets(
      'BusinessRulesEditorView and SpecificationsEditorView adapt to Light / Normal / Expert',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final project = buildSampleProject();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: SpecificationsEditorView(controller: controller),
                    ),
                    Expanded(
                      child: BusinessRulesEditorView(controller: controller),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Normal : critères détaillés & clauses visibles, pas de méta Expert.
        expect(find.text('✓ Le total TTC est recalculé'), findsOneWidget);
        expect(
          find.textContaining('À la validation', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-req-expert-meta-req_1')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('rule-expert-meta-rule_1')),
          findsNothing,
        );

        // Light : critères résumés et clauses masquées.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(find.text('✓ Le total TTC est recalculé'), findsNothing);
        expect(find.text('2 critère(s) d’acceptation'), findsOneWidget);
        expect(
          find.textContaining('À la validation', findRichText: true),
          findsNothing,
        );

        // Expert : métadonnées techniques visibles.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-req-expert-meta-req_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rule-expert-meta-rule_1')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'DomainContractsEditor shows the DSL on demand in Light and hides it in Reader mode',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 800);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);
        final doc = DomainContracts.parse('models:\n  Order: model\n');

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: DomainContractsEditor(
                  document: doc,
                  onSave: (_) async {},
                  onOpen: (_) {},
                  codeFraction: DomainContractsEditor.defaultCodeFraction,
                  onCodeFractionChanged: (_) {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Normal : panneau code DSL visible, pas de barre Expert.
        expect(
          find.byKey(const ValueKey('domain-contracts-code-pane')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('domain-contracts-expert-bar')),
          findsNothing,
        );

        // Light : panneau code DSL masqué par défaut, bouton d'affichage ponctuel présent.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-contracts-code-pane')),
          findsNothing,
        );
        final toggleBtn = find.byKey(
          const ValueKey('domain-contracts-toggle-dsl-btn'),
        );
        expect(toggleBtn, findsOneWidget);

        // Clic sur "Afficher le DSL" -> affiche le panneau DSL à la demande.
        await tester.tap(toggleBtn);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-contracts-code-pane')),
          findsOneWidget,
        );

        // Expert : barre technique visible.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('domain-contracts-expert-bar')),
          findsOneWidget,
        );
        expect(find.byIcon(Icons.edit_outlined), findsWidgets);

        // Mode Lecteur : le catalogue reste visible sans éditeur ni poignée.
        final codePane = find.byKey(
          const ValueKey('domain-contracts-code-pane'),
        );
        final splitHandle = find.byKey(
          const ValueKey('domain-contracts-split-handle'),
        );
        prismController.setInteractionMode(SpecForgeInteractionMode.reader);
        await tester.pumpAndSettle();
        expect(find.byIcon(Icons.edit_outlined), findsNothing);
        expect(codePane, findsNothing);
        expect(splitHandle, findsNothing);
        expect(find.text('Order'), findsOneWidget);

        prismController.setInfoLevel(SpecForgeInfoLevel.normal);
        await tester.pumpAndSettle();
        expect(codePane, findsNothing);

        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(codePane, findsNothing);
        expect(toggleBtn, findsNothing);

        prismController.setInteractionMode(SpecForgeInteractionMode.editor);
        await tester.pumpAndSettle();
        expect(toggleBtn, findsOneWidget);
        expect(codePane, findsOneWidget);
        expect(splitHandle, findsOneWidget);
      },
    );

    testWidgets(
      'Reader mode hides create, edit and delete action icons across Spec editors',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 1200);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final project = buildSampleProject();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: Column(
                  children: [
                    Expanded(child: VisionEditorView(controller: controller)),
                    Expanded(
                      child: SpecificationsEditorView(controller: controller),
                    ),
                    Expanded(
                      child: BusinessRulesEditorView(controller: controller),
                    ),
                    Expanded(
                      child: BusinessObjectsEditorView(controller: controller),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Mode Éditeur (défaut) : boutons d'ajout, édition et suppression présents.
        expect(find.text('Éditer la synthèse'), findsOneWidget);
        expect(find.text('Ajouter module'), findsOneWidget);
        expect(find.text('Ajouter ENF'), findsOneWidget);
        expect(find.text('Ajouter EXF'), findsOneWidget);
        expect(find.text('Nouvelle règle'), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-objects-add-root')), findsOneWidget);
        expect(find.byIcon(Icons.edit_outlined), findsWidgets);
        expect(find.byIcon(Icons.delete_outline_rounded), findsWidgets);

        // Passage en mode Lecteur : toutes les actions de création/édition/suppression disparaissent.
        prismController.setInteractionMode(SpecForgeInteractionMode.reader);
        await tester.pumpAndSettle();

        expect(find.text('Éditer la synthèse'), findsNothing);
        expect(find.text('Ajouter module'), findsNothing);
        expect(find.text('Ajouter ENF'), findsNothing);
        expect(find.text('Ajouter EXF'), findsNothing);
        expect(find.text('Nouvelle règle'), findsNothing);
        expect(find.byKey(const ValueKey('spec-objects-add-root')), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);
        expect(find.byIcon(Icons.delete_outline_rounded), findsNothing);
      },
    );
  });

  group('Configuration Page en cours — Spec > Wizard de spécification', () {
    test('default visibility per profile and SharedPreferences persistence', () async {
      const descriptor = SpecForgePageVisibilityCatalog.specWizard;
      const productInter = SpecForgeProfileKey(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );
      const productExpert = SpecForgeProfileKey(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.expert,
      );
      const archiInter = SpecForgeProfileKey(
        role: SpecForgeRole.architect,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );

      final writer = SpecForgePageVisibilityController();
      addTearDown(writer.dispose);

      // Défauts cohérents par profil.
      expect(
        writer.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.stageEventStorming,
          productInter,
        ),
        isFalse,
      );
      expect(
        writer.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.stageEventStorming,
          productExpert,
        ),
        isTrue,
      );
      expect(
        writer.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.objectsDslTab,
          productExpert,
        ),
        isFalse,
      );
      expect(
        writer.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.objectsDslTab,
          archiInter,
        ),
        isTrue,
      );

      // Personnalisation + persistance.
      writer.setNotionVisible(
        descriptor: descriptor,
        profile: productInter,
        notionId: SpecWizardNotions.stageEventStorming,
        visible: true,
      );
      writer.setNotionVisible(
        descriptor: descriptor,
        profile: archiInter,
        notionId: SpecWizardNotions.aiChatPane,
        visible: false,
      );
      await Future<void>.delayed(const Duration(milliseconds: 20));

      final reader = SpecForgePageVisibilityController();
      addTearDown(reader.dispose);
      await reader.load();
      expect(
        reader.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.stageEventStorming,
          productInter,
        ),
        isTrue,
      );
      expect(
        reader.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.aiChatPane,
          archiInter,
        ),
        isFalse,
      );

      // Réinitialisation d'un seul profil puis de la page entière.
      reader.resetProfile(descriptor.pageId, productInter);
      expect(
        reader.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.stageEventStorming,
          productInter,
        ),
        isFalse,
      );
      expect(
        reader.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.aiChatPane,
          archiInter,
        ),
        isFalse,
      );

      reader.resetPage(descriptor.pageId);
      expect(
        reader.isVisibleForProfile(
          descriptor,
          SpecWizardNotions.aiChatPane,
          archiInter,
        ),
        isTrue,
      );
    });

    testWidgets(
      'AppBar gear exposes Configuration Page en cours on Spec Wizard and toggles notions live per profile',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_page_cfg',
          name: 'Projet Config Page',
          initialIdea: 'Idée test configuration page en cours',
          createdAt: now,
          updatedAt: now,
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
            restoreLastProject: false,
            persistPrism: false,
            persistPageVisibility: false,
          ),
        );
        await tester.pumpAndSettle();

        // Sur le menu Spec (hors Wizard), l'onglet « Configuration Page en cours » n'est pas affiché.
        await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-forge-settings-tab-page-config')),
          findsNothing,
        );
        await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
        await tester.pumpAndSettle();

        // Entrée dans Spec > Wizard de spécification.
        await tester.tap(find.byKey(const ValueKey('spec-link-wizard')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('spec-chat-pane')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-step-tile-eventStorming')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-appbar-project-lexicon-btn')),
          findsOneWidget,
        );

        // Ouverture de la molette -> l'onglet « Configuration Page en cours » est présent.
        await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
        await tester.pumpAndSettle();
        final pageConfigTab = find.byKey(
          const ValueKey('spec-forge-settings-tab-page-config'),
        );
        expect(pageConfigTab, findsOneWidget);

        await tester.tap(pageConfigTab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('page-config-content-spec_wizard')),
          findsOneWidget,
        );

        // Désactive Event Storming, Chat IA et raccourci Lexique pour Architect · Intermédiaire.
        final eventStormingSwitch = find.byKey(
          const ValueKey('page-config-notion-stage.eventStorming'),
        );
        await tester.ensureVisible(eventStormingSwitch);
        await tester.tap(eventStormingSwitch);
        await tester.pumpAndSettle();

        final chatSwitch = find.byKey(
          const ValueKey('page-config-notion-wizard.ai_chat_pane'),
        );
        await tester.ensureVisible(chatSwitch);
        await tester.tap(chatSwitch);
        await tester.pumpAndSettle();

        final lexiconSwitch = find.byKey(
          const ValueKey('page-config-notion-wizard.appbar_lexicon'),
        );
        await tester.ensureVisible(lexiconSwitch);
        await tester.tap(lexiconSwitch);
        await tester.pumpAndSettle();

        // Ferme la boîte de dialogue et vérifie les effets immédiats sur le Wizard.
        await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('spec-chat-pane')), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-step-tile-eventStorming')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-appbar-project-lexicon-btn')),
          findsNothing,
        );

        // Réouverture : bascule vers Product · Intermédiaire + activation directe du profil.
        await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
        await tester.pumpAndSettle();
        await tester.tap(pageConfigTab);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('page-config-role-product')));
        await tester.pumpAndSettle();
        final activateBtn = find.byKey(
          const ValueKey('page-config-activate-profile-btn'),
        );
        expect(activateBtn, findsOneWidget);
        await tester.tap(activateBtn);
        await tester.pumpAndSettle();

        // Active Event Storming spécifiquement pour Product · Intermédiaire.
        await tester.ensureVisible(eventStormingSwitch);
        await tester.tap(eventStormingSwitch);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
        await tester.pumpAndSettle();

        // Pour Product · Intermédiaire : Chat IA & Lexique sont revenus (défaut),
        // Event Storming est visible grâce à la surcharge, mais Impact reste masqué par défaut.
        expect(find.byKey(const ValueKey('spec-chat-pane')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-appbar-project-lexicon-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-step-tile-eventStorming')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-step-tile-impactAnalysis')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'Spec Wizard tabs (ENF, Repositories, DSL) react to Product Intermediate vs Expert and overrides',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_tabs_cfg',
          name: 'Projet Onglets',
          initialIdea: 'Idée test onglets par profil',
          createdAt: now,
          updatedAt: now,
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.intermediate,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);
        final visibilityController = SpecForgePageVisibilityController(
          persist: false,
        );
        addTearDown(visibilityController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: SpecForgePageVisibilityScope(
                controller: visibilityController,
                child: Scaffold(
                  body: Column(
                    children: [
                      Expanded(
                        child: SpecificationsEditorView(controller: controller),
                      ),
                      Expanded(
                        child: BusinessObjectsEditorView(
                          controller: controller,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Product · Intermédiaire : ENF, Repositories et DSL masqués par défaut.
        expect(find.byKey(const ValueKey('spec-cdc-nfr-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-cdc-add-nfr-btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-objects-schema-tab')),
          findsNothing,
        );
        expect(find.byKey(const ValueKey('spec-objects-dsl-tab')), findsNothing);

        // Passage à Product · Expert : ENF et Repositories apparaissent, DSL reste masqué.
        prismController.setRoleLevel(SpecForgeRoleLevel.expert);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('spec-cdc-nfr-tab')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-cdc-add-nfr-btn')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-objects-schema-tab')),
          findsOneWidget,
        );
        expect(find.byKey(const ValueKey('spec-objects-dsl-tab')), findsNothing);

        // Surcharge utilisateur : activer DSL pour Product · Expert l'affiche en direct.
        visibilityController.setNotionVisible(
          descriptor: SpecForgePageVisibilityCatalog.specWizard,
          profile: const SpecForgeProfileKey(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.expert,
          ),
          notionId: SpecWizardNotions.objectsDslTab,
          visible: true,
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-objects-dsl-tab')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'Card Expert icon switches a single card locally to Architect Expert while preserving global prism and Reader mode',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_card_expert',
          name: 'Projet Card Expert',
          initialIdea: 'Idée test icône Expert par carte',
          createdAt: now,
          updatedAt: now,
          cahierDesCharges: SpecCahierDesCharges(
            functionalRequirements: <FunctionalRequirement>[
              FunctionalRequirement(
                id: 'req_a',
                code: 'EXF-001',
                title: 'Exigence A',
                description: 'Description A',
                acceptanceCriteria: const <String>['Critère détaillé A'],
              ),
              FunctionalRequirement(
                id: 'req_b',
                code: 'EXF-002',
                title: 'Exigence B',
                description: 'Description B',
                acceptanceCriteria: const <String>['Critère détaillé B'],
              ),
            ],
          ),
          businessRules: <BusinessRuleSpec>[
            BusinessRuleSpec(
              id: 'rule_a',
              code: 'RG-001',
              title: 'Règle A',
              description: 'Desc règle A',
              trigger: 'Déclencheur A',
              condition: 'Condition A',
              effect: 'Effet A',
            ),
          ],
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        // Prisme global : Product · Intermédiaire · Light · Lecteur.
        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.light,
            interactionMode: SpecForgeInteractionMode.reader,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: SpecificationsEditorView(controller: controller),
                    ),
                    Expanded(
                      child: BusinessRulesEditorView(controller: controller),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // État initial (Light + Lecteur) : critères détaillés et clauses masqués, aucun bouton edit.
        expect(find.text('✓ Critère détaillé A'), findsNothing);
        expect(find.text('✓ Critère détaillé B'), findsNothing);
        expect(find.byKey(const ValueKey('spec-req-expert-meta-req_a')), findsNothing);
        expect(
          find.textContaining('Déclencheur A', findRichText: true),
          findsNothing,
        );
        expect(find.byIcon(Icons.edit_outlined), findsNothing);

        // Clique sur l'icône Expert de la carte EXF-001 uniquement.
        final reqAToggle = find.byKey(
          const ValueKey('prism-card-expert-req-req_a'),
        );
        expect(reqAToggle, findsOneWidget);
        await tester.tap(reqAToggle);
        await tester.pumpAndSettle();

        // EXF-001 passe en Architect Expert ; EXF-002 reste en Light ; Lecteur est préservé !
        expect(find.text('✓ Critère détaillé A'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-req-expert-meta-req_a')),
          findsOneWidget,
        );
        expect(find.text('✓ Critère détaillé B'), findsNothing);
        expect(find.byKey(const ValueKey('spec-req-expert-meta-req_b')), findsNothing);
        expect(find.byIcon(Icons.edit_outlined), findsNothing);

        // Clique sur l'icône Expert de la carte RG-001 -> révèle clauses et méta Expert.
        await tester.tap(
          find.byKey(const ValueKey('prism-card-expert-rule-rule_a')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining('Déclencheur A', findRichText: true),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('rule-expert-meta-rule_a')),
          findsOneWidget,
        );

        // Nouveau clic sur EXF-001 -> revient au prisme global (Light).
        await tester.tap(reqAToggle);
        await tester.pumpAndSettle();
        expect(find.text('✓ Critère détaillé A'), findsNothing);
        expect(find.byKey(const ValueKey('spec-req-expert-meta-req_a')), findsNothing);

        // Lorsque le prisme global est déjà Architect · Expert · Expert, l'icône redondante est masquée.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            roleLevel: SpecForgeRoleLevel.expert,
            infoLevel: SpecForgeInfoLevel.expert,
            interactionMode: SpecForgeInteractionMode.reader,
          ),
        );
        await tester.pumpAndSettle();
        expect(reqAToggle, findsNothing);
      },
    );

    testWidgets(
      'Cahier des charges > Capacités fonctionnelles hides Préconditions, Alternatifs and Postconditions in Light and reveals them on card Expert toggle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1400, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_uc_light',
          name: 'Projet UC Light',
          initialIdea: 'Idée cas d’usage light',
          createdAt: now,
          updatedAt: now,
          cahierDesCharges: SpecCahierDesCharges(
            useCases: <UseCaseSpec>[
              UseCaseSpec(
                id: 'uc_1',
                title: 'Valider une commande',
                actorId: 'Client',
                preconditions: const <String>['Panier non vide'],
                mainFlow: const <String>['Cliquer sur Valider'],
                alternativeFlows: const <String>[
                  'Paiement refusé -> afficher une erreur',
                ],
                postconditions: const <String>['Commande enregistrée'],
              ),
            ],
          ),
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: SpecificationsUseCasesTab(
                  project: project,
                  controller: controller,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Normal : Préconditions, Scénario nominal, Alternatifs et Postconditions visibles.
        expect(find.text('Préconditions'), findsOneWidget);
        expect(find.text('Panier non vide'), findsOneWidget);
        expect(find.text('Scénario nominal'), findsOneWidget);
        expect(find.text('Cliquer sur Valider'), findsOneWidget);
        expect(find.text('Scénarios alternatifs & cas d’erreur'), findsOneWidget);
        expect(find.text('Postconditions · Résultat garanti'), findsOneWidget);
        expect(find.text('Commande enregistrée'), findsOneWidget);

        // Light : seul le Scénario nominal reste visible ; préconditions, alternatifs et postconditions disparaissent.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();

        expect(find.text('Scénario nominal'), findsOneWidget);
        expect(find.text('Cliquer sur Valider'), findsOneWidget);
        expect(find.text('Préconditions'), findsNothing);
        expect(find.text('Panier non vide'), findsNothing);
        expect(find.text('Scénarios alternatifs & cas d’erreur'), findsNothing);
        expect(find.text('Postconditions · Résultat garanti'), findsNothing);
        expect(find.text('Commande enregistrée'), findsNothing);

        // Bascule Expert sur la carte UC-01 -> réaffiche les 3 sections localement.
        await tester.tap(find.byKey(const ValueKey('prism-card-expert-uc-uc_1')));
        await tester.pumpAndSettle();

        expect(find.text('Préconditions'), findsOneWidget);
        expect(find.text('Scénarios alternatifs & cas d’erreur'), findsOneWidget);
        expect(find.text('Postconditions · Résultat garanti'), findsOneWidget);
      },
    );

    testWidgets(
      'Lexique cards hide synonyms and examples in Light mode and reveal them on card Expert toggle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1280, 900);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_lex_light',
          name: 'Projet Lexique Light',
          initialIdea: 'Idée lexique light',
          createdAt: now,
          updatedAt: now,
          lexicon: SpecLexicon(
            terms: <LexiconTerm>[
              LexiconTerm(
                id: 'term_1',
                term: 'Panier',
                definition: 'Ensemble des articles sélectionnés par le client',
                synonyms: const <String>['Caddie', 'Corbeille'],
                examples: const <String>['Un panier de 3 articles'],
              ),
            ],
          ),
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: LexiconEditorView(controller: controller),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Normal : terme, définition, synonymes et exemples visibles.
        expect(find.text('Panier'), findsOneWidget);
        expect(
          find.text('Ensemble des articles sélectionnés par le client'),
          findsOneWidget,
        );
        expect(find.text('Synonymes unifiés :'), findsOneWidget);
        expect(find.text('Caddie'), findsOneWidget);
        expect(find.text('• Un panier de 3 articles'), findsOneWidget);

        // Light : terme & définition conservés ; synonymes et exemples masqués.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();

        expect(find.text('Panier'), findsOneWidget);
        expect(
          find.text('Ensemble des articles sélectionnés par le client'),
          findsOneWidget,
        );
        expect(find.text('Synonymes unifiés :'), findsNothing);
        expect(find.text('Caddie'), findsNothing);
        expect(find.text('• Un panier de 3 articles'), findsNothing);

        // Icône Expert sur la carte -> réaffiche synonymes, exemples et méta Expert.
        await tester.tap(
          find.byKey(const ValueKey('prism-card-expert-term-term_1')),
        );
        await tester.pumpAndSettle();

        expect(find.text('Synonymes unifiés :'), findsOneWidget);
        expect(find.text('Caddie'), findsOneWidget);
        expect(find.text('• Un panier de 3 articles'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('lexicon-term-expert-meta-term_1')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'BusinessObjectsEditorView adapts headers, SuperTreeView labels, inspectors and local Expert toggle to Role/Level prism',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final clientObj = BusinessObjectSpec(
          id: 'obj_client',
          name: 'Client',
          technicalName: 'CustomerAccount',
          description: 'Compte client',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_client_email',
              name: 'email',
              type: BusinessAttributeType.email,
              required: true,
            ),
          ],
        );
        final lineObj = BusinessObjectSpec(
          id: 'obj_line',
          name: 'Ligne de commande',
          technicalName: 'OrderLineItem',
          description: 'Ligne détaillée',
          aggregateRoot: false,
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_line_qty',
              name: 'quantite',
              type: BusinessAttributeType.integer,
              required: true,
            ),
          ],
        );
        final orderObj = BusinessObjectSpec(
          id: 'obj_order',
          name: 'Commande',
          technicalName: 'OrderRecord',
          description: 'Commande commerciale',
          attributes: <BusinessAttribute>[
            BusinessAttribute(
              id: 'attr_code',
              name: 'codeCommande',
              type: BusinessAttributeType.string,
              required: true,
              nullable: true,
              schemaConstraints: JsonSchemaConstraints(
                title: 'Code de commande',
                minLength: 3,
                maxLength: 20,
                extraKeywords: const <String, Object?>{
                  'x-mask': 'CMD-####',
                  'x-searchable': true,
                },
              ),
            ),
            BusinessAttribute(
              id: 'attr_status',
              name: 'statut',
              type: BusinessAttributeType.enumeration,
              required: true,
              enumValues: const <String>['DRAFT', 'CONFIRMED'],
              schemaConstraints: JsonSchemaConstraints(
                extraKeywords: const <String, Object?>{
                  'x-enumNames': <String>['Brouillon', 'Confirmée'],
                  'x-enumDescriptions': <String>[
                    'En cours de saisie',
                    'Validée par le client',
                  ],
                },
              ),
            ),
            BusinessAttribute(
              id: 'attr_client_ref',
              name: 'client',
              type: BusinessAttributeType.reference,
              referenceObjectId: 'obj_client',
            ),
          ],
          relations: const <BusinessRelation>[
            BusinessRelation(
              id: 'rel_lines',
              name: 'lignes',
              targetObjectId: 'obj_line',
              cardinality: BusinessRelationCardinality.oneToMany,
            ),
          ],
          lifecycleStates: const <LifecycleState>[
            LifecycleState(name: 'draft', label: 'Brouillon', isInitial: true),
            LifecycleState(
              name: 'confirmed',
              label: 'Confirmée',
              isTerminal: true,
            ),
          ],
          lifecycleTransitions: const <LifecycleTransition>[
            LifecycleTransition(
              id: 'tr_1',
              fromState: 'draft',
              toState: 'confirmed',
              trigger: 'Valider',
            ),
          ],
        );
        final project = SpecForgeProject(
          id: 'proj_bo_prism',
          name: 'Projet Objets Prisme',
          initialIdea: 'Gestion de commandes',
          createdAt: now,
          updatedAt: now,
          businessObjects: <BusinessObjectSpec>[orderObj, clientObj, lineObj],
        );

        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);
        final visibilityController = SpecForgePageVisibilityController(
          persist: false,
        );
        addTearDown(visibilityController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: SpecForgePageVisibilityScope(
                controller: visibilityController,
                child: Scaffold(
                  body: BusinessObjectsEditorView(controller: controller),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Product · Intermédiaire : aucun ID / nom technique, labels métier dans TreeView & inspecteur.
        expect(find.textContaining('OrderRecord'), findsNothing);
        expect(find.textContaining('OrderLineItem'), findsNothing);
        expect(find.textContaining('/200 attr.'), findsNothing);
        expect(find.text('Valide'), findsNothing);
        expect(find.text('Agrégat'), findsNothing);
        expect(
          find.byKey(const ValueKey('inspector-object-expert-meta-obj_order')),
          findsNothing,
        );
        expect(find.textContaining('Aperçu JSON Schema'), findsNothing);

        // TreeView affiche le label métier (title + BusinessAttributeType.label) au lieu du type complexe DSL.
        expect(find.text('Code de commande'), findsAtLeastNWidgets(1));
        expect(find.text('Texte'), findsAtLeastNWidgets(1));
        expect(find.text('Énumération'), findsAtLeastNWidgets(1));
        expect(find.text('Référence → Client'), findsAtLeastNWidgets(1));
        expect(find.text('Liste → Ligne de commande'), findsOneWidget);
        expect(find.textContaining('string!'), findsNothing);
        expect(find.textContaining('minLen:'), findsNothing);
        expect(find.textContaining('Relation (1:N)'), findsNothing);

        // Inspecteur d'objet : relations & cycle de vie en langage métier.
        expect(
          find.text('lignes → Ligne de commande (Un à plusieurs)'),
          findsOneWidget,
        );
        expect(
          find.text('• Brouillon → Confirmée (Valider)'),
          findsOneWidget,
        );

        // 2. Même en Info Expert sur Product · Intermédiaire, l'ID technique interne reste masqué.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('inspector-object-expert-meta-obj_order')),
          findsNothing,
        );

        // 3. Sélection d'un attribut dans le TreeView -> AttributeInspectorPane en mode métier.
        prismController.setInfoLevel(SpecForgeInfoLevel.normal);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('super-tree-row-spec-objects-tree-obj_order-nodes[0]'),
          ),
        );
        await tester.pumpAndSettle();

        // Bouton retour avec le nom métier (« Commande ») et pas « OrderRecord ».
        expect(find.text('Commande'), findsAtLeastNWidgets(1));
        expect(find.text('OrderRecord'), findsNothing);
        expect(find.text('Nullable (?)'), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-attr-inspector-x-mask')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-attr-inspector-x-searchable')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('spec-attr-toggle-json-schema')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('inspector-attr-expert-meta-attr_code')),
          findsNothing,
        );

        // Bascule locale Expert sur l'inspecteur d'attribut -> révèle localement tous les détails techniques !
        final attrExpertBtn = find.byKey(
          const ValueKey('prism-card-expert-attr-obj_order-attr_code'),
        );
        expect(attrExpertBtn, findsOneWidget);
        await tester.tap(attrExpertBtn);
        await tester.pumpAndSettle();

        expect(find.text('OrderRecord'), findsOneWidget);
        expect(find.text('Nullable (?)'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('spec-attr-inspector-x-mask')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-attr-inspector-x-searchable')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-attr-toggle-json-schema')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('inspector-attr-expert-meta-attr_code')),
          findsOneWidget,
        );

        // Retour au mode global et sélection de l'attribut énumération -> table métier 2 colonnes sans (enum)/(x-enumNames).
        await tester.tap(attrExpertBtn);
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(
            const ValueKey('super-tree-row-spec-objects-tree-obj_order-nodes[1]'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Choix'), findsOneWidget);
        expect(find.text('Brouillon'), findsOneWidget);
        expect(find.text('Valeur (enum)'), findsNothing);
        expect(find.text('DRAFT'), findsNothing);

        // 4. Passage en Architect · Normal -> rétablit les noms techniques, types DSL et JSON Schema, sans id= interne.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('OrderRecord'), findsAtLeastNWidgets(1));
        expect(find.text('Valide'), findsAtLeastNWidgets(1));
        expect(find.text('Valeur (enum)'), findsOneWidget);
        expect(find.text('DRAFT'), findsOneWidget);
        expect(find.textContaining('string!'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('inspector-attr-expert-meta-attr_status')),
          findsNothing,
        );

        // 5. Passage en Architect · Light -> masque à nouveau les détails techniques et remet les labels simples dans le TreeView.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(find.text('OrderRecord'), findsNothing);
        expect(find.text('Valide'), findsNothing);
        expect(find.textContaining('string!'), findsNothing);
        expect(find.text('Texte'), findsAtLeastNWidgets(1));
        expect(find.text('Liste → Ligne de commande'), findsOneWidget);

        // 6. Bascule en direct sans changer le nombre d'onglets (3 onglets en continu) :
        //    Architect · Normal (technique) -> surcharge objectsTechnicalNamesSchema=false (métier) -> true (technique).
        prismController.setInfoLevel(SpecForgeInfoLevel.normal);
        await tester.pumpAndSettle();
        expect(find.textContaining('string!'), findsOneWidget);
        expect(find.text('Liste → Ligne de commande'), findsNothing);

        const archiInter = SpecForgeProfileKey(
          role: SpecForgeRole.architect,
          roleLevel: SpecForgeRoleLevel.intermediate,
        );
        visibilityController.setNotionVisible(
          descriptor: SpecForgePageVisibilityCatalog.specWizard,
          profile: archiInter,
          notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
          visible: false,
        );
        await tester.pump();
        expect(find.textContaining('string!'), findsNothing);
        expect(find.text('Code de commande'), findsOneWidget);
        expect(find.text('Texte'), findsAtLeastNWidgets(1));
        expect(find.text('Liste → Ligne de commande'), findsOneWidget);

        visibilityController.setNotionVisible(
          descriptor: SpecForgePageVisibilityCatalog.specWizard,
          profile: archiInter,
          notionId: SpecWizardNotions.objectsTechnicalNamesSchema,
          visible: true,
        );
        await tester.pump();
        expect(find.textContaining('string!'), findsOneWidget);
        expect(find.text('Liste → Ligne de commande'), findsNothing);

        // 7. Enchaînement complet des rôles/niveaux avec transitions 3 -> 2 -> 1 -> 3 onglets.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.expert,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('Texte'), findsAtLeastNWidgets(1));
        expect(find.text('Liste → Ligne de commande'), findsOneWidget);
        expect(find.textContaining('string!'), findsNothing);

        prismController.setRoleLevel(SpecForgeRoleLevel.intermediate);
        await tester.pumpAndSettle();
        expect(find.text('Texte'), findsAtLeastNWidgets(1));
        expect(find.text('Liste → Ligne de commande'), findsOneWidget);

        prismController.setRole(SpecForgeRole.dev);
        await tester.pumpAndSettle();
        expect(find.textContaining('string!'), findsOneWidget);
        expect(find.text('Liste → Ligne de commande'), findsNothing);
      },
    );

    testWidgets(
      'TreeNodeTooltipCard hides technical names, DSL keywords and JSON Schema badges when showTechnicalInfo is false',
      (WidgetTester tester) async {
        final now = DateTime(2026, 1, 1);
        final attr = BusinessAttribute(
          id: 'attr_email',
          name: 'emailContact',
          type: BusinessAttributeType.email,
          required: true,
          nullable: true,
          schemaConstraints: JsonSchemaConstraints(
            title: 'Adresse email',
            maxLength: 120,
          ),
        );
        final obj = BusinessObjectSpec(
          id: 'obj_client',
          name: 'Client',
          technicalName: 'CustomerAccount',
          attributes: <BusinessAttribute>[attr],
        );
        final project = SpecForgeProject(
          id: 'proj_tip',
          name: 'Projet Tooltip',
          initialIdea: 'Idée',
          createdAt: now,
          updatedAt: now,
          businessObjects: <BusinessObjectSpec>[obj],
        );
        const visual = (
          icon: Icons.alternate_email_rounded,
          fgColor: Colors.indigo,
          bgColor: Color(0xFFE8EAF6),
          borderColor: Colors.indigo,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TreeNodeTooltipCard(
                project: project,
                object: obj,
                attribute: attr,
                attributePath: const <String>['attr_email'],
                relation: null,
                visual: visual,
                showTechnicalInfo: false,
              ),
            ),
          ),
        );

        expect(find.text('Adresse email'), findsOneWidget);
        expect(find.text('Client'), findsOneWidget);
        expect(find.text('Email'), findsOneWidget);
        expect(find.text('Obligatoire'), findsOneWidget);
        expect(find.textContaining('CustomerAccount'), findsNothing);
        expect(find.text('Nullable (?)'), findsNothing);
        expect(find.text('Contraintes JSON Schema'), findsNothing);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: TreeNodeTooltipCard(
                project: project,
                object: obj,
                attribute: attr,
                attributePath: const <String>['attr_email'],
                relation: null,
                visual: visual,
                showTechnicalInfo: true,
              ),
            ),
          ),
        );

        expect(find.text('emailContact'), findsOneWidget);
        expect(find.text('CustomerAccount.emailContact'), findsOneWidget);
        expect(find.text('Email (email)'), findsOneWidget);
        expect(find.text('Obligatoire (!)'), findsOneWidget);
        expect(find.text('Nullable (?)'), findsOneWidget);
        expect(find.text('Contraintes JSON Schema'), findsOneWidget);
      },
    );

    testWidgets(
      'ReviewExportView adapts tabs, actions, reader mode, coherence filtering and card Expert toggle to Role/Level prism',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_review_prism',
          name: 'Projet Revue Prisme',
          initialIdea: 'Portail client',
          createdAt: now,
          updatedAt: now,
          currentStage: SpecForgeStage.reviewExport,
          vision: SpecVision(
            ideaSummary: 'Portail client complet',
            objectives: const <String>['Suivre ses factures'],
            personas: <SpecPersona>[
              SpecPersona(id: 'p1', name: 'Client', role: 'Acheteur'),
            ],
          ),
          cahierDesCharges: SpecCahierDesCharges(
            functionalRequirements: <FunctionalRequirement>[
              FunctionalRequirement(
                id: 'req_1',
                code: 'EXF-001',
                title: 'Consulter ses factures',
                description: 'Liste des factures payées et en attente',
              ),
            ],
          ),
          businessObjects: <BusinessObjectSpec>[
            BusinessObjectSpec(
              id: 'obj_inv',
              name: 'Facture',
              technicalName: 'Invoice',
              attributes: <BusinessAttribute>[
                BusinessAttribute(
                  id: 'attr_num',
                  name: 'numero',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
              ],
            ),
          ],
          coherenceIssues: const <SpecCoherenceIssue>[
            SpecCoherenceIssue(
              id: 'iss_biz_warn',
              severity: CoherenceSeverity.warning,
              stage: SpecForgeStage.specifications,
              code: 'COH-BIZ-001',
              title: 'Exigence sans critère d’acceptation',
              description: 'Précisez les critères mesurables de cette exigence.',
              suggestion: 'Ajoutez au moins un critère testable.',
              source: 'ai',
              targetRef: 'EXF-001',
            ),
            SpecCoherenceIssue(
              id: 'iss_tech_info',
              severity: CoherenceSeverity.info,
              stage: SpecForgeStage.businessObjects,
              code: 'COH-MOD-001',
              title: 'Convention technique de nommage',
              description: 'Harmoniser le nommage snake_case des attributs.',
              suggestion: 'Appliquer la règle technique.',
              source: 'ai',
            ),
          ],
        );

        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);
        final visibilityController = SpecForgePageVisibilityController(
          persist: false,
        );
        addTearDown(visibilityController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: SpecForgePageVisibilityScope(
                controller: visibilityController,
                child: Scaffold(
                  body: ReviewExportView(
                    controller: controller,
                    onContinueToUxWizard: () {},
                    onContinueToQaWizard: () {},
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Product · Intermédiaire · Normal : 2 onglets métier, BDD/Gherkin visible, pas de Promouvoir vers Design.
        expect(find.byKey(const ValueKey('spec-review-coherence-tab')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-md-tab')), findsOneWidget);
        expect(find.text('Dossier de spécification'), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-es-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-yaml-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-schema-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-json-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-continue-to-ux-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-continue-to-qa-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-promote-to-design-btn')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-close-stage-btn')), findsOneWidget);

        // Anomalie métier affichée sans le code technique COH-BIZ-001 ; diagnostics techniques repliés dans le bandeau.
        expect(find.text('Exigence sans critère d’acceptation'), findsOneWidget);
        expect(
          find.byTooltip(
            'warning (Attention) : Précisez les critères mesurables de cette exigence.',
          ),
          findsOneWidget,
        );
        expect(find.textContaining('COH-BIZ-001'), findsNothing);
        expect(find.text('Convention technique de nommage'), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-review-hidden-issues-banner')),
          findsOneWidget,
        );

        // Bascule locale Expert sur la carte d'anomalie -> révèle code & méta Expert sans changer le prisme global.
        final issueExpertBtn = find.byKey(
          const ValueKey('prism-card-expert-issue-iss_biz_warn'),
        );
        expect(issueExpertBtn, findsOneWidget);
        await tester.tap(issueExpertBtn);
        await tester.pumpAndSettle();
        expect(
          find.text('COH-BIZ-001 · Exigence sans critère d’acceptation'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('review-issue-expert-meta-iss_biz_warn')),
          findsOneWidget,
        );

        // Dépliage des diagnostics masqués via le bandeau.
        await tester.tap(
          find.byKey(const ValueKey('spec-review-toggle-hidden-issues-btn')),
        );
        await tester.pumpAndSettle();
        expect(find.text('Convention technique de nommage'), findsOneWidget);

        // 2. Passage en Product · Expert · Normal : onglet JSON Schema & Seed + bouton BDD/TDD apparaissent.
        prismController.setRoleLevel(SpecForgeRoleLevel.expert);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('spec-review-schema-tab')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-continue-to-qa-btn')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-yaml-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-json-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-promote-to-design-btn')), findsNothing);

        // 3. Passage en Architect · Intermédiaire · Normal : tous les onglets & actions techniques visibles, pas de méta Expert.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('spec-review-yaml-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-schema-tab')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-json-tab')), findsOneWidget);
        expect(find.byKey(const ValueKey('spec-review-promote-to-design-btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-review-hidden-issues-banner')),
          findsNothing,
        );
        expect(
          find.text('COH-MOD-001 · Convention technique de nommage'),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('review-issue-expert-meta-iss_tech_info')),
          findsNothing,
        );

        // 4. Passage en Architect · Light : retour à 2 onglets, actions techniques masquées.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('spec-review-yaml-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-schema-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-json-tab')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-continue-to-qa-btn')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-promote-to-design-btn')), findsNothing);

        // 5. Mode Lecteur sur Architect · Normal : masque Promouvoir vers Design et Clôturer l'étape.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
            interactionMode: SpecForgeInteractionMode.reader,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('spec-review-promote-to-design-btn')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-close-stage-btn')), findsNothing);
        expect(find.byKey(const ValueKey('spec-review-export-disk-btn')), findsNothing);
      },
    );

    testWidgets(
      'QaReviewExportView and ProjectAuditView hide Estimation de coût IT in Product Intermediate and show it in Product Expert & Architect',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final now = DateTime(2026, 1, 1);
        final project = SpecForgeProject(
          id: 'proj_cost_handoff_prism',
          name: 'Projet Handoff Coût',
          initialIdea: 'Idée test handoff coût',
          createdAt: now,
          updatedAt: now,
        );
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgePrismScope(
              controller: prismController,
              child: Scaffold(
                body: Column(
                  children: [
                    Expanded(
                      child: QaReviewExportView(
                        controller: controller,
                      ),
                    ),
                    Expanded(
                      child: ProjectAuditView(
                        controller: controller,
                        onContinueToCostWizard: () {},
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Product · Intermédiaire : bouton Estimation de coût IT masqué.
        expect(
          find.byKey(const ValueKey('project-audit-continue-to-cost-btn')),
          findsNothing,
        );

        // Product · Expert : bouton Estimation de coût IT visible.
        prismController.setRoleLevel(SpecForgeRoleLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('project-audit-continue-to-cost-btn')),
          findsOneWidget,
        );

        // Architect · Intermédiaire : bouton Estimation de coût IT visible.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('project-audit-continue-to-cost-btn')),
          findsOneWidget,
        );
      },
    );
  });

  group('Prisme & Configuration Page en cours — Wizard BDD / Gherkin & TDD', () {
    SpecForgeProject buildSampleQaProject() {
      final now = DateTime(2026, 1, 1);
      return SpecForgeProject(
        id: 'proj_qa_prism',
        name: 'Projet QA Prisme',
        initialIdea: 'Application de commande en ligne avec QA BDD/TDD',
        createdAt: now,
        updatedAt: now,
        businessObjects: <BusinessObjectSpec>[
          BusinessObjectSpec(
            id: 'obj_order',
            name: 'Commande',
            technicalName: 'OrderRecord',
            description: 'Commande client',
            attributes: <BusinessAttribute>[
              BusinessAttribute(
                id: 'attr_amount',
                name: 'montant',
                type: BusinessAttributeType.number,
              ),
            ],
          ),
        ],
        businessRules: <BusinessRuleSpec>[
          BusinessRuleSpec(
            id: 'rule_1',
            code: 'RG-001',
            title: 'Montant strictement positif',
            description: 'Le montant d’une commande doit être > 0',
            targetObjectIds: const <String>['obj_order'],
          ),
        ],
        qaSpec: QaForgeSpec(
          fixtures: <QaFixtureSpec>[
            QaFixtureSpec(
              id: 'fix_1',
              code: 'FIX-001',
              name: 'Commande nominale valide',
              kind: QaFixtureKind.nominal,
              businessObjectId: 'obj_order',
              description: 'Jeu de données standard',
              payload: const <String, Object?>{'montant': 120.5},
              expectedValid: true,
              businessRuleIds: const <String>['rule_1'],
            ),
          ],
          stepCatalog: <BddStepCatalogEntry>[
            BddStepCatalogEntry(
              id: 'step_given_order',
              keyword: GherkinStepKeyword.given,
              pattern: 'une commande de montant {montant}',
            ),
          ],
          features: <GherkinFeatureSpec>[
            GherkinFeatureSpec(
              id: 'feat_1',
              code: 'BDD-001',
              title: 'Validation d’une commande',
              tags: const <String>['@smoke'],
              scenarios: <GherkinScenarioSpec>[
                GherkinScenarioSpec(
                  id: 'scn_1',
                  code: 'SCN-001',
                  title: 'Création nominale acceptée',
                  tags: const <String>['@nominal'],
                  businessRuleIds: const <String>['rule_1'],
                  steps: <GherkinStep>[
                    GherkinStep(
                      id: 'st_1',
                      keyword: GherkinStepKeyword.given,
                      text: 'une commande de montant 120.5',
                      stepCatalogId: 'step_given_order',
                    ),
                    GherkinStep(
                      id: 'st_2',
                      keyword: GherkinStepKeyword.then,
                      text: 'la commande est validée',
                    ),
                  ],
                ),
              ],
            ),
          ],
          tddSuites: <TddTestSuiteSpec>[
            TddTestSuiteSpec(
              id: 'tdd_1',
              code: 'TDD-001',
              name: 'Validation Commande',
              layer: TddTargetLayer.domainValidation,
              targetObjectId: 'obj_order',
              cases: <TddTestCaseSpec>[
                TddTestCaseSpec(
                  id: 'tc_1',
                  code: 'TC-001',
                  order: 1,
                  title: 'Accepte un montant positif',
                  arrange: 'Fixture FIX-001 avec montant 120.5',
                  act: 'Appeler validateOrder(order)',
                  assertExpected: 'Retourne un résultat valide sans erreur',
                  fixtureId: 'fix_1',
                  businessRuleIds: const <String>['rule_1'],
                ),
              ],
            ),
          ],
          coherenceIssues: const <QaCoherenceIssue>[
            QaCoherenceIssue(
              id: 'qa_iss_tdd_warn',
              code: 'QA-TDD-001',
              stage: QaForgeStage.tddSuites,
              severity: CoherenceSeverity.warning,
              title: 'Cas limite manquant sur suite TDD',
              description: 'Ajouter un cas avec montant 0',
              suggestion: 'Créer un cas TDD rejeté',
              source: 'ai',
            ),
            QaCoherenceIssue(
              id: 'qa_iss_bdd_info',
              code: 'QA-BDD-002',
              stage: QaForgeStage.gherkinFeatures,
              severity: CoherenceSeverity.info,
              title: 'Suggestion de scénario de refus',
              description: 'Compléter la couverture @refusal',
              suggestion: 'Ajouter un scénario @refusal',
              source: 'ai',
            ),
          ],
        ),
      );
    }

    test('QaWizardNotions default visibility per profile and catalog lookup', () {
      const descriptor = SpecForgePageVisibilityCatalog.qaWizard;
      expect(
        SpecForgePageVisibilityCatalog.descriptorFor(QaWizardNotions.pageId),
        same(descriptor),
      );

      const productInter = SpecForgeProfileKey(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );
      const productExpert = SpecForgeProfileKey(
        role: SpecForgeRole.product,
        roleLevel: SpecForgeRoleLevel.expert,
      );
      const archiInter = SpecForgeProfileKey(
        role: SpecForgeRole.architect,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );
      const devInter = SpecForgeProfileKey(
        role: SpecForgeRole.dev,
        roleLevel: SpecForgeRoleLevel.intermediate,
      );

      final ctrl = SpecForgePageVisibilityController(persist: false);
      addTearDown(ctrl.dispose);

      // Suites TDD masquée par défaut pour Product (Interm. & Expert), visible pour Architect & Dev.
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.stageTddSuites,
          productInter,
        ),
        isFalse,
      );
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.stageTddSuites,
          productExpert,
        ),
        isFalse,
      );
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.stageTddSuites,
          archiInter,
        ),
        isTrue,
      );
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.stageTddSuites,
          devInter,
        ),
        isTrue,
      );

      // Payload JSON & Aperçu .feature masqués en Product Intermédiaire, visibles en Product Expert.
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.fixturesJsonPayload,
          productInter,
        ),
        isFalse,
      );
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.fixturesJsonPayload,
          productExpert,
        ),
        isTrue,
      );
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.gherkinCodePreviewTab,
          productInter,
        ),
        isFalse,
      );
      expect(
        ctrl.isVisibleForProfile(
          descriptor,
          QaWizardNotions.gherkinCodePreviewTab,
          productExpert,
        ),
        isTrue,
      );
    });

    testWidgets(
      'AppBar gear exposes Configuration Page en cours on BDD/TDD Wizard, filters stepper/chat and handles hidden active stage',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = _InMemoryPrismProjectStore(tempDir);
        final project = buildSampleQaProject();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);

        await tester.pumpWidget(
          SuperSpecForgeApp(
            controller: controller,
            prismController: prismController,
            restoreLastProject: false,
            persistPrism: false,
            persistPageVisibility: false,
          ),
        );
        await tester.pumpAndSettle();

        // Entrée dans le Wizard BDD/TDD.
        await tester.tap(find.byKey(const ValueKey('spec-link-qa_wizard')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('qa-chat-pane')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('qa-step-tile-tddSuites')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-appbar-project-lexicon-btn')),
          findsOneWidget,
        );

        // Ouvre la molette Paramètres -> l'onglet Configuration Page en cours cible qa_wizard.
        await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
        await tester.pumpAndSettle();
        final pageConfigTab = find.byKey(
          const ValueKey('spec-forge-settings-tab-page-config'),
        );
        expect(pageConfigTab, findsOneWidget);
        await tester.tap(pageConfigTab);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('page-config-content-qa_wizard')),
          findsOneWidget,
        );

        // Désactive le panneau Chat IA et le raccourci Lexique pour le profil actif.
        final chatSwitch = find.byKey(
          const ValueKey('page-config-notion-qa.ai_chat_pane'),
        );
        await tester.ensureVisible(chatSwitch);
        await tester.tap(chatSwitch);
        await tester.pumpAndSettle();

        final lexiconSwitch = find.byKey(
          const ValueKey('page-config-notion-qa.appbar_lexicon'),
        );
        await tester.ensureVisible(lexiconSwitch);
        await tester.tap(lexiconSwitch);
        await tester.pumpAndSettle();

        await tester.tap(find.byKey(const ValueKey('theme-settings-close-btn')));
        await tester.pumpAndSettle();

        expect(find.byKey(const ValueKey('qa-chat-pane')), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-appbar-project-lexicon-btn')),
          findsNothing,
        );

        // Navigue vers Suites TDD puis passe en rôle Product : l'étape disparaît du stepper
        // et le bandeau d'étape masquée permet de revenir vers une étape visible.
        await tester.tap(find.byKey(const ValueKey('qa-step-tile-tddSuites')));
        await tester.pumpAndSettle();
        prismController.setRole(SpecForgeRole.product);
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('qa-step-tile-tddSuites')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-wizard-hidden-stage-banner')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('qa-wizard-jump-visible-stage-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-wizard-hidden-stage-banner')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-fixtures-editor-view')),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'QaFixturesEditorView, QaGherkinEditorView, QaTddEditorView and QaReviewExportView adapt to InfoLevel, Reader mode and local Expert toggle',
      (WidgetTester tester) async {
        tester.view.physicalSize = const Size(1440, 1000);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final store = SpecProjectStore(tempDir);
        final project = buildSampleQaProject();
        final controller = SpecForgeController(store: store);
        addTearDown(controller.dispose);
        await tester.runAsync(() async {
          await store.saveProject(project);
          await controller.openProject(project.id);
        });

        final prismController = SpecForgePrismController(persist: false);
        addTearDown(prismController.dispose);
        final visibilityController = SpecForgePageVisibilityController(
          persist: false,
        );
        addTearDown(visibilityController.dispose);

        Widget wrap(Widget child) => MaterialApp(
          home: SpecForgePrismScope(
            controller: prismController,
            child: SpecForgePageVisibilityScope(
              controller: visibilityController,
              child: Scaffold(body: child),
            ),
          ),
        );

        // --- 1. QaFixturesEditorView ---
        await tester.pumpWidget(
          wrap(QaFixturesEditorView(controller: controller)),
        );
        await tester.pumpAndSettle();

        // Architect · Normal · Éditeur : boutons d'édition + payload JSON visibles, pas de méta Expert.
        expect(find.byKey(const ValueKey('qa-add-fixture-btn')), findsOneWidget);
        expect(
          find.byKey(const ValueKey('qa-fixture-payload-card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-fixture-expert-meta-fix_1')),
          findsNothing,
        );

        // Light : payload masqué par le prisme, mais révélé localement par le bouton Expert de la fiche.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-fixture-payload-card')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-fixture-payload-hidden-card')),
          findsOneWidget,
        );
        await tester.tap(
          find.byKey(const ValueKey('prism-card-expert-fixture-fix_1')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-fixture-payload-card')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-fixture-expert-meta-fix_1')),
          findsOneWidget,
        );

        // Mode Lecteur : masque toutes les actions de création/édition/suppression.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            infoLevel: SpecForgeInfoLevel.normal,
            interactionMode: SpecForgeInteractionMode.reader,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('qa-add-fixture-btn')), findsNothing);
        expect(find.byKey(const ValueKey('qa-seed-fixtures-btn')), findsNothing);
        expect(find.byKey(const ValueKey('qa-edit-fixture-btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('qa-delete-fixture-btn')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-edit-fixture-json-btn')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-copy-fixture-json-btn')),
          findsOneWidget,
        );

        // --- 2. QaGherkinEditorView ---
        prismController.reset();
        await tester.pumpWidget(
          wrap(QaGherkinEditorView(controller: controller)),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('qa-feature-code-preview-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-feature-step-catalog-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-bdd-coverage-bar-feat_1')),
          findsOneWidget,
        );

        // Light : masque les onglets techniques & la barre de couverture.
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-feature-code-preview-tab')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-feature-step-catalog-tab')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-bdd-coverage-bar-feat_1')),
          findsNothing,
        );

        // Mode Lecteur : masque tous les boutons d'édition Gherkin.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            infoLevel: SpecForgeInfoLevel.normal,
            interactionMode: SpecForgeInteractionMode.reader,
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('qa-add-feature-btn')), findsNothing);
        expect(find.byKey(const ValueKey('qa-edit-feature-btn')), findsNothing);
        expect(find.byKey(const ValueKey('qa-add-scenario-btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('qa-add-step-btn-scn_1')),
          findsNothing,
        );

        // --- 3. QaTddEditorView ---
        prismController.reset();
        await tester.pumpWidget(
          wrap(QaTddEditorView(controller: controller)),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-add-tdd-suite-btn')),
          findsOneWidget,
        );
        expect(find.text('ARRANGE'), findsOneWidget);

        // Light : simplifie les cartes TDD (masque Arrange/Act détaillés).
        prismController.setInfoLevel(SpecForgeInfoLevel.light);
        await tester.pumpAndSettle();
        expect(find.text('ARRANGE'), findsNothing);

        // Expert : affiche les méta techniques.
        prismController.setInfoLevel(SpecForgeInfoLevel.expert);
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-tdd-suite-expert-meta-tdd_1')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-tdd-case-expert-meta-tc_1')),
          findsOneWidget,
        );

        // Mode Lecteur : masque les boutons d'édition TDD.
        prismController.setInteractionMode(SpecForgeInteractionMode.reader);
        await tester.pumpAndSettle();
        expect(find.byKey(const ValueKey('qa-add-tdd-suite-btn')), findsNothing);
        expect(find.byKey(const ValueKey('qa-add-tdd-case-btn')), findsNothing);
        expect(
          find.byKey(const ValueKey('qa-edit-tdd-case-tc_1')),
          findsNothing,
        );

        // --- 4. QaReviewExportView ---
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.product,
            roleLevel: SpecForgeRoleLevel.intermediate,
            infoLevel: SpecForgeInfoLevel.normal,
          ),
        );
        await tester.pumpWidget(
          wrap(
            QaReviewExportView(
              controller: controller,
            ),
          ),
        );
        await tester.pumpAndSettle();

        // Product Intermédiaire : onglets techniques masqués, diagnostic TDD masqué sous bandeau.
        expect(
          find.byKey(const ValueKey('qa-review-tdd-prompt-tab')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-review-features-tab')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-review-fixtures-tab')),
          findsNothing,
        );
        expect(
          find.byKey(const ValueKey('qa-review-md-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-review-hidden-issues-banner')),
          findsOneWidget,
        );

        // Passage en Architect · Expert : les 5 onglets et la barre Expert sont visibles.
        prismController.setPrism(
          const SpecForgePrism(
            role: SpecForgeRole.architect,
            roleLevel: SpecForgeRoleLevel.expert,
            infoLevel: SpecForgeInfoLevel.expert,
          ),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('qa-review-tdd-prompt-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-review-features-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-review-fixtures-tab')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('qa-review-expert-meta-bar')),
          findsOneWidget,
        );
      },
    );
  });
}

class _InMemoryPrismProjectStore extends SpecProjectStore {
  _InMemoryPrismProjectStore(super.rootDirectory);

  final Map<String, SpecForgeProject> _projects = <String, SpecForgeProject>{};
  String? _lastActiveId;

  @override
  Future<void> saveProject(SpecForgeProject project) async {
    _projects[project.id] = project;
    _lastActiveId = project.id;
  }

  @override
  Future<SpecForgeProject?> loadProject(String projectId) async =>
      _projects[projectId];

  @override
  Future<void> deleteProject(String projectId) async {
    _projects.remove(projectId);
    if (_lastActiveId == projectId) _lastActiveId = null;
  }

  @override
  Future<List<SpecProjectSummary>> listProjects() async => [
    for (final p in _projects.values)
      SpecProjectSummary(
        id: p.id,
        name: p.name,
        initialIdea: p.initialIdea,
        currentStage: p.currentStage,
        updatedAt: p.updatedAt,
        objectCount: p.businessObjects.length,
        ruleCount: p.businessRules.length,
      ),
  ];

  @override
  Future<String?> getLastActiveProjectId() async => _lastActiveId;

  @override
  Future<void> setLastActiveProjectId(String? projectId) async {
    _lastActiveId = projectId;
  }
}

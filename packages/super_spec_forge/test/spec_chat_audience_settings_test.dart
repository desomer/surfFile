import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _CapturingAiService implements SpecAiService {
  String? lastPrompt;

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
  }) {
    lastPrompt = prompt;
    return const Stream<GeminiStreamEvent>.empty();
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

void main() {
  test(
    'SpecAiProviderSettingsController persiste le métier et le niveau des questions IA',
    () async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final controller = SpecAiProviderSettingsController();
      expect(controller.value.chatRole, SpecAiChatRole.general);
      expect(controller.value.chatLevel, SpecAiChatLevel.intermediate);

      controller.setChatRole(SpecAiChatRole.architect);
      controller.setChatLevel(SpecAiChatLevel.expert);
      await Future<void>.delayed(const Duration(milliseconds: 20));
      controller.dispose();

      final reloaded = SpecAiProviderSettingsController();
      await reloaded.load();
      expect(reloaded.value.chatRole, SpecAiChatRole.architect);
      expect(reloaded.value.chatLevel, SpecAiChatLevel.expert);
      reloaded.dispose();
    },
  );

  test(
    'RoutingSpecAiService injecte la directive métier/niveau dans chaque prompt',
    () async {
      final delegate = _CapturingAiService();
      final router = RoutingSpecAiService(
        providerReader: () => SpecAiProvider.gemini,
        audienceDirectiveReader: () =>
            SpecAiProviderSettings.buildAudienceDirective(
              role: SpecAiChatRole.business,
              level: SpecAiChatLevel.beginner,
            ),
        geminiService: delegate,
      );

      await router
          .streamTurn(stage: SpecForgeStage.vision, prompt: 'Prompt initial')
          .drain<void>();

      expect(delegate.lastPrompt, contains('Prompt initial'));
      expect(delegate.lastPrompt, contains('Métier / Sponsor'));
      expect(delegate.lastPrompt, contains('Débutant'));
    },
  );

  testWidgets(
    'SpecForgeSettingsDialog permet de choisir le métier et le niveau du Chat IA',
    (tester) async {
      final aiController = SpecAiProviderSettingsController(persist: false);
      final geminiKeyController = GeminiFallbackApiKeyController(
        persist: false,
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => SpecForgeSettingsDialog.show(
                  context,
                  geminiApiKeyController: geminiKeyController,
                  aiProviderController: aiController,
                  resolveEnvApiKey: () async => '',
                ),
                child: const Text('Ouvrir'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Ouvrir'));
      await tester.pumpAndSettle();

      // À cette largeur, le menu des rubriques passe au-dessus du contenu.
      await tester.tap(
        find.byKey(const ValueKey('spec-forge-settings-tab-chat')),
      );
      await tester.pumpAndSettle();

      final roleChip = find.byKey(
        const ValueKey('spec-forge-chat-role-product_owner'),
      );
      await tester.ensureVisible(roleChip);
      await tester.tap(roleChip);
      await tester.pumpAndSettle();
      expect(aiController.value.chatRole, SpecAiChatRole.productOwner);

      final expertLabel = find.text('Expert');
      await tester.ensureVisible(expertLabel);
      await tester.tap(expertLabel);
      await tester.pumpAndSettle();
      expect(aiController.value.chatLevel, SpecAiChatLevel.expert);

      aiController.dispose();
      geminiKeyController.dispose();
    },
  );

  testWidgets(
    'Modale Context IA affiche l’onglet Métier / Niveau entre System et Guide statique',
    (tester) async {
      tester.view.physicalSize = const Size(1400, 900);
      tester.view.devicePixelRatio = 1.0;
      addTearDown(tester.view.reset);

      final directive = SpecAiProviderSettings.buildAudienceDirective(
        role: SpecAiChatRole.architect,
        level: SpecAiChatLevel.expert,
        prism: const SpecForgePrism(
          role: SpecForgeRole.product,
          roleLevel: SpecForgeRoleLevel.expert,
          infoLevel: SpecForgeInfoLevel.light,
        ),
      );
      final snapshot = SpecAiContextSnapshot(
        scopeKey: 'spec:vision',
        title: 'Vision',
        isLivePreview: true,
        capturedAt: DateTime.utc(2026, 12, 3),
        speedMode: VibeAiSpeedMode.fast,
        questioningLevel: VibeQuestioningLevel.balanced,
        enforceJsonResponse: true,
        systemInstruction: 'Instruction système',
        audienceDirective: directive,
        staticGuide: 'Guide statique',
        prompt: 'Prompt dynamique',
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Builder(
              builder: (context) => ElevatedButton(
                onPressed: () => showSpecAiContextDialog(
                  context,
                  inspection: SpecAiContextInspection(preview: snapshot),
                ),
                child: const Text('Context'),
              ),
            ),
          ),
        ),
      );

      await tester.tap(find.text('Context'));
      await tester.pumpAndSettle();

      final systemTab = find.byKey(const ValueKey('spec-ai-context-tab-system'));
      final audienceTab = find.byKey(
        const ValueKey('spec-ai-context-tab-audience'),
      );
      final guideTab = find.byKey(const ValueKey('spec-ai-context-tab-guide'));

      expect(systemTab, findsOneWidget);
      expect(audienceTab, findsOneWidget);
      expect(guideTab, findsOneWidget);

      final systemX = tester.getTopLeft(systemTab).dx;
      final audienceX = tester.getTopLeft(audienceTab).dx;
      final guideX = tester.getTopLeft(guideTab).dx;
      expect(audienceX, greaterThan(systemX));
      expect(audienceX, lessThan(guideX));

      await tester.tap(audienceTab);
      await tester.pumpAndSettle();

      final content = tester
          .widget<SelectableText>(
            find.byKey(const ValueKey('spec-ai-context-content')),
          )
          .textSpan!
          .toPlainText();
      expect(content, contains('Rôle Prisme : Product'));
      expect(content, contains('Contraintes Prisme Product'));
      expect(content, contains('Niveau du Prisme : Expert'));
      expect(content, contains('Niveau d’information : Light'));
      expect(content, contains('Architecte / Tech Lead'));
      expect(content, contains('Expert'));
    },
  );
}

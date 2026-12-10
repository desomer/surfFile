/// Tests unitaires et widgets pour le remplacement de « Imprimer / PDF » par
/// « Résumer » dans le visualiseur Markdown (`showSpecMarkdownViewerDialog`)
/// ainsi que l'extraction de sections et la construction de prompts IA.
library;

import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

class _FakeSummaryAiService implements SpecAiService {
  _FakeSummaryAiService({
    this.chunks = const <String>[],
    this.error,
    this.controller,
  });

  final List<String> chunks;
  final Object? error;
  final StreamController<GeminiStreamEvent>? controller;

  String? lastPrompt;
  String? lastSystemInstruction;
  bool? lastEnforceJson;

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
    lastSystemInstruction = systemInstructionOverride;
    lastEnforceJson = enforceJsonResponse;

    if (controller != null) {
      return controller!.stream;
    }
    return _emitChunks();
  }

  Stream<GeminiStreamEvent> _emitChunks() async* {
    if (error != null) {
      throw error!;
    }
    var accumulated = '';
    for (var i = 0; i < chunks.length; i++) {
      final chunk = chunks[i];
      accumulated += chunk;
      yield GeminiStreamEvent(
        deltaText: chunk,
        accumulatedText: accumulated,
        isDone: i == chunks.length - 1,
        usedContextCache: false,
      );
    }
  }

  @override
  Future<void> warmUp(
    SpecForgeStage stage, {
    VibeAiSpeedMode speedMode = VibeAiSpeedMode.fast,
    List<VibeToolDeclaration> tools = const <VibeToolDeclaration>[],
  }) async {}
}

const String _sampleMarkdown = '''
# Dossier de spécification — Gestion de budget IT

> Généré par SuperSpecForge

## 1. Cadrage & Acteurs

Pilotage du budget IT par direction et enveloppes CAPEX/OPEX.

```markdown
## Faux titre dans un bloc de code
```

## 2. Règles de gestion

- RG-001 : Validation obligatoire au-delà de 50 k€.
- RG-002 : Suivi des licences SaaS renouvelables.

## 3. Architecture & Risques

API REST sécurisée et risque de dérive des coûts cloud.
''';

void main() {
  group('MarkdownSummaryAi', () {
    test('extractSections extrait les sections H2 en ignorant les blocs de code', () {
      final sections = MarkdownSummaryAi.extractSections(_sampleMarkdown);
      expect(sections.map((s) => s.title).toList(), [
        '1. Cadrage & Acteurs',
        '2. Règles de gestion',
        '3. Architecture & Risques',
      ]);
      expect(
        sections.every((s) => !s.title.contains('Faux titre')),
        isTrue,
      );
    });

    test('filterMarkdownForSections ne conserve que les sections sélectionnées avec le H1', () {
      final sections = MarkdownSummaryAi.extractSections(_sampleMarkdown);
      final filtered = MarkdownSummaryAi.filterMarkdownForSections(
        _sampleMarkdown,
        {sections[1].id},
      );
      expect(filtered, contains('# Dossier de spécification — Gestion de budget IT'));
      expect(filtered, contains('## 2. Règles de gestion'));
      expect(filtered, contains('RG-001'));
      expect(filtered, isNot(contains('## 1. Cadrage & Acteurs')));
      expect(filtered, isNot(contains('## 3. Architecture & Risques')));
    });

    test('buildPrompt et buildCopyablePrompt incluent prisme, style, longueur, parties et consignes', () {
      final sections = MarkdownSummaryAi.extractSections(_sampleMarkdown);
      final options = MarkdownSummaryOptions(
        style: MarkdownSummaryStyle.decisionsRisks,
        length: MarkdownSummaryLength.ultraShort,
        prism: MarkdownSummaryPrism.executiveSponsor,
        detailLevel: SpecForgeInfoLevel.light,
        includeMermaid: true,
        selectedSectionIds: {sections[2].id},
        customInstructions: 'Mettre en avant le risque financier.',
      );

      final prompt = MarkdownSummaryAi.buildPrompt(
        title: 'Gestion de budget IT',
        markdown: _sampleMarkdown,
        options: options,
      );
      expect(prompt, contains('Décisions & risques'));
      expect(prompt, contains('Ultra-court'));
      expect(prompt, contains('Direction / Sponsor'));
      expect(prompt, contains('Light'));
      expect(prompt, contains('3. Architecture & Risques'));
      expect(prompt, contains('Mettre en avant le risque financier.'));
      expect(prompt, isNot(contains('RG-001')));

      final copyable = MarkdownSummaryAi.buildCopyablePrompt(
        title: 'Gestion de budget IT',
        markdown: _sampleMarkdown,
        options: options,
      );
      expect(copyable, contains('Markdown GFM'));
      expect(copyable, contains(prompt));
    });

    test('sanitizeSummaryMarkdown retire les fences markdown englobantes', () {
      expect(
        MarkdownSummaryAi.sanitizeSummaryMarkdown(
          '```markdown\n# Résumé\n\n- Point clé\n```',
        ),
        '# Résumé\n\n- Point clé',
      );
    });

    test('SpecMarkdownHtmlBuilder expose setMarkdown et embarque window.print()', () {
      final html = SpecMarkdownHtmlBuilder.buildHtml(
        markdown: _sampleMarkdown,
        title: 'Test',
      );
      expect(SpecMarkdownHtmlBuilder.embedsPrintButton, isTrue);
      expect(SpecMarkdownHtmlBuilder.htmlContainsPrintButton(html), isTrue);
      expect(html, contains('setMarkdown: function'));
    });
  });

  group('showSpecMarkdownViewerDialog — Résumer', () {
    testWidgets(
      'masque Imprimer / PDF quand la WebView l’embarque, configure puis génère un résumé avec bascule Document / Résumé',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        String? copiedClipboard;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(SystemChannels.platform, (call) async {
              if (call.method == 'Clipboard.setData') {
                final args = call.arguments as Map<Object?, Object?>;
                copiedClipboard = args['text'] as String?;
              }
              return null;
            });
        addTearDown(() {
          TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
              .setMockMethodCallHandler(SystemChannels.platform, null);
        });

        final fakeAi = _FakeSummaryAiService(
          chunks: const <String>[
            '# Résumé — Gestion de budget IT\n\n',
            '- Point clé 1 : Enveloppes CAPEX/OPEX.\n',
          ],
        );
        final prismController = SpecForgePrismController(
          initialPrism: const SpecForgePrism(
            role: SpecForgeRole.product,
            infoLevel: SpecForgeInfoLevel.light,
          ),
          persist: false,
        );
        addTearDown(prismController.dispose);

        final executedJs = <String>[];
        final launchedFiles = <File>[];

        await tester.pumpWidget(
          MaterialApp(
            home: SpecAiServiceScope(
              aiService: fakeAi,
              child: SpecForgePrismScope(
                controller: prismController,
                child: Scaffold(
                  body: Builder(
                    builder: (ctx) => Center(
                      child: ElevatedButton(
                        key: const ValueKey('open-viewer'),
                        onPressed: () => showSpecMarkdownViewerDialog(
                          ctx,
                          markdown: _sampleMarkdown,
                          title: 'Dossier de spécification — Gestion de budget IT',
                          filenameStem: 'budget_it',
                          openInBrowser: (file) async {
                            launchedFiles.add(file);
                          },
                          surfaceBuilder: (context, htmlFile, registerJs) {
                            registerJs((js) async {
                              executedJs.add(js);
                            });
                            return const SizedBox(
                              key: ValueKey('mock-webview'),
                              child: Center(child: Text('Mock WebView')),
                            );
                          },
                        ),
                        child: const Text('Ouvrir'),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('open-viewer')));
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          if (find.byKey(const ValueKey('mock-webview')).evaluate().isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }

        // Le bouton « Imprimer / PDF » est retiré car présent dans la WebView,
        // remplacé par le bouton « Résumer ».
        expect(find.byKey(const ValueKey('spec-md-viewer-print')), findsNothing);
        expect(
          find.byKey(const ValueKey('spec-md-viewer-summarize')),
          findsOneWidget,
        );

        // Ouvrir la fenêtre de configuration du résumé.
        await tester.tap(find.byKey(const ValueKey('spec-md-viewer-summarize')));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-md-summary-config-dialog')),
          findsOneWidget,
        );

        // Prisme pré-rempli depuis SpecForgePrismScope (Product + Light).
        final productChip = tester.widget<ChoiceChip>(
          find.byKey(const ValueKey('spec-md-summary-prism-product')),
        );
        expect(productChip.selected, isTrue);
        final lightChip = tester.widget<ChoiceChip>(
          find.byKey(const ValueKey('spec-md-summary-detail-light')),
        );
        expect(lightChip.selected, isTrue);

        // Choisir une section spécifique + style Plan d'action + consigne.
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-scope-custom')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-sections-clear')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-section-sec_1')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-style-action_plan')),
        );
        await tester.pumpAndSettle();
        await tester.enterText(
          find.byKey(const ValueKey('spec-md-summary-instructions')),
          'Prioriser les règles critiques.',
        );
        await tester.pumpAndSettle();

        // Copier le prompt avant de lancer l'IA.
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-copy-prompt')),
        );
        await tester.pumpAndSettle();
        expect(copiedClipboard, isNotNull);
        expect(copiedClipboard, contains('Plan d’action'));
        expect(copiedClipboard, contains('2. Règles de gestion'));
        expect(copiedClipboard, contains('Prioriser les règles critiques.'));
        expect(
          find.byKey(const ValueKey('spec-md-summary-copy-feedback')),
          findsOneWidget,
        );

        // Lancer la génération IA.
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-generate')),
        );
        await tester.pumpAndSettle();

        expect(fakeAi.lastEnforceJson, isFalse);
        expect(fakeAi.lastPrompt, contains('2. Règles de gestion'));
        expect(fakeAi.lastPrompt, isNot(contains('3. Architecture & Risques')));
        expect(
          executedJs.any(
            (js) =>
                js.contains('setMarkdown(') &&
                js.contains('Résumé — Gestion de budget IT'),
          ),
          isTrue,
        );

        // Les puces Document / Résumé sont présentes et « Résumé » est actif.
        expect(
          find.byKey(const ValueKey('spec-md-viewer-view-original')),
          findsOneWidget,
        );
        expect(
          find.byKey(const ValueKey('spec-md-viewer-view-summary')),
          findsOneWidget,
        );

        // Ouvrir dans le navigateur exporte bien le résumé actif.
        await tester.tap(
          find.byKey(const ValueKey('spec-md-viewer-open-browser')),
        );
        await tester.pump();
        for (var i = 0; i < 30 && launchedFiles.isEmpty; i++) {
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }
        expect(launchedFiles.length, 1);
        expect(launchedFiles.single.path, contains('budget_it_resume.html'));
        final exportedSummaryHtml = await tester.runAsync(
          () => launchedFiles.single.readAsString(),
        );
        expect(exportedSummaryHtml, contains('Point clé 1'));

        // Revenir au document complet met à jour la WebView avec l'original.
        executedJs.clear();
        await tester.tap(
          find.byKey(const ValueKey('spec-md-viewer-view-original')),
        );
        await tester.pumpAndSettle();
        expect(
          executedJs.any(
            (js) =>
                js.contains('setMarkdown(') &&
                js.contains('1. Cadrage & Acteurs'),
          ),
          isTrue,
        );
      },
    );

    testWidgets(
      'affiche un panneau d’erreur avec retour au document si le service IA échoue',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final failingAi = _FakeSummaryAiService(
          error: StateError('Clé API absente'),
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    key: const ValueKey('open-viewer-err'),
                    onPressed: () => showSpecMarkdownViewerDialog(
                      ctx,
                      markdown: _sampleMarkdown,
                      title: 'Document test',
                      aiService: failingAi,
                      surfaceBuilder: (context, htmlFile, registerJs) {
                        registerJs((_) async {});
                        return const SizedBox(
                          key: ValueKey('mock-webview-err'),
                          child: Text('WebView'),
                        );
                      },
                    ),
                    child: const Text('Ouvrir'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('open-viewer-err')));
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          if (find
              .byKey(const ValueKey('mock-webview-err'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }

        await tester.tap(find.byKey(const ValueKey('spec-md-viewer-summarize')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-generate')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-md-viewer-summary-error')),
          findsOneWidget,
        );
        expect(find.textContaining('Clé API absente'), findsOneWidget);

        await tester.tap(
          find.byKey(const ValueKey('spec-md-viewer-summary-back-original')),
        );
        await tester.pumpAndSettle();
        expect(
          find.byKey(const ValueKey('spec-md-viewer-summary-error')),
          findsNothing,
        );
      },
    );

    testWidgets(
      'affiche l’aperçu Markdown en cours de streaming sans erreur MaterialLocalizations sous material_ui',
      (tester) async {
        tester.view.physicalSize = const Size(1440, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final streamController = StreamController<GeminiStreamEvent>();
        addTearDown(() {
          if (!streamController.isClosed) {
            unawaited(streamController.close());
          }
        });
        final streamingAi = _FakeSummaryAiService(controller: streamController);

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: Builder(
                builder: (ctx) => Center(
                  child: ElevatedButton(
                    key: const ValueKey('open-viewer-stream'),
                    onPressed: () => showSpecMarkdownViewerDialog(
                      ctx,
                      markdown: _sampleMarkdown,
                      title: 'Document streaming',
                      aiService: streamingAi,
                      surfaceBuilder: (context, htmlFile, registerJs) {
                        registerJs((_) async {});
                        return const SizedBox(
                          key: ValueKey('mock-webview-stream'),
                          child: Text('WebView'),
                        );
                      },
                    ),
                    child: const Text('Ouvrir'),
                  ),
                ),
              ),
            ),
          ),
        );

        await tester.tap(find.byKey(const ValueKey('open-viewer-stream')));
        await tester.pump();
        for (var i = 0; i < 30; i++) {
          if (find
              .byKey(const ValueKey('mock-webview-stream'))
              .evaluate()
              .isNotEmpty) {
            break;
          }
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
          await tester.pump(const Duration(milliseconds: 20));
        }

        await tester.tap(find.byKey(const ValueKey('spec-md-viewer-summarize')));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('spec-md-summary-generate')),
        );
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));

        streamController.add(
          const GeminiStreamEvent(
            deltaText: '# Synthèse en cours\n\n- Enjeu budgétaire',
            accumulatedText: '# Synthèse en cours\n\n- Enjeu budgétaire',
            isDone: false,
            usedContextCache: false,
          ),
        );
        await tester.pump();

        expect(tester.takeException(), isNull);
        expect(
          find.byKey(const ValueKey('spec-md-viewer-summary-streaming-body')),
          findsOneWidget,
        );

        unawaited(streamController.close());
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 300));
        expect(
          find.byKey(const ValueKey('spec-md-viewer-summary-streaming')),
          findsNothing,
        );
      },
    );
  });
}

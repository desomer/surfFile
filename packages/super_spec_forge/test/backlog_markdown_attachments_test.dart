import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

/// PNG 1x1 transparent valide pour tester `Image.file`.
final Uint8List _validPng1x1 = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNkYAAAAAYAAjCB0C8AAAAASUVORK5CYII=',
);

void main() {
  group('Pièces jointes Markdown — Persistance Git, déduplication & garde-fous', () {
    test(
      'persiste images & documents dans attachments/, déduplique par hash, contrôle 3 Mo / 15 Mo et protège contre la traversée',
      () async {
        final tempDir = await Directory.systemTemp.createTemp(
          'spec_forge_md_attachments_',
        );
        addTearDown(() async {
          if (await tempDir.exists()) {
            await tempDir.delete(recursive: true);
          }
        });

        final controller = SpecForgeController(
          store: SpecProjectStore(tempDir),
        );
        addTearDown(controller.dispose);
        await controller.initialize(restoreLastProject: false);

        // 1. Sauvegarde d'une image PNG dans Build (backlog racine)
        final img1 = await controller.saveBacklogAttachment(
          scope: RequestsBacklogScope.build,
          bytes: _validPng1x1,
          fileName: 'Capture Écran.png',
          mimeType: 'image/png',
        );
        expect(img1.isImage, isTrue);
        expect(img1.deduplicated, isFalse);
        expect(img1.isLargeForGit, isFalse);
        expect(img1.relativePath, startsWith('attachments/capture-ecran-'));
        expect(img1.relativePath, endsWith('.png'));
        expect(img1.file.existsSync(), isTrue);
        expect(img1.toMarkdownSnippet(), startsWith('![Capture Écran](attachments/'));

        // 2. Déduplication par hash si même contenu inséré une 2e fois
        final imgDup = await controller.saveBacklogAttachment(
          scope: RequestsBacklogScope.build,
          bytes: _validPng1x1,
          fileName: 'Capture Écran.png',
          mimeType: 'image/png',
        );
        expect(imgDup.deduplicated, isTrue);
        expect(imgDup.relativePath, img1.relativePath);

        // 3. Sauvegarde d'un document PDF
        final pdfBytes = Uint8List.fromList(utf8.encode('%PDF-1.4 sample'));
        final doc = await controller.saveBacklogAttachment(
          scope: RequestsBacklogScope.build,
          bytes: pdfBytes,
          fileName: 'Cahier des charges.pdf',
          mimeType: 'application/pdf',
        );
        expect(doc.isImage, isFalse);
        expect(doc.relativePath, startsWith('attachments/cahier-des-charges-'));
        expect(doc.relativePath, endsWith('.pdf'));
        expect(
          doc.toMarkdownSnippet(),
          '[Cahier des charges.pdf](${doc.relativePath})',
        );

        // 4. Seuil avertissement Git (> 3 Mo) et rejet limite (> 15 Mo)
        final largeBytes = Uint8List(3 * 1024 * 1024 + 16);
        final largeDoc = await controller.saveBacklogAttachment(
          scope: RequestsBacklogScope.build,
          bytes: largeBytes,
          fileName: 'export-volumineux.zip',
          mimeType: 'application/zip',
        );
        expect(largeDoc.isLargeForGit, isTrue);

        final oversized = Uint8List(RunCatalogStore.maxAttachmentBytes + 1);
        expect(
          () => controller.saveBacklogAttachment(
            scope: RequestsBacklogScope.build,
            bytes: oversized,
            fileName: 'trop-gros.zip',
          ),
          throwsA(isA<FormatException>()),
        );

        // 5. Protection anti-traversée lors de la résolution
        expect(
          controller.resolveBacklogAttachmentFile(
            scope: RequestsBacklogScope.build,
            href: img1.relativePath,
          )?.path,
          img1.file.path,
        );
        expect(
          controller.resolveBacklogAttachmentFile(
            scope: RequestsBacklogScope.build,
            href: '../catalog.json',
          ),
          isNull,
        );
        expect(
          controller.resolveBacklogAttachmentFile(
            scope: RequestsBacklogScope.build,
            href: 'attachments/../../secret.txt',
          ),
          isNull,
        );
        expect(
          controller.resolveBacklogAttachmentFile(
            scope: RequestsBacklogScope.build,
            href: r'C:\Windows\win.ini',
          ),
          isNull,
        );

        // 6. Ouverture système des liens locaux vs URLs web
        String? launchedTarget;
        bool? launchedLocal;
        final openedDoc = await controller.openBacklogMarkdownLink(
          scope: RequestsBacklogScope.build,
          href: doc.relativePath,
          launcher: (target, {required isLocalFile}) async {
            launchedTarget = target;
            launchedLocal = isLocalFile;
            return true;
          },
        );
        expect(openedDoc, isTrue);
        expect(launchedTarget, doc.file.path);
        expect(launchedLocal, isTrue);

        final openedWeb = await controller.openBacklogMarkdownLink(
          scope: RequestsBacklogScope.build,
          href: 'https://example.com/specs',
          launcher: (target, {required isLocalFile}) async {
            launchedTarget = target;
            launchedLocal = isLocalFile;
            return true;
          },
        );
        expect(openedWeb, isTrue);
        expect(launchedTarget, 'https://example.com/specs');
        expect(launchedLocal, isFalse);

        // 7. Isolation par backlog (un 2e backlog stocke dans backlogs/<slug>/attachments/)
        final sprint = await controller.createBacklog(
          name: 'Sprint 20',
          scope: RequestsBacklogScope.build,
        );
        final sprintImg = await controller.saveBacklogAttachment(
          scope: RequestsBacklogScope.build,
          bytes: _validPng1x1,
          fileName: 'wireframe.png',
          mimeType: 'image/png',
        );
        expect(
          sprintImg.file.path,
          contains('${Platform.pathSeparator}backlogs${Platform.pathSeparator}${sprint.folderSlug}'),
        );
        expect(sprintImg.file.existsSync(), isTrue);
      },
    );
  });

  group('Éditeur Markdown & Preview — Images visibles et documents cliquables', () {
    testWidgets(
      'insère image et document via la barre Markdown, affiche l’image dans la preview et ouvre le lien document au clic',
      (tester) async {
        tester.view.physicalSize = const Size(1600, 960);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(tester.view.resetPhysicalSize);
        addTearDown(tester.view.resetDevicePixelRatio);

        final tempDir = Directory.systemTemp.createTempSync(
          'spec_forge_md_editor_att_',
        );
        addTearDown(() {
          if (tempDir.existsSync()) tempDir.deleteSync(recursive: true);
        });

        final storedFiles = <String, File>{};
        String? tappedHref;
        var pickerCall = 0;

        final req = RunRequest(
          id: 'req_att_ui',
          code: 'REQ-001',
          title: 'Ticket avec médias',
          description: '### Contexte\nVoir pièces jointes ci-dessous :',
          type: RunRequestType.productEnhancement,
        );

        await tester.pumpWidget(
          MaterialApp(
            home: Scaffold(
              body: RunRequestEditorView(
                request: req,
                runCatalog: RunCatalog.empty,
                domainCatalog: DomainCatalog.empty,
                adrCatalog: AdrCatalog.empty,
                backlogScope: RequestsBacklogScope.build,
                onCancel: () {},
                onSave: (_) async {},
                pickAttachments: () async {
                  pickerCall++;
                  if (pickerCall == 1) {
                    return <VibeChatAttachment>[
                      VibeChatAttachment(
                        name: 'maquette.png',
                        mimeType: 'image/png',
                        bytes: _validPng1x1,
                      ),
                    ];
                  }
                  return <VibeChatAttachment>[
                    VibeChatAttachment(
                      name: 'spec-api.pdf',
                      mimeType: 'application/pdf',
                      bytes: Uint8List.fromList(utf8.encode('%PDF-1.4')),
                    ),
                  ];
                },
                onStoreAttachment: (att) async {
                  final f = File(
                    '${tempDir.path}${Platform.pathSeparator}${att.name}',
                  )..writeAsBytesSync(att.bytes);
                  final rel = 'attachments/${att.name}';
                  storedFiles[rel] = f;
                  return BacklogStoredAttachment(
                    relativePath: rel,
                    fileName: att.name,
                    displayLabel: att.isImage ? 'maquette' : att.name,
                    file: f,
                    sizeBytes: att.bytes.length,
                    isImage: att.isImage,
                    deduplicated: false,
                    isLargeForGit: false,
                  );
                },
                imageFileResolver: (href) => storedFiles[href],
                onTapLink: (href) => tappedHref = href,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();

        // 1. Insérer une image -> visible dans la preview
        await tester.tap(find.byKey(const ValueKey('md-tool-insert-image')));
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('md-image-attachments/maquette.png')),
          findsOneWidget,
        );
        expect(
          find.descendant(
            of: find.byKey(const ValueKey('md-image-attachments/maquette.png')),
            matching: find.byType(Image),
          ),
          findsOneWidget,
        );

        // 2. Insérer un document -> lien cliquable dans la preview
        await tester.tap(find.byKey(const ValueKey('md-tool-insert-doc')));
        await tester.pumpAndSettle();

        final docLink = find.byKey(
          const ValueKey('md-link-attachments/spec-api.pdf'),
        );
        expect(docLink, findsOneWidget);
        await tester.ensureVisible(docLink);
        await tester.tap(docLink);
        await tester.pumpAndSettle();
        expect(tappedHref, 'attachments/spec-api.pdf');
      },
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_spec_forge/super_spec_forge.dart';

import 'classic_menu.dart';

class _WorkspaceCreationController extends SpecForgeController {
  _WorkspaceCreationController(Directory initial)
    : super(
        enableAutoSearchIndex: false,
        workspaceStore: SpecWorkspaceStore(
          fallbackRootDirectory: initial,
          usePreferences: false,
        ),
      );

  bool creationFinished = false;

  @override
  Future<void> createWorkspace(
    Directory directory, {
    required String name,
    bool allowNonEmpty = true,
    bool restoreLastProject = true,
  }) async {
    try {
      await super.createWorkspace(
        directory,
        name: name,
        allowNonEmpty: allowNonEmpty,
        restoreLastProject: restoreLastProject,
      );
    } finally {
      creationFinished = true;
    }
  }
}

void main() {
  group('SpecStorageSlug & SpecStorageIo', () {
    test('génère des slugs lisibles sans accents et protégés Windows', () {
      expect(
        SpecStorageSlug.slugify('Gestion de flotte — Véhicules'),
        'gestion-de-flotte-vehicules',
      );
      expect(
        SpecStorageSlug.slugify('DeliveryNoteLine', separator: '_'),
        'delivery_note_line',
      );
      expect(SpecStorageSlug.slugify('CON', fallback: 'obj'), 'obj-con');
      expect(SpecStorageSlug.slugify('nul', fallback: 'item'), 'item-nul');
      expect(
        SpecStorageSlug.slugify('   ', fallback: 'project'),
        'project',
      );
      expect(
        SpecStorageSlug.safeTechnicalFolderName('proj_QES4tyB6fB'),
        'proj_QES4tyB6fB',
      );
      expect(
        SpecStorageSlug.safeTechnicalFolderName('CON', fallback: 'project'),
        'project_CON',
      );
      expect(
        SpecStorageSlug.safeTechnicalFolderName('proj/bad:name*1'),
        'proj_bad_name_1',
      );
    });

    test(
      'résout les collisions de noms de fichiers de manière déterministe',
      () {
        final assigned =
            SpecStorageSlug.assignUniqueJsonFiles<({String id, String name})>(
              [
                (id: 'id_alpha_1', name: 'Commande'),
                (id: 'id_beta_2', name: 'Commande'),
              ],
              labelFor: (e) => e.name,
              idFor: (e) => e.id,
            );
        expect(assigned.keys.toList(), [
          'commande.json',
          'commande__idbeta2.json',
        ]);
      },
    );

    test('encodePrettyJson garantit LF sans CRLF et newline finale', () {
      final encoded = SpecStorageIo.encodePrettyJson({
        'title': 'Ligne 1\r\nLigne 2',
      });
      expect(encoded.contains('\r'), isFalse);
      expect(encoded.endsWith('\n'), isTrue);
      expect(encoded.endsWith('\n\n'), isFalse);
    });
  });

  group('Persistance v3 découpée par dossier (Git-friendly)', () {
    test('SpecProjectStore conserve les chemins et élague les suppressions', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_split_v3_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final sep = Platform.pathSeparator;
      final store = SpecProjectStore(tempDir);
      final obj1 = BusinessObjectSpec(
        id: 'obj_1',
        name: 'Véhicule',
        technicalName: 'Vehicle',
      );
      final obj2 = BusinessObjectSpec(
        id: 'obj_2',
        name: 'Réservation',
        technicalName: 'Reservation',
      );
      final rule1 = BusinessRuleSpec(
        id: 'r_1',
        code: 'RG-001',
        title: 'Disponibilité véhicule',
      );
      final rule2 = BusinessRuleSpec(
        id: 'r_2',
        code: 'RG-002',
        title: 'Kilométrage positif',
      );

      final project = SpecForgeProject.fromIdea(
        idea: 'Suivi de flotte',
        name: 'Flotte Auto',
        id: 'proj_flotte',
      ).copyWith(businessObjects: [obj2, obj1], businessRules: [rule1, rule2]);

      await store.saveProject(project);

      final projDir = '${tempDir.path}${sep}projects${sep}flotte-auto--ojflotte';
      final obj1File = File(
        '$projDir${sep}spec${sep}business_objects${sep}vehicle.json',
      );
      final obj2File = File(
        '$projDir${sep}spec${sep}business_objects${sep}reservation.json',
      );
      final rule1File = File(
        '$projDir${sep}spec${sep}business_rules${sep}rg-001-disponibilite-vehicule.json',
      );
      final rule2File = File(
        '$projDir${sep}spec${sep}business_rules${sep}rg-002-kilometrage-positif.json',
      );

      expect(await obj1File.exists(), isTrue);
      expect(await obj2File.exists(), isTrue);
      expect(await rule1File.exists(), isTrue);
      expect(await rule2File.exists(), isTrue);

      // L'ordre initial [obj2, obj1] est préservé au rechargement grâce à _order.json.
      final loaded = await store.loadProject('proj_flotte');
      expect(loaded, isNotNull);
      expect(loaded!.businessObjects.map((o) => o.id).toList(), [
        'obj_2',
        'obj_1',
      ]);
      expect(loaded.businessRules.map((r) => r.id).toList(), ['r_1', 'r_2']);

      // Modification d'un seul objet : l'autre fichier objet et les règles ne sont pas réécrits.
      final past = DateTime(2020, 1, 1);
      obj1File.setLastModifiedSync(past);
      obj2File.setLastModifiedSync(past);
      rule1File.setLastModifiedSync(past);

      final updatedObj1 = project.copyWith(
        businessObjects: [
          obj2,
          obj1.copyWith(description: 'Véhicule immatriculé'),
        ],
      );
      await store.saveProject(updatedObj1);

      expect(obj1File.lastModifiedSync().isAfter(past), isTrue);
      expect(obj2File.lastModifiedSync(), equals(past));
      expect(rule1File.lastModifiedSync(), equals(past));

      // Un changement de nom ne déplace pas le fichier, même après réouverture.
      final renamed = updatedObj1.copyWith(
        businessObjects: [
          obj1.copyWith(technicalName: 'FleetVehicle'),
          obj2,
        ],
        businessRules: [rule1.copyWith(code: 'RG-099', title: 'Disponibilité')],
      );
      final reopenedStore = SpecProjectStore(tempDir);
      await reopenedStore.saveProject(renamed);

      expect(await obj1File.exists(), isTrue);
      expect(
        await File(
          '$projDir${sep}spec${sep}business_objects${sep}fleet_vehicle.json',
        ).exists(),
        isFalse,
      );
      expect(await rule1File.exists(), isTrue);
      expect(await rule2File.exists(), isFalse);
      expect(await reopenedStore.loadProject(project.id), renamed);

      final summaries = await store.listProjects();
      expect(summaries.single.objectCount, 2);
      expect(summaries.single.ruleCount, 1);
      expect(summaries.single.folderName, 'flotte-auto--ojflotte');
    });

    test('SpecProjectStore alloue un nom lisible et conserve les dossiers historiques', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_proj_id_dir_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final sep = Platform.pathSeparator;
      final store = SpecProjectStore(tempDir);
      final project = SpecForgeProject.fromIdea(
        idea: 'Pilotage budgétaire IT',
        name: 'Gestion de budget IT — Direction & CAPEX',
        id: 'proj_QES4tyB6fB',
      );
      await store.saveProject(project);

      final expectedDir = Directory(
        '${tempDir.path}${sep}projects${sep}gestion-de-budget-it-direction-capex--s4tyb6fb',
      );
      expect(await expectedDir.exists(), isTrue);
      final renamed = project.copyWith(name: 'Nouveau libellé');
      await SpecProjectStore(tempDir).saveProject(renamed);
      expect(await expectedDir.exists(), isTrue);
      final legacyDir = await expectedDir.rename(
        '${tempDir.path}${sep}projects${sep}proj_QES4tyB6fB',
      );
      final reopened = SpecProjectStore(tempDir);
      await reopened.saveProject(project);
      expect(
        (await reopened.listProjects()).single.folderName,
        'proj_QES4tyB6fB',
      );
      expect(await legacyDir.exists(), isTrue);
      expect(await expectedDir.exists(), isFalse);
      expect(await reopened.loadProject(project.id), project);
    });

    test('les projets aux suffixes identiques ne se remplacent pas', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_proj_collision_');
      addTearDown(() => tempDir.delete(recursive: true));
      final store = SpecProjectStore(tempDir);
      final first = SpecForgeProject.fromIdea(
        idea: 'Premier projet',
        name: 'Flotte',
        id: 'proj_one_same0123',
      );
      final second = SpecForgeProject.fromIdea(
        idea: 'Second projet',
        name: 'FLOTTE',
        id: 'proj_two_same0123',
      );
      await Future.wait([store.saveProject(first), store.saveProject(second)]);
      final reopened = SpecProjectStore(tempDir);
      expect(
        (await reopened.listProjects()).map((p) => p.folderName),
        unorderedEquals(['flotte--same0123', 'flotte--same0123__same0123']),
      );
      expect(await reopened.loadProject(first.id), first);
      expect(await reopened.loadProject(second.id), second);
    });

    test('un ID de projet ambigu empêche la sauvegarde sans écraser les manifestes', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_proj_ambiguous_');
      addTearDown(() => tempDir.delete(recursive: true));
      final store = SpecProjectStore(tempDir);
      final project = SpecForgeProject.fromIdea(idea: 'Flotte');
      await store.saveProject(project);
      final sep = Platform.pathSeparator;
      final projectRoot = '${tempDir.path}${sep}projects';
      final original = File(
        '$projectRoot$sep${(await store.listProjects()).single.folderName}'
        '${sep}project.json',
      );
      final duplicate = File('$projectRoot${sep}copie${sep}project.json');
      await duplicate.parent.create();
      await original.copy(duplicate.path);
      final before = await original.readAsString();

      final reopened = SpecProjectStore(tempDir);
      await expectLater(
        reopened.saveProject(project.copyWith(name: 'Nouveau libellé')),
        throwsFormatException,
      );
      expect(await original.readAsString(), before);
      expect(await duplicate.readAsString(), before);
    });

    test('CompanyGlossaryStore et ModelDictionaryStore découpent termes et règles', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_refs_v3_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final sep = Platform.pathSeparator;
      final glossaryStore = CompanyGlossaryStore(tempDir);
      final termA = CompanyGlossaryTerm(id: 'cg_a', term: 'Bon de livraison');
      final termB = CompanyGlossaryTerm(id: 'cg_b', term: 'Avoir client');
      await glossaryStore.saveGlossary(
        CompanyGlossary(terms: [termA, termB], conventions: const ['EUR HT']),
      );

      final termAFile = File(
        '${tempDir.path}${sep}glossary${sep}terms${sep}bon-de-livraison.json',
      );
      final termBFile = File(
        '${tempDir.path}${sep}glossary${sep}terms${sep}avoir-client.json',
      );
      expect(await termAFile.exists(), isTrue);
      expect(await termBFile.exists(), isTrue);
      expect(
        await File('${tempDir.path}${sep}glossary${sep}glossary.json').exists(),
        isTrue,
      );

      final past = DateTime(2020, 1, 1);
      termAFile.setLastModifiedSync(past);
      termBFile.setLastModifiedSync(past);

      await glossaryStore.saveGlossary(
        CompanyGlossary(
          terms: [
            termA.copyWith(definition: 'Remise au client'),
            termB,
          ],
          conventions: const ['EUR HT'],
        ),
      );
      expect(termAFile.lastModifiedSync().isAfter(past), isTrue);
      expect(termBFile.lastModifiedSync(), equals(past));

      final dictStore = ModelDictionaryStore(tempDir);
      final customRule = const TechnicalModelingRule(
        id: 'rule_custom_iban',
        name: 'IBAN Fournisseur',
        suffixOrPattern: '*Iban',
        category: TechnicalRuleCategory.custom,
        whenToUse: 'Compte bancaire fournisseur.',
      );
      final prefs = BusinessObjectModelPreferences.defaults.copyWith(
        technicalRules: [...TechnicalModelingRule.defaultRules, customRule],
      );
      await dictStore.save(prefs);

      expect(
        await File('${tempDir.path}${sep}dictionary${sep}preferences.json')
            .exists(),
        isTrue,
      );
      expect(
        await File(
          '${tempDir.path}${sep}dictionary${sep}rules${sep}iban-fournisseur.json',
        ).exists(),
        isTrue,
      );
      expect(await dictStore.load(), equals(prefs));
    });
  });

  group('SpecWorkspaceStore & bascule de workspace', () {
    test('initialise workspace.json + .gitignore, tolère .git et protège les dossiers non vides', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_ws_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final sep = Platform.pathSeparator;
      final wsStore = SpecWorkspaceStore(usePreferences: false);

      // Un dossier contenant uniquement .git est considéré comme initialisable.
      final gitRepoDir = Directory('${tempDir.path}${sep}mon-depot-specs');
      await Directory('${gitRepoDir.path}$sep.git').create(recursive: true);
      final meta = await wsStore.openWorkspace(gitRepoDir);
      expect(meta.name, 'mon-depot-specs');
      expect(
        await SpecWorkspaceStore.metadataFileFor(gitRepoDir).exists(),
        isTrue,
      );
      final gitignore = await SpecWorkspaceStore.gitignoreFileFor(gitRepoDir)
          .readAsString();
      expect(gitignore, contains('.local/'));
      expect(gitignore, contains('exports/'));
      expect(gitignore.contains('\r\n'), isFalse);
      final attributesFile = SpecWorkspaceStore.gitattributesFileFor(gitRepoDir);
      expect(await attributesFile.exists(), isTrue);

      // Ne pas écraser un .gitignore personnalisé existant.
      await SpecWorkspaceStore.gitignoreFileFor(gitRepoDir)
          .writeAsString('# custom\n.local/\n');
      await attributesFile.writeAsString('*.json -text\n');
      await wsStore.openWorkspace(gitRepoDir);
      expect(
        await SpecWorkspaceStore.gitignoreFileFor(gitRepoDir).readAsString(),
        '# custom\n.local/\n',
      );
      expect(await attributesFile.readAsString(), '*.json -text\n');

      await attributesFile.delete();
      await wsStore.openWorkspace(gitRepoDir);
      expect(
        await attributesFile.readAsString(),
        SpecWorkspaceStore.defaultGitattributesContent,
      );

      // Dossier non vide inconnu -> NonEmptyNonWorkspaceException sauf confirmation.
      final nonEmptyDir = Directory('${tempDir.path}${sep}existing-files');
      await nonEmptyDir.create(recursive: true);
      await File('${nonEmptyDir.path}${sep}notes.txt').writeAsString('hello');
      await expectLater(
        () => wsStore.openWorkspace(nonEmptyDir),
        throwsA(isA<NonEmptyNonWorkspaceException>()),
      );

      final forcedMeta = await wsStore.openWorkspace(
        nonEmptyDir,
        initializeNonEmpty: true,
        defaultName: 'Dépôt initialisé',
      );
      expect(forcedMeta.name, 'Dépôt initialisé');
    });

    test('normalise le texte Git sans modifier les binaires', () async {
      final workspace = await Directory.systemTemp.createTemp('ssf_eol_');
      addTearDown(() async {
        if (await workspace.exists()) {
          await workspace.delete(recursive: true);
        }
      });
      final store = SpecWorkspaceStore(usePreferences: false);
      await store.createWorkspace(workspace, name: 'Fins de ligne');
      Future<ProcessResult> git(List<String> args) => Process.run(
        'git',
        args,
        workingDirectory: workspace.path,
      );

      final init = await git(<String>['init']);
      expect(init.exitCode, 0, reason: '${init.stderr}');
      final config = await git(<String>['config', 'core.autocrlf', 'true']);
      expect(config.exitCode, 0, reason: '${config.stderr}');
      final sep = Platform.pathSeparator;
      final json = File('${workspace.path}${sep}data.json');
      final batch = File('${workspace.path}${sep}run.bat');
      final binary = File('${workspace.path}${sep}attachment.bin');
      const binaryBytes = <int>[0, 13, 10, 255, 13, 10, 0];
      await json.writeAsString('{\r\n  "value": 1\r\n}\r\n');
      await batch.writeAsString('@echo off\nexit /b 0\n');
      await binary.writeAsBytes(binaryBytes);
      final add = await git(<String>['add', '-A']);
      expect(add.exitCode, 0, reason: '${add.stderr}');

      await json.delete();
      await batch.delete();
      await binary.delete();
      final checkout = await git(<String>['checkout-index', '--force', '-a']);
      expect(checkout.exitCode, 0, reason: '${checkout.stderr}');
      expect(await json.readAsString(), '{\n  "value": 1\n}\n');
      expect(await batch.readAsString(), '@echo off\r\nexit /b 0\r\n');
      expect(await binary.readAsBytes(), binaryBytes);
      final stagedJson = await git(<String>['show', ':data.json']);
      expect(stagedJson.exitCode, 0, reason: '${stagedJson.stderr}');
      expect(stagedJson.stdout, '{\n  "value": 1\n}\n');
    });

    test('SpecForgeController.switchWorkspace isole projets, glossaire et dictionnaire par dossier', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_ctrl_ws_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final sep = Platform.pathSeparator;
      final wsA = Directory('${tempDir.path}${sep}repo-a');
      final wsB = Directory('${tempDir.path}${sep}repo-b');
      final wsStore = SpecWorkspaceStore(
        fallbackRootDirectory: wsA,
        usePreferences: false,
      );

      final controller = SpecForgeController(workspaceStore: wsStore);
      addTearDown(controller.dispose);

      await controller.initialize(restoreLastProject: false);
      expect(controller.workspaceDirectory.path, wsA.path);

      await controller.createProjectFromIdea(
        idea: 'Application A',
        name: 'Projet Alpha',
      );
      await controller.upsertCompanyGlossaryTerm(
        CompanyGlossaryTerm(id: 'cg_a', term: 'Terme A'),
      );
      expect(controller.recentProjects.length, 1);

      await controller.createWorkspace(wsB, name: 'Repo B');
      expect(controller.workspaceDirectory.path, wsB.path);
      expect(controller.project, isNull);
      expect(controller.recentProjects, isEmpty);
      expect(controller.companyGlossary.terms, isEmpty);

      await controller.createProjectFromIdea(
        idea: 'Application B',
        name: 'Projet Beta',
      );
      expect(controller.recentProjects.single.name, 'Projet Beta');

      // Retour sur repo-a : restaure Projet Alpha et Terme A.
      await controller.switchWorkspace(wsA, restoreLastProject: true);
      expect(controller.project?.name, 'Projet Alpha');
      expect(controller.companyGlossary.terms.single.term, 'Terme A');
    });

    testWidgets(
      'SpecWorkspaceSelectorDialog permet de créer et ouvrir un workspace via pickDirectory',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final sep = Platform.pathSeparator;
        late Directory tempDir;
        late Directory wsInitial;
        late Directory wsNew;
        late _WorkspaceCreationController controller;

        await tester.runAsync(() async {
          tempDir = await Directory.systemTemp.createTemp('ssf_ui_ws_');
          wsInitial = Directory('${tempDir.path}${sep}ws-initial');
          wsNew = Directory('${tempDir.path}${sep}ws-nouveau');
          controller = _WorkspaceCreationController(wsInitial);
          await controller.initialize(restoreLastProject: false);
        });
        addTearDown(() async {
          await tester.pumpWidget(const SizedBox.shrink());
          controller.dispose();
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        });

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgeShell(
              menuModeController: classicMenu(),
              controller: controller,
              pickDirectory: (_) async => wsNew.path,
            ),
          ),
        );
        await tester.pumpAndSettle();

        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'sales', domainCode: 'sales', name: 'Ventes'),
          ],
        );
        await tester.runAsync(() => controller.updateDomainCatalog(catalog));
        await tester.tap(find.text('Design'));
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('design-link-domain_management')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('domain-item-sales')));
        await tester.pumpAndSettle();
        Finder title(String value) => find.descendant(
          of: find.byType(AppBar),
          matching: find.text(value),
        );
        expect(
          title('Gestion des domaines applicatifs › Ventes'),
          findsOneWidget,
        );

        expect(
          find.byKey(const ValueKey('spec-workspace-selector-btn')),
          findsNothing,
        );
        await tester.tap(
          find.byKey(const ValueKey('spec-forge-settings-btn')),
        );
        await tester.pumpAndSettle();

        expect(
          find.byKey(const ValueKey('spec-forge-settings-tab-workspace')),
          findsOneWidget,
        );

        await tester.tap(find.text('Nouveau'));
        await tester.pumpAndSettle();

        await tester.enterText(
          find.byKey(const ValueKey('workspace-create-name-field')),
          'Nouveau Dépôt',
        );
        await tester.tap(
          find.byKey(const ValueKey('workspace-create-browse-btn')),
        );
        await tester.pumpAndSettle();

        await tester.runAsync(() async {
          await tester.tap(
            find.byKey(const ValueKey('workspace-create-submit-btn')),
          );
        });
        for (var i = 0; i < 250 && !controller.creationFinished; i++) {
          await tester.pump(const Duration(milliseconds: 20));
          await tester.runAsync(
            () => Future<void>.delayed(const Duration(milliseconds: 20)),
          );
        }
        expect(controller.creationFinished, isTrue);
        await tester.pumpAndSettle();

        expect(controller.workspaceDirectory.path, wsNew.path);
        expect(controller.workspaceMetadata?.name, 'Nouveau Dépôt');
        // Même identifiant dans le nouveau workspace, mais aucune fiche ouverte.
        await tester.runAsync(() => controller.updateDomainCatalog(catalog));
        await tester.pumpAndSettle();
        expect(
          title('Design › Gestion des domaines applicatifs'),
          findsOneWidget,
        );
        expect(SpecWorkspaceStore.gitignoreFileFor(wsNew).existsSync(), isTrue);
      },
    );

    testWidgets(
      'SpecWorkspaceSelectorDialog permet d’ouvrir le dossier actif et les récents dans l’explorateur OS',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final sep = Platform.pathSeparator;
        late Directory tempDir;
        late Directory wsA;
        late Directory wsB;
        late SpecForgeController controller;

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues(<String, Object>{});
          tempDir = await Directory.systemTemp.createTemp('ssf_ui_explorer_');
          wsA = Directory('${tempDir.path}${sep}ws-alpha');
          wsB = Directory('${tempDir.path}${sep}ws-beta');
          controller = SpecForgeController(
            workspaceStore: SpecWorkspaceStore(
              fallbackRootDirectory: wsA,
              usePreferences: true,
            ),
          );
          await controller.initialize(restoreLastProject: false);
          await controller.createWorkspace(wsB, name: 'Beta');
        });
        addTearDown(() async {
          controller.dispose();
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        });

        final openedPaths = <String>[];
        var shouldFail = false;

        await tester.pumpWidget(
          MaterialApp(
            home: SpecForgeShell(
              menuModeController: classicMenu(),
              controller: controller,
              openInFileExplorer: (path) async {
                if (shouldFail) {
                  throw const FileSystemException('Dossier introuvable.');
                }
                openedPaths.add(path);
              },
            ),
          ),
        );
        await tester.pumpAndSettle();

        await tester.tap(
          find.byKey(const ValueKey('spec-forge-settings-btn')),
        );
        await tester.pumpAndSettle();

        // Bouton sur le dossier actif.
        await tester.tap(
          find.byKey(const ValueKey('workspace-open-in-explorer-btn')),
        );
        await tester.pumpAndSettle();
        expect(openedPaths, [wsB.path]);

        // Bouton sur un workspace récent (wsA est dans la liste des récents).
        final recentIndex = controller.recentWorkspaces.indexWhere(
          (entry) => entry.path.toLowerCase() == wsA.path.toLowerCase(),
        );
        expect(recentIndex, isNot(-1));
        await tester.tap(
          find.byKey(ValueKey('workspace-recent-explorer-btn-$recentIndex')),
        );
        await tester.pumpAndSettle();
        expect(openedPaths, [wsB.path, wsA.path]);

        // Affichage de l'erreur si l'ouverture échoue.
        shouldFail = true;
        await tester.tap(
          find.byKey(const ValueKey('workspace-open-in-explorer-btn')),
        );
        await tester.pumpAndSettle();
        expect(
          find.textContaining(
            'Impossible d’ouvrir le dossier dans l’explorateur',
          ),
          findsOneWidget,
        );
      },
    );

    testWidgets(
      'SpecWorkspaceSelectorDialog signale les dossiers introuvables et permet de retirer des récents',
      (tester) async {
        await tester.binding.setSurfaceSize(const Size(1400, 900));
        addTearDown(() => tester.binding.setSurfaceSize(null));

        final sep = Platform.pathSeparator;
        late Directory tempDir;
        late Directory wsA;
        late Directory wsB;
        late Directory wsC;
        late Directory wsD;
        late SpecForgeController controller;

        await tester.runAsync(() async {
          SharedPreferences.setMockInitialValues(<String, Object>{});
          tempDir = await Directory.systemTemp.createTemp('ssf_ui_remove_');
          wsA = Directory('${tempDir.path}${sep}ws-alpha');
          wsB = Directory('${tempDir.path}${sep}ws-beta');
          wsC = Directory('${tempDir.path}${sep}ws-gamma');
          wsD = Directory('${tempDir.path}${sep}ws-delta');
          controller = SpecForgeController(
            workspaceStore: SpecWorkspaceStore(
              fallbackRootDirectory: wsA,
              usePreferences: true,
            ),
          );
          await controller.initialize(restoreLastProject: false);
          await controller.createWorkspace(wsC, name: 'Gamma');
          await controller.createWorkspace(wsD, name: 'Delta');
          await controller.createWorkspace(wsB, name: 'Beta');
          await wsC.delete(recursive: true);
        });
        addTearDown(() async {
          controller.dispose();
          await tester.runAsync(() async {
            if (await tempDir.exists()) {
              await tempDir.delete(recursive: true);
            }
          });
        });

        bool hasRecent(Directory dir) => controller.recentWorkspaces.any(
          (e) => e.path.toLowerCase() == dir.path.toLowerCase(),
        );
        int indexOf(Directory dir) => controller.recentWorkspaces.indexWhere(
          (e) => e.path.toLowerCase() == dir.path.toLowerCase(),
        );
        Future<void> settleIo() async {
          for (var i = 0; i < 5; i++) {
            await tester.pumpAndSettle();
            await tester.runAsync(
              () => Future<void>.delayed(const Duration(milliseconds: 50)),
            );
          }
          await tester.pumpAndSettle();
        }

        await tester.pumpWidget(
          MaterialApp(home: SpecForgeShell(menuModeController: classicMenu(), controller: controller)),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.byKey(const ValueKey('spec-forge-settings-btn')));
        await settleIo();

        expect(find.textContaining('Dossier introuvable'), findsOneWidget);
        expect(
          find.byKey(const ValueKey('workspace-remove-missing-btn')),
          findsOneWidget,
        );
        // Le workspace actif ne peut pas être retiré.
        expect(
          find.byKey(ValueKey('workspace-recent-remove-btn-${indexOf(wsB)}')),
          findsNothing,
        );

        await tester.tap(
          find.byKey(const ValueKey('workspace-remove-missing-btn')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('workspace-remove-missing-confirm-btn')),
        );
        await settleIo();
        expect(hasRecent(wsC), isFalse);
        expect(find.textContaining('Dossier introuvable'), findsNothing);

        // Annuler la confirmation ne retire rien.
        await tester.tap(
          find.byKey(ValueKey('workspace-recent-remove-btn-${indexOf(wsA)}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('Annuler'));
        await settleIo();
        expect(hasRecent(wsA), isTrue);

        // Retrait simple : le dossier est conservé.
        await tester.tap(
          find.byKey(ValueKey('workspace-recent-remove-btn-${indexOf(wsA)}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('workspace-remove-confirm-btn')),
        );
        await settleIo();
        expect(hasRecent(wsA), isFalse);
        expect(hasRecent(wsB), isTrue);
        expect(wsA.existsSync(), isTrue);

        // Retrait avec suppression du dossier.
        await tester.tap(
          find.byKey(ValueKey('workspace-recent-remove-btn-${indexOf(wsD)}')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('workspace-remove-delete-dir-checkbox')),
        );
        await tester.pumpAndSettle();
        await tester.tap(
          find.byKey(const ValueKey('workspace-remove-confirm-btn')),
        );
        await settleIo();
        expect(hasRecent(wsD), isFalse);
        expect(wsD.existsSync(), isFalse);
      },
    );

    test('openDirectoryInOsFileExplorer rejette un chemin vide ou inexistant', () async {
      await expectLater(
        () => openDirectoryInOsFileExplorer('   '),
        throwsA(isA<FileSystemException>()),
      );
      final missingPath =
          '${Directory.systemTemp.path}${Platform.pathSeparator}ssf_missing_${DateTime.now().microsecondsSinceEpoch}';
      await expectLater(
        () => openDirectoryInOsFileExplorer(missingPath),
        throwsA(isA<FileSystemException>()),
      );
    });
  });
}

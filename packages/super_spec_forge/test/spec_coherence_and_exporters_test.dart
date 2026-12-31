import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_spec_forge/super_spec_forge.dart';
import 'package:yaml/yaml.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUp(() {
    SharedPreferences.setMockInitialValues({});
  });
  SpecForgeProject buildSampleProject() {
    final base = SpecForgeProject.fromIdea(
      idea: 'Plateforme de gestion de commandes B2B',
      name: 'B2B Orders',
    );
    return base.copyWith(
      lexicon: SpecLexicon(
        terms: [
          LexiconTerm(
            id: 't_cmd',
            term: 'Commande',
            definition: 'Demande d’achat validée par un acheteur B2B.',
            synonyms: const ['BC'],
            domain: 'Ventes',
          ),
        ],
      ),
      vision: base.vision.copyWith(
        problemStatement: 'Commandes saisies par email sans contrôle.',
        valueProposition: 'Portail unifié avec validation automatique.',
        objectives: const ['Zéro erreur de facturation'],
        personas: [
          SpecPersona(
            id: 'p_acheteur',
            name: 'Acheteur',
            role: 'Passe les commandes',
          ),
        ],
      ),
      cahierDesCharges: SpecCahierDesCharges(
        modules: const [
          SpecModule(id: 'mod_cmd', name: 'Commandes'),
        ],
        functionalRequirements: [
          FunctionalRequirement(
            id: 'req_1',
            code: 'EXF-001',
            title: 'Création de commande',
            moduleId: 'mod_cmd',
            actorIds: const ['p_acheteur'],
            acceptanceCriteria: const ['Le total est calculé'],
          ),
        ],
      ),
      businessObjects: [
        BusinessObjectSpec(
          id: 'obj_commande',
          name: 'Commande',
          technicalName: 'Commande',
          description: 'Commande client B2B',
          attributes: [
            BusinessAttribute(
              id: 'a_ref',
              name: 'reference',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'a_date',
              name: 'dateCreation',
              type: BusinessAttributeType.date,
              required: true,
            ),
            BusinessAttribute(
              id: 'a_statut',
              name: 'statut',
              type: BusinessAttributeType.enumeration,
              required: true,
              enumValues: const ['brouillon', 'validee'],
            ),
          ],
          lifecycleStates: const [
            LifecycleState(name: 'brouillon', isInitial: true),
            LifecycleState(name: 'validee', isTerminal: true),
          ],
          lifecycleTransitions: const [
            LifecycleTransition(
              id: 'tr_1',
              fromState: 'brouillon',
              toState: 'validee',
              trigger: 'Validation',
            ),
          ],
        ),
      ],
      businessRules: [
        BusinessRuleSpec(
          id: 'rg_1',
          code: 'RG-001',
          title: 'Validation commande',
          category: BusinessRuleCategory.stateTransition,
          targetObjectIds: const ['obj_commande'],
          trigger: 'Clic sur Valider',
          condition: 'statut == brouillon',
          effect: 'statut = validee',
        ),
      ],
    );
  }

  group('SpecCoherenceAnalyzer', () {
    test('ne détecte aucune anomalie sur un projet cohérent', () {
      final issues = SpecCoherenceAnalyzer.analyze(buildSampleProject());
      expect(issues, isEmpty);
    });

    test('détecte les références cassées sur règles, relations et transitions', () {
      final base = buildSampleProject();
      final broken = base.copyWith(
        businessObjects: [
          base.businessObjects.single.copyWith(
            relations: const [
              BusinessRelation(
                id: 'rel_1',
                name: 'client',
                targetObjectId: 'obj_inexistant',
              ),
            ],
            lifecycleTransitions: const [
              LifecycleTransition(
                id: 'tr_bad',
                fromState: 'brouillon',
                toState: 'etat_inconnu',
              ),
            ],
          ),
        ],
        businessRules: [
          ...base.businessRules,
          BusinessRuleSpec(
            id: 'rg_bad',
            code: 'RG-099',
            title: 'Cible absente',
            targetObjectIds: const ['obj_fantome'],
          ),
        ],
      );

      final issues = SpecCoherenceAnalyzer.analyze(broken);
      final codes = issues.map((i) => i.code).toSet();
      expect(codes, containsAll(['COH-OBJ-005', 'COH-OBJ-007', 'COH-RG-004']));
    });
  });

  group('Exporters & SpecProjectStore', () {
    test('SpecMarkdownExporter génère les sections, Mermaid et RG-001', () {
      final md = SpecMarkdownExporter.export(buildSampleProject());
      expect(md, contains('# Dossier de spécification — B2B Orders'));
      expect(md, contains('## 1. Cadrage & Acteurs'));
      expect(md, contains('## 2. Lexique métier'));
      expect(
        md.indexOf('## 1. Cadrage & Acteurs'),
        lessThan(md.indexOf('## 2. Lexique métier')),
      );
      expect(md, contains('Demande d’achat validée'));
      expect(md, contains('erDiagram'));
      expect(md, contains('stateDiagram-v2'));
      expect(md, contains('RG-001 — Validation commande'));
      expect(md, contains('EXF-001'));
    });

    test('SpecSuperDesignerExporter génère YAML valide, JSON Schema et dossier sandboxé', () async {
      final project = buildSampleProject();
      final yamlText = SpecSuperDesignerExporter.toYamlLightSchema(project);
      final parsedYaml = loadYaml(yamlText) as YamlMap;
      expect(parsedYaml.containsKey('Commande'), isTrue);
      expect(yamlText, contains('reference: string!'));
      expect(yamlText, contains('statut: enum(brouillon, validee)!'));

      final bundle = SpecSuperDesignerExporter.toBundle(project);
      expect(bundle.repositoriesJsonSchemas.containsKey('commande'), isTrue);
      final schema = bundle.repositoriesJsonSchemas['commande']!;
      final seed = bundle.repositoriesSeedData['commande']!;
      expect(
        JsonSchemaValidator.validate(seed, schema).isValid,
        isTrue,
      );

      final tempDir = await Directory.systemTemp.createTemp('spec_forge_sd_');
      try {
        final appDir = Directory('${tempDir.path}${Platform.pathSeparator}app');
        final manifest =
            await SpecSuperDesignerExporter.exportToSandboxedApplication(
          project,
          appDir,
        );
        expect(manifest.name, 'B2B Orders');
        expect(
          await File('${appDir.path}${Platform.pathSeparator}app.json').exists(),
          isTrue,
        );
        expect(
          await File('${appDir.path}${Platform.pathSeparator}spec_forge_schema.yaml')
              .exists(),
          isTrue,
        );
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });

    test('SpecProjectStore sauvegarde en multi-fichiers, liste via manifest.json, recharge, met à jour incrémentalement et supprime', () async {
      final tempDir = await Directory.systemTemp.createTemp('spec_forge_store_');
      try {
        final store = SpecProjectStore(tempDir);
        final sep = Platform.pathSeparator;
        final baseProject = buildSampleProject();

        final textAttachment = VibeChatAttachment.text(
          name: 'cahier.md',
          content: '# Note métier\nContenu détaillé en UTF-8.',
        );
        final binaryAttachment = VibeChatAttachment.image(
          name: 'schema.png',
          bytes: Uint8List.fromList([137, 80, 78, 71, 13, 10, 26, 10, 1, 2, 3]),
          mimeType: 'image/png',
        );
        final project = baseProject
            .withStageState(
              SpecStageState(
                stage: SpecForgeStage.lexicon,
                status: SpecStageStatus.inProgress,
                messages: [
                  SpecChatMessage(
                    id: 'm1',
                    isUser: true,
                    text: 'Analyse ces deux documents',
                    attachments: [textAttachment, binaryAttachment],
                  ),
                ],
              ),
              updatedAt: baseProject.updatedAt,
            )
            .copyWith(
              globalChatMessages: [
                SpecChatMessage(
                  id: 'gm1',
                  isUser: true,
                  text: 'Question globale',
                  attachments: [textAttachment],
                ),
              ],
              updatedAt: baseProject.updatedAt,
            );

        await store.saveProject(project);

        final folderName = (await store.listProjects()).single.folderName;
        final projPath = '${tempDir.path}${sep}projects$sep$folderName';
        expect(await File('$projPath${sep}project.json').exists(), isTrue);
        expect(await File('$projPath${sep}manifest.json').exists(), isFalse);
        expect(
          await File('${tempDir.path}$sep.local${sep}state.json').exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}spec${sep}lexicon.json').exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}spec${sep}vision.json').exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}spec${sep}cahier_des_charges.json').exists(),
          isTrue,
        );
        final orderObjectFile = File(
          '$projPath${sep}spec${sep}business_objects${sep}commande.json',
        );
        final ruleFile = File(
          '$projPath${sep}spec${sep}business_rules${sep}rg-001-validation-commande.json',
        );
        expect(await orderObjectFile.exists(), isTrue);
        expect(await ruleFile.exists(), isTrue);
        expect(
          await File(
            '$projPath${sep}spec${sep}business_objects${sep}_order.json',
          ).exists(),
          isTrue,
        );
        expect(
          await File(
            '$projPath${sep}spec${sep}business_rules${sep}_order.json',
          ).exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}spec${sep}model_preferences.json').exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}spec${sep}coherence_issues.json').exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}chats${sep}stage_lexicon.json').exists(),
          isTrue,
        );
        expect(
          await File('$projPath${sep}chats${sep}global_chat.json').exists(),
          isTrue,
        );

        // Vérifie les fins de ligne LF et saut de ligne final sur les fichiers JSON.
        final orderRaw = await orderObjectFile.readAsString();
        expect(orderRaw.contains('\r\n'), isFalse);
        expect(orderRaw.endsWith('\n'), isTrue);

        // Vérifie l'externalisation des pièces jointes dans attachments/.
        final attachmentsDir = Directory('$projPath${sep}attachments');
        expect(await attachmentsDir.exists(), isTrue);
        final attachmentFiles = await attachmentsDir.list().toList();
        expect(attachmentFiles.length, 2);
        final stageChatRaw = await File(
          '$projPath${sep}chats${sep}stage_lexicon.json',
        ).readAsString();
        expect(stageChatRaw, contains('"storageFile"'));
        expect(stageChatRaw, isNot(contains('"bytesBase64"')));
        expect(stageChatRaw, isNot(contains('Contenu détaillé en UTF-8.')));

        // listProjects() fonctionne uniquement via project.json et comptage des fichiers.
        final list = await store.listProjects();
        expect(list.length, 1);
        expect(list.single.name, 'B2B Orders');
        expect(list.single.folderName, folderName);
        expect(list.single.objectCount, 1);
        expect(list.single.ruleCount, 1);

        final loaded = await store.loadProject(project.id);
        expect(loaded, equals(project));
        expect(await store.getLastActiveProjectId(), project.id);

        // Sauvegarde incrémentale : seul lexique + project.json doivent être réécrits.
        final pastTime = DateTime(2020, 1, 1);
        final lexiconFile = File('$projPath${sep}spec${sep}lexicon.json');
        final visionFile = File('$projPath${sep}spec${sep}vision.json');
        final globalChatFile = File('$projPath${sep}chats${sep}global_chat.json');
        lexiconFile.setLastModifiedSync(pastTime);
        visionFile.setLastModifiedSync(pastTime);
        orderObjectFile.setLastModifiedSync(pastTime);
        ruleFile.setLastModifiedSync(pastTime);
        globalChatFile.setLastModifiedSync(pastTime);

        final updatedLexicon = project.copyWith(
          lexicon: project.lexicon.copyWith(
            terms: [
              ...project.lexicon.terms,
              LexiconTerm(
                id: 't_client',
                term: 'Acheteur',
                definition: 'Collaborateur autorisé à passer commande.',
              ),
            ],
          ),
        );
        await store.saveProject(updatedLexicon);

        expect(lexiconFile.lastModifiedSync().isAfter(pastTime), isTrue);
        expect(visionFile.lastModifiedSync(), equals(pastTime));
        expect(orderObjectFile.lastModifiedSync(), equals(pastTime));
        expect(ruleFile.lastModifiedSync(), equals(pastTime));
        expect(globalChatFile.lastModifiedSync(), equals(pastTime));

        // Nettoyage des pièces jointes orphelines après suppression du message binaire.
        final withoutBinary = updatedLexicon.withStageState(
          SpecStageState(
            stage: SpecForgeStage.lexicon,
            status: SpecStageStatus.inProgress,
            messages: [
              SpecChatMessage(
                id: 'm1',
                isUser: true,
                text: 'Analyse ce document',
                attachments: [textAttachment],
              ),
            ],
          ),
        );
        await store.saveProject(withoutBinary);
        final remainingAttachments = await attachmentsDir.list().toList();
        expect(remainingAttachments.length, 1);

        // listProjects() reste opérationnel avec un dossier ne contenant que project.json.
        final manifestOnlyDir = Directory(
          '${tempDir.path}${sep}projects${sep}proj-manifest-only',
        );
        await manifestOnlyDir.create(recursive: true);
        await File('${manifestOnlyDir.path}${sep}project.json').writeAsString(
          jsonEncode({
            'format': SpecProjectStore.manifestFormat,
            'version': SpecProjectStore.storageVersion,
            'id': 'proj_manifest_only',
            'name': 'Manifeste seul',
            'initialIdea': 'Idée test',
            'createdAt': '2026-01-01T00:00:00.000Z',
            'updatedAt': '2026-01-02T00:00:00.000Z',
            'currentStage': 'vision',
          }),
        );
        final twoProjects = await store.listProjects();
        expect(twoProjects.length, 2);
        final manifestOnlySummary = twoProjects.firstWhere(
          (p) => p.id == 'proj_manifest_only',
        );
        expect(manifestOnlySummary.objectCount, 0);
        expect(manifestOnlySummary.ruleCount, 0);

        await store.deleteProject(project.id);
        await store.deleteProject('proj_manifest_only');
        expect(await store.listProjects(), isEmpty);
      } finally {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      }
    });
    test('SpecSuperDesignerExporter supporte les sous-objets imbriqués dans JSON Schema', () {
      final base = buildSampleProject();
      final structuredProject = base.copyWith(
        businessObjects: [
          base.businessObjects.single.copyWith(
            attributes: [
              ...base.businessObjects.single.attributes,
              BusinessAttribute(
                id: 'a_adr',
                name: 'adresseLivraison',
                type: BusinessAttributeType.object,
                required: true,
                children: [
                  BusinessAttribute(
                    id: 'a_ville',
                    name: 'ville',
                    type: BusinessAttributeType.string,
                    required: true,
                  ),
                ],
              ),
              BusinessAttribute(
                id: 'a_lignes',
                name: 'lignes',
                type: BusinessAttributeType.object,
                isArray: true,
                estimatedMaxRows: 50,
                children: [
                  BusinessAttribute(
                    id: 'a_qte',
                    name: 'quantite',
                    type: BusinessAttributeType.integer,
                    required: true,
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final bundle = SpecSuperDesignerExporter.toBundle(structuredProject);
      final schema = bundle.repositoriesJsonSchemas['commande']!;
      final seed = bundle.repositoriesSeedData['commande']!;
      expect(JsonSchemaValidator.validate(seed, schema).isValid, isTrue);
      final itemProps =
          ((schema['properties'] as Map)['commandes'] as Map)['items'] as Map;
      final props = itemProps['properties'] as Map;
      expect((props['adresseLivraison'] as Map)['type'], 'object');
      expect((props['lignes'] as Map)['maxItems'], 50);
    });

    test('SpecSuperDesignerExporter exporte toutes les contraintes JSON Schema et valide le document', () {
      final base = buildSampleProject();
      final constrained = base.copyWith(
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_produit',
            name: 'Produit',
            technicalName: 'Produit',
            attributes: [
              BusinessAttribute(
                id: 'a_sku',
                name: 'sku',
                type: BusinessAttributeType.string,
                required: true,
                schemaConstraints: JsonSchemaConstraints(
                  minLength: 4,
                  maxLength: 20,
                  pattern: r'^[A-Z0-9-]+$',
                  examples: const ['PRD-001'],
                ),
              ),
              BusinessAttribute(
                id: 'a_prix',
                name: 'prixHt',
                type: BusinessAttributeType.number,
                required: true,
                schemaConstraints: JsonSchemaConstraints(
                  minimum: 1,
                  maximum: 100000,
                  multipleOf: 0.5,
                ),
              ),
              BusinessAttribute(
                id: 'a_tags',
                name: 'tags',
                type: BusinessAttributeType.string,
                isArray: true,
                estimatedMaxRows: 10,
                schemaConstraints: JsonSchemaConstraints(
                  minItems: 2,
                  maxItems: 10,
                  uniqueItems: true,
                  minLength: 2,
                ),
              ),
            ],
          ),
        ],
      );

      final bundle = SpecSuperDesignerExporter.toBundle(constrained);
      final schema = bundle.repositoriesJsonSchemas['produit']!;
      final seed = bundle.repositoriesSeedData['produit']!;
      final validation = JsonSchemaValidator.validate(seed, schema);
      expect(validation.isValid, isTrue, reason: validation.formatSummary());

      final props = ((schema['properties'] as Map)['produits'] as Map)['items']['properties'] as Map;
      expect((props['sku'] as Map)['pattern'], r'^[A-Z0-9-]+$');
      expect((props['prixHt'] as Map)['multipleOf'], 0.5);
      final tagsSchema = props['tags'] as Map;
      expect(tagsSchema['minItems'], 2);
      expect(tagsSchema['uniqueItems'], isTrue);
      expect((tagsSchema['items'] as Map)['minLength'], 2);

      // Conflit const / enum détecté par SpecCoherenceAnalyzer (COH-OBJ-011)
      final badConstProject = constrained.copyWith(
        businessObjects: [
          constrained.businessObjects.single.copyWith(
            attributes: [
              BusinessAttribute(
                id: 'a_etat',
                name: 'etat',
                type: BusinessAttributeType.enumeration,
                enumValues: const ['actif', 'archive'],
                schemaConstraints: JsonSchemaConstraints(
                  hasConst: true,
                  constValue: 'inconnu',
                ),
              ),
            ],
          ),
        ],
      );
      final issues = SpecCoherenceAnalyzer.analyze(badConstProject);
      expect(issues.any((i) => i.code == 'COH-OBJ-011'), isTrue);
    });

    test('SpecMarkdownHtmlBuilder charge les assets hors-ligne et génère HTML Mermaid/TOC/KaTeX/Print sécurisé', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final assets = await SpecMarkdownHtmlBuilder.loadAssets();
      expect(assets.hasOfflineScripts, isTrue);
      expect(assets.highlightJs, isNotEmpty);
      expect(assets.katexJs, isNotEmpty);
      expect(assets.katexCss, isNot(contains('@font-face')));

      final md = '''
# Titre <script>alert(1)</script>

> [!NOTE]
> Contenu avec formule \$E = mc^2\$

```mermaid
erDiagram
  COMMANDE ||--o{ LIGNE : contient
```
''';
      final html = SpecMarkdownHtmlBuilder.buildHtml(
        markdown: md,
        title: 'Doc <script>',
        assets: assets,
        darkMode: true,
        showToc: false,
      );

      expect(html, contains('data-theme="dark"'));
      expect(html, contains('ssf-toc-hidden'));
      expect(html, contains('&lt;script&gt;'));
      expect(html, isNot(contains('alert(1)</script>')));
      // Vérifie que la balise fermante </script> du markdown est bien échappée dans le JSON.
      expect(html, contains(r'<\/script>'));
      expect(html, contains('ssf-mermaid-card'));
      expect(html, contains('ssf-toc-list'));
      expect(html, contains('renderMathInElement'));
      expect(html, contains('@media print'));

      // Vérifie que les commentaires HTML <!-- ... --> (ex. séparateurs d'étapes
      // de BuildHexaPromptGenerator.combinePromptsMarkdown) restent du JSON valide.
      const commentMd =
          '# Plan\n\n<!-- Étape 1/2 : Commande -->\n\nContenu `</script>`';
      final commentHtml = SpecMarkdownHtmlBuilder.buildHtml(
        markdown: commentMd,
        title: 'Prompts combinés',
        assets: assets,
      );
      expect(commentHtml, isNot(contains(r'<\!--')));
      expect(commentHtml, contains(r'\u003c!--'));
      final match = RegExp(
        r'<script id="ssf-markdown-source" type="application/json">(.*?)</script>',
        dotAll: true,
      ).firstMatch(commentHtml);
      expect(match, isNotNull);
      expect(jsonDecode(match!.group(1)!), equals(commentMd));
    });

    test('SpecJsonSchemaHtmlBuilder génère la doc HTML5 interactive avec statut JsonSchemaValidator', () async {
      TestWidgetsFlutterBinding.ensureInitialized();
      final assets = await SpecMarkdownHtmlBuilder.loadAssets();
      final project = buildSampleProject();
      final bundle = SpecSuperDesignerExporter.toBundle(project);

      final html = SpecJsonSchemaHtmlBuilder.buildHtml(
        bundle: bundle,
        title: 'Schémas <script>',
        assets: assets,
        darkMode: true,
      );
      expect(html, contains('data-theme="dark"'));
      expect(html, contains('&lt;script&gt;'));
      expect(html, contains('"isValid":true'));
      expect(html, contains('ssf-repos-data'));
      expect(html, contains('@media print'));

      // Cas invalide : seed ne respectant pas minItems/required.
      final invalidBundle = SuperDesignerExportBundle(
        yamlLightSchema: bundle.yamlLightSchema,
        repositoriesJsonSchemas: bundle.repositoriesJsonSchemas,
        repositoriesSeedData: {
          for (final k in bundle.repositoriesSeedData.keys)
            k: const <String, Object?>{},
        },
      );
      final invalidHtml = SpecJsonSchemaHtmlBuilder.buildHtml(
        bundle: invalidBundle,
        title: 'Schémas KO',
        assets: assets,
      );
      expect(invalidHtml, contains('"isValid":false'));
    });

    test('SpecSuperDesignerExporter applique schemaStrictness.strict et localeProfile US/USD', () {
      final base = buildSampleProject();
      final strictProject = base.copyWith(
        businessObjectModelPreferences: const BusinessObjectModelPreferences(
          schemaStrictness: JsonSchemaStrictness.strict,
          localeProfile: ModelLocaleProfile.usUsd,
        ),
        businessObjects: [
          BusinessObjectSpec(
            id: 'obj_account',
            name: 'Account',
            technicalName: 'Account',
            attributes: [
              BusinessAttribute(
                id: 'a_email',
                name: 'email',
                type: BusinessAttributeType.email,
                required: true,
              ),
              BusinessAttribute(
                id: 'a_profile',
                name: 'profile',
                type: BusinessAttributeType.object,
                children: [
                  BusinessAttribute(
                    id: 'a_site',
                    name: 'website',
                    type: BusinessAttributeType.url,
                  ),
                ],
              ),
            ],
          ),
        ],
      );

      final bundle = SpecSuperDesignerExporter.toBundle(strictProject);
      final schema = bundle.repositoriesJsonSchemas['account']!;
      final seed = bundle.repositoriesSeedData['account']!;
      expect(schema['additionalProperties'], isFalse);

      final itemSchema =
          ((schema['properties'] as Map)['accounts'] as Map)['items'] as Map;
      expect(itemSchema['additionalProperties'], isFalse);
      final profileSchema = (itemSchema['properties'] as Map)['profile'] as Map;
      expect(profileSchema['additionalProperties'], isFalse);

      final seedRow = ((seed['accounts'] as List).single as Map);
      expect(seedRow['email'], 'contact@example.com');
      expect((seedRow['profile'] as Map)['website'], 'https://example.com');
      expect(JsonSchemaValidator.validate(seed, schema).isValid, isTrue);
    });

    test(
      'SpecSchemaDslBridge échappe en YAML les valeurs par défaut contenant # (ex. #3B82F6), des espaces # ou : et assure le round-trip',
      () {
        final base = buildSampleProject();
        final project = base.copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_server_tag',
              name: 'ServerTag',
              technicalName: 'ServerTag',
              attributes: [
                BusinessAttribute(
                  id: 'a_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_color',
                  name: 'colorHex',
                  type: BusinessAttributeType.string,
                  required: true,
                  defaultValue: '#3B82F6',
                ),
                BusinessAttribute(
                  id: 'a_note',
                  name: 'note',
                  type: BusinessAttributeType.string,
                  required: true,
                  defaultValue: 'tag # principal',
                ),
                BusinessAttribute(
                  id: 'a_label',
                  name: 'label',
                  type: BusinessAttributeType.string,
                  required: true,
                  defaultValue: 'clé: valeur',
                ),
                BusinessAttribute(
                  id: 'a_active',
                  name: 'isActive',
                  type: BusinessAttributeType.boolean,
                  required: true,
                  defaultValue: 'true',
                ),
                BusinessAttribute(
                  id: 'a_count',
                  name: 'noteCount',
                  type: BusinessAttributeType.integer,
                  required: true,
                  defaultValue: '0',
                ),
              ],
            ),
          ],
        );

        final yaml = SpecSchemaDslBridge.toYamlLight(project);
        expect(yaml, contains('colorHex: string! = "#3B82F6"'));
        expect(yaml, contains('isActive: bool! = true'));
        expect(yaml, contains('noteCount: int! = 0'));

        // buildTreeNodes & fromYamlLight parsent sans FormatException et conservent les valeurs exactes.
        final treeNodes = SpecSchemaDslBridge.buildTreeNodes(project);
        expect(treeNodes, hasLength(1));

        final reparsed = SpecSchemaDslBridge.fromYamlLight(
          yaml,
          existing: project.businessObjects,
        );
        final tag = reparsed.single;
        expect(
          tag.attributes.firstWhere((a) => a.name == 'colorHex').defaultValue,
          '#3B82F6',
        );
        expect(
          tag.attributes.firstWhere((a) => a.name == 'note').defaultValue,
          'tag # principal',
        );
        expect(
          tag.attributes.firstWhere((a) => a.name == 'label').defaultValue,
          'clé: valeur',
        );
        expect(
          tag.attributes.firstWhere((a) => a.name == 'isActive').defaultValue,
          'true',
        );
        expect(
          tag.attributes.firstWhere((a) => a.name == 'noteCount').defaultValue,
          '0',
        );
      },
    );

    test(
      'SpecSuperDesignerExporter génère minItems > 5 (ex. 12 mensualités) et JsonSchemaSeedFixer répare les seeds non conformes',
      () {
        final base = buildSampleProject();
        final project = base.copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_ligne_budget',
              name: 'Ligne Budgétaire',
              technicalName: 'LigneBudgetaire',
              attributes: [
                BusinessAttribute(
                  id: 'a_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_alloc',
                  name: 'monthlyAllocations',
                  type: BusinessAttributeType.object,
                  isArray: true,
                  required: true,
                  estimatedMaxRows: 12,
                  schemaConstraints: JsonSchemaConstraints(
                    minItems: 12,
                    maxItems: 12,
                  ),
                  children: [
                    BusinessAttribute(
                      id: 'a_month',
                      name: 'month',
                      type: BusinessAttributeType.integer,
                      required: true,
                      schemaConstraints: JsonSchemaConstraints(
                        minimum: 1,
                        maximum: 12,
                      ),
                    ),
                    BusinessAttribute(
                      id: 'a_amount',
                      name: 'amountEurHt',
                      type: BusinessAttributeType.number,
                      required: true,
                      schemaConstraints: JsonSchemaConstraints(
                        minimum: 0,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ],
        );

        final bundle = SpecSuperDesignerExporter.toBundle(project);
        final schema = bundle.repositoriesJsonSchemas['ligne_budgetaire']!;
        final seed = bundle.repositoriesSeedData['ligne_budgetaire']!;
        expect(
          JsonSchemaValidator.validate(seed, schema).isValid,
          isTrue,
        );
        final rows = seed['ligne_budgetaires']! as List;
        final allocations =
            (rows.single as Map)['monthlyAllocations']! as List;
        expect(allocations, hasLength(12));

        // Simule un seed corrompu (5 éléments au lieu de 12, type invalide, propriété inconnue, virgule finale).
        final brokenSeed = '''
{
  "ligne_budgetaires": [
    {
      "id": "not-a-uuid",
      "extraField": true,
      "monthlyAllocations": [
        {"month": 1, "amountEurHt": 1000},
        {"month": 2, "amountEurHt": 1000},
        {"month": 3, "amountEurHt": 1000},
        {"month": 4, "amountEurHt": 1000},
        {"month": 5, "amountEurHt": -10},
      ],
    }
  ]
}
''';
        final fixResult = JsonSchemaSeedFixer.fix(brokenSeed, schema);
        expect(fixResult.syntaxError, isNull);
        expect(fixResult.repairedSyntax, isTrue);
        expect(fixResult.changed, isTrue);
        expect(
          fixResult.isValid,
          isTrue,
          reason: fixResult.validation?.formatSummary(),
        );
        final fixedDecoded = jsonDecode(fixResult.fixedJson) as Map;
        final fixedRow = (fixedDecoded['ligne_budgetaires'] as List).single as Map;
        final fixedAllocations = fixedRow['monthlyAllocations'] as List;
        expect(fixedAllocations, hasLength(12));
        expect((fixedAllocations[4] as Map)['amountEurHt'], greaterThanOrEqualTo(0));
        expect((fixedAllocations[11] as Map)['month'], 12);
      },
    );

    test(
      'BusinessObjectExamplesBuilder génère plusieurs exemples variés, cohérents entre objets et conformes au JSON Schema',
      () {
        final base = buildSampleProject();
        final project = base.copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_exercise',
              name: 'Exercice Budgétaire',
              technicalName: 'BudgetExercise',
              attributes: [
                BusinessAttribute(
                  id: 'a_ex_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_ex_year',
                  name: 'fiscalYear',
                  type: BusinessAttributeType.integer,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_ex_status',
                  name: 'status',
                  type: BusinessAttributeType.enumeration,
                  required: true,
                  enumValues: const ['draft', 'under_arbitration', 'validated'],
                ),
              ],
            ),
            BusinessObjectSpec(
              id: 'obj_node',
              name: 'Nœud Analytique',
              technicalName: 'AnalyticalNode',
              attributes: [
                BusinessAttribute(
                  id: 'a_node_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_parent_id',
                  name: 'parentNodeId',
                  type: BusinessAttributeType.uuid,
                  nullable: true,
                ),
                BusinessAttribute(
                  id: 'a_node_name',
                  name: 'name',
                  type: BusinessAttributeType.string,
                  required: true,
                ),
              ],
            ),
            BusinessObjectSpec(
              id: 'obj_line',
              name: 'Ligne Budgétaire',
              technicalName: 'BudgetLine',
              attributes: [
                BusinessAttribute(
                  id: 'a_line_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_line_nature',
                  name: 'budgetNature',
                  type: BusinessAttributeType.enumeration,
                  required: true,
                  enumValues: const ['capex', 'opex'],
                ),
                BusinessAttribute(
                  id: 'a_line_ex_id',
                  name: 'budgetExerciseId',
                  type: BusinessAttributeType.uuid,
                  required: true,
                  referenceObjectId: 'obj_exercise',
                ),
                BusinessAttribute(
                  id: 'a_line_amount',
                  name: 'annualAmountHt',
                  type: BusinessAttributeType.number,
                  required: true,
                  schemaConstraints: JsonSchemaConstraints(minimum: 0),
                ),
              ],
            ),
          ],
        );

        final bundles = BusinessObjectExamplesBuilder.buildAll(
          project,
          exampleCount: 5,
        );
        expect(bundles, hasLength(3));
        for (final bundle in bundles) {
          expect(
            bundle.validation.isValid,
            isTrue,
            reason:
                '${bundle.alias}: ${bundle.validation.formatSummary()}',
          );
          final list = bundle.document[bundle.collectionKey]! as List;
          expect(list, hasLength(5));
        }

        final exerciseRows =
            bundles[0].document[bundles[0].collectionKey]! as List;
        final exerciseIds = {
          for (final r in exerciseRows.cast<Map>()) r['id'] as String,
        };
        expect(exerciseIds, hasLength(5));
        final statuses = {
          for (final r in exerciseRows.cast<Map>()) r['status'] as String,
        };
        expect(statuses, containsAll(['draft', 'under_arbitration', 'validated']));

        final nodeRows =
            bundles[1].document[bundles[1].collectionKey]! as List;
        expect((nodeRows[0] as Map)['parentNodeId'], isNull);
        expect((nodeRows[1] as Map)['parentNodeId'], (nodeRows[0] as Map)['id']);

        final lineRows =
            bundles[2].document[bundles[2].collectionKey]! as List;
        final natures = {
          for (final r in lineRows.cast<Map>()) r['budgetNature'] as String,
        };
        expect(natures, containsAll(['capex', 'opex']));
        for (final r in lineRows.cast<Map>()) {
          expect(exerciseIds, contains(r['budgetExerciseId']));
        }
      },
    );

    for (final annotation in ['default', 'examples']) {
      test(
        'JsonSchemaSeedFixer remplace une annotation $annotation incompatible',
        () {
          final schema = <String, Object?>{
            r'$defs': {
              'Record': {
                'type': 'object',
                'required': ['quantity'],
                'properties': {
                  'quantity': {'type': 'integer', 'default': '7'},
                },
                annotation: annotation == 'default' ? 'invalid' : ['invalid'],
              },
            },
            'type': 'array',
            'items': {r'$ref': r'#/$defs/Record'},
          };

          final result = JsonSchemaSeedFixer.fix('["invalid"]', schema);

          expect(
            result.isValid,
            isTrue,
            reason: result.validation?.formatSummary(),
          );
          expect(jsonDecode(result.fixedJson), [
            {'quantity': 7},
          ]);
        },
      );
    }

    test(
      'JsonSchemaSeedFixer et BusinessObjectExamplesBuilder réparent automatiquement les motifs regex complexes (alternances, hex64, quantificateurs, anyOf/\$ref)',
      () {
        const patterns = <String, String>{
          'visualCode': r'^(\d{3}|RS\d{5})$',
          'fileChecksum': r'^[a-f0-9]{64}$',
          'orderId': r'^((II|OS)-\d{7}|(CH|MT|AP)-\d{8})$',
          'batchRef': r'^SYN01\d{4}(FABIP|AVBIP)\d{6}$',
          'phone': r'^\+?\d{10,15}$',
          'docRef':
              r'^(C-\d{7}|Q-\d{6}|F-\d{6,7}|A-\d{7}|B-\d{7}|O-\d{8}|OS-\d{8})$',
          'token': r'^[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4}-[a-z0-9]{4}$',
          'vat': r'^[A-Z]{2}[0-9A-Z]{2,12}$',
          'safeName': r'^[^/\\]+$',
        };

        final schema = <String, Object?>{
          r'$schema': 'https://json-schema.org/draft/2020-12/schema',
          r'$defs': <String, Object?>{
            'NestedCheck': <String, Object?>{
              'type': 'object',
              'required': <String>['visualCode'],
              'properties': <String, Object?>{
                'visualCode': <String, Object?>{
                  'type': 'string',
                  'pattern': patterns['visualCode'],
                },
              },
            },
          },
          'type': 'object',
          'required': <String>['items'],
          'properties': <String, Object?>{
            'items': <String, Object?>{
              'type': 'array',
              'items': <String, Object?>{
                'type': 'object',
                'required': <String>[...patterns.keys, 'nested'],
                'properties': <String, Object?>{
                  for (final entry in patterns.entries)
                    entry.key: <String, Object?>{
                      'type': 'string',
                      'pattern': entry.value,
                    },
                  'nested': <String, Object?>{
                    'anyOf': <Object?>[
                      <String, Object?>{'type': 'null'},
                      <String, Object?>{r'$ref': r'#/$defs/NestedCheck'},
                    ],
                  },
                },
              },
            },
          },
        };

        final brokenSeed = jsonEncode(<String, Object?>{
          'items': [
            for (var i = 0; i < 5; i++)
              <String, Object?>{
                for (final key in patterns.keys) key: 'INVALID-$i',
                'nested': <String, Object?>{'visualCode': 'FUL-2026-00$i'},
              },
          ],
        });

        final fixResult = JsonSchemaSeedFixer.fix(brokenSeed, schema);
        expect(fixResult.syntaxError, isNull);
        expect(
          fixResult.isValid,
          isTrue,
          reason: fixResult.validation?.formatSummary(),
        );
        expect(fixResult.validation!.issues, isEmpty);

        // Vérifie aussi que BusinessObjectExamplesBuilder génère directement 0 erreur
        // sur un modèle synchronisé avec des attributs portant ces mêmes motifs regex.
        final base = buildSampleProject();
        final project = base.copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_enh',
              name: 'Commande enrichissement',
              technicalName: 'EnhancementOrder',
              attributes: [
                BusinessAttribute(
                  id: 'a_order_id',
                  name: 'orderId',
                  type: BusinessAttributeType.string,
                  required: true,
                  schemaConstraints: JsonSchemaConstraints(
                    pattern: patterns['orderId']!,
                  ),
                ),
                BusinessAttribute(
                  id: 'a_checksum',
                  name: 'fileChecksum',
                  type: BusinessAttributeType.string,
                  required: true,
                  schemaConstraints: JsonSchemaConstraints(
                    pattern: patterns['fileChecksum']!,
                    minLength: 64,
                    maxLength: 64,
                  ),
                ),
                BusinessAttribute(
                  id: 'a_visual',
                  name: 'visualCode',
                  type: BusinessAttributeType.string,
                  required: true,
                  schemaConstraints: JsonSchemaConstraints(
                    pattern: patterns['visualCode']!,
                  ),
                ),
                BusinessAttribute(
                  id: 'a_schema_version',
                  name: 'schema_version',
                  type: BusinessAttributeType.integer,
                  required: true,
                  defaultValue: '4',
                ),
              ],
            ),
          ],
        );

        final preview = SpecSuperDesignerExporter.buildRepositoryPreview(
          project,
          project.businessObjects.single,
        );
        final previewValidation = JsonSchemaValidator.validate(
          preview.seed,
          preview.schema,
        );
        expect(
          previewValidation.isValid,
          isTrue,
          reason: previewValidation.formatSummary(),
        );
        final firstSeedRow =
            (preview.seed['enhancement_orders'] as List).single as Map;
        expect(firstSeedRow['schema_version'], 4);

        final bundles = BusinessObjectExamplesBuilder.buildAll(
          project,
          exampleCount: 5,
        );
        expect(bundles, hasLength(1));
        expect(
          bundles.single.validation.isValid,
          isTrue,
          reason: bundles.single.validation.formatSummary(),
        );
      },
    );

    test(
      'SpecMarkdownExporter.buildBusinessObjectsMermaidMarkdown génère erDiagram (PK/FK/UK, listes, relations) et stateDiagram-v2',
      () async {
        final base = buildSampleProject();
        final project = base.copyWith(
          businessObjects: [
            BusinessObjectSpec(
              id: 'obj_exercise',
              name: 'Exercice Budgétaire',
              technicalName: 'BudgetExercise',
              attributes: [
                BusinessAttribute(
                  id: 'a_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                  required: true,
                ),
                BusinessAttribute(
                  id: 'a_code',
                  name: 'code',
                  type: BusinessAttributeType.string,
                  unique: true,
                ),
                BusinessAttribute(
                  id: 'a_allocs',
                  name: 'monthlyAllocations',
                  type: BusinessAttributeType.object,
                  isArray: true,
                  children: [
                    BusinessAttribute(
                      id: 'a_month',
                      name: 'monthNumber',
                      type: BusinessAttributeType.integer,
                    ),
                    BusinessAttribute(
                      id: 'a_amount',
                      name: 'allocatedAmountHt',
                      type: BusinessAttributeType.number,
                    ),
                    BusinessAttribute(
                      id: 'a_manual',
                      name: 'isManualAdjusted',
                      type: BusinessAttributeType.boolean,
                    ),
                  ],
                ),
              ],
              lifecycleStates: const [
                LifecycleState(name: 'draft', label: 'Brouillon', isInitial: true),
                LifecycleState(name: 'validated', label: 'Validé', isTerminal: true),
              ],
              lifecycleTransitions: const [
                LifecycleTransition(
                  id: 'tr_1',
                  fromState: 'draft',
                  toState: 'validated',
                  trigger: 'Valider campagne',
                ),
              ],
            ),
            BusinessObjectSpec(
              id: 'obj_line',
              name: 'Ligne Budgétaire',
              technicalName: 'BudgetLine',
              attributes: [
                BusinessAttribute(
                  id: 'a_l_id',
                  name: 'id',
                  type: BusinessAttributeType.uuid,
                ),
                BusinessAttribute(
                  id: 'a_l_ex',
                  name: 'budgetExerciseId',
                  type: BusinessAttributeType.uuid,
                  referenceObjectId: 'obj_exercise',
                ),
              ],
            ),
          ],
        );

        final md = SpecMarkdownExporter.buildBusinessObjectsMermaidMarkdown(
          project,
        );
        expect(md, contains('```mermaid'));
        expect(md, contains('erDiagram'));
        expect(md, contains('uuid id PK'));
        expect(md, contains('string code UK'));
        expect(md, contains('list_object monthlyAllocations'));
        expect(
          md,
          contains(
            'BudgetExercise_monthlyAllocations["↳ monthlyAllocations · sous-objet[]"] {',
          ),
        );
        expect(md, contains('int monthNumber'));
        expect(md, contains('number allocatedAmountHt'));
        expect(md, contains('bool isManualAdjusted'));
        expect(
          md,
          contains(
            'BudgetExercise ||..o{ BudgetExercise_monthlyAllocations : "monthlyAllocations"',
          ),
        );
        expect(md, contains('uuid budgetExerciseId FK'));
        expect(md, contains('BudgetLine }o--|| BudgetExercise : "budgetExerciseId"'));
        expect(md, contains('stateDiagram-v2'));
        expect(md, contains('draft --> validated : Valider campagne'));

        final assets = await SpecMarkdownHtmlBuilder.loadAssets();
        final html = SpecMarkdownHtmlBuilder.buildHtml(
          markdown: md,
          title: 'Visualisation Mermaid',
          assets: assets,
          darkMode: true,
          showToc: false,
        );
        expect(html, contains('ssf-er-subobject'));
        expect(html, contains('decorateErEntities'));
      },
    );

    test(
      'SpecSuperDesignerExporter gère alias 64 car., accents, pluralisation, déduplication, surcharge repositoryAlias, relations DDD, Value Objects et toRepositoriesBundle',
      () {
        // 1. Pluralisation et translittération / acronymes
        expect(
          SpecSuperDesignerExporter.collectionKeyFor('delivery_address'),
          'delivery_addresses',
        );
        expect(
          SpecSuperDesignerExporter.collectionKeyFor('company'),
          'companies',
        );
        expect(
          SpecSuperDesignerExporter.collectionKeyFor('order_status'),
          'order_statuses',
        );
        expect(
          SpecSuperDesignerExporter.collectionKeyFor('settings'),
          'settings',
        );
        expect(
          SpecSuperDesignerExporter.repoAliasFor(
            BusinessObjectSpec(
              id: 'obj_sso',
              name: 'Configuration SSO',
              technicalName: 'SSOAutologinConfig',
            ),
          ),
          'sso_autologin_config',
        );
        expect(
          SpecSuperDesignerExporter.repoAliasFor(
            BusinessObjectSpec(
              id: 'obj_sal',
              name: 'Salarié',
              technicalName: 'Salarie',
            ),
          ),
          'salarie',
        );

        // 2. Surcharge repositoryAlias (validation + aller-retour JSON)
        final customObj = BusinessObjectSpec(
          id: 'obj_custom',
          name: 'Modération Profil Salarié',
          technicalName: 'EmployeeProfileModerationGovernanceRequest',
          repositoryAlias: 'profile_moderation',
        );
        expect(SpecSuperDesignerExporter.repoAliasFor(customObj), 'profile_moderation');
        expect(SpecSuperDesignerExporter.isAutoAliasTruncated(customObj), isFalse);
        expect(
          BusinessObjectSpec.fromJson(customObj.toJson()),
          customObj,
        );
        expect(
          () => BusinessObjectSpec(
            id: 'obj_bad_alias',
            name: 'Invalide',
            technicalName: 'Invalide',
            repositoryAlias: 'Bad-Alias!',
          ).validate(),
          throwsFormatException,
        );

        // 3. Troncature > 64 car. sans trailing `_` + déduplication de collisions
        const veryLongA =
            'VeryLongEnterpriseGovernanceComplianceVerificationAuditTrailRecordAlpha';
        const veryLongB =
            'VeryLongEnterpriseGovernanceComplianceVerificationAuditTrailRecordBeta';
        final longObjA = BusinessObjectSpec(
          id: 'obj_long_a',
          name: 'Audit A',
          technicalName: veryLongA,
          attributes: [
            BusinessAttribute(
              id: 'a_la_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
          ],
        );
        final longObjB = BusinessObjectSpec(
          id: 'obj_long_b',
          name: 'Audit B',
          technicalName: veryLongB,
          attributes: [
            BusinessAttribute(
              id: 'a_lb_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
          ],
        );
        expect(SpecSuperDesignerExporter.isAutoAliasTruncated(longObjA), isTrue);
        expect(
          SpecSuperDesignerExporter.repoAliasFor(longObjA).endsWith('_'),
          isFalse,
        );

        // 4. Relations DDD (agrégat racine -> référence par ID avec x-ref-repository ;
        //    entité liée aggregateRoot=false -> composition imbriquée) + Value Objects
        final moneyVo = ValueObjectSpec(
          id: 'vo_money',
          name: 'Montant',
          technicalName: 'Money',
          kind: ValueObjectKind.composite,
          fields: [
            BusinessAttribute(
              id: 'f_amt',
              name: 'amount',
              type: BusinessAttributeType.number,
              required: true,
              schemaConstraints: JsonSchemaConstraints(minimum: 0),
            ),
            BusinessAttribute(
              id: 'f_cur',
              name: 'currency',
              type: BusinessAttributeType.enumeration,
              required: true,
              enumValues: const ['EUR', 'USD'],
            ),
          ],
        );
        final clientAggregate = BusinessObjectSpec(
          id: 'obj_client',
          name: 'Client',
          technicalName: 'Client',
          aggregateRoot: true,
          attributes: [
            BusinessAttribute(
              id: 'a_cli_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
            BusinessAttribute(
              id: 'a_cli_name',
              name: 'companyName',
              type: BusinessAttributeType.string,
              required: true,
            ),
          ],
        );
        final lineEntity = BusinessObjectSpec(
          id: 'obj_line',
          name: 'Ligne Commande',
          technicalName: 'OrderLine',
          aggregateRoot: false,
          attributes: [
            BusinessAttribute(
              id: 'a_ln_sku',
              name: 'sku',
              type: BusinessAttributeType.string,
              required: true,
            ),
            BusinessAttribute(
              id: 'a_ln_total',
              name: 'lineTotal',
              type: BusinessAttributeType.valueObject,
              valueObjectId: 'vo_money',
              required: true,
            ),
          ],
        );
        final orderAggregate = BusinessObjectSpec(
          id: 'obj_order',
          name: 'Commande',
          technicalName: 'Order',
          aggregateRoot: true,
          attributes: [
            BusinessAttribute(
              id: 'a_ord_id',
              name: 'id',
              type: BusinessAttributeType.uuid,
              required: true,
            ),
            BusinessAttribute(
              id: 'a_ord_total',
              name: 'totalAmount',
              type: BusinessAttributeType.valueObject,
              valueObjectId: 'vo_money',
              required: true,
            ),
          ],
          relations: const [
            BusinessRelation(
              id: 'rel_client',
              name: 'client',
              targetObjectId: 'obj_client',
              cardinality: BusinessRelationCardinality.oneToOne,
              required: true,
            ),
            BusinessRelation(
              id: 'rel_lines',
              name: 'lines',
              targetObjectId: 'obj_line',
              cardinality: BusinessRelationCardinality.oneToMany,
              required: true,
            ),
          ],
        );

        final project = buildSampleProject().copyWith(
          businessObjects: [
            clientAggregate,
            lineEntity,
            orderAggregate,
            longObjA,
            longObjB,
          ],
        );

        final aliases = SpecSuperDesignerExporter.resolveRepositoryAliases(
          project,
        );
        expect(aliases.values.toSet(), hasLength(5));
        expect(aliases['obj_long_a'], isNot(aliases['obj_long_b']));
        expect(aliases['obj_long_b']!.endsWith('_2'), isTrue);
        for (final alias in aliases.values) {
          expect(isValidRepositoryId(alias), isTrue, reason: alias);
        }

        // toRepositoriesBundle : léger (sans Markdown/Appearance), seeds multi-lignes (5),
        // VOs résolus et métadonnées de traçabilité x-object-id / x-technical-name / x-aggregate-root.
        final lightBundle = SpecSuperDesignerExporter.toRepositoriesBundle(
          project,
          valueObjects: [moneyVo],
          valueObjectScopes: const {'vo_money': ValueObjectScope.shared},
        );
        expect(lightBundle.yamlLightSchema, isEmpty);
        expect(lightBundle.designMarkdown, isNull);
        expect(lightBundle.initialAppearance, isNull);
        expect(lightBundle.repositoriesJsonSchemas, hasLength(5));

        final orderSchema = lightBundle.repositoriesJsonSchemas['order']!;
        final orderSeed = lightBundle.repositoriesSeedData['order']!;
        expect(orderSchema['x-object-id'], 'obj_order');
        expect(orderSchema['x-technical-name'], 'Order');
        expect(orderSchema['x-aggregate-root'], isTrue);
        expect(
          lightBundle.repositoriesJsonSchemas['order_line']!['x-aggregate-root'],
          isFalse,
        );
        expect(
          lightBundle.repositoriesJsonSchemas[aliases['obj_long_a']!]![
              'x-alias-truncated'],
          isTrue,
        );

        final orderItemProps =
            (((orderSchema['properties'] as Map)['orders'] as Map)['items']
                as Map)['properties'] as Map;
        // Relation vers Client (aggregateRoot = true) -> référence par UUID + x-ref-repository
        final clientRelSchema = orderItemProps['client'] as Map;
        expect(clientRelSchema['type'], 'string');
        expect(clientRelSchema['format'], 'uuid');
        expect(clientRelSchema['x-ref-repository'], 'client');
        expect(clientRelSchema['x-ref-object-id'], 'obj_client');
        // Relation vers OrderLine (aggregateRoot = false) -> tableau d'objets imbriqués
        final linesRelSchema = orderItemProps['lines'] as Map;
        expect(linesRelSchema['type'], 'array');
        expect((linesRelSchema['items'] as Map)['type'], 'object');
        // Value Object Money résolu dans Order
        final totalSchema = orderItemProps['totalAmount'] as Map;
        expect(totalSchema['type'], 'object');
        expect(totalSchema['x-value-object'], 'Money');
        expect(totalSchema['x-value-object-scope'], 'shared');

        // Validation JSON Schema sur les 5 enregistrements générés + cohérence des IDs croisés
        for (final entry in lightBundle.repositoriesJsonSchemas.entries) {
          final seed = lightBundle.repositoriesSeedData[entry.key]!;
          final res = JsonSchemaValidator.validate(seed, entry.value);
          expect(res.isValid, isTrue, reason: '${entry.key}: ${res.formatSummary()}');
        }
        final clientRows =
            (lightBundle.repositoriesSeedData['client']!['clients'] as List)
                .cast<Map>();
        final orderRows = (orderSeed['orders'] as List).cast<Map>();
        expect(orderRows, hasLength(5));
        final clientIds = {for (final r in clientRows) r['id']};
        for (final row in orderRows) {
          expect(clientIds, contains(row['client']));
          expect(row['totalAmount'], isA<Map>());
          expect((row['lines'] as List).first, isA<Map>());
        }
      },
    );
  });
}

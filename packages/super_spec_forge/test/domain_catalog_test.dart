import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show VibeChatAttachment;
import 'package:super_spec_forge/super_spec_forge.dart';

class _MemorySecretKeyStorage implements DomainSecretKeyStorage {
  String? value;

  @override
  Future<String?> readKey() async => value;

  @override
  Future<void> writeKey(String encodedKey) async => value = encodedKey;
}

class _MemoryDomainCatalogStore extends DomainCatalogStore {
  _MemoryDomainCatalogStore() : super(Directory('memory_domain_catalog'));

  DomainCatalog catalog = DomainCatalog.empty;

  @override
  Future<DomainCatalog> load() async => catalog;

  @override
  Future<void> save(DomainCatalog next) async {
    next.validate();
    catalog = next;
  }
}

void main() {
  group('DomainCatalog', () {
    test('valide les codes canoniques et les références', () {
      final domain = FunctionalDomain(
        id: 'domain_1',
        domainCode: 'billing-domain',
        name: 'Facturation',
      );
      final environment = LogicalEnvironment(
        id: 'env_1',
        domainId: domain.id,
        environmentCode: 'review-pr-12',
        name: 'Revue 12',
      );
      DomainCatalog(domains: [domain], environments: [environment]).validate();

      expect(
        () => FunctionalDomain(
          id: 'domain_2',
          domainCode: 'Billing_Domain',
          name: 'Invalid',
        ).validate(),
        throwsFormatException,
      );
      expect(
        () => DomainCatalog(
          domains: [domain],
          environments: [
            environment,
            environment.copyWith(id: 'env_2'),
          ],
        ).validate(),
        throwsFormatException,
      );
    });

    test('refuse une valeur claire dans un secret et les clés dupliquées', () {
      const domainId = 'domain_1';
      const environmentId = 'env_1';
      final plain = ConfigurationEntry(
        id: 'config_1',
        domainId: domainId,
        environmentId: environmentId,
        configKey: 'DATABASE_URL',
        entryType: ConfigurationEntryType.plainVariable,
        plainValue: 'postgres://localhost',
      );
      final inconsistent = ConfigurationEntry(
        id: 'config_2',
        domainId: domainId,
        environmentId: environmentId,
        configKey: 'DATABASE_PASSWORD',
        entryType: ConfigurationEntryType.secret,
        plainValue: 'must-not-be-clear',
      );
      expect(inconsistent.validate, throwsFormatException);
      expect(
        () => DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: domainId,
              domainCode: 'billing',
              name: 'Billing',
            ),
          ],
          environments: const [
            LogicalEnvironment(
              id: environmentId,
              domainId: domainId,
              environmentCode: 'dev',
              name: 'Development',
            ),
          ],
          configurationEntries: [
            plain,
            plain.copyWith(id: 'config_2'),
          ],
        ).validate(),
        throwsFormatException,
      );
    });

    test(
      'sérialise et recharge les secrets uniquement sous forme chiffrée',
      () {
        const secret = ConfigurationEntry(
          id: 'secret_1',
          domainId: 'domain_1',
          environmentId: 'env_1',
          configKey: 'DATABASE_PASSWORD',
          entryType: ConfigurationEntryType.secret,
          encryptedValue: 'v1:opaque-ciphertext',
        );
        final catalog = DomainCatalog(
          domains: const [
            FunctionalDomain(
              id: 'domain_1',
              domainCode: 'billing',
              name: 'Billing',
            ),
          ],
          environments: const [
            LogicalEnvironment(
              id: 'env_1',
              domainId: 'domain_1',
              environmentCode: 'dev',
              name: 'Development',
            ),
          ],
          configurationEntries: const [secret],
        );
        final restored = DomainCatalog.fromJson(catalog.toJson());
        expect(
          restored.configurationEntries.single.encryptedValue,
          secret.encryptedValue,
        );
        expect(restored.configurationEntries.single.plainValue, isNull);
      },
    );
  });

  group('DomainSecretCipher', () {
    test('chiffre avec nonce distinct et permet le déchiffrement', () async {
      final keyStorage = _MemorySecretKeyStorage();
      final cipher = DomainSecretCipher(keyStorage: keyStorage);
      const clearText = 'a-sensitive-value';

      final first = await cipher.encrypt(clearText);
      final second = await cipher.encrypt(clearText);

      expect(first, startsWith('v1:'));
      expect(first, isNot(contains(clearText)));
      expect(second, isNot(first));
      expect(await cipher.decrypt(first), clearText);
      expect(await cipher.decrypt(second), clearText);
    });

    test('signale une clé perdue et un ciphertext altéré', () async {
      final keyStorage = _MemorySecretKeyStorage();
      final cipher = DomainSecretCipher(keyStorage: keyStorage);
      final encrypted = await cipher.encrypt('secret');
      final altered = '${encrypted.substring(0, encrypted.length - 2)}AA';

      expect(
        DomainSecretCipher(keyStorage: _MemorySecretKeyStorage())
            .decrypt(encrypted),
        throwsStateError,
      );
      expect(cipher.decrypt(altered), throwsA(isA<Exception>()));
    });
  });

  test('Le catalogue conserve les propriétés et les commentaires du DSL par domaine', () async {
    final directory = await Directory.systemTemp.createTemp(
      'domain_contracts_',
    );
    addTearDown(() => directory.delete(recursive: true));
    final store = DomainCatalogStore(directory);
    final source = DomainContracts.parse(
      'models:\n  sales: model # ventes\ncomponents:\n',
    );
    final sale = source.groups.first.children.single;
    final updated = source.edit(
      sale,
      'component',
      ContractDetails(
        title: 'Une vente',
        version: '0.0.2',
        states: {ContractStage.validation: ContractStatus.done},
      ),
    );
    await store.save(
      DomainCatalog(
        domains: [
          FunctionalDomain(
            id: 'oms',
            domainCode: 'oms',
            name: 'OMS',
            contracts: updated,
          ),
          const FunctionalDomain(id: 'rh', domainCode: 'rh', name: 'RH'),
        ],
      ),
    );
    final restored = (await store.load()).domains;
    expect(restored.last.contracts, isNull);
    final doc = restored.first.contracts!;
    expect(doc.source, 'models:\n  sales: component # ventes\ncomponents:\n');
    expect(doc.entryById(sale.id)?.type, 'component');
    expect(
      doc.details[sale.id]?.states[ContractStage.validation],
      ContractStatus.done,
    );
    // Bloc déplacé dans une autre rubrique : même ID, mêmes métadonnées.
    final moved = doc.patch(
      'models:\ncomponents:\n  sales: component # ventes\n',
    );
    expect(moved.entryById(sale.id)?.path, 'components.sales');
    expect(moved.details[sale.id]?.title, 'Une vente');
    // Coupé, enregistré, puis recollé : l'ID revient avec ses métadonnées.
    final cut = DomainContracts.fromJson(
      jsonDecode(jsonEncode(moved.patch('models:\ncomponents:\n').toJson())),
    );
    expect(cut.entryById(sale.id), isNull);
    final pasted = cut.patch('models:\n  sales: component\ncomponents:\n');
    expect(pasted.entryById(sale.id)?.path, 'models.sales');
    final renamed = pasted.patch('models:\n  vente: component\ncomponents:\n');
    expect(renamed.entryById(sale.id)?.name, 'vente');
    expect(renamed.details[sale.id]?.title, 'Une vente');
  });

  test('Le détail et le chat d’un modèle suivent son ID et le patch IA est fusionné', () {
    final doc = DomainContracts.parse(
      'models:\n  sales: model\n  client: part\n',
    );
    final sale = doc.groups.single.children.first;
    final client = doc.groups.single.children.last;
    expect(doc.referenceTargetsOf(sale), {client.id: 'client'});
    final created = DomainModelAiAgent.applyPatch(doc.objectFor(sale), {
      'attributes': [
        {'name': 'montant', 'type': 'number', 'required': true},
        {
          'name': 'acheteur',
          'type': 'reference',
          'referenceObjectId': 'Client',
        },
      ],
    }, referenceTargets: doc.referenceTargetsOf(sale));
    expect(created.summary, 'sales (+2 attribut(s))');
    expect(created.object.attributes.last.referenceObjectId, client.id);
    final merged = DomainModelAiAgent.applyPatch(created.object, {
      'attributes': [
        {'name': 'montant', 'type': 'integer'},
      ],
      'removeAttributes': ['ACHETEUR'],
    }, referenceTargets: doc.referenceTargetsOf(sale));
    expect(merged.summary, 'sales (1 mis à jour, -1 supprimé(s))');
    expect(
      merged.object.attributes.single.id,
      created.object.attributes.first.id,
    );
    expect(merged.object.attributes.single.type, BusinessAttributeType.integer);
    expect(
      () => DomainModelAiAgent.applyPatch(created.object, {
        'attributes': [
          {'name': 'x', 'type': 'reference', 'referenceObjectId': 'inconnu'},
        ],
      }, referenceTargets: doc.referenceTargetsOf(sale)),
      throwsFormatException,
    );

    final withModel = doc.withModel(
      sale.id,
      object: created.object,
      chat: [
        SpecChatMessage(
          id: 'm1',
          isUser: true,
          text: 'Ajoute le montant',
          attachments: [
            VibeChatAttachment(
              name: 'note.txt',
              mimeType: 'text/plain',
              bytes: Uint8List.fromList([1, 2, 3]),
            ),
          ],
        ),
      ],
    );
    // Coupé, enregistré puis recollé : l'objet et le chat reviennent avec l'ID.
    final cut = DomainContracts.fromJson(
      jsonDecode(
        jsonEncode(withModel.patch('models:\n  client: part\n').toJson()),
      ),
    );
    final pasted = cut.patch('models:\n  client: part\n  sales: model\n');
    expect(
      pasted.objectFor(pasted.entryById(sale.id)!).attributes,
      hasLength(2),
    );
    final restoredChat = pasted.chats[sale.id]!.single;
    expect(restoredChat.text, 'Ajoute le montant');
    expect(restoredChat.attachments.single.name, 'note.txt');
    expect(restoredChat.attachments.single.bytes, isEmpty);
    expect(
      () => doc.withModel('absent', chat: const []),
      throwsFormatException,
    );
  });

  test('Le DSL accepte les onze types et ne migre que les valeurs stockées', () {
    const types = [
      'model',
      'part',
      'component',
      'createxdto',
      'updatexdto',
      'xresponsedto',
      'xlistitemdto',
      'xquerydto',
      'eventxpayloaddto',
      'eventxenvelopedto',
      'flatfile',
    ];
    final source =
        'contracts:\n${types.map((t) => '  entry_$t: $t').join('\n')}';
    expect(
      DomainContracts.parse(source).groups.single.children.map((n) => n.type),
      types,
    );
    const legacy =
        'dto:\n  XResponseDto: XResponseDto # XResponseDto\n  event: eventXEnvelopeDto\n';
    expect(() => DomainContracts.parse(legacy), throwsFormatException);
    final restored = DomainContracts.fromJson({
      'source': legacy,
      'details': <String, dynamic>{},
    });
    expect(
      restored.source,
      'dto:\n  XResponseDto: xresponsedto # XResponseDto\n  event: eventxenvelopedto\n',
    );
    // Les anciens catalogues indexaient les métadonnées par chemin.
    final indexedByPath = DomainContracts.fromJson({
      'source': 'models:\n  sales: model\n',
      'details': {'models.sales': ContractDetails(title: 'Ventes').toJson()},
    });
    final sale = indexedByPath.groups.single.children.single;
    expect(indexedByPath.details[sale.id]?.title, 'Ventes');
  });

  test('DomainCatalogStore persiste et relit un catalogue valide', () async {
    final directory = await Directory.systemTemp.createTemp('domain_catalog_');
    addTearDown(() async {
      if (await directory.exists()) await directory.delete(recursive: true);
    });
    final store = DomainCatalogStore(directory);
    final catalog = DomainCatalog(
      domains: const [
        FunctionalDomain(
          id: 'domain_1',
          domainCode: 'billing',
          name: 'Billing',
        ),
      ],
      auditLog: [
        AuditLogEntry(
          id: 'audit_1',
          recordedAt: DateTime.utc(2026, 1, 1),
          actorUsername: 'test-user',
          domainId: 'domain_1',
          actionType: DomainAuditAction.create,
          details: 'Domaine créé.',
        ),
      ],
    );

    await store.save(catalog);

    final restored = await store.load();
    expect(restored.domains.single.domainCode, 'billing');
    expect(await store.catalogFile.exists(), isTrue);

    expect(store.save(DomainCatalog.empty), throwsStateError);
  });

  test('DomainEnvExporter trie les clés, échappe les valeurs et exclut les secrets', () {
    const entries = [
      ConfigurationEntry(
        id: 'plain_1',
        domainId: 'domain_1',
        environmentId: 'env_1',
        configKey: 'Z_URL',
        entryType: ConfigurationEntryType.plainVariable,
        plainValue: 'https://example.test/a b',
      ),
      ConfigurationEntry(
        id: 'secret_1',
        domainId: 'domain_1',
        environmentId: 'env_1',
        configKey: 'A_PASSWORD',
        entryType: ConfigurationEntryType.secret,
        encryptedValue: 'v1:ciphertext',
      ),
    ];

    expect(
      DomainEnvExporter.toEnv(entries),
      '# A_PASSWORD=<SECRET_EXCLUDED>\n'
      'Z_URL="https://example.test/a b"\n',
    );
  });

  test('SpecForgeController garde les configurations d’un environnement archivé en lecture seule', () async {
    final controller = SpecForgeController(
      domainCatalogStore: _MemoryDomainCatalogStore(),
    );
    addTearDown(controller.dispose);
    final domain = const FunctionalDomain(
      id: 'domain_1',
      domainCode: 'billing',
      name: 'Billing',
    );
    final environment = const LogicalEnvironment(
      id: 'env_1',
      domainId: 'domain_1',
      environmentCode: 'prod',
      name: 'Production',
    );
    final entry = const ConfigurationEntry(
      id: 'config_1',
      domainId: 'domain_1',
      environmentId: 'env_1',
      configKey: 'LOG_LEVEL',
      entryType: ConfigurationEntryType.plainVariable,
      plainValue: 'info',
    );
    await controller.updateDomainCatalog(
      DomainCatalog(
        domains: [domain],
        environments: [environment],
        configurationEntries: [entry],
      ),
    );
    await controller.updateDomainCatalog(
      controller.domainCatalog.copyWith(
        environments: [
          environment.copyWith(status: LogicalEnvironmentStatus.archived),
        ],
      ),
    );

    expect(
      controller.updateDomainCatalog(
        controller.domainCatalog.copyWith(configurationEntries: const []),
      ),
      throwsStateError,
    );
  });

  test('DomainCatalog gère les profils de stacks techniques et leur liaison aux domaines', () {
    expect(
      DomainCatalog.empty.techStacks.map((s) => s.code),
      contains('ts-nestjs'),
    );

    const customStack = BuildTechStackProfile(
      id: 'stack_java_spring',
      code: 'java-spring-boot',
      name: 'Java 21 / Spring Boot 3',
      technicalStack: '- Java 21, Spring Boot 3, JPA, JUnit 5',
      aiDocumentation:
          '- Mettre à jour `docs/architecture.md` pour `{{domain}}`.',
      domainImplementationFolderStructure:
          'src/main/java/com/acme/{{domain}}/domain/',
      domainUnitTestFolderStructure:
          'src/test/java/com/acme/{{domain}}/domain/',
      useCaseSagaImplementationFolderStructure:
          'src/main/java/com/acme/{{domain}}/application/',
      useCaseSagaUnitTestFolderStructure:
          'src/test/java/com/acme/{{domain}}/application/',
      outboundImplementationFolderStructure:
          'src/main/java/com/acme/{{domain}}/infrastructure/outbound/',
      outboundUnitTestFolderStructure:
          'src/test/java/com/acme/{{domain}}/infrastructure/outbound/',
      inboundImplementationFolderStructure:
          'src/main/java/com/acme/{{domain}}/infrastructure/inbound/',
      inboundUnitTestFolderStructure:
          'src/test/java/com/acme/{{domain}}/infrastructure/inbound/',
      persistenceImplementationFolderStructure:
          'src/main/java/com/acme/{{domain}}/infrastructure/persistence/',
      persistenceUnitTestFolderStructure:
          'src/test/java/com/acme/{{domain}}/infrastructure/persistence/',
      boilerplateImplementationFolderStructure:
          'src/main/java/com/acme/shared/',
      boilerplateUnitTestFolderStructure: 'src/test/java/com/acme/shared/',
      devToolsImplementationFolderStructure: 'build-tools/',
      devToolsUnitTestFolderStructure: 'src/test/java/com/acme/architecture/',
      checkIntegrationImplementationFolderStructure:
          'src/it/java/com/acme/{{domain}}/',
      checkIntegrationUnitTestFolderStructure:
          'src/e2e/java/com/acme/{{domain}}/',
      playgroundImplementationFolderStructure: 'playground/{{domain}}/',
      playgroundUnitTestFolderStructure: 'src/test/playground/{{domain}}/',
      domainImplementationExtension:
          '- Utiliser des Java records pour les Value Objects.',
      boilerplateImplementationExtension: '- Config Spring Boot + Actuator.',
      devToolsImplementationExtension: '- Checkstyle + ArchUnit.',
      checkIntegrationImplementationExtension: '- Testcontainers MongoDB.',
      playgroundImplementationExtension: '- Scripts CLI de démo locale.',
      playgroundUnitTestExtension: '- Smoke tests des scripts playground.',
    );

    final catalog = DomainCatalog(
      domains: const [
        FunctionalDomain(
          id: 'domain_1',
          domainCode: 'billing',
          name: 'Facturation',
          techStackId: 'stack_java_spring',
        ),
      ],
      techStacks: [...BuildTechStackProfile.defaults, customStack],
    );
    catalog.validate();

    final restored = DomainCatalog.fromJson(
      jsonDecode(jsonEncode(catalog.toJson())),
    );
    expect(
      restored.techStacks,
      hasLength(BuildTechStackProfile.defaults.length + 1),
    );
    expect(
      restored.techStacks.map((s) => s.code),
      containsAll(<String>[
        'ts-nestjs',
        'bff-ts-nestjs',
        'front-ts-nuxt',
        'flutter-clean-riverpod',
        'java-spring-boot',
      ]),
    );
    expect(
      restored.techStackForDomain(restored.domains.single),
      equals(customStack),
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.domain,
        subRole: BuildTechStackSubRole.implementation,
      ),
      'src/main/java/com/acme/billing/domain/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.domain,
        subRole: BuildTechStackSubRole.unitTest,
      ),
      'src/test/java/com/acme/billing/domain/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.persistence,
        subRole: BuildTechStackSubRole.implementation,
      ),
      'src/main/java/com/acme/billing/infrastructure/persistence/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.boilerplate,
        subRole: BuildTechStackSubRole.implementation,
      ),
      'src/main/java/com/acme/shared/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.devTools,
        subRole: BuildTechStackSubRole.unitTest,
      ),
      'src/test/java/com/acme/architecture/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.checkIntegration,
        subRole: BuildTechStackSubRole.implementation,
      ),
      'src/it/java/com/acme/billing/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.playground,
        subRole: BuildTechStackSubRole.implementation,
      ),
      'playground/billing/',
    );
    expect(
      customStack.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.playground,
        subRole: BuildTechStackSubRole.unitTest,
      ),
      'src/test/playground/billing/',
    );
    expect(
      customStack.extensionFor(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.implementation,
      ),
      '- Scripts CLI de démo locale.',
    );
    expect(
      customStack.extensionFor(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.unitTest,
      ),
      '- Smoke tests des scripts playground.',
    );
    expect(
      BuildTechStackProfile.tsNestJsPreset.resolveFolderStructureFor(
        'billing',
        section: BuildTechStackSection.playground,
        subRole: BuildTechStackSubRole.implementation,
      ),
      'src/\n'
      '└── infrastructure/\n'
      '    └── billing/\n'
      '        └── playground/\n'
      '            ├── playground.controller.ts   # Route GET /playground (mode development uniquement)\n'
      '            ├── playground.module.ts       # Module NestJS dev-only + service statique (@fastify/static)\n'
      '            └── views/\n'
      '                └── index.html             # Single Page HTML/CSS/Vanilla JS autonome (UI web interactive)',
    );
    expect(
      BuildTechStackProfile.tsNestJsPreset.extensionFor(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.implementation,
      ),
      allOf(
        contains('GET /playground'),
        contains('Single Page HTML/CSS/Vanilla JS'),
        contains('views/index.html'),
      ),
    );
    expect(
      BuildTechStackProfile.tsNestJsPreset.extensionFor(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.unitTest,
      ),
      contains('GET /playground'),
    );
    expect(
      customStack.resolveAiDocumentation('billing'),
      '- Mettre à jour `docs/architecture.md` pour `billing`.',
    );

    // Rétrocompatibilité : un ancien JSON de stack migre `implementation*`,
    // `unitTest*` et `persistence*` vers Domain et Persistance.
    final migratedStack = BuildTechStackProfile.fromJson(
      const <String, Object?>{
        'id': 'stack_legacy',
        'code': 'legacy-stack',
        'name': 'Legacy Stack',
        'implementationFolderStructure': 'legacy/domain/{{domain}}/',
        'implementationExtension': 'legacy-domain-ext',
        'unitTestFolderStructure': 'legacy/test/{{domain}}/',
        'unitTestExtension': 'legacy-test-ext',
        'persistenceFolderStructure': 'legacy/persistence/{{domain}}/',
        'persistenceExtension': 'legacy-persistence-ext',
      },
    );
    expect(
      migratedStack.domainImplementationFolderStructure,
      'legacy/domain/{{domain}}/',
    );
    expect(migratedStack.domainImplementationExtension, 'legacy-domain-ext');
    expect(
      migratedStack.domainUnitTestFolderStructure,
      'legacy/test/{{domain}}/',
    );
    expect(migratedStack.domainUnitTestExtension, 'legacy-test-ext');
    expect(
      migratedStack.persistenceImplementationFolderStructure,
      'legacy/persistence/{{domain}}/',
    );
    expect(
      migratedStack.persistenceImplementationExtension,
      'legacy-persistence-ext',
    );

    // Rétrocompatibilité : un ancien JSON sans `techStacks` charge les presets par défaut.
    final legacy = DomainCatalog.fromJson(const <String, Object?>{
      'domains': <Object?>[
        <String, Object?>{
          'id': 'domain_legacy',
          'domainCode': 'legacy-ctx',
          'name': 'Legacy',
        },
      ],
    });
    expect(
      legacy.techStacks.map((s) => s.code),
      equals(<String>[
        'ts-nestjs',
        'bff-ts-nestjs',
        'front-ts-nuxt',
        'flutter-clean-riverpod',
      ]),
    );
    expect(legacy.domains.single.techStackId, isNull);
    expect(migratedStack.stackType, BuildTechStackType.backendService);

    // Presets BFF (TypeScript / NestJS) et Front Flutter (Clean + Riverpod) :
    // validation, sections dédiées, interpolation {{domain}} et aller-retour JSON.
    for (final preset in BuildTechStackProfile.defaults) {
      preset.validate();
      expect(
        BuildTechStackProfile.defaultPresetById(preset.id),
        equals(preset),
      );
      final roundTrip = BuildTechStackProfile.fromJson(
        jsonDecode(jsonEncode(preset.toJson())),
      );
      expect(roundTrip, equals(preset));
    }

    final bffPreset = BuildTechStackProfile.bffTsNestJsPreset;
    expect(bffPreset.stackType, BuildTechStackType.bff);
    expect(
      bffPreset.sections,
      equals(const <BuildTechStackSection>[
        BuildTechStackSection.bffContracts,
        BuildTechStackSection.bffOrchestration,
        BuildTechStackSection.bffDownstream,
        BuildTechStackSection.bffAuthSession,
        BuildTechStackSection.boilerplate,
        BuildTechStackSection.devTools,
        BuildTechStackSection.checkIntegration,
        BuildTechStackSection.playground,
      ]),
    );
    for (final section in bffPreset.sections) {
      for (final subRole in BuildTechStackSubRole.values) {
        expect(
          bffPreset.resolveFolderStructureFor(
            'checkout',
            section: section,
            subRole: subRole,
          ),
          isNotEmpty,
        );
        expect(bffPreset.extensionFor(section, subRole), isNotEmpty);
      }
    }
    expect(
      bffPreset.resolveFolderStructureFor(
        'checkout',
        section: BuildTechStackSection.bffDownstream,
        subRole: BuildTechStackSubRole.implementation,
      ),
      contains('checkout/'),
    );

    final flutterPreset = BuildTechStackProfile.frontFlutterRiverpodPreset;
    expect(flutterPreset.stackType, BuildTechStackType.frontMobile);
    expect(
      flutterPreset.sections,
      equals(const <BuildTechStackSection>[
        BuildTechStackSection.domain,
        BuildTechStackSection.frontData,
        BuildTechStackSection.frontState,
        BuildTechStackSection.frontPresentation,
        BuildTechStackSection.frontNavigation,
        BuildTechStackSection.frontPlatform,
        BuildTechStackSection.boilerplate,
        BuildTechStackSection.devTools,
        BuildTechStackSection.checkIntegration,
        BuildTechStackSection.playground,
      ]),
    );
    for (final section in flutterPreset.sections) {
      for (final subRole in BuildTechStackSubRole.values) {
        expect(
          flutterPreset.resolveFolderStructureFor(
            'checkout',
            section: section,
            subRole: subRole,
          ),
          isNotEmpty,
        );
        expect(flutterPreset.extensionFor(section, subRole), isNotEmpty);
      }
    }
    expect(
      flutterPreset.resolveFolderStructureFor(
        'checkout',
        section: BuildTechStackSection.frontState,
        subRole: BuildTechStackSubRole.implementation,
      ),
      contains('lib/\n└── features/\n    └── checkout/'),
    );
    expect(
      BuildTechStackSection.frontState.labelFor(BuildTechStackType.frontWeb),
      'State & Store',
    );
    expect(
      BuildTechStackSection.frontState.labelFor(BuildTechStackType.frontMobile),
      'State & Providers',
    );

    final nuxtPreset = BuildTechStackProfile.frontTsNuxtPreset;
    expect(nuxtPreset.stackType, BuildTechStackType.frontWeb);
    expect(
      nuxtPreset.sections,
      equals(const <BuildTechStackSection>[
        BuildTechStackSection.domain,
        BuildTechStackSection.frontData,
        BuildTechStackSection.frontState,
        BuildTechStackSection.frontPresentation,
        BuildTechStackSection.frontNavigation,
        BuildTechStackSection.boilerplate,
        BuildTechStackSection.devTools,
        BuildTechStackSection.checkIntegration,
        BuildTechStackSection.playground,
      ]),
    );
    for (final section in nuxtPreset.sections) {
      for (final subRole in BuildTechStackSubRole.values) {
        expect(
          nuxtPreset.resolveFolderStructureFor(
            'checkout',
            section: section,
            subRole: subRole,
          ),
          isNotEmpty,
        );
        expect(nuxtPreset.extensionFor(section, subRole), isNotEmpty);
      }
    }
    expect(
      nuxtPreset.resolveFolderStructureFor(
        'checkout',
        section: BuildTechStackSection.frontState,
        subRole: BuildTechStackSubRole.implementation,
      ),
      contains('app/\n└── features/\n    └── checkout/'),
    );

    // Aucun preset ne doit contenir de blocage interactif (« GO » / « ARCHIVE OK »)
    // ni d'injonction contradictoire de documentation sur chaque micro-prompt.
    for (final preset in BuildTechStackProfile.defaults) {
      final serialized = jsonEncode(preset.toJson());
      expect(serialized, isNot(contains('« GO »')));
      expect(serialized, isNot(contains('ARCHIVE OK')));
      expect(serialized, isNot(contains('UNIQUEMENT le périmètre de ce prompt')));
      expect(
        preset.aiDocumentation,
        allOf(
          contains('cumulative et structurée par sections stables'),
          contains('sans créer de doublons'),
          contains('check-integration-*'),
        ),
      );
      expect(
        preset.checkIntegrationImplementationExtension,
        contains('Consolidation globale de la documentation'),
      );
    }

    for (final preset in <BuildTechStackProfile>[
      BuildTechStackProfile.tsNestJsPreset,
      BuildTechStackProfile.bffTsNestJsPreset,
    ]) {
      expect(
        preset.playgroundImplementationFolderStructure,
        allOf(
          contains('playground.controller.ts'),
          contains('views/'),
          contains('index.html'),
        ),
      );
      expect(
        preset.playgroundImplementationExtension,
        allOf(
          contains('GET /playground'),
          contains('HTML/CSS/Vanilla JS'),
          contains('development'),
        ),
      );
      expect(preset.playgroundUnitTestExtension, contains('GET /playground'));
    }

    expect(
      BuildTechStackProfile.tsNestJsPreset.persistenceImplementationExtension,
      allOf(
        contains('__v'),
        contains(r'$inc: { __v: 1 }'),
        contains('Ne jamais définir'),
        contains('Séparer création et mise à jour'),
      ),
    );
    expect(
      BuildTechStackProfile.tsNestJsPreset.persistenceUnitTestExtension,
      allOf(
        contains('création initiale'),
        contains('mise à jour valide'),
        contains('version périmée'),
      ),
    );

    // Un domaine pointant sur une stack inexistante est rejeté.
    expect(
      () => DomainCatalog(
        domains: const [
          FunctionalDomain(
            id: 'domain_bad',
            domainCode: 'billing',
            name: 'Billing',
            techStackId: 'stack_unknown',
          ),
        ],
      ).validate(),
      throwsFormatException,
    );
  });

  group('DomainSystemKind & SystemsServicesAiAgent', () {
    test('rétrocompatibilité JSON microservice par défaut et sérialisation des 7 catégories (dont Tools openSource)', () {
      final legacySvc = Microservice.fromJson(const <String, Object?>{
        'id': 'svc_1',
        'domainId': 'dom_1',
        'serviceCode': 'legacy-api',
        'name': 'Legacy API',
      });
      expect(legacySvc.kind, DomainSystemKind.microservice);
      expect(legacySvc.vendor, isEmpty);
      expect(legacySvc.techStackId, isNull);

      expect(
        DomainSystemKind.fromJson('Tools openSource'),
        DomainSystemKind.openSourceTool,
      );
      expect(DomainSystemKind.openSourceTool.label, 'Tools openSource');

      for (final kind in DomainSystemKind.values) {
        final svc = Microservice(
          id: 'svc_${kind.name}',
          domainId: 'dom_1',
          serviceCode: 'code-${kind.name.toLowerCase()}',
          name: 'Nom ${kind.shortLabel}',
          kind: kind,
          vendor: kind.isOffTheShelf ? 'Stripe / Apache' : '',
          techStackId: kind.isOffTheShelf ? null : 'stack_ts_nestjs',
          promptsExportDirectory: kind.isOffTheShelf
              ? null
              : r'C:\dev\prompts\' + kind.name,
        );
        final restored = Microservice.fromJson(svc.toJson());
        expect(restored, equals(svc));
      }

      // clearPromptsExportDirectory réinitialise le dossier d'export de l'applicatif.
      const withDir = Microservice(
        id: 'svc_dir',
        domainId: 'dom_1',
        serviceCode: 'bff-checkout',
        name: 'BFF Checkout',
        kind: DomainSystemKind.bff,
        promptsExportDirectory: r'C:\dev\prompts\bff-checkout',
      );
      final clearedDir = withDir.copyWith(clearPromptsExportDirectory: true);
      expect(clearedDir.promptsExportDirectory, isNull);
      expect(
        clearedDir.toJson().containsKey('promptsExportDirectory'),
        isFalse,
      );

      // buildableServicesForDomain exclut externalApp, openSourceTool et les autres domaines.
      final catalogWithSystems = DomainCatalog(
        domains: const [
          FunctionalDomain(id: 'dom_1', domainCode: 'orders', name: 'Orders'),
          FunctionalDomain(id: 'dom_2', domainCode: 'billing', name: 'Billing'),
        ],
        microservices: const [
          Microservice(
            id: 'svc_bff',
            domainId: 'dom_1',
            serviceCode: 'orders-bff',
            name: 'Orders BFF',
            kind: DomainSystemKind.bff,
          ),
          Microservice(
            id: 'svc_mobile',
            domainId: 'dom_1',
            serviceCode: 'orders-app',
            name: 'Orders Mobile',
            kind: DomainSystemKind.mobileApp,
          ),
          Microservice(
            id: 'svc_ext',
            domainId: 'dom_1',
            serviceCode: 'stripe-api',
            name: 'Stripe',
            kind: DomainSystemKind.externalApp,
          ),
          Microservice(
            id: 'svc_oss',
            domainId: 'dom_1',
            serviceCode: 'keycloak',
            name: 'Keycloak',
            kind: DomainSystemKind.openSourceTool,
          ),
          Microservice(
            id: 'svc_other_domain',
            domainId: 'dom_2',
            serviceCode: 'billing-api',
            name: 'Billing API',
            kind: DomainSystemKind.microservice,
          ),
        ],
      );
      expect(
        catalogWithSystems.buildableServicesForDomain('dom_1').map((s) => s.id),
        equals(<String>['svc_bff', 'svc_mobile']),
      );

      // Stack inexistante sur un service rejetée par DomainCatalog.validate()
      expect(
        () => DomainCatalog(
          domains: const [
            FunctionalDomain(id: 'dom_1', domainCode: 'orders', name: 'Orders'),
          ],
          microservices: const [
            Microservice(
              id: 'svc_bad_stack',
              domainId: 'dom_1',
              serviceCode: 'order-bff',
              name: 'Order BFF',
              kind: DomainSystemKind.bff,
              techStackId: 'stack_inconnue',
            ),
          ],
        ).validate(),
        throwsFormatException,
      );
    });

    test('SystemsServicesAiAgent.applyPatch crée, met à jour, valide les stacks et protège les configurations liées', () {
      const domain = FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders',
        name: 'Commandes',
      );
      final initialCatalog = DomainCatalog(domains: const [domain]);

      final created = SystemsServicesAiAgent.applyPatch(
        initialCatalog,
        domainId: domain.id,
        patch: const <String, Object?>{
          'systems': <Object?>[
            <String, Object?>{
              'serviceCode': 'stripe-psp',
              'name': 'Stripe Paiement',
              'kind': 'externalApp',
              'vendor': 'Stripe',
              'description': 'Autorisation et capture CB',
            },
            <String, Object?>{
              'serviceCode': 'keycloak-iam',
              'name': 'Keycloak IAM',
              'kind': 'openSourceTool',
              'vendor': 'Apache 2.0',
              'description': 'Fournisseur d’identité OIDC open-source',
            },
            <String, Object?>{
              'serviceCode': 'shop-web',
              'name': 'Boutique Web',
              'kind': 'webFront',
              'techStackId': 'ts-nestjs',
            },
            <String, Object?>{
              'serviceCode': 'shop-mobile',
              'name': 'App Mobile Client',
              'kind': 'mobileApp',
            },
            <String, Object?>{
              'serviceCode': 'mobile-bff',
              'name': 'BFF Mobile',
              'kind': 'bff',
            },
            <String, Object?>{
              'serviceCode': 'orders-service',
              'name': 'Service Commandes',
              'kind': 'microservice',
            },
            <String, Object?>{
              'serviceCode': 'legacy-erp',
              'name': 'Monolithe ERP',
              'kind': 'monolith',
            },
          ],
        },
      );

      expect(created.addedCount, 7);
      expect(created.updatedCount, 0);
      expect(created.catalog.microservices, hasLength(7));
      expect(created.catalog.auditLog, hasLength(1));

      final ossTool = created.catalog.microservices.firstWhere(
        (s) => s.serviceCode == 'keycloak-iam',
      );
      expect(ossTool.kind, DomainSystemKind.openSourceTool);
      expect(ossTool.techStackId, isNull);

      final webFront = created.catalog.microservices.firstWhere(
        (s) => s.serviceCode == 'shop-web',
      );
      expect(webFront.kind, DomainSystemKind.webFront);
      expect(webFront.techStackId, initialCatalog.techStacks.first.id);

      // Mise à jour sans doublon + suppression d'un système non référencé
      final updated = SystemsServicesAiAgent.applyPatch(
        created.catalog,
        domainId: domain.id,
        patch: const <String, Object?>{
          'systems': <Object?>[
            <String, Object?>{
              'serviceCode': 'stripe-psp',
              'name': 'Stripe Paiement v2',
              'kind': 'externalApp',
              'vendor': 'Stripe Inc.',
            },
          ],
          'removeSystems': <Object?>['legacy-erp'],
        },
      );
      expect(updated.addedCount, 0);
      expect(updated.updatedCount, 1);
      expect(updated.removedCount, 1);
      expect(updated.catalog.microservices, hasLength(6));

      // Protection si une ConfigurationEntry cible le système
      final stripe = updated.catalog.microservices.firstWhere(
        (s) => s.serviceCode == 'stripe-psp',
      );
      final withEnvAndConfig = updated.catalog.copyWith(
        environments: const [
          LogicalEnvironment(
            id: 'env_prod',
            domainId: 'dom_orders',
            environmentCode: 'prod',
            name: 'Production',
          ),
        ],
        configurationEntries: [
          ConfigurationEntry(
            id: 'cfg_stripe',
            domainId: 'dom_orders',
            environmentId: 'env_prod',
            microserviceId: stripe.id,
            configKey: 'STRIPE_PUBLIC_KEY',
            entryType: ConfigurationEntryType.plainVariable,
            plainValue: 'pk_live_123',
          ),
        ],
      );
      expect(
        () => SystemsServicesAiAgent.applyPatch(
          withEnvAndConfig,
          domainId: domain.id,
          patch: const <String, Object?>{
            'removeSystems': <Object?>['stripe-psp'],
          },
        ),
        throwsFormatException,
      );
    });

    test('FrontendDesignSpec et FunctionalDomain.frontendDesign valident Figma, mockups, portées et JSON', () {
      final figmaDesign = FigmaNodeReference.fromUrl(
        'https://www.figma.com/design/AbCdEf12345/Design-System?node-id=12-34&t=xyz',
        frameName: 'OrderCard',
        status: FigmaSyncStatus.readyForDev,
      );
      expect(figmaDesign.fileKey, 'AbCdEf12345');
      expect(figmaDesign.nodeId, '12:34');
      expect(figmaDesign.isNotEmpty, isTrue);

      final figmaEncoded = FigmaNodeReference.parseFigmaUrl(
        'https://www.figma.com/file/Key987/Spec?node-id=45%3A67',
      );
      expect(figmaEncoded.fileKey, 'Key987');
      expect(figmaEncoded.nodeId, '45:67');
      expect(
        FigmaNodeReference.parseFigmaUrl('https://example.com/not-figma'),
        (fileKey: '', nodeId: ''),
      );
      expect(
        () => const FigmaNodeReference(url: 'ftp://figma.com/x').validate(),
        throwsFormatException,
      );
      expect(
        () => const FrontendMockupSnapshot(
          id: 'm1',
          label: 'Invalid',
          relativePath: '../escape.png',
        ).validate(),
        throwsFormatException,
      );

      final emptyDomain = FunctionalDomain(
        id: 'dom_front',
        domainCode: 'front-domain',
        name: 'Front Domain',
        frontendDesign: FrontendDesignSpec.empty,
      );
      expect(emptyDomain.toJson().containsKey('frontendDesign'), isFalse);

      final spec = FrontendDesignSpec(
        tokens: FrontendDesignTokensSpec(
          primaryHex: '#1a2b3c',
          figmaLibrary: figmaDesign,
          conventions: const ['Grille 8px', 'Tokens Material 3'],
        ),
        components: [
          FrontendUiComponentSpec(
            id: 'cmp_shared',
            technicalName: 'StatusBadge',
            name: 'Badge statut',
            atomicLevel: FrontendAtomicLevel.atom,
            states: const {ContractStage.design: ContractStatus.done},
            props: const [
              FrontendComponentProp(name: 'status', required: true),
            ],
          ),
          FrontendUiComponentSpec(
            id: 'cmp_web',
            technicalName: 'OrderFilterBar',
            name: 'Barre de filtres Web',
            applicationId: 'app_web',
            figmaRef: figmaDesign,
            mockups: [
              FrontendMockupSnapshot(
                id: 'mock_1',
                label: 'Vue nominale',
                relativePath: 'domains/mockups/mock_1.png',
                addedAt: DateTime.utc(2026, 11, 29, 18),
              ),
            ],
          ),
        ],
        screens: [
          FrontendScreenDesignSpec(
            id: 'scr_orders',
            code: 'SCR-001',
            technicalName: 'OrdersListScreen',
            name: 'Liste des commandes',
            routePath: 'orders/list/',
            applicationId: 'app_web',
            slots: const [
              FrontendScreenSlotSpec(
                id: 'slot_filters',
                zone: UxLayoutZoneName.north,
                title: 'Filtres',
                componentId: 'cmp_web',
              ),
            ],
            formFields: const [
              FrontendFormFieldSpec(
                name: 'customerEmail',
                label: 'Email client',
                required: true,
                linkedRuleCode: 'RG-001',
                linkedValueObjectName: 'EmailAddress',
              ),
            ],
          ),
        ],
      );
      expect(spec.tokens.primaryHex, '#1A2B3C');
      expect(spec.screens.single.routePath, '/orders/list');
      expect(spec.componentsForApplication('app_web'), hasLength(2));
      expect(spec.componentsForApplication('app_mobile'), hasLength(1));
      expect(spec.componentById('cmp_web')?.name, 'Barre de filtres Web');
      expect(spec.screenById('scr_orders')?.code, 'SCR-001');

      final domainWithFront = emptyDomain.copyWith(frontendDesign: spec);
      final encoded = domainWithFront.toJson();
      expect(encoded.containsKey('frontendDesign'), isTrue);
      final restored = FunctionalDomain.fromJson(encoded);
      expect(restored, equals(domainWithFront));
      expect(
        restored.copyWith(clearFrontendDesign: true).frontendDesign,
        isNull,
      );

      // Unicité insensible à la casse de technicalName par portée applicationId ?? '*'
      expect(
        () => spec
            .copyWith(
              components: [
                ...spec.components,
                FrontendUiComponentSpec(
                  id: 'cmp_dup',
                  technicalName: 'statusbadge',
                  name: 'Doublon partagé',
                ),
              ],
            )
            .validate(),
        throwsFormatException,
      );
    });
  });
}

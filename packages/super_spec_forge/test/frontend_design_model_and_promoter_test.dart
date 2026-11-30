import 'dart:io';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show EditorPageType, VibeChatAttachment;
import 'package:super_spec_forge/models/business_object_spec.dart';
import 'package:super_spec_forge/models/business_rule_spec.dart';
import 'package:super_spec_forge/models/contract_stage.dart';
import 'package:super_spec_forge/models/domain_catalog.dart';
import 'package:super_spec_forge/models/frontend_design_spec.dart';
import 'package:super_spec_forge/models/spec_forge_project.dart';
import 'package:super_spec_forge/models/spec_stage_chat.dart';
import 'package:super_spec_forge/models/ux/ux_forge_spec.dart';
import 'package:super_spec_forge/models/ux/ux_navigation_spec.dart';
import 'package:super_spec_forge/models/ux/ux_screen_spec.dart';
import 'package:super_spec_forge/services/domain_catalog_store.dart';
import 'package:super_spec_forge/services/frontend_design_promoter.dart';
import 'package:super_spec_forge/services/frontend_mockup_store.dart';

void main() {
  group('FigmaNodeReference', () {
    test('analyse les URLs Figma (/design, /file, /proto, /board, /branch) et normalise node-id', () {
      final designRef = FigmaNodeReference.fromUrl(
        'https://www.figma.com/design/AbCdEf12345/Orders-DS?node-id=12-34&t=xyz',
        frameName: 'OrderCard',
        status: FigmaSyncStatus.readyForDev,
        notes: 'Composant validé',
      );
      designRef.validate();
      expect(designRef.fileKey, 'AbCdEf12345');
      expect(designRef.nodeId, '12:34');
      expect(designRef.frameName, 'OrderCard');
      expect(designRef.status, FigmaSyncStatus.readyForDev);
      expect(designRef.isNotEmpty, isTrue);

      final branchRef = FigmaNodeReference.fromUrl(
        'https://www.figma.com/design/MainFileKey/branch/BranchKey99/Orders?node-id=45-67',
      );
      expect(branchRef.fileKey, 'BranchKey99');
      expect(branchRef.nodeId, '45:67');

      final fileRef = FigmaNodeReference.fromUrl(
        'https://figma.com/file/FileKey789/Legacy-Spec?node-id=12%3A34',
      );
      expect(fileRef.fileKey, 'FileKey789');
      expect(fileRef.nodeId, '12:34');

      final protoRef = FigmaNodeReference.fromUrl(
        'https://www.figma.com/proto/ProtoKey321/Interactive-Flow?node_id=88-99',
      );
      expect(protoRef.fileKey, 'ProtoKey321');
      expect(protoRef.nodeId, '88:99');

      final boardRef = FigmaNodeReference.fromUrl(
        'https://www.figma.com/board/BoardKey555/Event-Workshop',
      );
      expect(boardRef.fileKey, 'BoardKey555');
      expect(boardRef.nodeId, isEmpty);
    });

    test('gère les URLs HTTP non-Figma et rejette les schémas non-HTTP dans validate()', () {
      final nonFigma = FigmaNodeReference.fromUrl(
        'https://design.entreprise.internal/design/AbCdEf/Spec?node-id=12-34',
      );
      nonFigma.validate();
      expect(nonFigma.fileKey, isEmpty);
      expect(nonFigma.nodeId, isEmpty);
      expect(nonFigma.isNotEmpty, isTrue);

      const emptyRef = FigmaNodeReference(url: '');
      emptyRef.validate();
      expect(emptyRef.isEmpty, isTrue);

      expect(
        () => const FigmaNodeReference(
          url: 'ftp://www.figma.com/design/AbCdEf/Spec',
        ).validate(),
        throwsFormatException,
      );
      expect(
        () => FigmaNodeReference.fromUrl('javascript:alert(1)').validate(),
        throwsFormatException,
      );
      expect(
        () => FigmaNodeReference.fromJson(const <String, Object?>{
          'url': 'figma://file/AbCdEf12345',
        }),
        throwsFormatException,
      );
    });
  });

  group('FrontendDesignSpec & DomainCatalogStore', () {
    test('valide l’unicité par applicationId et rejette toute traversée ".." dans les maquettes', () {
      final webComp = FrontendUiComponentSpec(
        id: 'comp_web_card',
        technicalName: 'OrderCard',
        name: 'Carte commande Web',
        applicationId: 'svc_web',
      );
      final mobileComp = FrontendUiComponentSpec(
        id: 'comp_mob_card',
        technicalName: 'OrderCard',
        name: 'Carte commande Mobile',
        applicationId: 'svc_mobile',
      );
      final sharedComp = FrontendUiComponentSpec(
        id: 'comp_shared_card',
        technicalName: 'OrderCard',
        name: 'Carte commande partagée',
      );

      final webScreen = FrontendScreenDesignSpec(
        id: 'scr_web_orders',
        technicalName: 'OrdersPage',
        name: 'Commandes Web',
        routePath: '/orders',
        applicationId: 'svc_web',
      );
      final mobileScreen = FrontendScreenDesignSpec(
        id: 'scr_mob_orders',
        technicalName: 'OrdersPage',
        name: 'Commandes Mobile',
        routePath: '/orders',
        applicationId: 'svc_mobile',
      );

      // Même technicalName sur des portées applicationId distinctes : valide.
      FrontendDesignSpec(
        components: [webComp, mobileComp, sharedComp],
        screens: [webScreen, mobileScreen],
      ).validate();

      // Doublon de technicalName (insensible à la casse) dans la même applicationId : rejeté.
      expect(
        () => FrontendDesignSpec(
          components: [
            webComp,
            FrontendUiComponentSpec(
              id: 'comp_web_card_dup',
              technicalName: 'ordercard',
              name: 'Doublon Web',
              applicationId: 'svc_web',
            ),
          ],
        ).validate(),
        throwsFormatException,
      );

      expect(
        () => FrontendDesignSpec(
          screens: [
            webScreen,
            FrontendScreenDesignSpec(
              id: 'scr_web_orders_dup',
              technicalName: 'orderspage',
              name: 'Doublon Écran Web',
              applicationId: 'svc_web',
            ),
          ],
        ).validate(),
        throwsFormatException,
      );

      // Traversée ".." dans FrontendMockupSnapshot.relativePath : rejetée.
      expect(
        () => const FrontendMockupSnapshot(
          id: 'mockup_bad',
          label: 'Chemin interdit',
          relativePath: 'domains/mockups/../../secrets.png',
        ).validate(),
        throwsFormatException,
      );
      expect(
        () => FrontendMockupSnapshot.fromJson(const <String, Object?>{
          'id': 'mockup_bad_json',
          'label': 'Chemin interdit JSON',
          'relativePath': '../escape.png',
        }),
        throwsFormatException,
      );
    });

    test('omet la clé frontendDesign quand elle est vide et assure un aller-retour complet via DomainCatalogStore', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_fe_catalog_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      const domainWithoutFrontend = FunctionalDomain(
        id: 'dom_empty_fe',
        domainCode: 'empty-fe',
        name: 'Domaine sans Frontend',
      );
      expect(
        domainWithoutFrontend.toJson().containsKey('frontendDesign'),
        isFalse,
      );

      final domainWithEmptyFrontend = domainWithoutFrontend.copyWith(
        frontendDesign: FrontendDesignSpec.empty,
      );
      expect(
        domainWithEmptyFrontend.toJson().containsKey('frontendDesign'),
        isFalse,
      );

      final addedAt = DateTime.utc(2026, 11, 29, 10, 30);
      final compMockup = FrontendMockupSnapshot(
        id: 'mockup_badge_1',
        label: 'Variantes du badge',
        relativePath: 'domains/mockups/status-badge-a1b2c3d4.png',
        mimeType: 'image/png',
        addedAt: addedAt,
      );
      final screenMockup = FrontendMockupSnapshot(
        id: 'mockup_screen_1',
        label: 'Vue Desktop Explorateur',
        relativePath: 'domains/mockups/orders-explorer-e5f6a7b8.webp',
        mimeType: 'image/webp',
        addedAt: addedAt,
      );

      final richFrontend = FrontendDesignSpec(
        tokens: FrontendDesignTokensSpec(
          primaryHex: '#1d4ed8',
          secondaryHex: '#0f766e',
          neutralHex: '#475569',
          themeMode: 'dark',
          surfaceStyle: 'liquidGlass',
          fontFamily: 'Plus Jakarta Sans',
          monoFontFamily: 'JetBrains Mono',
          spacingUnitPx: 8,
          borderRadiusPx: 14.0,
          density: UxDensityProfile.comfortable,
          wcagLevel: 'AAA',
          figmaLibrary: FigmaNodeReference.fromUrl(
            'https://www.figma.com/design/LibKey001/Design-System?node-id=1-10',
            frameName: 'Foundations & Variables',
            status: FigmaSyncStatus.readyForDev,
            notes: 'Tokens synchronisés',
          ),
          conventions: const <String>[
            'Grille multiple de 8px',
            'Navigation clavier complète',
          ],
          uxRules: '- Un seul CTA primaire par écran\n- Confirmation destructrice obligatoire',
          accessibilityRules: '- Contraste WCAG 2.2 AA\n- Focus clavier visible 2px',
          responsiveConventions: '- Mobile < 768px : 1 colonne\n- Desktop >= 1200px : Master-Detail',
          visualThemeOverview: 'Direction sobre orientée productivité Desktop.',
          layoutPrinciples: 'Max-width 1280px, grille 8px, padding >= spacing.',
          depthAndElevation: 'Surfaces plates + 1 niveau d’ombre pour popovers.',
          interactionStatesAndMotion: 'Focus 2px sans halo, transitions 150ms.',
          dosAndDonts: 'Do: tokens uniquement. Don’t: aucun hex en dur.',
          voiceAndMicrocopy: 'Ton direct, montants tabulaires alignés à droite.',
          knownGaps: 'Mode sombre public reporté en V2.',
          colorTokens: const <String, String>{
            'surface': '#0F172A',
            'error': '#EF4444',
          },
          spacingTokens: const <String, String>{
            'xs': '4px',
            'md': '16px',
          },
          radiusTokens: const <String, String>{
            'sm': '8px',
            'md': '14px',
            'full': '9999px',
          },
          typographyTokens: const <String, String>{
            'heading': '20px / 600',
            'body': '14px / 400',
          },
        ),
        components: <FrontendUiComponentSpec>[
          FrontendUiComponentSpec(
            id: 'comp_status_badge',
            technicalName: 'OrderStatusBadge',
            name: 'Badge statut commande',
            description: 'Badge sémantique avec icône et texte explicite.',
            atomicLevel: FrontendAtomicLevel.atom,
            applicationId: 'svc_orders_web',
            version: '1.2.0',
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.validation: ContractStatus.done,
            },
            props: const <FrontendComponentProp>[
              FrontendComponentProp(
                name: 'status',
                type: 'OrderStatus',
                required: true,
                description: 'Statut courant de la commande',
              ),
              FrontendComponentProp(
                name: 'compact',
                type: 'bool',
                defaultValue: 'false',
                description: 'Affichage condensé en table',
              ),
            ],
            variants: const <String>['draft', 'validated', 'shipped'],
            emittedEvents: const <String>['onTap'],
            testKeyPattern: 'order_status_badge_{id}',
            accessibilityNotes: 'Label Semantics annonçant le statut complet.',
            figmaRef: FigmaNodeReference.fromUrl(
              'https://www.figma.com/design/LibKey001/Design-System?node-id=22-44',
              frameName: 'Atom / OrderStatusBadge',
              status: FigmaSyncStatus.readyForDev,
            ),
            mockups: <FrontendMockupSnapshot>[compMockup],
          ),
        ],
        screens: <FrontendScreenDesignSpec>[
          FrontendScreenDesignSpec(
            id: 'scr_orders_explorer',
            code: 'SCR-001',
            technicalName: 'OrdersExplorerScreen',
            name: 'Explorateur des commandes',
            routePath: 'orders/explorer/',
            applicationId: 'svc_orders_web',
            sourceUxScreenId: 'ux_scr_orders',
            pattern: UxScreenPattern.masterDetail,
            version: '1.1.0',
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.validation: ContractStatus.inProgress,
            },
            slots: const <FrontendScreenSlotSpec>[
              FrontendScreenSlotSpec(
                id: 'slot_west_list',
                zone: UxLayoutZoneName.west,
                title: 'Liste maître des commandes',
                componentId: 'comp_status_badge',
                boundContractName: 'OrderSummaryReadModel',
                testKey: 'orders_master_list',
                notes: 'Largeur fixe 340px sur Desktop',
              ),
            ],
            formFields: const <FrontendFormFieldSpec>[
              FrontendFormFieldSpec(
                name: 'customerEmail',
                label: 'Courriel client',
                controlType: 'email',
                required: true,
                validationRule: 'Format RFC 5322 obligatoire',
                linkedRuleCode: 'RG-001',
                linkedValueObjectName: 'EmailAddress',
              ),
            ],
            loadingState: 'Squelette 8 lignes sans décalage de mise en page',
            emptyState: 'Aucune commande — CTA Créer une commande',
            errorState: 'Bannière erreur + bouton Réessayer',
            responsiveNotes: 'Bascule en tiroir latéral sous 1024px.',
            figmaRef: FigmaNodeReference.fromUrl(
              'https://www.figma.com/file/AppKey999/Orders-Web?node-id=105%3A20',
              frameName: 'Orders / Explorer',
              status: FigmaSyncStatus.draft,
            ),
            mockups: <FrontendMockupSnapshot>[screenMockup],
          ),
        ],
        designSystemChat: <SpecChatMessage>[
          SpecChatMessage(
            id: 'msg_ds_1',
            isUser: true,
            text: 'Définis une palette sombre accessible AAA.',
            timestamp: addedAt,
          ),
        ],
        screensChat: <SpecChatMessage>[
          SpecChatMessage(
            id: 'msg_scr_1',
            isUser: false,
            text: 'Écran OrdersExplorerScreen structuré.',
            appliedPatchSummary: '1 écran créé',
            timestamp: addedAt,
          ),
        ],
      );

      final domain = FunctionalDomain(
        id: 'dom_orders',
        domainCode: 'orders-management',
        name: 'Gestion des Commandes',
        frontendDesign: richFrontend,
      );
      final webService = Microservice(
        id: 'svc_orders_web',
        domainId: domain.id,
        serviceCode: 'orders-web',
        name: 'Portail Commandes Web',
        kind: DomainSystemKind.webFront,
      );
      final catalog = DomainCatalog(
        domains: <FunctionalDomain>[domain, domainWithoutFrontend],
        microservices: <Microservice>[webService],
        updatedAt: addedAt,
      );

      final store = DomainCatalogStore(tempDir);
      await store.save(catalog);

      final reloaded = await store.load();
      final reloadedDomain = reloaded.domains.firstWhere(
        (d) => d.id == 'dom_orders',
      );
      final reloadedEmpty = reloaded.domains.firstWhere(
        (d) => d.id == 'dom_empty_fe',
      );

      expect(reloadedEmpty.frontendDesign, isNull);
      expect(reloadedDomain.frontendDesign, equals(richFrontend));
      expect(reloadedDomain.frontendDesign!.tokens.primaryHex, '#1D4ED8');
      expect(
        reloadedDomain.frontendDesign!.screens.single.routePath,
        '/orders/explorer',
      );
      expect(
        reloadedDomain.frontendDesign!.tokens.uxRules,
        contains('Un seul CTA primaire'),
      );
      expect(
        reloadedDomain.frontendDesign!.tokens.colorTokens['surface'],
        '#0F172A',
      );
    });

    test('génère et parse DESIGN.md (règles UX, accessibilité, responsive) et TOKENS.json (couleurs, espacements, typographie)', () {
      final tokens = FrontendDesignTokensSpec(
        primaryHex: '#2563EB',
        secondaryHex: '#0F766E',
        neutralHex: '#64748B',
        fontFamily: 'Inter',
        monoFontFamily: 'JetBrains Mono',
        spacingUnitPx: 8,
        borderRadiusPx: 12,
        uxRules: '- Un CTA primaire max par vue',
        accessibilityRules: '- Navigation clavier et contraste >= 4.5:1',
        responsiveConventions: '- Desktop >= 1200px : Master-Detail',
        colorTokens: const <String, String>{'surface': '#FFFFFF'},
        spacingTokens: const <String, String>{'lg': '24px'},
        typographyTokens: const <String, String>{'heading': '20px / 600'},
      );

      final md = tokens.toDesignMarkdown(title: 'Commandes');
      expect(md, contains('# Commandes — DESIGN.md'));
      expect(md, contains('## Règles UX'));
      expect(md, contains('## Règles d’accessibilité'));
      expect(md, contains('## Conventions responsive'));

      final parsedMd = FrontendDesignTokensSpec.parseDesignMarkdown(md);
      expect(parsedMd.uxRules, '- Un CTA primaire max par vue');
      expect(
        parsedMd.accessibilityRules,
        '- Navigation clavier et contraste >= 4.5:1',
      );
      expect(
        parsedMd.responsiveConventions,
        '- Desktop >= 1200px : Master-Detail',
      );

      final rawJson = tokens.toTokensJsonString();
      expect(rawJson, contains('"colors"'));
      expect(rawJson, contains('"spacing"'));
      expect(rawJson, contains('"typography"'));

      final merged = tokens.mergeTokensJsonString('''
{
  "colors": {
    "primary": { "\$value": "#1d4ed8", "\$type": "color" },
    "secondary": "#0F766E",
    "neutral": "#475569",
    "background": "#F8FAFC"
  },
  "spacing": {
    "unit": "4px",
    "borderRadius": "10px",
    "xl": "32px"
  },
  "typography": {
    "fontFamily": "Plus Jakarta Sans",
    "monoFontFamily": "Fira Code",
    "body": "14px / 400"
  }
}
''');
      expect(merged.primaryHex, '#1D4ED8');
      expect(merged.colorTokens['background'], '#F8FAFC');
      expect(merged.colorTokens.containsKey('surface'), isFalse);
      expect(merged.spacingUnitPx, 4);
      expect(merged.borderRadiusPx, 10.0);
      expect(merged.spacingTokens['xl'], '32px');
      expect(merged.fontFamily, 'Plus Jakarta Sans');
      expect(merged.monoFontFamily, 'Fira Code');
      expect(merged.typographyTokens['body'], '14px / 400');

      expect(
        () => tokens.mergeTokensJsonString('{invalid json'),
        throwsFormatException,
      );
    });

    test('importe un fichier DESIGN.md au format getdesign.md et super_container_layout vers DESIGN.md + TOKENS.json', () {
      const getDesignMd = '''
---
version: alpha
name: Airbnb-design-analysis
description: Warm consumer marketplace anchored on white canvas and Rausch (#ff385c).
colors:
  primary: "#ff385c"
  ink: "#222222"
  muted: "#6a6a6a"
  canvas: "#ffffff"
typography:
  display-xl:
    fontFamily: "'Airbnb Cereal VF', Circular, sans-serif"
    fontSize: 28px
    fontWeight: 700
    lineHeight: 1.43
    letterSpacing: 0
  uppercase-tag:
    fontFamily: "'Airbnb Cereal VF', sans-serif"
    fontSize: 8px
    fontWeight: 700
    lineHeight: 1.25
    letterSpacing: 0.32px
    textTransform: uppercase
rounded:
  sm: 8px
  md: 14px
  full: 9999px
spacing:
  xs: 4px
  sm: 8px
  base: 16px
  section: 64px
---

## Overview
Marketplace photography-led avec accent unique Rausch.

## Colors
Explications palette (ne doit pas polluer uxRules).

## Layout
Max content width 1280px, grille 6 colonnes Desktop.

## Elevation
Un seul niveau d'ombre au survol + scrim noir 50%.

## Responsive Behavior
| Name | Width | Key Changes |
| Mobile | < 744px | 1 colonne |

### Touch Targets
- Primary CTAs >= 48x48px.

### Collapsing Strategy
- Reservation card bascule en barre basse sticky sur mobile.

## Known Gaps
- Mode sombre non documenté.
''';

      final imported = FrontendDesignTokensSpec.empty.importDesignMarkdown(
        getDesignMd,
      );
      expect(imported.importedSectionsCount, 5);
      expect(imported.importedTokensCount, greaterThanOrEqualTo(13));

      final t = imported.tokens;
      // TOKENS.json alimenté depuis le frontmatter YAML
      expect(t.primaryHex, '#FF385C');
      expect(t.neutralHex, '#6A6A6A');
      expect(t.colorTokens['ink'], '#222222');
      expect(t.colorTokens['canvas'], '#FFFFFF');
      expect(t.spacingUnitPx, 4);
      expect(t.spacingTokens['section'], '64px');
      expect(t.borderRadiusPx, 14.0);
      expect(t.radiusTokens['full'], '9999px');
      expect(t.fontFamily, 'Airbnb Cereal VF');
      expect(t.typographyTokens['display-xl'], '28px / 700 · lh 1.43');
      expect(
        t.typographyTokens['uppercase-tag'],
        '8px / 700 · lh 1.25 · ls 0.32px · uppercase',
      );
      expect(t.toTokensJsonMap()['rounded']?['md'], '14px');

      // DESIGN.md alimenté avec préservation des sous-titres ### sous Responsive
      expect(t.visualThemeOverview, contains('photography-led'));
      expect(t.layoutPrinciples, contains('1280px'));
      expect(t.depthAndElevation, contains('scrim noir 50%'));
      expect(t.responsiveConventions, contains('### Touch Targets'));
      expect(t.responsiveConventions, contains('### Collapsing Strategy'));
      expect(t.knownGaps, contains('Mode sombre non documenté'));
      expect(t.uxRules, isEmpty);

      // Format super_container_layout (ex. linear.md)
      const linearMd = '''
---
name: "Linear"
mode: "dark"
accent: "#5E6AD2"
canvasColor: "#08090A"
surfaceColor: "#111215"
mutedTextColor: "#8A8F98"
cardRadius: 8
surfaceSystem: "material"
fontFamily: "Inter"
---

# Linear — DESIGN.md

## 1. Visual Theme & Atmosphere
Craft logiciel nocturne ultra-minimaliste.

## 7. Do's and Don'ts
- Do : Réserver #5E6AD2 au bouton primaire.
- Don't : Pas d'ombres épaisses.
''';
      final linearImported = FrontendDesignTokensSpec.empty
          .importDesignMarkdown(linearMd);
      expect(linearImported.tokens.primaryHex, '#5E6AD2');
      expect(linearImported.tokens.themeMode, 'dark');
      expect(linearImported.tokens.borderRadiusPx, 8.0);
      expect(linearImported.tokens.colorTokens['canvas'], '#08090A');
      expect(
        linearImported.tokens.visualThemeOverview,
        contains('ultra-minimaliste'),
      );
      expect(
        linearImported.tokens.dosAndDonts,
        contains('Réserver #5E6AD2'),
      );
    });
  });

  group('FrontendMockupStore', () {
    test('déduplique les octets identiques dans domains/mockups/, convertit en VibeChatAttachment et ne supprime que si non référencé', () async {
      final tempDir = await Directory.systemTemp.createTemp('ssf_fe_mockups_');
      addTearDown(() async {
        if (await tempDir.exists()) {
          await tempDir.delete(recursive: true);
        }
      });

      final store = FrontendMockupStore(tempDir);
      final pngBytes = Uint8List.fromList(<int>[
        0x89,
        0x50,
        0x4E,
        0x47,
        0x0D,
        0x0A,
        0x1A,
        0x0A,
        0x01,
        0x02,
        0x03,
        0x04,
      ]);

      final snap1 = await store.saveFromBytes(
        bytes: pngBytes,
        label: 'Maquette Commande V1',
        fileName: 'Order Screen.png',
        mimeType: 'image/png',
        now: DateTime.utc(2026, 11, 29, 12),
      );
      final snap2 = await store.saveFromAttachment(
        VibeChatAttachment(
          name: 'Order Screen.png',
          mimeType: 'image/png',
          bytes: pngBytes,
        ),
        label: 'Maquette Commande Copie',
        now: DateTime.utc(2026, 11, 29, 13),
      );

      // Même contenu binaire et même nom de base => un seul fichier physique dédupliqué.
      expect(snap1.relativePath, startsWith('domains/mockups/order-screen-'));
      expect(snap2.relativePath, equals(snap1.relativePath));
      expect(snap2.id, isNot(equals(snap1.id)));

      final filesOnDisk = store.mockupsDirectory
          .listSync()
          .whereType<File>()
          .toList();
      expect(filesOnDisk, hasLength(1));

      // Reconversion en pièce jointe de chat IA.
      final attachment = await store.toChatAttachment(snap1);
      expect(attachment, isNotNull);
      expect(attachment!.bytes, equals(pngBytes));
      expect(attachment.mimeType, 'image/png');
      expect(attachment.name, endsWith('.png'));

      // Référencé par un autre écran d'un domaine => le fichier disque est conservé.
      final referencingDomain = FunctionalDomain(
        id: 'dom_sales',
        domainCode: 'sales',
        name: 'Ventes',
        frontendDesign: FrontendDesignSpec(
          screens: <FrontendScreenDesignSpec>[
            FrontendScreenDesignSpec(
              id: 'scr_sales_1',
              technicalName: 'SalesScreen',
              name: 'Écran Ventes',
              mockups: <FrontendMockupSnapshot>[snap2],
            ),
          ],
        ),
      );
      final catalogWithRef = DomainCatalog(
        domains: <FunctionalDomain>[referencingDomain],
      );
      await store.deleteSnapshotFileIfUnreferenced(snap1, catalogWithRef);
      expect(await store.resolveFile(snap1).exists(), isTrue);

      // Plus aucun domaine / composant / écran ne référence ce relativePath => supprimé.
      final catalogWithoutRef = DomainCatalog(
        domains: <FunctionalDomain>[
          referencingDomain.copyWith(clearFrontendDesign: true),
        ],
      );
      await store.deleteSnapshotFileIfUnreferenced(snap1, catalogWithoutRef);
      expect(await store.resolveFile(snap1).exists(), isFalse);
      expect(await store.toChatAttachment(snap1), isNull);
    });
  });

  group('FrontendDesignPromoter.promoteFromProject', () {
    SpecForgeProject buildInitialUxProject() {
      final orderObject = BusinessObjectSpec(
        id: 'obj_order',
        name: 'Commande client',
        technicalName: 'CustomerOrder',
        attributes: <BusinessAttribute>[
          BusinessAttribute(
            id: 'attr_id',
            name: 'id',
            type: BusinessAttributeType.uuid,
            required: true,
          ),
          BusinessAttribute(
            id: 'attr_email',
            name: 'customerEmail',
            type: BusinessAttributeType.valueObject,
            valueObjectId: 'EmailAddress',
            required: true,
            constraints: 'Format courriel RFC 5322 valide',
          ),
          BusinessAttribute(
            id: 'attr_quantity',
            name: 'itemQuantity',
            type: BusinessAttributeType.integer,
            required: true,
          ),
        ],
      );

      final ruleEmail = BusinessRuleSpec(
        id: 'rule_1',
        code: 'RG-001',
        title: 'Courriel client vérifié',
        targetObjectIds: const <String>['obj_order'],
        targetAttributes: const <String>['CustomerOrder.customerEmail'],
        errorMessage: 'Adresse courriel professionnelle requise.',
      );
      final ruleQty = BusinessRuleSpec(
        id: 'rule_2',
        code: 'RG-002',
        title: 'Quantité minimale commandable',
        targetObjectIds: const <String>['obj_order'],
        targetAttributes: const <String>['itemQuantity'],
        errorMessage: 'La quantité doit être supérieure ou égale à 1.',
      );

      final uxSpec = UxForgeSpec(
        navigation: UxNavigationSpec(
          visualTheme: const UxVisualThemeSeed(
            accentHex: '#0d9488',
            themeMode: 'dark',
            surfaceSystem: 'liquid_glass',
            fontFamily: 'Plus Jakarta Sans',
            density: UxDensityProfile.comfortable,
            cardRadius: 16.0,
            uxVoiceGuidelines: 'Micro-copie directe orientée action.',
          ),
          routes: <UxRouteNode>[
            UxRouteNode(
              id: 'route_order_form',
              path: 'orders/new/',
              title: 'Nouvelle commande',
              pageType: EditorPageType.standard,
            ),
          ],
        ),
        screens: <UxScreenSpec>[
          UxScreenSpec(
            id: 'ux_scr_order_new',
            code: 'SCR-010',
            name: 'Saisie nouvelle commande',
            routeId: 'route_order_form',
            pattern: UxScreenPattern.form,
            primaryObjectId: 'obj_order',
            zones: <UxScreenZoneSpec>[
              UxScreenZoneSpec(
                zone: UxLayoutZoneName.north,
                slots: <UxZoneWidgetSlot>[
                  UxZoneWidgetSlot(
                    id: 'slot_order_banner',
                    title: 'Rappel plafond client',
                    kind: UxWidgetKind.statusBanner,
                    businessObjectId: 'obj_order',
                    summary: 'Affiche l’encours disponible',
                  ),
                ],
              ),
              UxScreenZoneSpec(
                zone: UxLayoutZoneName.center,
                scrollable: true,
                slots: <UxZoneWidgetSlot>[
                  UxZoneWidgetSlot(
                    id: 'slot_order_form',
                    title: 'Informations de commande',
                    kind: UxWidgetKind.formSection,
                    businessObjectId: 'obj_order',
                    summary: 'Champs principaux de saisie',
                  ),
                ],
              ),
            ],
            actions: <UxScreenAction>[
              UxScreenAction(
                id: 'act_submit',
                label: 'Valider la commande',
                hierarchy: UxActionHierarchy.primary,
                businessRuleIds: const <String>['RG-001', 'RG-002'],
              ),
            ],
            states: UxScreenStatesSpec(
              loadingPattern: 'shimmer',
              emptyStateTitle: 'Aucun brouillon actif',
              emptyStateCta: 'Initialiser une commande',
              errorHandling: 'Bannière non bloquante avec action Réessayer',
            ),
          ),
        ],
      );

      return SpecForgeProject.fromIdea(
        id: 'proj_orders',
        name: 'Portail Commandes',
        idea: 'Prise de commande B2B rapide.',
      ).copyWith(
        businessObjects: <BusinessObjectSpec>[orderObject],
        businessRules: <BusinessRuleSpec>[ruleEmail, ruleQty],
        uxSpec: uxSpec,
      );
    }

    test('promeut UxVisualThemeSeed et UxScreenSpec vers FrontendDesignSpec ciblé sur targetApplicationId', () {
      final project = buildInitialUxProject();

      final result = FrontendDesignPromoter.promoteFromProject(
        project: project,
        targetApplicationId: 'svc_web_b2b',
      );

      expect(result.tokensUpdated, isTrue);
      expect(result.addedScreensCount, 1);
      expect(result.mergedScreensCount, 0);

      final spec = result.updatedSpec;
      expect(spec.tokens.primaryHex, '#0D9488');
      expect(spec.tokens.themeMode, 'dark');
      expect(spec.tokens.surfaceStyle, 'liquidGlass');
      expect(spec.tokens.fontFamily, 'Plus Jakarta Sans');
      expect(spec.tokens.density, UxDensityProfile.comfortable);
      expect(spec.tokens.borderRadiusPx, 16.0);
      expect(
        spec.tokens.conventions,
        contains('Micro-copie directe orientée action.'),
      );

      expect(spec.screens, hasLength(1));
      final screen = spec.screens.single;
      expect(screen.applicationId, 'svc_web_b2b');
      expect(screen.sourceUxScreenId, 'ux_scr_order_new');
      expect(screen.code, 'SCR-010');
      expect(screen.routePath, '/orders/new');
      expect(screen.pattern, UxScreenPattern.form);
      expect(screen.statusOf(ContractStage.design), ContractStatus.inProgress);

      // Zones -> slots avec résolution du contrat lié.
      expect(screen.slots, hasLength(2));
      expect(screen.slots[0].id, 'slot_order_banner');
      expect(screen.slots[0].zone, UxLayoutZoneName.north);
      expect(screen.slots[0].boundContractName, 'CustomerOrder');
      expect(screen.slots[1].id, 'slot_order_form');
      expect(screen.slots[1].zone, UxLayoutZoneName.center);

      // Section de formulaire -> formFields typés sans l'ID UUID technique, liés aux RG-xxx et VO.
      expect(
        screen.formFields.map((f) => f.name).toList(),
        equals(<String>['customerEmail', 'itemQuantity']),
      );
      final emailField = screen.formFields.firstWhere(
        (f) => f.name == 'customerEmail',
      );
      expect(emailField.required, isTrue);
      expect(emailField.linkedRuleCode, 'RG-001');
      expect(emailField.linkedValueObjectName, 'EmailAddress');
      expect(emailField.validationRule, 'Format courriel RFC 5322 valide');

      final qtyField = screen.formFields.firstWhere(
        (f) => f.name == 'itemQuantity',
      );
      expect(qtyField.controlType, 'number');
      expect(qtyField.required, isTrue);
      expect(qtyField.linkedRuleCode, 'RG-002');
      expect(
        qtyField.validationRule,
        'La quantité doit être supérieure ou égale à 1.',
      );

      // États UX transitoires promus.
      expect(screen.loadingState, 'shimmer');
      expect(
        screen.emptyState,
        'Aucun brouillon actif — Initialiser une commande',
      );
      expect(screen.errorState, 'Bannière non bloquante avec action Réessayer');
    });

    test('re-promotion non destructive en fusion 3-voies préservant les enrichissements Design existants', () {
      final initialProject = buildInitialUxProject();
      final firstPromotion = FrontendDesignPromoter.promoteFromProject(
        project: initialProject,
        targetApplicationId: 'svc_web_b2b',
      );

      final initialScreen = firstPromotion.updatedSpec.screens.single;
      final figmaRef = FigmaNodeReference.fromUrl(
        'https://www.figma.com/design/OrderFigmaKey/B2B?node-id=50-12',
        frameName: 'Orders / New Form',
        status: FigmaSyncStatus.readyForDev,
      );
      const mockup = FrontendMockupSnapshot(
        id: 'mockup_order_form',
        label: 'Capture validée',
        relativePath: 'domains/mockups/order-form-1234.png',
      );

      // Enrichissements réalisés dans l'atelier Design Frontend.
      final enrichedSlots = <FrontendScreenSlotSpec>[
        initialScreen.slots[0].copyWith(
          componentId: 'comp_credit_banner',
          testKey: 'order_credit_banner_slot',
        ),
        initialScreen.slots[1].copyWith(
          componentId: 'comp_order_main_form',
          testKey: 'order_main_form_slot',
        ),
        const FrontendScreenSlotSpec(
          id: 'slot_design_only_help',
          zone: UxLayoutZoneName.east,
          title: 'Aide contextuelle raccourcis clavier',
          testKey: 'order_shortcuts_help_panel',
        ),
      ];
      final enrichedFields = <FrontendFormFieldSpec>[
        initialScreen.formFields[0],
        initialScreen.formFields[1].copyWith(
          linkedValueObjectName: 'PositiveQuantity',
        ),
      ];

      final otherAppScreen = FrontendScreenDesignSpec(
        id: 'scr_mobile_only',
        code: 'SCR-010',
        technicalName: 'MobileOrderScanPage',
        name: 'Scan mobile commande',
        routePath: '/scan',
        applicationId: 'svc_mobile_app',
      );

      final enrichedFrontendSpec = firstPromotion.updatedSpec.copyWith(
        screens: <FrontendScreenDesignSpec>[
          initialScreen.copyWith(
            states: const <ContractStage, ContractStatus>{
              ContractStage.design: ContractStatus.done,
              ContractStage.validation: ContractStatus.done,
            },
            slots: enrichedSlots,
            formFields: enrichedFields,
            responsiveNotes: '2 colonnes au-delà de 1280px.',
            figmaRef: figmaRef,
            mockups: const <FrontendMockupSnapshot>[mockup],
          ),
          otherAppScreen,
        ],
      );

      // Évolution côté Spec UX : ajout d'un attribut métier + d'un nouvel écran UX.
      final baseObject = initialProject.businessObjects.single;
      final updatedObject = baseObject.copyWith(
        attributes: <BusinessAttribute>[
          ...baseObject.attributes,
          BusinessAttribute(
            id: 'attr_delivery_date',
            name: 'requestedDeliveryDate',
            type: BusinessAttributeType.date,
            required: false,
          ),
        ],
      );
      final ruleDelivery = BusinessRuleSpec(
        id: 'rule_3',
        code: 'RG-003',
        title: 'Date de livraison ouvrée',
        targetObjectIds: const <String>['obj_order'],
        targetAttributes: const <String>['requestedDeliveryDate'],
        errorMessage: 'Livraison uniquement du lundi au vendredi.',
      );

      final trackingRoute = UxRouteNode(
        id: 'route_order_tracking',
        path: '/orders/tracking',
        title: 'Suivi des expéditions',
      );
      final trackingUxScreen = UxScreenSpec(
        id: 'ux_scr_order_tracking',
        code: 'SCR-011',
        name: 'Suivi des expéditions',
        routeId: 'route_order_tracking',
        pattern: UxScreenPattern.tableExplorer,
        zones: UxScreenSpec.defaultZonesForPattern(
          UxScreenPattern.tableExplorer,
        ),
      );

      final evolvedProject = initialProject.copyWith(
        businessObjects: <BusinessObjectSpec>[updatedObject],
        businessRules: <BusinessRuleSpec>[
          ...initialProject.businessRules,
          ruleDelivery,
        ],
        uxSpec: initialProject.uxSpec.copyWith(
          navigation: initialProject.uxSpec.navigation.copyWith(
            routes: <UxRouteNode>[
              ...initialProject.uxSpec.navigation.routes,
              trackingRoute,
            ],
          ),
          screens: <UxScreenSpec>[
            initialProject.uxSpec.screens.single,
            trackingUxScreen,
          ],
        ),
      );

      final secondPromotion = FrontendDesignPromoter.promoteFromProject(
        project: evolvedProject,
        current: enrichedFrontendSpec,
        targetApplicationId: 'svc_web_b2b',
      );

      expect(secondPromotion.mergedScreensCount, 1);
      expect(secondPromotion.addedScreensCount, 1);
      expect(secondPromotion.updatedSpec.screens, hasLength(3));

      final mergedScreen = secondPromotion.updatedSpec.screens.firstWhere(
        (s) => s.id == initialScreen.id,
      );
      // Tous les enrichissements Design sont intégralement préservés.
      expect(mergedScreen.figmaRef, equals(figmaRef));
      expect(
        mergedScreen.mockups,
        equals(const <FrontendMockupSnapshot>[mockup]),
      );
      expect(
        mergedScreen.statusOf(ContractStage.validation),
        ContractStatus.done,
      );
      expect(mergedScreen.responsiveNotes, '2 colonnes au-delà de 1280px.');

      final bannerSlot = mergedScreen.slots.firstWhere(
        (s) => s.id == 'slot_order_banner',
      );
      expect(bannerSlot.componentId, 'comp_credit_banner');
      expect(bannerSlot.testKey, 'order_credit_banner_slot');

      final customEastSlot = mergedScreen.slots.firstWhere(
        (s) => s.id == 'slot_design_only_help',
      );
      expect(customEastSlot.testKey, 'order_shortcuts_help_panel');

      final mergedQtyField = mergedScreen.formFields.firstWhere(
        (f) => f.name == 'itemQuantity',
      );
      expect(mergedQtyField.linkedValueObjectName, 'PositiveQuantity');

      // Le nouveau champ UX a bien été fusionné avec sa règle RG-003.
      final addedDeliveryField = mergedScreen.formFields.firstWhere(
        (f) => f.name == 'requestedDeliveryDate',
      );
      expect(addedDeliveryField.controlType, 'date');
      expect(addedDeliveryField.linkedRuleCode, 'RG-003');

      // Le nouvel écran UX a été importé sous la portée svc_web_b2b et l'écran mobile reste intact.
      final addedTrackingScreen = secondPromotion.updatedSpec.screens
          .firstWhere((s) => s.sourceUxScreenId == 'ux_scr_order_tracking');
      expect(addedTrackingScreen.applicationId, 'svc_web_b2b');
      expect(addedTrackingScreen.routePath, '/orders/tracking');

      expect(
        secondPromotion.updatedSpec.screens.any(
          (s) =>
              s.id == 'scr_mobile_only' && s.applicationId == 'svc_mobile_app',
        ),
        isTrue,
      );
    });
  });
}

/// Agent IA spécialisé pour la conception Frontend d'un domaine fonctionnel :
/// tokens du Design System, catalogue de composants UI atomiques, écrans,
/// formulaires, accessibilité WCAG, références Figma MCP et analyse visuelle
/// de maquettes ([FrontendDesignAiAgent]).
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart';

import '../models/architecture_decision_record.dart';
import '../models/business_object_model_preferences.dart';
import '../models/business_object_spec.dart';
import '../models/company_glossary.dart';
import '../models/contract_stage.dart';
import '../models/domain_catalog.dart';
import '../models/frontend_design_spec.dart';
import '../models/frontend_screen_api_call_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_stage_chat.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../services/spec_storage_slug.dart';
import 'spec_app_tools.dart';
import 'spec_prompt_builder.dart';

final RegExp _semVerPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
);
final RegExp _strictPascalAsciiPattern = RegExp(r'^[A-Z][A-Za-z0-9]*$');
final RegExp _camelAsciiPattern = RegExp(r'^[a-z][A-Za-z0-9]*$');

/// Sous-atelier actif dans l'espace de conception Frontend d'un domaine.
enum FrontendDesignWorkspaceMode {
  /// Atelier dédié aux tokens du Design System et aux composants UI réutilisables.
  designSystem('Design System & Composants UI'),

  /// Atelier dédié à l'architecture des écrans, vues, slots et formulaires.
  screensAndForms('Écrans, Vues & Formulaires'),

  /// Atelier dédié aux shells/layouts, routes typées, guards, deep links et erreurs.
  navigationAndGuards('Navigation, Shell & Guards');

  /// Construit un mode d'atelier Frontend.
  const FrontendDesignWorkspaceMode(this.label);

  /// Libellé lisible en français affiché dans l'interface et les prompts.
  final String label;
}

/// Résultat immuable d'application d'un patch IA sur un [FrontendDesignSpec].
@immutable
class FrontendDesignPatchResult {
  /// Construit un résultat immuable d'application de patch Frontend.
  const FrontendDesignPatchResult({
    required this.updatedSpec,
    required this.summary,
    required this.tokensUpdated,
    required this.upsertedComponentsCount,
    required this.removedComponentsCount,
    required this.upsertedScreensCount,
    required this.removedScreensCount,
    this.upsertedShellsCount = 0,
    this.removedShellsCount = 0,
    this.upsertedRoutesCount = 0,
    this.removedRoutesCount = 0,
    this.upsertedGuardsCount = 0,
    this.removedGuardsCount = 0,
    this.upsertedDeepLinksCount = 0,
    this.removedDeepLinksCount = 0,
    this.errorPolicyUpdated = false,
  });

  /// Spécification Frontend résultante validée après fusion déterministe.
  final FrontendDesignSpec updatedSpec;

  /// Synthèse lisible en français des modifications appliquées.
  final String summary;

  /// Indique si les tokens du Design System ont été modifiés.
  final bool tokensUpdated;

  /// Nombre de composants UI créés ou mis à jour.
  final int upsertedComponentsCount;

  /// Nombre de composants UI supprimés.
  final int removedComponentsCount;

  /// Nombre d'écrans Frontend créés ou mis à jour.
  final int upsertedScreensCount;

  /// Nombre d'écrans Frontend supprimés.
  final int removedScreensCount;

  /// Nombre de shells créés ou mis à jour.
  final int upsertedShellsCount;

  /// Nombre de shells supprimés.
  final int removedShellsCount;

  /// Nombre de routes créées ou mises à jour.
  final int upsertedRoutesCount;

  /// Nombre de routes supprimées.
  final int removedRoutesCount;

  /// Nombre de guards créés ou mis à jour.
  final int upsertedGuardsCount;

  /// Nombre de guards supprimés.
  final int removedGuardsCount;

  /// Nombre de deep links créés ou mis à jour.
  final int upsertedDeepLinksCount;

  /// Nombre de deep links supprimés.
  final int removedDeepLinksCount;

  /// Indique si la politique d'erreurs de navigation a été modifiée.
  final bool errorPolicyUpdated;

  /// Indique si au moins une modification a été appliquée sur la spécification.
  bool get hasChanges =>
      tokensUpdated ||
      upsertedComponentsCount > 0 ||
      removedComponentsCount > 0 ||
      upsertedScreensCount > 0 ||
      removedScreensCount > 0 ||
      upsertedShellsCount > 0 ||
      removedShellsCount > 0 ||
      upsertedRoutesCount > 0 ||
      removedRoutesCount > 0 ||
      upsertedGuardsCount > 0 ||
      removedGuardsCount > 0 ||
      upsertedDeepLinksCount > 0 ||
      removedDeepLinksCount > 0 ||
      errorPolicyUpdated;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendDesignPatchResult &&
          other.updatedSpec == updatedSpec &&
          other.summary == summary &&
          other.tokensUpdated == tokensUpdated &&
          other.upsertedComponentsCount == upsertedComponentsCount &&
          other.removedComponentsCount == removedComponentsCount &&
          other.upsertedScreensCount == upsertedScreensCount &&
          other.removedScreensCount == removedScreensCount &&
          other.upsertedShellsCount == upsertedShellsCount &&
          other.removedShellsCount == removedShellsCount &&
          other.upsertedRoutesCount == upsertedRoutesCount &&
          other.removedRoutesCount == removedRoutesCount &&
          other.upsertedGuardsCount == upsertedGuardsCount &&
          other.removedGuardsCount == removedGuardsCount &&
          other.upsertedDeepLinksCount == upsertedDeepLinksCount &&
          other.removedDeepLinksCount == removedDeepLinksCount &&
          other.errorPolicyUpdated == errorPolicyUpdated;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    updatedSpec,
    summary,
    tokensUpdated,
    upsertedComponentsCount,
    removedComponentsCount,
    upsertedScreensCount,
    removedScreensCount,
    upsertedShellsCount,
    removedShellsCount,
    upsertedRoutesCount,
    removedRoutesCount,
    upsertedGuardsCount,
    removedGuardsCount,
    upsertedDeepLinksCount,
    removedDeepLinksCount,
    errorPolicyUpdated,
  ]);
}

/// Orchestre les instructions système, la construction du prompt contextuel et
/// la fusion défensive des patches JSON pour la conception Frontend d'un domaine.
abstract final class FrontendDesignAiAgent {
  /// Outils d'inspection en lecture seule du projet Spec actif.
  /// Outils workspace toujours disponibles (même sans projet Spec actif).
  static const Set<String> workspaceToolNames = <String>{
    ...SpecForgeToolRegistry.systemsCapabilitiesToolNames,
    ...SpecForgeToolRegistry.contextMapReadToolNames,
    ...SpecForgeToolRegistry.appBrowseReadToolNames,
    'list_design_domain_models',
    'inspect_adr',
  };

  /// Outils d'inspection en lecture seule du projet Spec actif et du catalogue Design.
  static const Set<String> toolNames = <String>{
    ...workspaceToolNames,
    'get_lexicon_and_synonyms',
    'get_requirements_summary',
    'inspect_business_object',
    'get_business_rules',
    'get_event_storming',
    'get_debug_entries',
    'get_ux_overview',
    'inspect_ux_screen',
  };

  /// Retourne l'instruction système de l'Architecte Frontend Clean Architecture adaptée à [mode].
  static String systemInstructionFor(FrontendDesignWorkspaceMode mode) {
    final modeDirective = switch (mode) {
      FrontendDesignWorkspaceMode.designSystem =>
        'ATELIER ACTIF : **Design System & Composants UI** (étape 3 Frontend, après **Écrans, Vues & Formulaires** et **Navigation, Shell & Guards**).\n'
            'Appuie-toi systématiquement sur les `screens` (zones, slots, champs de formulaire, 4 états UI, responsive) '
            'et sur la `navigation` (shells responsives, routes, guards, deep links, pages d’erreurs) déjà conçus dans le domaine '
            'pour déduire, mutualiser et aligner le catalogue `upsertComponents` selon l’Atomic Design '
            '(`atom`, `molecule`, `organism`, `template`), leurs `props` typées, '
            '`variants`, `emittedEvents`, `testKeyPattern` et `accessibilityNotes`, '
            'ainsi que les 3 piliers du Design System '
            '(1. `DESIGN.md` : identité visuelle & atmosphère `visualThemeOverview`, '
            'règles UX `uxRules`, règles d’accessibilité `accessibilityRules`, '
            'conventions responsive `responsiveConventions` [breakpoints, stratégie de repli, cibles tactiles], '
            'principes de mise en page & grille `layoutPrinciples`, '
            'profondeur & élévation `depthAndElevation`, états d’interaction & motion `interactionStatesAndMotion`, '
            'Do’s & Don’ts `dosAndDonts`, ton éditorial & micro-copie `voiceAndMicrocopy`, '
            'limites connues `knownGaps` ; '
            '2. `TOKENS.json` : couleurs `primaryHex`/`secondaryHex`/`neutralHex`/`colorTokens`, '
            'espacements `spacingUnitPx`/`borderRadiusPx`/`spacingTokens`/`radiusTokens`, '
            'typographie `fontFamily`/`monoFontFamily`/`typographyTokens` ; '
            '3. `Figma` : source visuelle officielle `figmaLibrary` / `figmaLibraryUrl`). '
            'Lorsque tu crées ou refactorises des composants issus des écrans, tu peux aussi rattacher leurs `componentId` dans `upsertScreens` si pertinent.',
      FrontendDesignWorkspaceMode.screensAndForms =>
        'ATELIER ACTIF : **Écrans, Vues & Formulaires**.\n'
            'Concentre-toi prioritairement sur la structuration technique des écrans '
            '(`upsertScreens` : `routePath`, `pattern`, `slots` par zones cardinales '
            '`north`/`west`/`center`/`east`/`south` reliés aux composants UI et aux '
            'contrats DTO/ReadModel/BFF, `formFields` avec validations client liées aux '
            '`ValueObjectSpec` et règles `RG-xxx`, les 4 états UI `loading`/`empty`/`error`/`data`, '
            '`responsiveNotes`, clés de test et références Figma). '
            'Tu peux aussi enrichir `tokens` ou extraire des composants réutilisables '
            'dans `upsertComponents` lorsqu’un écran fait émerger une brique mutualisable.',
      FrontendDesignWorkspaceMode.navigationAndGuards =>
        'ATELIER ACTIF : **Navigation, Shell & Guards**.\n'
            'Concentre-toi prioritairement sur la spécification **agnostique Web/Mobile** de la '
            'navigation (`upsertShells`, `upsertRoutes`, `upsertGuards`, `upsertDeepLinks`, `errorPolicy`) : '
            'shells/layouts responsives (Desktop/Tablette/Mobile, persistance d’état, slots persistants), '
            'arborescence des routes typées reliées aux écrans existants (`linkedScreenId`), '
            'paramètres typés `path` (`:id`) et `query` (`?page=`) validés via `ValueObjectSpec` et politiques '
            'de paramètre invalide, pipeline ordonné de guards réactifs (authentification, `guestOnly`, RBAC lié aux `RG-xxx`, '
            'feature flags, `unsavedChanges`), protection anti-open-redirect (`enforceInternalRelativeRedirect: true`), '
            'deep links avec reprise post-login et politique d’erreurs système (`404`, `403`, `401`, `500`). '
            'Ne couple jamais la spécification à un framework particulier (pas de champs propriétaires SSR/SEO ou transitions natives).',
    };

    return '''
Tu es l’« Architecte Frontend Clean Architecture & Design System » de SuperSpecForge.
$modeDirective

SÉPARATION STRICTE SPEC UX (QUOI FONCTIONNEL) VS DESIGN FRONTEND (COMMENT TECHNIQUE) :
1. **Spec UX = le QUOI fonctionnel** : parcours utilisateurs, intentions métier, arborescence de navigation et besoins d’information par écran (ne redéfinis pas les règles métier elles-mêmes).
2. **Design Frontend = le COMMENT technique d’interface** :
   - **Atomic Design (`atomicLevel`)** : découpe l’UI en composants réutilisables (`atom`, `molecule`, `organism`, `template`) dotés de `props` fortement typées (`name`, `type`, `required`, `defaultValue`, `description`), de `variants` explicites et d’`emittedEvents` typés (callbacks / intentions UI découplées de l’infrastructure).
   - **Formulaires & Validations côté client (`formFields`)** : chaque champ précise `controlType`, `required`, `validationRule` (format, bornes, masque, message d’erreur immédiat) et assure la traçabilité stricte vers le `ValueObjectSpec` garantissant l’invariant (`linkedValueObjectName`) ainsi que la règle de gestion métier (`linkedRuleCode`, ex. `RG-004`).
   - **Couverture systématique des 4 états UI (`loading` / `empty` / `error` / `data`)** :
     * `data` : agencement nominal des `slots` (`zone`, `componentId`, `boundContractName`) alimentés par les DTO / ReadModels / contrats BFF du domaine.
     * `loading` (`loadingState`) : squelettes (`skeleton`), shimmer ou indicateurs progressifs non bloquants évitant tout saut de mise en page (CLS).
     * `empty` (`emptyState`) : illustration sobre, explication claire et CTA d’amorçage pertinent.
     * `error` (`errorState`) : message compréhensible, préservation des saisies en cours et action de réessai (`retry`) ou repli dégradé.
   - **Testabilité automatisée** : renseigne systématiquement des clés stables et prédictibles (`testKeyPattern` sur les composants, ex. `order_card_{id}`, et `testKey` sur les slots d’écrans, ex. `orders_master_table`) pour fiabiliser les tests Widget / E2E.
   - **Accessibilité WCAG (`AA` ou `AAA`)** : documente dans `accessibilityNotes` et `conventions` la navigation clavier complète, l’ordre et la visibilité du focus, les rôles/labels ARIA ou Semantics, les cibles tactiles minimales et le respect des ratios de contraste.
   - **Références Figma MCP** : relie la bibliothèque Design System (`tokens.figmaLibrary` / `figmaLibraryUrl`), les composants maîtres et les frames d’écrans (`figmaRef` avec `url`, `fileKey`, `nodeId` normalisé `12:34`, `frameName`, `status`, ou `figmaUrl`) afin que les agents Build puissent interroger le serveur MCP Figma avec précision.

ANALYSE VISUELLE MULTIMODALE DES MAQUETTES & WIREFRAMES JOINTS :
- Lorsque des **images de maquettes, captures d’écran ou wireframes** sont jointes au message utilisateur, tu DOIS analyser visuellement en détail :
  1. Les **couleurs dominantes** (primaire de marque `primaryHex`, accent secondaire `secondaryHex`, neutres de surface/texte `neutralHex` au format `#RRGGBB` et luminosité `light`/`dark`/`system`, style de surface `material`/`liquidGlass`/`neumorphism`).
  2. La **typographie** (police d’interface `fontFamily`, police tabulaire/code `monoFontFamily`, hiérarchie visuelle).
  3. Les **espacements, rayons et densité** (`spacingUnitPx` sur grille 4/8px, `borderRadiusPx`, `density` : `compact` / `comfortable` / `spacious`).
  4. Le **découpage spatial par zones** (`north` barre supérieure/KPIs, `west` navigation ou filtres, `center` contenu maître/formulaire, `east` panneau d’inspection/détail, `south` barre d’actions/statut).
  5. Les **composants UI réutilisables** et **champs de saisie de formulaires** visibles à l’écran.
- Traduis directement ces observations visuelles en mises à jour structurées dans `"specPatch"` (`tokens`, `upsertComponents` et/ou `upsertScreens`) !

CONVENTIONS IMPÉRATIVES DE SORTIE JSON :
- Tous les identifiants `technicalName` DOIVENT être en `PascalCase` ASCII strict (lettres A-Z/a-z et chiffres uniquement, commençant par une majuscule, sans accent, espace ni tiret, ex. `OrderStatusBadge`, `InvoiceDetailScreen`).
- Toutes les explications et textes métier (`message`, `askUser`, `name`, `description`, `conventions`, états UI, notes) DOIVENT être rédigés en **français**.
- Renvoie UNIQUEMENT un objet JSON valide (aucune balise Markdown ```json, aucun texte avant ou après) avec la clé `"message"` EN PREMIER :
{
  "message": "Synthèse architecturale claire en français des choix Design System, composants et/ou écrans",
  "askUser": {
    "questions": [
      {
        "id": "identifiant_snake_case",
        "title": "Question de cadrage Frontend ?",
        "description": "Contexte court (optionnel)",
        "type": "single|multi|boolean|text",
        "options": ["Option A", "Option B"],
        "default": "Option A",
        "allowOther": true
      }
    ]
  } | null,
  "specPatch": { ... } | null
}
- Si des arbitrages bloquants manquent, renseigne `"askUser"` (toujours avec une valeur `"default"` pertinente par question) et mets `"specPatch": null` (ou ne patche que ce qui est certain).
- Dès que l’intention ou la maquette suffit à agir, mets `"askUser": null` et produis le `"specPatch"` complet.
''';
  }

  /// Retourne le guide statique décrivant le schéma `"specPatch"` et les outils disponibles pour [mode].
  static String staticGuideFor(FrontendDesignWorkspaceMode mode) {
    final focusHint = switch (mode) {
      FrontendDesignWorkspaceMode.designSystem =>
        'Priorité courante : déduire et enrichir `upsertComponents` (atomes, molécules, organismes, templates) et `tokens` (`DESIGN.md`, `TOKENS.json`, Figma) à partir des `screens` et de la `navigation` (shells, routes, guards) déjà définis dans le domaine, puis relier si utile leurs `componentId` dans `upsertScreens`.',
      FrontendDesignWorkspaceMode.screensAndForms =>
        'Priorité courante : enrichir `upsertScreens` (et `upsertComponents` / `tokens` si des briques réutilisables émergent).',
      FrontendDesignWorkspaceMode.navigationAndGuards =>
        'Priorité courante : enrichir `upsertShells`, `upsertRoutes`, `upsertGuards`, `upsertDeepLinks` et `errorPolicy` en les reliant aux écrans et règles métier existants.',
    };
    return '$_patchSchemaGuide\n$_navigationPatchSchemaGuide\nNote d’atelier : $focusHint\n\n---\n\n'
        '${SpecForgeToolRegistry.toolsGuide(toolNames: toolNames)}';
  }

  static const String _navigationPatchSchemaGuide = r'''
EXTENSION "specPatch" — NAVIGATION, SHELL & GUARDS (AGNOSTIQUE WEB/MOBILE) :
{
  "upsertShells": [
    {
      "id": "shell_main (optionnel — conserver lors d'une mise à jour)",
      "technicalName": "MainAppShell",
      "name": "Shell applicatif principal",
      "applicationId": "id_service_front_optionnel (ou 'shared')",
      "desktopPattern": "navigationRail|topBar|sidebar|tabs|minimal",
      "tabletPattern": "navigationRail|topBar|sidebar|tabs|minimal",
      "mobilePattern": "navigationRail|topBar|sidebar|tabs|minimal",
      "persistenceMode": "indexedStack|keepAlive|recreate",
      "hasAppBar": true,
      "hasBreadcrumbs": true,
      "hasGlobalSearch": true,
      "hasOfflineBanner": true,
      "homeRouteId": "id_ou_technicalName_route_accueil",
      "postLoginRouteId": "id_ou_technicalName_route_post_login",
      "linkedComponentIds": ["AppTopBar"],
      "notes": "Préserve l'état des onglets principaux."
    }
  ],
  "removeShellIds": ["id_shell_a_supprimer"],
  "upsertRoutes": [
    {
      "id": "route_order_detail (optionnel)",
      "technicalName": "OrderDetailRoute",
      "routeName": "orders.detail",
      "name": "Détail d'une commande",
      "path": "/orders/:orderId",
      "applicationId": "id_service_front_optionnel (ou 'shared')",
      "linkedScreenId": "id_ou_technicalName_ecran",
      "shellId": "id_ou_technicalName_shell",
      "parentRouteId": "id_ou_technicalName_route_parente",
      "presentation": "page|shellBranch|dialog|bottomSheet|sideSheet|drawer",
      "showInPrimaryNav": false,
      "navOrder": 10,
      "iconName": "receipt_long_outlined",
      "badgeSource": "",
      "isPublic": false,
      "guardIds": ["AuthGuard", "OrdersReadRbacGuard"],
      "params": [
        {
          "name": "orderId",
          "location": "path|query",
          "type": "UUID",
          "required": true,
          "defaultValue": "",
          "linkedValueObjectName": "OrderId",
          "validationRule": "UUID v4 valide",
          "invalidPolicy": "notFound404|redirectParent|fallbackDefault"
        }
      ],
      "version": "0.1.0",
      "notes": ""
    }
  ],
  "removeRouteIds": ["id_route_a_supprimer"],
  "upsertGuards": [
    {
      "id": "guard_auth (optionnel)",
      "technicalName": "AuthGuard",
      "name": "Authentification requise",
      "kind": "authentication|guestOnly|rbacPermission|featureFlag|unsavedChanges|precondition",
      "applicationId": "id_service_front_optionnel (ou 'shared')",
      "priority": 10,
      "reactiveStateSource": "authSessionState",
      "requiredRolesOrPermissions": [],
      "linkedRuleCodes": ["RG-001"],
      "failureAction": "redirect|forbidden403|notFound404|confirmDialog|block",
      "redirectRouteId": "id_ou_technicalName_route_login",
      "preserveRedirectParam": true,
      "redirectParamName": "redirect",
      "enforceInternalRelativeRedirect": true,
      "version": "0.1.0",
      "description": "Redirige vers la connexion si session absente ou expirée."
    }
  ],
  "removeGuardIds": ["id_guard_a_supprimer"],
  "upsertDeepLinks": [
    {
      "id": "dl_order_detail (optionnel)",
      "name": "Lien direct commande",
      "uriPattern": "https://app.example.com/orders/:orderId",
      "applicationId": "id_service_front_optionnel (ou 'shared')",
      "targetRouteId": "OrderDetailRoute",
      "paramMapping": {"orderId": "orderId"},
      "unauthenticatedPolicy": "preserveAndRedirectLogin|redirectHome|publicDirect|fallbackError",
      "fallbackUrl": "/orders",
      "notes": ""
    }
  ],
  "removeDeepLinkIds": ["id_deep_link_a_supprimer"],
  "errorPolicy": {
    "notFoundRouteId": "NotFoundRoute",
    "forbiddenRouteId": "ForbiddenRoute",
    "unauthorizedRedirectRouteId": "LoginRoute",
    "errorFallbackMessage": "Une erreur inattendue est survenue.",
    "allowRetryAction": true
  }
}
''';

  static const String _patchSchemaGuide = r'''
SCHÉMA "specPatch" POUR LA CONCEPTION FRONTEND :
{
  "tokens": {
    "visualThemeOverview": "Esthétique sobre, canevas clair, accent unique réservé au CTA primaire et langage de formes doux.",
    "uxRules": "Un seul CTA primaire par écran ; états vides actionnables ; confirmations avant action destructrice.",
    "accessibilityRules": "Conformité WCAG 2.2 AA, contraste >= 4.5:1, focus clavier visible 2px, labels Semantics/ARIA explicites.",
    "responsiveConventions": "Mobile < 768px (1 colonne, barre basse sticky) ; Tablette 768-1199px (tiroir) ; Desktop >= 1200px (Master-Detail) ; cibles tactiles >= 48x48px.",
    "layoutPrinciples": "Max-width 1280px, grille 8px, padding carte >= spacing interne, densité compacte Desktop.",
    "depthAndElevation": "Surfaces plates avec filets 1px ; 1 seul niveau d'ombre réservé aux cartes flottantes/dropdowns ; scrim 50% pour modales.",
    "interactionStatesAndMotion": "Focus bordure 2px sans halo ; 4 états UI systématiques (loading/empty/error/data) ; transitions 150-200ms respectant prefers-reduced-motion.",
    "dosAndDonts": "Do: utiliser uniquement TOKENS.json. Don't: aucun hex codé en dur, pas de bouton primaire pleine largeur sur Desktop.",
    "voiceAndMicrocopy": "Ton direct et orienté action ; montants alignés à droite en police chasse fixe avec devise explicite.",
    "knownGaps": "Mode sombre public et styles cartographiques hors périmètre V1.",
    "primaryHex": "#3F51B5",
    "secondaryHex": "#0F766E",
    "neutralHex": "#64748B",
    "colorTokens": {
      "background": "#F8FAFC",
      "surface": "#FFFFFF",
      "error": "#DC2626"
    },
    "spacingUnitPx": 8,
    "borderRadiusPx": 12.0,
    "spacingTokens": {
      "xs": "4px",
      "sm": "8px",
      "md": "16px",
      "lg": "24px"
    },
    "radiusTokens": {
      "sm": "8px",
      "md": "12px",
      "full": "9999px"
    },
    "fontFamily": "Inter",
    "monoFontFamily": "JetBrains Mono",
    "typographyTokens": {
      "heading": "20px / 600",
      "body": "14px / 400",
      "caption": "12px / 400"
    },
    "figmaLibraryUrl": "https://www.figma.com/design/AbCdEf12345/Design-System?node-id=1-2 (source visuelle officielle)",
    "figmaLibrary": {
      "url": "https://www.figma.com/design/AbCdEf12345/Design-System?node-id=1-2",
      "fileKey": "AbCdEf12345",
      "nodeId": "1:2",
      "frameName": "Source officielle & Tokens",
      "status": "draft|readyForDev|outdated",
      "notes": "Source visuelle officielle Figma"
    }
  },
  "upsertComponents": [
    {
      "id": "comp_existant (optionnel — conserver lors d'une mise à jour)",
      "technicalName": "OrderStatusBadge",
      "name": "Badge de statut de commande",
      "description": "Affiche l'état courant d'une commande avec sémantique couleur et icône accessible.",
      "atomicLevel": "atom|molecule|organism|template",
      "applicationId": "id_service_front_optionnel (omettre pour appliquer la portée Front active, ou 'shared' si partagé)",
      "version": "0.1.0",
      "props": [
        {
          "name": "status",
          "type": "OrderStatus",
          "required": true,
          "defaultValue": "",
          "description": "Statut métier courant de la commande"
        },
        {
          "name": "compact",
          "type": "bool",
          "required": false,
          "defaultValue": "false",
          "description": "Réduit le padding vertical dans les tables denses"
        }
      ],
      "variants": ["draft", "validated", "shipped", "cancelled"],
      "emittedEvents": ["onTap"],
      "testKeyPattern": "order_status_badge_{id}",
      "accessibilityNotes": "Semantics label explicite incluant le statut textuel (ne repose jamais uniquement sur la couleur).",
      "figmaUrl": "https://www.figma.com/design/AbCdEf12345/DS?node-id=14-88 (optionnel)",
      "figmaRef": {
        "url": "https://www.figma.com/design/AbCdEf12345/DS?node-id=14-88",
        "fileKey": "AbCdEf12345",
        "nodeId": "14:88",
        "frameName": "Component / OrderStatusBadge",
        "status": "readyForDev",
        "notes": "Component set avec 4 variantes"
      }
    }
  ],
  "removeComponentIds": ["id_composant_a_supprimer"],
  "upsertScreens": [
    {
      "id": "fe_screen_existant (optionnel — conserver lors d'une mise à jour)",
      "code": "SCR-001",
      "technicalName": "OrdersExplorerScreen",
      "name": "Explorateur des commandes",
      "routePath": "/orders",
      "applicationId": "id_service_front_optionnel (omettre pour appliquer la portée Front active, ou 'shared' si partagé)",
      "sourceUxScreenId": "ux_screen_id_optionnel",
      "pattern": "masterDetail|dashboard|dataTable|form|wizard|kanban|workspace",
      "version": "0.1.0",
      "slots": [
        {
          "id": "slot_filters",
          "zone": "north|west|center|east|south",
          "title": "Barre de recherche et filtres statut",
          "componentId": "id_ou_technicalName_composant",
          "boundContractName": "OrderSearchFilterDto",
          "testKey": "orders_explorer_filters",
          "notes": "Repliable sur tablette"
        },
        {
          "id": "slot_table",
          "zone": "center",
          "title": "Liste paginée des commandes",
          "componentId": "OrdersDataGrid",
          "boundContractName": "OrderSummaryReadModel",
          "testKey": "orders_explorer_grid",
          "notes": "Sélection clavier haut/bas et tri multi-colonnes"
        }
      ],
      "formFields": [
        {
          "name": "customerEmail",
          "label": "Courriel client",
          "controlType": "text|number|email|url|date|datetime|select|multiselect|checkbox|textarea",
          "required": true,
          "validationRule": "Format RFC 5322 vérifié à la perte de focus",
          "linkedRuleCode": "RG-002",
          "linkedValueObjectName": "EmailAddress"
        }
      ],
      "apiCalls": [
        {
          "method": "GET",
          "path": "/orders",
          "purpose": "Charger la liste des commandes",
          "trigger": "load|submit|action",
          "boundContractName": "OrderSummaryReadModel"
        }
      ],
      "loadingState": "Squelette de table 8 lignes + barre de filtres désactivée sans décalage de layout.",
      "emptyState": "Aucune commande trouvée — bouton primaire « Créer une commande » ou réinitialisation des filtres.",
      "errorState": "Bannière d'erreur non bloquante avec code de corrélation et bouton « Réessayer ».",
      "responsiveNotes": "Desktop >= 1200px : Master-Detail côte à côte ; Tablette/Mobile : liste pleine largeur + tiroir/page détail.",
      "figmaUrl": "https://www.figma.com/design/AbCdEf12345/App?node-id=102-40 (optionnel)",
      "figmaRef": {
        "url": "https://www.figma.com/design/AbCdEf12345/App?node-id=102-40",
        "fileKey": "AbCdEf12345",
        "nodeId": "102:40",
        "frameName": "Orders / Explorer Desktop",
        "status": "draft",
        "notes": ""
      }
    }
  ],
  "removeScreenIds": ["id_ecran_a_supprimer"]
}
RÈGLES DE FUSION DÉTERMINISTES :
- Toutes les clés de premier niveau (`tokens`, `upsertComponents`, `removeComponentIds`, `upsertScreens`, `removeScreenIds`) sont optionnelles.
- `tokens` est fusionné partiellement : tout champ omis conserve sa valeur actuelle.
- `upsertComponents` fusionne par `id` ou par `(technicalName insensible à la casse + applicationId effectif)` ; les états d'avancement (`states`) et captures (`mockups`) existants sont préservés s'ils sont omis.
- `upsertScreens` fusionne par `id`, par `(code non vide + applicationId effectif)` ou par `(technicalName insensible à la casse + applicationId effectif)` ; `states`, `sourceUxScreenId` et `mockups` existants sont préservés s'ils sont omis.
''';

  /// Construit le prompt complet d'un tour IA pour l'atelier Frontend d'un domaine.
  static String buildTurnPrompt({
    required DomainCatalog catalog,
    required FunctionalDomain domain,
    required FrontendDesignWorkspaceMode mode,
    String? targetApplicationId,
    String? focusedScreenId,
    Set<String>? scopedScreenIds,
    required List<SpecChatMessage> history,
    required String userInput,
    required BusinessObjectModelPreferences modelPreferences,
    required VibeQuestioningLevel questioningLevel,
    required bool afterAskUserReply,
    bool forceFollowUpQuestions = false,
    SpecForgeProject? activeProject,
    CompanyGlossary? companyGlossary,
    AdrCatalog? adrCatalog,
  }) {
    final trimmedTargetAppId = targetApplicationId?.trim();
    final effectiveAppId =
        (trimmedTargetAppId == null || trimmedTargetAppId.isEmpty)
        ? null
        : trimmedTargetAppId;

    final domainFrontApps = catalog.microservices
        .where((svc) => svc.domainId == domain.id && svc.kind.isFrontend)
        .toList();
    final domainBffs = catalog.microservices
        .where(
          (svc) =>
              svc.domainId == domain.id && svc.kind == DomainSystemKind.bff,
        )
        .toList();
    final Microservice? targetApp = effectiveAppId == null
        ? null
        : catalog.microservices
              .where((svc) => svc.id == effectiveAppId)
              .firstOrNull;

    final buf = StringBuffer()
      ..writeln(
        'CONTEXTE : CONCEPTION FRONTEND — ${mode.label.toUpperCase()} '
        'POUR LE DOMAINE APPLICATIF « ${domain.name} » (${domain.domainCode})',
      )
      ..writeln(
        SpecPromptBuilder.questioningDirective(
          level: questioningLevel,
          afterAskUserReply: afterAskUserReply,
          forceFollowUpQuestions: forceFollowUpQuestions,
        ),
      )
      ..writeln()
      ..writeln(modelPreferences.toPromptDirective());

    final currentFrontend = domain.frontendDesign ?? FrontendDesignSpec.empty;
    final screens = scopedScreenIds == null
        ? currentFrontend.screens
        : currentFrontend
              .screensForApplication(effectiveAppId)
              .where((screen) => scopedScreenIds.contains(screen.id))
              .toList();
    if (scopedScreenIds != null) {
      buf
        ..writeln()
        ..writeln('PÉRIMÈTRE DE L’ATELIER (ÉCRANS CHOISIS) :')
        ..writeln(
          '- Limite l’analyse et les actions proposées aux écrans listés '
          'ci-dessous. Les autres éléments du domaine servent de référence.',
        );
      for (final screen in screens) {
        buf.writeln('- ${screen.code} ${screen.name} (id: ${screen.id})');
      }
      if (screens.length < scopedScreenIds.length) {
        buf.writeln(
          '- Des écrans choisis ne sont plus disponibles dans ce périmètre. '
          'Ne les remplace pas par d’autres écrans.',
        );
      }
    }

    final glossaryBlock = SpecPromptBuilder.companyGlossaryBlock(
      companyGlossary,
    );
    if (glossaryBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(glossaryBlock);
    }

    final adrBlock = adrCatalog?.formatPromptConstraintsSection(
      domainId: domain.id,
      catalog: catalog,
      forDesign: true,
    );
    if (adrBlock != null && adrBlock.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(adrBlock);
    }

    buf
      ..writeln()
      ..writeln('DOMAINE APPLICATIF & PORTÉE APPLICATIVE FRONT :')
      ..writeln(
        '- Domaine applicatif : ${domain.name} (${domain.domainCode}, id: ${domain.id})',
      );
    if (domain.description.trim().isNotEmpty) {
      buf.writeln('- Responsabilité : ${domain.description.trim()}');
    }
    buf.writeln('- Mode d’atelier actif : ${mode.label}');

    if (effectiveAppId != null) {
      if (targetApp != null) {
        buf.writeln(
          '- Application Front ciblée : [${targetApp.kind.label}] '
          '${targetApp.name} (code: ${targetApp.serviceCode}, id: ${targetApp.id}'
          '${targetApp.techStackId != null ? ', techStackId: ${targetApp.techStackId}' : ''})'
          '${targetApp.description.trim().isNotEmpty ? ' — ${targetApp.description.trim()}' : ''}',
        );
      } else {
        buf.writeln('- Application Front ciblée (id) : $effectiveAppId');
      }
      buf.writeln(
        '  -> Par défaut, tout composant ou écran créé sans `applicationId` explicite sera rattaché à `$effectiveAppId` (utilise `"shared"` si une brique doit être partagée entre tous les fronts du domaine applicatif).',
      );
    } else {
      buf.writeln(
        '- Portée Front active : **Partagée entre tous les fronts du domaine applicatif** (`applicationId: null`).',
      );
    }

    if (domainFrontApps.isNotEmpty) {
      buf.writeln('- Applications Front déclarées dans ce domaine applicatif :');
      for (final app in domainFrontApps) {
        buf.writeln(
          '  * [${app.kind.label}] ${app.name} (id: ${app.id}, code: ${app.serviceCode}'
          '${app.techStackId != null ? ', stack: ${app.techStackId}' : ''})',
        );
      }
    }
    if (domainBffs.isNotEmpty) {
      buf.writeln('- Services BFF du domaine applicatif :');
      for (final bff in domainBffs) {
        buf.writeln(
          '  * [BFF] ${bff.name} (id: ${bff.id}, code: ${bff.serviceCode})',
        );
      }
    }

    // Résumé des contrats, Value Objects et Use Cases du domaine.
    _appendDomainArtifactsSummary(buf, catalog: catalog, domain: domain);

    // Résumé de Spec UX et des règles métier du projet actif s'il est ouvert.
    if (activeProject != null) {
      _appendActiveProjectUxSummary(buf, activeProject);
    }

    // État courant de la spécification Frontend du domaine (JSON sans dupliquer les chats).
    final frontendSnapshotJson = const JsonEncoder.withIndent('  ').convert(
      <String, Object?>{
        'tokens': currentFrontend.tokens.toJson(),
        'components': [for (final c in currentFrontend.components) c.toJson()],
        'screens': [for (final s in screens) s.toJson()],
        'navigation': currentFrontend.navigation.toJson(),
      },
    );
    buf
      ..writeln()
      ..writeln(
        'SPÉCIFICATION FRONTEND ACTUELLE DU DOMAINE APPLICATIF (JSON) :',
      )
      ..writeln(frontendSnapshotJson);

    final focusedScreen = scopedScreenIds == null
        ? currentFrontend.screenById(focusedScreenId)
        : null;
    if (focusedScreen != null) {
      final stageStates = [
        for (final stage in ContractStage.values)
          '${stage.name}=${(focusedScreen.states[stage] ?? ContractStatus.pending).name}',
      ].join(', ');
      buf
        ..writeln()
        ..writeln(
          '=== FOCUS ACTUEL (ÉCRAN SÉLECTIONNÉ PAR L’UTILISATEUR) : '
          '${focusedScreen.code.isEmpty ? '' : '${focusedScreen.code} '}'
          '${focusedScreen.technicalName} — « ${focusedScreen.name} » ===',
        )
        ..writeln(
          '- id: ${focusedScreen.id} · route: '
          '${focusedScreen.routePath.isEmpty ? '(sans route)' : focusedScreen.routePath}'
          ' · avancement: $stageStates'
          '${focusedScreen.isReadyForDev ? ' · PRÊT POUR LE DÉVELOPPEMENT' : ''}',
        )
        ..writeln(
          '- Sauf demande explicite portant sur d’autres écrans, les questions '
          'et modifications (« cet écran », « l’écran sélectionné »…) '
          'concernent cet écran : cible-le via son `id` dans `upsertScreens`.',
        );
    }

    const maxHistoryEntries = 10;
    final recentHistory = history.length <= maxHistoryEntries
        ? history
        : history.sublist(history.length - maxHistoryEntries);
    final historyText = recentHistory
        .map((m) => m.toConversationEntry())
        .join('\n');
    if (historyText.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('HISTORIQUE RÉCENT DE CONVERSATION :')
        ..writeln(historyText);
    }

    buf
      ..writeln()
      ..writeln('DEMANDE UTILISATEUR :')
      ..writeln(userInput.trim());

    return buf.toString();
  }

  /// Applique de manière déterministe et défensive un `"specPatch"` sur [current].
  static FrontendDesignPatchResult applyPatch({
    required FrontendDesignSpec current,
    required Map<String, Object?> patch,
    String? defaultApplicationId,
  }) {
    final trimmedDefaultAppId = defaultApplicationId?.trim();
    final effectiveDefaultAppId =
        (trimmedDefaultAppId == null || trimmedDefaultAppId.isEmpty)
        ? null
        : trimmedDefaultAppId;

    // 1. Fusion partielle des tokens du Design System.
    final nextTokens = _mergeTokens(current.tokens, patch['tokens']);
    final tokensUpdated = nextTokens != current.tokens;

    // 2. Suppression et upsert des composants UI.
    final removeComponentIds = <String>{
      if (patch['removeComponentIds'] case final List rawList)
        for (final item in rawList)
          if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    };
    final workingComponents = <FrontendUiComponentSpec>[
      for (final comp in current.components)
        if (!removeComponentIds.contains(comp.id)) comp,
    ];
    final removedComponentsCount =
        current.components.length - workingComponents.length;

    var upsertedComponentsCount = 0;
    final rawUpsertComponents = patch['upsertComponents'];
    if (rawUpsertComponents != null) {
      if (rawUpsertComponents is! List) {
        throw const FormatException(
          'specPatch.upsertComponents doit être une liste JSON.',
        );
      }
      for (final rawItem in rawUpsertComponents) {
        if (rawItem is! Map) {
          throw const FormatException(
            'Chaque entrée de upsertComponents doit être un objet JSON.',
          );
        }
        _upsertSingleComponent(
          workingComponents: workingComponents,
          rawItem: rawItem,
          defaultApplicationId: effectiveDefaultAppId,
        );
        upsertedComponentsCount++;
      }
    }

    // 3. Suppression et upsert des écrans Frontend.
    final removeScreenIds = <String>{
      if (patch['removeScreenIds'] case final List rawList)
        for (final item in rawList)
          if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    };
    final workingScreens = <FrontendScreenDesignSpec>[
      for (final scr in current.screens)
        if (!removeScreenIds.contains(scr.id)) scr,
    ];
    final removedScreensCount = current.screens.length - workingScreens.length;

    var upsertedScreensCount = 0;
    final rawUpsertScreens = patch['upsertScreens'];
    if (rawUpsertScreens != null) {
      if (rawUpsertScreens is! List) {
        throw const FormatException(
          'specPatch.upsertScreens doit être une liste JSON.',
        );
      }
      for (final rawItem in rawUpsertScreens) {
        if (rawItem is! Map) {
          throw const FormatException(
            'Chaque entrée de upsertScreens doit être un objet JSON.',
          );
        }
        _upsertSingleScreen(
          workingScreens: workingScreens,
          availableComponents: workingComponents,
          rawItem: rawItem,
          defaultApplicationId: effectiveDefaultAppId,
        );
        upsertedScreensCount++;
      }
    }

    // 4. Fusion de la spécification de navigation (Shells, Guards, Routes, Deep Links, ErrorPolicy).
    final navPatch = _applyNavigationPatch(
      currentNav: current.navigation,
      patch: patch,
      availableComponents: workingComponents,
      availableScreens: workingScreens,
      defaultApplicationId: effectiveDefaultAppId,
    );

    final updatedSpec = current.copyWith(
      tokens: nextTokens,
      components: workingComponents,
      screens: workingScreens,
      navigation: navPatch.navigation,
    );
    updatedSpec.validate();

    final summary = _buildPatchSummary(
      tokensUpdated: tokensUpdated,
      upsertedComponentsCount: upsertedComponentsCount,
      removedComponentsCount: removedComponentsCount,
      upsertedScreensCount: upsertedScreensCount,
      removedScreensCount: removedScreensCount,
      upsertedShellsCount: navPatch.upsertedShellsCount,
      removedShellsCount: navPatch.removedShellsCount,
      upsertedRoutesCount: navPatch.upsertedRoutesCount,
      removedRoutesCount: navPatch.removedRoutesCount,
      upsertedGuardsCount: navPatch.upsertedGuardsCount,
      removedGuardsCount: navPatch.removedGuardsCount,
      upsertedDeepLinksCount: navPatch.upsertedDeepLinksCount,
      removedDeepLinksCount: navPatch.removedDeepLinksCount,
      errorPolicyUpdated: navPatch.errorPolicyUpdated,
    );

    return FrontendDesignPatchResult(
      updatedSpec: updatedSpec,
      summary: summary,
      tokensUpdated: tokensUpdated,
      upsertedComponentsCount: upsertedComponentsCount,
      removedComponentsCount: removedComponentsCount,
      upsertedScreensCount: upsertedScreensCount,
      removedScreensCount: removedScreensCount,
      upsertedShellsCount: navPatch.upsertedShellsCount,
      removedShellsCount: navPatch.removedShellsCount,
      upsertedRoutesCount: navPatch.upsertedRoutesCount,
      removedRoutesCount: navPatch.removedRoutesCount,
      upsertedGuardsCount: navPatch.upsertedGuardsCount,
      removedGuardsCount: navPatch.removedGuardsCount,
      upsertedDeepLinksCount: navPatch.upsertedDeepLinksCount,
      removedDeepLinksCount: navPatch.removedDeepLinksCount,
      errorPolicyUpdated: navPatch.errorPolicyUpdated,
    );
  }

  // ---------------------------------------------------------------------------
  // Aides privées de construction de prompt
  // ---------------------------------------------------------------------------

  static void _appendDomainArtifactsSummary(
    StringBuffer buf, {
    required DomainCatalog catalog,
    required FunctionalDomain domain,
  }) {
    final contracts = domain.contracts;
    if (contracts != null) {
      final contractLines = <String>[];
      for (final group in contracts.groups) {
        for (final node in group.children) {
          final obj = contracts.objectFor(node);
          final attrs = obj.attributes
              .take(12)
              .map(
                (a) =>
                    '${a.name}:${a.type == BusinessAttributeType.valueObject ? 'VO(${a.valueObjectId})' : a.type.dslKeyword}${a.required ? '!' : ''}',
              )
              .join(', ');
          contractLines.add(
            '- [${node.type}] ${obj.technicalName} (${node.name})'
            '${attrs.isNotEmpty ? ' : $attrs' : ''}',
          );
        }
      }
      if (contractLines.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('CONTRATS & MODÈLES DU DOMAINE :')
          ..writeln(contractLines.join('\n'));
      }
    }

    if (domain.valueObjects.isNotEmpty ||
        catalog.sharedValueObjects.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          'VALUE OBJECTS DISPONIBLES (POUR TYPAGE PROPS & FORMULAIRES) :',
        );
      for (final vo in domain.valueObjects) {
        buf.writeln(
          '- [Domaine] ${vo.technicalName} (${vo.name}, ${vo.kind.label}) : '
          '${vo.formatStructureSummary()}',
        );
      }
      for (final svo in catalog.sharedValueObjects) {
        buf.writeln(
          '- [Shared Kernel] ${svo.technicalName} (${svo.name}, ${svo.kind.label}) : '
          '${svo.formatStructureSummary()}',
        );
      }
    }

    final orchestration = domain.useCaseOrchestration;
    if (orchestration != null && orchestration.useCases.isNotEmpty) {
      buf
        ..writeln()
        ..writeln('USE CASES APPLICATIFS DU DOMAINE :');
      for (final uc in orchestration.useCases) {
        final inputs = uc.triggerInputs.take(6).map((f) => f.name).join(', ');
        final outputs = uc.outputs.take(6).map((f) => f.name).join(', ');
        final rules = <String>{...uc.businessRules, ...uc.linkedSpecRefs};
        buf.writeln(
          '- [${uc.cqrsType.label}] ${uc.code.isNotEmpty ? '${uc.code} · ' : ''}'
          '${uc.name}${uc.title.isNotEmpty ? ' (${uc.title})' : ''}'
          '${inputs.isNotEmpty ? ' | in: $inputs' : ''}'
          '${outputs.isNotEmpty ? ' | out: $outputs' : ''}'
          '${rules.isNotEmpty ? ' | réf: ${rules.join(', ')}' : ''}',
        );
      }
    }
  }

  static void _appendActiveProjectUxSummary(
    StringBuffer buf,
    SpecForgeProject project,
  ) {
    buf
      ..writeln()
      ..writeln('PROJET SPEC ACTIF « ${project.name} » :');

    final activeRules = project.businessRules.where((r) => r.active).toList();
    if (activeRules.isNotEmpty) {
      buf.writeln('- Règles de gestion actives (pour `linkedRuleCode`) :');
      for (final rule in activeRules.take(25)) {
        final code = rule.code.trim().isNotEmpty ? rule.code.trim() : rule.id;
        buf.writeln(
          '  * $code : ${rule.title}'
          '${rule.errorMessage.trim().isNotEmpty ? ' (erreur: "${rule.errorMessage.trim()}")' : ''}',
        );
      }
    }

    final uxSpec = project.uxSpec;
    if (!uxSpec.hasContent) {
      buf.writeln(
        '- Spec UX : (aucun livrable UX défini sur le projet actif).',
      );
      return;
    }

    buf.writeln('- Synthèse Spec UX du projet actif :');
    if (uxSpec.navigation.hasContent) {
      final seed = uxSpec.navigation.visualTheme;
      buf.writeln(
        '  * Thème UX directeur : accent=${seed.accentHex}, mode=${seed.themeMode}, '
        'surface=${seed.surfaceSystem}, police=${seed.fontFamily}, '
        'densité=${seed.density.name}, rayon=${seed.cardRadius}px',
      );
      if (uxSpec.navigation.routes.isNotEmpty) {
        final routesSummary = uxSpec.navigation.routes
            .take(20)
            .map((r) => '${r.id}:${r.path} (${r.title})')
            .join(', ');
        buf.writeln('  * Routes UX : $routesSummary');
      }
    }
    if (uxSpec.journeys.isNotEmpty) {
      final journeysSummary = uxSpec.journeys
          .take(12)
          .map(
            (j) =>
                '${j.code.isNotEmpty ? '${j.code} ' : ''}${j.name} (${j.steps.length} étape(s))',
          )
          .join(' ; ');
      buf.writeln('  * Parcours UX : $journeysSummary');
    }
    if (uxSpec.screens.isNotEmpty) {
      buf.writeln('  * Écrans Spec UX (${uxSpec.screens.length}) :');
      for (final scr in uxSpec.screens.take(25)) {
        final routePath =
            uxSpec.navigation.findRoute(scr.routeId)?.path ?? scr.routeId;
        final enabledZones = scr.zones
            .where((z) => z.enabled && z.slots.isNotEmpty)
            .map((z) => '${z.zone.name}(${z.slots.length})')
            .join(', ');
        buf.writeln(
          '    - [id=${scr.id}${scr.code.isNotEmpty ? ', code=${scr.code}' : ''}] '
          '${scr.name} · pattern=${scr.pattern.name}'
          '${routePath.isNotEmpty ? ' · route=$routePath' : ''}'
          '${enabledZones.isNotEmpty ? ' · zones=$enabledZones' : ''}',
        );
      }
    }
  }

  // ---------------------------------------------------------------------------
  // Aides privées de fusion défensive (applyPatch)
  // ---------------------------------------------------------------------------

  static FrontendDesignTokensSpec _mergeTokens(
    FrontendDesignTokensSpec base,
    Object? rawTokens,
  ) {
    if (rawTokens == null) return base;
    if (rawTokens is! Map) {
      throw const FormatException('specPatch.tokens doit être un objet JSON.');
    }

    final primaryHex = _nonEmptyString(rawTokens['primaryHex']) != null
        ? FrontendDesignTokensSpec.normalizeHexColor(
            rawTokens['primaryHex'] as String,
            fallback: base.primaryHex,
          )
        : base.primaryHex;
    final secondaryHex = _nonEmptyString(rawTokens['secondaryHex']) != null
        ? FrontendDesignTokensSpec.normalizeHexColor(
            rawTokens['secondaryHex'] as String,
            fallback: base.secondaryHex,
          )
        : base.secondaryHex;
    final neutralHex = _nonEmptyString(rawTokens['neutralHex']) != null
        ? FrontendDesignTokensSpec.normalizeHexColor(
            rawTokens['neutralHex'] as String,
            fallback: base.neutralHex,
          )
        : base.neutralHex;

    final rawThemeMode = _nonEmptyString(rawTokens['themeMode']);
    final themeMode = rawThemeMode == null
        ? base.themeMode
        : _normalizeThemeMode(rawThemeMode, fallback: base.themeMode);

    final rawSurfaceStyle = _nonEmptyString(rawTokens['surfaceStyle']);
    final surfaceStyle = rawSurfaceStyle == null
        ? base.surfaceStyle
        : _normalizeSurfaceStyle(rawSurfaceStyle, fallback: base.surfaceStyle);

    final fontFamily =
        _nonEmptyString(rawTokens['fontFamily']) ?? base.fontFamily;
    final monoFontFamily =
        _nonEmptyString(rawTokens['monoFontFamily']) ?? base.monoFontFamily;

    final spacingUnitPx = switch (rawTokens['spacingUnitPx']) {
      final int v => v.clamp(2, 16),
      final num v when v.isFinite => v.round().clamp(2, 16),
      final String s when int.tryParse(s.trim()) != null => int.parse(
        s.trim(),
      ).clamp(2, 16),
      _ => base.spacingUnitPx,
    };

    final borderRadiusPx = switch (rawTokens['borderRadiusPx']) {
      final num v when v.isFinite => v.toDouble().clamp(0.0, 32.0),
      final String s when double.tryParse(s.trim()) != null => double.parse(
        s.trim(),
      ).clamp(0.0, 32.0),
      _ => base.borderRadiusPx,
    };

    final density = rawTokens['density'] != null
        ? UxDensityProfile.fromJson(rawTokens['density'])
        : base.density;

    final rawWcag = _nonEmptyString(rawTokens['wcagLevel']);
    final wcagLevel = rawWcag == null
        ? base.wcagLevel
        : (rawWcag.toUpperCase() == 'AAA' ? 'AAA' : 'AA');

    final clearFigma = rawTokens['clearFigmaLibrary'] == true;
    final figmaLibrary = clearFigma
        ? null
        : _parseFigmaRefOrUrl(
            rawRef: rawTokens['figmaLibrary'],
            rawUrl: rawTokens['figmaLibraryUrl'],
            fallback: base.figmaLibrary,
          );

    final conventions =
        rawTokens.containsKey('conventions') && rawTokens['conventions'] != null
        ? _cleanStringList(rawTokens['conventions'])
        : base.conventions;

    final rawDesignMarkdown = _nonEmptyString(rawTokens['designMarkdown']);
    final effectiveBase = rawDesignMarkdown != null
        ? base.importDesignMarkdown(rawDesignMarkdown).tokens
        : base;

    String pickSection(String key, String fallback) =>
        rawTokens.containsKey(key) && rawTokens[key] is String
        ? (rawTokens[key] as String).trim()
        : fallback;

    final visualThemeOverview = pickSection(
      'visualThemeOverview',
      effectiveBase.visualThemeOverview,
    );
    final uxRules = pickSection('uxRules', effectiveBase.uxRules);
    final accessibilityRules = pickSection(
      'accessibilityRules',
      effectiveBase.accessibilityRules,
    );
    final responsiveConventions = pickSection(
      'responsiveConventions',
      effectiveBase.responsiveConventions,
    );
    final layoutPrinciples = pickSection(
      'layoutPrinciples',
      effectiveBase.layoutPrinciples,
    );
    final depthAndElevation = pickSection(
      'depthAndElevation',
      effectiveBase.depthAndElevation,
    );
    final interactionStatesAndMotion = pickSection(
      'interactionStatesAndMotion',
      effectiveBase.interactionStatesAndMotion,
    );
    final dosAndDonts = pickSection('dosAndDonts', effectiveBase.dosAndDonts);
    final voiceAndMicrocopy = pickSection(
      'voiceAndMicrocopy',
      effectiveBase.voiceAndMicrocopy,
    );
    final knownGaps = pickSection('knownGaps', effectiveBase.knownGaps);

    Map<String, String> mergeTokenMap(
      Map<String, String> existing,
      Object? rawMap, {
      required Set<String> reservedKeys,
    }) {
      if (rawMap is! Map) return existing;
      final out = <String, String>{...existing};
      for (final entry in rawMap.entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (k.isEmpty || reservedKeys.contains(k)) continue;
        if (v.isEmpty) {
          out.remove(k);
        } else {
          out[k] = v;
        }
      }
      return out;
    }

    final colorTokens = mergeTokenMap(
      effectiveBase.colorTokens,
      rawTokens['colorTokens'] ?? rawTokens['colors'],
      reservedKeys: const <String>{'primary', 'secondary', 'neutral'},
    );
    final spacingTokens = mergeTokenMap(
      effectiveBase.spacingTokens,
      rawTokens['spacingTokens'] ?? rawTokens['spacing'],
      reservedKeys: const <String>{'unit', 'borderRadius'},
    );
    final radiusTokens = mergeTokenMap(
      effectiveBase.radiusTokens,
      rawTokens['radiusTokens'] ?? rawTokens['rounded'] ?? rawTokens['radii'],
      reservedKeys: const <String>{},
    );
    final typographyTokens = mergeTokenMap(
      effectiveBase.typographyTokens,
      rawTokens['typographyTokens'] ?? rawTokens['typography'],
      reservedKeys: const <String>{'fontFamily', 'monoFontFamily'},
    );

    final merged = FrontendDesignTokensSpec(
      primaryHex: rawTokens['primaryHex'] != null
          ? primaryHex
          : effectiveBase.primaryHex,
      secondaryHex: rawTokens['secondaryHex'] != null
          ? secondaryHex
          : effectiveBase.secondaryHex,
      neutralHex: rawTokens['neutralHex'] != null
          ? neutralHex
          : effectiveBase.neutralHex,
      themeMode: rawTokens['themeMode'] != null
          ? themeMode
          : effectiveBase.themeMode,
      surfaceStyle: rawTokens['surfaceStyle'] != null
          ? surfaceStyle
          : effectiveBase.surfaceStyle,
      fontFamily: rawTokens['fontFamily'] != null
          ? fontFamily
          : effectiveBase.fontFamily,
      monoFontFamily: rawTokens['monoFontFamily'] != null
          ? monoFontFamily
          : effectiveBase.monoFontFamily,
      spacingUnitPx: rawTokens['spacingUnitPx'] != null
          ? spacingUnitPx
          : effectiveBase.spacingUnitPx,
      borderRadiusPx: rawTokens['borderRadiusPx'] != null
          ? borderRadiusPx
          : effectiveBase.borderRadiusPx,
      density: density,
      wcagLevel: wcagLevel,
      figmaLibrary: figmaLibrary,
      conventions: conventions,
      visualThemeOverview: visualThemeOverview,
      uxRules: uxRules,
      accessibilityRules: accessibilityRules,
      responsiveConventions: responsiveConventions,
      layoutPrinciples: layoutPrinciples,
      depthAndElevation: depthAndElevation,
      interactionStatesAndMotion: interactionStatesAndMotion,
      dosAndDonts: dosAndDonts,
      voiceAndMicrocopy: voiceAndMicrocopy,
      knownGaps: knownGaps,
      colorTokens: colorTokens,
      spacingTokens: spacingTokens,
      radiusTokens: radiusTokens,
      typographyTokens: typographyTokens,
    );
    merged.validate();
    return merged;
  }

  static void _upsertSingleComponent({
    required List<FrontendUiComponentSpec> workingComponents,
    required Map<Object?, Object?> rawItem,
    required String? defaultApplicationId,
  }) {
    final rawId = _nonEmptyString(rawItem['id']) ?? '';
    var existingIndex = rawId.isNotEmpty
        ? workingComponents.indexWhere((c) => c.id == rawId)
        : -1;

    final effectiveAppId = _resolveEffectiveApplicationId(
      rawApplicationId: rawItem['applicationId'],
      clearApplicationId: rawItem['clearApplicationId'] == true,
      existingApplicationId: existingIndex >= 0
          ? workingComponents[existingIndex].applicationId
          : null,
      hasExistingById: existingIndex >= 0,
      defaultApplicationId: defaultApplicationId,
    );

    final rawName = _nonEmptyString(rawItem['name']) ?? '';
    final rawTech = _nonEmptyString(rawItem['technicalName']) ?? '';
    final baseTechName = sanitizePascalCase(
      rawTech.isNotEmpty
          ? rawTech
          : (rawName.isNotEmpty
                ? rawName
                : (existingIndex >= 0
                      ? workingComponents[existingIndex].technicalName
                      : 'UiComponent')),
      fallback: 'UiComponent',
    );

    if (existingIndex < 0) {
      existingIndex = workingComponents.indexWhere(
        (c) =>
            c.applicationId == effectiveAppId &&
            (c.technicalName.toLowerCase() == baseTechName.toLowerCase() ||
                (rawTech.isNotEmpty &&
                    c.technicalName.toLowerCase() == rawTech.toLowerCase())),
      );
    }

    final existing = existingIndex >= 0
        ? workingComponents[existingIndex]
        : null;

    final uniqueTechName = _deduplicateTechnicalName(
      candidate: baseTechName,
      usedLowerInScope: <String>{
        for (var i = 0; i < workingComponents.length; i++)
          if (i != existingIndex &&
              workingComponents[i].applicationId == effectiveAppId)
            workingComponents[i].technicalName.toLowerCase(),
      },
    );

    final effectiveId =
        existing?.id ??
        _allocateUniqueId(
          preferredId: rawId,
          prefix: 'comp',
          usedIds: <String>{for (final c in workingComponents) c.id},
        );

    final effectiveName = rawName.isNotEmpty
        ? rawName
        : (existing?.name ?? uniqueTechName);
    final description = rawItem['description'] is String
        ? (rawItem['description'] as String).trim()
        : (existing?.description ?? '');
    final atomicLevel = rawItem['atomicLevel'] != null
        ? FrontendAtomicLevel.fromJson(rawItem['atomicLevel'])
        : (existing?.atomicLevel ?? FrontendAtomicLevel.molecule);
    final version = _resolveSemVer(
      rawItem['version'],
      fallback: existing?.version ?? '0.1.0',
    );
    final states = rawItem['states'] is Map
        ? parseContractStatesJson(rawItem['states'])
        : (existing?.states ?? const <ContractStage, ContractStatus>{});

    final props = rawItem['props'] is List
        ? _parseComponentProps(rawItem['props'] as List)
        : (existing?.props ?? const <FrontendComponentProp>[]);
    final variants =
        rawItem.containsKey('variants') && rawItem['variants'] != null
        ? _cleanStringList(rawItem['variants'])
        : (existing?.variants ?? const <String>[]);
    final emittedEvents =
        rawItem.containsKey('emittedEvents') && rawItem['emittedEvents'] != null
        ? _cleanStringList(rawItem['emittedEvents'])
        : (existing?.emittedEvents ?? const <String>[]);

    final testKeyPattern = rawItem['testKeyPattern'] is String
        ? (rawItem['testKeyPattern'] as String).trim()
        : (existing?.testKeyPattern ?? '');
    final accessibilityNotes = rawItem['accessibilityNotes'] is String
        ? (rawItem['accessibilityNotes'] as String).trim()
        : (existing?.accessibilityNotes ?? '');

    final figmaRef = rawItem['clearFigmaRef'] == true
        ? null
        : _parseFigmaRefOrUrl(
            rawRef: rawItem['figmaRef'],
            rawUrl: rawItem['figmaUrl'],
            fallback: existing?.figmaRef,
          );

    final mockups = rawItem['mockups'] is List
        ? _parseMockups(rawItem['mockups'] as List)
        : (existing?.mockups ?? const <FrontendMockupSnapshot>[]);

    final component = FrontendUiComponentSpec(
      id: effectiveId,
      technicalName: uniqueTechName,
      name: effectiveName,
      description: description,
      atomicLevel: atomicLevel,
      applicationId: effectiveAppId,
      version: version,
      states: states,
      props: props,
      variants: variants,
      emittedEvents: emittedEvents,
      testKeyPattern: testKeyPattern,
      accessibilityNotes: accessibilityNotes,
      figmaRef: figmaRef,
      mockups: mockups,
    );
    component.validate();

    if (existingIndex >= 0) {
      workingComponents[existingIndex] = component;
    } else {
      workingComponents.add(component);
    }
  }

  static void _upsertSingleScreen({
    required List<FrontendScreenDesignSpec> workingScreens,
    required List<FrontendUiComponentSpec> availableComponents,
    required Map<Object?, Object?> rawItem,
    required String? defaultApplicationId,
  }) {
    final rawId = _nonEmptyString(rawItem['id']) ?? '';
    final rawCode = _nonEmptyString(rawItem['code']) ?? '';
    var existingIndex = rawId.isNotEmpty
        ? workingScreens.indexWhere((s) => s.id == rawId)
        : -1;

    final effectiveAppId = _resolveEffectiveApplicationId(
      rawApplicationId: rawItem['applicationId'],
      clearApplicationId: rawItem['clearApplicationId'] == true,
      existingApplicationId: existingIndex >= 0
          ? workingScreens[existingIndex].applicationId
          : null,
      hasExistingById: existingIndex >= 0,
      defaultApplicationId: defaultApplicationId,
    );

    final rawName = _nonEmptyString(rawItem['name']) ?? '';
    final rawTech = _nonEmptyString(rawItem['technicalName']) ?? '';
    final baseTechName = sanitizePascalCase(
      rawTech.isNotEmpty
          ? rawTech
          : (rawName.isNotEmpty
                ? rawName
                : (existingIndex >= 0
                      ? workingScreens[existingIndex].technicalName
                      : 'FrontendScreen')),
      fallback: 'FrontendScreen',
    );

    if (existingIndex < 0 && rawCode.isNotEmpty) {
      final codeLower = rawCode.toLowerCase();
      existingIndex = workingScreens.indexWhere(
        (s) =>
            s.applicationId == effectiveAppId &&
            s.code.trim().isNotEmpty &&
            s.code.trim().toLowerCase() == codeLower,
      );
    }

    if (existingIndex < 0) {
      existingIndex = workingScreens.indexWhere(
        (s) =>
            s.applicationId == effectiveAppId &&
            (s.technicalName.toLowerCase() == baseTechName.toLowerCase() ||
                (rawTech.isNotEmpty &&
                    s.technicalName.toLowerCase() == rawTech.toLowerCase())),
      );
    }

    final existing = existingIndex >= 0 ? workingScreens[existingIndex] : null;

    final uniqueTechName = _deduplicateTechnicalName(
      candidate: baseTechName,
      usedLowerInScope: <String>{
        for (var i = 0; i < workingScreens.length; i++)
          if (i != existingIndex &&
              workingScreens[i].applicationId == effectiveAppId)
            workingScreens[i].technicalName.toLowerCase(),
      },
    );

    final effectiveId =
        existing?.id ??
        _allocateUniqueId(
          preferredId: rawId,
          prefix: 'fe_scr',
          usedIds: <String>{for (final s in workingScreens) s.id},
        );

    final effectiveCode = rawCode.isNotEmpty ? rawCode : (existing?.code ?? '');
    final effectiveName = rawName.isNotEmpty
        ? rawName
        : (existing?.name ?? uniqueTechName);

    final rawRoute = rawItem['routePath'];
    final effectiveRoutePath = rawRoute is String && rawRoute.trim().isNotEmpty
        ? FrontendScreenDesignSpec.normalizeRoutePath(rawRoute)
        : (existing?.routePath ?? '/');

    final effectiveSourceUxScreenId =
        _nonEmptyString(rawItem['sourceUxScreenId']) ??
        (existing?.sourceUxScreenId ?? '');

    final pattern = rawItem['pattern'] != null
        ? UxScreenPattern.fromJson(rawItem['pattern'])
        : (existing?.pattern ?? UxScreenPattern.masterDetail);

    final version = _resolveSemVer(
      rawItem['version'],
      fallback: existing?.version ?? '0.1.0',
    );

    final states = rawItem['states'] is Map
        ? parseContractStatesJson(rawItem['states'])
        : (existing?.states ?? const <ContractStage, ContractStatus>{});

    final slots = rawItem['slots'] is List
        ? _parseScreenSlots(
            rawItem['slots'] as List,
            availableComponents: availableComponents,
            applicationId: effectiveAppId,
          )
        : (existing?.slots ?? const <FrontendScreenSlotSpec>[]);

    final formFields = rawItem['formFields'] is List
        ? _parseFormFields(rawItem['formFields'] as List)
        : (existing?.formFields ?? const <FrontendFormFieldSpec>[]);

    final apiCalls = rawItem['apiCalls'] is List
        ? <FrontendScreenApiCallSpec>[
            for (final item in rawItem['apiCalls'] as List)
              FrontendScreenApiCallSpec.fromJson(item),
          ]
        : (existing?.apiCalls ?? const <FrontendScreenApiCallSpec>[]);

    final loadingState =
        _nonEmptyString(rawItem['loadingState']) ??
        (existing?.loadingState ?? '');
    final emptyState =
        _nonEmptyString(rawItem['emptyState']) ?? (existing?.emptyState ?? '');
    final errorState =
        _nonEmptyString(rawItem['errorState']) ?? (existing?.errorState ?? '');
    final responsiveNotes =
        _nonEmptyString(rawItem['responsiveNotes']) ??
        (existing?.responsiveNotes ?? '');

    final figmaRef = rawItem['clearFigmaRef'] == true
        ? null
        : _parseFigmaRefOrUrl(
            rawRef: rawItem['figmaRef'],
            rawUrl: rawItem['figmaUrl'],
            fallback: existing?.figmaRef,
          );

    final mockups = rawItem['mockups'] is List
        ? _parseMockups(rawItem['mockups'] as List)
        : (existing?.mockups ?? const <FrontendMockupSnapshot>[]);

    final screen = FrontendScreenDesignSpec(
      id: effectiveId,
      code: effectiveCode,
      technicalName: uniqueTechName,
      name: effectiveName,
      routePath: effectiveRoutePath,
      applicationId: effectiveAppId,
      sourceUxScreenId: effectiveSourceUxScreenId,
      pattern: pattern,
      version: version,
      states: states,
      slots: slots,
      formFields: formFields,
      apiCalls: apiCalls,
      loadingState: loadingState,
      emptyState: emptyState,
      errorState: errorState,
      responsiveNotes: responsiveNotes,
      figmaRef: figmaRef,
      mockups: mockups,
    );
    screen.validate();

    if (existingIndex >= 0) {
      workingScreens[existingIndex] = screen;
    } else {
      workingScreens.add(screen);
    }
  }

  /// Normalise une chaîne arbitraire en identifiant ASCII `PascalCase` valide.
  static String sanitizePascalCase(
    String raw, {
    String fallback = 'UiElement',
  }) {
    final trimmed = raw.trim();
    if (_strictPascalAsciiPattern.hasMatch(trimmed)) {
      return trimmed;
    }
    if (_camelAsciiPattern.hasMatch(trimmed)) {
      return '${trimmed[0].toUpperCase()}${trimmed.substring(1)}';
    }
    final safeFallback = _strictPascalAsciiPattern.hasMatch(fallback)
        ? fallback
        : 'UiElement';
    final slug = SpecStorageSlug.slugify(
      trimmed,
      fallback: safeFallback,
      separator: '-',
      maxLength: 96,
    );
    final parts = slug
        .split('-')
        .where((part) => part.isNotEmpty)
        .map((part) => '${part[0].toUpperCase()}${part.substring(1)}')
        .toList();
    if (parts.isEmpty) return safeFallback;
    final joined = parts.join();
    if (RegExp(r'^[0-9]').hasMatch(joined)) {
      return '$safeFallback$joined';
    }
    return joined;
  }

  static String? _resolveEffectiveApplicationId({
    required Object? rawApplicationId,
    required bool clearApplicationId,
    required String? existingApplicationId,
    required bool hasExistingById,
    required String? defaultApplicationId,
  }) {
    if (clearApplicationId) return null;
    if (rawApplicationId is String) {
      final trimmed = rawApplicationId.trim();
      if (trimmed == '*' || trimmed.toLowerCase() == 'shared') {
        return null;
      }
      if (trimmed.isNotEmpty) {
        return trimmed;
      }
    }
    if (hasExistingById) {
      return existingApplicationId;
    }
    return defaultApplicationId;
  }

  static FigmaNodeReference? _parseFigmaRefOrUrl({
    required Object? rawRef,
    required Object? rawUrl,
    FigmaNodeReference? fallback,
  }) {
    if (rawRef is Map) {
      final normalizedMap = Map<String, Object?>.from(rawRef);
      final mapUrl = _normalizeHttpUrl(
        (normalizedMap['url'] as String?) ?? (rawUrl as String?) ?? '',
      );
      normalizedMap['url'] = mapUrl;
      final parsed = FigmaNodeReference.fromJson(normalizedMap);
      return parsed.isEmpty ? fallback : parsed;
    }
    final urlCandidate = switch (rawRef) {
      final String s when s.trim().isNotEmpty => s,
      _ => rawUrl is String ? rawUrl : '',
    };
    final normalizedUrl = _normalizeHttpUrl(urlCandidate);
    if (normalizedUrl.isNotEmpty) {
      final parsed = FigmaNodeReference.fromUrl(normalizedUrl);
      parsed.validate();
      return parsed;
    }
    return fallback;
  }

  static String _normalizeHttpUrl(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final lower = trimmed.toLowerCase();
    if (lower.startsWith('figma.com/') || lower.startsWith('www.figma.com/')) {
      return 'https://$trimmed';
    }
    return trimmed;
  }

  static List<FrontendComponentProp> _parseComponentProps(
    List<Object?> rawList,
  ) {
    final props = <FrontendComponentProp>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final name = _nonEmptyString(item['name']);
      if (name == null) continue;
      final type = _nonEmptyString(item['type']) ?? 'String';
      final prop = FrontendComponentProp(
        name: name,
        type: type,
        required: item['required'] == true,
        defaultValue: item['defaultValue'] == null
            ? ''
            : '${item['defaultValue']}',
        description: (item['description'] as String?)?.trim() ?? '',
      );
      prop.validate();
      props.add(prop);
    }
    return props;
  }

  static List<FrontendScreenSlotSpec> _parseScreenSlots(
    List<Object?> rawList, {
    required List<FrontendUiComponentSpec> availableComponents,
    required String? applicationId,
  }) {
    final slots = <FrontendScreenSlotSpec>[];
    final usedIds = <String>{};
    for (var i = 0; i < rawList.length; i++) {
      final item = rawList[i];
      if (item is! Map) continue;
      final zone = UxLayoutZoneName.fromJson(item['zone']);
      final baseId =
          _nonEmptyString(item['id']) ?? 'slot_${zone.name}_${i + 1}';
      var uniqueId = baseId;
      var suffix = 2;
      while (!usedIds.add(uniqueId)) {
        uniqueId = '${baseId}_$suffix';
        suffix++;
      }
      final title =
          _nonEmptyString(item['title']) ??
          _nonEmptyString(item['name']) ??
          zone.label;
      final rawCompRef = _nonEmptyString(item['componentId']);
      final resolvedCompId = _resolveSlotComponentId(
        rawCompRef,
        availableComponents: availableComponents,
        applicationId: applicationId,
      );
      final slot = FrontendScreenSlotSpec(
        id: uniqueId,
        zone: zone,
        title: title,
        componentId: resolvedCompId,
        boundContractName: _nonEmptyString(item['boundContractName']) ?? '',
        testKey: _nonEmptyString(item['testKey']) ?? '',
        notes: (item['notes'] as String?)?.trim() ?? '',
      );
      slot.validate();
      slots.add(slot);
    }
    return slots;
  }

  static String? _resolveSlotComponentId(
    String? rawCompRef, {
    required List<FrontendUiComponentSpec> availableComponents,
    required String? applicationId,
  }) {
    if (rawCompRef == null || rawCompRef.isEmpty) return null;
    if (availableComponents.any((c) => c.id == rawCompRef)) {
      return rawCompRef;
    }
    final lower = rawCompRef.toLowerCase();
    for (final comp in availableComponents) {
      if (comp.applicationId == applicationId &&
          comp.technicalName.toLowerCase() == lower) {
        return comp.id;
      }
    }
    for (final comp in availableComponents) {
      if (comp.matchesApplication(applicationId) &&
          comp.technicalName.toLowerCase() == lower) {
        return comp.id;
      }
    }
    return rawCompRef;
  }

  static List<FrontendFormFieldSpec> _parseFormFields(List<Object?> rawList) {
    final fields = <FrontendFormFieldSpec>[];
    for (final item in rawList) {
      if (item is! Map) continue;
      final name = _nonEmptyString(item['name']);
      if (name == null) continue;
      final label = _nonEmptyString(item['label']) ?? name;
      final controlType = _nonEmptyString(item['controlType']) ?? 'text';
      final field = FrontendFormFieldSpec(
        name: name,
        label: label,
        controlType: controlType,
        required: item['required'] == true,
        validationRule: (item['validationRule'] as String?)?.trim() ?? '',
        linkedRuleCode: (item['linkedRuleCode'] as String?)?.trim() ?? '',
        linkedValueObjectName:
            (item['linkedValueObjectName'] as String?)?.trim() ?? '',
      );
      field.validate();
      fields.add(field);
    }
    return fields;
  }

  static List<FrontendMockupSnapshot> _parseMockups(List<Object?> rawList) {
    final mockups = <FrontendMockupSnapshot>[];
    final seenIds = <String>{};
    for (final item in rawList) {
      final parsed = FrontendMockupSnapshot.fromJson(item);
      if (seenIds.add(parsed.id)) {
        mockups.add(parsed);
      }
    }
    return mockups;
  }

  static String _deduplicateTechnicalName({
    required String candidate,
    required Set<String> usedLowerInScope,
  }) {
    var current = candidate;
    var suffix = 2;
    while (usedLowerInScope.contains(current.toLowerCase())) {
      current = '$candidate$suffix';
      suffix++;
    }
    return current;
  }

  static String _allocateUniqueId({
    required String preferredId,
    required String prefix,
    required Set<String> usedIds,
  }) {
    if (preferredId.isNotEmpty && !usedIds.contains(preferredId)) {
      return preferredId;
    }
    var generated = '${prefix}_${shortid.generate()}';
    var suffix = 2;
    while (usedIds.contains(generated)) {
      generated = '${prefix}_${shortid.generate()}_$suffix';
      suffix++;
    }
    return generated;
  }

  static String _resolveSemVer(Object? raw, {required String fallback}) {
    if (raw is String) {
      var cleaned = raw.trim();
      if (cleaned.startsWith('v') || cleaned.startsWith('V')) {
        cleaned = cleaned.substring(1).trim();
      }
      if (_semVerPattern.hasMatch(cleaned)) {
        return cleaned;
      }
    }
    return _semVerPattern.hasMatch(fallback) ? fallback : '0.1.0';
  }

  static String _normalizeThemeMode(String raw, {required String fallback}) =>
      switch (raw.trim().toLowerCase()) {
        'light' || 'clair' => 'light',
        'dark' || 'sombre' => 'dark',
        'system' || 'auto' || 'systeme' || 'système' => 'system',
        _ => fallback,
      };

  static String _normalizeSurfaceStyle(
    String raw, {
    required String fallback,
  }) => switch (raw.trim().toLowerCase()) {
    'liquidglass' ||
    'liquid_glass' ||
    'liquid-glass' ||
    'glass' ||
    'glassmorphism' => 'liquidGlass',
    'neumorphism' || 'neumorphic' => 'neumorphism',
    'material' || 'material3' || 'm3' => 'material',
    _ => fallback,
  };

  static String? _nonEmptyString(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      if (trimmed.isNotEmpty) return trimmed;
    }
    return null;
  }

  static List<String> _cleanStringList(Object? raw) {
    if (raw is String) {
      final trimmed = raw.trim();
      return trimmed.isEmpty ? const <String>[] : <String>[trimmed];
    }
    if (raw is! List) return const <String>[];
    return <String>[
      for (final item in raw)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    ];
  }

  static ({
    FrontendNavigationSpec navigation,
    int upsertedShellsCount,
    int removedShellsCount,
    int upsertedRoutesCount,
    int removedRoutesCount,
    int upsertedGuardsCount,
    int removedGuardsCount,
    int upsertedDeepLinksCount,
    int removedDeepLinksCount,
    bool errorPolicyUpdated,
  })
  _applyNavigationPatch({
    required FrontendNavigationSpec currentNav,
    required Map<String, Object?> patch,
    required List<FrontendUiComponentSpec> availableComponents,
    required List<FrontendScreenDesignSpec> availableScreens,
    required String? defaultApplicationId,
  }) {
    // 4.1 Shells
    final removeShellIds = _cleanStringList(patch['removeShellIds']).toSet();
    final workingShells = <FrontendShellSpec>[
      for (final s in currentNav.shells)
        if (!removeShellIds.contains(s.id)) s,
    ];
    final removedShellsCount = currentNav.shells.length - workingShells.length;
    var upsertedShellsCount = 0;
    final rawUpsertShells = patch['upsertShells'];
    if (rawUpsertShells != null) {
      if (rawUpsertShells is! List) {
        throw const FormatException(
          'specPatch.upsertShells doit être une liste JSON.',
        );
      }
      for (final rawItem in rawUpsertShells) {
        if (rawItem is! Map) {
          throw const FormatException(
            'Chaque entrée de upsertShells doit être un objet JSON.',
          );
        }
        _upsertSingleShell(
          workingShells: workingShells,
          availableComponents: availableComponents,
          rawItem: rawItem,
          defaultApplicationId: defaultApplicationId,
        );
        upsertedShellsCount++;
      }
    }

    // 4.2 Guards
    final removeGuardIds = _cleanStringList(patch['removeGuardIds']).toSet();
    final workingGuards = <FrontendRouteGuardSpec>[
      for (final g in currentNav.guards)
        if (!removeGuardIds.contains(g.id)) g,
    ];
    final removedGuardsCount = currentNav.guards.length - workingGuards.length;
    var upsertedGuardsCount = 0;
    final rawUpsertGuards = patch['upsertGuards'];
    if (rawUpsertGuards != null) {
      if (rawUpsertGuards is! List) {
        throw const FormatException(
          'specPatch.upsertGuards doit être une liste JSON.',
        );
      }
      for (final rawItem in rawUpsertGuards) {
        if (rawItem is! Map) {
          throw const FormatException(
            'Chaque entrée de upsertGuards doit être un objet JSON.',
          );
        }
        _upsertSingleGuard(
          workingGuards: workingGuards,
          rawItem: rawItem,
          defaultApplicationId: defaultApplicationId,
        );
        upsertedGuardsCount++;
      }
    }

    // 4.3 Routes
    final removeRouteIds = _cleanStringList(patch['removeRouteIds']).toSet();
    final workingRoutes = <FrontendRouteSpec>[
      for (final r in currentNav.routes)
        if (!removeRouteIds.contains(r.id)) r,
    ];
    final removedRoutesCount = currentNav.routes.length - workingRoutes.length;
    var upsertedRoutesCount = 0;
    final rawUpsertRoutes = patch['upsertRoutes'];
    if (rawUpsertRoutes != null) {
      if (rawUpsertRoutes is! List) {
        throw const FormatException(
          'specPatch.upsertRoutes doit être une liste JSON.',
        );
      }
      for (final rawItem in rawUpsertRoutes) {
        if (rawItem is! Map) {
          throw const FormatException(
            'Chaque entrée de upsertRoutes doit être un objet JSON.',
          );
        }
        _upsertSingleRoute(
          workingRoutes: workingRoutes,
          availableShells: workingShells,
          availableGuards: workingGuards,
          availableScreens: availableScreens,
          rawItem: rawItem,
          defaultApplicationId: defaultApplicationId,
        );
        upsertedRoutesCount++;
      }
    }

    // Résolution post-passe des références symboliques (route technicalName/path -> route.id)
    // dans routes.parentRouteId, guards.redirectRouteId, shells.homeRouteId/postLoginRouteId.
    String resolveRouteRef(String rawRef, String? appId) {
      final trimmed = rawRef.trim();
      if (trimmed.isEmpty) return '';
      if (workingRoutes.any((r) => r.id == trimmed)) return trimmed;
      final lower = trimmed.toLowerCase();
      final normPath = FrontendRouteSpec.normalizePath(trimmed).toLowerCase();
      for (final r in workingRoutes) {
        if (r.applicationId == appId &&
            (r.technicalName.toLowerCase() == lower ||
                r.path.toLowerCase() == normPath)) {
          return r.id;
        }
      }
      for (final r in workingRoutes) {
        if (r.matchesApplication(appId) &&
            (r.technicalName.toLowerCase() == lower ||
                r.path.toLowerCase() == normPath)) {
          return r.id;
        }
      }
      return trimmed;
    }

    for (var i = 0; i < workingRoutes.length; i++) {
      final r = workingRoutes[i];
      if (r.parentRouteId.isNotEmpty) {
        final resolvedParent = resolveRouteRef(
          r.parentRouteId,
          r.applicationId,
        );
        if (resolvedParent != r.parentRouteId && resolvedParent != r.id) {
          workingRoutes[i] = r.copyWith(parentRouteId: resolvedParent);
        }
      }
    }
    for (var i = 0; i < workingGuards.length; i++) {
      final g = workingGuards[i];
      if (g.redirectRouteId.isNotEmpty) {
        final resolved = resolveRouteRef(g.redirectRouteId, g.applicationId);
        if (resolved != g.redirectRouteId) {
          workingGuards[i] = g.copyWith(redirectRouteId: resolved);
        }
      }
    }
    for (var i = 0; i < workingShells.length; i++) {
      final s = workingShells[i];
      final resolvedHome = s.homeRouteId.isNotEmpty
          ? resolveRouteRef(s.homeRouteId, s.applicationId)
          : '';
      final resolvedPost = s.postLoginRouteId.isNotEmpty
          ? resolveRouteRef(s.postLoginRouteId, s.applicationId)
          : '';
      if (resolvedHome != s.homeRouteId || resolvedPost != s.postLoginRouteId) {
        workingShells[i] = s.copyWith(
          homeRouteId: resolvedHome,
          postLoginRouteId: resolvedPost,
        );
      }
    }

    // 4.4 Deep Links
    final removeDeepLinkIds = _cleanStringList(
      patch['removeDeepLinkIds'],
    ).toSet();
    final workingDeepLinks = <FrontendDeepLinkSpec>[
      for (final d in currentNav.deepLinks)
        if (!removeDeepLinkIds.contains(d.id)) d,
    ];
    final removedDeepLinksCount =
        currentNav.deepLinks.length - workingDeepLinks.length;
    var upsertedDeepLinksCount = 0;
    final rawUpsertDeepLinks = patch['upsertDeepLinks'];
    if (rawUpsertDeepLinks != null) {
      if (rawUpsertDeepLinks is! List) {
        throw const FormatException(
          'specPatch.upsertDeepLinks doit être une liste JSON.',
        );
      }
      for (final rawItem in rawUpsertDeepLinks) {
        if (rawItem is! Map) {
          throw const FormatException(
            'Chaque entrée de upsertDeepLinks doit être un objet JSON.',
          );
        }
        _upsertSingleDeepLink(
          workingDeepLinks: workingDeepLinks,
          resolveRouteRef: resolveRouteRef,
          rawItem: rawItem,
          defaultApplicationId: defaultApplicationId,
        );
        upsertedDeepLinksCount++;
      }
    }

    // 4.5 ErrorPolicy
    var nextErrorPolicy = currentNav.errorPolicy;
    final rawErrorPolicy = patch['errorPolicy'];
    if (rawErrorPolicy != null) {
      if (rawErrorPolicy is! Map) {
        throw const FormatException(
          'specPatch.errorPolicy doit être un objet JSON.',
        );
      }
      final rawNotFound = rawErrorPolicy.containsKey('notFoundRouteId')
          ? ((rawErrorPolicy['notFoundRouteId'] as String?)?.trim() ?? '')
          : currentNav.errorPolicy.notFoundRouteId;
      final rawForbidden = rawErrorPolicy.containsKey('forbiddenRouteId')
          ? ((rawErrorPolicy['forbiddenRouteId'] as String?)?.trim() ?? '')
          : currentNav.errorPolicy.forbiddenRouteId;
      final rawUnauth =
          rawErrorPolicy.containsKey('unauthorizedRedirectRouteId')
          ? ((rawErrorPolicy['unauthorizedRedirectRouteId'] as String?)
                    ?.trim() ??
                '')
          : currentNav.errorPolicy.unauthorizedRedirectRouteId;
      nextErrorPolicy = currentNav.errorPolicy.copyWith(
        notFoundRouteId: rawNotFound.isEmpty
            ? ''
            : resolveRouteRef(rawNotFound, defaultApplicationId),
        forbiddenRouteId: rawForbidden.isEmpty
            ? ''
            : resolveRouteRef(rawForbidden, defaultApplicationId),
        unauthorizedRedirectRouteId: rawUnauth.isEmpty
            ? ''
            : resolveRouteRef(rawUnauth, defaultApplicationId),
        errorFallbackMessage:
            rawErrorPolicy.containsKey('errorFallbackMessage') &&
                rawErrorPolicy['errorFallbackMessage'] is String
            ? (rawErrorPolicy['errorFallbackMessage'] as String).trim()
            : currentNav.errorPolicy.errorFallbackMessage,
        allowRetryAction: rawErrorPolicy['allowRetryAction'] is bool
            ? rawErrorPolicy['allowRetryAction'] as bool
            : currentNav.errorPolicy.allowRetryAction,
      );
    }
    final errorPolicyUpdated = nextErrorPolicy != currentNav.errorPolicy;

    final nextNav = currentNav.copyWith(
      shells: workingShells,
      routes: workingRoutes,
      guards: workingGuards,
      deepLinks: workingDeepLinks,
      errorPolicy: nextErrorPolicy,
    );
    nextNav.validate();

    return (
      navigation: nextNav,
      upsertedShellsCount: upsertedShellsCount,
      removedShellsCount: removedShellsCount,
      upsertedRoutesCount: upsertedRoutesCount,
      removedRoutesCount: removedRoutesCount,
      upsertedGuardsCount: upsertedGuardsCount,
      removedGuardsCount: removedGuardsCount,
      upsertedDeepLinksCount: upsertedDeepLinksCount,
      removedDeepLinksCount: removedDeepLinksCount,
      errorPolicyUpdated: errorPolicyUpdated,
    );
  }

  static void _upsertSingleShell({
    required List<FrontendShellSpec> workingShells,
    required List<FrontendUiComponentSpec> availableComponents,
    required Map<Object?, Object?> rawItem,
    required String? defaultApplicationId,
  }) {
    final rawId = _nonEmptyString(rawItem['id']) ?? '';
    var existingIndex = rawId.isNotEmpty
        ? workingShells.indexWhere((s) => s.id == rawId)
        : -1;
    final effectiveAppId = _resolveEffectiveApplicationId(
      rawApplicationId: rawItem['applicationId'],
      clearApplicationId: rawItem['clearApplicationId'] == true,
      existingApplicationId: existingIndex >= 0
          ? workingShells[existingIndex].applicationId
          : null,
      hasExistingById: existingIndex >= 0,
      defaultApplicationId: defaultApplicationId,
    );
    final rawName = _nonEmptyString(rawItem['name']) ?? '';
    final rawTech = _nonEmptyString(rawItem['technicalName']) ?? '';
    final baseTech = sanitizePascalCase(
      rawTech.isNotEmpty ? rawTech : rawName,
      fallback: 'AppShell',
    );
    if (existingIndex < 0) {
      existingIndex = workingShells.indexWhere(
        (s) =>
            s.applicationId == effectiveAppId &&
            s.technicalName.toLowerCase() == baseTech.toLowerCase(),
      );
    }
    final existing = existingIndex >= 0 ? workingShells[existingIndex] : null;
    final usedIds = <String>{
      for (var i = 0; i < workingShells.length; i++)
        if (i != existingIndex) workingShells[i].id,
    };
    final effectiveId = existing?.id ??
        _allocateUniqueId(
          preferredId: rawId,
          prefix: 'fe_shell',
          usedIds: usedIds,
        );
    final usedTechInScope = <String>{
      for (var i = 0; i < workingShells.length; i++)
        if (i != existingIndex &&
            workingShells[i].applicationId == effectiveAppId)
          workingShells[i].technicalName.toLowerCase(),
    };
    final uniqueTech = _deduplicateTechnicalName(
      candidate: baseTech,
      usedLowerInScope: usedTechInScope,
    );
    final linkedComps = rawItem.containsKey('linkedComponentIds')
        ? <String>[
            for (final ref in _cleanStringList(rawItem['linkedComponentIds']))
              _resolveSlotComponentId(
                    ref,
                    availableComponents: availableComponents,
                    applicationId: effectiveAppId,
                  ) ??
                  ref,
          ]
        : (existing?.linkedComponentIds ?? const <String>[]);

    final shell = FrontendShellSpec(
      id: effectiveId,
      technicalName: uniqueTech,
      name: rawName.isNotEmpty ? rawName : (existing?.name ?? uniqueTech),
      applicationId: effectiveAppId,
      desktopPattern: rawItem['desktopPattern'] != null
          ? UxShellPattern.fromJson(rawItem['desktopPattern'])
          : (existing?.desktopPattern ?? UxShellPattern.navigationRail),
      tabletPattern: rawItem['tabletPattern'] != null
          ? UxShellPattern.fromJson(rawItem['tabletPattern'])
          : (existing?.tabletPattern ?? UxShellPattern.navigationRail),
      mobilePattern: rawItem['mobilePattern'] != null
          ? UxShellPattern.fromJson(rawItem['mobilePattern'])
          : (existing?.mobilePattern ?? UxShellPattern.tabs),
      persistenceMode: rawItem['persistenceMode'] != null
          ? FrontendShellPersistenceMode.fromJson(rawItem['persistenceMode'])
          : (existing?.persistenceMode ??
                FrontendShellPersistenceMode.indexedStack),
      hasAppBar: rawItem['hasAppBar'] is bool
          ? rawItem['hasAppBar'] as bool
          : (existing?.hasAppBar ?? true),
      hasBreadcrumbs: rawItem['hasBreadcrumbs'] is bool
          ? rawItem['hasBreadcrumbs'] as bool
          : (existing?.hasBreadcrumbs ?? true),
      hasGlobalSearch: rawItem['hasGlobalSearch'] is bool
          ? rawItem['hasGlobalSearch'] as bool
          : (existing?.hasGlobalSearch ?? false),
      hasOfflineBanner: rawItem['hasOfflineBanner'] is bool
          ? rawItem['hasOfflineBanner'] as bool
          : (existing?.hasOfflineBanner ?? false),
      homeRouteId: rawItem.containsKey('homeRouteId')
          ? ((rawItem['homeRouteId'] as String?)?.trim() ?? '')
          : (existing?.homeRouteId ?? ''),
      postLoginRouteId: rawItem.containsKey('postLoginRouteId')
          ? ((rawItem['postLoginRouteId'] as String?)?.trim() ?? '')
          : (existing?.postLoginRouteId ?? ''),
      linkedComponentIds: linkedComps,
      notes: rawItem.containsKey('notes')
          ? ((rawItem['notes'] as String?)?.trim() ?? '')
          : (existing?.notes ?? ''),
    );
    shell.validate();
    if (existingIndex >= 0) {
      workingShells[existingIndex] = shell;
    } else {
      workingShells.add(shell);
    }
  }

  static void _upsertSingleGuard({
    required List<FrontendRouteGuardSpec> workingGuards,
    required Map<Object?, Object?> rawItem,
    required String? defaultApplicationId,
  }) {
    final rawId = _nonEmptyString(rawItem['id']) ?? '';
    var existingIndex = rawId.isNotEmpty
        ? workingGuards.indexWhere((g) => g.id == rawId)
        : -1;
    final effectiveAppId = _resolveEffectiveApplicationId(
      rawApplicationId: rawItem['applicationId'],
      clearApplicationId: rawItem['clearApplicationId'] == true,
      existingApplicationId: existingIndex >= 0
          ? workingGuards[existingIndex].applicationId
          : null,
      hasExistingById: existingIndex >= 0,
      defaultApplicationId: defaultApplicationId,
    );
    final rawName = _nonEmptyString(rawItem['name']) ?? '';
    final rawTech = _nonEmptyString(rawItem['technicalName']) ?? '';
    final baseTech = sanitizePascalCase(
      rawTech.isNotEmpty ? rawTech : rawName,
      fallback: 'RouteGuard',
    );
    if (existingIndex < 0) {
      existingIndex = workingGuards.indexWhere(
        (g) =>
            g.applicationId == effectiveAppId &&
            g.technicalName.toLowerCase() == baseTech.toLowerCase(),
      );
    }
    final existing = existingIndex >= 0 ? workingGuards[existingIndex] : null;
    final usedIds = <String>{
      for (var i = 0; i < workingGuards.length; i++)
        if (i != existingIndex) workingGuards[i].id,
    };
    final effectiveId = existing?.id ??
        _allocateUniqueId(
          preferredId: rawId,
          prefix: 'fe_guard',
          usedIds: usedIds,
        );
    final usedTechInScope = <String>{
      for (var i = 0; i < workingGuards.length; i++)
        if (i != existingIndex &&
            workingGuards[i].applicationId == effectiveAppId)
          workingGuards[i].technicalName.toLowerCase(),
    };
    final uniqueTech = _deduplicateTechnicalName(
      candidate: baseTech,
      usedLowerInScope: usedTechInScope,
    );

    final rawPriority = rawItem['priority'];
    final priority = switch (rawPriority) {
      final int v => v < 0 ? 0 : v,
      final num v when v.isFinite => v.round() < 0 ? 0 : v.round(),
      final String s when int.tryParse(s.trim()) != null => int.parse(
        s.trim(),
      ).clamp(0, 9999),
      _ => existing?.priority ?? 10,
    };
    final guard = FrontendRouteGuardSpec(
      id: effectiveId,
      technicalName: uniqueTech,
      name: rawName.isNotEmpty ? rawName : (existing?.name ?? uniqueTech),
      kind: rawItem['kind'] != null
          ? FrontendGuardKind.fromJson(rawItem['kind'])
          : (existing?.kind ?? FrontendGuardKind.authentication),
      applicationId: effectiveAppId,
      priority: priority,
      reactiveStateSource: rawItem.containsKey('reactiveStateSource')
          ? ((rawItem['reactiveStateSource'] as String?)?.trim() ?? '')
          : (existing?.reactiveStateSource ?? ''),
      requiredRolesOrPermissions:
          rawItem.containsKey('requiredRolesOrPermissions')
          ? _cleanStringList(rawItem['requiredRolesOrPermissions'])
          : (existing?.requiredRolesOrPermissions ?? const <String>[]),
      linkedRuleCodes: rawItem.containsKey('linkedRuleCodes')
          ? _cleanStringList(rawItem['linkedRuleCodes'])
          : (existing?.linkedRuleCodes ?? const <String>[]),
      failureAction: rawItem['failureAction'] != null
          ? FrontendGuardFailureAction.fromJson(rawItem['failureAction'])
          : (existing?.failureAction ?? FrontendGuardFailureAction.redirect),
      redirectRouteId: rawItem.containsKey('redirectRouteId')
          ? ((rawItem['redirectRouteId'] as String?)?.trim() ?? '')
          : (existing?.redirectRouteId ?? ''),
      preserveRedirectParam: rawItem['preserveRedirectParam'] is bool
          ? rawItem['preserveRedirectParam'] as bool
          : (existing?.preserveRedirectParam ?? true),
      redirectParamName: _nonEmptyString(rawItem['redirectParamName']) ??
          existing?.redirectParamName ??
          'redirect',
      enforceInternalRelativeRedirect:
          rawItem['enforceInternalRelativeRedirect'] is bool
          ? rawItem['enforceInternalRelativeRedirect'] as bool
          : (existing?.enforceInternalRelativeRedirect ?? true),
      version: _resolveSemVer(
        rawItem['version'],
        fallback: existing?.version ?? '0.1.0',
      ),
      states: rawItem['states'] is Map
          ? parseContractStatesJson(rawItem['states'])
          : (existing?.states ??
                const <ContractStage, ContractStatus>{
                  ContractStage.design: ContractStatus.inProgress,
                }),
      description: rawItem.containsKey('description')
          ? ((rawItem['description'] as String?)?.trim() ?? '')
          : (existing?.description ?? ''),
    );
    guard.validate();
    if (existingIndex >= 0) {
      workingGuards[existingIndex] = guard;
    } else {
      workingGuards.add(guard);
    }
  }

  static void _upsertSingleRoute({
    required List<FrontendRouteSpec> workingRoutes,
    required List<FrontendShellSpec> availableShells,
    required List<FrontendRouteGuardSpec> availableGuards,
    required List<FrontendScreenDesignSpec> availableScreens,
    required Map<Object?, Object?> rawItem,
    required String? defaultApplicationId,
  }) {
    final rawId = _nonEmptyString(rawItem['id']) ?? '';
    var existingIndex = rawId.isNotEmpty
        ? workingRoutes.indexWhere((r) => r.id == rawId)
        : -1;
    final effectiveAppId = _resolveEffectiveApplicationId(
      rawApplicationId: rawItem['applicationId'],
      clearApplicationId: rawItem['clearApplicationId'] == true,
      existingApplicationId: existingIndex >= 0
          ? workingRoutes[existingIndex].applicationId
          : null,
      hasExistingById: existingIndex >= 0,
      defaultApplicationId: defaultApplicationId,
    );
    final rawName = _nonEmptyString(rawItem['name']) ?? '';
    final rawTech = _nonEmptyString(rawItem['technicalName']) ?? '';
    final rawPath = _nonEmptyString(rawItem['path']) ?? '';
    final baseTech = sanitizePascalCase(
      rawTech.isNotEmpty ? rawTech : rawName,
      fallback: 'AppRoute',
    );
    if (existingIndex < 0) {
      existingIndex = workingRoutes.indexWhere(
        (r) =>
            r.applicationId == effectiveAppId &&
            r.technicalName.toLowerCase() == baseTech.toLowerCase(),
      );
    }
    if (existingIndex < 0 && rawPath.isNotEmpty) {
      final normPath = FrontendRouteSpec.normalizePath(rawPath).toLowerCase();
      existingIndex = workingRoutes.indexWhere(
        (r) =>
            r.applicationId == effectiveAppId &&
            r.path.toLowerCase() == normPath,
      );
    }
    final existing = existingIndex >= 0 ? workingRoutes[existingIndex] : null;
    final usedIds = <String>{
      for (var i = 0; i < workingRoutes.length; i++)
        if (i != existingIndex) workingRoutes[i].id,
    };
    final effectiveId = existing?.id ??
        _allocateUniqueId(
          preferredId: rawId,
          prefix: 'fe_route',
          usedIds: usedIds,
        );
    final usedTechInScope = <String>{
      for (var i = 0; i < workingRoutes.length; i++)
        if (i != existingIndex &&
            workingRoutes[i].applicationId == effectiveAppId)
          workingRoutes[i].technicalName.toLowerCase(),
    };
    final uniqueTech = _deduplicateTechnicalName(
      candidate: baseTech,
      usedLowerInScope: usedTechInScope,
    );
    final effectivePath = rawPath.isNotEmpty
        ? FrontendRouteSpec.normalizePath(rawPath)
        : (existing?.path ??
              '/${SpecStorageSlug.slugify(rawName.isNotEmpty ? rawName : uniqueTech, fallback: 'page', separator: '-')}');

    String? resolveShell(Object? raw) {
      final s = _nonEmptyString(raw);
      if (s == null) return null;
      if (availableShells.any((sh) => sh.id == s)) return s;
      final lower = s.toLowerCase();
      for (final sh in availableShells) {
        if (sh.matchesApplication(effectiveAppId) &&
            sh.technicalName.toLowerCase() == lower) {
          return sh.id;
        }
      }
      return s;
    }

    String? resolveScreen(Object? raw) {
      final s = _nonEmptyString(raw);
      if (s == null) return null;
      if (availableScreens.any((sc) => sc.id == s)) return s;
      final lower = s.toLowerCase();
      for (final sc in availableScreens) {
        if (sc.matchesApplication(effectiveAppId) &&
            (sc.technicalName.toLowerCase() == lower ||
                (sc.code.isNotEmpty && sc.code.toLowerCase() == lower))) {
          return sc.id;
        }
      }
      return s;
    }

    List<String> resolveGuards(Object? raw) {
      final refs = _cleanStringList(raw);
      final out = <String>[];
      final seen = <String>{};
      for (final ref in refs) {
        String resolved = ref;
        if (!availableGuards.any((g) => g.id == ref)) {
          final lower = ref.toLowerCase();
          final match = availableGuards
              .where(
                (g) =>
                    g.matchesApplication(effectiveAppId) &&
                    g.technicalName.toLowerCase() == lower,
              )
              .firstOrNull;
          if (match != null) resolved = match.id;
        }
        if (seen.add(resolved)) out.add(resolved);
      }
      return out;
    }

    final parsedParams = rawItem['params'] is List
        ? <FrontendRouteParamSpec>[
            for (final item in rawItem['params'] as List)
              if (item is Map) FrontendRouteParamSpec.fromJson(item),
          ]
        : (existing?.params ?? const <FrontendRouteParamSpec>[]);

    final presentation = rawItem['presentation'] != null
        ? FrontendRoutePresentation.fromJson(rawItem['presentation'])
        : (existing?.presentation ?? FrontendRoutePresentation.page);

    final rawOrder = rawItem['navOrder'];
    final navOrder = switch (rawOrder) {
      final int v => v,
      final num v when v.isFinite => v.round(),
      final String s when int.tryParse(s.trim()) != null => int.parse(s.trim()),
      _ => existing?.navOrder ?? 0,
    };

    final route = FrontendRouteSpec(
      id: effectiveId,
      technicalName: uniqueTech,
      routeName: rawItem.containsKey('routeName')
          ? ((rawItem['routeName'] as String?)?.trim() ?? '')
          : (existing?.routeName ?? ''),
      name: rawName.isNotEmpty ? rawName : (existing?.name ?? uniqueTech),
      path: effectivePath,
      applicationId: effectiveAppId,
      sourceUxRouteId: _nonEmptyString(rawItem['sourceUxRouteId']) ??
          existing?.sourceUxRouteId ??
          '',
      linkedScreenId: rawItem.containsKey('linkedScreenId')
          ? resolveScreen(rawItem['linkedScreenId'])
          : existing?.linkedScreenId,
      shellId: rawItem.containsKey('shellId')
          ? resolveShell(rawItem['shellId'])
          : existing?.shellId,
      parentRouteId: rawItem.containsKey('parentRouteId')
          ? ((rawItem['parentRouteId'] as String?)?.trim() ?? '')
          : (existing?.parentRouteId ?? ''),
      presentation: presentation,
      showInPrimaryNav: rawItem['showInPrimaryNav'] is bool
          ? rawItem['showInPrimaryNav'] as bool
          : (existing?.showInPrimaryNav ?? !presentation.isModal),
      navOrder: navOrder,
      iconName: _nonEmptyString(rawItem['iconName']) ??
          existing?.iconName ??
          'alt_route_rounded',
      badgeSource: rawItem.containsKey('badgeSource')
          ? ((rawItem['badgeSource'] as String?)?.trim() ?? '')
          : (existing?.badgeSource ?? ''),
      isPublic: rawItem['isPublic'] is bool
          ? rawItem['isPublic'] as bool
          : (existing?.isPublic ?? false),
      guardIds: rawItem.containsKey('guardIds')
          ? resolveGuards(rawItem['guardIds'])
          : (existing?.guardIds ?? const <String>[]),
      params: parsedParams,
      version: _resolveSemVer(
        rawItem['version'],
        fallback: existing?.version ?? '0.1.0',
      ),
      states: rawItem['states'] is Map
          ? parseContractStatesJson(rawItem['states'])
          : (existing?.states ??
                const <ContractStage, ContractStatus>{
                  ContractStage.design: ContractStatus.inProgress,
                }),
      notes: rawItem.containsKey('notes')
          ? ((rawItem['notes'] as String?)?.trim() ?? '')
          : (existing?.notes ?? ''),
    );
    route.validate();
    if (existingIndex >= 0) {
      workingRoutes[existingIndex] = route;
    } else {
      workingRoutes.add(route);
    }
  }

  static void _upsertSingleDeepLink({
    required List<FrontendDeepLinkSpec> workingDeepLinks,
    required String Function(String rawRef, String? appId) resolveRouteRef,
    required Map<Object?, Object?> rawItem,
    required String? defaultApplicationId,
  }) {
    final rawId = _nonEmptyString(rawItem['id']) ?? '';
    var existingIndex = rawId.isNotEmpty
        ? workingDeepLinks.indexWhere((d) => d.id == rawId)
        : -1;
    final effectiveAppId = _resolveEffectiveApplicationId(
      rawApplicationId: rawItem['applicationId'],
      clearApplicationId: rawItem['clearApplicationId'] == true,
      existingApplicationId: existingIndex >= 0
          ? workingDeepLinks[existingIndex].applicationId
          : null,
      hasExistingById: existingIndex >= 0,
      defaultApplicationId: defaultApplicationId,
    );
    final rawUri = _nonEmptyString(rawItem['uriPattern']) ?? '';
    if (existingIndex < 0 && rawUri.isNotEmpty) {
      existingIndex = workingDeepLinks.indexWhere(
        (d) =>
            d.applicationId == effectiveAppId &&
            d.uriPattern.toLowerCase() == rawUri.toLowerCase(),
      );
    }
    final existing = existingIndex >= 0
        ? workingDeepLinks[existingIndex]
        : null;
    final usedIds = <String>{
      for (var i = 0; i < workingDeepLinks.length; i++)
        if (i != existingIndex) workingDeepLinks[i].id,
    };
    final effectiveId = existing?.id ??
        _allocateUniqueId(
          preferredId: rawId,
          prefix: 'fe_dl',
          usedIds: usedIds,
        );
    final rawTarget = rawItem.containsKey('targetRouteId')
        ? ((rawItem['targetRouteId'] as String?)?.trim() ?? '')
        : (existing?.targetRouteId ?? '');
    final mapping = <String, String>{};
    if (rawItem['paramMapping'] is Map) {
      for (final entry in (rawItem['paramMapping'] as Map).entries) {
        final k = entry.key?.toString().trim() ?? '';
        final v = entry.value?.toString().trim() ?? '';
        if (k.isNotEmpty && v.isNotEmpty) mapping[k] = v;
      }
    } else if (existing != null) {
      mapping.addAll(existing.paramMapping);
    }
    final link = FrontendDeepLinkSpec(
      id: effectiveId,
      name: _nonEmptyString(rawItem['name']) ??
          existing?.name ??
          (rawUri.isNotEmpty ? rawUri : 'Deep link'),
      uriPattern: rawUri.isNotEmpty ? rawUri : (existing?.uriPattern ?? '/'),
      applicationId: effectiveAppId,
      targetRouteId: rawTarget.isEmpty
          ? ''
          : resolveRouteRef(rawTarget, effectiveAppId),
      paramMapping: mapping,
      unauthenticatedPolicy: rawItem['unauthenticatedPolicy'] != null
          ? FrontendDeepLinkUnauthPolicy.fromJson(
              rawItem['unauthenticatedPolicy'],
            )
          : (existing?.unauthenticatedPolicy ??
                FrontendDeepLinkUnauthPolicy.preserveAndRedirectLogin),
      fallbackUrl: rawItem.containsKey('fallbackUrl')
          ? ((rawItem['fallbackUrl'] as String?)?.trim() ?? '')
          : (existing?.fallbackUrl ?? ''),
      notes: rawItem.containsKey('notes')
          ? ((rawItem['notes'] as String?)?.trim() ?? '')
          : (existing?.notes ?? ''),
    );
    link.validate();
    if (existingIndex >= 0) {
      workingDeepLinks[existingIndex] = link;
    } else {
      workingDeepLinks.add(link);
    }
  }

  static String _buildPatchSummary({
    required bool tokensUpdated,
    required int upsertedComponentsCount,
    required int removedComponentsCount,
    required int upsertedScreensCount,
    required int removedScreensCount,
    int upsertedShellsCount = 0,
    int removedShellsCount = 0,
    int upsertedRoutesCount = 0,
    int removedRoutesCount = 0,
    int upsertedGuardsCount = 0,
    int removedGuardsCount = 0,
    int upsertedDeepLinksCount = 0,
    int removedDeepLinksCount = 0,
    bool errorPolicyUpdated = false,
  }) {
    final parts = <String>[
      if (tokensUpdated) 'Tokens Design System mis à jour',
      if (upsertedComponentsCount > 0)
        '$upsertedComponentsCount composant(s) UI créé(s)/mis à jour',
      if (removedComponentsCount > 0)
        '-$removedComponentsCount composant(s) UI supprimé(s)',
      if (upsertedScreensCount > 0)
        '$upsertedScreensCount écran(s) Frontend créé(s)/mis à jour',
      if (removedScreensCount > 0)
        '-$removedScreensCount écran(s) Frontend supprimé(s)',
      if (upsertedShellsCount > 0)
        '$upsertedShellsCount shell(s) créé(s)/mis à jour',
      if (removedShellsCount > 0) '-$removedShellsCount shell(s) supprimé(s)',
      if (upsertedRoutesCount > 0)
        '$upsertedRoutesCount route(s) créée(s)/mise(s) à jour',
      if (removedRoutesCount > 0) '-$removedRoutesCount route(s) supprimée(s)',
      if (upsertedGuardsCount > 0)
        '$upsertedGuardsCount guard(s) créé(s)/mis à jour',
      if (removedGuardsCount > 0) '-$removedGuardsCount guard(s) supprimé(s)',
      if (upsertedDeepLinksCount > 0)
        '$upsertedDeepLinksCount deep link(s) créé(s)/mis à jour',
      if (removedDeepLinksCount > 0)
        '-$removedDeepLinksCount deep link(s) supprimé(s)',
      if (errorPolicyUpdated) 'Politique d’erreurs mise à jour',
    ];
    return parts.isEmpty ? 'Aucune modification appliquée' : parts.join(' · ');
  }
}

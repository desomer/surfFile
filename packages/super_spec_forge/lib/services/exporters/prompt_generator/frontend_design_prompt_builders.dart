/// Générateurs des sections Markdown de conception Frontend (Design System,
/// tokens, composants UI atomiques, écrans/formulaires et références Figma MCP /
/// maquettes) ainsi que des prompts individuels rattachés aux items
/// [BuildDesignItemKind.uiComponent] et [BuildDesignItemKind.frontScreen].
library;

import '../../../models/build_design_item.dart';
import '../../../models/build_tech_stack_profile.dart';
import '../../../models/business_object_model_preferences.dart';
import '../../../models/company_glossary.dart';
import '../../../models/domain_catalog.dart';
import '../../../models/frontend_design_spec.dart';
import '../../spec_storage_slug.dart';
import 'prompt_evolution_sections.dart';
import 'prompt_generator_models.dart';
import 'prompt_markdown_sections.dart';
import 'prompt_yaml_header_builder.dart';

/// Utilitaires de formatage Markdown des spécifications [FrontendDesignSpec]
/// injectées dans les prompts **Front Presentation** et **Boilerplate**.
abstract final class FrontendDesignPromptSections {
  /// Injecte la section complète
  /// `## Conception Frontend du domaine (Design System, Composants & Écrans)`
  /// dans les prompts `frontPresentation` lorsque le domaine possède un
  /// [FrontendDesignSpec] non vide et que la stack cible est Frontend.
  static void writeDomainFrontendPresentationSection(
    StringBuffer buf, {
    required FunctionalDomain domain,
    required BuildTechStackProfile techStack,
    required BuildHexaPromptRole role,
    Microservice? targetService,
    String? targetApplicationId,
    List<BuildDesignItem> selectedItems = const <BuildDesignItem>[],
  }) {
    final frontend = domain.frontendDesign;
    if (frontend == null ||
        !frontend.hasContent ||
        !techStack.stackType.isFrontend) {
      return;
    }

    final effectiveAppId = targetApplicationId ?? targetService?.id;
    final matchingComponents = frontend.componentsForApplication(
      effectiveAppId,
    );
    final matchingScreens = frontend.screensForApplication(effectiveAppId);

    bool isSelectedComponent(FrontendUiComponentSpec comp) => selectedItems.any(
      (item) =>
          item.kind == BuildDesignItemKind.uiComponent &&
          (item.id == comp.id ||
              item.name.toLowerCase() == comp.technicalName.toLowerCase()),
    );

    bool isSelectedScreen(FrontendScreenDesignSpec scr) => selectedItems.any(
      (item) =>
          item.kind == BuildDesignItemKind.frontScreen &&
          (item.id == scr.id ||
              item.name.toLowerCase() == scr.technicalName.toLowerCase()),
    );

    final orderedComponents = <FrontendUiComponentSpec>[
      for (final c in matchingComponents)
        if (isSelectedComponent(c)) c,
      for (final c in matchingComponents)
        if (!isSelectedComponent(c)) c,
    ];
    final orderedScreens = <FrontendScreenDesignSpec>[
      for (final s in matchingScreens)
        if (isSelectedScreen(s)) s,
      for (final s in matchingScreens)
        if (!isSelectedScreen(s)) s,
    ];

    final prioritizedNames = <String>[
      for (final c in orderedComponents)
        if (isSelectedComponent(c)) '`${c.technicalName}`',
      for (final s in orderedScreens)
        if (isSelectedScreen(s)) '`${s.technicalName}`',
    ];

    final isImpl = role == BuildHexaPromptRole.implementation;
    buf
      ..writeln()
      ..writeln(
        '## Conception Frontend du domaine (Design System, Composants & Écrans)',
      )
      ..writeln(
        isImpl
            ? 'Implémente fidèlement les tokens du Design System, les composants UI réutilisables et les écrans/formulaires ci-dessous sans jamais coder en dur de couleurs hexadécimales, polices ou rayons hors thème.'
            : 'Couvre par des tests unitaires / tests de composants et widgets les états visuels (`loading`, `empty`, `error`, `data`), les clés de test (`testKey` / `testKeyPattern`), les validations de formulaires et l’accessibilité WCAG spécifiés ci-dessous.',
      );

    if (prioritizedNames.isNotEmpty) {
      buf.writeln(
        '- **Éléments prioritaires sélectionnés** : ${prioritizedNames.join(', ')} '
        '(les tokens partagés et les autres composants du Design System sont fournis ci-dessous pour préserver la cohérence globale).',
      );
    }
    buf.writeln();

    _writeDesignTokensSubsection(
      buf,
      tokens: frontend.tokens,
      heading: '### 1. Design System & Tokens',
    );

    buf.writeln('### 2. Composants UI réutilisables');
    if (orderedComponents.isEmpty) {
      buf
        ..writeln(
          '_Aucun composant UI spécifique déclaré pour cette portée applicative._',
        )
        ..writeln();
    } else {
      for (final comp in orderedComponents) {
        _writeComponentBullet(
          buf,
          comp: comp,
          prioritized: isSelectedComponent(comp),
          isUnitTest: !isImpl,
        );
      }
      buf.writeln();
    }

    buf.writeln('### 3. Écrans, Vues & Formulaires');
    if (orderedScreens.isEmpty) {
      buf
        ..writeln(
          '_Aucun écran Frontend spécifique déclaré pour cette portée applicative._',
        )
        ..writeln();
    } else {
      for (final scr in orderedScreens) {
        _writeScreenBullet(
          buf,
          screen: scr,
          frontend: frontend,
          prioritized: isSelectedScreen(scr),
          isUnitTest: !isImpl,
        );
      }
      buf.writeln();
    }

    writeFigmaAndMockupsSubsection(
      buf,
      figmaLibrary: frontend.tokens.figmaLibrary,
      components: orderedComponents,
      screens: orderedScreens,
    );
  }

  /// Injecte la section complète
  /// `## Conception Navigation, Shell & Guards du domaine` dans les prompts
  /// `frontNavigation` lorsque le domaine possède un [FrontendNavigationSpec]
  /// non vide et que la stack cible est Frontend.
  static void writeDomainFrontendNavigationSection(
    StringBuffer buf, {
    required FunctionalDomain domain,
    required BuildTechStackProfile techStack,
    required BuildHexaPromptRole role,
    Microservice? targetService,
    String? targetApplicationId,
    List<BuildDesignItem> selectedItems = const <BuildDesignItem>[],
  }) {
    final frontend = domain.frontendDesign;
    if (frontend == null ||
        !frontend.navigation.hasContent ||
        !techStack.stackType.isFrontend) {
      return;
    }

    final nav = frontend.navigation;
    final effectiveAppId = targetApplicationId ?? targetService?.id;
    final shells = nav.shellsForApplication(effectiveAppId);
    final routes = nav.routesForApplication(effectiveAppId);
    final guards = nav.guardsForApplication(effectiveAppId);
    final deepLinks = nav.deepLinksForApplication(effectiveAppId);

    bool isSelectedRoute(FrontendRouteSpec route) => selectedItems.any(
      (item) =>
          item.kind == BuildDesignItemKind.frontRoute &&
          (item.id == route.id ||
              item.name.toLowerCase() == route.technicalName.toLowerCase()),
    );

    bool isSelectedGuard(FrontendRouteGuardSpec guard) => selectedItems.any(
      (item) =>
          item.kind == BuildDesignItemKind.frontGuard &&
          (item.id == guard.id ||
              item.name.toLowerCase() == guard.technicalName.toLowerCase()),
    );

    final orderedRoutes = <FrontendRouteSpec>[
      for (final r in routes)
        if (isSelectedRoute(r)) r,
      for (final r in routes)
        if (!isSelectedRoute(r)) r,
    ];
    final orderedGuards = <FrontendRouteGuardSpec>[
      for (final g in guards)
        if (isSelectedGuard(g)) g,
      for (final g in guards)
        if (!isSelectedGuard(g)) g,
    ];

    final isImpl = role == BuildHexaPromptRole.implementation;
    buf
      ..writeln()
      ..writeln('## Conception Navigation, Shell & Guards du domaine')
      ..writeln(
        isImpl
            ? 'Implémente fidèlement les shells responsives, l’arborescence de routes typées et leurs paramètres, le pipeline ordonné de guards réactifs (avec protection anti-open-redirect), les deep links et la politique d’erreurs ci-dessous selon la stack cible.'
            : 'Couvre par des tests déterministes l’ensemble des guards (redirections, 403, anti-open-redirect), l’extraction/validation des paramètres d’URL, la résolution des deep links et les vues d’erreur 404/403/401 ci-dessous.',
      )
      ..writeln();

    buf.writeln('### 1. Shells & Layouts applicatifs');
    if (shells.isEmpty) {
      buf
        ..writeln('_Aucun shell spécifique déclaré pour cette portée._')
        ..writeln();
    } else {
      for (final shell in shells) {
        final homeRoute = nav.routeById(shell.homeRouteId);
        final postLoginRoute = nav.routeById(shell.postLoginRouteId);
        final slots = <String>[
          if (shell.hasAppBar) 'AppBar',
          if (shell.hasBreadcrumbs) 'Breadcrumbs',
          if (shell.hasGlobalSearch) 'Recherche globale',
          if (shell.hasOfflineBanner) 'Bandeau hors-ligne',
        ];
        buf.writeln(
          '- **`${shell.technicalName}`** (${shell.name}) — '
          'Desktop : `${shell.desktopPattern.label}`, Tablette : `${shell.tabletPattern.label}`, Mobile : `${shell.mobilePattern.label}` · '
          'persistance : `${shell.persistenceMode.label}`'
          '${slots.isNotEmpty ? ' · zones : ${slots.join(', ')}' : ''}'
          '${homeRoute != null ? ' · accueil : `${homeRoute.path}`' : ''}'
          '${postLoginRoute != null ? ' · post-login : `${postLoginRoute.path}`' : ''}',
        );
        if (shell.linkedComponentIds.isNotEmpty) {
          final compLabels = shell.linkedComponentIds
              .map((id) => frontend.componentById(id)?.technicalName ?? id)
              .join('`, `');
          buf.writeln('  - Composants UI du shell : `$compLabels`');
        }
        if (shell.notes.trim().isNotEmpty) {
          buf.writeln('  - Notes : ${shell.notes.trim()}');
        }
      }
      buf.writeln();
    }

    buf.writeln('### 2. Arborescence des Routes typées & Paramètres');
    if (orderedRoutes.isEmpty) {
      buf
        ..writeln('_Aucune route typée déclarée pour cette portée._')
        ..writeln();
    } else {
      for (final route in orderedRoutes) {
        _writeRouteBullet(
          buf,
          route: route,
          frontend: frontend,
          prioritized: isSelectedRoute(route),
        );
      }
      buf.writeln();
    }

    buf.writeln('### 3. Guards de Navigation & Sécurité (ordre d’exécution)');
    if (orderedGuards.isEmpty) {
      buf
        ..writeln('_Aucun guard déclaré pour cette portée._')
        ..writeln();
    } else {
      for (final guard in orderedGuards) {
        _writeGuardBullet(
          buf,
          guard: guard,
          nav: nav,
          prioritized: isSelectedGuard(guard),
        );
      }
      buf.writeln();
    }

    buf.writeln('### 4. Deep Links & Politique d’Erreurs');
    if (deepLinks.isNotEmpty) {
      buf.writeln('- **Deep Links** :');
      for (final link in deepLinks) {
        final target = nav.routeById(link.targetRouteId);
        final mappingPart = link.paramMapping.isEmpty
            ? ''
            : ' · mapping : ${link.paramMapping.entries.map((e) => '`${e.key}->${e.value}`').join(', ')}';
        buf.writeln(
          '  - **${link.name}** : `${link.uriPattern}` → '
          '${target != null ? '`${target.technicalName}` (`${target.path}`)' : '`${link.targetRouteId}`'}'
          '$mappingPart · si non authentifié : `${link.unauthenticatedPolicy.label}`'
          '${link.fallbackUrl.isNotEmpty ? ' · fallback : `${link.fallbackUrl}`' : ''}',
        );
      }
    }
    final policy = nav.errorPolicy;
    final notFound = nav.routeById(policy.notFoundRouteId);
    final forbidden = nav.routeById(policy.forbiddenRouteId);
    final unauth = nav.routeById(policy.unauthorizedRedirectRouteId);
    buf
      ..writeln(
        '- **Erreurs système** : '
        '404 → ${notFound != null ? '`${notFound.technicalName}` (`${notFound.path}`)' : 'vue 404 dédiée'} · '
        '403 → ${forbidden != null ? '`${forbidden.technicalName}` (`${forbidden.path}`)' : 'vue 403 dédiée'} · '
        '401 → ${unauth != null ? '`${unauth.technicalName}` (`${unauth.path}`)' : 'redirection login'} · '
        'action de reprise : ${policy.allowRetryAction ? 'oui' : 'non'}.',
      )
      ..writeln();

    if (!isImpl) {
      buf
        ..writeln('### 5. Checklist de Tests Navigation dérivée')
        ..writeln(
          '- Redirection des routes protégées vers la cible de connexion avec conservation du paramètre interne et rejet des URL externes (anti-open-redirect).',
        )
        ..writeln(
          '- Vérification des permissions RBAC (403 si rôle manquant, accès nominal si autorisé).',
        )
        ..writeln(
          '- Validation de chaque paramètre `path`/`query` (nominal + politique d’erreur sur valeur invalide).',
        )
        ..writeln(
          '- Résolution des deep links à froid (dont reprise après authentification) et rendu 404 sur chemin inconnu.',
        )
        ..writeln();
    }
  }

  static void _writeRouteBullet(
    StringBuffer buf, {
    required FrontendRouteSpec route,
    required FrontendDesignSpec frontend,
    required bool prioritized,
  }) {
    final nav = frontend.navigation;
    final shell = nav.shellById(route.shellId);
    final screen = frontend.screenById(route.linkedScreenId);
    final parent = nav.routeById(route.parentRouteId);
    final guardNames = <String>[
      for (final gid in route.guardIds)
        nav.guardById(gid)?.technicalName ?? gid,
    ];
    final prioritySuffix = prioritized
        ? ' — **[PRIORITAIRE — sélectionné]**'
        : '';
    buf.writeln(
      '- **`${route.technicalName}`** (${route.name} · chemin : `${route.path}`'
      '${route.routeName.isNotEmpty ? ' · nom : `${route.routeName}`' : ''}'
      ' · présentation : `${route.presentation.label}`'
      ' · accès : ${route.isPublic ? 'publique' : 'protégée'} · v${route.version})$prioritySuffix',
    );
    if (screen != null) {
      buf.writeln(
        '  - Écran rendu : `${screen.technicalName}` (${screen.name})',
      );
    }
    if (shell != null) {
      buf.writeln(
        '  - Shell parent : `${shell.technicalName}`'
        '${route.showInPrimaryNav ? ' (navigation primaire, ordre ${route.navOrder})' : ''}',
      );
    }
    if (parent != null) {
      buf.writeln(
        '  - Route parente : `${parent.technicalName}` (`${parent.path}`)',
      );
    }
    if (guardNames.isNotEmpty) {
      buf.writeln('  - Guards appliqués : `${guardNames.join('`, `')}`');
    }
    if (route.params.isNotEmpty) {
      buf.writeln('  - Paramètres typés :');
      for (final p in route.params) {
        buf.writeln(
          '    - `[${p.location.name}]` `${p.name}` (`${p.type}`, ${p.required ? 'requis' : 'optionnel'})'
          '${p.defaultValue.isNotEmpty ? ' · défaut : `${p.defaultValue}`' : ''}'
          '${p.linkedValueObjectName.isNotEmpty ? ' · VO : `${p.linkedValueObjectName}`' : ''}'
          '${p.validationRule.isNotEmpty ? ' · règle : ${p.validationRule}' : ''}'
          ' · si invalide : `${p.invalidPolicy.label}`',
        );
      }
    }
    if (route.notes.trim().isNotEmpty) {
      buf.writeln('  - Notes : ${route.notes.trim()}');
    }
  }

  static void _writeGuardBullet(
    StringBuffer buf, {
    required FrontendRouteGuardSpec guard,
    required FrontendNavigationSpec nav,
    required bool prioritized,
  }) {
    final redirectTarget = nav.routeById(guard.redirectRouteId);
    final prioritySuffix = prioritized
        ? ' — **[PRIORITAIRE — sélectionné]**'
        : '';
    buf.writeln(
      '- **`${guard.technicalName}`** (${guard.name} · priorité `P${guard.priority}` · type : `${guard.kind.label}` · échec : `${guard.failureAction.label}` · v${guard.version})$prioritySuffix',
    );
    if (guard.reactiveStateSource.isNotEmpty) {
      buf.writeln('  - Source réactive : `${guard.reactiveStateSource}`');
    }
    if (guard.requiredRolesOrPermissions.isNotEmpty) {
      buf.writeln(
        '  - Rôles / permissions requis : `${guard.requiredRolesOrPermissions.join('`, `')}`',
      );
    }
    if (guard.linkedRuleCodes.isNotEmpty) {
      buf.writeln(
        '  - Règles métier liées : `${guard.linkedRuleCodes.join('`, `')}`',
      );
    }
    if (guard.failureAction == FrontendGuardFailureAction.redirect) {
      buf.writeln(
        '  - Cible de redirection : ${redirectTarget != null ? '`${redirectTarget.technicalName}` (`${redirectTarget.path}`)' : (guard.redirectRouteId.isEmpty ? 'non définie' : '`${guard.redirectRouteId}`')}'
        '${guard.preserveRedirectParam ? ' · paramètre `?${guard.redirectParamName}=`' : ''}'
        ' · anti-open-redirect (chemin relatif interne uniquement) : `${guard.enforceInternalRelativeRedirect ? 'OBLIGATOIRE' : 'désactivé'}`',
      );
    }
    if (guard.description.trim().isNotEmpty) {
      buf.writeln('  - Règle : ${guard.description.trim()}');
    }
  }

  /// Injecte le résumé **Design System & Tokens** (+ bibliothèque Figma si
  /// renseignée) dans le prompt d'implémentation `boilerplate` lorsque la stack
  /// cible est Frontend.
  static void writeFrontendBoilerplateTokensSection(
    StringBuffer buf, {
    required FunctionalDomain domain,
    BuildTechStackProfile? techStack,
  }) {
    final frontend = domain.frontendDesign;
    if (techStack == null ||
        !techStack.stackType.isFrontend ||
        frontend == null ||
        !frontend.hasContent) {
      return;
    }

    buf
      ..writeln()
      ..writeln('## Design System & Tokens Frontend')
      ..writeln(
        'Initialise dans le socle partagé / module de thème global les tokens fondateurs du Design System afin que tous les composants et écrans du domaine consomment exclusivement ces constantes typées :',
      )
      ..writeln();

    _writeDesignTokensLines(buf, frontend.tokens);
    buf.writeln();

    final figmaLib = frontend.tokens.figmaLibrary;
    if (figmaLib != null && figmaLib.isNotEmpty) {
      writeFigmaAndMockupsSubsection(
        buf,
        figmaLibrary: figmaLib,
        components: const <FrontendUiComponentSpec>[],
        screens: const <FrontendScreenDesignSpec>[],
      );
    }
  }

  /// Écrit la sous-section `### Références Figma & Maquettes (compatible Figma MCP)`
  /// dès qu'une référence Figma (`figmaLibrary` ou `figmaRef`) ou une capture de
  /// maquette (`mockups`) est présente.
  static void writeFigmaAndMockupsSubsection(
    StringBuffer buf, {
    FigmaNodeReference? figmaLibrary,
    List<FrontendUiComponentSpec> components =
        const <FrontendUiComponentSpec>[],
    List<FrontendScreenDesignSpec> screens = const <FrontendScreenDesignSpec>[],
  }) {
    final hasLibraryFigma = figmaLibrary != null && figmaLibrary.isNotEmpty;
    final compWithFigma = <FrontendUiComponentSpec>[
      for (final c in components)
        if (c.figmaRef != null && c.figmaRef!.isNotEmpty) c,
    ];
    final scrWithFigma = <FrontendScreenDesignSpec>[
      for (final s in screens)
        if (s.figmaRef != null && s.figmaRef!.isNotEmpty) s,
    ];
    final mockups = <({String ownerLabel, FrontendMockupSnapshot snapshot})>[
      for (final c in components)
        for (final m in c.mockups)
          (ownerLabel: 'Composant `${c.technicalName}`', snapshot: m),
      for (final s in screens)
        for (final m in s.mockups)
          (ownerLabel: 'Écran `${s.technicalName}`', snapshot: m),
    ];

    final hasAnyFigma =
        hasLibraryFigma || compWithFigma.isNotEmpty || scrWithFigma.isNotEmpty;
    if (!hasAnyFigma && mockups.isEmpty) {
      return;
    }

    buf
      ..writeln('### Références Figma & Maquettes (compatible Figma MCP)')
      ..writeln(
        '> **Instruction Figma MCP** : Si un outil **Figma MCP** (`get_figma_data` / `get_design_context`) est disponible dans ton environnement d’agent, interroge directement les couples `(fileKey, nodeId)` ci-dessous pour inspecter la mise en page exacte (Auto-Layout, contraintes, espacements, typographie et tokens Figma) avant d’écrire ou vérifier le code.',
      );

    if (hasLibraryFigma) {
      _writeFigmaReferenceBullet(
        buf,
        scopeLabel: 'Bibliothèque Design System',
        ref: figmaLibrary,
      );
    }
    for (final comp in compWithFigma) {
      _writeFigmaReferenceBullet(
        buf,
        scopeLabel: 'Composant UI `${comp.technicalName}` (${comp.name})',
        ref: comp.figmaRef!,
      );
    }
    for (final scr in scrWithFigma) {
      _writeFigmaReferenceBullet(
        buf,
        scopeLabel:
            'Écran `${scr.technicalName}` (${scr.code.isNotEmpty ? '${scr.code} · ' : ''}${scr.name})',
        ref: scr.figmaRef!,
      );
    }

    if (mockups.isNotEmpty) {
      buf.writeln('- **Maquettes visuelles du workspace** :');
      for (final entry in mockups) {
        final snap = entry.snapshot;
        final label = snap.label.trim().isEmpty
            ? snap.id
            : snap.label.trim();
        buf.writeln(
          '  - ${entry.ownerLabel} — **$label** : `${snap.relativePath}` (`${snap.mimeType}`)',
        );
      }
    }
    buf.writeln();
  }

  static void _writeDesignTokensSubsection(
    StringBuffer buf, {
    required FrontendDesignTokensSpec tokens,
    required String heading,
  }) {
    buf.writeln(heading);
    _writeDesignTokensLines(buf, tokens);
    buf.writeln();
  }

  static void _writeDesignTokensLines(
    StringBuffer buf,
    FrontendDesignTokensSpec tokens,
  ) {
    buf
      ..writeln(
        '- **Couleurs (`TOKENS.json`)** : primaire `${tokens.primaryHex}`, secondaire `${tokens.secondaryHex}`, neutre `${tokens.neutralHex}`'
        '${tokens.colorTokens.isEmpty ? '' : ', tokens additionnels : ${tokens.colorTokens.entries.map((e) => '`${e.key}`=`${e.value}`').join(', ')}'}.',
      )
      ..writeln(
        '- **Typographie (`TOKENS.json`)** : police principale `${tokens.fontFamily}`, police chasse fixe `${tokens.monoFontFamily}`'
        '${tokens.typographyTokens.isEmpty ? '' : ', échelle : ${tokens.typographyTokens.entries.map((e) => '`${e.key}`=`${e.value}`').join(', ')}'}.',
      )
      ..writeln(
        '- **Espacements & Rayons (`TOKENS.json`)** : unité d’espacement `${tokens.spacingUnitPx}px`, rayon nominal `${tokens.borderRadiusPx}px`'
        '${tokens.spacingTokens.isEmpty ? '' : ', espacements : ${tokens.spacingTokens.entries.map((e) => '`${e.key}`=`${e.value}`').join(', ')}'}'
        '${tokens.radiusTokens.isEmpty ? '' : ', rayons (`rounded`) : ${tokens.radiusTokens.entries.map((e) => '`${e.key}`=`${e.value}`').join(', ')}'}.',
      )
      ..writeln('- **Accessibilité cible** : `WCAG ${tokens.wcagLevel}`.');

    void writeDesignMdBlock(String label, String content) {
      if (content.isEmpty) return;
      buf
        ..writeln('- **$label (`DESIGN.md`)** :')
        ..writeln('  ${content.replaceAll('\n', '\n  ')}');
    }

    writeDesignMdBlock(
      'Identité visuelle & Atmosphère',
      tokens.visualThemeOverview,
    );
    writeDesignMdBlock('Règles UX', tokens.uxRules);
    writeDesignMdBlock('Règles d’accessibilité', tokens.accessibilityRules);
    writeDesignMdBlock('Conventions responsive', tokens.responsiveConventions);
    writeDesignMdBlock(
      'Principes de mise en page & Grille',
      tokens.layoutPrinciples,
    );
    writeDesignMdBlock(
      'Profondeur, Élévation & Surfaces',
      tokens.depthAndElevation,
    );
    writeDesignMdBlock(
      'États d’interaction & Motion',
      tokens.interactionStatesAndMotion,
    );
    writeDesignMdBlock('Do’s & Don’ts', tokens.dosAndDonts);
    writeDesignMdBlock('Ton éditorial & Micro-copie', tokens.voiceAndMicrocopy);
    writeDesignMdBlock('Limites connues / Hors périmètre', tokens.knownGaps);

    if (tokens.conventions.isNotEmpty) {
      buf.writeln('- **Conventions du Design System** :');
      for (final conv in tokens.conventions) {
        buf.writeln('  - $conv');
      }
    }
  }

  static void _writeComponentBullet(
    StringBuffer buf, {
    required FrontendUiComponentSpec comp,
    required bool prioritized,
    required bool isUnitTest,
  }) {
    final prioritySuffix = prioritized
        ? ' — **[PRIORITAIRE — sélectionné]**'
        : '';
    buf.writeln(
      '- **`${comp.technicalName}`** (${comp.name} · niveau : `${comp.atomicLevel.label}` / `${comp.atomicLevel.name}` · v${comp.version})$prioritySuffix',
    );
    if (comp.description.trim().isNotEmpty) {
      buf.writeln('  - Rôle : ${comp.description.trim()}');
    }
    if (comp.props.isNotEmpty) {
      buf.writeln('  - Propriétés (`props`) :');
      for (final p in comp.props) {
        final reqLabel = p.required ? 'requis' : 'optionnel';
        final defLabel = !p.required && p.defaultValue.trim().isNotEmpty
            ? ', défaut : `${p.defaultValue.trim()}`'
            : '';
        final descLabel = p.description.trim().isNotEmpty
            ? ' — ${p.description.trim()}'
            : '';
        buf.writeln(
          '    - `${p.name}` (`${p.type}`, $reqLabel$defLabel)$descLabel',
        );
      }
    }
    if (comp.variants.isNotEmpty) {
      buf.writeln(
        '  - Variantes supportées : `${comp.variants.join('`, `')}`',
      );
    }
    if (comp.emittedEvents.isNotEmpty) {
      buf.writeln(
        '  - Événements / callbacks émis : `${comp.emittedEvents.join('`, `')}`',
      );
    }
    if (comp.testKeyPattern.trim().isNotEmpty) {
      buf.writeln(
        '  - Motif de clé de test (`testKeyPattern`) : `${comp.testKeyPattern.trim()}`'
        '${isUnitTest ? ' (à cibler explicitement dans les assertions de test)' : ''}',
      );
    }
    if (comp.accessibilityNotes.trim().isNotEmpty) {
      buf.writeln(
        '  - Accessibilité : ${comp.accessibilityNotes.trim()}',
      );
    }
  }

  static void _writeScreenBullet(
    StringBuffer buf, {
    required FrontendScreenDesignSpec screen,
    required FrontendDesignSpec? frontend,
    required bool prioritized,
    required bool isUnitTest,
  }) {
    final codePrefix = screen.code.trim().isNotEmpty
        ? '`${screen.code.trim()}` · '
        : '';
    final prioritySuffix = prioritized
        ? ' — **[PRIORITAIRE — sélectionné]**'
        : '';
    buf.writeln(
      '- **`${screen.technicalName}`** ($codePrefix${screen.name} · route : `${screen.routePath}` · pattern : `${screen.pattern.label}` / `${screen.pattern.name}` · v${screen.version})$prioritySuffix',
    );
    if (screen.slots.isNotEmpty) {
      buf.writeln('  - Emplacements par zone (`slots`) :');
      for (final slot in screen.slots) {
        final linkedComp = frontend?.componentById(slot.componentId);
        final compPart = linkedComp != null
            ? ' · composant : `${linkedComp.technicalName}`'
            : (slot.componentId != null && slot.componentId!.trim().isNotEmpty
                  ? ' · composantId : `${slot.componentId!.trim()}`'
                  : '');
        final contractPart = slot.boundContractName.trim().isNotEmpty
            ? ' · contrat lié : `${slot.boundContractName.trim()}`'
            : '';
        final keyPart = slot.testKey.trim().isNotEmpty
            ? ' · testKey : `${slot.testKey.trim()}`'
            : '';
        final notesPart = slot.notes.trim().isNotEmpty
            ? ' — ${slot.notes.trim()}'
            : '';
        buf.writeln(
          '    - Zone `${slot.zone.label}` (`${slot.zone.name}`) — **${slot.title}**$compPart$contractPart$keyPart$notesPart',
        );
      }
    }
    if (screen.apiCalls.isNotEmpty) {
      buf.writeln('  - Appels API (`apiCalls`) :');
      for (final call in screen.apiCalls) {
        buf.writeln(
          '    - `${call.signature}` (${call.trigger.label.toLowerCase()})'
          '${call.boundContractName.isEmpty ? '' : ' · contrat : `${call.boundContractName}`'}'
          '${call.purpose.isEmpty ? '' : ' — ${call.purpose}'}',
        );
      }
    }
    if (screen.formFields.isNotEmpty) {
      buf.writeln('  - Champs de formulaire (`formFields`) :');
      for (final f in screen.formFields) {
        final reqLabel = f.required ? 'requis' : 'optionnel';
        final valPart = f.validationRule.trim().isNotEmpty
            ? ' · validation : ${f.validationRule.trim()}'
            : '';
        final rulePart = f.linkedRuleCode.trim().isNotEmpty
            ? ' · règle métier : `${f.linkedRuleCode.trim()}`'
            : '';
        final voPart = f.linkedValueObjectName.trim().isNotEmpty
            ? ' · Value Object : `${f.linkedValueObjectName.trim()}`'
            : '';
        buf.writeln(
          '    - `${f.name}` (« ${f.label} », contrôle `${f.controlType}`, $reqLabel$valPart$rulePart$voPart)',
        );
      }
    }
    buf.writeln('  - États UI obligatoires (4 états) :');
    buf.writeln(
      '    - `loading` : ${screen.loadingState.trim().isNotEmpty ? screen.loadingState.trim() : 'Indicateur / squelette de chargement non bloquant'}',
    );
    buf.writeln(
      '    - `empty` : ${screen.emptyState.trim().isNotEmpty ? screen.emptyState.trim() : 'État vide explicite avec message contextuel'}',
    );
    buf.writeln(
      '    - `error` : ${screen.errorState.trim().isNotEmpty ? screen.errorState.trim() : 'Message d’erreur lisible avec action Réessayer'}',
    );
    buf.writeln(
      '    - `data` : Rendu nominal des zones et contrats liés'
      '${isUnitTest ? ' (vérifier les 4 états en tests automatisés)' : ''}',
    );
    if (screen.responsiveNotes.trim().isNotEmpty) {
      buf.writeln(
        '  - Responsive / points de rupture : ${screen.responsiveNotes.trim()}',
      );
    }
  }

  static void _writeFigmaReferenceBullet(
    StringBuffer buf, {
    required String scopeLabel,
    required FigmaNodeReference ref,
  }) {
    final details = <String>[
      if (ref.url.trim().isNotEmpty) 'url : ${ref.url.trim()}',
      if (ref.fileKey.trim().isNotEmpty) 'fileKey : `${ref.fileKey.trim()}`',
      if (ref.nodeId.trim().isNotEmpty) 'nodeId : `${ref.nodeId.trim()}`',
      if (ref.frameName.trim().isNotEmpty)
        'frameName : « ${ref.frameName.trim()} »',
      'statut : ${ref.status.label}',
      if (ref.notes.trim().isNotEmpty) 'notes : ${ref.notes.trim()}',
    ];
    buf.writeln('- **$scopeLabel** — ${details.join(' · ')}');
  }
}

/// Construit le prompt individuel « Implémentation Composant UI » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.uiComponent].
BuildHexaPromptSpec buildUiComponentImplementationPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendUiComponentSpec component,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  CompanyGlossary? glossary,
  BusinessObjectModelPreferences? modelPreferences,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontPresentation;
  const role = BuildHexaPromptRole.implementation;
  final summary =
      'Composant UI réutilisable `${component.technicalName}` (${component.atomicLevel.label}), typage strict des props, variantes, événements, clés de test et accessibilité Design System.';
  final title =
      '${component.technicalName} — Implémentation Composant UI (${component.atomicLevel.label})';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.uiComponent,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      component.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: component.version,
    domainCode: domain.domainCode,
    description: component.description.trim().isNotEmpty
        ? '${component.description.trim()} — $summary'
        : summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'ui-component',
      component.atomicLevel.name,
      section.slug,
      'implementation',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'presentation',
      'role': 'implementation',
      'artifactType': 'ui-component',
      'artifactName': component.technicalName,
      'atomicLevel': component.atomicLevel.name,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final tokens = domain.frontendDesign?.tokens ?? FrontendDesignTokensSpec.empty;
  final buf = StringBuffer()
    ..writeln(
      '# Implémentation Composant UI `${component.technicalName}` (${component.atomicLevel.label})',
    )
    ..writeln()
    ..writeln('## 1. Mission & Règles Design System')
    ..writeln(
      'Implémente le composant UI réutilisable **`${component.technicalName}`** (**${component.name}**, niveau Atomic Design `${component.atomicLevel.label}`, version `${component.version}`) pour le domaine **`${domain.domainCode}`** (**${domain.name}**).',
    )
    ..writeln(
      '- **Composant pur de présentation** : aucune logique métier ni appel direct aux services/repositories ; toutes les données et actions transitent par les `props` et les callbacks émis.',
    )
    ..writeln(
      '- **Respect strict des tokens** : consomme exclusivement les couleurs, typographies, espacements et rayons du Design System (aucune valeur magique codée en dur).',
    )
    ..writeln();

  PromptMarkdownSections.writeDomainContextSection(
    buf,
    domain,
    glossary,
    modelPreferences,
  );

  buf
    ..writeln(
      '## Conception Frontend du domaine (Design System, Composants & Écrans)',
    )
    ..writeln();
  FrontendDesignPromptSections._writeDesignTokensSubsection(
    buf,
    tokens: tokens,
    heading: '### 1. Design System & Tokens',
  );
  buf.writeln('### 2. Spécification du Composant UI');
  FrontendDesignPromptSections._writeComponentBullet(
    buf,
    comp: component,
    prioritized: true,
    isUnitTest: false,
  );
  buf.writeln();
  FrontendDesignPromptSections.writeFigmaAndMockupsSubsection(
    buf,
    figmaLibrary: tokens.figmaLibrary,
    components: <FrontendUiComponentSpec>[component],
  );

  buf
    ..writeln('## 3. Livrables Attendus')
    ..writeln(
      '1. Crée ou mets à jour `${component.technicalName}` dans le dossier des composants UI de la couche Présentation.',
    )
    ..writeln(
      '2. Implémente l’ensemble des `props`, valeurs par défaut, variantes visuelles, callbacks émis, identifiants de test (`testKeyPattern`) et attributs sémantiques d’accessibilité.',
    )
    ..writeln(
      '3. Vérifie la compilation et l’analyse statique sans avertissement.',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le prompt individuel « Tests unitaires Composant UI » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.uiComponent].
BuildHexaPromptSpec buildUiComponentUnitTestPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendUiComponentSpec component,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontPresentation;
  const role = BuildHexaPromptRole.unitTest;
  final summary =
      'Tests unitaires / widget tests de `${component.technicalName}` couvrant props, variantes, événements émis, clés de test et accessibilité WCAG.';
  final title =
      '${component.technicalName} — Tests unitaires Composant UI (${component.atomicLevel.label})';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.uiComponent,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      component.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: component.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'ui-component',
      component.atomicLevel.name,
      section.slug,
      'unit-test',
      'tdd',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'presentation',
      'role': 'unit-test',
      'artifactType': 'ui-component',
      'artifactName': component.technicalName,
      'atomicLevel': component.atomicLevel.name,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final tokens = domain.frontendDesign?.tokens ?? FrontendDesignTokensSpec.empty;
  final buf = StringBuffer()
    ..writeln(
      '# Tests Unitaires Composant UI `${component.technicalName}`',
    )
    ..writeln()
    ..writeln('## 1. Objectif')
    ..writeln(
      'Écris la suite complète de **tests de composant / widget tests déterministes** pour **`${component.technicalName}`** (**${component.name}**, domaine `${domain.domainCode}`).',
    )
    ..writeln()
    ..writeln(
      '## Conception Frontend du domaine (Design System, Composants & Écrans)',
    )
    ..writeln();

  FrontendDesignPromptSections._writeDesignTokensSubsection(
    buf,
    tokens: tokens,
    heading: '### 1. Design System & Tokens',
  );
  buf.writeln('### 2. Cible des Tests — Composant UI');
  FrontendDesignPromptSections._writeComponentBullet(
    buf,
    comp: component,
    prioritized: true,
    isUnitTest: true,
  );
  buf.writeln();
  FrontendDesignPromptSections.writeFigmaAndMockupsSubsection(
    buf,
    figmaLibrary: tokens.figmaLibrary,
    components: <FrontendUiComponentSpec>[component],
  );

  buf
    ..writeln('## 2. Scénarios de Test Obligatoires')
    ..writeln(
      '- Rendu nominal avec les `props` requises et vérification des valeurs par défaut sur les propriétés optionnelles.',
    )
    ..writeln(
      '- Rendu distinct et sans débordement visuel de chaque variante déclarée${component.variants.isEmpty ? '' : ' (`${component.variants.join('`, `')}`)'}.',
    )
    ..writeln(
      '- Déclenchement et payload des événements/callbacks sur interaction utilisateur${component.emittedEvents.isEmpty ? '' : ' (`${component.emittedEvents.join('`, `')}`)'}.',
    )
    ..writeln(
      '- Présence des clés de test (`${component.testKeyPattern.trim().isEmpty ? 'testKey stables' : component.testKeyPattern.trim()}`) et conformité sémantique WCAG `${tokens.wcagLevel}`.',
    )
    ..writeln()
    ..writeln('## 3. Exécution')
    ..writeln(
      'Exécute les tests du composant `${component.technicalName}` jusqu’à obtenir **100 % de réussite**.',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le prompt individuel « Implémentation Écran Front » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.frontScreen].
BuildHexaPromptSpec buildFrontScreenImplementationPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendScreenDesignSpec screen,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  CompanyGlossary? glossary,
  BusinessObjectModelPreferences? modelPreferences,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontPresentation;
  const role = BuildHexaPromptRole.implementation;
  final summary =
      'Écran Frontend `${screen.technicalName}` (`${screen.routePath}`, pattern `${screen.pattern.label}`), assemblage des slots, formulaires validés et gestion des 4 états UI.';
  final title =
      '${screen.technicalName} — Implémentation Écran Front (${screen.routePath})';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.frontScreen,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      screen.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: screen.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'front-screen',
      screen.pattern.name,
      section.slug,
      'implementation',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'presentation',
      'role': 'implementation',
      'artifactType': 'front-screen',
      'artifactName': screen.technicalName,
      'routePath': screen.routePath,
      'screenPattern': screen.pattern.name,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final frontend = domain.frontendDesign;
  final tokens = frontend?.tokens ?? FrontendDesignTokensSpec.empty;
  final linkedComponents = _resolveLinkedComponents(screen, frontend);

  final buf = StringBuffer()
    ..writeln(
      '# Implémentation Écran Frontend `${screen.technicalName}` (`${screen.routePath}`)',
    )
    ..writeln()
    ..writeln('## 1. Mission & Architecture Présentation')
    ..writeln(
      'Implémente l’écran **`${screen.technicalName}`** (${screen.code.trim().isNotEmpty ? '`${screen.code.trim()}` · ' : ''}**${screen.name}**, route `${screen.routePath}`, pattern `${screen.pattern.label}`, version `${screen.version}`) pour le domaine **`${domain.domainCode}`** (**${domain.name}**).',
    )
    ..writeln(
      '- **Séparation stricte UI / State** : connecte l’écran au Store / Providers de la couche State sans embarquer de logique métier ni d’appels réseau directs dans la vue.',
    )
    ..writeln(
      '- **Couverture complète des 4 états UI** : traite explicitement `loading`, `empty`, `error` (avec action de relance) et `data`, ainsi que l’adaptation responsive.',
    )
    ..writeln();

  PromptMarkdownSections.writeDomainContextSection(
    buf,
    domain,
    glossary,
    modelPreferences,
  );

  buf
    ..writeln(
      '## Conception Frontend du domaine (Design System, Composants & Écrans)',
    )
    ..writeln();
  FrontendDesignPromptSections._writeDesignTokensSubsection(
    buf,
    tokens: tokens,
    heading: '### 1. Design System & Tokens',
  );
  if (linkedComponents.isNotEmpty) {
    buf.writeln('### 2. Composants UI réutilisables mobilisés sur cet écran');
    for (final comp in linkedComponents) {
      FrontendDesignPromptSections._writeComponentBullet(
        buf,
        comp: comp,
        prioritized: false,
        isUnitTest: false,
      );
    }
    buf.writeln();
  }
  buf.writeln('### 3. Spécification Détaillée de l’Écran & Formulaires');
  FrontendDesignPromptSections._writeScreenBullet(
    buf,
    screen: screen,
    frontend: frontend,
    prioritized: true,
    isUnitTest: false,
  );
  buf.writeln();
  FrontendDesignPromptSections.writeFigmaAndMockupsSubsection(
    buf,
    figmaLibrary: tokens.figmaLibrary,
    components: linkedComponents,
    screens: <FrontendScreenDesignSpec>[screen],
  );

  buf
    ..writeln('## 4. Livrables Attendus')
    ..writeln(
      '1. Implémente la vue `${screen.technicalName}` sur la route `${screen.routePath}` en assemblant ses zones (`slots`), ses composants réutilisables et ses clés `testKey`.',
    )
    ..writeln(
      '2. Implémente les champs de saisie (`formFields`), leurs validations client et leur alignement avec les règles métier / Value Objects référencés.',
    )
    ..writeln(
      '3. Vérifie les 4 états UI, l’accessibilité WCAG `${tokens.wcagLevel}` et la compilation sans erreur.',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le prompt individuel « Tests unitaires Écran Front » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.frontScreen].
BuildHexaPromptSpec buildFrontScreenUnitTestPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendScreenDesignSpec screen,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontPresentation;
  const role = BuildHexaPromptRole.unitTest;
  final summary =
      'Tests unitaires / widget tests de l’écran `${screen.technicalName}` couvrant les 4 états UI (`loading`, `empty`, `error`, `data`), les slots, formulaires et l’accessibilité.';
  final title =
      '${screen.technicalName} — Tests unitaires Écran Front (${screen.routePath})';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.frontScreen,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      screen.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: screen.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'front-screen',
      screen.pattern.name,
      section.slug,
      'unit-test',
      'tdd',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'presentation',
      'role': 'unit-test',
      'artifactType': 'front-screen',
      'artifactName': screen.technicalName,
      'routePath': screen.routePath,
      'screenPattern': screen.pattern.name,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final frontend = domain.frontendDesign;
  final tokens = frontend?.tokens ?? FrontendDesignTokensSpec.empty;
  final linkedComponents = _resolveLinkedComponents(screen, frontend);

  final buf = StringBuffer()
    ..writeln(
      '# Tests Unitaires Écran Frontend `${screen.technicalName}` (`${screen.routePath}`)',
    )
    ..writeln()
    ..writeln('## 1. Objectif')
    ..writeln(
      'Écris la suite de **tests d’écran / widget tests déterministes** (avec doublures/overrides du State) pour **`${screen.technicalName}`** (**${screen.name}**, route `${screen.routePath}`, domaine `${domain.domainCode}`).',
    )
    ..writeln()
    ..writeln(
      '## Conception Frontend du domaine (Design System, Composants & Écrans)',
    )
    ..writeln();

  FrontendDesignPromptSections._writeDesignTokensSubsection(
    buf,
    tokens: tokens,
    heading: '### 1. Design System & Tokens',
  );
  buf.writeln('### 2. Cible des Tests — Écran & Formulaires');
  FrontendDesignPromptSections._writeScreenBullet(
    buf,
    screen: screen,
    frontend: frontend,
    prioritized: true,
    isUnitTest: true,
  );
  buf.writeln();
  FrontendDesignPromptSections.writeFigmaAndMockupsSubsection(
    buf,
    figmaLibrary: tokens.figmaLibrary,
    components: linkedComponents,
    screens: <FrontendScreenDesignSpec>[screen],
  );

  buf
    ..writeln('## 2. Scénarios de Test Obligatoires')
    ..writeln(
      '- Vérifier le rendu explicite des 4 états UI : `loading`, `empty`, `error` (et le déclenchement de l’action Réessayer) et `data`.',
    )
    ..writeln(
      '- Vérifier la présence des zones (`slots`) et de leurs clés `testKey` à l’écran.',
    );
  if (screen.formFields.isNotEmpty) {
    buf.writeln(
      '- Vérifier la saisie valide, les erreurs de validation client et les contraintes métier liées aux champs `${screen.formFields.map((f) => f.name).join('`, `')}`.',
    );
  }
  buf
    ..writeln(
      '- Vérifier l’absence d’overflow aux résolutions cibles et la présence des labels sémantiques WCAG `${tokens.wcagLevel}`.',
    )
    ..writeln()
    ..writeln('## 3. Exécution')
    ..writeln(
      'Exécute les tests de l’écran `${screen.technicalName}` jusqu’à obtenir **100 % de réussite**.',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

List<FrontendUiComponentSpec> _resolveLinkedComponents(
  FrontendScreenDesignSpec screen,
  FrontendDesignSpec? frontend,
) {
  if (frontend == null || screen.slots.isEmpty) {
    return const <FrontendUiComponentSpec>[];
  }
  final seen = <String>{};
  final out = <FrontendUiComponentSpec>[];
  for (final slot in screen.slots) {
    final comp = frontend.componentById(slot.componentId);
    if (comp != null && seen.add(comp.id)) {
      out.add(comp);
    }
  }
  return List<FrontendUiComponentSpec>.unmodifiable(out);
}

/// Construit le prompt individuel « Implémentation Route Front » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.frontRoute].
BuildHexaPromptSpec buildFrontRouteImplementationPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendRouteSpec route,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  CompanyGlossary? glossary,
  BusinessObjectModelPreferences? modelPreferences,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontNavigation;
  const role = BuildHexaPromptRole.implementation;
  final summary =
      'Route typée `${route.technicalName}` (`${route.path}`), paramètres validés, rattachement shell/écran et branchement des guards.';
  final title = '${route.technicalName} — Implémentation Route Front';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.frontRoute,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      route.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: route.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'front-route',
      section.slug,
      'implementation',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'navigation',
      'role': 'implementation',
      'artifactType': 'front-route',
      'artifactName': route.technicalName,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final frontend = domain.frontendDesign ?? FrontendDesignSpec.empty;
  final buf = StringBuffer()
    ..writeln('# Implémentation Route Front `${route.technicalName}`')
    ..writeln()
    ..writeln('## 1. Mission')
    ..writeln(
      'Implémente la route typée **`${route.technicalName}`** (`${route.path}`, **${route.name}**, v${route.version}) dans la couche Navigation du domaine **`${domain.domainCode}`** (**${domain.name}**).',
    )
    ..writeln();

  PromptMarkdownSections.writeDomainContextSection(
    buf,
    domain,
    glossary,
    modelPreferences,
  );

  buf.writeln('## 2. Spécification de la Route');
  FrontendDesignPromptSections._writeRouteBullet(
    buf,
    route: route,
    frontend: frontend,
    prioritized: true,
  );
    final linkedGuards = <FrontendRouteGuardSpec>[
      for (final gid in route.guardIds) ?frontend.navigation.guardById(gid),
    ];
  if (linkedGuards.isNotEmpty) {
    buf
      ..writeln()
      ..writeln('### Guards associés');
    for (final g in linkedGuards) {
      FrontendDesignPromptSections._writeGuardBullet(
        buf,
        guard: g,
        nav: frontend.navigation,
        prioritized: false,
      );
    }
  }
  buf
    ..writeln()
    ..writeln('## 3. Livrables Attendus')
    ..writeln(
      '1. Déclare la route typée `${route.technicalName}` (`${route.path}`) sans chaîne magique dispersée dans l’UI.',
    )
    ..writeln(
      '2. Valide strictement chaque paramètre `path`/`query` et applique sa politique de repli en cas d’invalidité.',
    )
    ..writeln(
      '3. Branche le shell, l’écran cible et les guards dans leur ordre de priorité.',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le prompt individuel « Tests unitaires Route Front » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.frontRoute].
BuildHexaPromptSpec buildFrontRouteUnitTestPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendRouteSpec route,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontNavigation;
  const role = BuildHexaPromptRole.unitTest;
  final summary =
      'Tests unitaires de la route `${route.technicalName}` (`${route.path}`) : résolution, validation des paramètres et guards.';
  final title = '${route.technicalName} — Tests unitaires Route Front';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.frontRoute,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      route.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: route.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'front-route',
      section.slug,
      'unit-test',
      'tdd',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'navigation',
      'role': 'unit-test',
      'artifactType': 'front-route',
      'artifactName': route.technicalName,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final frontend = domain.frontendDesign ?? FrontendDesignSpec.empty;
  final buf = StringBuffer()
    ..writeln('# Tests Unitaires Route Front `${route.technicalName}`')
    ..writeln()
    ..writeln('## 1. Cible des Tests');
  FrontendDesignPromptSections._writeRouteBullet(
    buf,
    route: route,
    frontend: frontend,
    prioritized: true,
  );
  buf
    ..writeln()
    ..writeln('## 2. Scénarios de Test Obligatoires')
    ..writeln(
      '- Navigation nominale vers `${route.path}` avec montage de l’écran attendu dans le bon shell.',
    )
    ..writeln(
      '- Extraction et validation de chaque paramètre `path`/`query` (valide vs invalide → politique de repli attendue).',
    )
    ..writeln(
      '- Exécution des guards associés (utilisateur non autorisé bloqué/redirigé vs utilisateur autorisé).',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le prompt individuel « Implémentation Guard Navigation » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.frontGuard].
BuildHexaPromptSpec buildFrontGuardImplementationPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendRouteGuardSpec guard,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  CompanyGlossary? glossary,
  BusinessObjectModelPreferences? modelPreferences,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontNavigation;
  const role = BuildHexaPromptRole.implementation;
  final summary =
      'Guard de navigation `${guard.technicalName}` (${guard.kind.label}, P${guard.priority}), réaction d’état, redirection sécurisée anti-open-redirect.';
  final title = '${guard.technicalName} — Implémentation Guard Navigation';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.frontGuard,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      guard.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: guard.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'front-guard',
      section.slug,
      'implementation',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'navigation',
      'role': 'implementation',
      'artifactType': 'front-guard',
      'artifactName': guard.technicalName,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final nav = domain.frontendDesign?.navigation ?? FrontendNavigationSpec.empty;
  final protectedRoutes = nav.routes
      .where((r) => r.guardIds.contains(guard.id))
      .toList();

  final buf = StringBuffer()
    ..writeln('# Implémentation Guard Navigation `${guard.technicalName}`')
    ..writeln()
    ..writeln('## 1. Mission')
    ..writeln(
      'Implémente le guard **`${guard.technicalName}`** (**${guard.name}**, `${guard.kind.label}`, priorité `P${guard.priority}`, v${guard.version}) pour le domaine **`${domain.domainCode}`**.',
    )
    ..writeln();

  PromptMarkdownSections.writeDomainContextSection(
    buf,
    domain,
    glossary,
    modelPreferences,
  );

  buf.writeln('## 2. Spécification du Guard');
  FrontendDesignPromptSections._writeGuardBullet(
    buf,
    guard: guard,
    nav: nav,
    prioritized: true,
  );
  if (protectedRoutes.isNotEmpty) {
    buf.writeln(
      '- **Routes protégées par ce guard** : '
      '${protectedRoutes.map((r) => '`${r.technicalName}` (`${r.path}`)').join(', ')}.',
    );
  }
  buf
    ..writeln()
    ..writeln('## 3. Livrables Attendus')
    ..writeln(
      '1. Implémente `${guard.technicalName}` en écoutant réactivement sa source d’état.',
    )
    ..writeln(
      '2. Applique strictement l’action d’échec (`${guard.failureAction.label}`) et la validation anti-open-redirect (refus des schémas externes `http://`, `//`, `javascript:`).',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

/// Construit le prompt individuel « Tests unitaires Guard Navigation » rattaché à un
/// [BuildDesignItem] de type [BuildDesignItemKind.frontGuard].
BuildHexaPromptSpec buildFrontGuardUnitTestPrompt({
  required FunctionalDomain domain,
  required BuildDesignItem item,
  required FrontendRouteGuardSpec guard,
  required PromptMetadataDates dates,
  BuildTechStackProfile? techStack,
  PromptEvolutionDecision evolutionDecision =
      const PromptEvolutionDecision.none(),
}) {
  const section = BuildTechStackSection.frontNavigation;
  const role = BuildHexaPromptRole.unitTest;
  final summary =
      'Tests unitaires du guard `${guard.technicalName}` : accès autorisé, échec, redirection sécurisée et anti-open-redirect.';
  final title = '${guard.technicalName} — Tests unitaires Guard Navigation';

  final header = PromptYamlHeaderBuilder.buildFencedYamlHeader(
    kind: PromptYamlHeaderBuilder.kindFor(
      BuildDesignItemKind.frontGuard,
      section,
      role,
    ),
    name: PromptYamlHeaderBuilder.buildPromptSlug(
      guard.technicalName,
      role,
      section: section,
    ),
    title: title,
    version: guard.version,
    domainCode: domain.domainCode,
    description: summary,
    tags: <String>[
      'clean-architecture',
      if (techStack != null) techStack.stackType.slug,
      if (techStack != null) techStack.code,
      domain.domainCode,
      'front-guard',
      section.slug,
      'unit-test',
      'tdd',
    ],
    generation: <String, String>{
      'architecture': 'clean-architecture',
      if (techStack != null) 'stackType': techStack.stackType.slug,
      if (techStack != null) 'stack': techStack.code,
      'section': section.slug,
      'layer': 'navigation',
      'role': 'unit-test',
      'artifactType': 'front-guard',
      'artifactName': guard.technicalName,
    },
    dates: dates,
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineIteration: evolutionDecision.baselineLabel,
    previousVersion: evolutionDecision.baselineVersion,
    changeImpact: evolutionDecision.changeBump,
  );

  final nav = domain.frontendDesign?.navigation ?? FrontendNavigationSpec.empty;
  final buf = StringBuffer()
    ..writeln('# Tests Unitaires Guard Navigation `${guard.technicalName}`')
    ..writeln()
    ..writeln('## 1. Cible des Tests');
  FrontendDesignPromptSections._writeGuardBullet(
    buf,
    guard: guard,
    nav: nav,
    prioritized: true,
  );
  buf
    ..writeln()
    ..writeln('## 2. Scénarios de Test Obligatoires')
    ..writeln('- Condition satisfaite → navigation autorisée sans redirection.')
    ..writeln(
      '- Condition non satisfaite → comportement `${guard.failureAction.label}` vérifié.',
    )
    ..writeln(
      '- Si redirection avec paramètre : conservation d’un chemin interne valide et rejet d’une URL externe malveillante (`https://evil.com`, `//evil.com`).',
    )
    ..writeln(
      '- Ré-évaluation réactive lorsque l’état source (`${guard.reactiveStateSource.isEmpty ? 'auth/session' : guard.reactiveStateSource}`) bascule.',
    );

  PromptMarkdownSections.writeTechStackExtensionSection(
    buf,
    domain: domain,
    section: section,
    role: role,
    techStack: techStack,
  );

  return BuildHexaPromptSpec(
    id: '${item.kind.name}:${item.id}:${section.name}:${role.name}',
    item: item,
    section: section,
    role: role,
    title: title,
    summary: summary,
    promptMarkdown: SpecStorageIo.normalizeLf('$header\n\n$buf'),
    isEvolutionDelta: evolutionDecision.isEvolutionDelta,
    baselineLabel: evolutionDecision.baselineLabel,
    baselineVersion: evolutionDecision.baselineVersion,
    changeBump: evolutionDecision.changeBump,
  );
}

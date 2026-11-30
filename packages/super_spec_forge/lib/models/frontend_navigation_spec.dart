/// Modèles immuables et agnostiques de conception de la navigation Frontend
/// d'un domaine fonctionnel : shells/layouts responsives, routes typées et
/// paramètres, guards de sécurité/redirection, deep links et politiques
/// d'erreur ([FrontendNavigationSpec]).
library;

import 'package:flutter/foundation.dart';

import 'contract_stage.dart';
import 'ux/ux_navigation_spec.dart';

final RegExp _navAsciiIdentifierPattern = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');
final RegExp _navSemVerPattern = RegExp(
  r'^(0|[1-9]\d*)\.(0|[1-9]\d*)\.(0|[1-9]\d*)$',
);
final RegExp _navPathParamPattern = RegExp(r':([A-Za-z_][A-Za-z0-9_]*)');

List<String> _cleanNavStringList(Object? raw) {
  if (raw is String) {
    final trimmed = raw.trim();
    return trimmed.isEmpty ? const <String>[] : <String>[trimmed];
  }
  if (raw is! List) return const <String>[];
  final seen = <String>{};
  final result = <String>[];
  for (final item in raw) {
    final text = item?.toString().trim() ?? '';
    if (text.isNotEmpty && seen.add(text)) {
      result.add(text);
    }
  }
  return result;
}

Map<String, String> _cleanNavStringMap(Object? raw) {
  if (raw is! Map) return const <String, String>{};
  final result = <String, String>{};
  for (final entry in raw.entries) {
    final key = entry.key?.toString().trim() ?? '';
    final value = entry.value?.toString().trim() ?? '';
    if (key.isNotEmpty && value.isNotEmpty) {
      result[key] = value;
    }
  }
  return Map<String, String>.unmodifiable(result);
}

int _navStringMapHash(Map<String, String> map) => Object.hashAllUnordered(<int>[
  for (final entry in map.entries) Object.hash(entry.key, entry.value),
]);

int _navContractStatesHash(Map<ContractStage, ContractStatus> states) =>
    Object.hashAllUnordered(<int>[
      for (final entry in states.entries) Object.hash(entry.key, entry.value),
    ]);

/// Stratégie de préservation d'état des branches ou onglets d'un shell.
enum FrontendShellPersistenceMode {
  /// Conserve l'état et la position de défilement de chaque branche (ex. `indexedStack`).
  indexedStack('Préservé (IndexedStack)'),

  /// Conserve l'état en mémoire tant que le shell reste monté (`keepAlive`).
  keepAlive('Keep-Alive'),

  /// Recrée la vue à chaque changement de branche.
  recreate('Recréé à chaque changement');

  /// Construit un mode de persistance de shell.
  const FrontendShellPersistenceMode(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout un mode de persistance depuis JSON ou un alias courant.
  static FrontendShellPersistenceMode fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final mode in FrontendShellPersistenceMode.values) {
        if (mode.name.toLowerCase() == norm ||
            mode.label.toLowerCase() == norm) {
          return mode;
        }
      }
      switch (norm) {
        case 'indexed_stack':
        case 'indexed-stack':
        case 'stateful':
        case 'preserve':
          return FrontendShellPersistenceMode.indexedStack;
        case 'keep_alive':
        case 'keep-alive':
          return FrontendShellPersistenceMode.keepAlive;
        case 'reset':
        case 'stateless':
        case 'destroy':
          return FrontendShellPersistenceMode.recreate;
      }
    }
    return FrontendShellPersistenceMode.indexedStack;
  }
}

/// Mode de présentation d'une route Frontend dans le graphe de navigation.
enum FrontendRoutePresentation {
  /// Page plein écran standard dans le graphe ou le shell parent.
  page('Page'),

  /// Branche persistante de navigation principale portée par un shell.
  shellBranch('Branche de shell'),

  /// Fenêtre modale centrée rattachée à une route parente.
  dialog('Dialogue modal'),

  /// Feuille modale ancrée en bas d'écran.
  bottomSheet('Bottom sheet'),

  /// Panneau latéral coulissant (tiroir contextuel).
  sideSheet('Panneau latéral'),

  /// Tiroir de navigation ou de filtre dédié.
  drawer('Tiroir');

  /// Construit un mode de présentation de route.
  const FrontendRoutePresentation(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Indique si ce mode correspond à une présentation modale superposée.
  bool get isModal =>
      this == FrontendRoutePresentation.dialog ||
      this == FrontendRoutePresentation.bottomSheet ||
      this == FrontendRoutePresentation.sideSheet ||
      this == FrontendRoutePresentation.drawer;

  /// Résout un mode de présentation depuis JSON ou un alias courant.
  static FrontendRoutePresentation fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final mode in FrontendRoutePresentation.values) {
        if (mode.name.toLowerCase() == norm ||
            mode.label.toLowerCase() == norm) {
          return mode;
        }
      }
      switch (norm) {
        case 'standard':
        case 'a4document':
        case 'screen':
        case 'view':
          return FrontendRoutePresentation.page;
        case 'shell_branch':
        case 'shell-branch':
        case 'branch':
        case 'tab':
          return FrontendRoutePresentation.shellBranch;
        case 'modal':
          return FrontendRoutePresentation.dialog;
        case 'bottom_sheet':
        case 'bottom-sheet':
          return FrontendRoutePresentation.bottomSheet;
        case 'side_sheet':
        case 'side-sheet':
          return FrontendRoutePresentation.sideSheet;
      }
    }
    return FrontendRoutePresentation.page;
  }
}

/// Emplacement d'un paramètre de route (`path` ou `query`).
enum FrontendRouteParamLocation {
  /// Segment dynamique du chemin (ex. `:orderId`).
  path('Chemin (:param)'),

  /// Paramètre de requête d'URL (ex. `?page=1&sort=desc`).
  query('Requête (?param)');

  /// Construit un emplacement de paramètre.
  const FrontendRouteParamLocation(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout un emplacement de paramètre depuis JSON.
  static FrontendRouteParamLocation fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'query' || norm == 'queryparam' || norm == 'query_param') {
        return FrontendRouteParamLocation.query;
      }
      if (norm == 'path' || norm == 'pathparam' || norm == 'path_param') {
        return FrontendRouteParamLocation.path;
      }
    }
    return FrontendRouteParamLocation.path;
  }
}

/// Politique de repli appliquée lorsqu'un paramètre de route est absent ou invalide.
enum FrontendInvalidParamPolicy {
  /// Retourne la vue 404 Not Found.
  notFound404('Erreur 404'),

  /// Redirige proprement vers la route parente ou la racine.
  redirectParent('Rediriger vers parent'),

  /// Applique la valeur par défaut déclarée sur le paramètre.
  fallbackDefault('Valeur par défaut');

  /// Construit une politique de paramètre invalide.
  const FrontendInvalidParamPolicy(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout une politique de paramètre invalide depuis JSON.
  static FrontendInvalidParamPolicy fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final policy in FrontendInvalidParamPolicy.values) {
        if (policy.name.toLowerCase() == norm ||
            policy.label.toLowerCase() == norm) {
          return policy;
        }
      }
      switch (norm) {
        case '404':
        case 'not_found':
        case 'not-found':
          return FrontendInvalidParamPolicy.notFound404;
        case 'redirect_parent':
        case 'redirect-parent':
        case 'parent':
        case 'redirect':
          return FrontendInvalidParamPolicy.redirectParent;
        case 'default':
        case 'fallback':
        case 'fallback_default':
        case 'fallback-default':
          return FrontendInvalidParamPolicy.fallbackDefault;
      }
    }
    return FrontendInvalidParamPolicy.notFound404;
  }
}

/// Catégorie fonctionnelle d'un guard de navigation.
enum FrontendGuardKind {
  /// Exige une session utilisateur authentifiée active.
  authentication('Authentification'),

  /// Réservé aux visiteurs non authentifiés (ex. redirige hors `/login` si connecté).
  guestOnly('Invité uniquement'),

  /// Vérifie des rôles ou permissions métier (RBAC / ABAC).
  rbacPermission('Rôles & Permissions (RBAC)'),

  /// Vérifie l'activation d'un feature flag.
  featureFlag('Feature Flag'),

  /// Protège contre la perte de modifications non sauvegardées à la sortie d'écran.
  unsavedChanges('Modifications non enregistrées'),

  /// Vérifie une précondition métier (ex. onboarding terminé, tenant sélectionné).
  precondition('Précondition métier');

  /// Construit une catégorie de guard.
  const FrontendGuardKind(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Indique si ce guard sécurise l'accès authentifié ou par permissions.
  bool get protectsAccess =>
      this == FrontendGuardKind.authentication ||
      this == FrontendGuardKind.rbacPermission;

  /// Résout une catégorie de guard depuis JSON ou un alias courant.
  static FrontendGuardKind fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final kind in FrontendGuardKind.values) {
        if (kind.name.toLowerCase() == norm ||
            kind.label.toLowerCase() == norm) {
          return kind;
        }
      }
      switch (norm) {
        case 'auth':
        case 'authenticated':
        case 'session':
          return FrontendGuardKind.authentication;
        case 'guest':
        case 'guest_only':
        case 'guest-only':
        case 'anonymous':
          return FrontendGuardKind.guestOnly;
        case 'rbac':
        case 'role':
        case 'roles':
        case 'permission':
        case 'permissions':
        case 'rbac_permission':
          return FrontendGuardKind.rbacPermission;
        case 'flag':
        case 'feature_flag':
        case 'feature-flag':
          return FrontendGuardKind.featureFlag;
        case 'dirty':
        case 'unsaved':
        case 'unsaved_changes':
        case 'unsaved-changes':
        case 'leave':
          return FrontendGuardKind.unsavedChanges;
        case 'onboarding':
        case 'tenant':
        case 'precondition_data':
          return FrontendGuardKind.precondition;
      }
    }
    return FrontendGuardKind.authentication;
  }
}

/// Comportement déclenché lorsqu'un guard de navigation échoue.
enum FrontendGuardFailureAction {
  /// Redirige vers une route cible déclarée (ex. `/login`).
  redirect('Redirection'),

  /// Affiche la vue d'accès refusé 403 Forbidden.
  forbidden403('Accès refusé (403)'),

  /// Masque la ressource en affichant la vue 404 Not Found.
  notFound404('Introuvable (404)'),

  /// Demande une confirmation utilisateur avant de poursuivre (ex. sortie formulaire sale).
  confirmDialog('Confirmation utilisateur'),

  /// Bloque silencieusement la transition et reste sur la route courante.
  block('Bloquer la navigation');

  /// Construit une action d'échec de guard.
  const FrontendGuardFailureAction(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout une action d'échec depuis JSON ou un alias courant.
  static FrontendGuardFailureAction fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final action in FrontendGuardFailureAction.values) {
        if (action.name.toLowerCase() == norm ||
            action.label.toLowerCase() == norm) {
          return action;
        }
      }
      switch (norm) {
        case '403':
        case 'forbidden':
        case 'forbidden_403':
          return FrontendGuardFailureAction.forbidden403;
        case '404':
        case 'not_found':
        case 'not_found_404':
          return FrontendGuardFailureAction.notFound404;
        case 'confirm':
        case 'prompt':
        case 'prompt_confirm':
        case 'confirm_dialog':
          return FrontendGuardFailureAction.confirmDialog;
        case 'cancel':
        case 'deny':
          return FrontendGuardFailureAction.block;
      }
    }
    return FrontendGuardFailureAction.redirect;
  }
}

/// Politique appliquée lorsqu'un deep link est ouvert par un utilisateur non authentifié.
enum FrontendDeepLinkUnauthPolicy {
  /// Mémorise la destination, redirige vers le login puis reprend le deep link.
  preserveAndRedirectLogin('Mémoriser → Login → Reprendre'),

  /// Redirige simplement vers la route d'accueil ou de connexion sans reprise.
  redirectHome('Rediriger vers accueil'),

  /// Ouvre directement la route (deep link public).
  publicDirect('Accès public direct'),

  /// Affiche une page d'erreur ou d'invitation à se connecter.
  fallbackError('Afficher fallback erreur');

  /// Construit une politique d'ouverture de deep link non authentifié.
  const FrontendDeepLinkUnauthPolicy(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Résout une politique de deep link depuis JSON.
  static FrontendDeepLinkUnauthPolicy fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      for (final policy in FrontendDeepLinkUnauthPolicy.values) {
        if (policy.name.toLowerCase() == norm ||
            policy.label.toLowerCase() == norm) {
          return policy;
        }
      }
      switch (norm) {
        case 'preserve':
        case 'preserve_and_redirect':
        case 'preserve_and_redirect_login':
        case 'login_resume':
          return FrontendDeepLinkUnauthPolicy.preserveAndRedirectLogin;
        case 'home':
        case 'redirect_home':
          return FrontendDeepLinkUnauthPolicy.redirectHome;
        case 'public':
        case 'public_direct':
        case 'direct':
          return FrontendDeepLinkUnauthPolicy.publicDirect;
        case 'error':
        case 'fallback':
        case 'fallback_error':
          return FrontendDeepLinkUnauthPolicy.fallbackError;
      }
    }
    return FrontendDeepLinkUnauthPolicy.preserveAndRedirectLogin;
  }
}

/// Spécification immuable d'un shell / layout applicatif partagé par plusieurs routes.
@immutable
class FrontendShellSpec {
  /// Construit une spécification de shell immuable.
  FrontendShellSpec({
    required this.id,
    required this.technicalName,
    required this.name,
    this.applicationId,
    this.desktopPattern = UxShellPattern.navigationRail,
    this.tabletPattern = UxShellPattern.navigationRail,
    this.mobilePattern = UxShellPattern.tabs,
    this.persistenceMode = FrontendShellPersistenceMode.indexedStack,
    this.hasAppBar = true,
    this.hasBreadcrumbs = true,
    this.hasGlobalSearch = false,
    this.hasOfflineBanner = false,
    this.homeRouteId = '',
    this.postLoginRouteId = '',
    List<String> linkedComponentIds = const <String>[],
    this.notes = '',
  }) : linkedComponentIds = List<String>.unmodifiable(linkedComponentIds);

  /// Identifiant unique du shell.
  final String id;

  /// Nom technique ASCII (`PascalCase`, ex. `MainAppShell`, `AuthShell`).
  final String technicalName;

  /// Libellé lisible en français.
  final String name;

  /// Identifiant d'applicatif Front cible (`null` = partagé sur tous les fronts).
  final String? applicationId;

  /// Pattern de navigation utilisé sur grand écran (Desktop).
  final UxShellPattern desktopPattern;

  /// Pattern de navigation utilisé sur format intermédiaire (Tablette).
  final UxShellPattern tabletPattern;

  /// Pattern de navigation utilisé sur écran étroit (Mobile).
  final UxShellPattern mobilePattern;

  /// Stratégie de conservation d'état des branches du shell.
  final FrontendShellPersistenceMode persistenceMode;

  /// Indique si le shell expose une barre supérieure persistante.
  final bool hasAppBar;

  /// Indique si le shell affiche un fil d'Ariane contextuel.
  final bool hasBreadcrumbs;

  /// Indique si le shell embarque une recherche globale transversale.
  final bool hasGlobalSearch;

  /// Indique si le shell affiche un bandeau réactif d'état hors-ligne / alertes.
  final bool hasOfflineBanner;

  /// Identifiant de la route d'accueil par défaut dans ce shell.
  final String homeRouteId;

  /// Identifiant de la route cible par défaut après authentification réussie.
  final String postLoginRouteId;

  /// Identifiants des [FrontendUiComponentSpec] composant la structure du shell.
  final List<String> linkedComponentIds;

  /// Notes d'architecture ou conventions de mise en page du shell.
  final String notes;

  /// Indique si ce shell correspond au filtre d'applicatif [targetApplicationId].
  bool matchesApplication(String? targetApplicationId) =>
      targetApplicationId == null ||
      applicationId == null ||
      applicationId == targetApplicationId;

  /// Vérifie les invariants du shell.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendShellSpec.id ne peut pas être vide.',
      );
    }
    if (!_navAsciiIdentifierPattern.hasMatch(technicalName)) {
      throw FormatException(
        'FrontendShellSpec.technicalName invalide : $technicalName',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendShellSpec.name ne peut pas être vide.',
      );
    }
    if (applicationId != null && applicationId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendShellSpec.applicationId ne peut pas être une chaîne vide.',
      );
    }
  }

  /// Retourne une copie modifiée du shell.
  FrontendShellSpec copyWith({
    String? id,
    String? technicalName,
    String? name,
    String? applicationId,
    bool clearApplicationId = false,
    UxShellPattern? desktopPattern,
    UxShellPattern? tabletPattern,
    UxShellPattern? mobilePattern,
    FrontendShellPersistenceMode? persistenceMode,
    bool? hasAppBar,
    bool? hasBreadcrumbs,
    bool? hasGlobalSearch,
    bool? hasOfflineBanner,
    String? homeRouteId,
    String? postLoginRouteId,
    List<String>? linkedComponentIds,
    String? notes,
  }) => FrontendShellSpec(
    id: id ?? this.id,
    technicalName: technicalName ?? this.technicalName,
    name: name ?? this.name,
    applicationId: clearApplicationId
        ? null
        : (applicationId ?? this.applicationId),
    desktopPattern: desktopPattern ?? this.desktopPattern,
    tabletPattern: tabletPattern ?? this.tabletPattern,
    mobilePattern: mobilePattern ?? this.mobilePattern,
    persistenceMode: persistenceMode ?? this.persistenceMode,
    hasAppBar: hasAppBar ?? this.hasAppBar,
    hasBreadcrumbs: hasBreadcrumbs ?? this.hasBreadcrumbs,
    hasGlobalSearch: hasGlobalSearch ?? this.hasGlobalSearch,
    hasOfflineBanner: hasOfflineBanner ?? this.hasOfflineBanner,
    homeRouteId: homeRouteId ?? this.homeRouteId,
    postLoginRouteId: postLoginRouteId ?? this.postLoginRouteId,
    linkedComponentIds: linkedComponentIds ?? this.linkedComponentIds,
    notes: notes ?? this.notes,
  );

  /// Sérialise le shell en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'technicalName': technicalName,
    'name': name,
    if (applicationId != null) 'applicationId': applicationId,
    'desktopPattern': desktopPattern.name,
    'tabletPattern': tabletPattern.name,
    'mobilePattern': mobilePattern.name,
    'persistenceMode': persistenceMode.name,
    'hasAppBar': hasAppBar,
    'hasBreadcrumbs': hasBreadcrumbs,
    'hasGlobalSearch': hasGlobalSearch,
    'hasOfflineBanner': hasOfflineBanner,
    if (homeRouteId.isNotEmpty) 'homeRouteId': homeRouteId,
    if (postLoginRouteId.isNotEmpty) 'postLoginRouteId': postLoginRouteId,
    if (linkedComponentIds.isNotEmpty)
      'linkedComponentIds': linkedComponentIds,
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Désérialise un shell depuis JSON.
  factory FrontendShellSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('FrontendShellSpec doit être un objet JSON.');
    }
    final rawAppId = (raw['applicationId'] as String?)?.trim();
    final shell = FrontendShellSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      technicalName: (raw['technicalName'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      applicationId: (rawAppId == null || rawAppId.isEmpty) ? null : rawAppId,
      desktopPattern: UxShellPattern.fromJson(raw['desktopPattern']),
      tabletPattern: UxShellPattern.fromJson(
        raw['tabletPattern'] ?? raw['desktopPattern'],
      ),
      mobilePattern: UxShellPattern.fromJson(raw['mobilePattern'] ?? 'tabs'),
      persistenceMode: FrontendShellPersistenceMode.fromJson(
        raw['persistenceMode'],
      ),
      hasAppBar: raw['hasAppBar'] is bool ? raw['hasAppBar'] as bool : true,
      hasBreadcrumbs: raw['hasBreadcrumbs'] is bool
          ? raw['hasBreadcrumbs'] as bool
          : true,
      hasGlobalSearch: raw['hasGlobalSearch'] == true,
      hasOfflineBanner: raw['hasOfflineBanner'] == true,
      homeRouteId: (raw['homeRouteId'] as String?)?.trim() ?? '',
      postLoginRouteId: (raw['postLoginRouteId'] as String?)?.trim() ?? '',
      linkedComponentIds: _cleanNavStringList(raw['linkedComponentIds']),
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    shell.validate();
    return shell;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendShellSpec &&
          other.id == id &&
          other.technicalName == technicalName &&
          other.name == name &&
          other.applicationId == applicationId &&
          other.desktopPattern == desktopPattern &&
          other.tabletPattern == tabletPattern &&
          other.mobilePattern == mobilePattern &&
          other.persistenceMode == persistenceMode &&
          other.hasAppBar == hasAppBar &&
          other.hasBreadcrumbs == hasBreadcrumbs &&
          other.hasGlobalSearch == hasGlobalSearch &&
          other.hasOfflineBanner == hasOfflineBanner &&
          other.homeRouteId == homeRouteId &&
          other.postLoginRouteId == postLoginRouteId &&
          listEquals(other.linkedComponentIds, linkedComponentIds) &&
          other.notes == notes;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    technicalName,
    name,
    applicationId,
    desktopPattern,
    tabletPattern,
    mobilePattern,
    persistenceMode,
    hasAppBar,
    hasBreadcrumbs,
    hasGlobalSearch,
    hasOfflineBanner,
    homeRouteId,
    postLoginRouteId,
    Object.hashAll(linkedComponentIds),
    notes,
  ]);
}

/// Spécification immuable d'un paramètre typé de route (`path` ou `query`).
@immutable
class FrontendRouteParamSpec {
  /// Construit un paramètre typé de route.
  const FrontendRouteParamSpec({
    required this.name,
    this.location = FrontendRouteParamLocation.path,
    this.type = 'String',
    this.required = true,
    this.defaultValue = '',
    this.linkedValueObjectName = '',
    this.validationRule = '',
    this.invalidPolicy = FrontendInvalidParamPolicy.notFound404,
  });

  /// Nom technique du paramètre (ex. `orderId`, `page`, `sort`).
  final String name;

  /// Emplacement dans l'URL (`path` pour `:orderId` ou `query` pour `?page=1`).
  final FrontendRouteParamLocation location;

  /// Type attendu (ex. `UUID`, `String`, `int`, `bool`, `enum`).
  final String type;

  /// Indique si le paramètre est obligatoire.
  final bool required;

  /// Valeur par défaut appliquée lorsque le paramètre est optionnel ou en repli.
  final String defaultValue;

  /// Nom technique optionnel du `ValueObjectSpec` garantissant le format du paramètre.
  final String linkedValueObjectName;

  /// Règle de validation explicite (ex. `UUID v4`, `entier >= 1`, `asc|desc`).
  final String validationRule;

  /// Comportement lorsque le paramètre est invalide ou absent alors qu'obligatoire.
  final FrontendInvalidParamPolicy invalidPolicy;

  /// Vérifie les invariants du paramètre de route.
  void validate() {
    if (!_navAsciiIdentifierPattern.hasMatch(name.trim())) {
      throw FormatException('FrontendRouteParamSpec.name invalide : $name');
    }
    if (type.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteParamSpec.type ne peut pas être vide.',
      );
    }
  }

  /// Retourne une copie modifiée du paramètre.
  FrontendRouteParamSpec copyWith({
    String? name,
    FrontendRouteParamLocation? location,
    String? type,
    bool? required,
    String? defaultValue,
    String? linkedValueObjectName,
    String? validationRule,
    FrontendInvalidParamPolicy? invalidPolicy,
  }) => FrontendRouteParamSpec(
    name: name ?? this.name,
    location: location ?? this.location,
    type: type ?? this.type,
    required: required ?? this.required,
    defaultValue: defaultValue ?? this.defaultValue,
    linkedValueObjectName: linkedValueObjectName ?? this.linkedValueObjectName,
    validationRule: validationRule ?? this.validationRule,
    invalidPolicy: invalidPolicy ?? this.invalidPolicy,
  );

  /// Sérialise le paramètre en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'name': name,
    'location': location.name,
    'type': type,
    'required': required,
    if (defaultValue.isNotEmpty) 'defaultValue': defaultValue,
    if (linkedValueObjectName.isNotEmpty)
      'linkedValueObjectName': linkedValueObjectName,
    if (validationRule.isNotEmpty) 'validationRule': validationRule,
    'invalidPolicy': invalidPolicy.name,
  };

  /// Désérialise un paramètre depuis JSON.
  factory FrontendRouteParamSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendRouteParamSpec doit être un objet JSON.',
      );
    }
    final location = FrontendRouteParamLocation.fromJson(raw['location']);
    final rawType = (raw['type'] as String?)?.trim() ?? '';
    final param = FrontendRouteParamSpec(
      name: (raw['name'] as String?)?.trim() ?? '',
      location: location,
      type: rawType.isEmpty ? 'String' : rawType,
      required: raw['required'] is bool
          ? raw['required'] as bool
          : location == FrontendRouteParamLocation.path,
      defaultValue: raw['defaultValue'] == null ? '' : '${raw['defaultValue']}',
      linkedValueObjectName:
          (raw['linkedValueObjectName'] as String?)?.trim() ?? '',
      validationRule: (raw['validationRule'] as String?)?.trim() ?? '',
      invalidPolicy: FrontendInvalidParamPolicy.fromJson(
        raw['invalidPolicy'] ??
            (location == FrontendRouteParamLocation.query
                ? 'fallbackDefault'
                : 'notFound404'),
      ),
    );
    param.validate();
    return param;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendRouteParamSpec &&
          other.name == name &&
          other.location == location &&
          other.type == type &&
          other.required == required &&
          other.defaultValue == defaultValue &&
          other.linkedValueObjectName == linkedValueObjectName &&
          other.validationRule == validationRule &&
          other.invalidPolicy == invalidPolicy;

  @override
  int get hashCode => Object.hash(
    name,
    location,
    type,
    required,
    defaultValue,
    linkedValueObjectName,
    validationRule,
    invalidPolicy,
  );
}

/// Spécification immuable d'une route Frontend typée avec ses paramètres,
/// son rattachement shell/écran, ses guards et son suivi des 4 jalons Build.
@immutable
class FrontendRouteSpec {
  /// Construit une route Frontend immuable en normalisant [path].
  FrontendRouteSpec({
    required this.id,
    required this.technicalName,
    this.routeName = '',
    required this.name,
    required String path,
    this.applicationId,
    this.sourceUxRouteId = '',
    this.linkedScreenId,
    this.shellId,
    this.parentRouteId = '',
    this.presentation = FrontendRoutePresentation.page,
    this.showInPrimaryNav = true,
    this.navOrder = 0,
    this.iconName = 'alt_route_rounded',
    this.badgeSource = '',
    this.isPublic = false,
    List<String> guardIds = const <String>[],
    List<FrontendRouteParamSpec> params = const <FrontendRouteParamSpec>[],
    this.version = '0.1.0',
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    this.notes = '',
  }) : path = normalizePath(path),
       guardIds = List<String>.unmodifiable(guardIds),
       params = List<FrontendRouteParamSpec>.unmodifiable(params),
       states = Map<ContractStage, ContractStatus>.unmodifiable(states);

  /// Identifiant technique unique de la route.
  final String id;

  /// Nom technique ASCII (`PascalCase`, ex. `OrderDetailRoute`).
  final String technicalName;

  /// Clé symbolique de route nommée (ex. `orders.detail`).
  final String routeName;

  /// Libellé fonctionnel affiché dans la navigation et les diagnostics.
  final String name;

  /// Chemin applicatif normalisé commençant par `'/'` (ex. `'/orders/:orderId'`).
  final String path;

  /// Identifiant de l'applicatif Front porteur (`null` = partagé).
  final String? applicationId;

  /// Identifiant du nœud UX source (`UxRouteNode.id`) lors d'une promotion.
  final String sourceUxRouteId;

  /// Identifiant optionnel du [FrontendScreenDesignSpec] rendu par cette route.
  final String? linkedScreenId;

  /// Identifiant optionnel du [FrontendShellSpec] englobant cette route.
  final String? shellId;

  /// Identifiant optionnel de la route parente dans la hiérarchie.
  final String parentRouteId;

  /// Mode de présentation de la route (`page`, `shellBranch`, `dialog`, etc.).
  final FrontendRoutePresentation presentation;

  /// Indique si cette route apparaît dans la navigation primaire du shell.
  final bool showInPrimaryNav;

  /// Ordre d'affichage dans la navigation primaire.
  final int navOrder;

  /// Nom d'icône symbolique associé à l'entrée de navigation.
  final String iconName;

  /// Source optionnelle d'un badge dynamique (ex. `pendingOrdersCount`).
  final String badgeSource;

  /// Indique si la route est explicitement publique (accessible sans authentification).
  final bool isPublic;

  /// Identifiants des [FrontendRouteGuardSpec] appliqués à cette route.
  final List<String> guardIds;

  /// Paramètres typés (`path` et `query`) acceptés par cette route.
  final List<FrontendRouteParamSpec> params;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// États d'avancement par étape ([ContractStage]).
  final Map<ContractStage, ContractStatus> states;

  /// Notes d'architecture ou particularités de navigation.
  final String notes;

  /// Normalise un chemin non vide pour débuter par `'/'` sans barre finale superflue.
  static String normalizePath(String raw) {
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return '';
    final withSlash = trimmed.startsWith('/') ? trimmed : '/$trimmed';
    final collapsed = withSlash.replaceAll(RegExp(r'/+'), '/');
    if (collapsed.length > 1 && collapsed.endsWith('/')) {
      return collapsed.substring(0, collapsed.length - 1);
    }
    return collapsed;
  }

  /// Extrait les noms des segments dynamiques `:param` contenus dans [path].
  static List<String> extractPathParamNames(String path) {
    final seen = <String>{};
    final result = <String>[];
    for (final match in _navPathParamPattern.allMatches(path)) {
      final name = match.group(1)?.trim() ?? '';
      if (name.isNotEmpty && seen.add(name)) {
        result.add(name);
      }
    }
    return List<String>.unmodifiable(result);
  }

  /// Retourne les paramètres de chemin (`location == path`).
  List<FrontendRouteParamSpec> get pathParams =>
      List<FrontendRouteParamSpec>.unmodifiable(
        params.where((p) => p.location == FrontendRouteParamLocation.path),
      );

  /// Retourne les paramètres de requête (`location == query`).
  List<FrontendRouteParamSpec> get queryParams =>
      List<FrontendRouteParamSpec>.unmodifiable(
        params.where((p) => p.location == FrontendRouteParamLocation.query),
      );

  /// Indique si cette route correspond au filtre d'applicatif [targetApplicationId].
  bool matchesApplication(String? targetApplicationId) =>
      targetApplicationId == null ||
      applicationId == null ||
      applicationId == targetApplicationId;

  /// Retourne le statut de l'étape [stage] ([ContractStatus.pending] par défaut).
  ContractStatus statusOf(ContractStage stage) =>
      states[stage] ?? ContractStatus.pending;

  /// Vérifie les invariants de la route Frontend.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteSpec.id ne peut pas être vide.',
      );
    }
    if (!_navAsciiIdentifierPattern.hasMatch(technicalName)) {
      throw FormatException(
        'FrontendRouteSpec.technicalName invalide : $technicalName',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteSpec.name ne peut pas être vide.',
      );
    }
    if (path.trim().isEmpty || !path.startsWith('/')) {
      throw FormatException(
        'FrontendRouteSpec.path doit commencer par "/" : $path',
      );
    }
    if (applicationId != null && applicationId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteSpec.applicationId ne peut pas être une chaîne vide.',
      );
    }
    if (linkedScreenId != null && linkedScreenId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteSpec.linkedScreenId ne peut pas être une chaîne vide.',
      );
    }
    if (shellId != null && shellId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteSpec.shellId ne peut pas être une chaîne vide.',
      );
    }
    if (!_navSemVerPattern.hasMatch(version)) {
      throw FormatException(
        'FrontendRouteSpec.version doit être au format x.y.z : $version',
      );
    }
    final seenParams = <String>{};
    for (final param in params) {
      param.validate();
      final key = '${param.location.name}:${param.name.toLowerCase()}';
      if (!seenParams.add(key)) {
        throw FormatException(
          'Paramètre de route dupliqué sur $technicalName : ${param.name}',
        );
      }
    }
  }

  /// Retourne une copie modifiée de la route.
  FrontendRouteSpec copyWith({
    String? id,
    String? technicalName,
    String? routeName,
    String? name,
    String? path,
    String? applicationId,
    bool clearApplicationId = false,
    String? sourceUxRouteId,
    String? linkedScreenId,
    bool clearLinkedScreenId = false,
    String? shellId,
    bool clearShellId = false,
    String? parentRouteId,
    FrontendRoutePresentation? presentation,
    bool? showInPrimaryNav,
    int? navOrder,
    String? iconName,
    String? badgeSource,
    bool? isPublic,
    List<String>? guardIds,
    List<FrontendRouteParamSpec>? params,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    String? notes,
  }) => FrontendRouteSpec(
    id: id ?? this.id,
    technicalName: technicalName ?? this.technicalName,
    routeName: routeName ?? this.routeName,
    name: name ?? this.name,
    path: path ?? this.path,
    applicationId: clearApplicationId
        ? null
        : (applicationId ?? this.applicationId),
    sourceUxRouteId: sourceUxRouteId ?? this.sourceUxRouteId,
    linkedScreenId: clearLinkedScreenId
        ? null
        : (linkedScreenId ?? this.linkedScreenId),
    shellId: clearShellId ? null : (shellId ?? this.shellId),
    parentRouteId: parentRouteId ?? this.parentRouteId,
    presentation: presentation ?? this.presentation,
    showInPrimaryNav: showInPrimaryNav ?? this.showInPrimaryNav,
    navOrder: navOrder ?? this.navOrder,
    iconName: iconName ?? this.iconName,
    badgeSource: badgeSource ?? this.badgeSource,
    isPublic: isPublic ?? this.isPublic,
    guardIds: guardIds ?? this.guardIds,
    params: params ?? this.params,
    version: version ?? this.version,
    states: states ?? this.states,
    notes: notes ?? this.notes,
  );

  /// Sérialise la route en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'technicalName': technicalName,
    if (routeName.isNotEmpty) 'routeName': routeName,
    'name': name,
    'path': path,
    if (applicationId != null) 'applicationId': applicationId,
    if (sourceUxRouteId.isNotEmpty) 'sourceUxRouteId': sourceUxRouteId,
    if (linkedScreenId != null) 'linkedScreenId': linkedScreenId,
    if (shellId != null) 'shellId': shellId,
    if (parentRouteId.isNotEmpty) 'parentRouteId': parentRouteId,
    'presentation': presentation.name,
    'showInPrimaryNav': showInPrimaryNav,
    if (navOrder != 0) 'navOrder': navOrder,
    if (iconName.isNotEmpty) 'iconName': iconName,
    if (badgeSource.isNotEmpty) 'badgeSource': badgeSource,
    'isPublic': isPublic,
    if (guardIds.isNotEmpty) 'guardIds': guardIds,
    if (params.isNotEmpty) 'params': [for (final p in params) p.toJson()],
    'version': version,
    if (states.isNotEmpty) 'states': contractStatesToJson(states),
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Désérialise une route depuis JSON.
  factory FrontendRouteSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('FrontendRouteSpec doit être un objet JSON.');
    }
    final rawAppId = (raw['applicationId'] as String?)?.trim();
    final rawScreenId = (raw['linkedScreenId'] as String?)?.trim();
    final rawShellId = (raw['shellId'] as String?)?.trim();
    final rawVersion = (raw['version'] as String?)?.trim() ?? '';
    final rawIcon = (raw['iconName'] as String?)?.trim() ?? '';
    final presentation = FrontendRoutePresentation.fromJson(
      raw['presentation'],
    );
    final rawOrder = raw['navOrder'];
    final navOrder = switch (rawOrder) {
      final int v => v,
      final num v when v.isFinite => v.round(),
      final String s => int.tryParse(s.trim()) ?? 0,
      _ => 0,
    };
    final route = FrontendRouteSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      technicalName: (raw['technicalName'] as String?)?.trim() ?? '',
      routeName: (raw['routeName'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      path: (raw['path'] as String?)?.trim() ?? '/',
      applicationId: (rawAppId == null || rawAppId.isEmpty) ? null : rawAppId,
      sourceUxRouteId: (raw['sourceUxRouteId'] as String?)?.trim() ?? '',
      linkedScreenId: (rawScreenId == null || rawScreenId.isEmpty)
          ? null
          : rawScreenId,
      shellId: (rawShellId == null || rawShellId.isEmpty) ? null : rawShellId,
      parentRouteId: (raw['parentRouteId'] as String?)?.trim() ?? '',
      presentation: presentation,
      showInPrimaryNav: raw['showInPrimaryNav'] is bool
          ? raw['showInPrimaryNav'] as bool
          : !presentation.isModal,
      navOrder: navOrder,
      iconName: rawIcon.isEmpty ? 'alt_route_rounded' : rawIcon,
      badgeSource: (raw['badgeSource'] as String?)?.trim() ?? '',
      isPublic: raw['isPublic'] == true,
      guardIds: _cleanNavStringList(raw['guardIds']),
      params: <FrontendRouteParamSpec>[
        if (raw['params'] is List)
          for (final item in raw['params'] as List)
            FrontendRouteParamSpec.fromJson(item),
      ],
      version: rawVersion.isEmpty ? '0.1.0' : rawVersion,
      states: parseContractStatesJson(raw['states']),
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    route.validate();
    return route;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendRouteSpec &&
          other.id == id &&
          other.technicalName == technicalName &&
          other.routeName == routeName &&
          other.name == name &&
          other.path == path &&
          other.applicationId == applicationId &&
          other.sourceUxRouteId == sourceUxRouteId &&
          other.linkedScreenId == linkedScreenId &&
          other.shellId == shellId &&
          other.parentRouteId == parentRouteId &&
          other.presentation == presentation &&
          other.showInPrimaryNav == showInPrimaryNav &&
          other.navOrder == navOrder &&
          other.iconName == iconName &&
          other.badgeSource == badgeSource &&
          other.isPublic == isPublic &&
          listEquals(other.guardIds, guardIds) &&
          listEquals(other.params, params) &&
          other.version == version &&
          mapEquals(other.states, states) &&
          other.notes == notes;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    technicalName,
    routeName,
    name,
    path,
    applicationId,
    sourceUxRouteId,
    linkedScreenId,
    shellId,
    parentRouteId,
    presentation,
    showInPrimaryNav,
    navOrder,
    iconName,
    badgeSource,
    isPublic,
    Object.hashAll(guardIds),
    Object.hashAll(params),
    version,
    _navContractStatesHash(states),
    notes,
  ]);
}

/// Spécification immuable d'un guard de navigation ordonné, réactif et testable.
@immutable
class FrontendRouteGuardSpec {
  /// Construit un guard de navigation immuable.
  FrontendRouteGuardSpec({
    required this.id,
    required this.technicalName,
    required this.name,
    this.kind = FrontendGuardKind.authentication,
    this.applicationId,
    this.priority = 10,
    this.reactiveStateSource = '',
    List<String> requiredRolesOrPermissions = const <String>[],
    List<String> linkedRuleCodes = const <String>[],
    this.failureAction = FrontendGuardFailureAction.redirect,
    this.redirectRouteId = '',
    this.preserveRedirectParam = true,
    this.redirectParamName = 'redirect',
    this.enforceInternalRelativeRedirect = true,
    this.version = '0.1.0',
    Map<ContractStage, ContractStatus> states =
        const <ContractStage, ContractStatus>{},
    this.description = '',
  }) : requiredRolesOrPermissions = List<String>.unmodifiable(
         requiredRolesOrPermissions,
       ),
       linkedRuleCodes = List<String>.unmodifiable(linkedRuleCodes),
       states = Map<ContractStage, ContractStatus>.unmodifiable(states);

  /// Identifiant technique unique du guard.
  final String id;

  /// Nom technique ASCII (`PascalCase`, ex. `AuthGuard`, `AdminPermissionGuard`).
  final String technicalName;

  /// Libellé fonctionnel lisible en français.
  final String name;

  /// Catégorie fonctionnelle du guard (`authentication`, `rbacPermission`, etc.).
  final FrontendGuardKind kind;

  /// Identifiant d'applicatif Front cible (`null` = partagé).
  final String? applicationId;

  /// Ordre d'exécution dans le pipeline de guards (plus petit = évalué en premier).
  final int priority;

  /// Source d'état réactive écoutée pour ré-évaluer la route (ex. `authSessionState`).
  final String reactiveStateSource;

  /// Rôles, personas ou permissions requis lorsque [kind] vaut `rbacPermission`.
  final List<String> requiredRolesOrPermissions;

  /// Codes des règles métier (`RG-xxx`) justifiant ce guard.
  final List<String> linkedRuleCodes;

  /// Comportement déterministe en cas d'échec du guard.
  final FrontendGuardFailureAction failureAction;

  /// Identifiant de la route de redirection cible lorsque [failureAction] vaut `redirect`.
  final String redirectRouteId;

  /// Indique si la destination initiale est conservée en paramètre de requête.
  final bool preserveRedirectParam;

  /// Nom du paramètre de requête transportant la destination initiale (`from` ou `redirect`).
  final String redirectParamName;

  /// Impose la validation anti-open-redirect (chemins relatifs internes `/` uniquement).
  final bool enforceInternalRelativeRedirect;

  /// Version sémantique (`x.y.z`).
  final String version;

  /// États d'avancement par étape ([ContractStage]).
  final Map<ContractStage, ContractStatus> states;

  /// Description détaillée des conditions d'évaluation et cas limites.
  final String description;

  /// Indique si ce guard correspond au filtre d'applicatif [targetApplicationId].
  bool matchesApplication(String? targetApplicationId) =>
      targetApplicationId == null ||
      applicationId == null ||
      applicationId == targetApplicationId;

  /// Retourne le statut de l'étape [stage] ([ContractStatus.pending] par défaut).
  ContractStatus statusOf(ContractStage stage) =>
      states[stage] ?? ContractStatus.pending;

  /// Vérifie les invariants du guard de navigation.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteGuardSpec.id ne peut pas être vide.',
      );
    }
    if (!_navAsciiIdentifierPattern.hasMatch(technicalName)) {
      throw FormatException(
        'FrontendRouteGuardSpec.technicalName invalide : $technicalName',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteGuardSpec.name ne peut pas être vide.',
      );
    }
    if (applicationId != null && applicationId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendRouteGuardSpec.applicationId ne peut pas être une chaîne vide.',
      );
    }
    if (priority < 0) {
      throw FormatException(
        'FrontendRouteGuardSpec.priority doit être >= 0 : $priority',
      );
    }
    if (!_navSemVerPattern.hasMatch(version)) {
      throw FormatException(
        'FrontendRouteGuardSpec.version doit être au format x.y.z : $version',
      );
    }
  }

  /// Retourne une copie modifiée du guard.
  FrontendRouteGuardSpec copyWith({
    String? id,
    String? technicalName,
    String? name,
    FrontendGuardKind? kind,
    String? applicationId,
    bool clearApplicationId = false,
    int? priority,
    String? reactiveStateSource,
    List<String>? requiredRolesOrPermissions,
    List<String>? linkedRuleCodes,
    FrontendGuardFailureAction? failureAction,
    String? redirectRouteId,
    bool? preserveRedirectParam,
    String? redirectParamName,
    bool? enforceInternalRelativeRedirect,
    String? version,
    Map<ContractStage, ContractStatus>? states,
    String? description,
  }) => FrontendRouteGuardSpec(
    id: id ?? this.id,
    technicalName: technicalName ?? this.technicalName,
    name: name ?? this.name,
    kind: kind ?? this.kind,
    applicationId: clearApplicationId
        ? null
        : (applicationId ?? this.applicationId),
    priority: priority ?? this.priority,
    reactiveStateSource: reactiveStateSource ?? this.reactiveStateSource,
    requiredRolesOrPermissions:
        requiredRolesOrPermissions ?? this.requiredRolesOrPermissions,
    linkedRuleCodes: linkedRuleCodes ?? this.linkedRuleCodes,
    failureAction: failureAction ?? this.failureAction,
    redirectRouteId: redirectRouteId ?? this.redirectRouteId,
    preserveRedirectParam: preserveRedirectParam ?? this.preserveRedirectParam,
    redirectParamName: redirectParamName ?? this.redirectParamName,
    enforceInternalRelativeRedirect:
        enforceInternalRelativeRedirect ?? this.enforceInternalRelativeRedirect,
    version: version ?? this.version,
    states: states ?? this.states,
    description: description ?? this.description,
  );

  /// Sérialise le guard en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'technicalName': technicalName,
    'name': name,
    'kind': kind.name,
    if (applicationId != null) 'applicationId': applicationId,
    'priority': priority,
    if (reactiveStateSource.isNotEmpty)
      'reactiveStateSource': reactiveStateSource,
    if (requiredRolesOrPermissions.isNotEmpty)
      'requiredRolesOrPermissions': requiredRolesOrPermissions,
    if (linkedRuleCodes.isNotEmpty) 'linkedRuleCodes': linkedRuleCodes,
    'failureAction': failureAction.name,
    if (redirectRouteId.isNotEmpty) 'redirectRouteId': redirectRouteId,
    'preserveRedirectParam': preserveRedirectParam,
    if (redirectParamName.isNotEmpty) 'redirectParamName': redirectParamName,
    'enforceInternalRelativeRedirect': enforceInternalRelativeRedirect,
    'version': version,
    if (states.isNotEmpty) 'states': contractStatesToJson(states),
    if (description.isNotEmpty) 'description': description,
  };

  /// Désérialise un guard depuis JSON.
  factory FrontendRouteGuardSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendRouteGuardSpec doit être un objet JSON.',
      );
    }
    final rawAppId = (raw['applicationId'] as String?)?.trim();
    final rawVersion = (raw['version'] as String?)?.trim() ?? '';
    final rawPriority = raw['priority'];
    final priority = switch (rawPriority) {
      final int v => v < 0 ? 0 : v,
      final num v when v.isFinite => v.round() < 0 ? 0 : v.round(),
      final String s => (int.tryParse(s.trim()) ?? 10).clamp(0, 9999),
      _ => 10,
    };
    final rawRedirectParam = (raw['redirectParamName'] as String?)?.trim();
    final guard = FrontendRouteGuardSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      technicalName: (raw['technicalName'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      kind: FrontendGuardKind.fromJson(raw['kind']),
      applicationId: (rawAppId == null || rawAppId.isEmpty) ? null : rawAppId,
      priority: priority,
      reactiveStateSource: (raw['reactiveStateSource'] as String?)?.trim() ?? '',
      requiredRolesOrPermissions: _cleanNavStringList(
        raw['requiredRolesOrPermissions'],
      ),
      linkedRuleCodes: _cleanNavStringList(raw['linkedRuleCodes']),
      failureAction: FrontendGuardFailureAction.fromJson(raw['failureAction']),
      redirectRouteId: (raw['redirectRouteId'] as String?)?.trim() ?? '',
      preserveRedirectParam: raw['preserveRedirectParam'] is bool
          ? raw['preserveRedirectParam'] as bool
          : true,
      redirectParamName:
          (rawRedirectParam == null || rawRedirectParam.isEmpty)
          ? 'redirect'
          : rawRedirectParam,
      enforceInternalRelativeRedirect:
          raw['enforceInternalRelativeRedirect'] is bool
          ? raw['enforceInternalRelativeRedirect'] as bool
          : true,
      version: rawVersion.isEmpty ? '0.1.0' : rawVersion,
      states: parseContractStatesJson(raw['states']),
      description: (raw['description'] as String?)?.trim() ?? '',
    );
    guard.validate();
    return guard;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendRouteGuardSpec &&
          other.id == id &&
          other.technicalName == technicalName &&
          other.name == name &&
          other.kind == kind &&
          other.applicationId == applicationId &&
          other.priority == priority &&
          other.reactiveStateSource == reactiveStateSource &&
          listEquals(
            other.requiredRolesOrPermissions,
            requiredRolesOrPermissions,
          ) &&
          listEquals(other.linkedRuleCodes, linkedRuleCodes) &&
          other.failureAction == failureAction &&
          other.redirectRouteId == redirectRouteId &&
          other.preserveRedirectParam == preserveRedirectParam &&
          other.redirectParamName == redirectParamName &&
          other.enforceInternalRelativeRedirect ==
              enforceInternalRelativeRedirect &&
          other.version == version &&
          mapEquals(other.states, states) &&
          other.description == description;

  @override
  int get hashCode => Object.hashAll(<Object?>[
    id,
    technicalName,
    name,
    kind,
    applicationId,
    priority,
    reactiveStateSource,
    Object.hashAll(requiredRolesOrPermissions),
    Object.hashAll(linkedRuleCodes),
    failureAction,
    redirectRouteId,
    preserveRedirectParam,
    redirectParamName,
    enforceInternalRelativeRedirect,
    version,
    _navContractStatesHash(states),
    description,
  ]);
}

/// Spécification immuable d'un deep link externe pointant vers une route interne.
@immutable
class FrontendDeepLinkSpec {
  /// Construit une spécification de deep link immuable.
  FrontendDeepLinkSpec({
    required this.id,
    required this.name,
    required this.uriPattern,
    this.applicationId,
    required this.targetRouteId,
    Map<String, String> paramMapping = const <String, String>{},
    this.unauthenticatedPolicy =
        FrontendDeepLinkUnauthPolicy.preserveAndRedirectLogin,
    this.fallbackUrl = '',
    this.notes = '',
  }) : paramMapping = Map<String, String>.unmodifiable(paramMapping);

  /// Identifiant unique du deep link.
  final String id;

  /// Libellé métier du lien profond (ex. « Ouverture détail commande par e-mail »).
  final String name;

  /// Motif d'URI canonique (ex. `https://app.example.com/orders/:orderId` ou `/orders/:orderId`).
  final String uriPattern;

  /// Identifiant d'applicatif Front cible (`null` = partagé).
  final String? applicationId;

  /// Identifiant de la [FrontendRouteSpec] interne cible.
  final String targetRouteId;

  /// Correspondance `paramExterne -> paramRouteInterne` si différente.
  final Map<String, String> paramMapping;

  /// Comportement si le lien est ouvert sans session active.
  final FrontendDeepLinkUnauthPolicy unauthenticatedPolicy;

  /// URL ou route de repli lorsque la cible est indisponible.
  final String fallbackUrl;

  /// Notes d'intégration ou de validation du deep link.
  final String notes;

  /// Indique si ce deep link correspond au filtre d'applicatif [targetApplicationId].
  bool matchesApplication(String? targetApplicationId) =>
      targetApplicationId == null ||
      applicationId == null ||
      applicationId == targetApplicationId;

  /// Vérifie les invariants du deep link.
  void validate() {
    if (id.trim().isEmpty) {
      throw const FormatException(
        'FrontendDeepLinkSpec.id ne peut pas être vide.',
      );
    }
    if (name.trim().isEmpty) {
      throw const FormatException(
        'FrontendDeepLinkSpec.name ne peut pas être vide.',
      );
    }
    if (uriPattern.trim().isEmpty) {
      throw const FormatException(
        'FrontendDeepLinkSpec.uriPattern ne peut pas être vide.',
      );
    }
    if (applicationId != null && applicationId!.trim().isEmpty) {
      throw const FormatException(
        'FrontendDeepLinkSpec.applicationId ne peut pas être une chaîne vide.',
      );
    }
  }

  /// Retourne une copie modifiée du deep link.
  FrontendDeepLinkSpec copyWith({
    String? id,
    String? name,
    String? uriPattern,
    String? applicationId,
    bool clearApplicationId = false,
    String? targetRouteId,
    Map<String, String>? paramMapping,
    FrontendDeepLinkUnauthPolicy? unauthenticatedPolicy,
    String? fallbackUrl,
    String? notes,
  }) => FrontendDeepLinkSpec(
    id: id ?? this.id,
    name: name ?? this.name,
    uriPattern: uriPattern ?? this.uriPattern,
    applicationId: clearApplicationId
        ? null
        : (applicationId ?? this.applicationId),
    targetRouteId: targetRouteId ?? this.targetRouteId,
    paramMapping: paramMapping ?? this.paramMapping,
    unauthenticatedPolicy: unauthenticatedPolicy ?? this.unauthenticatedPolicy,
    fallbackUrl: fallbackUrl ?? this.fallbackUrl,
    notes: notes ?? this.notes,
  );

  /// Sérialise le deep link en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'name': name,
    'uriPattern': uriPattern,
    if (applicationId != null) 'applicationId': applicationId,
    if (targetRouteId.isNotEmpty) 'targetRouteId': targetRouteId,
    if (paramMapping.isNotEmpty) 'paramMapping': paramMapping,
    'unauthenticatedPolicy': unauthenticatedPolicy.name,
    if (fallbackUrl.isNotEmpty) 'fallbackUrl': fallbackUrl,
    if (notes.isNotEmpty) 'notes': notes,
  };

  /// Désérialise un deep link depuis JSON.
  factory FrontendDeepLinkSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'FrontendDeepLinkSpec doit être un objet JSON.',
      );
    }
    final deepLink = FrontendDeepLinkSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      name: (raw['name'] as String?)?.trim() ?? '',
      uriPattern: (raw['uriPattern'] as String?)?.trim() ?? '',
      applicationId: ((raw['applicationId'] as String?)?.trim().isEmpty ?? true)
          ? null
          : (raw['applicationId'] as String).trim(),
      targetRouteId: (raw['targetRouteId'] as String?)?.trim() ?? '',
      paramMapping: _cleanNavStringMap(raw['paramMapping']),
      unauthenticatedPolicy: FrontendDeepLinkUnauthPolicy.fromJson(
        raw['unauthenticatedPolicy'],
      ),
      fallbackUrl: (raw['fallbackUrl'] as String?)?.trim() ?? '',
      notes: (raw['notes'] as String?)?.trim() ?? '',
    );
    deepLink.validate();
    return deepLink;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendDeepLinkSpec &&
          other.id == id &&
          other.name == name &&
          other.uriPattern == uriPattern &&
          other.applicationId == applicationId &&
          other.targetRouteId == targetRouteId &&
          mapEquals(other.paramMapping, paramMapping) &&
          other.unauthenticatedPolicy == unauthenticatedPolicy &&
          other.fallbackUrl == fallbackUrl &&
          other.notes == notes;

  @override
  int get hashCode => Object.hash(
    id,
    name,
    uriPattern,
    applicationId,
    targetRouteId,
    _navStringMapHash(paramMapping),
    unauthenticatedPolicy,
    fallbackUrl,
    notes,
  );
}

/// Politique globale des routes et écrans d'erreur de navigation (404, 403, 401, 500).
@immutable
class FrontendNavigationErrorPolicy {
  /// Construit une politique d'erreur de navigation immuable.
  const FrontendNavigationErrorPolicy({
    this.notFoundRouteId = '',
    this.forbiddenRouteId = '',
    this.unauthorizedRedirectRouteId = '',
    this.errorFallbackMessage = '',
    this.allowRetryAction = true,
  });

  /// Politique d'erreur vide par défaut.
  static const FrontendNavigationErrorPolicy empty =
      FrontendNavigationErrorPolicy();

  /// Route ou écran dédié aux URLs inconnues ou paramètres introuvables (404).
  final String notFoundRouteId;

  /// Route ou écran dédié aux accès refusés par manque de permissions (403).
  final String forbiddenRouteId;

  /// Route de redirection par défaut sur session expirée / non authentifiée (401).
  final String unauthorizedRedirectRouteId;

  /// Message utilisateur de repli en cas d'erreur fatale de navigation (500).
  final String errorFallbackMessage;

  /// Indique si un bouton d'action (« Réessayer » / « Retour accueil ») est proposé.
  final bool allowRetryAction;

  /// Indique si au moins une configuration d'erreur personnalisée est renseignée.
  bool get hasContent =>
      notFoundRouteId.isNotEmpty ||
      forbiddenRouteId.isNotEmpty ||
      unauthorizedRedirectRouteId.isNotEmpty ||
      errorFallbackMessage.isNotEmpty ||
      !allowRetryAction;

  /// Vérifie les invariants de la politique d'erreur.
  void validate() {}

  /// Retourne une copie modifiée de la politique d'erreur.
  FrontendNavigationErrorPolicy copyWith({
    String? notFoundRouteId,
    String? forbiddenRouteId,
    String? unauthorizedRedirectRouteId,
    String? errorFallbackMessage,
    bool? allowRetryAction,
  }) => FrontendNavigationErrorPolicy(
    notFoundRouteId: notFoundRouteId ?? this.notFoundRouteId,
    forbiddenRouteId: forbiddenRouteId ?? this.forbiddenRouteId,
    unauthorizedRedirectRouteId:
        unauthorizedRedirectRouteId ?? this.unauthorizedRedirectRouteId,
    errorFallbackMessage: errorFallbackMessage ?? this.errorFallbackMessage,
    allowRetryAction: allowRetryAction ?? this.allowRetryAction,
  );

  /// Sérialise la politique d'erreur en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (notFoundRouteId.isNotEmpty) 'notFoundRouteId': notFoundRouteId,
    if (forbiddenRouteId.isNotEmpty) 'forbiddenRouteId': forbiddenRouteId,
    if (unauthorizedRedirectRouteId.isNotEmpty)
      'unauthorizedRedirectRouteId': unauthorizedRedirectRouteId,
    if (errorFallbackMessage.isNotEmpty)
      'errorFallbackMessage': errorFallbackMessage,
    'allowRetryAction': allowRetryAction,
  };

  /// Désérialise une politique d'erreur depuis JSON.
  factory FrontendNavigationErrorPolicy.fromJson(Object? raw) {
    if (raw == null) return FrontendNavigationErrorPolicy.empty;
    if (raw is! Map) {
      throw const FormatException(
        'FrontendNavigationErrorPolicy doit être un objet JSON.',
      );
    }
    return FrontendNavigationErrorPolicy(
      notFoundRouteId: (raw['notFoundRouteId'] as String?)?.trim() ?? '',
      forbiddenRouteId: (raw['forbiddenRouteId'] as String?)?.trim() ?? '',
      unauthorizedRedirectRouteId:
          (raw['unauthorizedRedirectRouteId'] as String?)?.trim() ?? '',
      errorFallbackMessage:
          (raw['errorFallbackMessage'] as String?)?.trim() ?? '',
      allowRetryAction: raw['allowRetryAction'] is bool
          ? raw['allowRetryAction'] as bool
          : true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendNavigationErrorPolicy &&
          other.notFoundRouteId == notFoundRouteId &&
          other.forbiddenRouteId == forbiddenRouteId &&
          other.unauthorizedRedirectRouteId == unauthorizedRedirectRouteId &&
          other.errorFallbackMessage == errorFallbackMessage &&
          other.allowRetryAction == allowRetryAction;

  @override
  int get hashCode => Object.hash(
    notFoundRouteId,
    forbiddenRouteId,
    unauthorizedRedirectRouteId,
    errorFallbackMessage,
    allowRetryAction,
  );
}

/// Agrégat immuable de conception de la navigation Frontend d'un domaine :
/// shells/layouts, routes typées, guards ordonnés, deep links et politiques d'erreur.
@immutable
class FrontendNavigationSpec {
  /// Construit une spécification de navigation Frontend immuable.
  FrontendNavigationSpec({
    List<FrontendShellSpec> shells = const <FrontendShellSpec>[],
    List<FrontendRouteSpec> routes = const <FrontendRouteSpec>[],
    List<FrontendRouteGuardSpec> guards = const <FrontendRouteGuardSpec>[],
    List<FrontendDeepLinkSpec> deepLinks = const <FrontendDeepLinkSpec>[],
    this.errorPolicy = FrontendNavigationErrorPolicy.empty,
  }) : shells = List<FrontendShellSpec>.unmodifiable(shells),
       routes = List<FrontendRouteSpec>.unmodifiable(routes),
       guards = List<FrontendRouteGuardSpec>.unmodifiable(guards),
       deepLinks = List<FrontendDeepLinkSpec>.unmodifiable(deepLinks);

  /// Spécification de navigation vide par défaut.
  static final FrontendNavigationSpec empty = FrontendNavigationSpec();

  /// Shells et layouts applicatifs partagés.
  final List<FrontendShellSpec> shells;

  /// Arborescence ordonnée des routes typées.
  final List<FrontendRouteSpec> routes;

  /// Catalogue des guards de sécurité, RBAC, feature flags et sortie d'écran.
  final List<FrontendRouteGuardSpec> guards;

  /// Déclarations de deep links externes pointant vers des routes internes.
  final List<FrontendDeepLinkSpec> deepLinks;

  /// Politique globale des erreurs 404 / 403 / 401 / 500.
  final FrontendNavigationErrorPolicy errorPolicy;

  /// Indique si au moins un élément de navigation est configuré.
  bool get hasContent =>
      shells.isNotEmpty ||
      routes.isNotEmpty ||
      guards.isNotEmpty ||
      deepLinks.isNotEmpty ||
      errorPolicy.hasContent;

  /// Recherche un shell par [id], ou retourne `null`.
  FrontendShellSpec? shellById(String? id) {
    final target = id?.trim();
    if (target == null || target.isEmpty) return null;
    for (final shell in shells) {
      if (shell.id == target) return shell;
    }
    return null;
  }

  /// Recherche une route par [id], ou retourne `null`.
  FrontendRouteSpec? routeById(String? id) {
    final target = id?.trim();
    if (target == null || target.isEmpty) return null;
    for (final route in routes) {
      if (route.id == target) return route;
    }
    return null;
  }

  /// Recherche un guard par [id], ou retourne `null`.
  FrontendRouteGuardSpec? guardById(String? id) {
    final target = id?.trim();
    if (target == null || target.isEmpty) return null;
    for (final guard in guards) {
      if (guard.id == target) return guard;
    }
    return null;
  }

  /// Retourne les shells applicables à [applicationId] (incluant les shells partagés).
  List<FrontendShellSpec> shellsForApplication(String? applicationId) =>
      List<FrontendShellSpec>.unmodifiable(
        shells.where((s) => s.matchesApplication(applicationId)),
      );

  /// Retourne les routes applicables à [applicationId] (incluant les routes partagées).
  List<FrontendRouteSpec> routesForApplication(String? applicationId) =>
      List<FrontendRouteSpec>.unmodifiable(
        routes.where((r) => r.matchesApplication(applicationId)),
      );

  /// Retourne les guards applicables à [applicationId], triés par [FrontendRouteGuardSpec.priority].
  List<FrontendRouteGuardSpec> guardsForApplication(String? applicationId) {
    final filtered = guards
        .where((g) => g.matchesApplication(applicationId))
        .toList(growable: false)
      ..sort((a, b) {
        final cmp = a.priority.compareTo(b.priority);
        return cmp != 0 ? cmp : a.technicalName.compareTo(b.technicalName);
      });
    return List<FrontendRouteGuardSpec>.unmodifiable(filtered);
  }

  /// Retourne les deep links applicables à [applicationId] (incluant les deep links partagés).
  List<FrontendDeepLinkSpec> deepLinksForApplication(String? applicationId) =>
      List<FrontendDeepLinkSpec>.unmodifiable(
        deepLinks.where((d) => d.matchesApplication(applicationId)),
      );

  /// Vérifie l'intégrité et l'unicité de tous les éléments de navigation.
  void validate() {
    final shellIds = <String>{};
    final shellTechByScope = <String>{};
    for (final shell in shells) {
      shell.validate();
      if (!shellIds.add(shell.id)) {
        throw FormatException('Identifiant de shell dupliqué : ${shell.id}');
      }
      final scopeKey =
          '${shell.applicationId ?? '*'}::${shell.technicalName.toLowerCase()}';
      if (!shellTechByScope.add(scopeKey)) {
        throw FormatException(
          'Nom technique de shell dupliqué pour la portée '
          '${shell.applicationId ?? '*'} : ${shell.technicalName}',
        );
      }
    }

    final routeIds = <String>{};
    final routeTechByScope = <String>{};
    for (final route in routes) {
      route.validate();
      if (!routeIds.add(route.id)) {
        throw FormatException('Identifiant de route dupliqué : ${route.id}');
      }
      final scopeKey =
          '${route.applicationId ?? '*'}::${route.technicalName.toLowerCase()}';
      if (!routeTechByScope.add(scopeKey)) {
        throw FormatException(
          'Nom technique de route dupliqué pour la portée '
          '${route.applicationId ?? '*'} : ${route.technicalName}',
        );
      }
    }

    final guardIds = <String>{};
    final guardTechByScope = <String>{};
    for (final guard in guards) {
      guard.validate();
      if (!guardIds.add(guard.id)) {
        throw FormatException('Identifiant de guard dupliqué : ${guard.id}');
      }
      final scopeKey =
          '${guard.applicationId ?? '*'}::${guard.technicalName.toLowerCase()}';
      if (!guardTechByScope.add(scopeKey)) {
        throw FormatException(
          'Nom technique de guard dupliqué pour la portée '
          '${guard.applicationId ?? '*'} : ${guard.technicalName}',
        );
      }
    }

    final deepLinkIds = <String>{};
    for (final link in deepLinks) {
      link.validate();
      if (!deepLinkIds.add(link.id)) {
        throw FormatException(
          'Identifiant de deep link dupliqué : ${link.id}',
        );
      }
    }

    errorPolicy.validate();
  }

  /// Retourne une copie modifiée de la spécification de navigation.
  FrontendNavigationSpec copyWith({
    List<FrontendShellSpec>? shells,
    List<FrontendRouteSpec>? routes,
    List<FrontendRouteGuardSpec>? guards,
    List<FrontendDeepLinkSpec>? deepLinks,
    FrontendNavigationErrorPolicy? errorPolicy,
  }) => FrontendNavigationSpec(
    shells: shells ?? this.shells,
    routes: routes ?? this.routes,
    guards: guards ?? this.guards,
    deepLinks: deepLinks ?? this.deepLinks,
    errorPolicy: errorPolicy ?? this.errorPolicy,
  );

  /// Sérialise la spécification de navigation en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (shells.isNotEmpty) 'shells': [for (final s in shells) s.toJson()],
    if (routes.isNotEmpty) 'routes': [for (final r in routes) r.toJson()],
    if (guards.isNotEmpty) 'guards': [for (final g in guards) g.toJson()],
    if (deepLinks.isNotEmpty)
      'deepLinks': [for (final d in deepLinks) d.toJson()],
    if (errorPolicy.hasContent) 'errorPolicy': errorPolicy.toJson(),
  };

  /// Désérialise une spécification de navigation depuis JSON.
  factory FrontendNavigationSpec.fromJson(Object? raw) {
    if (raw == null) return FrontendNavigationSpec.empty;
    if (raw is! Map) {
      throw const FormatException(
        'FrontendNavigationSpec doit être un objet JSON.',
      );
    }
    final spec = FrontendNavigationSpec(
      shells: <FrontendShellSpec>[
        if (raw['shells'] is List)
          for (final item in raw['shells'] as List)
            FrontendShellSpec.fromJson(item),
      ],
      routes: <FrontendRouteSpec>[
        if (raw['routes'] is List)
          for (final item in raw['routes'] as List)
            FrontendRouteSpec.fromJson(item),
      ],
      guards: <FrontendRouteGuardSpec>[
        if (raw['guards'] is List)
          for (final item in raw['guards'] as List)
            FrontendRouteGuardSpec.fromJson(item),
      ],
      deepLinks: <FrontendDeepLinkSpec>[
        if (raw['deepLinks'] is List)
          for (final item in raw['deepLinks'] as List)
            FrontendDeepLinkSpec.fromJson(item),
      ],
      errorPolicy: raw['errorPolicy'] == null
          ? FrontendNavigationErrorPolicy.empty
          : FrontendNavigationErrorPolicy.fromJson(raw['errorPolicy']),
    );
    spec.validate();
    return spec;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is FrontendNavigationSpec &&
          listEquals(other.shells, shells) &&
          listEquals(other.routes, routes) &&
          listEquals(other.guards, guards) &&
          listEquals(other.deepLinks, deepLinks) &&
          other.errorPolicy == errorPolicy;

  @override
  int get hashCode => Object.hash(
    Object.hashAll(shells),
    Object.hashAll(routes),
    Object.hashAll(guards),
    Object.hashAll(deepLinks),
    errorPolicy,
  );
}

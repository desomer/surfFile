/// Importe un audit **Reverse Design Front** dans la conception Frontend d'un
/// domaine, sans jamais remplacer une valeur existante
/// ([ReverseDesignFrontImporter]).
library;

import 'package:flutter/foundation.dart';

import '../models/domain_catalog.dart';
import '../models/frontend_design_spec.dart';
import '../models/frontend_screen_api_call_spec.dart';
import '../models/reverse_design_front_bundle.dart';
import 'frontend_api_call_resolver.dart';
import 'reverse_import_history_store.dart';
import 'spec_storage_slug.dart';

/// Volet d'un audit Front, importable séparément.
enum ReverseFrontSection {
  /// Écrans, zones et états.
  screens('Écrans & zones'),

  /// Champs de formulaire des écrans importés ou existants.
  forms('Formulaires'),

  /// Appels API des écrans importés ou existants.
  apiCalls('Appels API'),

  /// Shells, routes et guards.
  navigation('Navigation & guards');

  const ReverseFrontSection(this.label);

  /// Libellé français.
  final String label;

  /// Lit une liste de volets ; `null` ou vide désigne tous les volets.
  static Set<ReverseFrontSection> parse(Object? raw) {
    if (raw is! List || raw.isEmpty) return values.toSet();
    return <ReverseFrontSection>{
      for (final item in raw)
        values.where((s) => s.name == item).firstOrNull ??
            (throw FormatException(
              'Volet inconnu : « $item ». '
              'Valeurs possibles : ${values.map((s) => s.name).join(', ')}.',
            )),
    };
  }
}

/// Valeur du Design conservée alors que l'audit en propose une autre.
@immutable
class ReverseFrontKeptDifference {
  /// Crée un écart conservé.
  const ReverseFrontKeptDifference({
    required this.element,
    required this.field,
    required this.kept,
    required this.audited,
  });

  /// Élément concerné (`Écran OrdersPage`).
  final String element;

  /// Champ concerné.
  final String field;

  /// Valeur conservée.
  final String kept;

  /// Valeur relevée dans le code.
  final String audited;

  /// Texte complet.
  String format() => '$element — $field : « $kept » conservé, code « $audited »';

  /// Sérialise l'écart en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'element': element,
    'field': field,
    'kept': kept,
    'audited': audited,
  };
}

/// Résultat (ou aperçu) d'un import Front.
@immutable
class ReverseDesignFrontImportResult {
  /// Crée un résultat immuable.
  ReverseDesignFrontImportResult({
    required this.catalog,
    required this.domainId,
    required this.application,
    required this.applicationCreated,
    required this.added,
    required this.completed,
    required this.linkedCalls,
    required List<String> pendingCalls,
    required List<ReverseFrontKeptDifference> keptDifferences,
  }) : pendingCalls = List.unmodifiable(pendingCalls),
       keptDifferences = List.unmodifiable(keptDifferences);

  /// Catalogue mis à jour.
  final DomainCatalog catalog;

  /// Domaine enrichi.
  final String domainId;

  /// Applicatif Front porteur.
  final Microservice application;

  /// Vrai si [application] a été créé par l'import.
  final bool applicationCreated;

  /// Nombre d'écrans, routes, shells et guards ajoutés.
  final int added;

  /// Nombre d'éléments existants complétés.
  final int completed;

  /// Nombre d'appels API de l'audit reliés à un point d'entrée du domaine.
  final int linkedCalls;

  /// Appels API sans point d'entrée connu, à relier en important le BFF.
  final List<String> pendingCalls;

  /// Écarts laissés à la décision de l'utilisateur.
  final List<ReverseFrontKeptDifference> keptDifferences;

  /// Bilan en une ligne.
  String get summary =>
      '$added élément(s) ajouté(s), $completed complété(s), '
      '$linkedCalls appel(s) API relié(s), ${pendingCalls.length} en attente';

  /// Sérialise le bilan en JSON, limité à [maxItems] éléments par liste.
  Map<String, Object?> toJson({int maxItems = 100}) => <String, Object?>{
    'domainId': domainId,
    'applicationId': application.id,
    'applicationName': application.name,
    'applicationCreated': applicationCreated,
    'summary': summary,
    'added': added,
    'completed': completed,
    'linkedApiCalls': linkedCalls,
    'pendingApiCallsCount': pendingCalls.length,
    'pendingApiCalls': pendingCalls.take(maxItems).toList(),
    'keptDifferencesCount': keptDifferences.length,
    'keptDifferences': [
      for (final d in keptDifferences.take(maxItems)) d.toJson(),
    ],
  };
}

/// Fusionne un audit Front dans un domaine : ajoute ce qui manque, complète
/// les champs vides et signale les écarts.
abstract final class ReverseDesignFrontImporter {
  /// Fusionne [bundle] dans le domaine [domainId] de [catalog].
  ///
  /// Sans [applicationId], l'applicatif Front est retrouvé par son code, ou
  /// créé. [sections] limite l'import à certains volets. Lève une
  /// [FormatException] si l'audit contient des erreurs.
  static ReverseDesignFrontImportResult merge({
    required DomainCatalog catalog,
    required ReverseDesignFrontBundle bundle,
    required String domainId,
    String? applicationId,
    Set<ReverseFrontSection>? sections,
  }) {
    final selected = sections ?? ReverseFrontSection.values.toSet();
    if (bundle.errors.isNotEmpty) {
      throw FormatException(
        'Audit invalide : ${bundle.errors.length} erreur(s) à corriger. '
        '${bundle.errors.first.format()}',
      );
    }
    final domain = catalog.domains.where((d) => d.id == domainId).firstOrNull;
    if (domain == null) {
      throw FormatException('Domaine introuvable : $domainId');
    }
    final (application, created) = _resolveApplication(
      catalog,
      bundle.application,
      domainId,
      applicationId,
    );
    final merger = _FrontMerger(
      domain.frontendDesign ?? FrontendDesignSpec.empty,
      application.id,
      selected,
    );
    final design = merger.merge(bundle)..validate();
    final nextDomain = domain.copyWith(frontendDesign: design);
    final nextCatalog = catalog.copyWith(
      domains: [
        for (final d in catalog.domains) d.id == domainId ? nextDomain : d,
      ],
      microservices: [
        ...catalog.microservices,
        if (created) application,
      ],
      updatedAt: DateTime.now().toUtc(),
    );

    var linked = 0;
    final pending = <String>{};
    final withCalls = selected.contains(ReverseFrontSection.apiCalls);
    for (final screen in withCalls ? bundle.screens : const []) {
      for (final call in screen.spec.apiCalls) {
        final match = FrontendApiCallResolver.resolve(
          nextDomain,
          call,
          catalog: nextCatalog,
        );
        if (match == null) {
          pending.add('${call.signature} (${screen.spec.technicalName})');
        } else {
          linked++;
        }
      }
    }
    return ReverseDesignFrontImportResult(
      catalog: nextCatalog,
      domainId: domainId,
      application: application,
      applicationCreated: created,
      added: merger.added,
      completed: merger.completed,
      linkedCalls: linked,
      pendingCalls: pending.toList(),
      keptDifferences: merger.differences,
    );
  }

  /// Ajoute à [catalog] un domaine nommé [name] et retourne son identifiant.
  static (DomainCatalog, String) addDomain(
    DomainCatalog catalog, {
    required String name,
    String code = '',
  }) {
    if (name.trim().isEmpty) {
      throw const FormatException('Le nom du nouveau domaine est obligatoire.');
    }
    final domainCode = SpecStorageSlug.slugify(
      code.trim().isEmpty ? name : code,
      fallback: 'front',
    );
    if (catalog.domains.any((d) => d.domainCode == domainCode)) {
      throw FormatException('Le code de domaine « $domainCode » existe déjà.');
    }
    final id = _uniqueId('dom_${domainCode.replaceAll('-', '_')}', {
      for (final d in catalog.domains) d.id,
    });
    return (
      catalog.copyWith(
        domains: [
          ...catalog.domains,
          FunctionalDomain(id: id, domainCode: domainCode, name: name.trim()),
        ],
      ),
      id,
    );
  }

  /// Entrée d'historique permettant de rejouer l'import, ou `null` si l'audit
  /// ne vient pas du disque.
  static SavedReverseImportEntry? historyEntry(
    ReverseDesignFrontBundle bundle,
    ReverseDesignFrontImportResult result, {
    Set<ReverseFrontSection>? sections,
  }) => SavedReverseImportEntry.tryBuildFromDisk(
    kind: ReverseImportKind.reverseDesignFront,
    sourceLocation: bundle.sourceLocation,
    label: result.application.name,
    domainId: result.domainId,
    domainName: result.catalog.domains
        .where((d) => d.id == result.domainId)
        .firstOrNull
        ?.name,
    serviceId: result.application.id,
    lastOptions: <String, Object?>{
      'targetDomainId': result.domainId,
      'targetApplicationId': result.application.id,
      'sections': [
        for (final s in sections ?? ReverseFrontSection.values.toSet()) s.name,
      ],
    },
  );

  static (Microservice, bool) _resolveApplication(
    DomainCatalog catalog,
    ReverseFrontApplication audited,
    String domainId,
    String? applicationId,
  ) {
    if (applicationId != null && applicationId.trim().isNotEmpty) {
      final service = catalog.serviceById(applicationId);
      if (service == null ||
          service.domainId != domainId ||
          !service.kind.isFrontend) {
        throw FormatException(
          'Applicatif Front introuvable dans ce domaine : $applicationId',
        );
      }
      return (service, false);
    }
    final code = SpecStorageSlug.slugify(
      audited.serviceCode.isEmpty ? audited.name : audited.serviceCode,
      fallback: 'front',
    );
    final existing = catalog.microservices
        .where((s) => s.domainId == domainId && s.serviceCode == code)
        .firstOrNull;
    if (existing != null) {
      if (existing.kind.isFrontend) return (existing, false);
      throw FormatException(
        'Le code « $code » désigne déjà « ${existing.name} », qui n’est pas un '
        'front : change « application.serviceCode » ou choisis l’applicatif.',
      );
    }
    final usedIds = {for (final s in catalog.microservices) s.id};
    return (
      Microservice(
        id: _uniqueId('svc_${code.replaceAll('-', '_')}', usedIds),
        domainId: domainId,
        serviceCode: code,
        name: audited.name,
        kind: audited.kind,
        description: [
          audited.description,
          if (audited.framework.isNotEmpty) 'Technologie : ${audited.framework}.',
        ].where((t) => t.isNotEmpty).join(' '),
      ),
      true,
    );
  }

  static String _uniqueId(String base, Set<String> used) {
    var id = base;
    for (var i = 2; !used.add(id); i++) {
      id = '${base}_$i';
    }
    return id;
  }
}

class _FrontMerger {
  _FrontMerger(this.current, this.applicationId, this.sections);

  final FrontendDesignSpec current;
  final String applicationId;
  final Set<ReverseFrontSection> sections;
  final List<ReverseFrontKeptDifference> differences =
      <ReverseFrontKeptDifference>[];
  int added = 0;
  int completed = 0;

  /// Écrans, routes, shells et guards : nom technique audité → identifiant.
  final Map<String, String> _screenIds = <String, String>{};
  final Map<String, String> _shellIds = <String, String>{};
  final Map<String, String> _routeIds = <String, String>{};
  final Map<String, String> _guardIds = <String, String>{};

  FrontendDesignSpec merge(ReverseDesignFrontBundle bundle) {
    final nav = current.navigation;
    // Les identifiants sont fixés d'abord : les éléments se citent entre eux.
    final screens = _match(
      bundle.screens,
      current.screens,
      'fe_scr',
      _screenIds,
      id: (s) => s.id,
      name: (s) => s.technicalName,
      app: (s) => s.applicationId,
      alternateKey: (s) => s.routePath,
    );
    final shells = _match(
      bundle.shells,
      nav.shells,
      'shell',
      _shellIds,
      id: (s) => s.id,
      name: (s) => s.technicalName,
      app: (s) => s.applicationId,
    );
    final guards = _match(
      bundle.guards,
      nav.guards,
      'guard',
      _guardIds,
      id: (g) => g.id,
      name: (g) => g.technicalName,
      app: (g) => g.applicationId,
    );
    final routes = _match(
      bundle.routes,
      nav.routes,
      'route',
      _routeIds,
      id: (r) => r.id,
      name: (r) => r.technicalName,
      app: (r) => r.applicationId,
      alternateKey: (r) => r.path.replaceAll(RegExp(r':\w+'), ':'),
    );
    if (!_has(ReverseFrontSection.screens)) {
      // Seuls les écrans déjà présents peuvent être complétés ou cités.
      screens.removeWhere((entry) {
        if (entry.$2 != null) return false;
        _screenIds.remove(entry.$1.technicalName);
        return true;
      });
    }
    final nextScreens = _apply(
      current.screens,
      screens,
      (s) => s.id,
      _screen,
    );
    if (!_has(ReverseFrontSection.navigation)) {
      return current.copyWith(screens: nextScreens);
    }
    return current.copyWith(
      screens: nextScreens,
      navigation: nav.copyWith(
        shells: _apply(nav.shells, shells, (s) => s.id, _shell),
        guards: _apply(nav.guards, guards, (g) => g.id, _guard),
        routes: _apply(nav.routes, routes, (r) => r.id, _route),
      ),
    );
  }

  bool _has(ReverseFrontSection section) => sections.contains(section);

  /// Associe chaque élément audité à l'existant de même portée : par nom
  /// technique, puis par [alternateKey] (route) si elle est sans ambiguïté.
  List<(T audited, T? existing)> _match<T>(
    List<ReverseFrontItem<T>> audited,
    List<T> existing,
    String idPrefix,
    Map<String, String> ids, {
    required String Function(T) id,
    required String Function(T) name,
    required String? Function(T) app,
    String Function(T)? alternateKey,
  }) {
    // Un élément propre à l'applicatif prime sur un élément partagé.
    final candidates = <T>[
      for (final e in existing)
        if (app(e) == applicationId) e,
      for (final e in existing)
        if (app(e) == null) e,
    ];
    final usedIds = <String>{for (final e in existing) id(e)};
    final taken = <String>{};
    final found = <int, T>{};
    for (final (i, item) in audited.indexed) {
      final target = name(item.spec).toLowerCase();
      final hit = candidates
          .where(
            (e) =>
                name(e).toLowerCase() == target && !taken.contains(id(e)),
          )
          .firstOrNull;
      if (hit != null) {
        found[i] = hit;
        taken.add(id(hit));
      }
    }
    if (alternateKey != null) {
      for (final (i, item) in audited.indexed) {
        final key = alternateKey(item.spec);
        if (found.containsKey(i) || key.isEmpty) continue;
        final hits = [
          for (final e in candidates)
            if (!taken.contains(id(e)) && alternateKey(e) == key) e,
        ];
        if (hits.length != 1) continue;
        found[i] = hits.single;
        taken.add(id(hits.single));
      }
    }
    return <(T, T?)>[
      for (final (i, item) in audited.indexed)
        () {
          final match = found[i];
          final technicalName = name(item.spec);
          ids[technicalName] = match != null
              ? id(match)
              : ReverseDesignFrontImporter._uniqueId(
                  '${idPrefix}_${SpecStorageSlug.slugify(technicalName, separator: '_')}',
                  usedIds,
                );
          return (item.spec, match);
        }(),
    ];
  }

  List<T> _apply<T>(
    List<T> existing,
    List<(T, T?)> matches,
    String Function(T) id,
    T Function(T audited, T? existing) build,
  ) {
    final replaced = <String, T>{};
    final created = <T>[];
    for (final (audited, match) in matches) {
      final next = build(audited, match);
      if (match == null) {
        created.add(next);
        added++;
      } else if (next != match) {
        replaced[id(match)] = next;
        completed++;
      }
    }
    return <T>[for (final e in existing) replaced[id(e)] ?? e, ...created];
  }

  /// Garde [kept] s'il est renseigné et signale l'écart avec [audited].
  String _keep(String element, String field, String kept, String audited) {
    if (kept.trim().isEmpty) return audited;
    if (audited.trim().isNotEmpty && audited.trim() != kept.trim()) {
      _differ(element, field, kept, audited);
    }
    return kept;
  }

  void _differ(String element, String field, String kept, String audited) =>
      differences.add(
        ReverseFrontKeptDifference(
          element: element,
          field: field,
          kept: kept,
          audited: audited,
        ),
      );

  static String _yesNo(bool value) => value ? 'oui' : 'non';

  FrontendScreenDesignSpec _screen(
    FrontendScreenDesignSpec audited,
    FrontendScreenDesignSpec? existing,
  ) {
    if (existing == null) {
      return audited.copyWith(
        id: _screenIds[audited.technicalName],
        applicationId: applicationId,
        formFields: _has(ReverseFrontSection.forms) ? null : const [],
        apiCalls: _has(ReverseFrontSection.apiCalls) ? null : const [],
      );
    }
    final element = 'Écran ${existing.technicalName}';
    final completed = existing.copyWith(
      formFields: _has(ReverseFrontSection.forms)
          ? _fields(element, existing.formFields, audited.formFields)
          : null,
      apiCalls: _has(ReverseFrontSection.apiCalls)
          ? _calls(element, existing.apiCalls, audited.apiCalls)
          : null,
    );
    if (!_has(ReverseFrontSection.screens)) return completed;
    if (existing.pattern != audited.pattern &&
        audited.pattern.name != 'custom') {
      _differ(
        element,
        'pattern',
        existing.pattern.label,
        audited.pattern.label,
      );
    }
    return completed.copyWith(
      name: _keep(element, 'nom', existing.name, audited.name),
      routePath: _keep(
        element,
        'route',
        existing.routePath,
        audited.routePath,
      ),
      loadingState: _keep(
        element,
        'état chargement',
        existing.loadingState,
        audited.loadingState,
      ),
      emptyState: _keep(
        element,
        'état vide',
        existing.emptyState,
        audited.emptyState,
      ),
      errorState: _keep(
        element,
        'état erreur',
        existing.errorState,
        audited.errorState,
      ),
      responsiveNotes: _keep(
        element,
        'responsive',
        existing.responsiveNotes,
        audited.responsiveNotes,
      ),
      slots: _slots(element, existing.slots, audited.slots),
    );
  }

  List<FrontendScreenSlotSpec> _slots(
    String element,
    List<FrontendScreenSlotSpec> existing,
    List<FrontendScreenSlotSpec> audited,
  ) {
    final result = [...existing];
    final usedIds = {for (final s in existing) s.id};
    for (final slot in audited) {
      final index = existing.indexWhere(
        (s) =>
            s.title.trim().toLowerCase() == slot.title.trim().toLowerCase(),
      );
      if (index < 0) {
        result.add(
          slot.copyWith(
            id: ReverseDesignFrontImporter._uniqueId(slot.id, usedIds),
          ),
        );
        continue;
      }
      final kept = result[index];
      final name = '$element, zone « ${kept.title} »';
      result[index] = kept.copyWith(
        boundContractName: _keep(
          name,
          'contrat',
          kept.boundContractName,
          slot.boundContractName,
        ),
        testKey: _keep(name, 'clé de test', kept.testKey, slot.testKey),
        notes: kept.notes.isEmpty ? slot.notes : kept.notes,
      );
    }
    return result;
  }

  List<FrontendFormFieldSpec> _fields(
    String element,
    List<FrontendFormFieldSpec> existing,
    List<FrontendFormFieldSpec> audited,
  ) {
    final result = [...existing];
    for (final field in audited) {
      final index = result.indexWhere((f) => f.name == field.name);
      if (index < 0) {
        result.add(field);
        continue;
      }
      final kept = result[index];
      final name = '$element, champ « ${kept.name} »';
      if (kept.required != field.required) {
        _differ(
          name,
          'obligatoire',
          _yesNo(kept.required),
          _yesNo(field.required),
        );
      }
      result[index] = kept.copyWith(
        controlType: _keep(
          name,
          'contrôle',
          kept.controlType,
          field.controlType,
        ),
        validationRule: _keep(
          name,
          'validation',
          kept.validationRule,
          field.validationRule,
        ),
      );
    }
    return result;
  }

  List<FrontendScreenApiCallSpec> _calls(
    String element,
    List<FrontendScreenApiCallSpec> existing,
    List<FrontendScreenApiCallSpec> audited,
  ) {
    final result = [...existing];
    for (final call in audited) {
      final index = result.indexWhere((c) => c.matchKey == call.matchKey);
      if (index < 0) {
        result.add(call);
        continue;
      }
      final kept = result[index];
      result[index] = kept.copyWith(
        purpose: kept.purpose.isEmpty ? call.purpose : kept.purpose,
        boundContractName: _keep(
          '$element, appel ${kept.signature}',
          'contrat',
          kept.boundContractName,
          call.boundContractName,
        ),
        // L'emplacement suit le code : ce n'est pas une décision de Design.
        sourceRef: call.sourceRef.isEmpty ? kept.sourceRef : call.sourceRef,
      );
    }
    final keys = {for (final c in audited) c.matchKey};
    for (final call in existing) {
      if (!keys.contains(call.matchKey)) {
        _differ(element, 'appel API', call.signature, 'absent');
      }
    }
    return result;
  }

  FrontendShellSpec _shell(
    FrontendShellSpec audited,
    FrontendShellSpec? existing,
  ) {
    final home = _routeIds[audited.homeRouteId] ?? '';
    final postLogin = _routeIds[audited.postLoginRouteId] ?? '';
    if (existing == null) {
      return audited.copyWith(
        id: _shellIds[audited.technicalName],
        applicationId: applicationId,
        homeRouteId: home,
        postLoginRouteId: postLogin,
        linkedComponentIds: const <String>[],
      );
    }
    return existing.copyWith(
      homeRouteId: existing.homeRouteId.isEmpty ? home : existing.homeRouteId,
      postLoginRouteId: existing.postLoginRouteId.isEmpty
          ? postLogin
          : existing.postLoginRouteId,
      notes: existing.notes.isEmpty ? audited.notes : existing.notes,
    );
  }

  FrontendRouteGuardSpec _guard(
    FrontendRouteGuardSpec audited,
    FrontendRouteGuardSpec? existing,
  ) {
    final redirect = _routeIds[audited.redirectRouteId] ?? '';
    if (existing == null) {
      return audited.copyWith(
        id: _guardIds[audited.technicalName],
        applicationId: applicationId,
        redirectRouteId: redirect,
      );
    }
    final element = 'Guard ${existing.technicalName}';
    if (existing.kind != audited.kind) {
      _differ(element, 'type', existing.kind.label, audited.kind.label);
    }
    return existing.copyWith(
      reactiveStateSource: _keep(
        element,
        'source d’état',
        existing.reactiveStateSource,
        audited.reactiveStateSource,
      ),
      requiredRolesOrPermissions: existing.requiredRolesOrPermissions.isEmpty
          ? audited.requiredRolesOrPermissions
          : existing.requiredRolesOrPermissions,
      redirectRouteId: existing.redirectRouteId.isEmpty
          ? redirect
          : existing.redirectRouteId,
      description: existing.description.isEmpty
          ? audited.description
          : existing.description,
    );
  }

  FrontendRouteSpec _route(
    FrontendRouteSpec audited,
    FrontendRouteSpec? existing,
  ) {
    final screen = _screenIds[audited.linkedScreenId];
    final shell = _shellIds[audited.shellId];
    final parent = _routeIds[audited.parentRouteId] ?? '';
    final guards = [for (final g in audited.guardIds) ?_guardIds[g]];
    if (existing == null) {
      return audited.copyWith(
        id: _routeIds[audited.technicalName],
        applicationId: applicationId,
        // Une cible non importée ne laisse pas de lien orphelin.
        linkedScreenId: screen,
        clearLinkedScreenId: screen == null,
        shellId: shell,
        clearShellId: shell == null,
        parentRouteId: parent,
        guardIds: guards,
      );
    }
    final element = 'Route ${existing.technicalName}';
    if (existing.isPublic != audited.isPublic) {
      _differ(
        element,
        'publique',
        _yesNo(existing.isPublic),
        _yesNo(audited.isPublic),
      );
    }
    final keptGuards = existing.guardIds.toSet();
    if (keptGuards.isNotEmpty && !setEquals(keptGuards, guards.toSet())) {
      _differ(
        element,
        'guards',
        _guardNames(existing.guardIds),
        audited.guardIds.isEmpty ? 'aucun' : audited.guardIds.join(', '),
      );
    }
    final params = {
      for (final p in existing.params) '${p.location.name}:${p.name}',
    };
    return existing.copyWith(
      path: _keep(element, 'chemin', existing.path, audited.path),
      routeName: _keep(
        element,
        'nom de route',
        existing.routeName,
        audited.routeName,
      ),
      linkedScreenId: existing.linkedScreenId ?? screen,
      shellId: existing.shellId ?? shell,
      parentRouteId: existing.parentRouteId.isEmpty
          ? parent
          : existing.parentRouteId,
      guardIds: existing.guardIds.isEmpty ? guards : existing.guardIds,
      params: [
        ...existing.params,
        // Un chemin conservé garde ses propres paramètres.
        for (final p in audited.params)
          if (!params.contains('${p.location.name}:${p.name}') &&
              (p.location == FrontendRouteParamLocation.query ||
                  existing.path == audited.path))
            p,
      ],
    );
  }

  String _guardNames(List<String> ids) => ids
      .map((id) => current.navigation.guardById(id)?.technicalName ?? id)
      .join(', ');
}

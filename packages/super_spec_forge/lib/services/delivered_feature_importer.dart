/// Reprise, dans un projet d'évolution, de ce que les features livrées savent des
/// objets d'un domaine ([DeliveredFeatureImporter]) : exigences, acteurs, lexique,
/// parcours, écrans et scénarios de test.
///
/// Un domaine ne stocke que ses contrats et leurs règles. Ses jalons de clôture
/// désignent la feature d'origine, dont le constat dit ce qui a été livré.
library;

import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/event_storming_spec.dart';
import '../models/example_mapping_spec.dart';
import '../models/feature_closure.dart';
import '../models/implementation_state.dart';
import '../models/qa/bdd_step_catalog_entry.dart';
import '../models/qa/gherkin_feature_spec.dart';
import '../models/qa/qa_fixture_spec.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/spec_lexicon.dart';
import '../models/spec_vision.dart';
import '../models/ux/ux_document_spec.dart';
import '../models/ux/ux_journey_spec.dart';
import '../models/ux/ux_navigation_spec.dart';
import '../models/ux/ux_screen_spec.dart';
import '../models/ux/ux_shell_spec.dart';
import 'feature_closure_engine.dart';

/// Désigne une feature d'un projet du workspace.
typedef DeliveredFeatureKey = ({String projectId, String featureId});

/// Feature qui a livré des objets d'un domaine, d'après ses jalons.
@immutable
class DeliveredFeatureRef {
  /// Crée une référence.
  DeliveredFeatureRef({
    required this.key,
    required this.projectName,
    required this.featureLabel,
    required this.deliveredAt,
    required List<String> objectNames,
  }) : objectNames = List<String>.unmodifiable(objectNames);

  /// Projet et feature.
  final DeliveredFeatureKey key;

  /// Nom du projet à la livraison.
  final String projectName;

  /// Code et nom de la feature.
  final String featureLabel;

  /// Date de la dernière livraison.
  final DateTime deliveredAt;

  /// Objets choisis qu'elle a livrés.
  final List<String> objectNames;
}

/// Volume du contenu repris, pour l'annoncer avant la création.
@immutable
class DeliveredContentCounts {
  /// Compte ce que contient la feature active de [project].
  DeliveredContentCounts.of(SpecForgeProject project)
    : requirements =
          project.cahierDesCharges.functionalRequirements.length +
          project.cahierDesCharges.nonFunctionalRequirements.length,
      journeys =
          project.cahierDesCharges.useCases.length +
          project.uxSpec.journeys.length,
      screens =
          project.uxSpec.screens.length + project.uxSpec.documents.length,
      tests =
          project.qaSpec.features.fold(0, (n, f) => n + f.scenarios.length) +
          project.qaSpec.tddSuites.fold(0, (n, s) => n + s.cases.length),
      vocabulary =
          project.lexicon.terms.length + project.vision.personas.length;

  const DeliveredContentCounts._(
    this.requirements,
    this.journeys,
    this.screens,
    this.tests,
    this.vocabulary,
  );

  /// Ce que ce contenu ajoute à [other].
  DeliveredContentCounts operator -(DeliveredContentCounts other) =>
      DeliveredContentCounts._(
        requirements - other.requirements,
        journeys - other.journeys,
        screens - other.screens,
        tests - other.tests,
        vocabulary - other.vocabulary,
      );

  /// Exigences fonctionnelles et non fonctionnelles.
  final int requirements;

  /// Cas d'usage et parcours.
  final int journeys;

  /// Écrans et documents.
  final int screens;

  /// Scénarios et cas de test.
  final int tests;

  /// Termes du lexique et acteurs.
  final int vocabulary;

  /// Vrai si rien n'est repris.
  bool get isEmpty =>
      requirements + journeys + screens + tests + vocabulary == 0;
}

/// Trouve les features livrées et en reprend le contenu utile.
abstract final class DeliveredFeatureImporter {
  /// Features qui ont livré un contrat de [entryIdsByDomain], la plus récente
  /// en premier.
  static List<DeliveredFeatureRef> refsOf(
    DomainCatalog catalog,
    Map<String, Set<String>> entryIdsByDomain,
  ) {
    final refs = <DeliveredFeatureKey, DeliveredFeatureRef>{};
    for (final domain in catalog.domains) {
      final entryIds = entryIdsByDomain[domain.id];
      if (entryIds == null) continue;
      for (final delivered in FeatureClosureEngine.deliveredFeaturesOf(domain)) {
        final origin = delivered.origin;
        final names = {
          for (final snapshot in delivered.snapshots)
            for (final id in snapshot.origin!.deliveredEntryIds)
              if (entryIds.contains(id))
                domain.contracts?.entryById(id)?.name ?? id,
        };
        if (names.isEmpty || origin.featureId.isEmpty) continue;
        final key = (projectId: origin.projectId, featureId: origin.featureId);
        final known = refs[key];
        final at = delivered.latest.createdAt;
        refs[key] = DeliveredFeatureRef(
          key: key,
          projectName: origin.projectName,
          featureLabel: origin.featureLabel,
          deliveredAt: known != null && known.deliveredAt.isAfter(at)
              ? known.deliveredAt
              : at,
          objectNames: {...?known?.objectNames, ...names}.toList(),
        );
      }
    }
    return refs.values.toList()
      ..sort((a, b) => b.deliveredAt.compareTo(a.deliveredAt));
  }

  /// Feature livrée [featureId] de [project], ou `null` si elle n'existe plus ou
  /// a été rouverte : son constat ne fait alors plus foi.
  static SpecFeatureSpec? deliveredFeature(
    SpecForgeProject project,
    String featureId,
  ) {
    final feature = project.featureById(featureId);
    final closure = feature?.currentClosure;
    return closure != null && closure.outcome == FeatureClosureOutcome.delivered
        ? feature
        : null;
  }

  /// Ajoute à la feature active de [target] le contenu livré de [sources],
  /// données de la plus récente à la plus ancienne : à sujet égal, la première
  /// l'emporte.
  ///
  /// [objectIdsByOrigin] retrouve un objet renommé dans le domaine depuis sa
  /// livraison (`projet`, `objet de la spec` → objet de [target]).
  ///
  /// Ce que [target] contient déjà n'est ni modifié ni dupliqué. Avec
  /// [newObjectIds], seul ce qui concerne ces objets est repris : le reste y est
  /// déjà, ou en a été retiré.
  static SpecForgeProject apply({
    required SpecForgeProject target,
    required List<({SpecForgeProject project, String featureId})> sources,
    Map<(String, String), String> objectIdsByOrigin =
        const <(String, String), String>{},
    Set<String>? newObjectIds,
  }) {
    final output = _Output(target);
    for (final source in sources) {
      final feature = deliveredFeature(source.project, source.featureId);
      if (feature == null) continue;
      _FeatureImport(
        output,
        source.project,
        feature,
        objectIdsByOrigin,
        newObjectIds,
      ).run();
    }
    return output.build();
  }
}

/// Nature d'un élément repris. Chacune a ses identifiants et ses codes.
enum _Kind {
  persona,
  module,
  requirement,
  useCase,
  object,
  rule,
  journey,
  route,
  shell,
  screen,
  document,
  fixture,
  step,
  term,
  gherkin,
  scenario,
  suite,
  testCase,
  story,
  eventStorm,
}

/// Champs qui désignent un autre élément, et sa nature.
const Map<String, _Kind> _references = {
  'actorId': _Kind.persona,
  'actorIds': _Kind.persona,
  'personaId': _Kind.persona,
  'personaIds': _Kind.persona,
  'allowedPersonaIds': _Kind.persona,
  'moduleId': _Kind.module,
  'requirementIds': _Kind.requirement,
  'useCaseId': _Kind.useCase,
  'useCaseIds': _Kind.useCase,
  'businessObjectId': _Kind.object,
  'primaryObjectId': _Kind.object,
  'targetObjectId': _Kind.object,
  'targetObjectIds': _Kind.object,
  'linkedObjectId': _Kind.object,
  'businessRuleIds': _Kind.rule,
  'permissionRuleIds': _Kind.rule,
  'readOnlyRuleIds': _Kind.rule,
  'linkedRuleId': _Kind.rule,
  'journeyIds': _Kind.journey,
  'routeId': _Kind.route,
  'targetRouteId': _Kind.route,
  'parentRouteId': _Kind.route,
  'shellId': _Kind.shell,
  'screenIds': _Kind.screen,
  'fixtureId': _Kind.fixture,
  'fixtureIds': _Kind.fixture,
  'linkedFixtureId': _Kind.fixture,
  'stepCatalogId': _Kind.step,
  'consideredExistingStepIds': _Kind.step,
  'glossaryTermIds': _Kind.term,
};

/// Données saisies par l'utilisateur : leurs clés ne sont pas des références.
const Set<String> _verbatim = {
  'payload',
  'inputValues',
  'expectedOutcome',
  'dataTable',
  'rows',
};

String _norm(String value) => value.trim().toLowerCase();

typedef _Json = Map<String, Object?>;

/// Contenu accumulé, toutes features confondues.
class _Output {
  _Output(this.target) {
    void known(_Kind kind, String id, {String code = '', String subject = ''}) {
      ids[kind]!.add(id);
      if (code.trim().isNotEmpty) codes[kind]!.add(_norm(code));
      if (subject.trim().isNotEmpty) {
        subjects.putIfAbsent(
          (kind, _norm(subject)),
          () => (id: id, owner: this),
        );
      }
    }

    final cdc = target.cahierDesCharges;
    final ux = target.uxSpec;
    final qa = target.qaSpec;
    for (final r in target.businessRules) {
      known(_Kind.rule, r.id, code: r.code);
    }
    for (final p in target.vision.personas) {
      known(_Kind.persona, p.id, subject: p.name);
    }
    for (final m in cdc.modules) {
      known(_Kind.module, m.id, subject: m.name);
    }
    for (final r in cdc.functionalRequirements) {
      known(_Kind.requirement, r.id, code: r.code, subject: r.title);
    }
    for (final r in cdc.nonFunctionalRequirements) {
      known(_Kind.requirement, r.id, code: r.code, subject: r.title);
    }
    for (final u in cdc.useCases) {
      known(_Kind.useCase, u.id, subject: u.title);
    }
    for (final t in target.lexicon.terms) {
      known(_Kind.term, t.id, subject: t.term);
    }
    for (final j in ux.journeys) {
      known(_Kind.journey, j.id, code: j.code, subject: j.name);
    }
    for (final r in ux.navigation.routes) {
      known(
        _Kind.route,
        r.id,
        subject: r.pageType.isModal ? '' : r.path,
      );
    }
    for (final s in ux.navigation.shells) {
      known(_Kind.shell, s.id, subject: s.name);
    }
    for (final s in ux.screens) {
      known(_Kind.screen, s.id, code: s.code, subject: s.name);
    }
    for (final d in ux.documents) {
      known(_Kind.document, d.id, code: d.code, subject: d.name);
    }
    for (final s in qa.stepCatalog) {
      known(_Kind.step, s.id, subject: '${s.keyword.name} ${s.pattern}');
    }
    // Sans nom unique : un élément déjà repris se reconnaît à son identifiant
    // et à son titre.
    void titled(_Kind kind, String id, String code, String title) {
      known(kind, id, code: code);
      _titles.add((kind, id, _norm(title)));
    }

    for (final f in qa.fixtures) {
      titled(_Kind.fixture, f.id, f.code, f.name);
    }
    for (final f in qa.features) {
      known(_Kind.gherkin, f.id, code: f.code);
      for (final s in f.scenarios) {
        titled(_Kind.scenario, s.id, s.code, s.title);
      }
    }
    for (final s in qa.tddSuites) {
      known(_Kind.suite, s.id, code: s.code);
      for (final c in s.cases) {
        titled(_Kind.testCase, c.id, c.code, c.title);
      }
    }
    for (final s in target.exampleMappings) {
      titled(_Kind.story, s.id, s.code, s.title);
    }
    for (final d in target.eventStorming.documents) {
      titled(_Kind.eventStorm, d.id, '', d.meta.boundedContext);
    }
  }

  final _titles = <(_Kind, String, String)>{};

  /// Vrai si le projet de départ contient déjà cet élément.
  bool contains(_Kind kind, String id, String title) =>
      _titles.contains((kind, id, _norm(title)));

  final SpecForgeProject target;
  final ids = {for (final kind in _Kind.values) kind: <String>{}};
  final codes = {for (final kind in _Kind.values) kind: <String>{}};

  /// Sujets déjà repris : `nature`, `nom` → identifiant et feature d'origine.
  final subjects = <(_Kind, String), ({String id, Object owner})>{};

  final personas = <SpecPersona>[];
  final modules = <SpecModule>[];
  final requirements = <FunctionalRequirement>[];
  final nonFunctional = <NonFunctionalRequirement>[];
  final useCases = <UseCaseSpec>[];
  final rules = <BusinessRuleSpec>[];
  final journeys = <UxJourneySpec>[];
  final routes = <UxRouteNode>[];
  final shells = <UxShellSpec>[];
  final screens = <UxScreenSpec>[];
  final documents = <UxDocumentSpec>[];
  final fixtures = <QaFixtureSpec>[];
  final steps = <BddStepCatalogEntry>[];
  final terms = <LexiconTerm>[];
  final gherkin = <GherkinFeatureSpec>[];
  final suites = <TddTestSuiteSpec>[];
  final stories = <ExampleMapStory>[];
  final eventStorms = <EventStormDocument>[];
  final existingIds = <String>{};

  /// Réglages de navigation de la feature la plus récente qui en a.
  UxNavigationSpec? navigation;

  SpecForgeProject build() {
    final cdc = target.cahierDesCharges;
    final ux = target.uxSpec;
    final qa = target.qaSpec;
    final project = target.copyWith(
      vision: target.vision.copyWith(
        personas: [...target.vision.personas, ...personas],
      ),
      lexicon: target.lexicon.copyWith(
        terms: [...target.lexicon.terms, ...terms],
      ),
      cahierDesCharges: cdc.copyWith(
        modules: [...cdc.modules, ...modules],
        functionalRequirements: [
          ...cdc.functionalRequirements,
          ...requirements,
        ],
        nonFunctionalRequirements: [
          ...cdc.nonFunctionalRequirements,
          ...nonFunctional,
        ],
        useCases: [...cdc.useCases, ...useCases],
      ),
      eventStorming: EventStormingSpec(
        documents: [...target.eventStorming.documents, ...eventStorms],
      ),
      exampleMappings: [...target.exampleMappings, ...stories],
      businessRules: [...target.businessRules, ...rules],
      uxSpec: ux.copyWith(
        journeys: [...ux.journeys, ...journeys],
        navigation:
            (ux.navigation.hasContent
                    ? ux.navigation
                    : navigation ?? ux.navigation)
                .copyWith(
                  routes: [...ux.navigation.routes, ...routes],
                  shells: [...ux.navigation.shells, ...shells],
                ),
        screens: [...ux.screens, ...screens],
        documents: [...ux.documents, ...documents],
      ),
      qaSpec: qa.copyWith(
        fixtures: [...qa.fixtures, ...fixtures],
        features: [...qa.features, ...gherkin],
        stepCatalog: [...qa.stepCatalog, ...steps],
        tddSuites: [...qa.tddSuites, ...suites],
      ),
      implementationStates: {
        ...target.implementationStates,
        for (final id in existingIds) id: ImplementationState.existing,
      },
    );
    project.validate();
    return project;
  }
}

/// Reprise d'une feature : choisit, renomme ce qui entre en conflit, recâble.
class _FeatureImport {
  _FeatureImport(
    this.out,
    this.project,
    this.feature,
    this.objectIdsByOrigin,
    this.newObjectIds,
  );

  final _Output out;
  final SpecForgeProject project;
  final SpecFeatureSpec feature;
  final Map<(String, String), String> objectIdsByOrigin;
  final Set<String>? newObjectIds;

  /// Par nature : identifiant, code ou nom de la source → identifiant repris.
  final _mapped = {for (final kind in _Kind.values) kind: <String, String>{}};

  /// Codes renumérotés, à corriger aussi dans les textes.
  final _recoded = <String, String>{};

  late final _delivered = {
    for (final entry in feature.currentClosure!.entriesOf(
      ClosureVerdict.delivered,
    ))
      (entry.kind, entry.artifactId),
  };

  late final _pendingPersonas = {
    for (final p in feature.vision.personas)
      for (final alias in [p.name, p.id]) _norm(alias): p,
  };

  bool _isDelivered(ClosureArtifactKind kind, String id) =>
      _delivered.contains((kind, id));

  String? _find(_Kind kind, String ref) => _mapped[kind]![_norm(ref)];
  bool _has(_Kind kind, String ref) => _resolve(kind, ref) != null;

  /// Vrai si [ref] désigne un objet à documenter, et non un objet que le projet
  /// contenait déjà.
  bool _isNewObject(String ref) {
    final id = _find(_Kind.object, ref);
    return id != null && (newObjectIds?.contains(id) ?? true);
  }

  void run() {
    _mapObjects();
    if (!feature.businessObjects.any((o) => _isNewObject(o.id))) return;
    _mapRules();

    // 1. Choisir et attribuer les identifiants, avant de recâbler.
    final cdc = feature.cahierDesCharges;
    final linked = _objectsByArtifact();
    bool concerns(_Kind kind, String id) {
      final objects = linked[(kind, id)];
      return objects == null || objects.any(_isNewObject);
    }

    final requirements = [
      for (final r in cdc.functionalRequirements)
        if (_isDelivered(ClosureArtifactKind.requirement, r.id) &&
            concerns(_Kind.requirement, r.id))
          (r, _claim(_Kind.requirement, r.id, r.code, r.title)),
    ];
    final nonFunctional = [
      for (final r in cdc.nonFunctionalRequirements)
        if (_isDelivered(ClosureArtifactKind.requirement, r.id) &&
            concerns(_Kind.requirement, r.id))
          (r, _claim(_Kind.requirement, r.id, r.code, r.title)),
    ];
    final useCases = [
      for (final u in cdc.useCases)
        if (concerns(_Kind.useCase, u.id))
          (u, _claim(_Kind.useCase, u.id, '', u.title)),
    ];
    bool ownsObject(String ref) => ref.trim().isEmpty || _isNewObject(ref);
    final ux = feature.uxSpec;
    final screens = [
      for (final s in ux.screens)
        if (_isDelivered(ClosureArtifactKind.screen, s.id) &&
            ownsObject(s.primaryObjectId))
          (s, _claim(_Kind.screen, s.id, s.code, s.name)),
    ];
    final documents = [
      for (final d in ux.documents)
        if (ownsObject(d.primaryObjectId))
          (d, _claim(_Kind.document, d.id, d.code, d.name)),
    ];

    /// Vrai si l'élément ne cite rien, ou cite au moins un élément repris.
    bool isAnchored(Map<_Kind, List<String>> refs) =>
        refs.values.every((ids) => ids.isEmpty) ||
        refs.entries.any((e) => e.value.any((ref) => _has(e.key, ref)));
    final journeys = [
      for (final j in ux.journeys)
        if (isAnchored({
          _Kind.requirement: j.requirementIds,
          _Kind.useCase: j.useCaseIds,
        }))
          (j, _claim(_Kind.journey, j.id, j.code, j.name)),
    ];
    final qa = feature.qaSpec;
    final gherkin = [
      for (final f in qa.features)
        if ([
              for (final s in f.scenarios)
                if (!out.contains(_Kind.scenario, s.id, s.title) &&
                    isAnchored({
                  _Kind.requirement: s.requirementIds,
                  _Kind.rule: s.businessRuleIds,
                  _Kind.screen: s.screenIds,
                }))
                  s,
            ]
            case final scenarios when scenarios.isNotEmpty)
          (
            f.copyWith(scenarios: scenarios),
            _claim(_Kind.gherkin, f.id, f.code, ''),
          ),
    ];
    final suites = [
      for (final s in qa.tddSuites)
        if (ownsObject(s.targetObjectId))
          if ([
                for (final c in s.cases)
                  if (!out.contains(_Kind.testCase, c.id, c.title) &&
                      isAnchored({
                    _Kind.requirement: c.requirementIds,
                    _Kind.rule: c.businessRuleIds,
                    _Kind.screen: c.screenIds,
                  }))
                    c,
              ]
              case final cases when cases.isNotEmpty)
            (
              s.copyWith(cases: cases),
              _claim(_Kind.suite, s.id, s.code, ''),
            ),
    ];
    final stories = [
      for (final s in feature.exampleMappings)
        if (ownsObject(s.targetObjectId) &&
            !out.contains(_Kind.story, s.id, s.title))
          (s, _claim(_Kind.story, s.id, s.code, '')),
    ];
    final eventStorms = [
      for (final d in feature.eventStorming.documents)
        if (_mentionsObject(d) &&
            !out.contains(_Kind.eventStorm, d.id, d.meta.boundedContext))
          (d, _claim(_Kind.eventStorm, d.id, '', '')),
    ];
    _importTerms([
      for (final (r, _) in requirements) r.toJson(),
      for (final (r, _) in nonFunctional) r.toJson(),
      for (final (u, _) in useCases) u.toJson(),
      for (final (s, _) in screens) s.toJson(),
      for (final (j, _) in journeys) j.toJson(),
      for (final (f, _) in gherkin) f.toJson(),
    ]);

    // 2. Recâbler puis ajouter.
    void add<T>(
      List<T> list,
      _Claim claim,
      _Json json,
      T Function(Object? raw) parse, {
      bool isExisting = false,
    }) {
      if (!claim.isNew) return;
      list.add(
        parse({
          ..._rewrite(json) as _Json,
          'id': claim.id,
          if (json.containsKey('code')) 'code': claim.code,
        }),
      );
      if (isExisting) out.existingIds.add(claim.id);
    }

    for (final f in qa.fixtures) {
      if (ownsObject(f.businessObjectId)) _resolve(_Kind.fixture, f.id);
    }
    for (final (r, claim) in requirements) {
      add(
        out.requirements,
        claim,
        r.toJson(),
        FunctionalRequirement.fromJson,
        isExisting: true,
      );
    }
    for (final (r, claim) in nonFunctional) {
      add(
        out.nonFunctional,
        claim,
        r.toJson(),
        NonFunctionalRequirement.fromJson,
        isExisting: true,
      );
    }
    for (final (u, claim) in useCases) {
      add(out.useCases, claim, u.toJson(), UseCaseSpec.fromJson);
    }
    for (final (s, claim) in screens) {
      add(
        out.screens,
        claim,
        s.toJson(),
        UxScreenSpec.fromJson,
        isExisting: true,
      );
    }
    for (final (d, claim) in documents) {
      add(out.documents, claim, d.toJson(), UxDocumentSpec.fromJson);
    }
    for (final (j, claim) in journeys) {
      add(out.journeys, claim, j.toJson(), UxJourneySpec.fromJson);
    }
    for (final (f, claim) in gherkin) {
      add(out.gherkin, claim, {
        ...f.toJson(),
        'scenarios': [
          for (final s in f.scenarios)
            _nested(_Kind.scenario, s.id, s.code, s.toJson()),
        ],
      }, GherkinFeatureSpec.fromJson);
    }
    for (final (s, claim) in suites) {
      add(out.suites, claim, {
        ...s.toJson(),
        'cases': [
          for (final c in s.cases)
            _nested(_Kind.testCase, c.id, c.code, {
              ...c.toJson(),
              // Un test déjà exécuté existe, quel que soit son résultat.
              if (c.presence == null && qa.testRuns.containsKey(c.id))
                'presence': TddTestPresence.existing.name,
            }),
        ],
      }, TddTestSuiteSpec.fromJson);
    }
    for (final (s, claim) in stories) {
      add(out.stories, claim, s.toJson(), ExampleMapStory.fromJson);
    }
    for (final (d, claim) in eventStorms) {
      add(out.eventStorms, claim, d.toJson(), EventStormDocument.fromJson);
    }
    _importNavigation();
  }

  // ---------------------------------------------------------------------------
  // Objets et règles : déjà repris du domaine
  // ---------------------------------------------------------------------------

  void _mapObjects() {
    final byName = <String, BusinessObjectSpec>{
      for (final o in out.target.businessObjects) _norm(o.technicalName): o,
    };
    for (final object in feature.businessObjects) {
      final id =
          byName[_norm(object.technicalName)]?.id ??
          objectIdsByOrigin[(project.id, object.id)];
      if (id == null) continue;
      for (final alias in [object.id, object.technicalName, object.name]) {
        _mapped[_Kind.object]!.putIfAbsent(_norm(alias), () => id);
      }
    }
  }

  /// Retrouve les règles reprises des contrats. Une règle livrée sans objet n'y
  /// figure pas : elle vient d'ici.
  void _mapRules() {
    for (final rule in feature.businessRules) {
      var id = [...out.target.businessRules, ...out.rules]
          .where(
            (r) =>
                _norm(r.title) == _norm(rule.title) &&
                (r.id == rule.id ||
                    _norm(r.code) == _norm(rule.code) ||
                    (r.condition == rule.condition && r.effect == rule.effect)),
          )
          .firstOrNull
          ?.id;
      if (id == null &&
          rule.targetObjectIds.isEmpty &&
          _isDelivered(ClosureArtifactKind.businessRule, rule.id)) {
        final claim = _claim(_Kind.rule, rule.id, rule.code, '');
        id = claim.id;
        out.rules.add(
          rule.copyWith(
            id: claim.id,
            code: claim.code,
            detailChatMessages: const [],
          ),
        );
        out.existingIds.add(id);
      }
      if (id == null) continue;
      for (final alias in [rule.id, rule.code]) {
        if (alias.trim().isNotEmpty) _mapped[_Kind.rule]![_norm(alias)] = id;
      }
    }
  }

  /// Objets auxquels écrans, règles, ateliers et tests rattachent une exigence
  /// ou un cas d'usage. Sans rattachement, on ne sait pas l'écarter.
  Map<(_Kind, String), Set<String>> _objectsByArtifact() {
    final idsByRef = <(_Kind, String), String>{
      for (final r in feature.cahierDesCharges.functionalRequirements)
        for (final ref in [r.id, r.code]) (_Kind.requirement, _norm(ref)): r.id,
      for (final r in feature.cahierDesCharges.nonFunctionalRequirements)
        for (final ref in [r.id, r.code]) (_Kind.requirement, _norm(ref)): r.id,
      for (final u in feature.cahierDesCharges.useCases)
        (_Kind.useCase, _norm(u.id)): u.id,
    };
    final result = <(_Kind, String), Set<String>>{};
    void link(
      Iterable<String> objects, {
      List<String> requirements = const [],
      List<String> useCases = const [],
    }) {
      final known = objects.where((o) => o.trim().isNotEmpty).toSet();
      if (known.isEmpty) return;
      for (final (kind, refs) in [
        (_Kind.requirement, requirements),
        (_Kind.useCase, useCases),
      ]) {
        for (final ref in refs) {
          final id = idsByRef[(kind, _norm(ref))];
          if (id != null) result.putIfAbsent((kind, id), () => {}).addAll(known);
        }
      }
    }

    Iterable<String> objectsOfRules(List<String> refs) sync* {
      final needles = {for (final ref in refs) _norm(ref)};
      for (final rule in feature.businessRules) {
        if (needles.contains(_norm(rule.id)) ||
            needles.contains(_norm(rule.code))) {
          yield* rule.targetObjectIds;
        }
      }
    }

    for (final s in feature.uxSpec.screens) {
      link(
        [s.primaryObjectId],
        requirements: s.requirementIds,
        useCases: s.useCaseIds,
      );
    }
    for (final s in feature.exampleMappings) {
      link(
        [s.targetObjectId],
        requirements: s.requirementIds,
        useCases: [s.useCaseId],
      );
    }
    for (final f in feature.qaSpec.features) {
      for (final s in f.scenarios) {
        link(
          objectsOfRules(s.businessRuleIds),
          requirements: s.requirementIds,
          useCases: s.useCaseIds,
        );
      }
    }
    for (final suite in feature.qaSpec.tddSuites) {
      for (final c in suite.cases) {
        link([suite.targetObjectId], requirements: c.requirementIds);
      }
    }
    return result;
  }

  bool _mentionsObject(EventStormDocument document) {
    final names = {
      for (final a in document.catalog.aggregates) ...[a.id, a.name],
      for (final step in document.flow) step.aggregate,
    };
    return names.any(_isNewObject);
  }

  // ---------------------------------------------------------------------------
  // Éléments repris parce qu'un autre les cite
  // ---------------------------------------------------------------------------

  /// Identifiant repris pour [ref], ou `null` s'il ne fait pas partie du projet.
  /// Acteurs, modules, routes, cadres, jeux de données et étapes sont repris à la
  /// première citation.
  String? _resolve(_Kind kind, String ref) {
    final known = _find(kind, ref);
    if (known != null || ref.trim().isEmpty) return known;
    final needle = _norm(ref);

    String add<T>(
      List<T> list,
      String id,
      String code,
      String subject,
      _Json json,
      T Function(Object? raw) parse, {
      List<String> aliases = const [],
    }) {
      final claim = _claim(kind, id, code, subject);
      for (final alias in aliases) {
        _mapped[kind]!.putIfAbsent(_norm(alias), () => claim.id);
      }
      if (claim.isNew) {
        list.add(
          parse({
            ..._rewrite(json) as _Json,
            'id': claim.id,
            if (json.containsKey('code')) 'code': claim.code,
          }),
        );
      }
      return claim.id;
    }

    switch (kind) {
      case _Kind.persona:
        final p = _pendingPersonas[needle];
        if (p == null) return null;
        return add(
          out.personas,
          p.id,
          '',
          p.name,
          p.toJson(),
          SpecPersona.fromJson,
          aliases: [p.name],
        );
      case _Kind.module:
        final m = feature.cahierDesCharges.modules
            .where((m) => _norm(m.id) == needle || _norm(m.name) == needle)
            .firstOrNull;
        if (m == null) return null;
        return add(
          out.modules,
          m.id,
          '',
          m.name,
          m.toJson(),
          SpecModule.fromJson,
          aliases: [m.name],
        );
      case _Kind.route:
        final route = feature.uxSpec.navigation.findRoute(ref);
        if (route == null || !_isRouteReused(route)) return null;
        return add(
          out.routes,
          route.id,
          '',
          route.pageType.isModal ? '' : route.path,
          route.toJson(),
          UxRouteNode.fromJson,
          aliases: [ref],
        );
      case _Kind.shell:
        final shell = feature.uxSpec.navigation.findShell(ref);
        if (shell == null) return null;
        return add(
          out.shells,
          shell.id,
          '',
          shell.name,
          shell.toJson(),
          UxShellSpec.fromJson,
        );
      case _Kind.fixture:
        final f = feature.qaSpec.fixtures
            .where((f) => _norm(f.id) == needle || _norm(f.code) == needle)
            .firstOrNull;
        if (f == null ||
            (f.businessObjectId.trim().isNotEmpty &&
                _find(_Kind.object, f.businessObjectId) == null)) {
          return null;
        }
        if (out.contains(kind, f.id, f.name)) {
          return _mapped[kind]![needle] = f.id;
        }
        return add(
          out.fixtures,
          f.id,
          f.code,
          '',
          f.toJson(),
          QaFixtureSpec.fromJson,
        );
      case _Kind.step:
        final s = feature.qaSpec.stepCatalog
            .where((s) => _norm(s.id) == needle)
            .firstOrNull;
        if (s == null) return null;
        return add(
          out.steps,
          s.id,
          '',
          '${s.keyword.name} ${s.pattern}',
          s.toJson(),
          BddStepCatalogEntry.fromJson,
        );
      default:
        return null;
    }
  }

  /// Faux si la route mène à un écran ou un document laissé de côté.
  bool _isRouteReused(UxRouteNode route) {
    bool isOn(String ref) =>
        ref.trim().isNotEmpty &&
        feature.uxSpec.navigation.findRoute(ref)?.id == route.id;
    final pages = [
      for (final s in feature.uxSpec.screens)
        if (isOn(s.routeId)) _find(_Kind.screen, s.id),
      for (final d in feature.uxSpec.documents)
        if (isOn(d.routeId)) _find(_Kind.document, d.id),
    ];
    return pages.isEmpty || pages.any((id) => id != null);
  }

  /// Reprend thème et cadre de la feature la plus récente qui a des écrans.
  void _importNavigation() {
    final navigation = feature.uxSpec.navigation;
    if (out.navigation != null || !navigation.hasContent) return;
    if (out.screens.isEmpty && out.documents.isEmpty) return;
    out.navigation = navigation.copyWith(
      homeRouteId: _resolve(_Kind.route, navigation.homeRouteId) ?? '',
      rootShellId: _resolve(_Kind.shell, navigation.rootShellId) ?? '',
    );
  }

  /// Ne garde du lexique du projet que les termes employés par ce qui est
  /// repris : il couvre souvent bien plus que cette feature.
  void _importTerms(List<_Json> contents) {
    final text = _norm(
      jsonEncode([
        contents,
        for (final o in out.target.businessObjects) [o.name, o.technicalName],
        for (final r in out.target.businessRules)
          [r.title, r.description, r.condition, r.effect],
      ]),
    );
    bool isUsed(String word) {
      final needle = _norm(word);
      return needle.length >= 3 &&
          RegExp(
            '(?<![\\p{L}\\p{N}])${RegExp.escape(needle)}(s|x)?(?![\\p{L}\\p{N}])',
            unicode: true,
          ).hasMatch(text);
    }

    for (final term in project.lexicon.terms) {
      if (![term.term, term.codeTerm, ...term.synonyms].any(isUsed)) continue;
      final claim = _claim(_Kind.term, term.id, '', term.term);
      if (claim.isNew) out.terms.add(term.copyWith(id: claim.id));
    }
  }

  // ---------------------------------------------------------------------------
  // Identifiants, codes et références
  // ---------------------------------------------------------------------------

  /// Réserve un identifiant et un code libres pour un élément de la source. S'il
  /// décrit un [subject] déjà repris, c'est celui-ci qui sert.
  _Claim _claim(_Kind kind, String id, String code, String subject) {
    final subjectKey = (kind, _norm(subject));
    final covered = subject.trim().isEmpty ? null : out.subjects[subjectKey];
    // Deux homonymes d'une même feature restent distincts.
    final known = identical(covered?.owner, this) ? null : covered?.id;
    final aliases = [id, code].where((a) => a.trim().isNotEmpty);
    if (known != null) {
      for (final alias in aliases) {
        _mapped[kind]![_norm(alias)] = known;
      }
      return _Claim(known, code, isNew: false);
    }
    var freeId = id;
    for (var i = 2; !out.ids[kind]!.add(freeId); i++) {
      freeId = '${id}_$i';
    }
    final freeCode = _freeCode(kind, code.trim());
    if (freeCode != code.trim()) _recoded[code.trim()] = freeCode;
    for (final alias in aliases) {
      _mapped[kind]![_norm(alias)] = freeId;
    }
    if (subject.trim().isNotEmpty) {
      out.subjects.putIfAbsent(subjectKey, () => (id: freeId, owner: this));
    }
    return _Claim(freeId, freeCode, isNew: true);
  }

  String _freeCode(_Kind kind, String code) {
    final used = out.codes[kind]!;
    if (code.isEmpty || used.add(_norm(code))) return code;
    final match = RegExp(r'^(.*?)(\d+)$').firstMatch(code);
    final prefix = match?.group(1) ?? '$code-';
    final width = match?.group(2)!.length ?? 1;
    for (var n = int.parse(match?.group(2) ?? '1') + 1; ; n++) {
      final candidate = '$prefix${'$n'.padLeft(width, '0')}';
      if (used.add(_norm(candidate))) return candidate;
    }
  }

  _Json _nested(_Kind kind, String id, String code, _Json json) {
    final claim = _claim(kind, id, code, '');
    return {...json, 'id': claim.id, 'code': claim.code};
  }

  /// Copie [value] en dirigeant ses références vers les éléments repris ; celles
  /// qui mènent ailleurs sont retirées.
  Object? _rewrite(Object? value) => switch (value) {
    final Map<Object?, Object?> map => <String, Object?>{
      for (final MapEntry(:key, :value) in map.entries)
        '$key': _verbatim.contains(key)
            ? value
            : switch (_references[key]) {
                final kind? when value is List => {
                  for (final ref in value) ?_resolve(kind, '$ref'),
                }.toList(),
                final kind? => _resolve(kind, '${value ?? ''}') ?? '',
                null when key == 'eventStormStepRef' => _stepRef('$value'),
                // Codes des éléments imbriqués : déjà attribués.
                null when key == 'id' || key == 'code' => value,
                null => _rewrite(value),
              },
    },
    final List<Object?> list => [for (final item in list) _rewrite(item)],
    final String text => _recode(text),
    _ => value,
  };

  String _stepRef(String ref) {
    final at = ref.lastIndexOf('#');
    if (at <= 0) return '';
    final document = _find(_Kind.eventStorm, ref.substring(0, at));
    return document == null ? '' : '$document${ref.substring(at)}';
  }

  String _recode(String text) {
    if (_recoded.isEmpty || text.isEmpty) return text;
    return text.replaceAllMapped(
      RegExp(
        '(?<![\\w-])(${_recoded.keys.map(RegExp.escape).join('|')})(?![\\w-])',
      ),
      (match) => _recoded[match.group(0)]!,
    );
  }
}

/// Identifiant et code attribués à un élément repris.
class _Claim {
  const _Claim(this.id, this.code, {required this.isNew});

  final String id;
  final String code;

  /// Faux si l'élément est déjà couvert par une feature plus récente.
  final bool isNew;
}

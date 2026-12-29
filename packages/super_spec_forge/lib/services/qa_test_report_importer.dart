/// Lecture d'un rapport de tests au format JUnit XML et report des résultats
/// sur les cas TDD et scénarios BDD du projet ([QaTestReportImporter]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/qa/qa_test_run.dart';
import '../models/qa/tdd_suite_spec.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';

/// Bilan de la lecture d'un rapport.
@immutable
class QaTestReportResult {
  /// Crée le bilan.
  QaTestReportResult({
    required this.project,
    required this.testCount,
    required this.linkedTestCount,
    required this.passed,
    required this.failed,
    required this.skipped,
    required this.outdated,
    List<String> failures = const <String>[],
    List<String> unknownTags = const <String>[],
  }) : failures = List<String>.unmodifiable(failures),
       unknownTags = List<String>.unmodifiable(unknownTags);

  /// Projet avec les résultats.
  final SpecForgeProject project;

  /// Nombre de tests du rapport.
  final int testCount;

  /// Tests du rapport reliés à un cas ou à un scénario.
  final int linkedTestCount;

  /// Cas et scénarios réussis.
  final int passed;

  /// Cas et scénarios en échec.
  final int failed;

  /// Cas et scénarios ignorés.
  final int skipped;

  /// Cas et scénarios dont un résultat plus récent était déjà connu.
  final int outdated;

  /// Références (`FEAT-01/TDD-001/TC-001`) des tests en échec.
  final List<String> failures;

  /// Étiquettes de cas ou de scénario introuvables ou ambiguës.
  final List<String> unknownTags;

  /// Cas et scénarios mis à jour.
  int get updatedCount => passed + failed + skipped;

  /// Phrase de bilan.
  String get summary => updatedCount == 0 && outdated == 0
      ? 'Aucun des $testCount test(s) du rapport n’est relié à un cas ou à un scénario.'
      : '$updatedCount résultat(s) mis à jour : $passed réussi(s), $failed en échec, $skipped ignoré(s)'
            '${outdated > 0 ? ' ; $outdated plus ancien(s) que le résultat connu, non repris' : ''}'
            '${unknownTags.isEmpty ? '' : ' ; ${unknownTags.length} étiquette(s) non reconnue(s)'}.';
}

typedef _ReportTest = ({
  String name,
  String file,
  QaTestStatus status,
  String message,
  DateTime? ranAt,
});

typedef _Target = ({
  SpecFeatureSpec feature,
  String key,
  List<String> path,
  TddTestCaseSpec? testCase,
});

/// Relie les tests d'un rapport au projet.
///
/// Un test désigne un cas par une étiquette de son nom,
/// `[FEAT-01/TDD-001/TC-001]` ou `[FEAT-01/SCN-001]` ; le début peut manquer
/// si la fin est unique dans le projet. Un test sans étiquette est reconnu si
/// un seul cas l'indique comme emplacement (`testRef`).
abstract final class QaTestReportImporter {
  static const int _maxReportBytes = 50 * 1024 * 1024;
  static const int _maxMessageLength = 600;
  static final RegExp _tagRegex = RegExp(r'\[([^\[\]]+)\]');
  static final RegExp _caseCodeRegex = RegExp(
    r'^(?:TC|SCN)[-_ ]?\w+$',
    caseSensitive: false,
  );
  static final RegExp _cdataRegex = RegExp(r'<!\[CDATA\[([\s\S]*?)\]\]>');
  static final RegExp _commentRegex = RegExp(r'<!--[\s\S]*?-->');
  static final RegExp _elementRegex = RegExp(
    r'''<(/?)(?:\w+:)?(testsuites|testsuite|testcase|failure|error|skipped)\b((?:\s+[\w:.-]+\s*=\s*(?:"[^"]*"|'[^']*'))*)\s*(/?)>''',
  );
  static final RegExp _attributeRegex = RegExp(
    r'''([\w:.-]+)\s*=\s*(?:"([^"]*)"|'([^']*)')''',
  );
  static final RegExp _lineRangeRegex = RegExp(r':\d+(?:-\d+)?$');

  /// Lit le rapport [path] et l'applique à [project].
  static Future<QaTestReportResult> importFile(
    SpecForgeProject project,
    String path,
  ) async {
    final file = File(path.trim());
    if (!path.trim().toLowerCase().endsWith('.xml')) {
      throw const FormatException(
        'Un rapport JUnit au format .xml est attendu.',
      );
    }
    if (!await file.exists()) {
      throw FormatException('Rapport introuvable : ${file.path}');
    }
    final stat = await file.stat();
    if (stat.size > _maxReportBytes) {
      throw const FormatException('Rapport trop volumineux (50 Mo au plus).');
    }
    return apply(
      project,
      utf8.decode(await file.readAsBytes(), allowMalformed: true),
      source: file.uri.pathSegments.last,
      fallbackDate: stat.modified,
    );
  }

  /// Applique le rapport [xml] à [project].
  static QaTestReportResult apply(
    SpecForgeProject project,
    String xml, {
    String source = '',
    DateTime? fallbackDate,
    DateTime? now,
  }) {
    final present = (now ?? DateTime.now()).toUtc();
    final tests = _parse(xml);
    final targets = _targetsOf(project);
    final byRef = <String, List<_Target>>{};
    for (final target in targets) {
      final title = _refTitle(target.testCase?.testRef ?? '');
      if (title.isNotEmpty) byRef.putIfAbsent(title, () => []).add(target);
    }

    final hits = <(String, String), List<_ReportTest>>{};
    final targetByKey = <(String, String), _Target>{};
    final unknownTags = <String>{};
    var linkedTests = 0;
    for (final test in tests) {
      final linked = <(String, String), _Target>{};
      void link(_Target target) =>
          linked[(target.feature.id, target.key)] = target;
      for (final match in _tagRegex.allMatches(test.name)) {
        final path = [
          for (final part in match.group(1)!.split('/')) part.trim(),
        ];
        if (!_caseCodeRegex.hasMatch(path.last)) continue;
        final found = targets.where((t) => _endsWith(t.path, path)).toList();
        if (found.length == 1) {
          link(found.single);
        } else {
          unknownTags.add(
            '${match.group(0)} : ${found.isEmpty ? 'introuvable' : 'présent ${found.length} fois, ajoutez la feature et la suite'}',
          );
        }
      }
      if (linked.isEmpty) {
        final target = _byLocation(test, byRef);
        if (target != null) link(target);
      }
      if (linked.isNotEmpty) linkedTests++;
      for (final MapEntry(:key, value: target) in linked.entries) {
        targetByKey[key] = target;
        hits.putIfAbsent(key, () => []).add(test);
      }
    }

    final runsByFeature = <String, Map<String, QaTestRun>>{};
    final provenCases = <(String, String), QaTestRun>{};
    final refByCase = <(String, String), String>{};
    final failures = <String>[];
    final counts = <QaTestStatus, int>{};
    var outdated = 0;
    for (final MapEntry(:key, value: found) in hits.entries) {
      final target = targetByKey[key]!;
      final run = _combine(
        found,
        source: source,
        fallbackDate: fallbackDate,
        present: present,
      );
      final known = target.feature.qaSpec.testRuns[target.key];
      if (known != null && known.ranAt.isAfter(run.ranAt)) {
        outdated++;
        continue;
      }
      runsByFeature.putIfAbsent(target.feature.id, () => {})[target.key] = run;
      counts.update(run.status, (n) => n + 1, ifAbsent: () => 1);
      if (run.status == QaTestStatus.failed) {
        failures.add(target.path.join('/'));
      }
      if (target.testCase != null && run.status != QaTestStatus.skipped) {
        provenCases[key] = run;
        final file = found.first.file;
        refByCase[key] = file.isEmpty
            ? run.testName
            : '$file (${run.testName})';
      }
    }

    final next = runsByFeature.isEmpty
        ? project
        : project.copyWith(
            initiatives: [
              for (final initiative in project.initiatives)
                initiative.copyWith(
                  features: [
                    for (final feature in initiative.features)
                      switch (runsByFeature[feature.id]) {
                        null => feature,
                        final runs => feature.copyWith(
                          qaSpec: feature.qaSpec.copyWith(
                            testRuns: {...feature.qaSpec.testRuns, ...runs},
                            tddSuites: [
                              for (final suite in feature.qaSpec.tddSuites)
                                suite.copyWith(
                                  cases: [
                                    for (final testCase in suite.cases)
                                      _proven(
                                        testCase,
                                        (
                                          feature.id,
                                          caseKey(suite.id, testCase.id),
                                        ),
                                        provenCases,
                                        refByCase,
                                      ),
                                  ],
                                ),
                            ],
                          ),
                        ),
                      },
                  ],
                ),
            ],
          );
    return QaTestReportResult(
      project: next,
      testCount: tests.length,
      linkedTestCount: linkedTests,
      passed: counts[QaTestStatus.passed] ?? 0,
      failed: counts[QaTestStatus.failed] ?? 0,
      skipped: counts[QaTestStatus.skipped] ?? 0,
      outdated: outdated,
      failures: failures,
      unknownTags: unknownTags.toList(),
    );
  }

  /// Clé d'un cas TDD dans les résultats d'une feature : l'identifiant d'un cas
  /// n'est unique que dans sa suite.
  static String caseKey(String suiteId, String caseId) => '$suiteId/$caseId';

  /// Un test lancé existe : le cas n'est plus « à écrire ».
  static TddTestCaseSpec _proven(
    TddTestCaseSpec testCase,
    (String, String) key,
    Map<(String, String), QaTestRun> provenCases,
    Map<(String, String), String> refByCase,
  ) {
    final run = provenCases[key];
    if (run == null || testCase.presence == TddTestPresence.existing) {
      return testCase;
    }
    return testCase.copyWith(
      presence: TddTestPresence.existing,
      testRef: refByCase[key],
      presenceSetAt: run.ranAt,
    );
  }

  static List<_Target> _targetsOf(SpecForgeProject project) => [
    for (final feature in project.allFeatures) ...[
      for (final suite in feature.qaSpec.tddSuites)
        for (final testCase in suite.cases)
          (
            feature: feature,
            key: caseKey(suite.id, testCase.id),
            path: [
              feature.code.trim(),
              suite.code.trim(),
              testCase.code.trim(),
            ],
            testCase: testCase,
          ),
      for (final gherkin in feature.qaSpec.features)
        for (final scenario in gherkin.scenarios)
          (
            feature: feature,
            key: scenario.id,
            path: [feature.code.trim(), scenario.code.trim()],
            testCase: null,
          ),
    ],
  ];

  static bool _endsWith(List<String> path, List<String> tail) {
    if (tail.length > path.length) return false;
    final offset = path.length - tail.length;
    for (var i = 0; i < tail.length; i++) {
      if (path[offset + i].toLowerCase() != tail[i].toLowerCase()) return false;
    }
    return true;
  }

  static String _refTitle(String testRef) {
    final open = testRef.indexOf('(');
    return open < 0 || !testRef.trimRight().endsWith(')')
        ? ''
        : _norm(
            testRef.trimRight().substring(
              open + 1,
              testRef.trimRight().length - 1,
            ),
          );
  }

  static String _refFile(String testRef) {
    final open = testRef.indexOf('(');
    return (open < 0 ? testRef : testRef.substring(0, open))
        .trim()
        .replaceAll(_lineRangeRegex, '')
        .replaceAll(r'\', '/')
        .toLowerCase();
  }

  static String _norm(String raw) =>
      raw.trim().replaceAll(RegExp(r'\s+'), ' ').toLowerCase();

  /// Cas dont l'emplacement désigne [test], s'il est seul dans ce cas.
  static _Target? _byLocation(
    _ReportTest test,
    Map<String, List<_Target>> byRef,
  ) {
    final name = _norm(test.name);
    final file = test.file.replaceAll(r'\', '/').toLowerCase();
    final found = [
      for (final MapEntry(key: title, value: targets) in byRef.entries)
        if (name == title || name.endsWith(' $title'))
          for (final target in targets)
            if (file.isEmpty ||
                file.endsWith(_refFile(target.testCase!.testRef)) ||
                _refFile(target.testCase!.testRef).endsWith(file))
              target,
    ];
    return found.length == 1 ? found.single : null;
  }

  /// Plusieurs tests pour un même cas : un seul échec suffit à le mettre en
  /// échec, et un cas n'est « ignoré » que si aucun n'a été lancé.
  static QaTestRun _combine(
    List<_ReportTest> tests, {
    required String source,
    required DateTime? fallbackDate,
    required DateTime present,
  }) {
    final decisive =
        tests.where((t) => t.status == QaTestStatus.failed).firstOrNull ??
        tests.where((t) => t.status == QaTestStatus.passed).firstOrNull ??
        tests.first;
    final date = (decisive.ranAt ?? fallbackDate ?? present).toUtc();
    return QaTestRun(
      status: decisive.status,
      ranAt: date.isAfter(present) ? present : date,
      testName: decisive.name,
      message: decisive.message,
      source: source,
    );
  }

  static List<_ReportTest> _parse(String xml) {
    final text = xml
        .replaceAll(_commentRegex, '')
        .replaceAllMapped(
          _cdataRegex,
          (m) => const HtmlEscape(HtmlEscapeMode.element).convert(m.group(1)!),
        );
    final tests = <_ReportTest>[];
    final suites = <({DateTime? date, String file})>[];
    var hasRoot = false;
    Map<String, String>? current;
    var status = QaTestStatus.passed;
    var message = '';
    int? messageStart;

    void close() {
      final attributes = current;
      if (attributes == null) return;
      final name = attributes['name'] ?? '';
      final className = attributes['classname'] ?? '';
      final suiteFile = suites.where((s) => s.file.isNotEmpty).lastOrNull?.file;
      tests.add((
        name: className.isEmpty || name.contains(className)
            ? name
            : '$className $name',
        file: attributes['file'] ?? suiteFile ?? '',
        status: status,
        message: message.length > _maxMessageLength
            ? '${message.substring(0, _maxMessageLength)}…'
            : message,
        ranAt:
            _date(attributes['timestamp']) ??
            suites.where((s) => s.date != null).lastOrNull?.date,
      ));
      current = null;
    }

    for (final match in _elementRegex.allMatches(text)) {
      final closing = match.group(1)!.isNotEmpty;
      final selfClosing = match.group(4)!.isNotEmpty;
      final attributes = {
        for (final a in _attributeRegex.allMatches(match.group(3)!))
          a.group(1)!: _unescape(a.group(2) ?? a.group(3) ?? ''),
      };
      switch (match.group(2)!) {
        case 'testsuites' || 'testsuite':
          hasRoot = true;
          if (closing) {
            if (suites.isNotEmpty) suites.removeLast();
          } else if (!selfClosing) {
            suites.add((
              date: _date(attributes['timestamp']),
              file: attributes['file'] ?? '',
            ));
          }
        case 'testcase':
          if (closing) {
            close();
          } else {
            current = attributes;
            status = QaTestStatus.passed;
            message = '';
            messageStart = null;
            if (selfClosing) close();
          }
        case 'skipped':
          if (current != null && !closing && status != QaTestStatus.failed) {
            status = QaTestStatus.skipped;
          }
        case _:
          if (current == null) break;
          if (closing) {
            if (messageStart != null && message.isEmpty) {
              message = _unescape(text.substring(messageStart, match.start))
                  .trim();
            }
            messageStart = null;
          } else {
            status = QaTestStatus.failed;
            if (message.isEmpty) message = (attributes['message'] ?? '').trim();
            if (!selfClosing) messageStart = match.end;
          }
      }
    }
    if (!hasRoot) {
      throw const FormatException(
        'Ce fichier n’est pas un rapport JUnit : aucun élément <testsuite>.',
      );
    }
    return tests;
  }

  /// Une date sans fuseau est en temps universel, comme l'écrit jest-junit.
  static DateTime? _date(String? raw) {
    final text = raw?.trim() ?? '';
    if (text.isEmpty) return null;
    final parsed = DateTime.tryParse(text);
    if (parsed == null || parsed.isUtc) return parsed;
    return DateTime.tryParse('${text}Z') ?? parsed.toUtc();
  }

  static String _unescape(String raw) => raw
      .replaceAllMapped(RegExp('&#(x?)([0-9a-fA-F]+);'), (m) {
        final code = int.tryParse(
          m.group(2)!,
          radix: m.group(1)!.isEmpty ? 10 : 16,
        );
        return code == null || code > 0x10FFFF
            ? m.group(0)!
            : String.fromCharCode(code);
      })
      .replaceAll('&lt;', '<')
      .replaceAll('&gt;', '>')
      .replaceAll('&quot;', '"')
      .replaceAll('&apos;', "'")
      .replaceAll('&amp;', '&');
}

/// Vérifie, sans IA, que les preuves citées par un audit Reverse Spec ou
/// Reverse Design Backend existent dans le code source
/// ([ReverseEvidenceVerifier]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_design_front_bundle.dart';
import '../models/reverse_spec_bundle.dart';

/// Nature d'un problème de preuve.
enum ReverseEvidenceProblem {
  /// Le fichier cité n'existe pas.
  fileMissing('Fichier introuvable'),

  /// Le symbole cité n'apparaît nulle part dans le fichier.
  symbolMissing('Symbole introuvable'),

  /// Les lignes citées dépassent la fin du fichier ou sont incohérentes.
  linesInvalid('Lignes inexistantes'),

  /// Le symbole existe, mais ailleurs dans le fichier.
  linesMismatch('Lignes décalées');

  /// Construit un problème.
  const ReverseEvidenceProblem(this.label);

  /// Libellé français.
  final String label;
}

/// Preuve qui ne correspond pas au code source.
@immutable
class ReverseEvidenceIssue {
  /// Construit une anomalie de preuve.
  ReverseEvidenceIssue({
    required this.evidence,
    required this.problem,
    required this.message,
    List<String> usedBy = const <String>[],
  }) : usedBy = List<String>.unmodifiable(usedBy);

  /// Preuve concernée.
  final ReverseSpecEvidence evidence;

  /// Nature du problème.
  final ReverseEvidenceProblem problem;

  /// Explication exploitable pour corriger la preuve.
  final String message;

  /// Éléments de l'audit qui s'appuient sur cette preuve.
  final List<String> usedBy;

  /// Sérialise l'anomalie en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    if (evidence.id.isNotEmpty) 'id': evidence.id,
    'reference': evidence.compactRef,
    'problem': problem.name,
    'message': message,
    if (usedBy.isNotEmpty) 'usedBy': usedBy,
  };
}

/// Résultat du contrôle des preuves d'un audit.
@immutable
class ReverseEvidenceReport {
  /// Construit un rapport immuable.
  ReverseEvidenceReport({
    required this.total,
    this.repositoryDirectory = '',
    this.note = '',
    List<ReverseEvidenceIssue> issues = const <ReverseEvidenceIssue>[],
  }) : issues = List<ReverseEvidenceIssue>.unmodifiable(issues);

  /// Nombre de preuves distinctes citées par l'audit.
  final int total;

  /// Dossier du code source utilisé ; vide si aucun n'a été trouvé.
  final String repositoryDirectory;

  /// Raison pour laquelle le contrôle n'a pas pu avoir lieu.
  final String note;

  /// Preuves qui ne correspondent pas au code, les plus graves d'abord.
  final List<ReverseEvidenceIssue> issues;

  /// Vrai si les preuves ont été comparées au code.
  bool get checked => repositoryDirectory.isNotEmpty;

  /// Nombre de preuves conformes au code.
  int get verified => checked ? total - issues.length : 0;

  /// Sérialise le rapport en JSON, limité à [maxIssues] anomalies.
  Map<String, Object?> toJson({int maxIssues = 100}) => <String, Object?>{
    'checked': checked,
    'total': total,
    if (checked) ...{
      'verified': verified,
      'repositoryDirectory': repositoryDirectory,
      'issuesCount': issues.length,
      'issues': [for (final issue in issues.take(maxIssues)) issue.toJson()],
    },
    if (note.isNotEmpty) 'note': note,
  };
}

/// Preuves citées par un audit et constats qui s'appuient sur chacune.
@immutable
class ReverseEvidenceCitations {
  /// Construit l'index des citations.
  ReverseEvidenceCitations({
    required List<ReverseSpecEvidence> evidence,
    required Map<String, Set<String>> usedBy,
  }) : evidence = List<ReverseSpecEvidence>.unmodifiable(evidence),
       usedBy = Map<String, Set<String>>.unmodifiable(usedBy);

  /// Preuves distinctes.
  final List<ReverseSpecEvidence> evidence;

  /// Constats (code de règle, nom d'objet…) par identifiant de preuve.
  final Map<String, Set<String>> usedBy;
}

/// Compare les preuves d'un audit aux fichiers du dépôt. Le code est seulement
/// lu ; aucun extrait n'est retourné.
abstract final class ReverseEvidenceVerifier {
  /// Nombre de dossiers parents de l'audit explorés pour trouver le code.
  static const int _maxAncestors = 5;

  /// Écart de lignes toléré autour du passage cité.
  static const int _lineTolerance = 3;

  /// Au-delà, seule l'existence du fichier est vérifiée.
  static const int _maxFileBytes = 4 * 1024 * 1024;

  /// Contrôle les preuves d'un audit Reverse Spec.
  static Future<ReverseEvidenceReport> verifySpec(
    ReverseSpecBundle bundle, {
    String repositoryDirectory = '',
  }) => _verify(
    specCitations(bundle),
    sourceLocation: bundle.sourceLocation,
    repositoryDirectory: repositoryDirectory,
  );

  /// Contrôle les preuves d'un audit Reverse Design Backend.
  static Future<ReverseEvidenceReport> verifyBackend(
    ReverseDesignBackendBundle bundle, {
    String repositoryDirectory = '',
  }) => _verify(
    backendCitations(bundle),
    sourceLocation: bundle.sourceLocation,
    repositoryDirectory: repositoryDirectory,
  );

  /// Contrôle les preuves d'un audit Reverse Design Front.
  static Future<ReverseEvidenceReport> verifyFront(
    ReverseDesignFrontBundle bundle, {
    String repositoryDirectory = '',
  }) => _verify(
    frontCitations(bundle),
    sourceLocation: bundle.sourceLocation,
    repositoryDirectory: repositoryDirectory,
  );

  /// Preuves citées par un audit Reverse Spec.
  static ReverseEvidenceCitations specCitations(ReverseSpecBundle bundle) {
    final usedBy = <String, Set<String>>{};
    void use(Iterable<String> ids, String label) {
      for (final id in ids) {
        usedBy.putIfAbsent(id, () => <String>{}).add(label);
      }
    }

    void useRule(ReverseSpecBusinessRule rule) =>
        use(rule.evidenceIds, rule.code.trim().isEmpty ? rule.id : rule.code);
    bundle.macroBusinessRules.forEach(useRule);
    for (final ctx in bundle.contextFilesByBcId.values) {
      ctx.businessRules.forEach(useRule);
      for (final o in ctx.businessObjects) {
        use(o.evidenceIds, o.name);
      }
      for (final f in ctx.features) {
        use(f.evidenceIds, f.name);
      }
      for (final e in ctx.domainEvents) {
        use(e.evidenceIds, e.name);
      }
    }
    for (final bdd in bundle.bddFilesByBcId.values) {
      for (final fixture in bdd.fixtures) {
        use(fixture.evidenceIds, fixture.name);
      }
      for (final suite in bdd.tddSuites) {
        for (final testCase in suite.cases) {
          use(testCase.evidenceIds, '${suite.name} / ${testCase.title}');
        }
      }
    }
    return ReverseEvidenceCitations(
      evidence: bundle.evidenceById.values.toList(),
      usedBy: usedBy,
    );
  }

  /// Preuves citées par un audit Reverse Design Backend.
  ///
  /// Une référence sans chemin de fichier reconnaissable est ignorée.
  static ReverseEvidenceCitations backendCitations(
    ReverseDesignBackendBundle bundle,
  ) {
    final evidence = <String, ReverseSpecEvidence>{};
    final usedBy = <String, Set<String>>{};
    void use(Iterable<String> refs, String label) {
      for (final ref in refs) {
        final parsed = parseReference(ref);
        if (parsed == null) continue;
        evidence.putIfAbsent(parsed.id, () => parsed);
        usedBy.putIfAbsent(parsed.id, () => <String>{}).add(label);
      }
    }

    for (final v in bundle.valueObjects) {
      use(v.evidenceRefs, v.spec.technicalName);
    }
    for (final c in bundle.contracts) {
      use(c.evidenceRefs, c.technicalName);
    }
    for (final o in bundle.outboundCalls) {
      use(o.evidenceRefs, 'appel sortant');
    }
    for (final e in bundle.inboundEndpoints) {
      use(e.evidenceRefs, 'point d’entrée');
    }
    for (final entry in {
      ...bundle.useCaseProvenanceById,
      ...bundle.sagaProvenanceById,
    }.entries) {
      use(entry.value.evidenceRefs, entry.key);
    }
    return ReverseEvidenceCitations(
      evidence: evidence.values.toList(),
      usedBy: usedBy,
    );
  }

  /// Preuves citées par un audit Reverse Design Front.
  ///
  /// Contrairement aux autres audits, un dossier peut contenir des
  /// parenthèses (`pages/(auth)/login.vue`).
  static ReverseEvidenceCitations frontCitations(
    ReverseDesignFrontBundle bundle,
  ) {
    final evidence = <String, ReverseSpecEvidence>{};
    final usedBy = <String, Set<String>>{};
    void use(Iterable<String> refs, String label) {
      for (final ref in refs) {
        final group = _routeGroupReference.firstMatch(ref.trim());
        final start = int.tryParse(group?.group(2) ?? '') ?? 0;
        final parsed = group == null
            ? parseReference(ref)
            : ReverseSpecEvidence(
                id: ref.trim(),
                path: group.group(1)!,
                startLine: start,
                endLine: int.tryParse(group.group(3) ?? '') ?? start,
              );
        if (parsed == null) continue;
        evidence.putIfAbsent(parsed.id, () => parsed);
        usedBy.putIfAbsent(parsed.id, () => <String>{}).add(label);
      }
    }

    for (final s in bundle.screens) {
      use(s.evidenceRefs, s.spec.technicalName);
      for (final call in s.spec.apiCalls) {
        use([call.sourceRef], '${s.spec.technicalName} / ${call.signature}');
      }
    }
    for (final s in bundle.shells) {
      use(s.evidenceRefs, s.spec.technicalName);
    }
    for (final r in bundle.routes) {
      use(r.evidenceRefs, r.spec.technicalName);
    }
    for (final g in bundle.guards) {
      use(g.evidenceRefs, g.spec.technicalName);
    }
    return ReverseEvidenceCitations(
      evidence: evidence.values.toList(),
      usedBy: usedBy,
    );
  }

  static final RegExp _routeGroupReference = RegExp(
    r'^((?:[^\s:]*/)?\([^)/]+\)/[^\s:]+)(?::(\d+)(?:-(\d+))?)?$',
  );

  static final RegExp _reference = RegExp(
    r'^(.*?\.[A-Za-z0-9]{1,10})(?::(\d+)(?:-(\d+))?)?(?:#([^\s()]+))?(?:\s*\((.+)\))?$',
  );

  /// Lit une référence `chemin:début-fin (symbole)` ou `chemin#symbole`, ou
  /// retourne `null` si elle ne désigne pas un fichier.
  static ReverseSpecEvidence? parseReference(String raw) {
    final text = raw.trim();
    final match = _reference.firstMatch(text);
    final path = match?.group(1) ?? '';
    if (match == null ||
        path.contains('://') ||
        path.contains('(') ||
        !path.contains(RegExp(r'[/\\]'))) {
      return null;
    }
    final start = int.tryParse(match.group(2) ?? '') ?? 0;
    return ReverseSpecEvidence(
      id: text,
      path: path,
      startLine: start,
      endLine: int.tryParse(match.group(3) ?? '') ?? start,
      symbol: match.group(4) ?? match.group(5) ?? '',
    );
  }

  /// Dossier du code cité par [citations] : [repositoryDirectory] s'il est
  /// fourni, sinon le parent de l'audit qui contient les fichiers cités.
  static Future<String?> resolveRepository(
    ReverseEvidenceCitations citations, {
    required String sourceLocation,
    String repositoryDirectory = '',
  }) async {
    if (repositoryDirectory.trim().isEmpty) {
      return _findRoot(citations.evidence, sourceLocation);
    }
    final directory = Directory(repositoryDirectory.trim());
    if (!await directory.exists()) {
      throw FormatException(
        'Dossier du code source introuvable : ${directory.path}',
      );
    }
    return directory.absolute.path;
  }

  static Future<ReverseEvidenceReport> _verify(
    ReverseEvidenceCitations citations, {
    required String sourceLocation,
    required String repositoryDirectory,
  }) async {
    final items = citations.evidence;
    final usedBy = citations.usedBy;
    if (items.isEmpty) {
      return ReverseEvidenceReport(
        total: 0,
        note: 'L’audit ne cite aucune preuve vérifiable.',
      );
    }
    final root = await resolveRepository(
      citations,
      sourceLocation: sourceLocation,
      repositoryDirectory: repositoryDirectory,
    );
    if (root == null) {
      return ReverseEvidenceReport(
        total: items.length,
        note: 'Aucun des fichiers cités n’a été trouvé près de l’audit : indique le dossier du code source (`repositoryDirectory`). Si l’audit est déjà dans le dépôt, ses preuves sont fausses.',
      );
    }

    final contents = <String, List<String>?>{};
    final issues = <ReverseEvidenceIssue>[];
    for (final item in items) {
      final problem = await _check(item, root, contents);
      if (problem == null) continue;
      issues.add(
        ReverseEvidenceIssue(
          evidence: item,
          problem: problem.$1,
          message: problem.$2,
          usedBy: (usedBy[item.id] ?? const <String>{}).take(10).toList(),
        ),
      );
    }
    issues.sort((a, b) {
      final byProblem = a.problem.index.compareTo(b.problem.index);
      return byProblem != 0
          ? byProblem
          : a.evidence.compactRef.compareTo(b.evidence.compactRef);
    });
    return ReverseEvidenceReport(
      total: items.length,
      repositoryDirectory: root,
      issues: issues,
    );
  }

  /// Dossier parent de l'audit qui contient le plus de fichiers cités.
  static Future<String?> _findRoot(
    List<ReverseSpecEvidence> items,
    String sourceLocation,
  ) async {
    var directory = Directory(sourceLocation).absolute;
    if (sourceLocation.trim().isEmpty || !await directory.exists()) return null;
    final paths = {for (final item in items) ?relativePath(item.path)}
        .take(200)
        .toList(growable: false);
    String? best;
    var bestHits = 0;
    for (var i = 0; i < _maxAncestors; i++) {
      final parent = directory.parent;
      if (parent.path == directory.path) break;
      directory = parent;
      var hits = 0;
      for (final path in paths) {
        if (await File(_join(directory.path, path)).exists()) hits++;
      }
      if (hits > bestHits) {
        best = directory.path;
        bestHits = hits;
      }
      if (hits == paths.length) break;
    }
    return best;
  }

  static Future<(ReverseEvidenceProblem, String)?> _check(
    ReverseSpecEvidence item,
    String root,
    Map<String, List<String>?> contents,
  ) async {
    final relative = relativePath(item.path, root: root);
    if (relative == null) {
      return (
        ReverseEvidenceProblem.fileMissing,
        'Chemin vide ou hors du dépôt : « ${item.path} ».',
      );
    }
    final path = _join(root, relative);
    final type = await FileSystemEntity.type(path);
    if (type == FileSystemEntityType.directory) return null;
    if (type == FileSystemEntityType.notFound) {
      return (
        ReverseEvidenceProblem.fileMissing,
        'Le fichier « $relative » n’existe pas dans le code source.',
      );
    }
    if (!contents.containsKey(path)) contents[path] = await _readLines(path);
    final lines = contents[path];
    if (lines == null) return null;

    final start = item.startLine;
    final end = item.endLine > 0 ? item.endLine : start;
    final symbolLines = _symbolLines(item.symbol, lines);
    if (symbolLines != null && symbolLines.isEmpty) {
      return (
        ReverseEvidenceProblem.symbolMissing,
        '« ${item.symbol} » n’apparaît pas dans « $relative ».',
      );
    }
    final found = symbolLines == null
        ? ''
        : ' « ${item.symbol} » se trouve ligne ${symbolLines.first}.';
    if (start > 0 && (start > lines.length || end > lines.length)) {
      return (
        ReverseEvidenceProblem.linesInvalid,
        'Lignes $start-$end citées, mais « $relative » n’en compte que ${lines.length}.$found',
      );
    }
    if (start > 0 && end < start) {
      return (
        ReverseEvidenceProblem.linesInvalid,
        'La ligne de fin ($end) précède la ligne de début ($start).$found',
      );
    }
    if (start > 0 &&
        symbolLines != null &&
        !symbolLines.any(
          (line) =>
              line >= start - _lineTolerance && line <= end + _lineTolerance,
        )) {
      return (
        ReverseEvidenceProblem.linesMismatch,
        '« ${item.symbol} » est absent des lignes $start-$end de « $relative ».$found',
      );
    }
    return null;
  }

  /// Lignes (à partir de 1) où figure [symbol], ou `null` s'il ne se prête pas
  /// à une recherche (vide ou simple phrase).
  static List<int>? _symbolLines(String symbol, List<String> lines) {
    final text = symbol.trim();
    if (text.isEmpty) return null;
    List<int> where(bool Function(String line) test) => [
      for (var i = 0; i < lines.length; i++)
        if (test(lines[i])) i + 1,
    ];
    final exact = where((line) => line.contains(text));
    if (exact.isNotEmpty) return exact;
    // `OrderService.submit()`, `Order#submit` ou `Order::submit` : seul le
    // dernier nom est écrit tel quel à l'endroit cité.
    final names = RegExp(
      r'[\p{L}_$][\p{L}\p{N}_$]*',
      unicode: true,
    ).allMatches(text.replaceAll(RegExp(r'\(.*$'), '')).map((m) => m[0]!);
    final qualified = !text
        .replaceAll(RegExp(r'\(.*$'), '')
        .trim()
        .contains(RegExp(r'\s'));
    if (names.isEmpty) return null;
    List<int> word(String name) {
      final pattern = RegExp(
        '(?<![\\p{L}\\p{N}_\$])${RegExp.escape(name)}(?![\\p{L}\\p{N}_\$])',
        unicode: true,
      );
      return where(pattern.hasMatch);
    }

    if (qualified) return word(names.last);
    // Libellé libre (`POST /orders`, `class Order`) : un seul nom suffit.
    final lines0 = <int>{
      for (final name in names)
        if (name.length > 2) ...word(name),
    }.toList()..sort();
    return lines0;
  }

  static Future<List<String>?> _readLines(String path) async {
    try {
      final file = File(path);
      if (await file.length() > _maxFileBytes) return null;
      return const LineSplitter().convert(
        utf8.decode(await file.readAsBytes(), allowMalformed: true),
      );
    } on FileSystemException {
      return null;
    }
  }

  /// Chemin relatif au dépôt, ou `null` s'il est vide ou en sort.
  static String? relativePath(String raw, {String root = ''}) {
    var path = raw.trim().replaceAll(r'\', '/');
    final base = root.replaceAll(r'\', '/');
    if (base.isNotEmpty &&
        path.toLowerCase().startsWith('${base.toLowerCase()}/')) {
      path = path.substring(base.length + 1);
    }
    if (RegExp(r'^[A-Za-z]:').hasMatch(path)) return null;
    final segments = path
        .split('/')
        .where((s) => s.isNotEmpty && s != '.')
        .toList(growable: false);
    if (segments.isEmpty || segments.contains('..')) return null;
    return segments.join('/');
  }

  static String _join(String root, String relative) =>
      '$root${Platform.pathSeparator}${relative.replaceAll('/', Platform.pathSeparator)}';
}

/// Catalogue et modèles immuables des 22 Design Patterns de développement
/// issus de Refactoring Guru (`https://refactoring.guru/design-patterns`),
/// structurés par catégorie (`Créationnels`, `Structurels`, `Comportementaux`)
/// et associables aux Use Cases CQRS et aux Sagas ([DesignPatternKind],
/// [AppliedDesignPattern]).
library;

import 'package:flutter/foundation.dart';

/// Catégorie GoF / Refactoring Guru d'un design pattern.
enum DesignPatternCategory {
  /// Patterns fournissant divers mécanismes de création d'objets.
  creational(
    label: 'Créationnels',
    subtitle: 'Mécanismes de création et d’instanciation d’objets',
  ),

  /// Patterns expliquant comment assembler objets et classes en structures flexibles.
  structural(
    label: 'Structurels',
    subtitle: 'Assemblage et composition flexible d’objets et de ports',
  ),

  /// Patterns dédiés aux algorithmes et à la répartition des responsabilités.
  behavioral(
    label: 'Comportementaux',
    subtitle: 'Algorithmes, orchestration et répartition des responsabilités',
  );

  const DesignPatternCategory({required this.label, required this.subtitle});

  /// Libellé court en français affiché dans l'interface.
  final String label;

  /// Sous-titre explicatif de la catégorie.
  final String subtitle;

  /// Désérialise une catégorie depuis son nom ou libellé.
  static DesignPatternCategory? tryParse(Object? raw) {
    if (raw is! String) return null;
    final norm = raw.trim().toLowerCase();
    for (final cat in DesignPatternCategory.values) {
      if (cat.name.toLowerCase() == norm || cat.label.toLowerCase() == norm) {
        return cat;
      }
    }
    if (norm.startsWith('creat')) return DesignPatternCategory.creational;
    if (norm.startsWith('struct')) return DesignPatternCategory.structural;
    if (norm.startsWith('behav') || norm.startsWith('comport')) {
      return DesignPatternCategory.behavioral;
    }
    return null;
  }
}

/// Les 22 Design Patterns du catalogue Refactoring Guru
/// (`https://refactoring.guru/design-patterns/catalog`).
enum DesignPatternKind {
  // Créationnels (5)
  factoryMethod(
    slug: 'factory-method',
    label: 'Factory Method',
    category: DesignPatternCategory.creational,
    summary:
        'Définit une interface pour créer un objet tout en laissant les implémentations décider de la classe concrète à instancier.',
  ),
  abstractFactory(
    slug: 'abstract-factory',
    label: 'Abstract Factory',
    category: DesignPatternCategory.creational,
    summary:
        'Permet de produire des familles d’objets liés ou dépendants sans spécifier leurs classes concrètes.',
  ),
  builder(
    slug: 'builder',
    label: 'Builder',
    category: DesignPatternCategory.creational,
    summary:
        'Construit des objets complexes étape par étape à partir du même processus de construction.',
  ),
  prototype(
    slug: 'prototype',
    label: 'Prototype',
    category: DesignPatternCategory.creational,
    summary:
        'Copie des objets existants sans rendre le code dépendant de leurs classes concrètes.',
  ),
  singleton(
    slug: 'singleton',
    label: 'Singleton',
    category: DesignPatternCategory.creational,
    summary:
        'Garantit qu’une classe ne possède qu’une seule instance tout en fournissant un point d’accès global.',
  ),

  // Structurels (7)
  adapter(
    slug: 'adapter',
    label: 'Adapter',
    category: DesignPatternCategory.structural,
    summary:
        'Permet à des objets ayant des interfaces incompatibles de collaborer (idéal pour les adaptateurs Ports & Adapters / ACL).',
  ),
  bridge(
    slug: 'bridge',
    label: 'Bridge',
    category: DesignPatternCategory.structural,
    summary:
        'Sépare une grande classe ou hiérarchie en deux dimensions indépendantes : abstraction et implémentation.',
  ),
  composite(
    slug: 'composite',
    label: 'Composite',
    category: DesignPatternCategory.structural,
    summary:
        'Compose des objets en structures arborescentes afin de manipuler feuilles et compositions de manière uniforme.',
  ),
  decorator(
    slug: 'decorator',
    label: 'Decorator',
    category: DesignPatternCategory.structural,
    summary:
        'Attache dynamiquement de nouveaux comportements à un objet (logging, cache, retry, métriques) via des wrappers.',
  ),
  facade(
    slug: 'facade',
    label: 'Facade',
    category: DesignPatternCategory.structural,
    summary:
        'Fournit une interface simplifiée et unifiée vers un sous-système complexe ou un ensemble de services.',
  ),
  flyweight(
    slug: 'flyweight',
    label: 'Flyweight',
    category: DesignPatternCategory.structural,
    summary:
        'Réduit l’empreinte mémoire en partageant l’état intrinsèque commun entre de nombreux objets similaires.',
  ),
  proxy(
    slug: 'proxy',
    label: 'Proxy',
    category: DesignPatternCategory.structural,
    summary:
        'Fournit un substitut ou intermédiaire contrôlant l’accès à un objet cible (contrôle d’accès, cache, lazy loading).',
  ),

  // Comportementaux (10)
  chainOfResponsibility(
    slug: 'chain-of-responsibility',
    label: 'Chain of Responsibility',
    category: DesignPatternCategory.behavioral,
    summary:
        'Fait circuler une requête le long d’une chaîne de handlers (validation, garde, enrichissement) qui la traitent ou la transmettent.',
  ),
  command(
    slug: 'command',
    label: 'Command',
    category: DesignPatternCategory.behavioral,
    summary:
        'Encapsule une requête en tant qu’objet autonome (file d’attente, journalisation, undo/rollback, CQRS).',
  ),
  iterator(
    slug: 'iterator',
    label: 'Iterator',
    category: DesignPatternCategory.behavioral,
    summary:
        'Parcourt les éléments d’une collection ou d’un flux sans exposer sa représentation interne.',
  ),
  mediator(
    slug: 'mediator',
    label: 'Mediator',
    category: DesignPatternCategory.behavioral,
    summary:
        'Réduit le couplage entre composants en centralisant leur communication à travers un médiateur (bus CQRS / orchestrateur).',
  ),
  memento(
    slug: 'memento',
    label: 'Memento',
    category: DesignPatternCategory.behavioral,
    summary:
        'Sauvegarde et restaure l’état antérieur d’un objet sans exposer ses détails internes (snapshots, compensation).',
  ),
  observer(
    slug: 'observer',
    label: 'Observer',
    category: DesignPatternCategory.behavioral,
    summary:
        'Met en place un mécanisme de souscription pour notifier plusieurs abonnés lors d’événements domaine.',
  ),
  state(
    slug: 'state',
    label: 'State',
    category: DesignPatternCategory.behavioral,
    summary:
        'Permet à un objet ou une Saga de modifier son comportement selon son état interne courant.',
  ),
  strategy(
    slug: 'strategy',
    label: 'Strategy',
    category: DesignPatternCategory.behavioral,
    summary:
        'Définit une famille d’algorithmes ou règles métier interchangeables encapsulés derrière une interface commune.',
  ),
  templateMethod(
    slug: 'template-method',
    label: 'Template Method',
    category: DesignPatternCategory.behavioral,
    summary:
        'Définit le squelette d’un algorithme et délègue certaines étapes spécifiques à des implémentations spécialisées.',
  ),
  visitor(
    slug: 'visitor',
    label: 'Visitor',
    category: DesignPatternCategory.behavioral,
    summary:
        'Sépare un traitement ou une exportation de la structure d’objets sur laquelle il opère.',
  );

  const DesignPatternKind({
    required this.slug,
    required this.label,
    required this.category,
    required this.summary,
  });

  /// Identifiant URL kebab-case sur Refactoring Guru (ex. `factory-method`).
  final String slug;

  /// Nom officiel du pattern sur Refactoring Guru (ex. `Factory Method`).
  final String label;

  /// Catégorie Refactoring Guru (`Créationnels`, `Structurels`, `Comportementaux`).
  final DesignPatternCategory category;

  /// Résumé fonctionnel et architectural en français.
  final String summary;

  /// URL de référence officielle sur Refactoring Guru.
  String get refactoringGuruUrl => 'https://refactoring.guru/design-patterns/$slug';

  /// Retourne tous les patterns appartenant à [category].
  static List<DesignPatternKind> byCategory(DesignPatternCategory category) =>
      <DesignPatternKind>[
        for (final p in DesignPatternKind.values)
          if (p.category == category) p,
      ];

  /// Tente de résoudre un [DesignPatternKind] depuis son nom Dart, son slug
  /// kebab-case, son libellé anglais ou une variante normalisée.
  static DesignPatternKind? tryParse(Object? raw) {
    if (raw is DesignPatternKind) return raw;
    if (raw is! String) return null;
    final trimmed = raw.trim();
    if (trimmed.isEmpty) return null;
    final canonical = trimmed.toLowerCase().replaceAll(RegExp(r'[\s_-]+'), '');
    for (final value in DesignPatternKind.values) {
      if (value.name.toLowerCase() == canonical ||
          value.slug.replaceAll('-', '') == canonical ||
          value.label.toLowerCase().replaceAll(' ', '') == canonical) {
        return value;
      }
    }
    return null;
  }

  /// Désérialise un [DesignPatternKind] ou lève une [FormatException].
  static DesignPatternKind fromJson(Object? raw) {
    final parsed = tryParse(raw);
    if (parsed == null) {
      throw FormatException('Design pattern Refactoring Guru inconnu : $raw');
    }
    return parsed;
  }
}

/// Association immuable d'un [DesignPatternKind] à un Use Case ou une Saga,
/// accompagnée d'une justification architecturale optionnelle ([rationale]).
@immutable
class AppliedDesignPattern {
  /// Crée une association de design pattern.
  const AppliedDesignPattern({required this.pattern, this.rationale = ''});

  /// Pattern Refactoring Guru sélectionné.
  final DesignPatternKind pattern;

  /// Précision optionnelle sur l'usage prévu dans ce Use Case ou cette Saga.
  final String rationale;

  /// Vérifie la validité de l'entrée.
  void validate() {
    // Tous les champs sont fortement typés ; aucune contrainte supplémentaire requise.
  }

  /// Copie modifiée.
  AppliedDesignPattern copyWith({
    DesignPatternKind? pattern,
    String? rationale,
  }) => AppliedDesignPattern(
    pattern: pattern ?? this.pattern,
    rationale: rationale ?? this.rationale,
  );

  /// Sérialise l'association en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'pattern': pattern.slug,
    if (rationale.trim().isNotEmpty) 'rationale': rationale.trim(),
  };

  /// Désérialise depuis une chaîne (`"strategy"` / `"Factory Method"`) ou une map
  /// (`{"pattern": "strategy", "rationale": "..."}`).
  factory AppliedDesignPattern.fromJson(Object? raw) {
    if (raw is String) {
      return AppliedDesignPattern(pattern: DesignPatternKind.fromJson(raw));
    }
    if (raw is Map) {
      final rawPattern =
          raw['pattern'] ?? raw['slug'] ?? raw['name'] ?? raw['kind'];
      final rationale =
          (raw['rationale'] ?? raw['reason'] ?? raw['note'] ?? raw['usage'])
              ?.toString()
              .trim() ??
          '';
      return AppliedDesignPattern(
        pattern: DesignPatternKind.fromJson(rawPattern),
        rationale: rationale,
      );
    }
    throw const FormatException('Entrée AppliedDesignPattern invalide.');
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppliedDesignPattern &&
          other.pattern == pattern &&
          other.rationale == rationale;

  @override
  int get hashCode => Object.hash(pattern, rationale);
}

/// Déduplique une liste de [AppliedDesignPattern] par [DesignPatternKind] en
/// conservant l'ordre initial et en privilégiant une justification non vide.
List<AppliedDesignPattern> deduplicateDesignPatterns(
  Iterable<AppliedDesignPattern> items,
) {
  final ordered = <DesignPatternKind, AppliedDesignPattern>{};
  for (final item in items) {
    final cleanRationale = item.rationale.trim();
    final existing = ordered[item.pattern];
    if (existing == null) {
      ordered[item.pattern] = AppliedDesignPattern(
        pattern: item.pattern,
        rationale: cleanRationale,
      );
    } else if (existing.rationale.isEmpty && cleanRationale.isNotEmpty) {
      ordered[item.pattern] = existing.copyWith(rationale: cleanRationale);
    }
  }
  return ordered.values.toList(growable: false);
}

/// Analyse tolérante d'une liste JSON (ou chaîne séparée par virgules) de patterns.
List<AppliedDesignPattern> parseAppliedDesignPatterns(Object? raw) {
  if (raw == null) return const <AppliedDesignPattern>[];
  if (raw is String) {
    final parts = raw
        .split(RegExp(r'[\r\n,]+'))
        .map((s) => s.trim())
        .where((s) => s.isNotEmpty);
    final parsed = <AppliedDesignPattern>[];
    for (final part in parts) {
      final kind = DesignPatternKind.tryParse(part);
      if (kind != null) {
        parsed.add(AppliedDesignPattern(pattern: kind));
      }
    }
    return deduplicateDesignPatterns(parsed);
  }
  if (raw is! List) return const <AppliedDesignPattern>[];
  final parsed = <AppliedDesignPattern>[];
  for (final entry in raw) {
    if (entry == null) continue;
    if (entry is String) {
      final kind = DesignPatternKind.tryParse(entry);
      if (kind != null) {
        parsed.add(AppliedDesignPattern(pattern: kind));
      }
      continue;
    }
    if (entry is Map) {
      final rawPattern =
          entry['pattern'] ?? entry['slug'] ?? entry['name'] ?? entry['kind'];
      final kind = DesignPatternKind.tryParse(rawPattern);
      if (kind == null) continue;
      final rationale =
          (entry['rationale'] ??
                  entry['reason'] ??
                  entry['note'] ??
                  entry['usage'])
              ?.toString()
              .trim() ??
          '';
      parsed.add(AppliedDesignPattern(pattern: kind, rationale: rationale));
    }
  }
  return deduplicateDesignPatterns(parsed);
}

/// Modèles immuables des documents éditables A4 / PDF de l'étape UX 4 ([UxDocumentSpec]).
///
/// Représente les éditions imprimables et exportables en PDF (factures, devis,
/// bons de livraison, contrats, rapports…) structurées en régions (`header`,
/// `body`, `footer`), liées aux objets métiers/attributs et prévisualisables
/// directement dans `SuperDesigner` (`A4PageConfig` / `EditorPageType.a4Document`).
library;

import 'package:flutter/foundation.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show A4Orientation;

import 'ux_screen_spec.dart';

/// Orientation de la feuille A4 d'un document UX.
enum UxDocumentOrientation {
  /// Format portrait (210 × 297 mm).
  portrait('Portrait'),

  /// Format paysage (297 × 210 mm).
  landscape('Paysage');

  /// Construit une orientation de document.
  const UxDocumentOrientation(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Convertit vers [A4Orientation] de `super_container_layout`.
  A4Orientation get toA4Orientation => switch (this) {
    UxDocumentOrientation.portrait => A4Orientation.portrait,
    UxDocumentOrientation.landscape => A4Orientation.landscape,
  };

  /// Résout une orientation depuis JSON ou un alias courant.
  static UxDocumentOrientation fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      if (norm == 'landscape' || norm == 'paysage' || norm == 'horizontal') {
        return UxDocumentOrientation.landscape;
      }
    }
    return UxDocumentOrientation.portrait;
  }
}

/// Région structurelle d'une feuille A4 dans un [UxDocumentSpec].
enum UxDocumentRegion {
  /// En-tête du document (émetteur, logo, références, destinataire).
  header('En-tête'),

  /// Corps principal (lignes d'articles, tableaux, détails, récapitulatifs).
  body('Corps du document'),

  /// Pied de page (totaux, mentions légales, signatures, conditions).
  footer('Pied de page & Mentions');

  /// Construit une région de document A4.
  const UxDocumentRegion(this.label);

  /// Libellé lisible en français.
  final String label;

  /// Zone cardinale `SuperLayout` correspondante sur la feuille A4.
  UxLayoutZoneName get toLayoutZone => switch (this) {
    UxDocumentRegion.header => UxLayoutZoneName.north,
    UxDocumentRegion.body => UxLayoutZoneName.center,
    UxDocumentRegion.footer => UxLayoutZoneName.south,
  };

  /// Résout une région depuis JSON ou un alias courant.
  static UxDocumentRegion fromJson(Object? raw) {
    if (raw is String) {
      final norm = raw.trim().toLowerCase();
      switch (norm) {
        case 'header':
        case 'entete':
        case 'en-tete':
        case 'en_tete':
        case 'north':
        case 'top':
          return UxDocumentRegion.header;
        case 'footer':
        case 'pied':
        case 'mentions':
        case 'south':
        case 'bottom':
          return UxDocumentRegion.footer;
        case 'body':
        case 'corps':
        case 'center':
        case 'main':
          return UxDocumentRegion.body;
      }
    }
    return UxDocumentRegion.body;
  }
}

/// Bloc sémantique placé dans l'une des régions (`header`, `body`, `footer`) d'un document A4.
@immutable
class UxDocumentSectionSpec {
  /// Construit une section immuable de document A4.
  UxDocumentSectionSpec({
    required this.id,
    this.region = UxDocumentRegion.body,
    required this.title,
    this.kind = UxWidgetKind.detailCard,
    this.businessObjectId = '',
    List<String> attributeNames = const <String>[],
    this.summary = '',
  }) : attributeNames = List<String>.unmodifiable(attributeNames);

  /// Identifiant unique de la section au sein du document.
  final String id;

  /// Région A4 occupée (`header`, `body`, `footer`).
  final UxDocumentRegion region;

  /// Titre de la section dans le document.
  final String title;

  /// Type de bloc visuel (`detailCard`, `dataTable`, `kpiRow`, `statusBanner`, …).
  final UxWidgetKind kind;

  /// Identifiant optionnel de l'objet métier lié (hérite de `primaryObjectId` si vide).
  final String businessObjectId;

  /// Noms des attributs métiers projetés dans cette section.
  final List<String> attributeNames;

  /// Précisions de mise en forme ou mentions attendues.
  final String summary;

  /// Vérifie les invariants de la section.
  void validate() {
    if (id.trim().isEmpty || title.trim().isEmpty) {
      throw const FormatException(
        'UxDocumentSectionSpec requiert un id et un titre non vides.',
      );
    }
  }

  /// Retourne une copie modifiée.
  UxDocumentSectionSpec copyWith({
    String? id,
    UxDocumentRegion? region,
    String? title,
    UxWidgetKind? kind,
    String? businessObjectId,
    List<String>? attributeNames,
    String? summary,
  }) => UxDocumentSectionSpec(
    id: id ?? this.id,
    region: region ?? this.region,
    title: title ?? this.title,
    kind: kind ?? this.kind,
    businessObjectId: businessObjectId ?? this.businessObjectId,
    attributeNames: attributeNames ?? this.attributeNames,
    summary: summary ?? this.summary,
  );

  /// Sérialise la section en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'region': region.name,
    'title': title,
    'kind': kind.name,
    'businessObjectId': businessObjectId,
    'attributeNames': attributeNames,
    'summary': summary,
  };

  /// Désérialise une section depuis JSON.
  factory UxDocumentSectionSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException(
        'UxDocumentSectionSpec doit être un objet JSON.',
      );
    }
    final section = UxDocumentSectionSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      region: UxDocumentRegion.fromJson(raw['region']),
      title: (raw['title'] as String?)?.trim() ?? '',
      kind: UxWidgetKind.fromJson(raw['kind']),
      businessObjectId: (raw['businessObjectId'] as String?)?.trim() ?? '',
      attributeNames: _readCleanStrings(raw['attributeNames']),
      summary: (raw['summary'] as String?)?.trim() ?? '',
    );
    section.validate();
    return section;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UxDocumentSectionSpec &&
          other.id == id &&
          other.region == region &&
          other.title == title &&
          other.kind == kind &&
          other.businessObjectId == businessObjectId &&
          listEquals(other.attributeNames, attributeNames) &&
          other.summary == summary;

  @override
  int get hashCode => Object.hash(
    id,
    region,
    title,
    kind,
    businessObjectId,
    Object.hashAll(attributeNames),
    summary,
  );
}

/// Spécification complète d'un modèle de document A4 / PDF (`DOC-xxx`).
@immutable
class UxDocumentSpec {
  /// Construit un modèle de document A4 immuable.
  UxDocumentSpec({
    required this.id,
    required this.code,
    required this.name,
    this.purpose = '',
    this.routeId = '',
    this.orientation = UxDocumentOrientation.portrait,
    this.defaultFileName = '',
    this.showPageNumbers = true,
    this.repeatHeaderFooter = true,
    this.primaryObjectId = '',
    List<String> personaIds = const <String>[],
    List<String> useCaseIds = const <String>[],
    List<String> requirementIds = const <String>[],
    List<String> businessRuleIds = const <String>[],
    List<UxDocumentSectionSpec>? sections,
  }) : personaIds = List<String>.unmodifiable(personaIds),
       useCaseIds = List<String>.unmodifiable(useCaseIds),
       requirementIds = List<String>.unmodifiable(requirementIds),
       businessRuleIds = List<String>.unmodifiable(businessRuleIds),
       sections = List<UxDocumentSectionSpec>.unmodifiable(
         sections ?? defaultSections(name: name, primaryObjectId: primaryObjectId),
       );

  /// Identifiant technique unique du document.
  final String id;

  /// Code normé du document (ex. `DOC-001`).
  final String code;

  /// Intitulé métier du document (ex. `Facture client`).
  final String name;

  /// Contexte d'émission et usage métier du document.
  final String purpose;

  /// Identifiant optionnel d'une route `a4Document` déclarée dans `UxNavigationSpec`.
  final String routeId;

  /// Orientation A4 (`portrait` ou `landscape`).
  final UxDocumentOrientation orientation;

  /// Nom de fichier PDF suggéré lors de l'export (ex. `facture.pdf`).
  final String defaultFileName;

  /// Affiche la numérotation `Page X / N` en bas des feuilles A4.
  final bool showPageNumbers;

  /// Répète l'en-tête et le pied de page sur les feuilles multiples.
  final bool repeatHeaderFooter;

  /// Identifiant de l'objet métier principal alimentant le document.
  final String primaryObjectId;

  /// Personas destinataires ou émetteurs de ce document.
  final List<String> personaIds;

  /// Capacités fonctionnelles rattachées.
  final List<String> useCaseIds;

  /// Exigences fonctionnelles (`EXF-xxx`) couvertes.
  final List<String> requirementIds;

  /// Règles de gestion (`RG-xxx` : calculs, mentions légales, conditions) appliquées.
  final List<String> businessRuleIds;

  /// Sections ordonnées réparties entre `header`, `body` et `footer`.
  final List<UxDocumentSectionSpec> sections;

  /// Construit le découpage initial standard d'un document A4 (En-tête, Corps, Pied).
  static List<UxDocumentSectionSpec> defaultSections({
    String name = 'Document',
    String primaryObjectId = '',
  }) => <UxDocumentSectionSpec>[
    UxDocumentSectionSpec(
      id: 'sec_header',
      region: UxDocumentRegion.header,
      title: 'En-tête & Références',
      kind: UxWidgetKind.detailCard,
      businessObjectId: primaryObjectId,
      summary: 'Émetteur, destinataire, référence et date d’émission',
    ),
    UxDocumentSectionSpec(
      id: 'sec_body',
      region: UxDocumentRegion.body,
      title: name.trim().isNotEmpty ? 'Détail — ${name.trim()}' : 'Corps & Lignes',
      kind: UxWidgetKind.dataTable,
      businessObjectId: primaryObjectId,
      summary: 'Tableau ou contenu principal du document',
    ),
    UxDocumentSectionSpec(
      id: 'sec_footer',
      region: UxDocumentRegion.footer,
      title: 'Totaux & Mentions légales',
      kind: UxWidgetKind.statusBanner,
      businessObjectId: primaryObjectId,
      summary: 'Récapitulatif chiffré, signatures et mentions réglementaires',
    ),
  ];

  /// Retourne les sections appartenant à [region].
  List<UxDocumentSectionSpec> sectionsForRegion(UxDocumentRegion region) =>
      sections.where((s) => s.region == region).toList(growable: false);

  /// Nom de fichier PDF effectif (garanti terminé par `.pdf`).
  String get effectiveFileName {
    final raw = defaultFileName.trim();
    if (raw.isNotEmpty) {
      return raw.toLowerCase().endsWith('.pdf') ? raw : '$raw.pdf';
    }
    final slug = name
        .trim()
        .toLowerCase()
        .replaceAll(RegExp(r'[àáâãäå]'), 'a')
        .replaceAll(RegExp(r'[ç]'), 'c')
        .replaceAll(RegExp(r'[èéêë]'), 'e')
        .replaceAll(RegExp(r'[ìíîï]'), 'i')
        .replaceAll(RegExp(r'[òóôõö]'), 'o')
        .replaceAll(RegExp(r'[ùúûü]'), 'u')
        .replaceAll(RegExp(r'[^a-z0-9_-]+'), '_')
        .replaceAll(RegExp(r'_+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    return '${slug.isEmpty ? 'document' : slug}.pdf';
  }

  /// Projette ce document en [UxScreenSpec] de pattern [UxScreenPattern.documentA4]
  /// afin de construire le layout des régions (`north`, `center`, `south`) dans `SuperDesigner`.
  UxScreenSpec toEquivalentScreenSpec() {
    final headerSlots = [
      for (final s in sectionsForRegion(UxDocumentRegion.header))
        UxZoneWidgetSlot(
          id: s.id,
          title: s.title,
          kind: s.kind,
          businessObjectId: s.businessObjectId,
          attributeNames: s.attributeNames,
          summary: s.summary,
        ),
    ];
    final bodySlots = [
      for (final s in sectionsForRegion(UxDocumentRegion.body))
        UxZoneWidgetSlot(
          id: s.id,
          title: s.title,
          kind: s.kind,
          businessObjectId: s.businessObjectId,
          attributeNames: s.attributeNames,
          summary: s.summary,
        ),
    ];
    final footerSlots = [
      for (final s in sectionsForRegion(UxDocumentRegion.footer))
        UxZoneWidgetSlot(
          id: s.id,
          title: s.title,
          kind: s.kind,
          businessObjectId: s.businessObjectId,
          attributeNames: s.attributeNames,
          summary: s.summary,
        ),
    ];

    return UxScreenSpec(
      id: id,
      code: code,
      name: name,
      purpose: purpose,
      routeId: routeId,
      pattern: UxScreenPattern.documentA4,
      primaryObjectId: primaryObjectId,
      personaIds: personaIds,
      useCaseIds: useCaseIds,
      requirementIds: requirementIds,
      zones: <UxScreenZoneSpec>[
        UxScreenZoneSpec(
          zone: UxLayoutZoneName.north,
          enabled: headerSlots.isNotEmpty,
          sizePx: 120,
          slots: headerSlots,
        ),
        UxScreenZoneSpec(
          zone: UxLayoutZoneName.center,
          enabled: true,
          slots: bodySlots.isNotEmpty
              ? bodySlots
              : <UxZoneWidgetSlot>[
                  UxZoneWidgetSlot(
                    id: 'slot_doc_body',
                    title: name,
                    kind: UxWidgetKind.detailCard,
                    businessObjectId: primaryObjectId,
                  ),
                ],
        ),
        UxScreenZoneSpec(
          zone: UxLayoutZoneName.south,
          enabled: footerSlots.isNotEmpty,
          sizePx: 96,
          slots: footerSlots,
        ),
      ],
    );
  }

  /// Vérifie les invariants du modèle de document.
  void validate() {
    if (id.trim().isEmpty || code.trim().isEmpty || name.trim().isEmpty) {
      throw const FormatException(
        'UxDocumentSpec requiert un id, un code et un nom non vides.',
      );
    }
    final sectionIds = <String>{};
    for (final s in sections) {
      s.validate();
      if (!sectionIds.add(s.id)) {
        throw FormatException(
          'Section de document dupliquée dans $code : ${s.id}',
        );
      }
    }
  }

  /// Retourne une copie modifiée.
  UxDocumentSpec copyWith({
    String? id,
    String? code,
    String? name,
    String? purpose,
    String? routeId,
    UxDocumentOrientation? orientation,
    String? defaultFileName,
    bool? showPageNumbers,
    bool? repeatHeaderFooter,
    String? primaryObjectId,
    List<String>? personaIds,
    List<String>? useCaseIds,
    List<String>? requirementIds,
    List<String>? businessRuleIds,
    List<UxDocumentSectionSpec>? sections,
  }) => UxDocumentSpec(
    id: id ?? this.id,
    code: code ?? this.code,
    name: name ?? this.name,
    purpose: purpose ?? this.purpose,
    routeId: routeId ?? this.routeId,
    orientation: orientation ?? this.orientation,
    defaultFileName: defaultFileName ?? this.defaultFileName,
    showPageNumbers: showPageNumbers ?? this.showPageNumbers,
    repeatHeaderFooter: repeatHeaderFooter ?? this.repeatHeaderFooter,
    primaryObjectId: primaryObjectId ?? this.primaryObjectId,
    personaIds: personaIds ?? this.personaIds,
    useCaseIds: useCaseIds ?? this.useCaseIds,
    requirementIds: requirementIds ?? this.requirementIds,
    businessRuleIds: businessRuleIds ?? this.businessRuleIds,
    sections: sections ?? this.sections,
  );

  /// Sérialise le document en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'id': id,
    'code': code,
    'name': name,
    'purpose': purpose,
    'routeId': routeId,
    'orientation': orientation.name,
    if (defaultFileName.trim().isNotEmpty)
      'defaultFileName': defaultFileName.trim(),
    'showPageNumbers': showPageNumbers,
    'repeatHeaderFooter': repeatHeaderFooter,
    'primaryObjectId': primaryObjectId,
    'personaIds': personaIds,
    'useCaseIds': useCaseIds,
    'requirementIds': requirementIds,
    'businessRuleIds': businessRuleIds,
    'sections': [for (final s in sections) s.toJson()],
  };

  /// Désérialise un document depuis JSON.
  factory UxDocumentSpec.fromJson(Object? raw) {
    if (raw is! Map) {
      throw const FormatException('UxDocumentSpec doit être un objet JSON.');
    }
    final parsedSections = <UxDocumentSectionSpec>[];
    final seenIds = <String>{};
    if (raw['sections'] is List) {
      for (final item in raw['sections'] as List) {
        var sec = UxDocumentSectionSpec.fromJson(item);
        if (!seenIds.add(sec.id)) {
          var suffix = 2;
          while (!seenIds.add('${sec.id}_$suffix')) {
            suffix++;
          }
          sec = sec.copyWith(id: '${sec.id}_$suffix');
        }
        parsedSections.add(sec);
      }
    }
    final name = (raw['name'] as String?)?.trim() ?? '';
    final primaryObjectId = (raw['primaryObjectId'] as String?)?.trim() ?? '';
    final doc = UxDocumentSpec(
      id: (raw['id'] as String?)?.trim() ?? '',
      code: (raw['code'] as String?)?.trim() ?? '',
      name: name,
      purpose: (raw['purpose'] as String?)?.trim() ?? '',
      routeId: (raw['routeId'] as String?)?.trim() ?? '',
      orientation: UxDocumentOrientation.fromJson(raw['orientation']),
      defaultFileName: (raw['defaultFileName'] as String?)?.trim() ?? '',
      showPageNumbers: raw['showPageNumbers'] as bool? ?? true,
      repeatHeaderFooter: raw['repeatHeaderFooter'] as bool? ?? true,
      primaryObjectId: primaryObjectId,
      personaIds: _readCleanStrings(raw['personaIds']),
      useCaseIds: _readCleanStrings(raw['useCaseIds']),
      requirementIds: _readCleanStrings(raw['requirementIds']),
      businessRuleIds: _readCleanStrings(raw['businessRuleIds']),
      sections: raw['sections'] is List
          ? parsedSections
          : defaultSections(name: name, primaryObjectId: primaryObjectId),
    );
    doc.validate();
    return doc;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is UxDocumentSpec &&
          other.id == id &&
          other.code == code &&
          other.name == name &&
          other.purpose == purpose &&
          other.routeId == routeId &&
          other.orientation == orientation &&
          other.defaultFileName == defaultFileName &&
          other.showPageNumbers == showPageNumbers &&
          other.repeatHeaderFooter == repeatHeaderFooter &&
          other.primaryObjectId == primaryObjectId &&
          listEquals(other.personaIds, personaIds) &&
          listEquals(other.useCaseIds, useCaseIds) &&
          listEquals(other.requirementIds, requirementIds) &&
          listEquals(other.businessRuleIds, businessRuleIds) &&
          listEquals(other.sections, sections);

  @override
  int get hashCode => Object.hash(
    id,
    code,
    name,
    purpose,
    routeId,
    orientation,
    defaultFileName,
    showPageNumbers,
    repeatHeaderFooter,
    primaryObjectId,
    Object.hashAll(personaIds),
    Object.hashAll(useCaseIds),
    Object.hashAll(requirementIds),
    Object.hashAll(businessRuleIds),
    Object.hashAll(sections),
  );
}

List<String> _readCleanStrings(Object? raw) {
  if (raw is! List) return const <String>[];
  final seen = <String>{};
  final result = <String>[];
  for (final item in raw) {
    if (item is String) {
      final trimmed = item.trim();
      if (trimmed.isNotEmpty && seen.add(trimmed)) {
        result.add(trimmed);
      }
    }
  }
  return result;
}

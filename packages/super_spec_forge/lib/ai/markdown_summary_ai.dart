/// Modèles, extraction de sections et générateur de prompts IA pour résumer
/// un document Markdown affiché dans le visualiseur ([MarkdownSummaryStyle],
/// [MarkdownSummaryLength], [MarkdownSummaryPrism], [MarkdownDocumentSection],
/// [MarkdownSummaryOptions], [MarkdownSummaryAi]).
library;

import 'package:flutter/foundation.dart';

import '../models/spec_forge_prism.dart';

/// Style éditorial demandé pour le résumé du document Markdown.
enum MarkdownSummaryStyle {
  /// Synthèse exécutive centrée sur les enjeux, messages clés et décisions.
  executive(
    id: 'executive',
    label: 'Synthèse exécutive',
    description: 'Enjeux clés, points saillants, décisions attendues et risques',
    promptGuidance:
        'Rédige une synthèse exécutive : commence par un résumé TL;DR en 2 à 3 '
        'phrases, puis présente les enjeux majeurs, les points clés à retenir, '
        'les décisions attendues et les risques principaux sous forme de listes '
        'concises.',
  ),

  /// Résumé structuré reprenant l'ossature du document section par section.
  structured(
    id: 'structured',
    label: 'Structuré',
    description: 'Synthèse fidèle section par section avec tableaux et puces',
    promptGuidance:
        'Rédige un résumé structuré qui reprend les grands axes du document '
        'dans l’ordre logique, avec des sous-titres clairs, des listes à puces '
        'synthétiques et, lorsque pertinent, un tableau récapitulatif.',
  ),

  /// Focus arbitrages, décisions, risques, hypothèses et zones d'ombre.
  decisionsRisks(
    id: 'decisions_risks',
    label: 'Décisions & risques',
    description: 'Arbitrages, hypothèses, dépendances, risques et points ouverts',
    promptGuidance:
        'Concentre le résumé sur les décisions prises ou à arbitrer, les '
        'hypothèses structurantes, les contraintes fortes, les dépendances, '
        'les risques identifiés et les points ouverts à lever.',
  ),

  /// Plan d'action opérationnel et checklist de mise en œuvre.
  actionPlan(
    id: 'action_plan',
    label: 'Plan d’action',
    description: 'Actions concrètes, livrables attendus, prérequis et checklist',
    promptGuidance:
        'Transforme le contenu en plan d’action pragmatique : objectifs '
        'opérationnels, étapes séquencées, livrables concrets, prérequis et '
        'checklist vérifiable (`- [ ] ...`).',
  ),

  /// Plan de présentation / pitch prêt pour des diapositives.
  pitchSlides(
    id: 'pitch_slides',
    label: 'Pitch / Slides',
    description: 'Trame de présentation en diapositives courtes et percutantes',
    promptGuidance:
        'Structure le résumé en trame de présentation (5 à 10 diapositives '
        'numérotées `## Slide N — Titre`) avec un message clé par slide et '
        '3 à 4 puces courtes maximum par slide.',
  );

  const MarkdownSummaryStyle({
    required this.id,
    required this.label,
    required this.description,
    required this.promptGuidance,
  });

  /// Identifiant stable.
  final String id;

  /// Libellé court affiché dans le sélecteur.
  final String label;

  /// Description synthétique du rendu attendu.
  final String description;

  /// Directive injectée dans le prompt IA.
  final String promptGuidance;
}

/// Longueur cible du résumé Markdown.
enum MarkdownSummaryLength {
  /// Résumé ultra-court (~5 à 10 lignes).
  ultraShort(
    id: 'ultra_short',
    label: 'Ultra-court',
    description: 'Essentiel en ~5 à 10 lignes / 150 mots max',
    promptGuidance:
        'Format ultra-court : 5 à 10 lignes maximum (environ 120 à 180 mots), '
        'uniquement les informations indispensables.',
  ),

  /// Résumé concis (~1 page lisible en 2 minutes).
  concise(
    id: 'concise',
    label: 'Concis (1 page)',
    description: 'Équilibré, lisible en ~2 minutes (~300 à 600 mots)',
    promptGuidance:
        'Format concis (équivalent d’une page, environ 300 à 600 mots) : va '
        'droit à l’essentiel tout en préservant les éléments structurants.',
  ),

  /// Synthèse approfondie conservant les détails et chiffres clés.
  detailed(
    id: 'detailed',
    label: 'Approfondi',
    description: 'Synthèse riche conservant chiffres, règles et nuances clés',
    promptGuidance:
        'Format approfondi (environ 700 à 1200 mots) : synthétise sans perdre '
        'les règles clés, chiffres, acteurs, contrats ou nuances majeures.',
  );

  const MarkdownSummaryLength({
    required this.id,
    required this.label,
    required this.description,
    required this.promptGuidance,
  });

  /// Identifiant stable.
  final String id;

  /// Libellé court affiché dans le sélecteur.
  final String label;

  /// Description synthétique.
  final String description;

  /// Directive injectée dans le prompt IA.
  final String promptGuidance;
}

/// Prisme (angle métier / technique) adopté pour rédiger le résumé.
enum MarkdownSummaryPrism {
  /// Prisme Direction / Sponsor orienté valeur, ROI, risques et arbitrages.
  executiveSponsor(
    id: 'executive_sponsor',
    label: 'Direction / Sponsor',
    description: 'Enjeux business, valeur, budget/délais et arbitrages',
    promptGuidance:
        'Adopte le prisme Direction / Sponsor : mets l’accent sur la valeur '
        'métier, le périmètre, les bénéfices, les risques, le budget/TCO et '
        'les décisions de gouvernance, sans jargon technique superflu.',
  ),

  /// Prisme Product (PO / BA) orienté utilisateurs, besoins et règles métier.
  product(
    id: 'product',
    label: 'Product',
    description: 'Personas, valeur métier, fonctionnalités, règles et priorités',
    promptGuidance:
        'Adopte le prisme Product (PO / Business Analyst) : mets en avant les '
        'personas, les problèmes résolus, les fonctionnalités prioritaires, '
        'les parcours, les règles métier et les critères de succès.',
  ),

  /// Prisme UX / UI orienté expérience, parcours et écrans.
  ux(
    id: 'ux',
    label: 'UX / UI',
    description: 'Parcours utilisateurs, écrans, ergonomie et interactions',
    promptGuidance:
        'Adopte le prisme UX / UI Designer : concentre-toi sur les personas, '
        'les parcours utilisateurs, l’architecture d’information, les écrans, '
        'les points de friction et les exigences d’ergonomie.',
  ),

  /// Prisme Architect orienté domaines, contrats, sécurité et compromis.
  architect(
    id: 'architect',
    label: 'Architect',
    description: 'Urbanisation, domaines DDD, contrats, sécurité et ADR',
    promptGuidance:
        'Adopte le prisme Architecte logiciel : souligne l’architecture, les '
        'Bounded Contexts / domaines, les flux et contrats d’interface, les '
        'exigences non fonctionnelles, la sécurité, les compromis et les ADR.',
  ),

  /// Prisme Dev orienté modèles, règles techniques, API et implémentation.
  dev(
    id: 'dev',
    label: 'Dev',
    description: 'Modèles de données, invariants, API, cas limites et build',
    promptGuidance:
        'Adopte le prisme Développeur : mets en lumière les entités et '
        'modèles de données, les règles de validation, les endpoints/événements, '
        'les cas limites, la stack et les points d’attention d’implémentation.',
  ),

  /// Prisme QA orienté testabilité, critères d'acceptation et risques qualité.
  qa(
    id: 'qa',
    label: 'QA / Test',
    description: 'Scénarios critiques, critères d’acceptation et cas limites',
    promptGuidance:
        'Adopte le prisme QA / Testeur : focalise sur les critères '
        'd’acceptation, les scénarios nominaux et d’erreur, les cas limites, '
        'les données de test et les risques de régression.',
  ),

  /// Prisme neutre et polyvalent.
  general(
    id: 'general',
    label: 'Polyvalent',
    description: 'Équilibre neutre entre métier, produit et technique',
    promptGuidance:
        'Adopte un prisme polyvalent et équilibré, compréhensible à la fois '
        'par les profils produit/métier et les profils techniques.',
  );

  const MarkdownSummaryPrism({
    required this.id,
    required this.label,
    required this.description,
    required this.promptGuidance,
  });

  /// Identifiant stable.
  final String id;

  /// Libellé court affiché dans le sélecteur.
  final String label;

  /// Description synthétique.
  final String description;

  /// Directive injectée dans le prompt IA.
  final String promptGuidance;

  /// Convertit un [SpecForgeRole] actif de l'application en [MarkdownSummaryPrism].
  static MarkdownSummaryPrism fromSpecForgeRole(SpecForgeRole role) =>
      switch (role) {
        SpecForgeRole.product => MarkdownSummaryPrism.product,
        SpecForgeRole.architect => MarkdownSummaryPrism.architect,
        SpecForgeRole.dev => MarkdownSummaryPrism.dev,
      };
}

/// Section extraite d'un document Markdown (titre H1/H2 et son contenu).
@immutable
class MarkdownDocumentSection {
  /// Crée une section de document Markdown.
  const MarkdownDocumentSection({
    required this.id,
    required this.title,
    required this.level,
    required this.content,
    required this.lineCount,
  });

  /// Identifiant unique de la section au sein du document.
  final String id;

  /// Titre nettoyé de la section (sans les `#`).
  final String title;

  /// Niveau de titre Markdown (`1` ou `2`).
  final int level;

  /// Contenu Markdown complet de cette section (titre inclus).
  final String content;

  /// Nombre de lignes couvertes par la section.
  final int lineCount;

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MarkdownDocumentSection &&
          other.id == id &&
          other.title == title &&
          other.level == level &&
          other.content == content &&
          other.lineCount == lineCount;

  @override
  int get hashCode => Object.hash(id, title, level, content, lineCount);
}

/// Paramètres immuables configurés par l'utilisateur pour résumer un document.
@immutable
class MarkdownSummaryOptions {
  /// Crée une configuration de résumé Markdown.
  MarkdownSummaryOptions({
    this.style = MarkdownSummaryStyle.executive,
    this.length = MarkdownSummaryLength.concise,
    this.prism = MarkdownSummaryPrism.architect,
    this.detailLevel = SpecForgeInfoLevel.normal,
    this.includeMermaid = false,
    Set<String> selectedSectionIds = const <String>{},
    this.customInstructions = '',
  }) : selectedSectionIds = Set<String>.unmodifiable(selectedSectionIds);

  /// Construit des options par défaut pré-calibrées sur [prism] s'il est fourni.
  factory MarkdownSummaryOptions.fromPrism(SpecForgePrism? prism) {
    final active = prism ?? SpecForgePrism.defaultPrism;
    return MarkdownSummaryOptions(
      prism: MarkdownSummaryPrism.fromSpecForgeRole(active.role),
      detailLevel: active.infoLevel,
    );
  }

  /// Style éditorial du résumé.
  final MarkdownSummaryStyle style;

  /// Longueur cible du résumé.
  final MarkdownSummaryLength length;

  /// Prisme métier / technique retenu.
  final MarkdownSummaryPrism prism;

  /// Niveau de détail technique / métier (`Light`, `Normal`, `Expert`).
  final SpecForgeInfoLevel detailLevel;

  /// Indique si l'IA doit inclure un diagramme Mermaid synthétique si pertinent.
  final bool includeMermaid;

  /// Identifiants des sections choisies ; vide signifie « Tout le document ».
  final Set<String> selectedSectionIds;

  /// Consignes complémentaires libres.
  final String customInstructions;

  /// Vrai si l'intégralité du document est incluse.
  bool get coversWholeDocument => selectedSectionIds.isEmpty;

  /// Résumé compact des options pour l'en-tête / badge de progression.
  String get compactDescription {
    final scope = coversWholeDocument
        ? 'Document complet'
        : '${selectedSectionIds.length} section(s)';
    return '${style.label} · ${prism.label} · ${detailLevel.label} · ${length.label} · $scope';
  }

  /// Retourne une copie modifiée.
  MarkdownSummaryOptions copyWith({
    MarkdownSummaryStyle? style,
    MarkdownSummaryLength? length,
    MarkdownSummaryPrism? prism,
    SpecForgeInfoLevel? detailLevel,
    bool? includeMermaid,
    Set<String>? selectedSectionIds,
    String? customInstructions,
  }) => MarkdownSummaryOptions(
    style: style ?? this.style,
    length: length ?? this.length,
    prism: prism ?? this.prism,
    detailLevel: detailLevel ?? this.detailLevel,
    includeMermaid: includeMermaid ?? this.includeMermaid,
    selectedSectionIds: selectedSectionIds ?? this.selectedSectionIds,
    customInstructions: customInstructions ?? this.customInstructions,
  );

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is MarkdownSummaryOptions &&
          other.style == style &&
          other.length == length &&
          other.prism == prism &&
          other.detailLevel == detailLevel &&
          other.includeMermaid == includeMermaid &&
          setEquals(other.selectedSectionIds, selectedSectionIds) &&
          other.customInstructions == customInstructions;

  @override
  int get hashCode => Object.hash(
    style,
    length,
    prism,
    detailLevel,
    includeMermaid,
    Object.hashAllUnordered(selectedSectionIds),
    customInstructions,
  );
}

/// Utilitaires d'extraction de sections et de construction de prompts IA
/// pour le résumé d'un document Markdown.
abstract final class MarkdownSummaryAi {
  /// Instruction système dédiée à la synthèse de documents Markdown.
  static const String systemInstruction = r'''
Tu es un analyste senior et rédacteur technique expert en synthèse de dossiers de spécification, d’architecture, d’UX, de QA et d’audit logiciel.

Ta mission : produire un résumé clair, fidèle et immédiatement exploitable au format Markdown GFM (GitHub Flavored Markdown), strictement calibré selon le style, la longueur, le prisme et le périmètre demandés par l’utilisateur.

RÈGLES STRICTES :
1. Réponds EXCLUSIVEMENT en français et renvoie UNIQUEMENT le document Markdown final (aucun texte conversationnel avant ou après, aucune enveloppe JSON, ne mets PAS le document entier dans un bloc ```markdown).
2. Commence par un titre `# <Titre synthétique>` suivi d’une citation courte (`> ...`) rappelant le prisme et le périmètre du résumé.
3. Reste strictement fidèle au contenu source fourni : n’invente jamais de chiffres, de règles métier, d’acteurs, d’API ou de décisions absents du document. Si une information importante manque dans le source, signale-le sobrement dans une alerte `> [!NOTE]` ou une puce « Point non précisé dans le document ».
4. Utilise des listes concises, des tableaux Markdown compacts et, si pertinent, des encadrés d’alerte GFM (`> [!IMPORTANT]`, `> [!WARNING]`, `> [!NOTE]`).
5. N’inclus un bloc ```mermaid que si l’utilisateur l’a explicitement demandé et que cela apporte une réelle clarté synthétique.
''';

  static final RegExp _fencePattern = RegExp(r'^\s*(`{3,}|~{3,})');
  static final RegExp _headingPattern = RegExp(r'^(#{1,2})\s+(.+?)\s*#*\s*$');

  /// Extrait les sections principales (`##`, ou `#` s'il n'y a pas de `##`)
  /// d'un document [markdown] en ignorant les blocs de code clôturés.
  static List<MarkdownDocumentSection> extractSections(String markdown) {
    final normalized = markdown.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    final headings = <({int lineIndex, int level, String title})>[];

    String? activeFenceChar;
    var activeFenceLen = 0;

    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];
      final fenceMatch = _fencePattern.firstMatch(line);
      if (fenceMatch != null) {
        final marker = fenceMatch.group(1)!;
        final char = marker[0];
        if (activeFenceChar == null) {
          activeFenceChar = char;
          activeFenceLen = marker.length;
        } else if (activeFenceChar == char && marker.length >= activeFenceLen) {
          activeFenceChar = null;
          activeFenceLen = 0;
        }
        continue;
      }
      if (activeFenceChar != null) continue;

      final headingMatch = _headingPattern.firstMatch(line);
      if (headingMatch != null) {
        final level = headingMatch.group(1)!.length;
        final title = headingMatch.group(2)!.trim();
        if (title.isNotEmpty) {
          headings.add((lineIndex: i, level: level, title: title));
        }
      }
    }

    if (headings.isEmpty) return const <MarkdownDocumentSection>[];

    final hasLevel2 = headings.any((h) => h.level == 2);
    // Quand le document possède un titre H1 unique suivi de sections H2,
    // on expose les H2 (les vraies parties du document) afin d'éviter un H1
    // englobant redondant avec « Tout le document ».
    final selectedHeadings = hasLevel2
        ? headings.where((h) => h.level == 2).toList()
        : headings;

    final result = <MarkdownDocumentSection>[];
    for (var idx = 0; idx < selectedHeadings.length; idx++) {
      final current = selectedHeadings[idx];
      final start = current.lineIndex;
      var end = lines.length;
      if (idx + 1 < selectedHeadings.length) {
        end = selectedHeadings[idx + 1].lineIndex;
      }
      // S'arrêter également avant un éventuel H1 suivant si l'on découpe en H2.
      if (hasLevel2) {
        for (var j = start + 1; j < end; j++) {
          final nextH1 = headings.any((h) => h.lineIndex == j && h.level == 1);
          if (nextH1) {
            end = j;
            break;
          }
        }
      }
      final sectionLines = lines.sublist(start, end);
      final content = sectionLines.join('\n').trim();
      result.add(
        MarkdownDocumentSection(
          id: 'sec_$idx',
          title: current.title,
          level: current.level,
          content: content,
          lineCount: sectionLines.length,
        ),
      );
    }
    return List<MarkdownDocumentSection>.unmodifiable(result);
  }

  /// Filtre [markdown] pour ne conserver que les sections dont l'`id` figure
  /// dans [selectedSectionIds]. Si [selectedSectionIds] est vide ou ne matche
  /// aucune section, retourne [markdown] tel quel.
  static String filterMarkdownForSections(
    String markdown,
    Set<String> selectedSectionIds,
  ) {
    if (selectedSectionIds.isEmpty) return markdown;
    final sections = extractSections(markdown);
    if (sections.isEmpty) return markdown;
    final kept = sections
        .where((s) => selectedSectionIds.contains(s.id))
        .toList();
    if (kept.isEmpty) return markdown;

    final normalized = markdown.replaceAll('\r\n', '\n');
    final lines = normalized.split('\n');
    // Préserver le premier titre H1 éventuel en tête pour le contexte.
    String? docTitle;
    for (final line in lines) {
      final trimmed = line.trim();
      if (trimmed.startsWith('# ') && !trimmed.startsWith('## ')) {
        docTitle = trimmed;
        break;
      }
    }

    final buffer = StringBuffer();
    if (docTitle != null && !kept.first.content.startsWith(docTitle)) {
      buffer
        ..writeln(docTitle)
        ..writeln();
    }
    for (var i = 0; i < kept.length; i++) {
      if (i > 0) buffer.writeln('\n---\n');
      buffer.writeln(kept[i].content);
    }
    return buffer.toString().trim();
  }

  /// Construit le prompt utilisateur envoyé au modèle IA pour résumer [markdown].
  static String buildPrompt({
    required String title,
    required String markdown,
    required MarkdownSummaryOptions options,
  }) {
    final sections = extractSections(markdown);
    final selectedSections = options.coversWholeDocument
        ? const <MarkdownDocumentSection>[]
        : sections
            .where((s) => options.selectedSectionIds.contains(s.id))
            .toList();
    final effectiveMarkdown = options.coversWholeDocument
        ? markdown
        : filterMarkdownForSections(markdown, options.selectedSectionIds);

    final detailGuidance = switch (options.detailLevel) {
      SpecForgeInfoLevel.light =>
        'Niveau d’information Light : vocabulaire très accessible, synthèse '
            'épurée centrée sur l’essentiel sans surcharge technique.',
      SpecForgeInfoLevel.normal =>
        'Niveau d’information Normal : bon équilibre entre synthèse lisible '
            'et détails opérationnels clés.',
      SpecForgeInfoLevel.expert =>
        'Niveau d’information Expert : terminologie précise, conservation des '
            'identifiants/contraintes/invariants et arbitrages fins pertinents.',
    };

    final buffer = StringBuffer()
      ..writeln('Résume le document Markdown suivant selon les paramètres ci-dessous.')
      ..writeln()
      ..writeln('=== PARAMÈTRES DU RÉSUMÉ ===')
      ..writeln('- Titre du document source : $title')
      ..writeln(
        '- Style demandé : ${options.style.label} — ${options.style.promptGuidance}',
      )
      ..writeln(
        '- Longueur cible : ${options.length.label} — ${options.length.promptGuidance}',
      )
      ..writeln(
        '- Prisme (audience) : ${options.prism.label} — ${options.prism.promptGuidance}',
      )
      ..writeln('- Niveau de détail : ${options.detailLevel.label} — $detailGuidance')
      ..writeln(
        '- Diagramme Mermaid : ${options.includeMermaid ? 'Oui — inclus un diagramme Mermaid synthétique (flowchart ou sequenceDiagram) s’il éclaire réellement la compréhension.' : 'Non — n’inclus pas de diagramme Mermaid.'}',
      );

    if (selectedSections.isEmpty) {
      buffer.writeln('- Périmètre : Tout le document.');
    } else {
      buffer.writeln(
        '- Périmètre ciblé (${selectedSections.length} section(s) sélectionnée(s)) : '
        '${selectedSections.map((s) => s.title).join(' ; ')}.',
      );
    }

    final custom = options.customInstructions.trim();
    if (custom.isNotEmpty) {
      buffer
        ..writeln()
        ..writeln('=== CONSIGNES COMPLÉMENTAIRES ===')
        ..writeln(custom);
    }

    buffer
      ..writeln()
      ..writeln('=== DOCUMENT SOURCE (MARKDOWN) ===')
      ..writeln(effectiveMarkdown.trim());

    return buffer.toString();
  }

  /// Construit un prompt autonome complet (consignes système + demande + source)
  /// destiné à être copié dans le presse-papiers pour une IA externe.
  static String buildCopyablePrompt({
    required String title,
    required String markdown,
    required MarkdownSummaryOptions options,
    String? systemInstructionOverride,
  }) =>
      '${(systemInstructionOverride ?? systemInstruction).trim()}\n\n'
      '---\n\n'
      '${buildPrompt(title: title, markdown: markdown, options: options)}';

  /// Nettoie une sortie brute renvoyée par un LLM en retirant d'éventuelles
  /// barrières ```` ```markdown ... ``` ```` englobantes.
  static String sanitizeSummaryMarkdown(String raw) {
    var trimmed = raw.trim();
    final fenced = RegExp(
      r'^```(?:markdown|md)?\s*\r?\n([\s\S]*?)\r?\n```\s*$',
      caseSensitive: false,
    ).firstMatch(trimmed);
    if (fenced != null) {
      trimmed = fenced.group(1)!.trim();
    }
    return trimmed;
  }
}

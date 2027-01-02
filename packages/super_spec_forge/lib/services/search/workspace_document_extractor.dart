/// Extracteur déterministe de fragments indexables pour tout le workspace
/// `super_spec_forge` ([WorkspaceDocumentExtractor]).
///
/// Convertit chaque source de vérité Git (projets, features — y compris
/// étapes BDD, documents et routes UX, clôtures —, briefs chunkés par lignes,
/// domaines/services/capabilities/modèles Design, Value Objects, points
/// d'entrée/sorties, use cases, sagas, design front, architecture métier
/// (bounded contexts, context map, capacités, fonctions, produits, chaînes de
/// valeur, processus, C4), ADR, glossaire d'entreprise et demandes/tâches Run)
/// en [HybridDocumentChunk] munis
/// d'une empreinte stable permettant la synchronisation incrémentale sans
/// re-vectoriser l'existant.
library;

import 'dart:convert';

import '../../models/architecture_decision_record.dart';
import '../../models/business_object_spec.dart';
import '../../models/company_glossary.dart';
import '../../models/context_map_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/domain_inbound_endpoints.dart';
import '../../models/domain_outbound_mappings.dart';
import '../../models/hybrid_search_models.dart';
import '../../models/run/run_recurring_task.dart';
import '../../models/spec_forge_project.dart';
import '../../models/value_object_spec.dart';
import '../brief_document_structure_extractor.dart';
import '../feature_object_sync_engine.dart';

/// Convertit les artefacts persistés d'un workspace en [HybridDocumentChunk].
abstract final class WorkspaceDocumentExtractor {
  /// Clé logique du catalogue Design (domaines, services, capabilities, contrats, VOs).
  static const String domainsSourceKey = 'domains';

  /// Clé logique du registre ADR.
  static const String adrsSourceKey = 'adrs';

  /// Clé logique du glossaire d'entreprise.
  static const String glossarySourceKey = 'glossary';

  /// Clé logique du catalogue Run (demandes + tâches récurrentes).
  static const String runSourceKey = 'run';

  /// Clé logique d'un projet SpecForge.
  static String projectSourceKey(String projectId) => 'project:$projectId';

  /// Taille cible (en caractères) d'un chunk de document de brief texte.
  static const int briefChunkTargetChars = 1400;

  /// Recouvrement (en lignes) entre deux chunks consécutifs d'un même document de brief.
  static const int briefChunkOverlapLines = 4;

  static final RegExp _mdHeadingRegex = RegExp(r'^(#{1,3})\s+(.+?)\s*#*$');

  /// Calcule une empreinte hexadécimale déterministe (FNV-1a double 32 bits) pour [input].
  static String fingerprintText(String input) {
    final bytes = utf8.encode(input);
    var h1 = 0x811c9dc5;
    var h2 = 0x811c9dc5 ^ 0x9e3779b9;
    for (var i = 0; i < bytes.length; i++) {
      final b = bytes[i];
      h1 ^= b;
      h1 = (h1 * 0x01000193) & 0xffffffff;
      h2 ^= (b ^ (i & 0xff));
      h2 = (h2 * 0x01000193) & 0xffffffff;
    }
    final p1 = h1.toRadixString(16).padLeft(8, '0');
    final p2 = h2.toRadixString(16).padLeft(8, '0');
    return '$p1$p2:${bytes.length}';
  }

  /// Extrait tous les fragments d'un [SpecForgeProject] (toutes initiatives,
  /// toutes features non archivées ou archivées, plus les documents de brief).
  static List<HybridDocumentChunk> extractProject(
    SpecForgeProject project, {
    DomainCatalog? domainCatalog,
  }) {
    final out = <HybridDocumentChunk>[];
    final src = projectSourceKey(project.id);
    final projId = project.id;
    final projName = project.name;

    void emit({
      required String docId,
      required HybridEntityKind kind,
      required String entityId,
      required String title,
      required String body,
      String code = '',
      String featureId = '',
      String featureName = '',
      String domainId = '',
      String domainName = '',
      Map<String, Object?> metadata = const <String, Object?>{},
    }) {
      final cleanTitle = title.trim();
      final cleanBody = body.trim();
      if (cleanTitle.isEmpty && cleanBody.isEmpty) return;
      final fp = fingerprintText(
        '${kind.id}|$code|$cleanTitle|$cleanBody|$featureId|$domainId|${jsonEncode(metadata)}',
      );
      out.add(
        HybridDocumentChunk(
          docId: docId,
          sourceKey: src,
          entityKind: kind,
          entityId: entityId,
          projectId: projId,
          projectName: projName,
          featureId: featureId,
          featureName: featureName,
          domainId: domainId,
          domainName: domainName,
          code: code.trim(),
          title: cleanTitle,
          body: cleanBody,
          fingerprint: fp,
          metadata: metadata,
        ),
      );
    }

    // 1. Métadonnées projet
    emit(
      docId: 'proj:$projId:meta',
      kind: HybridEntityKind.projectMeta,
      entityId: projId,
      code: projId,
      title: projName,
      body: _joinNonEmpty(<String>[
        project.initialIdea,
        'Étape active : ${project.currentStage.title}',
        if (project.initiatives.isNotEmpty)
          'Initiatives : ${project.initiatives.map((i) => i.name).join(', ')}',
      ]),
    );

    // 2. Lexique projet
    for (final term in project.lexicon.terms) {
      emit(
        docId: 'proj:$projId:lex:${term.id}',
        kind: HybridEntityKind.lexiconTerm,
        entityId: term.id,
        title: term.term,
        body: _joinNonEmpty(<String>[
          term.definition,
          if (term.domain.trim().isNotEmpty) 'Domaine : ${term.domain}',
          if (term.synonyms.isNotEmpty)
            'Synonymes : ${term.synonyms.join(', ')}',
        ]),
        metadata: <String, Object?>{
          if (term.synonyms.isNotEmpty) 'synonyms': term.synonyms,
          if (term.domain.trim().isNotEmpty) 'domain': term.domain,
        },
      );
    }

    // 3. Initiatives & Features
    for (final initiative in project.initiatives) {
      emit(
        docId: 'proj:$projId:init:${initiative.id}',
        kind: HybridEntityKind.initiative,
        entityId: initiative.id,
        code: initiative.code.isNotEmpty ? initiative.code : initiative.id,
        title: initiative.name,
        body: _joinNonEmpty(<String>[
          initiative.description,
          initiative.owner,
          initiative.targetTimeframe,
        ]),
      );

      for (final feature in initiative.features) {
        final featId = feature.id;
        final featLabel = feature.displayLabel;
        final isArchived =
            feature.effectiveStatus.isExcluded ||
            initiative.status.isExcluded;

        emit(
          docId: 'proj:$projId:feat:$featId:meta',
          kind: HybridEntityKind.initiative,
          entityId: featId,
          featureId: featId,
          featureName: featLabel,
          code: feature.code.isNotEmpty ? feature.code : featId,
          title: feature.name,
          body: _joinNonEmpty(<String>[
            feature.description,
            feature.targetRelease,
            'Statut : ${feature.status.label}',
          ]),
          metadata: <String, Object?>{'archived': isArchived},
        );

        // Vision / Cadrage
        final v = feature.vision;
        final visionBody = _joinNonEmpty(<String>[
          v.ideaSummary,
          v.problemStatement,
          v.valueProposition,
          if (v.objectives.isNotEmpty) 'Objectifs : ${v.objectives.join(' ; ')}',
          if (v.constraints.isNotEmpty)
            'Contraintes : ${v.constraints.join(' ; ')}',
          if (v.outOfScope.isNotEmpty)
            'Hors périmètre : ${v.outOfScope.join(' ; ')}',
          for (final p in v.personas)
            'Persona ${p.name} (${p.role}) : ${p.goals.join(', ')} ${p.painPoints.join(', ')}',
        ]);
        if (visionBody.isNotEmpty) {
          emit(
            docId: 'proj:$projId:feat:$featId:vision',
            kind: HybridEntityKind.vision,
            entityId: '$featId:vision',
            featureId: featId,
            featureName: featLabel,
            code: 'VISION',
            title: 'Cadrage & Vision — $featLabel',
            body: visionBody,
          );
        }

        // Cahier des charges
        final cdc = feature.cahierDesCharges;
        for (final mod in cdc.modules) {
          emit(
            docId: 'proj:$projId:feat:$featId:mod:${mod.id}',
            kind: HybridEntityKind.requirement,
            entityId: mod.id,
            featureId: featId,
            featureName: featLabel,
            code: mod.id,
            title: 'Module ${mod.name}',
            body: mod.description,
          );
        }
        for (final req in cdc.functionalRequirements) {
          emit(
            docId: 'proj:$projId:feat:$featId:exf:${req.id}',
            kind: HybridEntityKind.requirement,
            entityId: req.id,
            featureId: featId,
            featureName: featLabel,
            code: req.code.isNotEmpty ? req.code : req.id,
            title: req.title,
            body: _joinNonEmpty(<String>[
              req.description,
              if (req.acceptanceCriteria.isNotEmpty)
                'Critères : ${req.acceptanceCriteria.join(' ; ')}',
            ]),
          );
        }
        for (final uc in cdc.useCases) {
          emit(
            docId: 'proj:$projId:feat:$featId:uc:${uc.id}',
            kind: HybridEntityKind.requirement,
            entityId: uc.id,
            featureId: featId,
            featureName: featLabel,
            code: uc.id,
            title: uc.title,
            body: _joinNonEmpty(<String>[
              ...uc.preconditions,
              ...uc.mainFlow,
              ...uc.alternativeFlows,
              ...uc.postconditions,
            ]),
          );
        }
        for (final nfr in cdc.nonFunctionalRequirements) {
          emit(
            docId: 'proj:$projId:feat:$featId:enf:${nfr.id}',
            kind: HybridEntityKind.requirement,
            entityId: nfr.id,
            featureId: featId,
            featureName: featLabel,
            code: nfr.code.isNotEmpty ? nfr.code : nfr.id,
            title: '${nfr.category.label} · ${nfr.title}',
            body: _joinNonEmpty(<String>[nfr.description, nfr.targetMetric]),
          );
        }

        // Event Storming
        for (final doc in feature.eventStorming.documents) {
          emit(
            docId: 'proj:$projId:feat:$featId:es:${doc.id}',
            kind: HybridEntityKind.eventStorming,
            entityId: doc.id,
            featureId: featId,
            featureName: featLabel,
            code: doc.id,
            title: doc.meta.boundedContext.isNotEmpty
                ? doc.meta.boundedContext
                : doc.meta.domain,
            body: _joinNonEmpty(<String>[
              doc.meta.domain,
              doc.meta.boundedContext,
              for (final a in doc.catalog.actors) 'Acteur ${a.name}',
              for (final a in doc.catalog.aggregates) 'Agrégat ${a.name}',
              for (final e in doc.catalog.externalSystems)
                'Système externe ${e.name}',
              for (final step in doc.flow)
                _joinNonEmpty(<String>[
                  '${step.command}',
                  step.actor,
                  step.aggregate,
                  step.externalSystem,
                  '${step.domainEvent ?? ''}',
                  '${step.policy ?? ''}',
                  '${step.readModel ?? ''}',
                  for (final o in step.outcomes)
                    '${o.condition} ${o.domainEvent}',
                  for (final hs in step.hotspots) hs.question,
                ]),
            ]),
          );
        }

        // Analyse d'impact
        for (final finding in feature.impactAnalysis.findings) {
          emit(
            docId: 'proj:$projId:feat:$featId:imp:${finding.id}',
            kind: HybridEntityKind.impactFinding,
            entityId: finding.id,
            featureId: featId,
            featureName: featLabel,
            domainId: finding.targetDomainId,
            domainName: finding.targetDomainName,
            code: finding.code.isNotEmpty ? finding.code : finding.id,
            title: '${finding.targetKind.label} ${finding.targetName}',
            body: _joinNonEmpty(<String>[
              finding.targetCode,
              finding.rationale,
              finding.proposedChanges,
              if (finding.matchedTerms.isNotEmpty)
                'Termes : ${finding.matchedTerms.join(', ')}',
            ]),
          );
        }

        // Objets métiers Spec
        for (final obj in feature.businessObjects) {
          final attrSummary = _flattenAttributes(obj.attributes);
          emit(
            docId: 'proj:$projId:feat:$featId:obj:${obj.id}',
            kind: HybridEntityKind.businessObject,
            entityId: obj.id,
            featureId: featId,
            featureName: featLabel,
            code: obj.technicalName.isNotEmpty ? obj.technicalName : obj.id,
            title: obj.name,
            body: _joinNonEmpty(<String>[
              obj.technicalName,
              obj.description,
              if (obj.lifecycleStates.isNotEmpty)
                'États : ${obj.lifecycleStates.join(', ')}',
              if (attrSummary.isNotEmpty) 'Attributs : $attrSummary',
            ]),
            metadata: <String, Object?>{
              'technicalName': obj.technicalName,
              'attributeNames': _collectAttributeNames(obj.attributes),
            },
          );
        }

        // Example Mapping
        for (final story in feature.exampleMappings) {
          emit(
            docId: 'proj:$projId:feat:$featId:em:${story.id}',
            kind: HybridEntityKind.exampleMapping,
            entityId: story.id,
            featureId: featId,
            featureName: featLabel,
            code: story.code.isNotEmpty ? story.code : story.id,
            title: story.title,
            body: _joinNonEmpty(<String>[
              story.description,
              for (final r in story.rules)
                _joinNonEmpty(<String>[
                  r.title,
                  r.description,
                  for (final e in r.examples)
                    '${e.title} ${e.given} ${e.when} ${e.then}',
                ]),
              for (final q in story.questions) '${q.question} ${q.answer}',
            ]),
          );
        }

        // Règles de gestion RG-xxx
        for (final rule in feature.businessRules) {
          emit(
            docId: 'proj:$projId:feat:$featId:rg:${rule.id}',
            kind: HybridEntityKind.businessRule,
            entityId: rule.id,
            featureId: featId,
            featureName: featLabel,
            code: rule.code.isNotEmpty ? rule.code : rule.id,
            title: rule.title,
            body: _joinNonEmpty(<String>[
              rule.description,
              if (rule.trigger.trim().isNotEmpty) 'Quand : ${rule.trigger}',
              if (rule.condition.trim().isNotEmpty) 'Si : ${rule.condition}',
              if (rule.effect.trim().isNotEmpty) 'Alors : ${rule.effect}',
              rule.errorMessage,
              if (rule.targetAttributes.isNotEmpty)
                'Attributs : ${rule.targetAttributes.join(', ')}',
              rule.detailedSpec,
            ]),
            metadata: <String, Object?>{
              'active': rule.active,
              'category': rule.category.name,
            },
          );
        }

        // UX
        for (final journey in feature.uxSpec.journeys) {
          emit(
            docId: 'proj:$projId:feat:$featId:jrn:${journey.id}',
            kind: HybridEntityKind.uxJourney,
            entityId: journey.id,
            featureId: featId,
            featureName: featLabel,
            code: journey.code.isNotEmpty ? journey.code : journey.id,
            title: journey.name,
            body: _joinNonEmpty(<String>[
              journey.trigger,
              journey.goal,
              for (final s in journey.steps)
                '${s.title} ${s.actorAction} ${s.systemResponse}',
            ]),
          );
        }
        for (final screen in feature.uxSpec.screens) {
          emit(
            docId: 'proj:$projId:feat:$featId:scr:${screen.id}',
            kind: HybridEntityKind.uxScreen,
            entityId: screen.id,
            featureId: featId,
            featureName: featLabel,
            code: screen.code.isNotEmpty ? screen.code : screen.id,
            title: screen.name,
            body: _joinNonEmpty(<String>[
              screen.purpose,
              screen.pattern.label,
              for (final z in screen.zones)
                for (final slot in z.slots)
                  '${slot.title} ${slot.summary} ${slot.attributeNames.join(' ')}',
              for (final a in screen.actions)
                '${a.label} ${a.confirmationMessage}',
            ]),
          );
        }

        // QA
        for (final fix in feature.qaSpec.fixtures) {
          emit(
            docId: 'proj:$projId:feat:$featId:fix:${fix.id}',
            kind: HybridEntityKind.qaFixture,
            entityId: fix.id,
            featureId: featId,
            featureName: featLabel,
            code: fix.code.isNotEmpty ? fix.code : fix.id,
            title: fix.name,
            body: _joinNonEmpty(<String>[
              fix.description,
              fix.expectedErrorHint,
            ]),
          );
        }
        for (final bdd in feature.qaSpec.features) {
          emit(
            docId: 'proj:$projId:feat:$featId:bdd:${bdd.id}',
            kind: HybridEntityKind.qaFeature,
            entityId: bdd.id,
            featureId: featId,
            featureName: featLabel,
            code: bdd.code.isNotEmpty ? bdd.code : bdd.id,
            title: bdd.title,
            body: _joinNonEmpty(<String>[
              bdd.narrative,
              ...bdd.tags,
              for (final sc in bdd.scenarios)
                '${sc.code} ${sc.title} ${sc.steps.map((s) => s.text).join(' ')}',
            ]),
          );
        }
        for (final tdd in feature.qaSpec.tddSuites) {
          emit(
            docId: 'proj:$projId:feat:$featId:tdd:${tdd.id}',
            kind: HybridEntityKind.qaTddSuite,
            entityId: tdd.id,
            featureId: featId,
            featureName: featLabel,
            code: tdd.code.isNotEmpty ? tdd.code : tdd.id,
            title: tdd.name,
            body: _joinNonEmpty(<String>[
              tdd.description,
              for (final c in tdd.cases)
                '${c.code} ${c.title} ${c.assertExpected} ${c.expectedErrorMessage}',
            ]),
          );
        }
        for (final step in feature.qaSpec.stepCatalog) {
          emit(
            docId: 'proj:$projId:feat:$featId:step:${step.id}',
            kind: HybridEntityKind.qaStep,
            entityId: step.id,
            featureId: featId,
            featureName: featLabel,
            title: '${step.keyword.label} ${step.pattern}',
            body: step.notes,
          );
        }

        // UX : documents imprimables et navigation
        for (final document in feature.uxSpec.documents) {
          emit(
            docId: 'proj:$projId:feat:$featId:doc:${document.id}',
            kind: HybridEntityKind.uxDocument,
            entityId: document.id,
            featureId: featId,
            featureName: featLabel,
            code: document.code.isNotEmpty ? document.code : document.id,
            title: document.name,
            body: _joinNonEmpty(<String>[
              document.purpose,
              'Orientation : ${document.orientation.label}',
              document.defaultFileName,
              for (final s in document.sections)
                '${s.region.label} ${s.title} ${s.summary} ${s.attributeNames.join(' ')}',
            ]),
          );
        }
        for (final route in feature.uxSpec.navigation.routes) {
          emit(
            docId: 'proj:$projId:feat:$featId:route:${route.id}',
            kind: HybridEntityKind.uxRoute,
            entityId: route.id,
            featureId: featId,
            featureName: featLabel,
            code: route.path,
            title: route.title,
            body: _joinNonEmpty(<String>[
              route.path,
              'Type de page : ${route.pageType.name}',
            ]),
          );
        }

        // Coûts IT
        for (final wbs in feature.costSpec.wbsItems) {
          emit(
            docId: 'proj:$projId:feat:$featId:wbs:${wbs.id}',
            kind: HybridEntityKind.costItem,
            entityId: wbs.id,
            featureId: featId,
            featureName: featLabel,
            code: wbs.code.isNotEmpty ? wbs.code : wbs.id,
            title: wbs.title,
            body: _joinNonEmpty(<String>[
              wbs.discipline.label,
              wbs.description,
            ]),
          );
        }
        for (final run in feature.costSpec.runItems) {
          emit(
            docId: 'proj:$projId:feat:$featId:costrun:${run.id}',
            kind: HybridEntityKind.costItem,
            entityId: run.id,
            featureId: featId,
            featureName: featLabel,
            code: run.code.isNotEmpty ? run.code : run.id,
            title: run.name,
            body: _joinNonEmpty(<String>[
              run.category.label,
              run.description,
            ]),
          );
        }
        for (final risk in feature.costSpec.riskItems) {
          emit(
            docId: 'proj:$projId:feat:$featId:risk:${risk.id}',
            kind: HybridEntityKind.costItem,
            entityId: risk.id,
            featureId: featId,
            featureName: featLabel,
            code: risk.code.isNotEmpty ? risk.code : risk.id,
            title: risk.title,
            body: _joinNonEmpty(<String>[
              risk.description,
              risk.mitigation,
            ]),
          );
        }

        // Clôtures de la feature
        for (final closure in feature.closures) {
          final closedOn = closure.closedAt.toIso8601String().substring(0, 10);
          emit(
            docId: 'proj:$projId:feat:$featId:closure:${closure.id}',
            kind: HybridEntityKind.featureClosure,
            entityId: closure.id,
            featureId: featId,
            featureName: featLabel,
            title: 'Clôture ${closure.outcome.label} — $featLabel ($closedOn)',
            body: _joinNonEmpty(<String>[
              closure.note,
              closure.author,
              for (final e in closure.entries)
                '${e.code} ${e.label} : ${e.verdict.label} ${e.evidenceDetail}',
              for (final a in closure.acceptedAlerts) a.message,
            ]),
            metadata: <String, Object?>{
              'outcome': closure.outcome.name,
              'closedAt': closedOn,
              'reopened': closure.reopenedAt != null,
            },
          );
        }
      }
    }

    // 4. Documents de brief découpés en chunks avec numéros de lignes exacts
    out.addAll(extractBriefDocuments(project));

    return out;
  }

  /// Découpe tous les `briefDocuments` d'un projet en chunks [HybridEntityKind.briefChunk]
  /// avec repérage exact des numéros de ligne (`startLine`, `endLine`) et titres de sections.
  static List<HybridDocumentChunk> extractBriefDocuments(
    SpecForgeProject project,
  ) {
    final out = <HybridDocumentChunk>[];
    final src = projectSourceKey(project.id);
    final docs = project.briefDocuments;
    if (docs.isEmpty) return out;

    for (var docIndex = 0; docIndex < docs.length; docIndex++) {
      final doc = docs[docIndex];
      final fpDoc = BriefDocumentStructureExtractor.fingerprintOf(doc);
      final aiSummary = project.briefIndex.summaryForFingerprint(fpDoc);

      if (doc.isImage) {
        final summaryText = _joinNonEmpty(<String>[
          doc.name,
          if (aiSummary != null) aiSummary.summary,
          if (aiSummary != null && aiSummary.topics.isNotEmpty)
            'Thèmes : ${aiSummary.topics.join(', ')}',
        ]);
        if (summaryText.isEmpty) continue;
        final meta = <String, Object?>{
          'docIndex': docIndex,
          'fileName': doc.name,
          'isImage': true,
          'mimeType': doc.mimeType,
          'startLine': 1,
          'endLine': 1,
        };
        out.add(
          HybridDocumentChunk(
            docId: 'proj:${project.id}:brief:$docIndex:img',
            sourceKey: src,
            entityKind: HybridEntityKind.briefChunk,
            entityId: '${project.id}:brief:$docIndex',
            projectId: project.id,
            projectName: project.name,
            code: 'BRIEF-${docIndex + 1}',
            title: '${doc.name} (Image)',
            body: summaryText,
            fingerprint: fingerprintText('img|$fpDoc|$summaryText'),
            metadata: meta,
          ),
        );
        continue;
      }

      final text = doc.textContent ?? '';
      if (text.trim().isEmpty) continue;
      final chunks = _chunkTextByLines(
        text: text,
        targetChars: briefChunkTargetChars,
        overlapLines: briefChunkOverlapLines,
      );

      for (var c = 0; c < chunks.length; c++) {
        final chunk = chunks[c];
        final bodyWithSummary = c == 0 && aiSummary != null
            ? _joinNonEmpty(<String>[
                'Résumé : ${aiSummary.summary}',
                if (aiSummary.topics.isNotEmpty)
                  'Thèmes : ${aiSummary.topics.join(', ')}',
                chunk.text,
              ])
            : chunk.text;
        final meta = <String, Object?>{
          'docIndex': docIndex,
          'fileName': doc.name,
          'isImage': false,
          'startLine': chunk.startLine,
          'endLine': chunk.endLine,
          if (chunk.sectionHeading.isNotEmpty)
            'sectionHeading': chunk.sectionHeading,
          'chunkIndex': c,
          'totalChunks': chunks.length,
        };
        final title = chunk.sectionHeading.isNotEmpty
            ? '${doc.name} — ${chunk.sectionHeading} (L${chunk.startLine}-${chunk.endLine})'
            : '${doc.name} (L${chunk.startLine}-${chunk.endLine})';
        out.add(
          HybridDocumentChunk(
            docId: 'proj:${project.id}:brief:$docIndex:$c',
            sourceKey: src,
            entityKind: HybridEntityKind.briefChunk,
            entityId: '${project.id}:brief:$docIndex',
            projectId: project.id,
            projectName: project.name,
            code: 'BRIEF-${docIndex + 1}',
            title: title,
            body: bodyWithSummary,
            fingerprint: fingerprintText(
              'brief|$fpDoc|$c|${chunk.startLine}|${chunk.endLine}|$bodyWithSummary',
            ),
            metadata: meta,
          ),
        );
      }
    }

    return out;
  }

  /// Extrait les fragments du catalogue Design (domaines, services, capabilities,
  /// modèles/contrats DSL, Value Objects, design applicatif/front et
  /// architecture métier).
  static List<HybridDocumentChunk> extractDomainCatalog(DomainCatalog catalog) {
    final out = <HybridDocumentChunk>[];
    final domainsById = <String, FunctionalDomain>{
      for (final d in catalog.domains) d.id: d,
    };
    final servicesById = <String, Microservice>{
      for (final s in catalog.microservices) s.id: s,
    };

    void emit({
      required String docId,
      required HybridEntityKind kind,
      required String entityId,
      required String title,
      required String body,
      String code = '',
      String domainId = '',
      String domainName = '',
      Map<String, Object?> metadata = const <String, Object?>{},
    }) {
      final cleanTitle = title.trim();
      final cleanBody = body.trim();
      if (cleanTitle.isEmpty && cleanBody.isEmpty) return;
      out.add(
        HybridDocumentChunk(
          docId: docId,
          sourceKey: domainsSourceKey,
          entityKind: kind,
          entityId: entityId,
          domainId: domainId,
          domainName: domainName,
          code: code.trim(),
          title: cleanTitle,
          body: cleanBody,
          fingerprint: fingerprintText(
            '${kind.id}|$code|$cleanTitle|$cleanBody|$domainId|${jsonEncode(metadata)}',
          ),
          metadata: metadata,
        ),
      );
    }

    // 1. Domaines
    for (final domain in catalog.domains) {
      if (!domain.isActive) continue;
      emit(
        docId: 'dom:${domain.id}',
        kind: HybridEntityKind.domain,
        entityId: domain.id,
        domainId: domain.id,
        domainName: domain.name,
        code: domain.domainCode,
        title: domain.name,
        body: _joinNonEmpty(<String>[domain.domainCode, domain.description]),
      );

      // 2. Modèles / Contrats DSL du domaine
      final candidates = FeatureObjectSyncEngine.listCandidatesFromDesignDomain(
        domain: domain,
        catalog: catalog,
        includeDtosAndMessages: true,
      );
      for (final candidate in candidates) {
        final obj = candidate.rawObject;
        final attrSummary = _flattenAttributes(obj.attributes);
        emit(
          docId: 'dom:${domain.id}:contract:${candidate.sourceEntryId}',
          kind: HybridEntityKind.designContract,
          entityId: candidate.sourceEntryId,
          domainId: domain.id,
          domainName: domain.name,
          code: obj.technicalName.isNotEmpty
              ? obj.technicalName
              : candidate.sourceEntryId,
          title: obj.name.isNotEmpty ? obj.name : obj.technicalName,
          body: _joinNonEmpty(<String>[
            obj.technicalName,
            obj.description,
            if (attrSummary.isNotEmpty) 'Attributs : $attrSummary',
          ]),
          metadata: <String, Object?>{
            'technicalName': obj.technicalName,
            'attributeNames': _collectAttributeNames(obj.attributes),
          },
        );
      }

      // 3. Value Objects du domaine
      for (final vo in domain.valueObjects) {
        _emitValueObject(
          emit: emit,
          vo: vo,
          domainId: domain.id,
          domainName: domain.name,
          isShared: false,
        );
      }

      // 3 bis. Points d'entrée et appels sortants
      final inbound = domain.inboundEndpoints;
      if (inbound != null) {
        for (final node in inbound.endpoints) {
          final details = inbound.detailsFor(node.id);
          final operation =
              '${DomainInboundEndpoints.methodOf(node)} ${DomainInboundEndpoints.pathOf(node)}';
          emit(
            docId: 'dom:${domain.id}:in:${node.id}',
            kind: HybridEntityKind.inboundEndpoint,
            entityId: node.id,
            domainId: domain.id,
            domainName: domain.name,
            code: details.operationId.isNotEmpty
                ? details.operationId
                : operation,
            title: details.title.isNotEmpty ? details.title : operation,
            body: _joinNonEmpty(<String>[
              operation,
              details.description,
              details.messageName,
              details.security,
              if (details.tags.isNotEmpty) 'Tags : ${details.tags.join(', ')}',
            ]),
            metadata: <String, Object?>{'serviceId': ?details.serviceId},
          );
        }
      }
      final outbound = domain.outboundMappings;
      if (outbound != null) {
        for (final node in outbound.calls) {
          final details = outbound.detailsFor(node.id);
          final operation =
              '${DomainOutboundMappings.methodOf(node)} ${DomainOutboundMappings.pathOf(node)}';
          emit(
            docId: 'dom:${domain.id}:out:${node.id}',
            kind: HybridEntityKind.outboundCall,
            entityId: node.id,
            domainId: domain.id,
            domainName: domain.name,
            code: details.operationId.isNotEmpty
                ? details.operationId
                : operation,
            title: details.title.isNotEmpty ? details.title : operation,
            body: _joinNonEmpty(<String>[
              operation,
              details.description,
              details.messageName,
              if (details.outboundPortName.isNotEmpty)
                'Port : ${details.outboundPortName}.${details.outboundPortMethod}',
              if (details.targetServiceId != null)
                'Cible : ${servicesById[details.targetServiceId]?.name ?? details.targetServiceId}',
              for (final e in details.errorMappings)
                '${e.externalStatusOrCode} → ${e.domainErrorName} ${e.description}',
              if (details.tags.isNotEmpty) 'Tags : ${details.tags.join(', ')}',
            ]),
            metadata: <String, Object?>{
              'targetServiceId': ?details.targetServiceId,
            },
          );
        }
      }

      // 3 ter. Use Cases et Sagas
      final orchestration = domain.useCaseOrchestration;
      if (orchestration != null) {
        for (final uc in orchestration.useCases) {
          emit(
            docId: 'dom:${domain.id}:uc:${uc.id}',
            kind: HybridEntityKind.useCase,
            entityId: uc.id,
            domainId: domain.id,
            domainName: domain.name,
            code: uc.code.isNotEmpty ? uc.code : uc.id,
            title: uc.title.isNotEmpty ? uc.title : uc.name,
            body: _joinNonEmpty(<String>[
              uc.name,
              uc.businessGoal,
              '${uc.cqrsType.label} · ${uc.boundedContext} · ${uc.targetAggregate}',
              if (uc.inboundPort.isNotEmpty) 'Port entrant : ${uc.inboundPort}',
              if (uc.outboundPorts.isNotEmpty)
                'Ports sortants : ${uc.outboundPorts.join(', ')}',
              if (uc.emittedEvents.isNotEmpty)
                'Événements : ${uc.emittedEvents.join(', ')}',
              ...uc.detailedProcess,
              if (uc.businessRules.isNotEmpty)
                'Règles : ${uc.businessRules.join(' ; ')}',
              if (uc.possibleErrors.isNotEmpty)
                'Erreurs : ${uc.possibleErrors.join(' ; ')}',
              ...uc.acceptanceCriteria,
              for (final s in uc.scenarios) s.name,
            ]),
          );
        }
        for (final saga in orchestration.sagas) {
          emit(
            docId: 'dom:${domain.id}:saga:${saga.id}',
            kind: HybridEntityKind.saga,
            entityId: saga.id,
            domainId: domain.id,
            domainName: domain.name,
            code: saga.code.isNotEmpty ? saga.code : saga.id,
            title: saga.title.isNotEmpty ? saga.title : saga.name,
            body: _joinNonEmpty(<String>[
              saga.name,
              '${saga.coordinationMode.label} · ${saga.boundedContexts.join(', ')}',
              if (saga.triggerEventOrCommand.isNotEmpty)
                'Déclencheur : ${saga.triggerEventOrCommand}',
              saga.failureRecoveryStrategy,
              for (final row in saga.compensationMatrix)
                '${row.step} : ${row.nominalAction} / ${row.compensationAction}',
            ]),
          );
        }
      }

      // 3 quater. Design front : composants, écrans et navigation
      final front = domain.frontendDesign;
      if (front != null) {
        for (final component in front.components) {
          emit(
            docId: 'dom:${domain.id}:fcomp:${component.id}',
            kind: HybridEntityKind.frontComponent,
            entityId: component.id,
            domainId: domain.id,
            domainName: domain.name,
            code: component.technicalName,
            title: component.name.isNotEmpty
                ? component.name
                : component.technicalName,
            body: _joinNonEmpty(<String>[
              component.atomicLevel.label,
              component.description,
              if (component.props.isNotEmpty)
                'Props : ${component.props.map((p) => '${p.name} (${p.type}) ${p.description}').join(', ')}',
              if (component.variants.isNotEmpty)
                'Variantes : ${component.variants.join(', ')}',
              if (component.emittedEvents.isNotEmpty)
                'Événements : ${component.emittedEvents.join(', ')}',
              component.accessibilityNotes,
            ]),
          );
        }
        for (final screen in front.screens) {
          emit(
            docId: 'dom:${domain.id}:fscr:${screen.id}',
            kind: HybridEntityKind.frontScreen,
            entityId: screen.id,
            domainId: domain.id,
            domainName: domain.name,
            code: screen.code.isNotEmpty ? screen.code : screen.technicalName,
            title: screen.name,
            body: _joinNonEmpty(<String>[
              screen.routePath,
              screen.pattern.label,
              for (final slot in screen.slots)
                '${slot.title} ${slot.boundContractName} ${slot.notes}',
              for (final field in screen.formFields)
                '${field.label} ${field.validationRule} ${field.linkedRuleCode}',
              for (final call in screen.apiCalls)
                '${call.method} ${call.path} ${call.purpose}',
              screen.emptyState,
              screen.errorState,
              screen.responsiveNotes,
            ]),
          );
        }
        final navigation = front.navigation;
        void emitNavigation({
          required String id,
          required String code,
          required String title,
          required String body,
          required String element,
        }) => emit(
          docId: 'dom:${domain.id}:fnav:$id',
          kind: HybridEntityKind.frontNavigation,
          entityId: id,
          domainId: domain.id,
          domainName: domain.name,
          code: code,
          title: title,
          body: body,
          metadata: <String, Object?>{'element': element},
        );
        for (final shell in navigation.shells) {
          emitNavigation(
            id: shell.id,
            code: shell.technicalName,
            title: shell.name,
            element: 'shell',
            body: _joinNonEmpty(<String>[
              'Shell ${shell.desktopPattern.label}',
              shell.notes,
            ]),
          );
        }
        for (final route in navigation.routes) {
          emitNavigation(
            id: route.id,
            code: route.path,
            title: route.name.isNotEmpty ? route.name : route.routeName,
            element: 'route',
            body: _joinNonEmpty(<String>[
              'Route ${route.path} (${route.presentation.label})',
              route.technicalName,
              for (final p in route.params) '${p.name} (${p.type})',
              route.notes,
            ]),
          );
        }
        for (final guard in navigation.guards) {
          emitNavigation(
            id: guard.id,
            code: guard.technicalName,
            title: guard.name,
            element: 'guard',
            body: _joinNonEmpty(<String>[
              'Garde ${guard.kind.label}',
              guard.description,
              if (guard.requiredRolesOrPermissions.isNotEmpty)
                'Rôles : ${guard.requiredRolesOrPermissions.join(', ')}',
              if (guard.linkedRuleCodes.isNotEmpty)
                'Règles : ${guard.linkedRuleCodes.join(', ')}',
            ]),
          );
        }
        for (final link in navigation.deepLinks) {
          emitNavigation(
            id: link.id,
            code: link.uriPattern,
            title: link.name,
            element: 'deepLink',
            body: _joinNonEmpty(<String>[
              'Deep link ${link.uriPattern}',
              link.notes,
            ]),
          );
        }
      }
    }

    // 4. Value Objects Shared Kernel
    for (final vo in catalog.sharedValueObjects) {
      _emitValueObject(
        emit: emit,
        vo: vo,
        domainId: '',
        domainName: 'Shared Kernel',
        isShared: true,
      );
    }

    // 5. Services / Applicatifs & Capabilities
    for (final svc in catalog.microservices) {
      if (!svc.isActive) continue;
      final domain = domainsById[svc.domainId];
      final domainName = domain?.name ?? '';
      emit(
        docId: 'svc:${svc.id}',
        kind: HybridEntityKind.service,
        entityId: svc.id,
        domainId: svc.domainId,
        domainName: domainName,
        code: svc.serviceCode,
        title: svc.name,
        body: _joinNonEmpty(<String>[
          svc.serviceCode,
          svc.description,
          svc.vendor,
          if (svc.capabilities.isNotEmpty)
            'Capacités : ${svc.capabilities.where((c) => c.isActive).map((c) => '${c.code} ${c.name}').join(', ')}',
        ]),
        metadata: <String, Object?>{
          if (svc.vendor.isNotEmpty) 'vendor': svc.vendor,
        },
      );

      for (final cap in svc.capabilities) {
        if (!cap.isActive) continue;
        emit(
          docId: 'cap:${svc.id}:${cap.id}',
          kind: HybridEntityKind.capability,
          entityId: cap.id,
          domainId: svc.domainId,
          domainName: domainName,
          code: cap.code.isNotEmpty ? cap.code : cap.id,
          title: cap.name,
          body: _joinNonEmpty(<String>[
            cap.description,
            'Service : ${svc.name} (${svc.serviceCode})',
          ]),
          metadata: <String, Object?>{
            'serviceId': svc.id,
            'serviceName': svc.name,
          },
        );
      }
    }

    _extractBusinessArchitecture(
      catalog,
      emit: emit,
      domainsById: domainsById,
      servicesById: servicesById,
    );

    return out;
  }

  /// Architecture métier : bounded contexts, context map, capacités
  /// d'entreprise, fonctions, produits, chaînes de valeur, processus et C4.
  static void _extractBusinessArchitecture(
    DomainCatalog catalog, {
    required void Function({
      required String docId,
      required HybridEntityKind kind,
      required String entityId,
      required String title,
      required String body,
      String code,
      String domainId,
      String domainName,
      Map<String, Object?> metadata,
    })
    emit,
    required Map<String, FunctionalDomain> domainsById,
    required Map<String, Microservice> servicesById,
  }) {
    final contextsById = <String, BoundedContext>{
      for (final c in catalog.boundedContexts) c.id: c,
    };
    final capabilitiesById = <String, EnterpriseCapability>{
      for (final c in catalog.enterpriseCapabilities) c.id: c,
    };
    final functionsById = <String, BusinessFunctionSpec>{
      for (final f in catalog.businessFunctions) f.id: f,
    };
    final streamsById = <String, ValueStreamSpec>{
      for (final v in catalog.valueStreams) v.id: v,
    };
    String contextName(String? id) =>
        id == null ? '' : (contextsById[id]?.name ?? id);

    for (final bc in catalog.boundedContexts) {
      if (!bc.isActive) continue;
      final domain = domainsById[bc.domainId];
      emit(
        docId: 'arch:bc:${bc.id}',
        kind: HybridEntityKind.boundedContext,
        entityId: bc.id,
        domainId: bc.domainId,
        domainName: domain?.name ?? '',
        code: bc.code,
        title: bc.name,
        body: _joinNonEmpty(<String>[
          bc.description,
          'Type stratégique : ${bc.strategicType.label}',
          if (bc.ownerTeam.isNotEmpty) 'Équipe : ${bc.ownerTeam}',
          if (bc.ubiquitousLanguageSummary.isNotEmpty)
            'Langage ubiquitaire : ${bc.ubiquitousLanguageSummary}',
          for (final api in bc.exposedApis)
            'API ${api.name} (${api.protocol}) ${api.endpoint} ${api.description}',
          for (final event in bc.publishedEvents)
            'Événement ${event.name} ${event.channel} ${event.description} ${event.payloadSummary.join(', ')}',
        ]),
      );
    }

    for (final rel in catalog.contextMapRelations) {
      final upstream = contextName(rel.upstreamContextId);
      final downstream = contextName(rel.downstreamContextId);
      emit(
        docId: 'arch:rel:${rel.id}',
        kind: HybridEntityKind.contextMapRelation,
        entityId: rel.id,
        code: rel.relationType.shortCode,
        title: '$upstream → $downstream',
        body: _joinNonEmpty(<String>[
          'Relation : ${rel.relationType.label}',
          'Mode : ${rel.dependencyMode.label}',
          'Criticité : ${rel.criticality.label}',
          rel.protocol,
          rel.description,
          if (rel.consumedApis.isNotEmpty)
            'API consommées : ${rel.consumedApis.join(', ')}',
          if (rel.consumedEvents.isNotEmpty)
            'Événements consommés : ${rel.consumedEvents.join(', ')}',
          rel.notes,
        ]),
        metadata: <String, Object?>{
          'upstreamContextId': rel.upstreamContextId,
          'downstreamContextId': rel.downstreamContextId,
        },
      );
    }

    for (final dep in catalog.contextDependencies) {
      final source = _joinNonEmpty(<String>[
        contextName(dep.sourceContextId),
        if (dep.sourceServiceId != null)
          servicesById[dep.sourceServiceId]?.name ?? dep.sourceServiceId!,
      ], separator: ' / ');
      final target = dep.targetContextId != null
          ? contextName(dep.targetContextId)
          : (servicesById[dep.targetSystemId]?.name ?? dep.targetSystemId ?? '');
      emit(
        docId: 'arch:dep:${dep.id}',
        kind: HybridEntityKind.contextMapRelation,
        entityId: dep.id,
        title: '$source → $target',
        body: _joinNonEmpty(<String>[
          'Dépendance : ${dep.mode.label}',
          'Criticité : ${dep.criticality.label}',
          dep.protocol,
          dep.contractOrEvent,
          dep.description,
        ]),
        metadata: <String, Object?>{
          'sourceContextId': dep.sourceContextId,
          'targetContextId': ?dep.targetContextId,
          'targetSystemId': ?dep.targetSystemId,
        },
      );
    }

    for (final cap in catalog.enterpriseCapabilities) {
      if (!cap.isActive) continue;
      final parent = capabilitiesById[cap.parentCapabilityId];
      emit(
        docId: 'arch:cap:${cap.id}',
        kind: HybridEntityKind.enterpriseCapability,
        entityId: cap.id,
        code: cap.code,
        title: cap.name,
        body: _joinNonEmpty(<String>[
          cap.description,
          'Type stratégique : ${cap.strategicType.label}',
          'Maturité : ${cap.maturity.label}',
          if (cap.ownerTeam.isNotEmpty) 'Équipe : ${cap.ownerTeam}',
          if (parent != null) 'Capacité parente : ${parent.name}',
        ]),
      );
    }

    for (final fn in catalog.businessFunctions) {
      if (!fn.isActive) continue;
      final cap = capabilitiesById[fn.capabilityId];
      emit(
        docId: 'arch:fn:${fn.id}',
        kind: HybridEntityKind.businessFunction,
        entityId: fn.id,
        code: fn.code,
        title: fn.name,
        body: _joinNonEmpty(<String>[
          fn.description,
          if (fn.ownerTeam.isNotEmpty) 'Équipe : ${fn.ownerTeam}',
          if (cap != null) 'Capacité : ${cap.name}',
        ]),
      );
    }

    for (final product in catalog.products) {
      if (!product.isActive) continue;
      final fn = functionsById[product.businessFunctionId];
      emit(
        docId: 'arch:prod:${product.id}',
        kind: HybridEntityKind.product,
        entityId: product.id,
        code: product.code,
        title: product.name,
        body: _joinNonEmpty(<String>[
          product.description,
          if (product.productOwner.isNotEmpty)
            'Product owner : ${product.productOwner}',
          'Type stratégique : ${product.strategicType.label}',
          'Maturité : ${product.maturity.label}',
          if (fn != null) 'Fonction métier : ${fn.name}',
        ]),
      );
    }

    for (final vs in catalog.valueStreams) {
      if (!vs.isActive) continue;
      emit(
        docId: 'arch:vs:${vs.id}',
        kind: HybridEntityKind.valueStream,
        entityId: vs.id,
        code: vs.code,
        title: vs.name,
        body: _joinNonEmpty(<String>[
          vs.description,
          if (vs.customerSegment.isNotEmpty)
            'Segment client : ${vs.customerSegment}',
          if (vs.ownerTeam.isNotEmpty) 'Équipe : ${vs.ownerTeam}',
          for (final step in vs.steps)
            _joinNonEmpty(<String>[
              step.name,
              step.description,
              step.outcome,
            ], separator: ' — '),
        ]),
      );
    }

    for (final process in catalog.businessProcesses) {
      if (!process.isActive) continue;
      final vs = streamsById[process.valueStreamId];
      emit(
        docId: 'arch:proc:${process.id}',
        kind: HybridEntityKind.businessProcess,
        entityId: process.id,
        code: process.code,
        title: process.name,
        body: _joinNonEmpty(<String>[
          process.description,
          if (vs != null) 'Chaîne de valeur : ${vs.name}',
          if (process.ownerTeam.isNotEmpty) 'Équipe : ${process.ownerTeam}',
          if (process.trigger.isNotEmpty) 'Déclencheur : ${process.trigger}',
          if (process.outcome.isNotEmpty) 'Résultat : ${process.outcome}',
          for (final step in process.steps)
            _joinNonEmpty(<String>[
              step.name,
              step.actorOrRole,
              step.description,
              step.useCaseRef,
              step.eventOrOutput,
            ], separator: ' — '),
        ]),
      );
    }

    final c4 = catalog.c4Architecture;
    final c4Names = <String, String>{
      for (final a in c4.actors) a.id: a.name,
      for (final c in c4.containers) c.id: c.name,
      for (final c in c4.components) c.id: c.name,
    };
    for (final actor in c4.actors) {
      emit(
        docId: 'c4:actor:${actor.id}',
        kind: HybridEntityKind.c4Element,
        entityId: actor.id,
        title: actor.name,
        body: _joinNonEmpty(<String>[
          actor.isExternal ? 'Acteur externe' : 'Acteur interne',
          actor.description,
          if (actor.linkedPersonaName.isNotEmpty)
            'Persona : ${actor.linkedPersonaName}',
        ]),
        metadata: const <String, Object?>{'element': 'actor'},
      );
    }
    for (final container in c4.containers) {
      emit(
        docId: 'c4:container:${container.id}',
        kind: HybridEntityKind.c4Element,
        entityId: container.id,
        title: container.name,
        body: _joinNonEmpty(<String>[
          'Conteneur ${container.kind.label}',
          container.technology,
          container.description,
          if (container.boundedContextId != null)
            'Bounded context : ${contextName(container.boundedContextId)}',
          for (final rel in c4.relations)
            if (rel.sourceId == container.id)
              '→ ${c4Names[rel.targetId] ?? rel.targetId} : ${rel.label} ${rel.technology}${rel.isAsync ? ' (async)' : ''}',
        ]),
        metadata: const <String, Object?>{'element': 'container'},
      );
    }
    for (final component in c4.components) {
      emit(
        docId: 'c4:component:${component.id}',
        kind: HybridEntityKind.c4Element,
        entityId: component.id,
        title: component.name,
        body: _joinNonEmpty(<String>[
          'Composant ${component.kind.label}',
          if (c4Names[component.containerId] != null)
            'Conteneur : ${c4Names[component.containerId]}',
          component.technology,
          component.description,
          ...component.responsibilities,
          for (final rel in c4.relations)
            if (rel.sourceId == component.id)
              '→ ${c4Names[rel.targetId] ?? rel.targetId} : ${rel.label} ${rel.technology}${rel.isAsync ? ' (async)' : ''}',
        ]),
        metadata: <String, Object?>{
          'element': 'component',
          'containerId': component.containerId,
        },
      );
    }
  }

  static void _emitValueObject({
    required void Function({
      required String docId,
      required HybridEntityKind kind,
      required String entityId,
      required String title,
      required String body,
      String code,
      String domainId,
      String domainName,
      Map<String, Object?> metadata,
    })
    emit,
    required ValueObjectSpec vo,
    required String domainId,
    required String domainName,
    required bool isShared,
  }) {
    emit(
      docId: isShared ? 'vo:shared:${vo.id}' : 'vo:$domainId:${vo.id}',
      kind: HybridEntityKind.valueObject,
      entityId: vo.id,
      domainId: domainId,
      domainName: domainName,
      code: vo.technicalName.isNotEmpty ? vo.technicalName : vo.id,
      title: vo.name.isNotEmpty ? vo.name : vo.technicalName,
      body: _joinNonEmpty(<String>[
        vo.technicalName,
        vo.description,
        if (vo.fields.isNotEmpty)
          'Champs : ${vo.fields.map((f) => '${f.name} (${f.type.name}) ${f.description}').join(', ')}',
        if (vo.normalizationRules.isNotEmpty)
          'Normalisation : ${vo.normalizationRules.join(' ; ')}',
        if (vo.crossFieldRules.isNotEmpty)
          'Invariants : ${vo.crossFieldRules.join(' ; ')}',
      ]),
      metadata: <String, Object?>{
        'technicalName': vo.technicalName,
        'isShared': isShared,
      },
    );
  }

  /// Extrait les fragments du registre ADR ([AdrCatalog]).
  static List<HybridDocumentChunk> extractAdrCatalog(
    AdrCatalog catalog, {
    DomainCatalog? domainCatalog,
  }) {
    final out = <HybridDocumentChunk>[];
    final domainsById = <String, FunctionalDomain>{
      if (domainCatalog != null)
        for (final d in domainCatalog.domains) d.id: d,
    };
    for (final adr in catalog.records) {
      final domId = adr.domainId ?? '';
      final domName = domId.isEmpty
          ? 'Transverse (Workspace)'
          : (domainsById[domId]?.name ?? '');
      final body = _joinNonEmpty(<String>[
        'Statut : ${adr.status.label} | Catégorie : ${adr.category.label} | Nature : ${adr.kind.label}',
        if (adr.context.trim().isNotEmpty) 'Contexte : ${adr.context}',
        if (adr.decision.trim().isNotEmpty) 'Décision : ${adr.decision}',
        if (adr.positiveConsequences.isNotEmpty)
          'Avantages : ${adr.positiveConsequences.join(' ; ')}',
        if (adr.negativeConsequences.isNotEmpty)
          'Inconvénients : ${adr.negativeConsequences.join(' ; ')}',
        if (adr.risks.isNotEmpty) 'Risques : ${adr.risks.join(' ; ')}',
      ]);
      final meta = <String, Object?>{
        'status': adr.status.name,
        'scope': adr.scope.name,
        'category': adr.category.name,
        'kind': adr.kind.name,
      };
      out.add(
        HybridDocumentChunk(
          docId: 'adr:${adr.id}',
          sourceKey: adrsSourceKey,
          entityKind: HybridEntityKind.adr,
          entityId: adr.id,
          domainId: domId,
          domainName: domName,
          code: adr.code,
          title: adr.title,
          body: body,
          fingerprint: fingerprintText(
            'adr|${adr.code}|${adr.title}|$body|$domId|${jsonEncode(meta)}',
          ),
          metadata: meta,
        ),
      );
    }
    return out;
  }

  /// Extrait les termes du glossaire d'entreprise ([CompanyGlossary]).
  static List<HybridDocumentChunk> extractCompanyGlossary(
    CompanyGlossary glossary,
  ) {
    final out = <HybridDocumentChunk>[];
    for (final term in glossary.terms) {
      final body = _joinNonEmpty(<String>[
        term.definition,
        if (term.domain.trim().isNotEmpty) 'Domaine : ${term.domain}',
        if (term.technicalNameHint.trim().isNotEmpty)
          'Nom technique : ${term.technicalNameHint}',
        if (term.synonyms.isNotEmpty) 'Synonymes : ${term.synonyms.join(', ')}',
        if (term.forbiddenTerms.isNotEmpty)
          'Interdits : ${term.forbiddenTerms.join(', ')}',
        if (term.examples.isNotEmpty) 'Exemples : ${term.examples.join(' ; ')}',
      ]);
      final meta = <String, Object?>{
        'status': term.status.name,
        'synonyms': term.synonyms,
        'forbiddenTerms': term.forbiddenTerms,
        if (term.technicalNameHint.trim().isNotEmpty)
          'technicalNameHint': term.technicalNameHint,
      };
      out.add(
        HybridDocumentChunk(
          docId: 'glossary:${term.id}',
          sourceKey: glossarySourceKey,
          entityKind: HybridEntityKind.glossaryTerm,
          entityId: term.id,
          domainName: term.domain,
          code: term.technicalNameHint,
          title: term.term,
          body: body,
          fingerprint: fingerprintText(
            'glossary|${term.term}|$body|${jsonEncode(meta)}',
          ),
          metadata: meta,
        ),
      );
    }
    return out;
  }

  /// Extrait les demandes Run et tâches récurrentes ([RunCatalog]).
  static List<HybridDocumentChunk> extractRunCatalog(RunCatalog catalog) {
    final out = <HybridDocumentChunk>[];
    for (final req in catalog.requests) {
      final body = _joinNonEmpty(<String>[
        'Type : ${req.type.label} | Statut : ${req.status.label}',
        req.description,
        if (req.acceptanceCriteria.trim().isNotEmpty)
          'Critères : ${req.acceptanceCriteria}',
        if (req.triageNotes.trim().isNotEmpty) 'Triage : ${req.triageNotes}',
        if (req.tags.isNotEmpty) 'Tags : ${req.tags.join(', ')}',
        if (req.subtasks.isNotEmpty)
          'Sous-tâches : ${req.subtasks.map((s) => s.title).join(' ; ')}',
      ]);
      final meta = <String, Object?>{
        'status': req.status.name,
        'type': req.type.name,
        'tags': req.tags,
      };
      out.add(
        HybridDocumentChunk(
          docId: 'run:req:${req.id}',
          sourceKey: runSourceKey,
          entityKind: HybridEntityKind.runRequest,
          entityId: req.id,
          code: req.code,
          title: req.title,
          body: body,
          fingerprint: fingerprintText(
            'runreq|${req.code}|${req.title}|$body|${jsonEncode(meta)}',
          ),
          metadata: meta,
        ),
      );
    }
    for (final task in catalog.tasks) {
      final body = _joinNonEmpty(<String>[
        'Cadence : ${task.cadence.label} | Priorité : ${task.priority.label}',
        task.description,
        task.usage.purposeSummary,
        task.usage.expectedOutcome,
      ]);
      out.add(
        HybridDocumentChunk(
          docId: 'run:task:${task.id}',
          sourceKey: runSourceKey,
          entityKind: HybridEntityKind.runRecurringTask,
          entityId: task.id,
          code: task.code,
          title: task.title,
          body: body,
          fingerprint: fingerprintText(
            'runtask|${task.code}|${task.title}|$body',
          ),
          metadata: <String, Object?>{
            'enabled': task.enabled,
            'cadence': task.cadence.name,
          },
        ),
      );
    }
    return out;
  }

  static List<_TextLineChunk> _chunkTextByLines({
    required String text,
    required int targetChars,
    required int overlapLines,
  }) {
    final lines = const LineSplitter().convert(text);
    if (lines.isEmpty) return const <_TextLineChunk>[];

    final chunks = <_TextLineChunk>[];
    var currentHeading = '';
    var startIdx = 0;

    while (startIdx < lines.length) {
      var charCount = 0;
      var endIdx = startIdx;
      var chunkHeading = currentHeading;

      while (endIdx < lines.length) {
        final line = lines[endIdx];
        final headingMatch = _mdHeadingRegex.firstMatch(line.trim());
        if (headingMatch != null) {
          final nextHeading = headingMatch.group(2)?.trim() ?? '';
          if (endIdx > startIdx && charCount >= targetChars ~/ 2) {
            // Coupe proprement avant une nouvelle section si le chunk est déjà substantiel.
            break;
          }
          currentHeading = nextHeading;
          if (chunkHeading.isEmpty || endIdx == startIdx) {
            chunkHeading = nextHeading;
          }
        }
        charCount += line.length + 1;
        endIdx++;
        if (charCount >= targetChars) break;
      }

      if (endIdx <= startIdx) endIdx = startIdx + 1;
      final chunkText = lines.sublist(startIdx, endIdx).join('\n').trim();
      if (chunkText.isNotEmpty) {
        chunks.add(
          _TextLineChunk(
            startLine: startIdx + 1,
            endLine: endIdx,
            sectionHeading: chunkHeading,
            text: chunkText,
          ),
        );
      }

      if (endIdx >= lines.length) break;
      final nextStart = endIdx - overlapLines;
      startIdx = nextStart > startIdx ? nextStart : endIdx;
    }

    return chunks;
  }

  static String _flattenAttributes(
    List<BusinessAttribute> attributes, {
    String prefix = '',
  }) {
    final parts = <String>[];
    for (final attr in attributes) {
      final path = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      parts.add(
        '$path (${attr.type.name})${attr.description.trim().isNotEmpty ? ': ${attr.description.trim()}' : ''}',
      );
      if (attr.children.isNotEmpty) {
        parts.add(_flattenAttributes(attr.children, prefix: path));
      }
    }
    return parts.join(', ');
  }

  static List<String> _collectAttributeNames(
    List<BusinessAttribute> attributes, {
    String prefix = '',
  }) {
    final names = <String>[];
    for (final attr in attributes) {
      final path = prefix.isEmpty ? attr.name : '$prefix.${attr.name}';
      names.add(path);
      if (attr.children.isNotEmpty) {
        names.addAll(_collectAttributeNames(attr.children, prefix: path));
      }
    }
    return names;
  }

  static String _joinNonEmpty(
    Iterable<String> parts, {
    String separator = '\n',
  }) => parts
      .map((p) => p.trim())
      .where((p) => p.isNotEmpty)
      .join(separator);
}

class _TextLineChunk {
  const _TextLineChunk({
    required this.startLine,
    required this.endLine,
    required this.sectionHeading,
    required this.text,
  });

  final int startLine;
  final int endLine;
  final String sectionHeading;
  final String text;
}

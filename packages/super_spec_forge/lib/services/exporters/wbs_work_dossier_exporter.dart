/// Exportateur Markdown dédié au dossier de travail d'un lot Build WBS
/// ([WbsWorkDossierExporter]) destiné à l'analyse et au résumé IA du travail
/// à accomplir (périmètre, livrables, impacts SI, règles, données, UX, tests).
library;

import '../../ai/markdown_summary_ai.dart';
import '../../models/business_object_spec.dart';
import '../../models/cost/cost_forge_spec.dart';
import '../../models/cost/cost_wbs_item_spec.dart';
import '../../models/enterprise_rate_card.dart';
import '../../models/impact_analysis_spec.dart';
import '../../models/spec_forge_prism.dart';
import '../../models/spec_forge_project.dart';
import '../../widgets/workspace/cost_wbs_detail_dialog.dart';
import '../cost_calculator.dart';
import '../cost_project_aggregator.dart';

/// Construit le dossier Markdown structuré d'un lot WBS et fournit les
/// directives système IA dédiées à la synthèse du « travail à accomplir ».
abstract final class WbsWorkDossierExporter {
  /// Titre affiché dans la boîte de dialogue de configuration du résumé WBS.
  static const String summaryDialogTitle =
      'Travail à accomplir (IA) — Résumé WBS';

  /// Libellé du bouton de lancement dans la boîte de dialogue de configuration.
  static const String summaryGenerateButtonLabel = 'Analyser le travail (IA)';

  /// Titre affiché pendant le streaming de la réflexion IA.
  static const String summaryProgressTitle =
      'Réflexion IA sur le travail à accomplir…';

  /// Sous-titre affiché en attente du premier fragment de réponse IA.
  static const String summaryProgressSubtitle =
      'Analyse du périmètre WBS, des règles métier, des impacts SI et des tests…';

  /// Consigne système spécialisée pour synthétiser par réflexion IA le travail
  /// concret à accomplir sur un lot WBS.
  static const String systemInstruction = '''
Tu es un Tech Lead / Architecte Solution & Delivery Lead senior spécialisé dans l'analyse de lots WBS (Work Breakdown Structure) issus de spécifications Métier, UX, QA et Architecture SI.

Ta mission : produire par réflexion structurée une synthèse claire, fidèle et directement exploitable du **travail concret à accomplir** pour réaliser le lot WBS fourni en Markdown.

Règles strictes :
1. Réponds UNIQUEMENT en Markdown GFM propre et directement affichable (sans balises ```markdown englobantes, sans bavardage d'introduction ni de conclusion).
2. Ne fabrique JAMAIS d'informations, de chiffres, d'exigences ou de règles absents du dossier source : reste 100 % fidèle aux faits et préserve les identifiants exacts (`WBS-*`, `FEAT-*`, `EXF-*`, `ENF-*`, `RG-*`, `SCR-*`, `BDD-*`, `TDD-*`, `IMP-*`, `EXT-*`).
3. Mets en lumière de manière opérationnelle :
   - l'objectif et les livrables concrets attendus sur ce lot ;
   - le découpage du travail à accomplir (tâches techniques/fonctionnelles séquencées et prérequis) ;
   - les impacts sur le SI, intégrations et systèmes externes à orchestrer ;
   - les règles métier critiques, modèles de données/états et cas limites à sécuriser ;
   - les critères de validation (BDD / TDD / critères d'acceptation) et les risques ou questions ouvertes à lever avant/pendant le build.
4. Respecte scrupuleusement tous les paramètres demandés par l'utilisateur (style, longueur, prisme / audience, niveau de détail, sections ciblées, diagramme Mermaid éventuel et consignes complémentaires).
5. Réponds en français (sauf consigne contraire explicite de l'utilisateur).
''';

  /// Calcule les options de résumé par défaut adaptées au prisme actif et à la
  /// discipline du lot [item].
  static MarkdownSummaryOptions defaultSummaryOptions({
    required CostWbsItemSpec item,
    SpecForgePrism? activePrism,
  }) {
    final base = activePrism != null
        ? MarkdownSummaryOptions.fromPrism(activePrism)
        : MarkdownSummaryOptions(prism: _prismForDiscipline(item.discipline));
    return base.copyWith(
      style: MarkdownSummaryStyle.actionPlan,
      length: MarkdownSummaryLength.concise,
    );
  }

  static MarkdownSummaryPrism _prismForDiscipline(CostDiscipline discipline) =>
      switch (discipline) {
        CostDiscipline.frontendUx => MarkdownSummaryPrism.ux,
        CostDiscipline.qaTesting => MarkdownSummaryPrism.qa,
        CostDiscipline.integration ||
        CostDiscipline.devSecOps => MarkdownSummaryPrism.architect,
        CostDiscipline.backend ||
        CostDiscipline.dataModel => MarkdownSummaryPrism.dev,
        CostDiscipline.projectManagement => MarkdownSummaryPrism.product,
      };

  /// Construit le dossier Markdown complet et structuré en sections `##` pour
  /// le lot WBS [item].
  static String buildMarkdown({
    required CostWbsItemSpec item,
    required CostForgeSpec costSpec,
    required SpecForgeProject effectiveProject,
    required SpecForgeProject rawProject,
    required bool isWholeProject,
    CostMutualizationReport? mutualizationReport,
  }) {
    final ctx = WbsWorkDossierContext.resolve(
      item: item,
      costSpec: costSpec,
      effectiveProject: effectiveProject,
      rawProject: rawProject,
      isWholeProject: isWholeProject,
      mutualizationReport: mutualizationReport,
    );
    return buildMarkdownFromContext(
      ctx: ctx,
      isWholeProject: isWholeProject,
    );
  }

  /// Formate en Markdown un [WbsWorkDossierContext] déjà résolu.
  static String buildMarkdownFromContext({
    required WbsWorkDossierContext ctx,
    required bool isWholeProject,
  }) {
    final item = ctx.item;
    final costSpec = ctx.costSpec;
    final axes = ctx.axes;
    final si = axes.siImpact;

    final profile = CostCalculator.resolveItemProfile(item, costSpec);
    final dailyRate = profile.effectiveDailyRate(costSpec.deliveryMode);
    final classicDays = CostCalculator.itemClassicDays(item);
    final effDays = CostCalculator.itemEffectiveDays(item, costSpec);
    final effCost = CostCalculator.itemEffectiveCost(item, costSpec);
    final gainPct = (costSpec.aiProductivity.enabled && item.aiEligible)
        ? costSpec.aiProductivity.gainPctFor(item.discipline)
        : 0.0;
    final ratios = costSpec.transverseRatios;
    final transversePct =
        ratios.projectManagementPct +
        ratios.architectureDevOpsPct +
        ratios.transverseQaPct;
    final loadedMultiplier =
        (1.0 + transversePct / 100.0) * (1.0 + ratios.contingencyPct / 100.0);
    final indicativeLoadedCost = effCost * loadedMultiplier;

    final buf = StringBuffer()
      ..writeln('# ${item.code} — ${item.title}')
      ..writeln()
      ..writeln(
        '> Dossier de travail WBS généré par SuperSpecForge · '
        'Périmètre : ${axes.scopeLabel} · '
        'Complexité globale : ${axes.overallLevel.label}',
      )
      ..writeln();

    // 1. Périmètre, objectifs & chiffrage du lot
    buf
      ..writeln('## 1. Périmètre, objectifs & chiffrage du lot')
      ..writeln()
      ..writeln('- **Code** : `${item.code}`')
      ..writeln('- **Intitulé** : ${item.title}')
      ..writeln('- **Discipline** : ${item.discipline.label}')
      ..writeln(
        '- **Priorité MoSCoW** : ${item.priority.code} (${item.priority.label})',
      )
      ..writeln('- **Origine du lot** : ${_originLabel(item.origin)}');
    if (ctx.module != null) {
      buf.writeln('- **Module fonctionnel** : ${ctx.module!.name}');
    }
    if (item.isSharedCore || ctx.features.length > 1) {
      buf.writeln(
        '- **Mutualisation** : Socle mutualisé (${ctx.features.length} feature(s))',
      );
    }
    if (ctx.features.isNotEmpty) {
      buf.writeln(
        '- **Features concernées** : ${ctx.features.map((f) => f.displayLabel).join(' ; ')}',
      );
    }
    buf
      ..writeln(
        '- **Charge PERT classique** : ${CostCalculator.formatDays(classicDays)} '
        '(${item.isDirectDays ? 'charge directe fixe' : 'Taille ${item.tshirtSize.code} · O:${_fmtNum(item.optimisticDays)} / M:${_fmtNum(item.mostLikelyDays)} / P:${_fmtNum(item.pessimisticDays)} · σ=${_fmtNum(item.stdDevDays)} j/h'})',
      )
      ..writeln(
        '- **Charge retenue** : ${CostCalculator.formatDays(effDays)}'
        '${gainPct > 0 ? ' (Gain IA -${gainPct.toStringAsFixed(0)} %)' : ''}',
      )
      ..writeln(
        '- **Profil & TJM** : ${profile.name} (${profile.seniority}) — '
        '${CostCalculator.formatAmount(dailyRate, costSpec.currency)}/j (${costSpec.deliveryMode.label})',
      )
      ..writeln(
        '- **Coût WBS direct** : ${CostCalculator.formatAmount(effCost, costSpec.currency)} '
        '(coût complet indicatif avec transverses ≈ ${CostCalculator.formatAmount(indicativeLoadedCost, costSpec.currency)})',
      );
    if (item.description.trim().isNotEmpty) {
      buf
        ..writeln()
        ..writeln('### Hypothèses & livrables inclus')
        ..writeln()
        ..writeln(item.description.trim());
    }
    buf.writeln();

    // 2. Impact sur le SI & intégrations
    if (!si.isEmpty) {
      buf
        ..writeln('## 2. Impact sur le SI & intégrations')
        ..writeln();
      if (si.maxImpactLevel != null) {
        buf.writeln(
          '- **Niveau d’impact SI maximal** : ${si.maxImpactLevel!.label} '
          '(${si.assets.length} actif(s) SI · ${si.externalSystems.length} système(s) externe(s))',
        );
      }
      if (si.assets.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Actifs SI impactés')
          ..writeln();
        for (final asset in si.assets) {
          final codePart =
              asset.targetCode.isNotEmpty &&
                  asset.targetCode.toLowerCase() !=
                      asset.targetName.toLowerCase()
              ? ' (`${asset.targetCode}`)'
              : '';
          final domainPart =
              asset.targetDomainName.isNotEmpty &&
                  asset.targetKind != ImpactTargetKind.domain
              ? ' · Domaine : ${asset.targetDomainName}'
              : '';
          final scopePart = !asset.isDirectlyLinked && asset.featureCodes.isNotEmpty
              ? ' · Périmètre ${asset.featureCodes.join(', ')}'
              : '';
          buf.writeln(
            '- **[${asset.targetKind.label}] ${asset.targetName}**$codePart$domainPart — '
            'Impact **${asset.maxImpactLevel.label}** · '
            'Action : ${asset.actionTypes.map((a) => a.label).join(', ')} · '
            'Statut : ${asset.hasAccepted ? 'Validé' : 'Proposé'}$scopePart',
          );
          if (asset.primaryProposedChanges.isNotEmpty) {
            buf.writeln(
              '  - Évolution recommandée : ${asset.primaryProposedChanges}',
            );
          }
          if (asset.primaryRationale.isNotEmpty &&
              asset.primaryRationale != asset.primaryProposedChanges) {
            buf.writeln('  - Justification : ${asset.primaryRationale}');
          }
        }
      }
      if (si.externalSystems.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Systèmes externes & connecteurs (Event Storming)')
          ..writeln();
        for (final ext in si.externalSystems) {
          final idPart =
              ext.id.isNotEmpty && ext.id.toLowerCase() != ext.name.toLowerCase()
              ? ' (`${ext.id}`)'
              : '';
          buf.writeln('- **${ext.name}**$idPart');
        }
      }
      if (si.similarities.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Similitudes d’architecture')
          ..writeln();
        for (final s in si.similarities) {
          buf.writeln(
            '- **${s.similarity.title}** (${s.similarity.category.label}) : '
            '${s.similarity.designRecommendation.trim().isNotEmpty ? s.similarity.designRecommendation.trim() : s.similarity.similarityDescription.trim()}',
          );
        }
      }
      if (si.risks.isNotEmpty) {
        buf
          ..writeln()
          ..writeln('### Risques & points de vigilance SI')
          ..writeln();
        for (final r in si.risks) {
          buf.writeln('- ${r.risk}');
        }
      }
      buf.writeln();
    }

    // 3. Exigences fonctionnelles & non fonctionnelles
    if (ctx.functionalRequirements.isNotEmpty ||
        ctx.nonFunctionalRequirements.isNotEmpty) {
      buf
        ..writeln('## 3. Exigences fonctionnelles & non fonctionnelles')
        ..writeln();
      if (ctx.functionalRequirements.isNotEmpty) {
        buf
          ..writeln(
            '### Exigences fonctionnelles (${ctx.functionalRequirements.length})',
          )
          ..writeln();
        for (final entry in ctx.functionalRequirements) {
          final req = entry.req;
          final code = req.code.trim().isNotEmpty ? req.code.trim() : req.id;
          final featSuffix =
              entry.featureCode != null && entry.featureCode!.isNotEmpty
              ? ' (${entry.featureCode})'
              : '';
          buf.writeln(
            '- **`$code` — ${req.title}** [${req.priority.code}]$featSuffix',
          );
          if (req.description.trim().isNotEmpty) {
            buf.writeln('  - ${req.description.trim()}');
          }
          if (req.acceptanceCriteria.isNotEmpty) {
            buf.writeln('  - Critères d’acceptation :');
            for (final ac in req.acceptanceCriteria) {
              if (ac.trim().isNotEmpty) {
                buf.writeln('    - ${ac.trim()}');
              }
            }
          }
        }
        buf.writeln();
      }
      if (ctx.nonFunctionalRequirements.isNotEmpty) {
        buf
          ..writeln(
            '### Exigences non fonctionnelles (${ctx.nonFunctionalRequirements.length})',
          )
          ..writeln();
        for (final entry in ctx.nonFunctionalRequirements) {
          final enf = entry.enf;
          final code = enf.code.trim().isNotEmpty ? enf.code.trim() : enf.id;
          final metricPart = enf.targetMetric.trim().isNotEmpty
              ? ' — Cible : ${enf.targetMetric.trim()}'
              : '';
          buf.writeln(
            '- **`$code` — ${enf.title}** [${enf.category.label}]$metricPart',
          );
          if (enf.description.trim().isNotEmpty) {
            buf.writeln('  - ${enf.description.trim()}');
          }
        }
        buf.writeln();
      }
    }

    // 4. Flux métier (Event Storming)
    if (ctx.eventStormFlows.isNotEmpty) {
      buf
        ..writeln('## 4. Flux métier (Event Storming)')
        ..writeln();
      for (final flow in ctx.eventStormFlows) {
        final doc = flow.doc;
        final ctxTitle = [
          if (doc.meta.domain.trim().isNotEmpty) doc.meta.domain.trim(),
          if (doc.meta.boundedContext.trim().isNotEmpty)
            doc.meta.boundedContext.trim(),
        ].join(' / ');
        buf
          ..writeln(
            '### ${ctxTitle.isNotEmpty ? ctxTitle : doc.id} (${flow.featureCode})',
          )
          ..writeln();
        for (final step in flow.steps) {
          final actorName = step.actor.trim().isNotEmpty
              ? (doc.catalog.findActor(step.actor)?.name ?? step.actor)
              : '';
          final aggName = step.aggregate.trim().isNotEmpty
              ? (doc.catalog.findAggregate(step.aggregate)?.name ??
                    step.aggregate)
              : '';
          final extName = step.externalSystem.trim().isNotEmpty
              ? (doc.catalog.findExternalSystem(step.externalSystem)?.name ??
                    step.externalSystem)
              : '';
          final events = step.emittedEvents
              .map((e) => e.name.trim())
              .where((e) => e.isNotEmpty)
              .join(', ');
          final parts = <String>[
            if (actorName.isNotEmpty) 'Acteur : $actorName',
            if (step.command.name.trim().isNotEmpty)
              'Commande : `${step.command.name.trim()}`',
            if (aggName.isNotEmpty) 'Agrégat : $aggName',
            if (events.isNotEmpty) 'Événements : $events',
            if (step.policy != null && step.policy!.name.trim().isNotEmpty)
              'Politique : ${step.policy!.name.trim()}',
            if (extName.isNotEmpty) 'Système externe : $extName',
          ];
          buf.writeln('- **Étape #${step.step}** : ${parts.join(' · ')}');
          for (final hotspot in step.hotspots) {
            if (hotspot.isOpen && hotspot.question.trim().isNotEmpty) {
              buf.writeln(
                '  - Hotspot ouvert (${hotspot.severity.label}) : ${hotspot.question.trim()}',
              );
            }
          }
        }
        buf.writeln();
      }
    }

    // 5. Règles de gestion (RG)
    if (ctx.businessRules.isNotEmpty) {
      buf
        ..writeln('## 5. Règles de gestion (RG)')
        ..writeln();
      for (final entry in ctx.businessRules) {
        final rg = entry.rule;
        final code = rg.code.trim().isNotEmpty ? rg.code.trim() : rg.id;
        buf.writeln(
          '- **`$code` — ${rg.title}** [${rg.priority.label} · ${rg.category.label}]',
        );
        if (rg.description.trim().isNotEmpty) {
          buf.writeln('  - ${rg.description.trim()}');
        }
        final mechanics = <String>[
          if (rg.trigger.trim().isNotEmpty) 'Déclencheur : ${rg.trigger.trim()}',
          if (rg.condition.trim().isNotEmpty)
            'Condition : ${rg.condition.trim()}',
          if (rg.effect.trim().isNotEmpty) 'Effet : ${rg.effect.trim()}',
          if (rg.errorMessage.trim().isNotEmpty)
            'Erreur : ${rg.errorMessage.trim()}',
        ];
        if (mechanics.isNotEmpty) {
          buf.writeln('  - ${mechanics.join(' · ')}');
        }
        if (rg.detailedSpec.trim().isNotEmpty) {
          buf.writeln('  - Spécification détaillée : ${rg.detailedSpec.trim()}');
        }
      }
      buf.writeln();
    }

    // 6. Cas métier & cas limites (Example Mapping)
    if (ctx.exampleStories.isNotEmpty) {
      buf
        ..writeln('## 6. Cas métier & cas limites (Example Mapping)')
        ..writeln();
      for (final entry in ctx.exampleStories) {
        final st = entry.story;
        final code = st.code.trim().isNotEmpty ? '${st.code.trim()} — ' : '';
        buf
          ..writeln('### $code${st.title} (${entry.featureCode})')
          ..writeln();
        for (final rule in entry.rules) {
          buf.writeln('- **Règle** : ${rule.title}');
          for (final ex in rule.examples) {
            final gwt = <String>[
              if (ex.given.trim().isNotEmpty) 'Étant donné ${ex.given.trim()}',
              if (ex.when.trim().isNotEmpty) 'Quand ${ex.when.trim()}',
              if (ex.then.trim().isNotEmpty) 'Alors ${ex.then.trim()}',
            ].join(' · ');
            buf.writeln(
              '  - [${ex.kind.label}] ${ex.title}${gwt.isNotEmpty ? ' — $gwt' : ''}',
            );
          }
        }
        if (entry.openQuestions.isNotEmpty) {
          buf.writeln('- **Questions ouvertes à arbitrer** :');
          for (final q in entry.openQuestions) {
            if (q.question.trim().isNotEmpty) {
              buf.writeln('  - ${q.question.trim()}');
            }
          }
        }
        buf.writeln();
      }
    }

    // 7. Modèle de données & Objets métiers
    if (ctx.businessObjects.isNotEmpty) {
      buf
        ..writeln('## 7. Modèle de données & Objets métiers')
        ..writeln();
      for (final entry in ctx.businessObjects) {
        final obj = entry.object;
        final tech = obj.technicalName.trim().isNotEmpty
            ? ' (`${obj.technicalName.trim()}`)'
            : '';
        final mut = entry.mutualizedFeatureCodes.length > 1
            ? ' — Mutualisé : ${entry.mutualizedFeatureCodes.join(', ')}'
            : '';
        buf
          ..writeln('### ${obj.name}$tech$mut')
          ..writeln();
        if (obj.description.trim().isNotEmpty) {
          buf
            ..writeln(obj.description.trim())
            ..writeln();
        }
        if (obj.attributes.isNotEmpty) {
          final attrSummary = obj.attributes
              .map(_formatAttribute)
              .join(' ; ');
          buf.writeln('- **Attributs (${obj.totalAttributeCount})** : $attrSummary');
        }
        if (obj.relations.isNotEmpty) {
          final relSummary = obj.relations
              .map(
                (r) =>
                    '${r.name} (${r.cardinality.symbol} → ${r.targetObjectId})',
              )
              .join(' ; ');
          buf.writeln('- **Relations (${obj.relations.length})** : $relSummary');
        }
        if (obj.lifecycleStates.isNotEmpty) {
          final states = obj.lifecycleStates
              .map((s) => s.label.trim().isNotEmpty ? s.label.trim() : s.name)
              .join(', ');
          buf.writeln('- **États de cycle de vie** : $states');
        }
        if (obj.lifecycleTransitions.isNotEmpty) {
          final transitions = obj.lifecycleTransitions
              .map(
                (t) =>
                    '${t.fromState} → ${t.toState}${t.trigger.trim().isNotEmpty ? ' (${t.trigger.trim()})' : ''}',
              )
              .join(' ; ');
          buf.writeln('- **Transitions** : $transitions');
        }
        buf.writeln();
      }
    }

    // 8. Écrans & Parcours UX
    if (ctx.uxScreens.isNotEmpty ||
        ctx.uxJourneys.isNotEmpty ||
        ctx.uxDocuments.isNotEmpty) {
      buf
        ..writeln('## 8. Écrans & Parcours UX')
        ..writeln();
      for (final entry in ctx.uxScreens) {
        final scr = entry.screen;
        final code = scr.code.trim().isNotEmpty ? scr.code.trim() : scr.id;
        buf.writeln('- **`$code` — ${scr.name}** (Pattern : ${scr.pattern.label})');
        if (scr.purpose.trim().isNotEmpty) {
          buf.writeln('  - Objectif : ${scr.purpose.trim()}');
        }
        if (scr.actions.isNotEmpty) {
          final actNames = scr.actions
              .map((a) => a.label.trim())
              .where((a) => a.isNotEmpty)
              .join(', ');
          if (actNames.isNotEmpty) {
            buf.writeln('  - Actions : $actNames');
          }
        }
      }
      for (final entry in ctx.uxJourneys) {
        final j = entry.journey;
        final code = j.code.trim().isNotEmpty ? j.code.trim() : j.id;
        buf.writeln(
          '- **Parcours `$code` — ${j.name}** (${j.steps.length} étape(s))'
          '${j.goal.trim().isNotEmpty ? ' : ${j.goal.trim()}' : ''}',
        );
      }
      for (final entry in ctx.uxDocuments) {
        final d = entry.document;
        final code = d.code.trim().isNotEmpty ? d.code.trim() : d.id;
        buf.writeln(
          '- **Document A4 `$code` — ${d.name}**'
          '${d.purpose.trim().isNotEmpty ? ' : ${d.purpose.trim()}' : ''}',
        );
      }
      buf.writeln();
    }

    // 9. Tests & Critères de validation (BDD & TDD)
    if (ctx.bddFeatures.isNotEmpty || ctx.tddSuites.isNotEmpty) {
      buf
        ..writeln('## 9. Tests & Critères de validation (BDD & TDD)')
        ..writeln();
      if (ctx.bddFeatures.isNotEmpty) {
        buf
          ..writeln('### Scénarios Gherkin (BDD)')
          ..writeln();
        for (final entry in ctx.bddFeatures) {
          final gf = entry.feature;
          final code = gf.code.trim().isNotEmpty ? gf.code.trim() : gf.id;
          buf.writeln('- **`$code` — ${gf.title}**');
          for (final sc in entry.scenarios) {
            final scCode = sc.code.trim().isNotEmpty ? '${sc.code.trim()} : ' : '';
            buf.writeln('  - Scénario $scCode${sc.title}');
            for (final step in sc.steps.take(6)) {
              buf.writeln('    - ${step.keyword.label} ${step.text}');
            }
          }
        }
        buf.writeln();
      }
      if (ctx.tddSuites.isNotEmpty) {
        buf
          ..writeln('### Suites de tests unitaires (TDD)')
          ..writeln();
        for (final entry in ctx.tddSuites) {
          final suite = entry.suite;
          final code = suite.code.trim().isNotEmpty ? suite.code.trim() : suite.id;
          buf.writeln(
            '- **`$code` — ${suite.name}** (Couche : ${suite.layer.label})',
          );
          for (final tc in entry.cases) {
            final tcCode = tc.code.trim().isNotEmpty ? '${tc.code.trim()} : ' : '';
            buf.writeln(
              '  - $tcCode${tc.title}'
              '${tc.assertExpected.trim().isNotEmpty ? ' → ${tc.assertExpected.trim()}' : ''}',
            );
          }
        }
        buf.writeln();
      }
    }

    // 10. Indicateurs de complexité du lot
    buf
      ..writeln('## 10. Indicateurs de complexité du lot')
      ..writeln()
      ..writeln('| Axe | Niveau | Synthèse | Détail |')
      ..writeln('| --- | --- | --- | --- |');
    for (final card in axes.cards) {
      buf.writeln(
        '| ${_escCell(card.title)} | ${_escCell(card.level.label)} | '
        '${_escCell(card.headline)} | ${_escCell(card.detail)} |',
      );
    }

    if (ctx.unresolvedRefs.isNotEmpty) {
      buf
        ..writeln()
        ..writeln(
          '_Références complémentaires non résolues : ${ctx.unresolvedRefs.join(', ')}._',
        );
    }

    return buf.toString().trim();
  }

  static String _formatAttribute(BusinessAttribute attr) {
    final parts = <String>[
      '`${attr.name}` (${attr.type.label}',
      if (attr.required) ', requis',
      if (attr.constraints.trim().isNotEmpty) ', ${attr.constraints.trim()}',
      ')',
    ];
    return parts.join();
  }

  static String _originLabel(String origin) =>
      switch (origin.trim().toLowerCase()) {
        'seed' => 'Pré-chiffrage auto (CostAutoSeeder)',
        'ai' => 'Chiffrage IA (WBS & PERT Cost Estimator)',
        _ => 'Saisie manuelle',
      };

  static String _fmtNum(double v) {
    if ((v - v.roundToDouble()).abs() < 0.05) {
      return v.round().toString();
    }
    return v.toStringAsFixed(1).replaceAll('.', ',');
  }

  static String _escCell(String value) =>
      value.replaceAll('|', '\\|').replaceAll('\n', ' ').trim();
}

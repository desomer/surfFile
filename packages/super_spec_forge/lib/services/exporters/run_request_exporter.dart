/// Exporteur YAML et Markdown pour les demandes Run ([RunRequestExporter]).
library;

import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../../models/run/run_recurring_task.dart';
import '../../models/run/run_request.dart';

/// Génère des représentations YAML et Markdown des demandes [RunRequest].
abstract final class RunRequestExporter {
  /// Exporte une demande [request] au format YAML structuré.
  ///
  /// Reproduit fidèlement la structure `impact: { business, technical }`,
  /// `complexity` et `risk` attendue pour le partage, le versioning ou
  /// l'intégration avec des outils de triage externes.
  static String toYaml(
    RunRequest request, {
    DomainCatalog? domainCatalog,
    RunCatalog? runCatalog,
    AdrCatalog? adrCatalog,
  }) {
    final buf = StringBuffer();
    buf.writeln('request:');
    buf.writeln('  code: ${_yamlScalar(request.code)}');
    buf.writeln('  title: ${_yamlScalar(request.title)}');
    buf.writeln('  type: ${_yamlScalar(request.type.label)}');
    buf.writeln('  status: ${request.status.name}');
    if (request.requester.trim().isNotEmpty) {
      buf.writeln('  requester: ${_yamlScalar(request.requester)}');
    }
    if (request.ownerRole.trim().isNotEmpty) {
      buf.writeln('  owner: ${_yamlScalar(request.ownerRole)}');
    }
    buf.writeln('  impact:');
    buf.writeln('    business: ${request.impact.business.yamlLabel}');
    buf.writeln('    technical: ${request.impact.technical.yamlLabel}');
    buf.writeln('  complexity: ${request.complexity.yamlValue}');
    buf.writeln('  risk: ${request.risk.yamlValue}');
    buf.writeln('  priorityScore: ${request.priorityScore}');
    if (request.effectiveSlaTargetHours != null) {
      buf.writeln('  slaTargetHours: ${request.effectiveSlaTargetHours}');
    }
    buf.writeln(
      '  ageInStatus: ${RunRequest.formatShortDuration(request.ageInCurrentStatus())}',
    );

    if (request.description.trim().isNotEmpty) {
      buf.writeln('  description: |');
      for (final line in request.description.trim().split('\n')) {
        buf.writeln('    $line');
      }
    }
    if (request.acceptanceCriteria.trim().isNotEmpty) {
      buf.writeln('  acceptanceCriteria: |');
      for (final line in request.acceptanceCriteria.trim().split('\n')) {
        buf.writeln('    $line');
      }
    }
    if (request.triageNotes.trim().isNotEmpty) {
      buf.writeln('  triageNotes: |');
      for (final line in request.triageNotes.trim().split('\n')) {
        buf.writeln('    $line');
      }
    }
    if (request.tags.isNotEmpty) {
      buf.writeln('  tags:');
      for (final tag in request.tags) {
        buf.writeln('    - ${_yamlScalar(tag)}');
      }
    }

    final scope = request.scope;
    buf.writeln('  scope:');
    buf.writeln('    level: ${scope.level.name}');
    if (scope.domainIds.isNotEmpty) {
      buf.writeln('    domains:');
      for (final id in scope.domainIds) {
        buf.writeln('      - ${_yamlScalar(_domainLabel(id, domainCatalog))}');
      }
    }
    if (scope.environmentIds.isNotEmpty) {
      buf.writeln('    environments:');
      for (final id in scope.environmentIds) {
        buf.writeln('      - ${_yamlScalar(_envLabel(id, domainCatalog))}');
      }
    }
    if (scope.serviceIds.isNotEmpty) {
      buf.writeln('    services:');
      for (final id in scope.serviceIds) {
        buf.writeln('      - ${_yamlScalar(_serviceLabel(id, domainCatalog))}');
      }
    }
    if (scope.itLayers.isNotEmpty) {
      buf.writeln('    itLayers:');
      for (final layer in scope.itLayers) {
        buf.writeln('      - ${layer.name}');
      }
    }
    if (scope.scopeNotes.trim().isNotEmpty) {
      buf.writeln('    notes: ${_yamlScalar(scope.scopeNotes)}');
    }

    final links = request.links;
    if (!links.isEmpty) {
      buf.writeln('  links:');
      if (links.externalRef.trim().isNotEmpty) {
        buf.writeln('    externalRef: ${_yamlScalar(links.externalRef)}');
      }
      if (links.projectId != null && links.projectId!.trim().isNotEmpty) {
        buf.writeln('    projectId: ${_yamlScalar(links.projectId!)}');
      }
      if (links.initiativeId != null && links.initiativeId!.trim().isNotEmpty) {
        buf.writeln('    initiativeId: ${_yamlScalar(links.initiativeId!)}');
      }
      if (links.featureId != null && links.featureId!.trim().isNotEmpty) {
        buf.writeln('    featureId: ${_yamlScalar(links.featureId!)}');
      }
      if (links.requirementIds.isNotEmpty) {
        buf.writeln('    requirementIds:');
        for (final id in links.requirementIds) {
          buf.writeln('      - ${_yamlScalar(id)}');
        }
      }
      if (links.businessRuleIds.isNotEmpty) {
        buf.writeln('    businessRuleIds:');
        for (final id in links.businessRuleIds) {
          buf.writeln('      - ${_yamlScalar(id)}');
        }
      }
      if (links.screenIds.isNotEmpty) {
        buf.writeln('    screenIds:');
        for (final id in links.screenIds) {
          buf.writeln('      - ${_yamlScalar(id)}');
        }
      }
      if (links.gherkinScenarioIds.isNotEmpty) {
        buf.writeln('    gherkinScenarioIds:');
        for (final id in links.gherkinScenarioIds) {
          buf.writeln('      - ${_yamlScalar(id)}');
        }
      }
      if (links.runTaskIds.isNotEmpty) {
        buf.writeln('    runTasks:');
        for (final id in links.runTaskIds) {
          buf.writeln('      - ${_yamlScalar(_runTaskLabel(id, runCatalog))}');
        }
      }
      if (links.adrIds.isNotEmpty) {
        buf.writeln('    adrs:');
        for (final id in links.adrIds) {
          buf.writeln('      - ${_yamlScalar(_adrLabel(id, adrCatalog))}');
        }
      }
      if (links.wizardTargets.isNotEmpty) {
        buf.writeln('    wizardTargets:');
        for (final w in links.wizardTargets) {
          buf.writeln('      - ${_yamlScalar('${w.space.label} › ${w.label}')}');
        }
      }
      if (links.relations.isNotEmpty) {
        buf.writeln('    relations:');
        for (final rel in links.relations) {
          buf.writeln(
            '      - kind: ${rel.kind.name}',
          );
          buf.writeln(
            '        target: ${_yamlScalar(_requestLabel(rel.targetRequestId, runCatalog))}',
          );
        }
      }
    }

    if (request.subtasks.isNotEmpty) {
      buf.writeln('  subtasks:');
      for (final sub in request.subtasks) {
        buf.writeln('    - title: ${_yamlScalar(sub.title)}');
        buf.writeln('      done: ${sub.done}');
        if (sub.owner.isNotEmpty) {
          buf.writeln('      owner: ${_yamlScalar(sub.owner)}');
        }
        if (sub.wizardTarget != null) {
          buf.writeln(
            '      wizardTarget: ${_yamlScalar('${sub.wizardTarget!.space.label} › ${sub.wizardTarget!.label}')}',
          );
        }
      }
    }

    final contextEntries = request.typeDetails.entriesFor(request.type);
    if (contextEntries.isNotEmpty) {
      buf.writeln('  context:');
      for (final entry in contextEntries) {
        buf.writeln(
          '    ${_yamlKey(entry.label)}: ${_yamlScalar(entry.value)}',
        );
      }
    }

    return buf.toString().trimRight();
  }

  /// Exporte une fiche demande [request] au format Markdown documenté.
  static String toMarkdown(
    RunRequest request, {
    DomainCatalog? domainCatalog,
    RunCatalog? runCatalog,
    AdrCatalog? adrCatalog,
  }) {
    final buf = StringBuffer();
    buf.writeln('# ${request.displayLabel}');
    buf.writeln();
    buf.writeln('| Attribut | Valeur |');
    buf.writeln('| --- | --- |');
    buf.writeln('| **Type** | ${request.type.label} (`${request.type.shortCode}`) |');
    buf.writeln('| **Statut** | ${request.status.label} |');
    buf.writeln('| **Impact Business** | ${request.impact.business.yamlLabel} (${request.impact.business.labelFr}) |');
    buf.writeln('| **Impact Technique** | ${request.impact.technical.yamlLabel} (${request.impact.technical.labelFr}) |');
    buf.writeln('| **Complexité** | ${request.complexity.label} (${request.complexity.labelFr}) |');
    buf.writeln('| **Risque** | ${request.risk.label} (${request.risk.labelFr}) |');
    buf.writeln('| **Score de priorisation** | ${request.priorityScore} |');
    buf.writeln(
      '| **Âge dans le statut** | ${RunRequest.formatShortDuration(request.ageInCurrentStatus())} |',
    );
    if (request.effectiveSlaTargetHours != null) {
      final remaining = request.slaRemaining();
      final slaState = request.isSlaBreached()
          ? 'DÉPASSÉ (+${RunRequest.formatShortDuration(-(remaining ?? Duration.zero))})'
          : (request.status.isOpen && remaining != null
                ? 'Reste ${RunRequest.formatShortDuration(remaining)}'
                : 'Clôturé');
      buf.writeln(
        '| **SLA** | Cible ${request.effectiveSlaTargetHours}h ($slaState) |',
      );
    }
    if (request.subtasks.isNotEmpty) {
      buf.writeln(
        '| **Sous-tâches** | ${request.completedSubtasksCount}/${request.subtasks.length} |',
      );
    }
    if (request.requester.trim().isNotEmpty) {
      buf.writeln('| **Demandeur** | ${request.requester} |');
    }
    if (request.ownerRole.trim().isNotEmpty) {
      buf.writeln('| **Responsable** | ${request.ownerRole} |');
    }
    if (request.links.externalRef.trim().isNotEmpty) {
      buf.writeln('| **Référence externe** | `${request.links.externalRef}` |');
    }
    buf.writeln();

    if (request.description.trim().isNotEmpty) {
      buf.writeln('## Description');
      buf.writeln();
      buf.writeln(request.description.trim());
      buf.writeln();
    }

    if (request.acceptanceCriteria.trim().isNotEmpty) {
      buf.writeln('## Critères de résolution / Résultat attendu');
      buf.writeln();
      buf.writeln(request.acceptanceCriteria.trim());
      buf.writeln();
    }

    if (request.triageNotes.trim().isNotEmpty) {
      buf.writeln('## Notes de triage & qualification');
      buf.writeln();
      buf.writeln(request.triageNotes.trim());
      buf.writeln();
    }

    final contextEntries = request.typeDetails.entriesFor(request.type);
    if (contextEntries.isNotEmpty) {
      buf.writeln('## Détails contextuels (${request.type.label})');
      buf.writeln();
      for (final entry in contextEntries) {
        buf.writeln('- **${entry.label}** : ${entry.value}');
      }
      buf.writeln();
    }

    if (request.subtasks.isNotEmpty) {
      buf.writeln(
        '## Sous-tâches (${request.completedSubtasksCount}/${request.subtasks.length})',
      );
      buf.writeln();
      for (final sub in request.subtasks) {
        final box = sub.done ? 'x' : ' ';
        final owner = sub.owner.isNotEmpty ? ' _(${sub.owner})_' : '';
        buf.writeln('- [$box] ${sub.title}$owner');
      }
      buf.writeln();
    }

    buf.writeln('## Périmètre SI');
    buf.writeln();
    buf.writeln('- **Portée** : ${request.scope.level.label}');
    if (request.scope.domainIds.isNotEmpty) {
      final labels = request.scope.domainIds
          .map((id) => _domainLabel(id, domainCatalog))
          .join(', ');
      buf.writeln('- **Domaines** : $labels');
    }
    if (request.scope.environmentIds.isNotEmpty) {
      final labels = request.scope.environmentIds
          .map((id) => _envLabel(id, domainCatalog))
          .join(', ');
      buf.writeln('- **Environnements** : $labels');
    }
    if (request.scope.serviceIds.isNotEmpty) {
      final labels = request.scope.serviceIds
          .map((id) => _serviceLabel(id, domainCatalog))
          .join(', ');
      buf.writeln('- **Services / Applicatifs** : $labels');
    }
    if (request.scope.itLayers.isNotEmpty) {
      final labels = request.scope.itLayers.map((l) => l.label).join(', ');
      buf.writeln('- **Couches IT** : $labels');
    }
    if (request.scope.scopeNotes.trim().isNotEmpty) {
      buf.writeln('- **Notes de périmètre** : ${request.scope.scopeNotes}');
    }
    buf.writeln();

    if (!request.links.isEmpty) {
      buf.writeln('## Liens & Traçabilité');
      buf.writeln();
      if (request.links.runTaskIds.isNotEmpty) {
        final labels = request.links.runTaskIds
            .map((id) => _runTaskLabel(id, runCatalog))
            .join(', ');
        buf.writeln('- **Tâches récurrentes Run** : $labels');
      }
      if (request.links.adrIds.isNotEmpty) {
        final labels = request.links.adrIds
            .map((id) => _adrLabel(id, adrCatalog))
            .join(', ');
        buf.writeln('- **ADR Design** : $labels');
      }
      if (request.links.projectId != null) {
        buf.writeln('- **Projet Spec** : `${request.links.projectId}`');
      }
      if (request.links.initiativeId != null) {
        buf.writeln('- **Initiative Spec** : `${request.links.initiativeId}`');
      }
      if (request.links.featureId != null) {
        buf.writeln('- **Feature Spec** : `${request.links.featureId}`');
      }
      if (request.links.requirementIds.isNotEmpty) {
        buf.writeln(
          '- **Exigences (EXF)** : ${request.links.requirementIds.map((id) => '`$id`').join(', ')}',
        );
      }
      if (request.links.businessRuleIds.isNotEmpty) {
        buf.writeln(
          '- **Règles métier (RG)** : ${request.links.businessRuleIds.map((id) => '`$id`').join(', ')}',
        );
      }
      if (request.links.screenIds.isNotEmpty) {
        buf.writeln(
          '- **Écrans UX (SCR)** : ${request.links.screenIds.map((id) => '`$id`').join(', ')}',
        );
      }
      if (request.links.gherkinScenarioIds.isNotEmpty) {
        buf.writeln(
          '- **Scénarios Gherkin (SCN)** : ${request.links.gherkinScenarioIds.map((id) => '`$id`').join(', ')}',
        );
      }
      if (request.links.wizardTargets.isNotEmpty) {
        final labels = request.links.wizardTargets
            .map((w) => '${w.space.label} › ${w.label}')
            .join(', ');
        buf.writeln('- **Wizards & pages SpecForge** : $labels');
      }
      final resolvedRels = runCatalog?.resolvedRelationsFor(request.id);
      if (resolvedRels != null && resolvedRels.isNotEmpty) {
        for (final rel in resolvedRels) {
          buf.writeln(
            '- **${rel.kind.label}** : ${rel.other.displayLabel} (${rel.other.status.label})',
          );
        }
      } else if (request.links.relations.isNotEmpty) {
        for (final rel in request.links.relations) {
          buf.writeln(
            '- **${rel.kind.label}** : ${_requestLabel(rel.targetRequestId, runCatalog)}',
          );
        }
      }
      buf.writeln();
    }

    if (request.activities.isNotEmpty) {
      buf.writeln('## Activité & commentaires récents');
      buf.writeln();
      for (final entry in request.activities.reversed.take(10)) {
        final date = entry.timestamp.toUtc().toIso8601String().substring(0, 16);
        buf.writeln(
          '- `$date` · **${entry.kind.label}** (${entry.author}) : ${entry.message}',
        );
      }
      buf.writeln();
    }

    buf.writeln('## Fiche YAML');
    buf.writeln();
    buf.writeln('```yaml');
    buf.writeln(
      toYaml(
        request,
        domainCatalog: domainCatalog,
        runCatalog: runCatalog,
        adrCatalog: adrCatalog,
      ),
    );
    buf.writeln('```');
    return buf.toString().trimRight();
  }

  /// Exporte une synthèse Markdown d'une liste de demandes [requests].
  static String catalogToMarkdown(
    List<RunRequest> requests, {
    DomainCatalog? domainCatalog,
    RunCatalog? runCatalog,
    AdrCatalog? adrCatalog,
  }) {
    final sorted = List<RunRequest>.from(requests)
      ..sort((a, b) => b.priorityScore.compareTo(a.priorityScore));
    final buf = StringBuffer();
    buf.writeln('# Backlog Demandes Run (${sorted.length})');
    buf.writeln();
    if (sorted.isEmpty) {
      buf.writeln('_Aucune demande enregistrée._');
      return buf.toString().trimRight();
    }
    buf.writeln(
      '| Code | Type | Titre | Statut | Impact B. | Impact T. | Complexité | Risque | Score |',
    );
    buf.writeln(
      '| --- | --- | --- | --- | --- | --- | --- | --- | ---: |',
    );
    for (final req in sorted) {
      buf.writeln(
        '| ${req.code} | ${req.type.label} | ${req.title.replaceAll('|', '/')} '
        '| ${req.status.label} | ${req.impact.business.yamlLabel} '
        '| ${req.impact.technical.yamlLabel} | ${req.complexity.label} '
        '| ${req.risk.label} | ${req.priorityScore} |',
      );
    }
    buf.writeln();
    for (final req in sorted) {
      buf.writeln('---');
      buf.writeln();
      buf.writeln(
        toMarkdown(
          req,
          domainCatalog: domainCatalog,
          runCatalog: runCatalog,
          adrCatalog: adrCatalog,
        ),
      );
      buf.writeln();
    }
    return buf.toString().trimRight();
  }

  static String _yamlScalar(String value) {
    final trimmed = value.trim();
    if (trimmed.isEmpty) return '""';
    final needsQuotes = RegExp(r'[:#\[\]\{\},&\*\!\|\>\x27"%@`]|^\s|\s$|\n')
        .hasMatch(trimmed);
    if (!needsQuotes) return trimmed;
    final escaped = trimmed.replaceAll(r'\', r'\\').replaceAll('"', r'\"');
    return '"$escaped"';
  }

  static String _domainLabel(String id, DomainCatalog? catalog) {
    if (catalog == null) return id;
    for (final domain in catalog.domains) {
      if (domain.id == id) return '${domain.domainCode} · ${domain.name}';
    }
    return id;
  }

  static String _envLabel(String id, DomainCatalog? catalog) {
    if (catalog == null) return id;
    for (final env in catalog.environments) {
      if (env.id == id) return '${env.environmentCode} · ${env.name}';
    }
    return id;
  }

  static String _serviceLabel(String id, DomainCatalog? catalog) {
    if (catalog == null) return id;
    for (final svc in catalog.microservices) {
      if (svc.id == id) return '${svc.serviceCode} · ${svc.name}';
    }
    return id;
  }

  static String _runTaskLabel(String id, RunCatalog? catalog) {
    final task = catalog?.taskById(id);
    return task == null ? id : task.displayLabel;
  }

  static String _adrLabel(String id, AdrCatalog? catalog) {
    final adr = catalog?.recordById(id);
    return adr == null ? id : '${adr.code} · ${adr.title}';
  }

  static String _requestLabel(String id, RunCatalog? catalog) {
    final req = catalog?.requestById(id);
    return req == null ? id : req.displayLabel;
  }

  static String _yamlKey(String label) => label
      .toLowerCase()
      .replaceAll(RegExp(r'[éèê]'), 'e')
      .replaceAll('à', 'a')
      .replaceAll('î', 'i')
      .replaceAll('ô', 'o')
      .replaceAll('ù', 'u')
      .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
      .replaceAll(RegExp(r'^_+|_+$'), '');
}

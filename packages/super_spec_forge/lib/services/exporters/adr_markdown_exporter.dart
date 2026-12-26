/// Exportateur Markdown MADR des Architecture Decision Records
/// ([AdrMarkdownExporter]).
library;

import 'dart:io';

import '../../models/architecture_decision_record.dart';
import '../../models/domain_catalog.dart';
import '../spec_storage_slug.dart';

/// Résultat d'un export complet des ADR sur disque.
class AdrMarkdownExportResult {
  /// Crée un résultat d'export.
  const AdrMarkdownExportResult({
    required this.outputDirectory,
    required this.indexFile,
    required this.exportedFiles,
  });

  /// Dossier cible contenant `README.md` et les fichiers `ADR-xxxx-*.md`.
  final Directory outputDirectory;

  /// Fichier index `README.md`.
  final File indexFile;

  /// Fichiers individuels générés pour chaque ADR.
  final List<File> exportedFiles;
}

/// Formate et exporte les [ArchitectureDecisionRecord] au format Markdown MADR
/// versionnable dans Git (`docs/adr/ADR-xxxx-<slug>.md` + `README.md`).
abstract final class AdrMarkdownExporter {
  /// Retourne le nom de fichier Markdown normalisé pour [record].
  static String fileNameFor(ArchitectureDecisionRecord record) {
    final slug = SpecStorageSlug.slugify(
      record.title,
      fallback: 'decision',
      separator: '-',
      maxLength: 56,
    );
    return '${record.code}-$slug.md';
  }

  /// Formate la fiche complète d'un [record] au format Markdown MADR.
  static String formatAdrMarkdown(
    ArchitectureDecisionRecord record, {
    DomainCatalog? domainCatalog,
    AdrCatalog? adrCatalog,
  }) {
    final domain = record.domainId != null && domainCatalog != null
        ? domainCatalog.domains
              .where((d) => d.id == record.domainId)
              .firstOrNull
        : null;
    final scopeText = record.scope == AdrScope.workspace
        ? 'Transverse (Workspace)'
        : 'Domaine applicatif : ${domain != null ? '${domain.name} (`${domain.domainCode}`)' : record.domainId ?? '—'}';

    final buf = StringBuffer()
      ..writeln('# ${record.code} — ${record.title}')
      ..writeln()
      ..writeln('| Attribut | Valeur |')
      ..writeln('| :--- | :--- |')
      ..writeln('| **Statut** | ${record.status.label} (`${record.status.name}`) |')
      ..writeln('| **Nature** | ${record.kind.label} (`${record.kind.name}`) |')
      ..writeln('| **Portée** | $scopeText |')
      ..writeln('| **Catégorie** | ${record.category.label} |');
    if (record.kind == AdrKind.build) {
      final stack = record.techStackId == null
          ? null
          : domainCatalog?.techStacks
                .where((s) => s.id == record.techStackId)
                .firstOrNull;
      final stackLabel = record.techStackId == null
          ? 'Aucune'
          : (stack == null
                ? '`${record.techStackId}`'
                : '${stack.name} (`${stack.code}`)');
      final layersLabel = record.buildLayers.isEmpty
          ? 'Aucune'
          : record.buildLayers.map((l) => l.label).join(', ');
      buf
        ..writeln('| **Stack Build** | $stackLabel |')
        ..writeln('| **Couches Build** | $layersLabel |');
    }
    if (record.deciders.isNotEmpty) {
      buf.writeln('| **Décideurs** | ${record.deciders.join(', ')} |');
    }
    if (record.decidedAt != null) {
      buf.writeln('| **Date de décision** | ${_formatDate(record.decidedAt!)} |');
    }
    if (record.reviewDate != null) {
      buf.writeln('| **Date de révision** | ${_formatDate(record.reviewDate!)} |');
    }
    if (record.reviewTrigger.isNotEmpty) {
      buf.writeln('| **Critère de révision** | ${record.reviewTrigger} |');
    }
    if (record.createdAt != null) {
      buf.writeln('| **Créé le** | ${_formatDate(record.createdAt!)} |');
    }
    if (record.updatedAt != null) {
      buf.writeln('| **Mis à jour le** | ${_formatDate(record.updatedAt!)} |');
    }
    if (record.tags.isNotEmpty) {
      buf.writeln(
        '| **Tags** | ${record.tags.map((t) => '`$t`').join(', ')} |',
      );
    }
    if (record.supersededById != null) {
      final successor = adrCatalog?.recordById(record.supersededById);
      final label = successor == null
          ? record.supersededById!
          : '[${successor.code} — ${successor.title}](./${fileNameFor(successor)})';
      buf.writeln('| **Remplacé par** | $label |');
    }
    if (record.supersedesIds.isNotEmpty) {
      final prevLabels = <String>[
        for (final id in record.supersedesIds)
          () {
            final prev = adrCatalog?.recordById(id);
            return prev == null
                ? id
                : '[${prev.code} — ${prev.title}](./${fileNameFor(prev)})';
          }(),
      ];
      buf.writeln('| **Remplace** | ${prevLabels.join(', ')} |');
    }
    buf.writeln();

    buf
      ..writeln('## Contexte et problème')
      ..writeln()
      ..writeln(
        record.context.trim().isEmpty
            ? '_Contexte non renseigné._'
            : record.context.trim(),
      )
      ..writeln();

    if (record.decisionDrivers.isNotEmpty) {
      buf
        ..writeln('## Critères de décision (Drivers)')
        ..writeln();
      for (final driver in record.decisionDrivers) {
        buf.writeln('- $driver');
      }
      buf.writeln();
    }

    if (record.optionsConsidered.isNotEmpty) {
      buf
        ..writeln('## Options envisagées')
        ..writeln();
      for (final opt in record.optionsConsidered) {
        buf.writeln(
          '### ${opt.isChosen ? '✅ ' : ''}${opt.title}'
          '${opt.isChosen ? ' _(Option retenue)_' : ''}',
        );
        if (opt.description.trim().isNotEmpty) {
          buf
            ..writeln()
            ..writeln(opt.description.trim());
        }
        if (opt.pros.isNotEmpty) {
          buf.writeln();
          buf.writeln('**Avantages :**');
          for (final pro in opt.pros) {
            buf.writeln('- $pro');
          }
        }
        if (opt.cons.isNotEmpty) {
          buf.writeln();
          buf.writeln('**Inconvénients / Compromis :**');
          for (final con in opt.cons) {
            buf.writeln('- $con');
          }
        }
        buf.writeln();
      }
    }

    buf
      ..writeln('## Décision retenue')
      ..writeln()
      ..writeln(
        record.decision.trim().isEmpty
            ? '_Décision en attente de rédaction._'
            : record.decision.trim(),
      )
      ..writeln();

    if (record.mermaidDiagram.isNotEmpty) {
      buf
        ..writeln('## Schéma d’architecture')
        ..writeln()
        ..writeln('```mermaid')
        ..writeln(record.mermaidDiagram)
        ..writeln('```')
        ..writeln();
    }

    if (record.systemImpacts.isNotEmpty) {
      buf
        ..writeln('## Impacts envisagés sur les applicatifs existants')
        ..writeln()
        ..writeln(
          '| Applicatif | Domaine applicatif | Type d’impact | Criticité | Rupture / Indispo | Description & Actions |',
        )
        ..writeln('| :--- | :--- | :--- | :--- | :--- | :--- |');
      for (final impact in record.systemImpacts) {
        final svc = domainCatalog?.microservices
            .where((m) => m.id == impact.systemId)
            .firstOrNull;
        final svcName = svc != null
            ? '${svc.name} (`${svc.serviceCode}` · ${svc.kind.shortLabel})'
            : (impact.systemLabel.isNotEmpty
                  ? impact.systemLabel
                  : '`${impact.systemId}`');
        final impDomainId = impact.domainId ?? svc?.domainId;
        final impDomain = impDomainId != null && domainCatalog != null
            ? domainCatalog.domains
                  .where((d) => d.id == impDomainId)
                  .firstOrNull
            : null;
        final domainLabel = impDomain?.name ?? impDomainId ?? '—';
        final breakingLabel = impact.breakingChange ? '⚠️ Oui' : 'Non';
        final actionsText = impact.requiredActions.isEmpty
            ? ''
            : ' — Actions : ${impact.requiredActions.join(' ; ')}';
        final details = '${impact.summary}$actionsText'.replaceAll('|', '\\|');
        buf.writeln(
          '| $svcName | $domainLabel | ${impact.impactType.label} | '
          '${impact.severity.label} | $breakingLabel | ${details.isEmpty ? '—' : details} |',
        );
      }
      buf.writeln();
    }

    if (record.positiveConsequences.isNotEmpty ||
        record.negativeConsequences.isNotEmpty ||
        record.risks.isNotEmpty) {
      buf
        ..writeln('## Conséquences & Risques')
        ..writeln();
      if (record.positiveConsequences.isNotEmpty) {
        buf.writeln('### Conséquences positives');
        for (final item in record.positiveConsequences) {
          buf.writeln('- $item');
        }
        buf.writeln();
      }
      if (record.negativeConsequences.isNotEmpty) {
        buf.writeln('### Compromis & conséquences négatives');
        for (final item in record.negativeConsequences) {
          buf.writeln('- $item');
        }
        buf.writeln();
      }
      if (record.risks.isNotEmpty) {
        buf.writeln('### Risques & mitigations');
        for (final item in record.risks) {
          buf.writeln('- $item');
        }
        buf.writeln();
      }
    }

    if (record.enforcementRules.isNotEmpty ||
        record.verificationCriteria.isNotEmpty) {
      buf
        ..writeln('## Règles d’application & Vérification')
        ..writeln();
      if (record.enforcementRules.isNotEmpty) {
        buf.writeln('### Règles impératives (Build & Code)');
        for (final rule in record.enforcementRules) {
          buf.writeln('- $rule');
        }
        buf.writeln();
      }
      if (record.verificationCriteria.isNotEmpty) {
        buf.writeln('### Critères de vérification (Fitness Functions)');
        for (final crit in record.verificationCriteria) {
          buf.writeln('- $crit');
        }
        buf.writeln();
      }
    }

    if (record.implementationSteps.isNotEmpty) {
      buf
        ..writeln('## Plan d’action / Migration')
        ..writeln();
      for (final step in record.implementationSteps) {
        final box = step.done ? '[x]' : '[ ]';
        final owner = step.owner.isEmpty ? '' : ' _(${step.owner})_';
        buf.writeln('- $box ${step.title}$owner');
      }
      buf.writeln();
    }

    if (record.costImpact != null || record.qualityImpacts.isNotEmpty) {
      buf
        ..writeln('## Impact FinOps & Attributs Qualité')
        ..writeln();
      if (record.costImpact != null) {
        final cost = record.costImpact!;
        if (cost.buildEffortDelta.isNotEmpty) {
          buf.writeln('- **Delta Build (CAPEX)** : ${cost.buildEffortDelta}');
        }
        if (cost.monthlyRunDelta.isNotEmpty) {
          buf.writeln('- **Delta Run mensuel (OPEX)** : ${cost.monthlyRunDelta}');
        }
        if (cost.summary.isNotEmpty) {
          buf.writeln('- **Synthèse FinOps** : ${cost.summary}');
        }
        buf.writeln();
      }
      if (record.qualityImpacts.isNotEmpty) {
        buf
          ..writeln('| Attribut Qualité | Impact | Justification |')
          ..writeln('| :--- | :--- | :--- |');
        for (final q in record.qualityImpacts) {
          buf.writeln(
            '| ${q.attribute.label} | ${q.direction.label} | '
            '${q.notes.isEmpty ? '—' : q.notes.replaceAll('|', '\\|')} |',
          );
        }
        buf.writeln();
      }
    }

    final hasLinks =
        record.techStackId != null ||
        record.buildLayers.isNotEmpty ||
        record.allImpactedServiceIds.isNotEmpty ||
        record.linkedBoundedContextIds.isNotEmpty ||
        record.linkedCapabilityIds.isNotEmpty ||
        record.linkedContractIds.isNotEmpty ||
        record.linkedValueObjectIds.isNotEmpty ||
        record.linkedUseCaseIds.isNotEmpty ||
        record.linkedSagaIds.isNotEmpty ||
        record.linkedSpecRefs.isNotEmpty;
    if (hasLinks) {
      buf
        ..writeln('## Traçabilité & Éléments impactés')
        ..writeln();
      if (record.techStackId != null) {
        final stack = domainCatalog?.techStacks
            .where((s) => s.id == record.techStackId)
            .firstOrNull;
        buf.writeln(
          '- **Stack technique** : ${stack == null ? record.techStackId : '${stack.name} (`${stack.code}`)'}',
        );
      }
      if (record.buildLayers.isNotEmpty) {
        buf.writeln(
          '- **Couches Build ciblées** : ${record.buildLayers.map((l) => '`${l.label}`').join(', ')}',
        );
      }
      if (record.allImpactedServiceIds.isNotEmpty) {
        final names = <String>[
          for (final id in record.allImpactedServiceIds)
            () {
              final svc = domainCatalog?.microservices
                  .where((m) => m.id == id)
                  .firstOrNull;
              return svc == null
                  ? '`$id`'
                  : '${svc.name} (`${svc.serviceCode}`)';
            }(),
        ];
        buf.writeln('- **Applicatifs** : ${names.join(', ')}');
      }
      if (record.linkedBoundedContextIds.isNotEmpty) {
        final names = <String>[
          for (final id in record.linkedBoundedContextIds)
            () {
              final bc = domainCatalog?.boundedContextById(id);
              return bc == null ? '`$id`' : '${bc.name} (`${bc.code}`)';
            }(),
        ];
        buf.writeln('- **Bounded Contexts** : ${names.join(', ')}');
      }
      if (record.linkedCapabilityIds.isNotEmpty) {
        final names = <String>[
          for (final id in record.linkedCapabilityIds)
            () {
              final cap = domainCatalog?.enterpriseCapabilities
                  .where((c) => c.id == id)
                  .firstOrNull;
              return cap == null ? '`$id`' : '${cap.name} (`${cap.code}`)';
            }(),
        ];
        buf.writeln('- **Business Capabilities** : ${names.join(', ')}');
      }
      if (record.linkedContractIds.isNotEmpty) {
        final names = <String>[
          for (final id in record.linkedContractIds)
            () {
              final entry = domain?.contracts?.entryById(id);
              return entry == null ? '`$id`' : '`${entry.name}`';
            }(),
        ];
        buf.writeln('- **Modèles & Contrats** : ${names.join(', ')}');
      }
      if (record.linkedValueObjectIds.isNotEmpty) {
        final allVos = [
          ...?domain?.valueObjects,
          ...?domainCatalog?.sharedValueObjects,
        ];
        final names = <String>[
          for (final id in record.linkedValueObjectIds)
            () {
              final vo = allVos.where((v) => v.id == id).firstOrNull;
              return vo == null ? '`$id`' : '`${vo.technicalName}` (${vo.name})';
            }(),
        ];
        buf.writeln('- **Value Objects** : ${names.join(', ')}');
      }
      if (record.linkedUseCaseIds.isNotEmpty) {
        final names = <String>[
          for (final id in record.linkedUseCaseIds)
            () {
              final uc = domain?.useCaseOrchestration?.useCases
                  .where((u) => u.id == id)
                  .firstOrNull;
              return uc == null ? '`$id`' : '${uc.code} · `${uc.name}`';
            }(),
        ];
        buf.writeln('- **Cas d’usage** : ${names.join(', ')}');
      }
      if (record.linkedSagaIds.isNotEmpty) {
        final names = <String>[
          for (final id in record.linkedSagaIds)
            () {
              final saga = domain?.useCaseOrchestration?.sagas
                  .where((s) => s.id == id)
                  .firstOrNull;
              return saga == null
                  ? '`$id`'
                  : '${saga.code} · `${saga.name}`';
            }(),
        ];
        buf.writeln('- **Sagas** : ${names.join(', ')}');
      }
      if (record.linkedSpecRefs.isNotEmpty) {
        buf.writeln(
          '- **Références Spec** : ${record.linkedSpecRefs.map((r) => '`$r`').join(', ')}',
        );
      }
      buf.writeln();
    }

    return SpecStorageIo.normalizeLf(buf.toString());
  }

  /// Formate le fichier index `README.md` récapitulant tous les ADR du catalogue.
  static String formatIndexMarkdown(
    AdrCatalog adrCatalog, {
    DomainCatalog? domainCatalog,
  }) {
    final domainNames = <String, String>{
      if (domainCatalog != null)
        for (final d in domainCatalog.domains) d.id: d.name,
    };
    final buf = StringBuffer()
      ..writeln('# Architecture Decision Records (ADR)')
      ..writeln()
      ..writeln(
        'Registre des décisions d’architecture structurantes du workspace (${adrCatalog.records.length} fiche(s)).',
      )
      ..writeln();

    if (adrCatalog.isEmpty) {
      buf.writeln('_Aucun ADR enregistré pour le moment._');
      return SpecStorageIo.normalizeLf(buf.toString());
    }

    buf
      ..writeln(
        '| Code | Titre | Nature | Statut | Portée | Catégorie | Systèmes impactés | Date |',
      )
      ..writeln('| :--- | :--- | :--- | :--- | :--- | :--- | :--- | :--- |');
    for (final adr in adrCatalog.records) {
      final scopeLabel = adr.scope == AdrScope.workspace
          ? 'Transverse'
          : (domainNames[adr.domainId] ??
                adr.domainId ??
                'Domaine applicatif');
      final date = adr.decidedAt ?? adr.updatedAt ?? adr.createdAt;
      final dateLabel = date == null ? '—' : _formatDate(date);
      final file = fileNameFor(adr);
      final impactCount = adr.systemImpacts.length;
      final impactLabel = impactCount == 0
          ? '—'
          : '$impactCount système(s)';
      buf.writeln(
        '| [${adr.code}](./$file) | ${adr.title} | ${adr.kind.label} | ${adr.status.label} | '
        '$scopeLabel | ${adr.category.label} | $impactLabel | $dateLabel |',
      );
    }
    buf.writeln();

    final hasRelations = adrCatalog.records.any(
      (r) => r.supersedesIds.isNotEmpty || r.supersededById != null,
    );
    if (hasRelations) {
      buf
        ..writeln('## Graphe des évolutions & remplacements')
        ..writeln()
        ..writeln('```mermaid')
        ..writeln('flowchart LR');
      for (final adr in adrCatalog.records) {
        final safeTitle = adr.title.replaceAll('"', '\'');
        buf.writeln('  ${adr.code}["${adr.code}: $safeTitle"]');
      }
      for (final adr in adrCatalog.records) {
        for (final prevId in adr.supersedesIds) {
          final prev = adrCatalog.recordById(prevId);
          if (prev != null) {
            buf.writeln('  ${prev.code} -->|remplacé par| ${adr.code}');
          }
        }
      }
      buf
        ..writeln('```')
        ..writeln();
    }
    return SpecStorageIo.normalizeLf(buf.toString());
  }

  /// Exporte l'index `README.md` et chaque ADR dans [outputDirectory] (ex. `<workspace>/docs/adr`).
  static Future<AdrMarkdownExportResult> exportToDirectory(
    Directory outputDirectory,
    AdrCatalog adrCatalog, {
    DomainCatalog? domainCatalog,
  }) async {
    await outputDirectory.create(recursive: true);
    var tmpCounter = 0;
    int nextTmp() => tmpCounter++;

    final sep = Platform.pathSeparator;
    final indexFile = File('${outputDirectory.path}${sep}README.md');
    await SpecStorageIo.writeTextAtomicallyIfChanged(
      indexFile,
      formatIndexMarkdown(adrCatalog, domainCatalog: domainCatalog),
      nextTmpId: nextTmp,
    );

    final keepFiles = <String>{'README.md'};
    final exportedFiles = <File>[];
    final usedLower = <String>{'readme.md'};
    for (final adr in adrCatalog.records) {
      var name = fileNameFor(adr);
      if (!usedLower.add(name.toLowerCase())) {
        final suffix = SpecStorageSlug.shortSuffixFromId(adr.id);
        name = '${name.substring(0, name.length - 3)}__$suffix.md';
        usedLower.add(name.toLowerCase());
      }
      keepFiles.add(name);
      final file = File('${outputDirectory.path}$sep$name');
      await SpecStorageIo.writeTextAtomicallyIfChanged(
        file,
        formatAdrMarkdown(
          adr,
          domainCatalog: domainCatalog,
          adrCatalog: adrCatalog,
        ),
        nextTmpId: nextTmp,
      );
      exportedFiles.add(file);
    }

    await SpecStorageIo.pruneUnexpectedFiles(
      outputDirectory,
      keepFiles,
      extension: '.md',
    );

    return AdrMarkdownExportResult(
      outputDirectory: outputDirectory,
      indexFile: indexFile,
      exportedFiles: exportedFiles,
    );
  }

  static String _formatDate(DateTime dt) {
    final utc = dt.toUtc();
    final y = utc.year.toString().padLeft(4, '0');
    final m = utc.month.toString().padLeft(2, '0');
    final d = utc.day.toString().padLeft(2, '0');
    return '$y-$m-$d';
  }
}

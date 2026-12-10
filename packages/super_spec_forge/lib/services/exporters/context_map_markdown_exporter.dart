/// Exporteur Markdown & Mermaid de la cartographie d'entreprise :
/// Capability Map, Bounded Contexts, Context Map DDD (Relations & Dépendances)
/// et Modèle C4 (Niveau 1 `C4Context` et Niveau 2 `C4Container`)
/// ([ContextMapMarkdownExporter]).
library;

import '../../models/c4_architecture_spec.dart';
import '../../models/context_map_spec.dart';
import '../../models/domain_catalog.dart';
import '../../models/system_capability.dart';

/// Génère un dossier d'architecture Markdown illustré de diagrammes Mermaid
/// à partir d'un [DomainCatalog].
abstract final class ContextMapMarkdownExporter {
  /// Exporte le dossier complet couvrant les 5 couches de l'architecture.
  static String exportFullDossier(
    DomainCatalog catalog, {
    String? workspaceTitle,
  }) {
    final title = (workspaceTitle ?? catalog.c4Architecture.systemTitle).trim();
    final headerTitle = title.isEmpty ? 'Architecture d’Entreprise' : title;
    final b = StringBuffer()
      ..writeln('# Cartographie SI — $headerTitle')
      ..writeln()
      ..writeln(
        '> Continuum architectural : **Capability Map → Bounded Contexts → '
        'Context Map (DDD) → Applicatifs / Microservices → Modèle C4**.',
      )
      ..writeln()
      ..writeln('| Couche | Volume |')
      ..writeln('| --- | ---: |')
      ..writeln(
        '| Capabilities d’entreprise | ${catalog.enterpriseCapabilities.length} |',
      )
      ..writeln('| Domaines applicatifs | ${catalog.domains.length} |')
      ..writeln('| Bounded Contexts | ${catalog.boundedContexts.length} |')
      ..writeln('| Relations DDD | ${catalog.contextMapRelations.length} |')
      ..writeln('| Dépendances | ${catalog.contextDependencies.length} |')
      ..writeln('| Applicatifs / Systèmes | ${catalog.microservices.length} |')
      ..writeln(
        '| Conteneurs C4 | ${catalog.c4Architecture.containers.length} |',
      )
      ..writeln(
        '| Composants C4 L3 | ${catalog.c4Architecture.components.length} |',
      )
      ..writeln(
        '| Fonctions métier & Produits | ${catalog.businessFunctions.length + catalog.products.length} |',
      )
      ..writeln(
        '| Value Streams & Processus | ${catalog.valueStreams.length + catalog.businessProcesses.length} |',
      )
      ..writeln();

    // 1. Capability Map
    b
      ..writeln('## 1. Capability Map')
      ..writeln();
    if (catalog.enterpriseCapabilities.isEmpty) {
      b.writeln('_Aucune capability d’entreprise déclarée._');
    } else {
      b
        ..writeln('```mermaid')
        ..writeln(buildCapabilityMapMermaid(catalog))
        ..writeln('```')
        ..writeln()
        ..writeln(
          '| Capability | Classification | Maturité | Owner Team | Bounded Contexts |',
        )
        ..writeln('| --- | --- | --- | --- | --- |');
      for (final cap in catalog.enterpriseCapabilities) {
        final prefix = cap.isRoot ? '**${_md(cap.name)}**' : '↳ ${_md(cap.name)}';
        final bcNames = cap.linkedBoundedContextIds
            .map((id) => catalog.boundedContextById(id)?.name ?? id)
            .join(', ');
        b.writeln(
          '| $prefix (`${cap.code}`) | ${cap.strategicType.label} | '
          '${cap.maturity.label} | ${_md(cap.ownerTeam.isEmpty ? '—' : cap.ownerTeam)} | '
          '${_md(bcNames.isEmpty ? '—' : bcNames)} |',
        );
      }
    }
    b.writeln();

    // 2. Bounded Contexts
    b
      ..writeln('## 2. Bounded Contexts')
      ..writeln();
    if (catalog.boundedContexts.isEmpty) {
      b.writeln('_Aucun Bounded Context déclaré._');
    } else {
      for (final bc in catalog.boundedContexts) {
        final domain = catalog.domains
            .where((d) => d.id == bc.domainId)
            .firstOrNull;
        b
          ..writeln(
            '### ${_md(bc.name)} (`${bc.code}`) — ${bc.strategicType.label}',
          )
          ..writeln();
        b.writeln('- **Domaine applicatif** : ${_md(domain?.name ?? bc.domainId)}');
        b.writeln(
          '- **Owner Team** : ${_md(bc.ownerTeam.isEmpty ? 'Non assignée' : bc.ownerTeam)}',
        );
        b.writeln(
          '- **Classification DDD** : `${bc.strategicType.label}` (${bc.strategicType.description})',
        );
        if (bc.description.trim().isNotEmpty) {
          b.writeln('- **Responsabilité** : ${_md(bc.description)}');
        }
        if (bc.ubiquitousLanguageSummary.trim().isNotEmpty) {
          b.writeln(
            '- **Langage ubiquitaire** : ${_md(bc.ubiquitousLanguageSummary)}',
          );
        }
        final apps = bc.systemIds
            .map((id) => catalog.serviceById(id))
            .whereType<Microservice>()
            .map((s) => '${s.name} (${s.kind.shortLabel})')
            .toList();
        b.writeln(
          '- **Applicatifs / Microservices** : ${apps.isEmpty ? '—' : _md(apps.join(', '))}',
        );
        if (bc.exposedApis.isNotEmpty) {
          b.writeln('- **API exposées (${bc.exposedApis.length})** :');
          for (final api in bc.exposedApis) {
            final ep = api.endpoint.isEmpty ? '' : ' — `${api.endpoint}`';
            final sla = api.sla.isEmpty ? '' : ' (SLA : ${_md(api.sla)})';
            b.writeln(
              '  - `${api.protocol}` **${_md(api.name)}**$ep$sla',
            );
          }
        } else {
          b.writeln('- **API exposées** : —');
        }
        if (bc.publishedEvents.isNotEmpty) {
          b.writeln('- **Events publiés (${bc.publishedEvents.length})** :');
          for (final ev in bc.publishedEvents) {
            final channel = ev.channel.isEmpty ? '' : ' sur `${ev.channel}`';
            final payload = ev.payloadSummary.isEmpty
                ? ''
                : ' (`${ev.payloadSummary.join(', ')}`)';
            b.writeln('  - **${_md(ev.name)}**$channel$payload');
          }
        } else {
          b.writeln('- **Events publiés** : —');
        }
        b.writeln();
      }
    }

    // 3. Context Map (Relations DDD & Dépendances)
    b
      ..writeln('## 3. Context Map (Relations DDD & Dépendances)')
      ..writeln();
    if (catalog.boundedContexts.isEmpty &&
        catalog.contextMapRelations.isEmpty &&
        catalog.contextDependencies.isEmpty) {
      b.writeln('_Aucun élément de Context Map défini._');
    } else {
      b
        ..writeln('```mermaid')
        ..writeln(buildContextMapMermaid(catalog))
        ..writeln('```')
        ..writeln();
      if (catalog.contextMapRelations.isNotEmpty) {
        b
          ..writeln('### Relations DDD')
          ..writeln()
          ..writeln(
            '| Upstream | Pattern DDD | Downstream | Mode | Criticité | Contrats / Events |',
          )
          ..writeln('| --- | --- | --- | --- | --- | --- |');
        for (final rel in catalog.contextMapRelations) {
          final up =
              catalog.boundedContextById(rel.upstreamContextId)?.name ??
              rel.upstreamContextId;
          final down =
              catalog.boundedContextById(rel.downstreamContextId)?.name ??
              rel.downstreamContextId;
          final items = [...rel.consumedApis, ...rel.consumedEvents];
          b.writeln(
            '| ${_md(up)} | **${rel.relationType.shortCode}** (${rel.relationType.label}) | '
            '${_md(down)} | ${rel.dependencyMode.shortLabel} | '
            '${rel.criticality.label} | ${_md(items.isEmpty ? '—' : items.join(', '))} |',
          );
        }
        b.writeln();
      }
      if (catalog.contextDependencies.isNotEmpty) {
        b
          ..writeln('### Dépendances techniques & externes')
          ..writeln()
          ..writeln(
            '| Source | Cible | Mode | Protocole | Criticité | Contrat / Event |',
          )
          ..writeln('| --- | --- | --- | --- | --- | --- |');
        for (final dep in catalog.contextDependencies) {
          final srcBc =
              catalog.boundedContextById(dep.sourceContextId)?.name ??
              dep.sourceContextId;
          final targetName = dep.targetSystemId != null
              ? (catalog.serviceById(dep.targetSystemId)?.name ??
                    dep.targetSystemId!)
              : (catalog.boundedContextById(dep.targetContextId)?.name ??
                    dep.targetContextId ??
                    '—');
          b.writeln(
            '| ${_md(srcBc)} | ${_md(targetName)} | ${dep.mode.shortLabel} | '
            '${_md(dep.protocol.isEmpty ? '—' : dep.protocol)} | '
            '${dep.criticality.label} | '
            '${_md(dep.contractOrEvent.isEmpty ? '—' : dep.contractOrEvent)} |',
          );
        }
        b.writeln();
      }
    }

    // 4. Modèle C4 — System Context
    b
      ..writeln('## 4. Modèle C4 — Niveau 1 : System Context')
      ..writeln()
      ..writeln('```mermaid')
      ..writeln(buildC4ContextMermaid(catalog))
      ..writeln('```')
      ..writeln();

    // 5. Modèle C4 — Container Diagram
    b
      ..writeln('## 5. Modèle C4 — Niveau 2 : Container Diagram')
      ..writeln()
      ..writeln('```mermaid')
      ..writeln(buildC4ContainerMermaid(catalog))
      ..writeln('```')
      ..writeln();

    // 6. Modèle C4 — Component Diagram (L3)
    if (catalog.c4Architecture.components.isNotEmpty) {
      b
        ..writeln('## 6. Modèle C4 — Niveau 3 : Component Diagram')
        ..writeln()
        ..writeln('```mermaid')
        ..writeln(buildC4ComponentMermaid(catalog))
        ..writeln('```')
        ..writeln();
    }

    // 7. Fonctions métier, Produits, Value Streams & Processus
    if (catalog.businessFunctions.isNotEmpty ||
        catalog.products.isNotEmpty ||
        catalog.valueStreams.isNotEmpty ||
        catalog.businessProcesses.isNotEmpty) {
      b
        ..writeln('## 7. Architecture d’entreprise — Fonctions, Produits, Value Streams & Processus')
        ..writeln();
      for (final fn in catalog.businessFunctions) {
        b.writeln('- **Fonction métier** : ${_md(fn.name)} (`${fn.code}`)');
      }
      for (final prod in catalog.products) {
        b.writeln(
          '- **Produit** : ${_md(prod.name)} (`${prod.code}` · ${prod.strategicType.label})',
        );
      }
      for (final vs in catalog.valueStreams) {
        final steps = vs.steps.map((s) => s.name).join(' → ');
        b.writeln(
          '- **Value Stream** : ${_md(vs.name)} (`${vs.code}`)'
          '${steps.isEmpty ? '' : ' — $steps'}',
        );
      }
      for (final proc in catalog.businessProcesses) {
        final steps = proc.steps.map((s) => s.name).join(' → ');
        b.writeln(
          '- **Processus** : ${_md(proc.name)} (`${proc.code}`)'
          '${steps.isEmpty ? '' : ' — $steps'}',
        );
      }
      b.writeln();
    }

    return b.toString();
  }

  /// Construit le diagramme Mermaid `C4Component` (Niveau 3).
  static String buildC4ComponentMermaid(DomainCatalog catalog) {
    final b = StringBuffer()..writeln('C4Component');
    for (final container in catalog.c4Architecture.containers) {
      final comps = catalog.c4Architecture.components
          .where((c) => c.containerId == container.id)
          .toList();
      if (comps.isEmpty) continue;
      b.writeln(
        '  Container_Boundary(${_mermaidId('c4', container.id)}, "${_mermaidText(container.name)}") {',
      );
      for (final comp in comps) {
        b.writeln(
          '    Component(${_mermaidId('c4c', comp.id)}, "${_mermaidText(comp.name)}", "${_mermaidText(comp.technology.isEmpty ? comp.kind.label : comp.technology)}", "${_mermaidText(comp.description)}")',
        );
      }
      b.writeln('  }');
    }
    return b.toString().trimRight();
  }

  /// Construit le diagramme Mermaid de la Capability Map groupée par
  /// classification stratégique (`Core` / `Supporting` / `Generic`).
  static String buildCapabilityMapMermaid(DomainCatalog catalog) {
    final b = StringBuffer()
      ..writeln('flowchart TB')
      ..writeln(
        '  classDef core fill:#e8f0fe,stroke:#1a73e8,stroke-width:2px,color:#0d3c78',
      )
      ..writeln(
        '  classDef supporting fill:#fef7e0,stroke:#f9ab00,stroke-width:1.5px,color:#6b4600',
      )
      ..writeln(
        '  classDef generic fill:#f1f3f4,stroke:#5f6368,stroke-width:1px,color:#3c4043',
      );
    for (final type in CapabilityStrategicType.values) {
      final items = catalog.enterpriseCapabilities
          .where((c) => c.strategicType == type)
          .toList();
      if (items.isEmpty) continue;
      b.writeln('  subgraph sg_${type.name}["${type.label} — ${type.description}"]');
      for (final cap in items) {
        final nodeId = _mermaidId('cap', cap.id);
        final owner = cap.ownerTeam.trim().isEmpty
            ? ''
            : '<br/><sub>${_mermaidText(cap.ownerTeam)}</sub>';
        b.writeln(
          '    $nodeId["${_mermaidText(cap.name)}$owner"]:::${type.name}',
        );
      }
      b.writeln('  end');
    }
    for (final cap in catalog.enterpriseCapabilities) {
      if (cap.parentCapabilityId != null &&
          cap.parentCapabilityId!.isNotEmpty) {
        b.writeln(
          '  ${_mermaidId('cap', cap.parentCapabilityId!)} --> ${_mermaidId('cap', cap.id)}',
        );
      }
    }
    return b.toString().trimRight();
  }

  /// Construit le diagramme Mermaid `flowchart LR` du Context Map DDD.
  static String buildContextMapMermaid(DomainCatalog catalog) {
    final b = StringBuffer()
      ..writeln('flowchart LR')
      ..writeln(
        '  classDef core fill:#e8f0fe,stroke:#1a73e8,stroke-width:2.5px,color:#0d3c78',
      )
      ..writeln(
        '  classDef supporting fill:#fef7e0,stroke:#e37400,stroke-width:2px,color:#6b4600',
      )
      ..writeln(
        '  classDef generic fill:#f1f3f4,stroke:#5f6368,stroke-width:1.5px,color:#3c4043',
      )
      ..writeln(
        '  classDef external fill:#fce8e6,stroke:#c5221f,stroke-width:1.5px,stroke-dasharray: 5 3,color:#8c1d18',
      );

    final domainGroups = <String, List<BoundedContext>>{};
    for (final bc in catalog.boundedContexts) {
      domainGroups.putIfAbsent(bc.domainId, () => <BoundedContext>[]).add(bc);
    }

    for (final entry in domainGroups.entries) {
      final domain = catalog.domains
          .where((d) => d.id == entry.key)
          .firstOrNull;
      final sgId = _mermaidId('dom', entry.key);
      b.writeln(
        '  subgraph $sgId["Domaine : ${_mermaidText(domain?.name ?? entry.key)}"]',
      );
      for (final bc in entry.value) {
        final nodeId = _mermaidId('bc', bc.id);
        final team = bc.ownerTeam.trim().isEmpty
            ? ''
            : '<br/>Team: ${_mermaidText(bc.ownerTeam)}';
        final counters =
            '<br/>[${bc.strategicType.label} · ${bc.exposedApis.length} API · ${bc.publishedEvents.length} Evt]';
        b.writeln(
          '    $nodeId["${_mermaidText(bc.name)}$team$counters"]:::${bc.strategicType.name}',
        );
      }
      b.writeln('  end');
    }

    final referencedExternalIds = <String>{
      for (final dep in catalog.contextDependencies)
        if (dep.targetSystemId != null && dep.targetContextId == null)
          dep.targetSystemId!,
    };
    for (final extId in referencedExternalIds) {
      final svc = catalog.serviceById(extId);
      final nodeId = _mermaidId('ext', extId);
      b.writeln(
        '  $nodeId[["${_mermaidText(svc?.name ?? extId)}<br/>(${svc?.kind.shortLabel ?? 'Externe'})"]]:::external',
      );
    }

    for (final rel in catalog.contextMapRelations) {
      final up = _mermaidId('bc', rel.upstreamContextId);
      final down = _mermaidId('bc', rel.downstreamContextId);
      final label = _mermaidText(
        '${rel.relationType.shortCode} · ${rel.dependencyMode.shortLabel}',
      );
      if (rel.relationType.isSymmetric) {
        b.writeln('  $up <-->|"$label"| $down');
      } else {
        final arrow = rel.dependencyMode == ContextDependencyMode.asyncEvent
            ? '-.->'
            : '-->';
        b.writeln('  $up $arrow|"$label"| $down');
      }
    }

    for (final dep in catalog.contextDependencies) {
      final src = _mermaidId('bc', dep.sourceContextId);
      final dst = dep.targetContextId != null
          ? _mermaidId('bc', dep.targetContextId!)
          : _mermaidId('ext', dep.targetSystemId!);
      final label = _mermaidText(
        dep.contractOrEvent.trim().isNotEmpty
            ? '${dep.mode.shortLabel}: ${dep.contractOrEvent}'
            : dep.mode.label,
      );
      final arrow = dep.mode == ContextDependencyMode.asyncEvent ? '-.->' : '-->';
      b.writeln('  $src $arrow|"$label"| $dst');
    }

    return b.toString().trimRight();
  }

  /// Construit le diagramme Mermaid `C4Context` (Niveau 1 : System Context).
  static String buildC4ContextMermaid(DomainCatalog catalog) {
    final c4 = catalog.c4Architecture;
    final title = c4.systemTitle.trim().isEmpty
        ? 'System Context'
        : c4.systemTitle.trim();
    final b = StringBuffer()
      ..writeln('C4Context')
      ..writeln('  title System Context — ${_c4Text(title)}');

    for (final actor in c4.actors) {
      final fn = actor.isExternal ? 'Person_Ext' : 'Person';
      b.writeln(
        '  $fn(${_mermaidId('n', actor.id)}, "${_c4Text(actor.name)}", "${_c4Text(actor.description)}")',
      );
    }

    for (final bc in catalog.boundedContexts) {
      final desc = [
        bc.strategicType.label,
        if (bc.ownerTeam.isNotEmpty) 'Team: ${bc.ownerTeam}',
        if (bc.description.isNotEmpty) bc.description,
      ].join(' · ');
      b.writeln(
        '  System(${_mermaidId('n', bc.id)}, "${_c4Text(bc.name)}", "${_c4Text(desc)}")',
      );
    }

    final externalContainers = c4.containers
        .where((c) => c.kind.isExternal)
        .toList();
    for (final ext in externalContainers) {
      b.writeln(
        '  System_Ext(${_mermaidId('n', ext.id)}, "${_c4Text(ext.name)}", "${_c4Text(ext.description.isEmpty ? ext.technology : ext.description)}")',
      );
    }

    // Mapper les relations C4 au niveau System Context (conteneur interne → son BC).
    final containerToBc = <String, String>{
      for (final c in c4.containers)
        if (!c.kind.isExternal && c.boundedContextId != null)
          c.id: c.boundedContextId!,
    };
    final emittedPairs = <String>{};
    for (final rel in c4.relations) {
      final src = containerToBc[rel.sourceId] ?? rel.sourceId;
      final dst = containerToBc[rel.targetId] ?? rel.targetId;
      if (src == dst) continue;
      final key = '$src->$dst:${rel.label}';
      if (!emittedPairs.add(key)) continue;
      b.writeln(
        '  Rel(${_mermaidId('n', src)}, ${_mermaidId('n', dst)}, "${_c4Text(rel.label)}", "${_c4Text(rel.technology)}")',
      );
    }

    for (final rel in catalog.contextMapRelations) {
      final key = '${rel.downstreamContextId}->${rel.upstreamContextId}';
      if (emittedPairs.any((k) => k.startsWith('$key:'))) continue;
      b.writeln(
        '  Rel(${_mermaidId('n', rel.downstreamContextId)}, ${_mermaidId('n', rel.upstreamContextId)}, "${_c4Text(rel.relationType.shortCode)}", "${_c4Text(rel.protocol.isEmpty ? rel.dependencyMode.label : rel.protocol)}")',
      );
    }

    return b.toString().trimRight();
  }

  /// Construit le diagramme Mermaid `C4Container` (Niveau 2 : Container Diagram).
  static String buildC4ContainerMermaid(DomainCatalog catalog) {
    final c4 = catalog.c4Architecture;
    final title = c4.systemTitle.trim().isEmpty
        ? 'Container Diagram'
        : c4.systemTitle.trim();
    final b = StringBuffer()
      ..writeln('C4Container')
      ..writeln('  title Container Diagram — ${_c4Text(title)}');

    for (final actor in c4.actors) {
      final fn = actor.isExternal ? 'Person_Ext' : 'Person';
      b.writeln(
        '  $fn(${_mermaidId('n', actor.id)}, "${_c4Text(actor.name)}", "${_c4Text(actor.description)}")',
      );
    }

    final byBc = <String, List<C4ContainerNode>>{};
    final standalone = <C4ContainerNode>[];
    for (final container in c4.containers) {
      if (container.kind.isExternal) {
        b.writeln(
          '  System_Ext(${_mermaidId('n', container.id)}, "${_c4Text(container.name)}", "${_c4Text(container.description.isEmpty ? container.technology : container.description)}")',
        );
      } else if (container.boundedContextId != null &&
          container.boundedContextId!.isNotEmpty) {
        byBc
            .putIfAbsent(container.boundedContextId!, () => <C4ContainerNode>[])
            .add(container);
      } else {
        standalone.add(container);
      }
    }

    for (final entry in byBc.entries) {
      final bc = catalog.boundedContextById(entry.key);
      final label = bc == null
          ? entry.key
          : '${bc.name} (${bc.strategicType.label})';
      b.writeln('  System_Boundary(${_mermaidId('bnd', entry.key)}, "${_c4Text(label)}") {');
      for (final c in entry.value) {
        b.writeln('    ${_c4ContainerLine(c)}');
      }
      b.writeln('  }');
    }

    for (final c in standalone) {
      b.writeln('  ${_c4ContainerLine(c)}');
    }

    final validIds = <String>{
      for (final a in c4.actors) a.id,
      for (final c in c4.containers) c.id,
    };
    for (final rel in c4.relations) {
      if (!validIds.contains(rel.sourceId) || !validIds.contains(rel.targetId)) {
        continue;
      }
      b.writeln(
        '  Rel(${_mermaidId('n', rel.sourceId)}, ${_mermaidId('n', rel.targetId)}, "${_c4Text(rel.label)}", "${_c4Text(rel.technology)}")',
      );
    }

    return b.toString().trimRight();
  }

  static String _c4ContainerLine(C4ContainerNode c) {
    final fn = switch (c.kind) {
      C4ContainerKind.database || C4ContainerKind.cache => 'ContainerDb',
      C4ContainerKind.messageBroker => 'ContainerQueue',
      _ => 'Container',
    };
    final tech = c.technology.isEmpty ? c.kind.label : c.technology;
    return '$fn(${_mermaidId('n', c.id)}, "${_c4Text(c.name)}", "${_c4Text(tech)}", "${_c4Text(c.description)}")';
  }

  static String _mermaidId(String prefix, String raw) {
    final cleaned = raw.replaceAll(RegExp(r'[^a-zA-Z0-9_]'), '_');
    return '${prefix}_$cleaned';
  }

  static String _mermaidText(String raw) => raw
      .replaceAll('"', "'")
      .replaceAll('\n', ' ')
      .replaceAll('[', '(')
      .replaceAll(']', ')')
      .trim();

  static String _c4Text(String raw) =>
      raw.replaceAll('"', "'").replaceAll('\n', ' ').trim();

  static String _md(String raw) =>
      raw.replaceAll('|', r'\|').replaceAll('\n', ' ').trim();
}

/// Constructeur de prompts IA dédié à la génération d'un aperçu de code
/// **JavaScript pur (ES2022)** autonome pour la **Couche Domain** d'un objet
/// métier (`HexagonalDomainLayerSpec`) ou d'une de ses fiches unitaires
/// (`Invariant`, `State changing`, `Query`, `Policy Service`, `Factory`,
/// `Domain event`, `Persistence policy`) ([DomainLayerJsPreviewAi]).
library;

import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../models/business_object_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_contracts.dart';
import '../models/domain_layer_spec.dart';

/// Assemble les prompts contextuels pour prévisualiser en JavaScript pur ES2022
/// (exécutable dans QuickJS) la couche Domain complète d'un modèle ou l'un de
/// ses comportements unitaires.
abstract final class DomainLayerJsPreviewAi {
  /// Instruction système guidant l'IA pour produire un script JavaScript pur
  /// ES2022 centré sur la Couche Domain et exécutable dans QuickJS.
  static const String systemInstruction = '''
Tu es un architecte logiciel senior spécialisé en Domain-Driven Design (DDD), Architecture Hexagonale et JavaScript moderne.
Ta mission est de générer un aperçu complet et pédagogique en **JavaScript pur (ES2022)** autonome, directement exécutable dans une sandbox QuickJS locale, pour la **Couche Domain** d'un objet métier.

RÈGLES STRICTES :
1. **JavaScript pur uniquement** : zéro TypeScript (aucune annotation de type TS, aucun `interface`, aucun `implements`, aucun `enum`), zéro dépendance externe, zéro `import`/`require`, zéro `export` au niveau racine (le script est exécuté directement en mode script dans QuickJS). Documente les types et paramètres via JSDoc (`@param`, `@returns`).
2. **Modèle Domain fidèle** :
   - Définis les classes d'erreurs du domaine dédiées (`class ...Error extends Error`).
   - Définis la classe de l'objet métier (entité / agrégat / composant) avec ses attributs, son état de cycle de vie si présent, et ses méthodes internes fidèles aux noms anglais spécifiés.
   - Respecte l'isolation pure de la couche Domain (aucun I/O réel, aucun framework ; simule les ports Repository ou collaborateurs en mémoire uniquement si la fiche ciblée est `Persistence policy` ou `Policy Services`).
3. **Exécution immédiate en sandbox QuickJS** :
   - Termine le fichier par une section `// === Démonstration exécutable (Sandbox QuickJS) ===` qui exécute au moins un scénario nominal valide ET un scénario d'erreur / refus de garde (try/catch) avec des traces lisibles via `console.log(...)`.
   - N'utilise pas d'API Node/Browser indisponibles dans QuickJS (`fetch`, `setTimeout`, `fs`, `process`, `window`, `document`). Privilégie un code synchrone (sans `async`/`await` top-level).
4. **Format de sortie** :
   - Réponds UNIQUEMENT avec le code JavaScript pur (pas de prose avant ni après, pas de balises Markdown ```).
''';

  /// Construit le prompt pour l'agrégat / modèle complet avec les 7 sections
  /// de sa [HexagonalDomainLayerSpec].
  static String buildFullDomainLayerPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
  }) {
    final object = document.objectFor(entry);
    final layer = document.domainLayerFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain complète de l’objet métier ci-dessous, couvrant toutes les sections renseignées de sa Couche Domain (Invariants, State changing, Query, Policy Services, Factory, Domain events, et un Repository en mémoire reflétant sa Persistence policy) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);

    final activeRules = document
        .businessRulesFor(entry)
        .where((r) => r.active)
        .toList(growable: false);
    if (activeRules.isNotEmpty) {
      buf.writeln('\nRÈGLES DE GESTION (${activeRules.length}) :');
      for (final rule in activeRules) {
        final clauses = <String>[
          if (rule.trigger.trim().isNotEmpty) 'Quand ${rule.trigger.trim()}',
          if (rule.condition.trim().isNotEmpty) 'Si ${rule.condition.trim()}',
          if (rule.effect.trim().isNotEmpty) 'Alors ${rule.effect.trim()}',
          if (rule.errorMessage.trim().isNotEmpty)
            'Erreur: ${rule.errorMessage.trim()}',
        ];
        buf.writeln(
          '- ${rule.code.isEmpty ? rule.id : rule.code} · ${rule.title}'
          ' (${rule.category.label})'
          '${rule.targetAttributes.isEmpty ? '' : ' | attributs: ${rule.targetAttributes.join(', ')}'}'
          '${clauses.isEmpty ? '' : ' | ${clauses.join(' ; ')}'}',
        );
      }
    }

    if (layer.invariants.isNotEmpty) {
      buf.writeln('\nINVARIANTS (${layer.invariants.length}) :');
      for (final inv in layer.invariants) {
        buf.writeln(
          '- ${inv.code.isEmpty ? inv.title : '${inv.code} · ${inv.title}'}'
          ' | méthodes: ${inv.effectiveAssociatedMethods.join(', ')}'
          '${inv.effectiveRules.isEmpty ? '' : ' | règles: ${inv.effectiveRules.join(' ; ')}'}'
          '${inv.violationError.isEmpty ? '' : ' | erreur: ${inv.violationError}'}',
        );
      }
    }

    if (layer.stateChanges.isNotEmpty) {
      buf.writeln('\nSTATE CHANGING (${layer.stateChanges.length}) :');
      for (final cmd in layer.stateChanges) {
        buf.writeln(
          '- ${cmd.effectiveTitle}'
          ' | méthodes: ${cmd.effectiveAssociatedMethods.join(', ')}'
          '${cmd.effectiveRules.isEmpty ? '' : ' | règles: ${cmd.effectiveRules.join(' ; ')}'}'
          '${cmd.emittedEvents.isEmpty ? '' : ' | events: ${cmd.emittedEvents.join(', ')}'}'
          '${cmd.domainErrors.isEmpty ? '' : ' | erreurs: ${cmd.domainErrors.join(', ')}'}',
        );
      }
    }

    if (layer.queries.isNotEmpty) {
      buf.writeln('\nQUERY (${layer.queries.length}) :');
      for (final qry in layer.queries) {
        buf.writeln(
          '- ${qry.effectiveTitle}'
          ' | méthodes: ${qry.effectiveAssociatedMethods.join(', ')}'
          ' | retour: ${qry.returnType}'
          '${qry.effectiveRules.isEmpty ? '' : ' | règles: ${qry.effectiveRules.join(' ; ')}'}',
        );
      }
    }

    if (layer.policyServices.isNotEmpty) {
      buf.writeln('\nPOLICY SERVICES (${layer.policyServices.length}) :');
      for (final pol in layer.policyServices) {
        buf.writeln(
          '- ${pol.effectiveTitle}'
          ' | méthodes: ${pol.effectiveAssociatedMethods.join(', ')}'
          '${pol.collaborators.isEmpty ? '' : ' | collaborateurs: ${pol.collaborators.join(', ')}'}'
          '${pol.effectiveRules.isEmpty ? '' : ' | règles: ${pol.effectiveRules.join(' ; ')}'}',
        );
      }
    }

    if (layer.factories.isNotEmpty) {
      buf.writeln('\nFACTORY (${layer.factories.length}) :');
      for (final fac in layer.factories) {
        buf.writeln(
          '- ${fac.effectiveTitle}'
          ' | méthodes: ${fac.effectiveAssociatedMethods.join(', ')}'
          '${fac.initialState.isEmpty ? '' : ' | état initial: ${fac.initialState}'}'
          '${fac.effectiveRules.isEmpty ? '' : ' | règles: ${fac.effectiveRules.join(' ; ')}'}',
        );
      }
    }

    if (layer.domainEvents.isNotEmpty) {
      buf.writeln('\nDOMAIN EVENTS (${layer.domainEvents.length}) :');
      for (final evt in layer.domainEvents) {
        buf.writeln(
          '- ${evt.effectiveTitle}'
          ' | méthodes: ${evt.effectiveAssociatedMethods.join(', ')}'
          '${evt.trigger.isEmpty ? '' : ' | trigger: ${evt.trigger}'}'
          '${evt.effectiveRules.isEmpty ? '' : ' | règles: ${evt.effectiveRules.join(' ; ')}'}',
        );
      }
    }

    final policy = layer.persistencePolicy;
    if (policy.isConfigured) {
      final repoName = policy.repositoryPortName.isEmpty
          ? '${object.technicalName}Repository'
          : policy.repositoryPortName;
      buf
        ..writeln('\nPERSISTENCE POLICY :')
        ..writeln('- Port Repository : $repoName')
        ..writeln('- Concurrence : ${policy.concurrencyStrategy.label}')
        ..writeln('- Suppression : ${policy.deletionStrategy.label}');
      if (policy.aggregateBoundary.isNotEmpty) {
        buf.writeln('- Frontière transactionnelle : ${policy.aggregateBoundary}');
      }
      if (policy.rules.isNotEmpty) {
        buf.writeln('- Règles : ${policy.rules.join(' ; ')}');
      }
      for (final m in policy.portMethods) {
        buf.writeln(
          '  * [${m.category.label}] ${m.effectiveTitle}'
          '${m.effectiveAssociatedMethods.isEmpty ? '' : ' | méthodes: ${m.effectiveAssociatedMethods.join(', ')}'}'
          '${m.effectiveRules.isEmpty ? '' : ' | règles: ${m.effectiveRules.join(' ; ')}'}',
        );
      }
    }

    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur un invariant ([DomainInvariantSpec]) : classe JS du modèle
  /// centrée sur cet invariant et ses validations.
  static String buildInvariantPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainInvariantSpec invariant,
  }) {
    final object = document.objectFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain du modèle « ${object.technicalName} » centrée sur l’INVARIANT suivant (avec ses attributs, son erreur métier dédiée et une démo QuickJS testant un cas valide puis une violation d’invariant) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('INVARIANT CIBLÉ :')
      ..writeln(
        '- Code / Titre : ${invariant.code.isEmpty ? invariant.title : '${invariant.code} — ${invariant.title}'}',
      );
    if (invariant.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${invariant.description.trim()}');
    }
    if (invariant.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles :');
      for (final r in invariant.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    buf.writeln(
      '- Méthodes internes associées : ${invariant.effectiveAssociatedMethods.join(', ')}',
    );
    if (invariant.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs concernés : ${invariant.relatedAttributes.join(', ')}',
      );
    }
    if (invariant.violationError.trim().isNotEmpty) {
      buf.writeln('- Erreur levée en cas de violation : ${invariant.violationError.trim()}');
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur un comportement State changing ([DomainStateChangeSpec]).
  static String buildStateChangePrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainStateChangeSpec stateChange,
  }) {
    final object = document.objectFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain du modèle « ${object.technicalName} » centrée sur le comportement STATE CHANGING suivant (gardes/préconditions, mutation d’état, émission d’événements, erreurs métier et démo QuickJS nominale + refus de garde) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('COMPORTEMENT STATE CHANGING CIBLÉ :')
      ..writeln('- Titre / Nom : ${stateChange.effectiveTitle} (${stateChange.name})');
    if (stateChange.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${stateChange.description.trim()}');
    }
    if (stateChange.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles & gardes :');
      for (final r in stateChange.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    buf.writeln(
      '- Méthodes internes associées : ${stateChange.effectiveAssociatedMethods.join(', ')}',
    );
    if (stateChange.fromStates.isNotEmpty || stateChange.toState.isNotEmpty) {
      buf.writeln(
        '- Transition : ${stateChange.fromStates.isEmpty ? '*' : stateChange.fromStates.join(' | ')} → ${stateChange.toState.isEmpty ? '*' : stateChange.toState}',
      );
    }
    if (stateChange.emittedEvents.isNotEmpty) {
      buf.writeln(
        '- Événements du domaine émis : ${stateChange.emittedEvents.join(', ')}',
      );
    }
    if (stateChange.domainErrors.isNotEmpty) {
      buf.writeln(
        '- Erreurs métier possibles : ${stateChange.domainErrors.join(', ')}',
      );
    }
    if (stateChange.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs concernés : ${stateChange.relatedAttributes.join(', ')}',
      );
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur une Query pure ([DomainQuerySpec]).
  static String buildQueryPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainQuerySpec query,
  }) {
    final object = document.objectFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain du modèle « ${object.technicalName} » centrée sur la méthode QUERY pure suivante (sans effet de bord, avec démo QuickJS évaluant plusieurs cas) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('QUERY DOMAIN CIBLÉE :')
      ..writeln('- Titre / Nom : ${query.effectiveTitle} (${query.name})')
      ..writeln('- Type de retour : ${query.returnType}');
    if (query.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${query.description.trim()}');
    }
    if (query.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles & formules :');
      for (final r in query.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    buf.writeln(
      '- Méthodes internes associées : ${query.effectiveAssociatedMethods.join(', ')}',
    );
    if (query.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs consultés : ${query.relatedAttributes.join(', ')}',
      );
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur une Policy / Service du domaine ([DomainPolicyServiceSpec]).
  static String buildPolicyServicePrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainPolicyServiceSpec policyService,
  }) {
    final object = document.objectFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain « ${object.technicalName} » et la politique métier (Policy Service) suivante avec ses collaborateurs simulés et une démo QuickJS :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('POLICY SERVICE CIBLÉ :')
      ..writeln(
        '- Titre / Nom : ${policyService.effectiveTitle} (${policyService.name})',
      );
    if (policyService.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${policyService.description.trim()}');
    }
    if (policyService.collaborators.isNotEmpty) {
      buf.writeln(
        '- Collaborateurs impliqués : ${policyService.collaborators.join(', ')}',
      );
    }
    if (policyService.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles :');
      for (final r in policyService.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    buf.writeln(
      '- Méthodes associées : ${policyService.effectiveAssociatedMethods.join(', ')}',
    );
    if (policyService.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs concernés : ${policyService.relatedAttributes.join(', ')}',
      );
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur une Factory métier ([DomainFactorySpec]).
  static String buildFactoryPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainFactorySpec factorySpec,
  }) {
    final object = document.objectFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain « ${object.technicalName} » centrée sur la FACTORY suivante (instanciation valide, reconstitution `fromSnapshot`, contrôle des invariants dès la construction et démo QuickJS valide + erreur) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('FACTORY CIBLÉE :')
      ..writeln(
        '- Titre / Nom : ${factorySpec.effectiveTitle} (${factorySpec.name})',
      );
    if (factorySpec.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${factorySpec.description.trim()}');
    }
    if (factorySpec.initialState.trim().isNotEmpty) {
      buf.writeln('- État initial : ${factorySpec.initialState.trim()}');
    }
    if (factorySpec.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles :');
      for (final r in factorySpec.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    buf.writeln(
      '- Méthodes associées : ${factorySpec.effectiveAssociatedMethods.join(', ')}',
    );
    if (factorySpec.enforcedInvariants.isNotEmpty) {
      buf.writeln(
        '- Invariants garantis : ${factorySpec.enforcedInvariants.join(', ')}',
      );
    }
    if (factorySpec.emittedEvents.isNotEmpty) {
      buf.writeln(
        '- Événements émis : ${factorySpec.emittedEvents.join(', ')}',
      );
    }
    if (factorySpec.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs initialisés : ${factorySpec.relatedAttributes.join(', ')}',
      );
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur un comportement d'événement du domaine ([DomainEventSpec]).
  static String buildDomainEventPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainEventSpec domainEvent,
  }) {
    final object = document.objectFor(entry);
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) la classe Domain « ${object.technicalName} » et la gestion du DOMAIN EVENT suivant (construction du payload immuable, bus d’événements en mémoire et démo QuickJS) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('DOMAIN EVENT CIBLÉ :')
      ..writeln(
        '- Titre / Nom : ${domainEvent.effectiveTitle} (${domainEvent.name})',
      );
    if (domainEvent.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${domainEvent.description.trim()}');
    }
    if (domainEvent.trigger.trim().isNotEmpty) {
      buf.writeln('- Déclencheur : ${domainEvent.trigger.trim()}');
    }
    if (domainEvent.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles :');
      for (final r in domainEvent.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    buf.writeln(
      '- Méthodes associées : ${domainEvent.effectiveAssociatedMethods.join(', ')}',
    );
    if (domainEvent.payloadFields.isNotEmpty) {
      buf.writeln(
        '- Champs payload : ${domainEvent.payloadFields.join(', ')}',
      );
    }
    if (domainEvent.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs concernés : ${domainEvent.relatedAttributes.join(', ')}',
      );
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur la politique globale de persistance ([DomainPersistencePolicySpec]).
  static String buildPersistencePolicyPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainPersistencePolicySpec policy,
  }) {
    final object = document.objectFor(entry);
    final repoName = policy.repositoryPortName.trim().isEmpty
        ? '${object.technicalName}Repository'
        : policy.repositoryPortName.trim();
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) le modèle « ${object.technicalName} » et une implémentation en mémoire `InMemory$repoName` illustrant la PERSISTENCE POLICY suivante (contrôle de concurrence, politique de suppression, unicité/index et démo QuickJS) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('POLITIQUE DE PERSISTANCE CIBLÉE :')
      ..writeln('- Port Repository : $repoName')
      ..writeln('- Concurrence : ${policy.concurrencyStrategy.label}')
      ..writeln('- Suppression : ${policy.deletionStrategy.label}');
    if (policy.aggregateBoundary.trim().isNotEmpty) {
      buf.writeln(
        '- Frontière transactionnelle : ${policy.aggregateBoundary.trim()}',
      );
    }
    if (policy.consistencyNotes.trim().isNotEmpty) {
      buf.writeln('- Notes de cohérence : ${policy.consistencyNotes.trim()}');
    }
    if (policy.rules.isNotEmpty) {
      buf.writeln('- Règles :');
      for (final r in policy.rules) {
        buf.writeln('  * $r');
      }
    }
    if (policy.portMethods.isNotEmpty) {
      buf.writeln('- Méthodes & règles du port :');
      for (final m in policy.portMethods) {
        buf.writeln(
          '  * [${m.category.label}] ${m.effectiveTitle}'
          '${m.effectiveAssociatedMethods.isEmpty ? '' : ' (${m.effectiveAssociatedMethods.join(', ')})'}',
        );
      }
    }
    return buf.toString().trimRight();
  }

  /// Prompt ciblé sur une méthode ou règle unitaire de persistance
  /// ([DomainRepositoryMethodSpec]).
  static String buildPersistenceMethodPrompt({
    required FunctionalDomain domain,
    required DomainContracts document,
    required JsonNode entry,
    required DomainPersistencePolicySpec policy,
    required DomainRepositoryMethodSpec method,
  }) {
    final object = document.objectFor(entry);
    final repoName = policy.repositoryPortName.trim().isEmpty
        ? '${object.technicalName}Repository'
        : policy.repositoryPortName.trim();
    final buf = StringBuffer()
      ..writeln(
        'Génère en JavaScript pur (ES2022, exécutable dans QuickJS) le modèle « ${object.technicalName} » et une implémentation en mémoire `InMemory$repoName` centrée sur la méthode / règle de persistance suivante (avec démo QuickJS) :',
      );
    _writeModelHeader(buf, domain: domain, entry: entry, object: object);
    buf
      ..writeln()
      ..writeln('MÉTHODE / RÈGLE DE PERSISTANCE CIBLÉE :')
      ..writeln('- Port Repository : $repoName')
      ..writeln('- Catégorie : ${method.category.label}')
      ..writeln('- Titre : ${method.effectiveTitle}');
    if (method.description.trim().isNotEmpty) {
      buf.writeln('- Descriptif : ${method.description.trim()}');
    }
    if (method.effectiveRules.isNotEmpty) {
      buf.writeln('- Règles :');
      for (final r in method.effectiveRules) {
        buf.writeln('  * $r');
      }
    }
    if (method.effectiveAssociatedMethods.isNotEmpty) {
      buf.writeln(
        '- Méthodes associées : ${method.effectiveAssociatedMethods.join(', ')}',
      );
    } else {
      buf.writeln(
        '- Note : règle de persistance pure (unicité / index / contrainte) simulée dans InMemory$repoName.',
      );
    }
    if (method.relatedAttributes.isNotEmpty) {
      buf.writeln(
        '- Attributs ciblés : ${method.relatedAttributes.join(', ')}',
      );
    }
    return buf.toString().trimRight();
  }

  static void _writeModelHeader(
    StringBuffer buf, {
    required FunctionalDomain domain,
    required JsonNode entry,
    required BusinessObjectSpec object,
  }) {
    buf
      ..writeln()
      ..writeln('DOMAINE : ${domain.name} (${domain.domainCode})')
      ..writeln('MODÈLE : ${object.technicalName} [${entry.type}]');
    if (object.description.trim().isNotEmpty) {
      buf.writeln('Description : ${object.description.trim()}');
    }
    if (object.attributes.isNotEmpty) {
      buf.writeln('Attributs du modèle :');
      for (final attr in object.attributes) {
        final flags = <String>[
          attr.type.name,
          if (attr.isArray) 'array',
          if (attr.required) 'requis',
          if (attr.unique) 'unique',
          if (attr.enumValues.isNotEmpty) 'enum(${attr.enumValues.join('|')})',
          if (attr.constraints.trim().isNotEmpty) attr.constraints.trim(),
        ];
        buf.writeln('  * ${attr.name} (${flags.join(', ')})');
      }
    }
    if (object.lifecycleStates.isNotEmpty) {
      buf.writeln(
        'États du cycle de vie : ${object.lifecycleStates.map((s) => s.name).join(', ')}',
      );
    }
    if (object.lifecycleTransitions.isNotEmpty) {
      buf.writeln(
        'Transitions : ${object.lifecycleTransitions.map((t) => '${t.fromState} -> ${t.toState} (${t.trigger})').join(' ; ')}',
      );
    }
  }
}

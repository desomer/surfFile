/// Fenêtre de sélection de prompts prêts à coller pour piloter les workflows
/// Reverse Spec et Reverse Design Backend via le serveur MCP `super_spec_forge`
/// depuis Claude Code, Copilot, OpenCode ou Cursor ([showReverseMcpPromptsDialog]).
library;

import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../services/reverse_import_history_store.dart';

/// Mode ciblé par le dialogue de prompts IA MCP.
enum ReverseMcpPromptMode {
  /// Atelier `Spec > Reverse spec`.
  reverseSpec,

  /// Atelier `Design > Reverse API Backend`.
  reverseDesignBackend,
}

/// Un modèle de prompt prêt à coller dans un client IA MCP.
@immutable
class ReverseMcpPromptTemplate {
  /// Construit un modèle de prompt MCP.
  const ReverseMcpPromptTemplate({
    required this.id,
    required this.title,
    required this.badge,
    required this.subtitle,
    required this.promptText,
    required this.icon,
  });

  /// Identifiant stable (pour tests et sélection).
  final String id;

  /// Titre court du scénario.
  final String title;

  /// Étiquette de nature (`Bout en bout`, `Dry-run`, `Sans IA`…).
  final String badge;

  /// Description concise du workflow déclenché.
  final String subtitle;

  /// Texte complet prêt à coller dans le client IA MCP.
  final String promptText;

  /// Icône illustrative.
  final IconData icon;
}

String _normalizeMultilinePaths(
  String raw, {
  List<String> extraLines = const <String>[],
}) {
  final seen = <String>{};
  final lines = <String>[];
  for (final part in raw.split(RegExp(r'\r?\n'))) {
    final clean = part.trim();
    if (clean.isNotEmpty && seen.add(clean)) {
      lines.add(clean);
    }
  }
  for (final extra in extraLines) {
    final clean = extra.trim();
    if (clean.isNotEmpty && seen.add(clean)) {
      lines.add(clean);
    }
  }
  return lines.join('\n');
}

/// Construit la liste des prompts prêts à coller selon [mode] et les paramètres
/// du formulaire courant.
List<ReverseMcpPromptTemplate> buildReverseMcpPromptTemplates({
  required ReverseMcpPromptMode mode,
  required String outputDirectory,
  String backendOutputDirectory = 'reverse-design-backend',
  String includedPaths = '',
  String excludedPaths = '',
  String instructions = '',
  String domainName = '',
  String domainCode = '',
  String serviceName = '',
  String serviceCode = '',
  String reverseSpecDirectory = '',
  String? lastSavedDirectoryPath,
  bool pauseAfterPreviews = true,
}) {
  final cleanOutDir = outputDirectory.trim().isEmpty
      ? (mode == ReverseMcpPromptMode.reverseSpec
            ? 'reverse-spec'
            : 'reverse-design-backend')
      : outputDirectory.trim();
  final cleanSpecDir = mode == ReverseMcpPromptMode.reverseSpec
      ? cleanOutDir
      : (reverseSpecDirectory.trim().isEmpty
            ? 'reverse-spec'
            : reverseSpecDirectory.trim());
  final cleanBackendDir = mode == ReverseMcpPromptMode.reverseDesignBackend
      ? cleanOutDir
      : (backendOutputDirectory.trim().isEmpty
            ? 'reverse-design-backend'
            : backendOutputDirectory.trim());

  final normalizedIncluded = _normalizeMultilinePaths(includedPaths);
  final normalizedExcluded = _normalizeMultilinePaths(
    excludedPaths,
    extraLines: <String>[
      cleanSpecDir,
      cleanBackendDir,
      'coverage',
      'target',
      '.env*',
    ],
  );

  final scopeLines = <String>[
    '- `outputDirectory`: ${jsonEncode(cleanOutDir)}',
    if (normalizedIncluded.isNotEmpty)
      '- `includedPaths`: ${jsonEncode(normalizedIncluded)} (chemins séparés par `\\n`)',
    '- `excludedPaths`: ${jsonEncode(normalizedExcluded)} (chemins séparés par `\\n`)',
    if (mode == ReverseMcpPromptMode.reverseDesignBackend &&
        domainCode.trim().isNotEmpty)
      '- `domainIdOrCode`: ${jsonEncode(domainCode.trim())} (${domainName.trim()})',
    if (mode == ReverseMcpPromptMode.reverseDesignBackend &&
        serviceCode.trim().isNotEmpty)
      '- `serviceIdOrCode`: ${jsonEncode(serviceCode.trim())} (${serviceName.trim()})',
    if (mode == ReverseMcpPromptMode.reverseDesignBackend &&
        reverseSpecDirectory.trim().isNotEmpty)
      '- `reverseSpecDirectory`: ${jsonEncode(reverseSpecDirectory.trim())}',
    if (instructions.trim().isNotEmpty)
      '- `instructions`: ${jsonEncode(instructions.trim())}',
  ].join('\n');

  final replayTargetHint = (lastSavedDirectoryPath ?? '').trim().isNotEmpty
      ? ' (dernier chemin mémorisé : `${lastSavedDirectoryPath!.trim()}`)'
      : '';

  final chainedBackendScopeExtras = <String>[
    if (normalizedIncluded.isNotEmpty)
      '- `includedPaths`: ${jsonEncode(normalizedIncluded)}',
    '- `excludedPaths`: ${jsonEncode(normalizedExcluded)}',
    if (domainCode.trim().isNotEmpty)
      '- `domainIdOrCode`: ${jsonEncode(domainCode.trim())} (${domainName.trim()})',
    if (serviceCode.trim().isNotEmpty)
      '- `serviceIdOrCode`: ${jsonEncode(serviceCode.trim())} (${serviceName.trim()})',
    if (instructions.trim().isNotEmpty)
      '- `instructions`: ${jsonEncode(instructions.trim())}',
  ].join('\n');

  final phase1PauseLine = pauseAfterPreviews
      ? '\n   - **Pause de validation** : présente-moi l’aperçu (Bounded Contexts, initiatives, features et `mergePreview`) et attends ma confirmation avant d’appeler l’import.'
      : '';
  final phase2PauseLine = pauseAfterPreviews
      ? '\n   - **Pause de validation** : présente-moi l’aperçu des ajouts et conflits et attends ma confirmation avant d’appeler l’import.'
      : '';

  // Le projet cible conditionne le contexte fourni à l'audit : il se choisit
  // avant l'audit, puis se transmet à l'identique jusqu'à l'import.
  const projectTargetStep =
      'Appelle `list_workspace_projects` et choisis la cible **avant** l’audit :\n'
      '   - projet existant → `targetProjectIdOrName: "<id>"` et `createNewProject: false` (fusion sans doublon, contenu existant conservé) ;\n'
      '   - aucun projet correspondant → `createNewProject: true` ;\n'
      '   - doute entre plusieurs projets → demande-moi.\n'
      '   Passe cette même cible à l’audit, à la validation (`targetProjectIdOrName` si projet existant) et à l’import.';
  const correctionRule =
      'corrige les `errors` retournées jusqu’à `valid: true` (3 cycles de correction maximum), sans inventer de référence';
  const summaryStep =
      'Appelle `list_moderation_queue` (`allFeatures: true`, `target: "all"`, `status: "pendingReview"`, `summaryOnly: true`)';

  // Les consignes détaillées (méthode, contrats, exemples) sont renvoyées par
  // les outils `prepare_*` : le lanceur impose leur lecture intégrale et ne
  // rappelle que les règles dont l'oubli coûte le plus cher.
  const readAllParts =
      'Lis **toutes les parties** des consignes retournées (rappelle l’outil avec `promptId` et `part` jusqu’à `partsCount`) avant d’ouvrir le code : elles contiennent la méthode, les contrats JSON et des exemples, et priment sur ce résumé.';
  const specKeyRules =
      '   Points de contrôle (détail dans les consignes) :\n'
      '   - **Granularité** : 2 à 6 initiatives pour tout le dépôt, 2 à 6 features par Bounded Context ; jamais 1 endpoint = 1 feature, regroupe CRUD, lectures simples et opérations symétriques.\n'
      '   - **Preuves** : chaque constat porte `assessment` et des `evidenceIds` vers un fichier, un symbole et des lignes réels.\n'
      '   - **Règles de gestion** : `RG-M-NNN` (macro) et `RG-<CONTEXTE>-NNN` (micro), titre français de 6 à 20 mots, `targetObjectIds` non vide ; reprends les codes existants.\n'
      '   - **Objets métier** : `technicalNames` anglais réels du code, `attributes` = noms techniques seuls ; clés `dddType`, `objectType`, `keyAttributes`, `states` et `relationships` interdites.\n'
      '   - **BDD** : aucune mention d’interface, un seul fait par étape, chaque règle micro couverte par au moins un scénario.';
  const backendKeyRules =
      '   Points de contrôle (détail dans les consignes) :\n'
      '   - **Preuves** : chaque élément porte `assessment` et s’appuie sur du code réel ; aucun endpoint, champ ou saga supposé.\n'
      '   - **Nommage** : `technicalName` anglais réel du code, libellé français dans `title` / `name` ; réutilise les `serviceCode`, Value Objects et codes `RG-*` existants.\n'
      '   - **Complétude** : tout type cité par une route ou un appel existe dans `models-contracts.json` ou `value-objects.json` ; `json` réservé aux données réellement non typées.\n'
      '   - **Sens des flux** : jamais `PUBLISH` / `SEND` en entrant, ni `SUBSCRIBE` / `RECEIVE` en sortant.\n'
      '   - **Héritage** : avec `extends`, ne répète pas les champs hérités ; aucun nom en double entre `attributes` et `relations`.';

  final explicitDomainHandling = domainCode.trim().isNotEmpty
      ? 'Utilise `targetDomainIdOrCode: ${jsonEncode(domainCode.trim())}` à la validation et à l’import.'
      : 'Identifie le domaine Design issu de la Phase 1 (`designDomains` / `primaryDesignDomainCode` retourné par `import_reverse_spec_bundle`) et passe ce même `targetDomainIdOrCode` à la validation et à l’import. S’il n’y en a aucun, renseigne `newDomainName` et `newDomainCode`. S’il y en a plusieurs, demande-moi lequel utiliser.';

  final chainedSpecAndBackendTemplate = ReverseMcpPromptTemplate(
    id: 'chained_spec_and_backend',
    title: 'Chaîner Reverse Spec + Reverse API Backend (optimisé tokens)',
    badge: 'Éco tokens',
    subtitle:
        'Exécute les deux audits sans doublon ni ré-exploration inutile : génère $cleanSpecDir/ puis $cleanBackendDir/, valide, importe et vérifie la file de modération.',
    icon: Icons.bolt_rounded,
    promptText: '''
Enchaîne **Reverse Spec** puis **Reverse Design — API Backend** via le serveur MCP `specforge` en limitant les tokens et sans créer de doublons :

### Règles
- **Évite les relectures inutiles** : en phase 2, `$cleanSpecDir/` sert d'index (vocabulaire, périmètre, codes `RG-*`, chemins des preuves) pour ouvrir directement les bons fichiers. Le **code source reste la seule source de vérité** : tout élément technique (DTO, validation, route, adaptateur) se vérifie dans le code et ne cite jamais `$cleanSpecDir/` comme preuve.
- **N'invente rien** : ne fabrique jamais une référence ni un comportement pour satisfaire `strictReferences` ou un schéma ; tout élément non prouvé par le code va dans `openQuestions`.
- **3 cycles de correction maximum** par bundle, puis arrête-toi et liste les erreurs restantes.
- **`excludedPaths`** : un chemin par ligne (`\\n`), jamais séparés par des virgules.
- **Sortie compacte** : ne recopie jamais le contenu des JSON dans ta réponse finale.

### Phase 1 — Reverse Spec (`$cleanSpecDir/`)
1. $projectTargetStep
2. Appelle `prepare_reverse_spec_audit` avec :
   - `targetProjectIdOrName` ou `createNewProject` selon l'étape 1
   - `outputDirectory`: ${jsonEncode(cleanSpecDir)}
${normalizedIncluded.isNotEmpty ? '   - `includedPaths`: ${jsonEncode(normalizedIncluded)}\n' : ''}   - `excludedPaths`: ${jsonEncode(normalizedExcluded)}${instructions.trim().isNotEmpty ? '\n   - `instructions`: ${jsonEncode(instructions.trim())}' : ''}
3. $readAllParts
   Audite ensuite le dépôt en lecture seule et écris les JSON uniquement sous `$cleanSpecDir/`.
$specKeyRules
4. Appelle `validate_and_preview_reverse_spec_bundle` sur le chemin absolu de `$cleanSpecDir` et $correctionRule.$phase1PauseLine
5. Appelle `import_reverse_spec_bundle` avec la cible de l'étape 1 et `importDesignCatalog: true`.
   Note `projectId`, `designDomains` / `primaryDesignDomainCode` et `divergentRuleCodes` (règles existantes conservées bien que l'audit les décrive autrement) retournés.

### Phase 2 — Reverse API Backend (`$cleanBackendDir/`)
6. Appelle `prepare_reverse_design_backend_audit` avec :
   - `outputDirectory`: ${jsonEncode(cleanBackendDir)}
   - `reverseSpecDirectory`: ${jsonEncode(cleanSpecDir)}
   - `includeSpecContext`: `true`
${chainedBackendScopeExtras.isNotEmpty ? '$chainedBackendScopeExtras\n' : ''}   *(Si le dépôt est gros ou contient plusieurs services backend, traite la Phase 2 service par service avec `serviceIdOrCode`.)*
7. $readAllParts
   Génère ensuite les 6 fichiers JSON sous `$cleanBackendDir/` en réutilisant exactement les mêmes `serviceCode`, `technicalName` anglais et codes `RG-*` que `$cleanSpecDir/`.
$backendKeyRules
8. $explicitDomainHandling
   Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$cleanBackendDir` (`strictReferences: true`, `targetDomainIdOrCode` renseigné, max 3 cycles de correction).$phase2PauseLine
   Puis appelle `import_reverse_design_backend_bundle` avec le même `targetDomainIdOrCode` et `conflictStrategy: "smartMerge"`.
9. $summaryStep et rends un bilan unique consolidé (projet Spec, domaine(s) Design, compteurs des 5 assistants backend, éléments à modérer et règles divergentes à arbitrer).
'''.trim(),
  );

  if (mode == ReverseMcpPromptMode.reverseSpec) {
    return <ReverseMcpPromptTemplate>[
      ReverseMcpPromptTemplate(
        id: 'full_e2e',
        title: 'Audit complet + Validation + Import automatique',
        badge: 'Bout en bout',
        subtitle:
            'Prépare le contexte via MCP, audite le dépôt, valide les JSON et crée ou fusionne le projet dans SuperSpecForge.',
        icon: Icons.rocket_launch_rounded,
        promptText: '''
Utilise le serveur MCP `specforge` pour automatiser le Reverse Spec complet de ce dépôt :
1. $projectTargetStep
2. Appelle `prepare_reverse_spec_audit` avec :
- `targetProjectIdOrName` ou `createNewProject` selon l'étape 1
$scopeLines
3. $readAllParts
   Exécute-les ensuite en lecture seule sur le code source et écris les JSON uniquement dans `$cleanOutDir/` (n'invente rien : tout doute va dans `openQuestions`).
$specKeyRules
4. Appelle `validate_and_preview_reverse_spec_bundle` sur le chemin absolu de `$cleanOutDir` et $correctionRule.$phase1PauseLine
5. Appelle `import_reverse_spec_bundle` avec la cible de l'étape 1.
6. $summaryStep et rends un compte-rendu synthétique, en signalant les `divergentRuleCodes` éventuels (règles existantes conservées bien que l'audit les décrive autrement).
'''.trim(),
      ),
      chainedSpecAndBackendTemplate,
      ReverseMcpPromptTemplate(
        id: 'dry_run',
        title: 'Audit + Validation seule (sans importer)',
        badge: 'Dry-run',
        subtitle:
            'Génère et valide les JSON dans $cleanOutDir/ sans modifier le projet ni le catalogue Design.',
        icon: Icons.fact_check_outlined,
        promptText: '''
Utilise le serveur MCP `specforge` en mode dry-run (sans importer) :
1. $projectTargetStep
2. Appelle `prepare_reverse_spec_audit` avec :
- `targetProjectIdOrName` ou `createNewProject` selon l'étape 1
$scopeLines
3. $readAllParts
   Audite ensuite le code en lecture seule et génère les JSON dans `$cleanOutDir/` (tout élément non prouvé va dans `openQuestions`).
$specKeyRules
4. Appelle `validate_and_preview_reverse_spec_bundle` sur le chemin absolu de `$cleanOutDir` et $correctionRule.
5. N'appelle PAS `import_reverse_spec_bundle` : affiche-moi l'aperçu (Bounded Contexts, initiatives/features proposées, `mergePreview`, questions ouvertes) pour validation humaine.
'''.trim(),
      ),
      ReverseMcpPromptTemplate(
        id: 'replay',
        title: 'Rejouer un dossier déjà généré (sans analyse IA)',
        badge: 'Sans IA',
        subtitle:
            'Réimporte directement un dossier reverse-spec/ existant sans relire le code source.',
        icon: Icons.replay_rounded,
        promptText: '''
Utilise le serveur MCP `specforge` pour rejouer un import Reverse Spec existant sans ré-analyser le code :
1. Appelle `list_saved_reverse_imports` (`kind: "reverseSpec"`) pour retrouver le dossier mémorisé$replayTargetHint.
2. Appelle `replay_reverse_import` avec `dryRun: true` : par défaut, le rejeu met à jour sans doublon le projet issu du dernier import (`mergePreview`). Ajoute `targetProjectIdOrName` pour viser un autre projet existant, ou `createNewProject: true` pour en créer un.
3. Si `valid` vaut `true`, rappelle l'outil avec les mêmes arguments et `dryRun: false` ; sinon, présente-moi les `errors` sans importer.
4. $summaryStep et résume les statistiques importées ainsi que les `divergentRuleCodes` éventuels.
'''.trim(),
      ),
      ReverseMcpPromptTemplate(
        id: 'incremental_crud',
        title: 'Mise à jour incrémentale RG + Sync disque',
        badge: 'Incrémental',
        subtitle:
            'Synchronise de nouvelles règles RG-xxx après évolution du code tout en gardant reverse-spec/ à jour.',
        icon: Icons.sync_rounded,
        promptText: '''
Analyse les modifications récentes du dépôt (`git diff` / fichiers modifiés) pour mettre à jour les règles de gestion via le serveur MCP `specforge` :
1. Consulte les règles existantes avec `get_business_rules` et `list_saved_reverse_imports`.
2. Pour chaque règle métier ajoutée, modifiée ou supprimée dans le code, appelle `upsert_spec_business_rule` (en conservant `syncSavedDirectory: true`).
3. Vérifie que `syncedDirectories` dans la réponse confirme la mise à jour de `$cleanOutDir/` et appelle `validate_and_preview_reverse_spec_bundle` si besoin.
'''.trim(),
      ),
      const ReverseMcpPromptTemplate(
        id: 'moderation',
        title: 'Revue et modération des artefacts importés',
        badge: 'Modération',
        subtitle:
            'Passe en revue toute la file pendingReview (toutes features), vérifie les preuves dans le code et valide/rejette via MCP.',
        icon: Icons.verified_user_outlined,
        promptText: '''
Utilise le serveur MCP `specforge` pour assister la modération Reverse Spec :
1. Appelle `list_moderation_queue` (`allFeatures: true`, `status: "pendingReview"`, `target: "all"`, `includeEvidence: true`), en lisant toutes les pages via `offset` tant que `nextOffset` est retourné.
2. Regroupe les artefacts par Bounded Context et vérifie la cohérence des éléments marqués `inferred` ou `documentedOnly` face au code source du dépôt.
3. Propose-moi la liste des validations/rejets recommandés avec justification, puis applique uniquement ceux que je confirme via `moderate_reverse_spec_artifacts`, en reprenant `kind` (= `artifactKind`), `artifactId` et `featureId` de la file. Signale les éléments `skipped`.
''',
      ),
    ];
  }

  final domainTargetInstruction = domainCode.trim().isNotEmpty
      ? 'Utilise `targetDomainIdOrCode: ${jsonEncode(domainCode.trim())}`.'
      : 'Appelle `list_domain_systems_and_capabilities` (ou `get_context_map_overview`) pour réutiliser un domaine existant (`targetDomainIdOrCode`), ou renseigne `newDomainName` et `newDomainCode` si c’est un nouveau domaine.';

  return <ReverseMcpPromptTemplate>[
    ReverseMcpPromptTemplate(
      id: 'full_e2e',
      title: 'Audit Backend complet + Validation + Import automatique',
      badge: 'Bout en bout',
      subtitle:
          'Prépare le contexte Design/Spec via MCP, génère les 6 JSON, corrige les erreurs (max 3 cycles) et importe dans les 5 assistants.',
      icon: Icons.rocket_launch_rounded,
      promptText: '''
Utilise le serveur MCP `specforge` pour automatiser le Reverse Design — API Backend de ce dépôt :
1. Appelle `prepare_reverse_design_backend_audit` avec :
$scopeLines
2. $readAllParts
   Exécute-les ensuite en lecture seule sur le code source et écris les 6 fichiers JSON uniquement dans `$cleanOutDir/` (n'invente rien : tout doute va dans `openQuestions`).
$backendKeyRules
   *(Si le dépôt est gros ou multi-services, traite service par service avec `serviceIdOrCode`.)*
3. $domainTargetInstruction
   Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$cleanOutDir` (`strictReferences: true`, `targetDomainIdOrCode` renseigné si existant, 3 cycles de correction maximum).$phase2PauseLine
4. Appelle `import_reverse_design_backend_bundle` sur ce dossier (`conflictStrategy: "smartMerge"` et même `targetDomainIdOrCode` ou `newDomainName`/`newDomainCode`).
5. Appelle `list_moderation_queue` (`target: "design"`, `status: "pendingReview"`, `summaryOnly: true`) et rends un compte-rendu synthétique.
'''.trim(),
    ),
    chainedSpecAndBackendTemplate,
    ReverseMcpPromptTemplate(
      id: 'dry_run',
      title: 'Audit + Validation & Preview conflits (sans importer)',
      badge: 'Dry-run',
      subtitle:
          'Génère les 6 fichiers JSON dans $cleanOutDir/ et vérifie schémas, références et conflits sans modifier le domaine.',
      icon: Icons.fact_check_outlined,
      promptText: '''
Utilise le serveur MCP `specforge` en mode dry-run (sans importer) :
1. Appelle `prepare_reverse_design_backend_audit` avec :
$scopeLines
2. $readAllParts
   Audite ensuite le backend en lecture seule et génère les 6 fichiers JSON dans `$cleanOutDir/` (tout élément non prouvé va dans `openQuestions`).
$backendKeyRules
3. $domainTargetInstruction
   Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$cleanOutDir` (3 cycles de correction maximum).
4. Présente-moi l'aperçu des ajouts et conflits sans appeler l'import.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'replay',
      title: 'Rejouer un dossier backend déjà généré (sans analyse IA)',
      badge: 'Sans IA',
      subtitle:
          'Réimporte directement un dossier reverse-design-backend/ mémorisé avec la stratégie de conflit choisie.',
      icon: Icons.replay_rounded,
      promptText: '''
Utilise le serveur MCP `specforge` pour rejouer un import Reverse Design Backend sans ré-analyser le code :
1. Appelle `list_saved_reverse_imports` (`kind: "reverseDesignBackend"`) pour retrouver le dossier mémorisé$replayTargetHint.
2. Appelle `replay_reverse_import` avec `dryRun: true` et présente-moi les `errors` et `conflicts` éventuels. Si `valid` vaut `true`, rappelle-le avec `dryRun: false` et `conflictStrategy: "smartMerge"` ; n'utilise `"overwriteExisting"` que si je le demande.
3. Résume les éléments mis à jour dans les 5 assistants Design.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'incremental_crud',
      title: 'CRUD ciblé post-modification + Auto-sync disque',
      badge: 'Incrémental',
      subtitle:
          'Met à jour uniquement les VO, modèles, endpoints, appels sortants ou Use Cases impactés et synchronise reverse-design-backend/.',
      icon: Icons.edit_note_rounded,
      promptText: '''
Analyse les modifications backend récentes (`git diff` / fichiers modifiés) et répercute-les dans le domaine via le serveur MCP `specforge` :
1. Inspecte l'existant si nécessaire (`list_value_objects`, `inspect_domain_contracts_catalog`, `list_design_use_cases`, `list_design_endpoints`, `list_design_outbound_mappings`).
2. Applique uniquement les changements nécessaires avec `upsert_design_value_object` / `delete_design_value_object`, `upsert_design_contract_model`, `upsert_design_use_case_or_saga`, `upsert_design_inbound_endpoint` et `upsert_design_outbound_mapping` (avec `syncSavedDirectory: true`).
3. Vérifie `syncedDirectories` dans les réponses (ou appelle `sync_reverse_design_backend_directory`) puis valide avec `validate_and_preview_reverse_design_backend_bundle`.
'''.trim(),
    ),
    const ReverseMcpPromptTemplate(
      id: 'moderation',
      title: 'Revue et modération des artefacts Backend importés',
      badge: 'Modération',
      subtitle:
          'Consulte la file pendingReview du Design et valide ou rejette les éléments après vérification du code.',
      icon: Icons.verified_user_outlined,
      promptText: '''
Utilise le serveur MCP `specforge` pour modérer les artefacts Reverse Design Backend :
1. Appelle `list_moderation_queue` (`target: "design"`, `status: "pendingReview"`, `includeEvidence: true`), en lisant toutes les pages via `offset` tant que `nextOffset` est retourné.
2. Vérifie les éléments `inferred` / `documentedOnly` face au code source du dépôt.
3. Propose-moi le bilan avant d'appliquer les décisions confirmées via `moderate_reverse_spec_artifacts` (`target: "design"`).
''',
    ),
  ];
}

/// Ouvre la boîte de dialogue listant les prompts MCP prêts à coller pour
/// Claude Code, Copilot, OpenCode ou Cursor.
///
/// [fullAuditPrompt] est le texte complet des consignes que l'outil
/// `prepare_*` renverra à l'IA : il est consultable depuis le dialogue.
Future<void> showReverseMcpPromptsDialog(
  BuildContext context, {
  required String fullAuditPrompt,
  required ReverseMcpPromptMode mode,
  required String outputDirectory,
  String includedPaths = '',
  String excludedPaths = '',
  String instructions = '',
  String domainName = '',
  String domainCode = '',
  String serviceName = '',
  String serviceCode = '',
  String reverseSpecDirectory = '',
  ReverseImportHistory? reverseImportHistory,
}) {
  final lastSaved = reverseImportHistory
      ?.entriesForKind(
        mode == ReverseMcpPromptMode.reverseSpec
            ? ReverseImportKind.reverseSpec
            : ReverseImportKind.reverseDesignBackend,
      )
      .firstOrNull
      ?.effectiveDirectoryPath;

  return showDialog<void>(
    context: context,
    builder: (ctx) => _ReverseMcpPromptDialog(
      fullAuditPrompt: fullAuditPrompt,
      mode: mode,
      outputDirectory: outputDirectory,
      includedPaths: includedPaths,
      excludedPaths: excludedPaths,
      instructions: instructions,
      domainName: domainName,
      domainCode: domainCode,
      serviceName: serviceName,
      serviceCode: serviceCode,
      reverseSpecDirectory: reverseSpecDirectory,
      lastSavedDirectoryPath: lastSaved,
    ),
  );
}

class _ReverseMcpPromptDialog extends StatefulWidget {
  const _ReverseMcpPromptDialog({
    required this.fullAuditPrompt,
    required this.mode,
    required this.outputDirectory,
    required this.includedPaths,
    required this.excludedPaths,
    required this.instructions,
    required this.domainName,
    required this.domainCode,
    required this.serviceName,
    required this.serviceCode,
    required this.reverseSpecDirectory,
    required this.lastSavedDirectoryPath,
  });

  final String fullAuditPrompt;
  final ReverseMcpPromptMode mode;
  final String outputDirectory;
  final String includedPaths;
  final String excludedPaths;
  final String instructions;
  final String domainName;
  final String domainCode;
  final String serviceName;
  final String serviceCode;
  final String reverseSpecDirectory;
  final String? lastSavedDirectoryPath;

  @override
  State<_ReverseMcpPromptDialog> createState() =>
      _ReverseMcpPromptDialogState();
}

class _ReverseMcpPromptDialogState extends State<_ReverseMcpPromptDialog> {
  String _selectedId = 'full_e2e';
  bool _pauseAfterPreviews = true;
  String? _copiedId;
  bool _showFullPrompt = false;

  List<ReverseMcpPromptTemplate> get _templates => buildReverseMcpPromptTemplates(
    mode: widget.mode,
    outputDirectory: widget.outputDirectory,
    includedPaths: widget.includedPaths,
    excludedPaths: widget.excludedPaths,
    instructions: widget.instructions,
    domainName: widget.domainName,
    domainCode: widget.domainCode,
    serviceName: widget.serviceName,
    serviceCode: widget.serviceCode,
    reverseSpecDirectory: widget.reverseSpecDirectory,
    lastSavedDirectoryPath: widget.lastSavedDirectoryPath,
    pauseAfterPreviews: _pauseAfterPreviews,
  );

  Future<void> _copyTemplate(ReverseMcpPromptTemplate tpl) async {
    await Clipboard.setData(ClipboardData(text: tpl.promptText));
    if (!mounted) return;
    setState(() => _copiedId = tpl.id);
    ScaffoldMessenger.maybeOf(context)
      ?..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text('Prompt MCP « ${tpl.title} » copié.'),
          behavior: SnackBarBehavior.floating,
          duration: const Duration(seconds: 2),
        ),
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final modeLabel = widget.mode == ReverseMcpPromptMode.reverseSpec
        ? 'Reverse Spec'
        : 'Reverse API Backend';
    final templates = _templates;
    final selected =
        templates.where((t) => t.id == _selectedId).firstOrNull ??
        templates.first;
    final prepareTool = widget.mode == ReverseMcpPromptMode.reverseSpec
        ? 'prepare_reverse_spec_audit'
        : 'prepare_reverse_design_backend_audit';
    final usesFullPrompt = selected.promptText.contains(prepareTool);
    final showFullPrompt = usesFullPrompt && _showFullPrompt;

    return Dialog(
      key: const ValueKey('reverse-mcp-prompts-dialog'),
      insetPadding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 980, maxHeight: 700),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 12, 10),
              child: Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: colors.primaryContainer,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      Icons.hub_outlined,
                      size: 20,
                      color: colors.onPrimaryContainer,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Prompts IA MCP · $modeLabel',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Choisissez un scénario prêt à coller dans Claude Code, VS Code Copilot, OpenCode ou Cursor (serveur MCP `specforge` requis).',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: 'Fermer',
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close_rounded),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: SwitchListTile(
                key: const ValueKey('reverse-mcp-pause-switch'),
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 0,
                ),
                dense: true,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(10),
                  side: BorderSide(color: colors.outlineVariant),
                ),
                tileColor: colors.surfaceContainerLow,
                title: const Text(
                  'Pause de validation humaine après chaque prévisualisation (recommandé au 1er passage)',
                ),
                subtitle: Text(
                  _pauseAfterPreviews
                      ? 'L’IA s’arrête après validate_and_preview_* pour confirmer le découpage avant import.'
                      : 'L’IA enchaîne directement validation et import sans pause intermédiaire.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
                value: _pauseAfterPreviews,
                onChanged: (v) => setState(() => _pauseAfterPreviews = v),
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 340,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(12),
                      itemCount: templates.length,
                      separatorBuilder: (_, _) => const SizedBox(height: 6),
                      itemBuilder: (context, index) {
                        final tpl = templates[index];
                        final isSelected = tpl.id == selected.id;
                        final isCopied = _copiedId == tpl.id;
                        return InkWell(
                          key: ValueKey('reverse-mcp-prompt-item-${tpl.id}'),
                          borderRadius: BorderRadius.circular(10),
                          onTap: () => setState(() => _selectedId = tpl.id),
                          child: Container(
                            padding: const EdgeInsets.all(12),
                            decoration: BoxDecoration(
                              color: isSelected
                                  ? colors.primaryContainer.withValues(
                                      alpha: 0.55,
                                    )
                                  : colors.surfaceContainerLow,
                              borderRadius: BorderRadius.circular(10),
                              border: Border.all(
                                color: isSelected
                                    ? colors.primary
                                    : colors.outlineVariant,
                                width: isSelected ? 1.5 : 1,
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              spacing: 6,
                              children: [
                                Row(
                                  children: [
                                    Icon(
                                      tpl.icon,
                                      size: 16,
                                      color: isSelected
                                          ? colors.primary
                                          : colors.onSurfaceVariant,
                                    ),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        tpl.title,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              fontWeight: FontWeight.w700,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: colors.secondaryContainer,
                                        borderRadius: BorderRadius.circular(
                                          999,
                                        ),
                                      ),
                                      child: Text(
                                        tpl.badge,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color:
                                                  colors.onSecondaryContainer,
                                              fontWeight: FontWeight.w600,
                                            ),
                                      ),
                                    ),
                                    if (isCopied) ...[
                                      const SizedBox(width: 6),
                                      Icon(
                                        Icons.check_circle_rounded,
                                        size: 14,
                                        color: colors.primary,
                                      ),
                                      const SizedBox(width: 3),
                                      Text(
                                        'Copié',
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(color: colors.primary),
                                      ),
                                    ],
                                  ],
                                ),
                                Text(
                                  tpl.subtitle,
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Expanded(
                                child: Text(
                                  selected.title,
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                              FilledButton.icon(
                                key: const ValueKey(
                                  'reverse-mcp-prompt-copy-btn',
                                ),
                                onPressed: () => _copyTemplate(selected),
                                icon: Icon(
                                  _copiedId == selected.id
                                      ? Icons.check_rounded
                                      : Icons.copy_rounded,
                                  size: 18,
                                ),
                                label: Text(
                                  _copiedId == selected.id
                                      ? 'Copié !'
                                      : 'Copier ce prompt',
                                ),
                              ),
                            ],
                          ),
                          if (usesFullPrompt) ...[
                            const SizedBox(height: 10),
                            SegmentedButton<bool>(
                              key: const ValueKey('reverse-mcp-prompt-view'),
                              showSelectedIcon: false,
                              segments: const [
                                ButtonSegment(
                                  value: false,
                                  label: Text('Prompt à coller'),
                                ),
                                ButtonSegment(
                                  value: true,
                                  label: Text('Consignes complètes'),
                                ),
                              ],
                              selected: {showFullPrompt},
                              onSelectionChanged: (value) => setState(
                                () => _showFullPrompt = value.first,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              showFullPrompt
                                  ? 'Rien à coller ici : l’outil `$prepareTool` renvoie ces consignes à l’IA, en plusieurs parties, avec le référentiel à jour du projet cible.'
                                  : 'Prompt court volontairement : l’IA reçoit les consignes complètes via l’outil `$prepareTool`.',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                          const SizedBox(height: 12),
                          Expanded(
                            child: Container(
                              padding: const EdgeInsets.all(14),
                              decoration: BoxDecoration(
                                color: colors.surfaceContainerHighest.withValues(
                                  alpha: 0.45,
                                ),
                                borderRadius: BorderRadius.circular(10),
                                border: Border.all(
                                  color: colors.outlineVariant,
                                ),
                              ),
                              child: SingleChildScrollView(
                                key: ValueKey(
                                  '${selected.id}-$showFullPrompt',
                                ),
                                child: SelectableText(
                                  showFullPrompt
                                      ? widget.fullAuditPrompt
                                      : selected.promptText,
                                  key: const ValueKey(
                                    'reverse-mcp-prompt-preview',
                                  ),
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontFamily: 'monospace',
                                    height: 1.45,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.info_outline_rounded,
                    size: 16,
                    color: colors.onSurfaceVariant,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Pensez à démarrer le serveur MCP et à activer « Automatisation Reverse Spec & Backend » dans l’onglet MCP pour les imports, le rejeu et le CRUD.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                  TextButton(
                    onPressed: () => Navigator.of(context).pop(),
                    child: const Text('Fermer'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

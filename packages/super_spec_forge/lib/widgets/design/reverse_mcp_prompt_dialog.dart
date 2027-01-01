/// Fenêtre de sélection de prompts prêts à coller pour piloter les workflows
/// Reverse Spec et Reverse Design Backend via le serveur MCP `super_spec_forge`
/// depuis Claude Code, Copilot, OpenCode ou Cursor ([showReverseMcpPromptsDialog]).
library;

import 'dart:convert';

import 'package:material_ui/material_ui.dart';

import '../../ai/reverse_bff_audit_guide.dart';
import '../../ai/reverse_design_backend_prompt.dart';
import '../../services/reverse_import_history_store.dart';
import 'reverse_mcp_workspace_panel.dart';

/// Mode ciblé par le dialogue de prompts IA MCP.
enum ReverseMcpPromptMode {
  /// Atelier `Spec > Reverse spec`.
  reverseSpec,

  /// Atelier `Design > Reverse API Backend`.
  reverseDesignBackend,

  /// Atelier `Design > Reverse Front`.
  reverseDesignFront;

  /// Nom de l'atelier.
  String get label => switch (this) {
    reverseSpec => 'Reverse Spec',
    reverseDesignBackend => 'Reverse API Backend',
    reverseDesignFront => 'Reverse Front',
  };

  /// Outil MCP renvoyant les consignes d'audit.
  String get prepareToolName => switch (this) {
    reverseSpec => 'prepare_reverse_spec_audit',
    reverseDesignBackend => 'prepare_reverse_design_backend_audit',
    reverseDesignFront => 'prepare_reverse_design_front_audit',
  };

  /// Catégorie d'historique correspondante.
  ReverseImportKind get importKind => switch (this) {
    reverseSpec => ReverseImportKind.reverseSpec,
    reverseDesignBackend => ReverseImportKind.reverseDesignBackend,
    reverseDesignFront => ReverseImportKind.reverseDesignFront,
  };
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

/// Identifiant du scénario d'audit BFF.
const String reverseBffAuditTemplateId = 'bff_audit';

/// Dossier de sortie d'un audit BFF : [backendDirectory] s'il est personnalisé,
/// sinon un dossier distinct de celui des microservices.
String reverseBffOutputDirectory(String backendDirectory) {
  final normalized = normalizeReverseDesignBackendOutputDirectory(
    backendDirectory,
  );
  return normalized == defaultReverseDesignBackendOutputDirectory
      ? defaultReverseDesignBffOutputDirectory
      : normalized;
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
  String frontFramework = '',
  bool serviceIsBff = false,
}) {
  if (mode == ReverseMcpPromptMode.reverseDesignFront) {
    return _buildReverseFrontTemplates(
      outputDirectory: outputDirectory.trim().isEmpty
          ? 'reverse-design-front'
          : outputDirectory.trim(),
      backendOutputDirectory: backendOutputDirectory,
      framework: frontFramework,
      includedPaths: _normalizeMultilinePaths(includedPaths),
      excludedPaths: _normalizeMultilinePaths(excludedPaths),
      instructions: instructions.trim(),
      domainName: domainName.trim(),
      domainCode: domainCode.trim(),
      applicationName: serviceName.trim(),
      applicationCode: serviceCode.trim(),
      lastSavedDirectoryPath: lastSavedDirectoryPath?.trim() ?? '',
      pauseAfterPreviews: pauseAfterPreviews,
    );
  }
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
  const evidenceRule =
      'traite chaque entrée de `evidenceCheck.issues` en rouvrant le code (fichier, symbole ou lignes à corriger ; constat à retirer ou à passer en `openQuestions` si le code ne le prouve pas) ; si `evidenceCheck.checked` vaut `false`, rappelle l’outil avec `repositoryDirectory` = racine absolue du dépôt audité';
  const correctionRule =
      'corrige les `errors` retournées jusqu’à `valid: true` (3 cycles de correction maximum), sans inventer de référence, puis $evidenceRule';
  const summaryStep =
      'Appelle `list_moderation_queue` (`allFeatures: true`, `target: "all"`, `status: "pendingReview"`, `summaryOnly: true`)';

  // Les consignes détaillées (méthode, contrats, exemples) sont renvoyées par
  // les outils `prepare_*` : le lanceur impose leur lecture intégrale et ne
  // rappelle que les règles dont l'oubli coûte le plus cher.
  const approvalRule =
      'préviens-moi que SpecForge va demander mon accord ; si la réponse contient `approvalStatus: "awaitingUserApproval"`, rappelle l’outil avec seulement `approvalId` jusqu’à ma décision, sans relancer d’import ; si je refuse, corrige selon `userComment` et `correctionReport`';
  const readAllParts =
      'Lis **toutes les parties** des consignes retournées (rappelle l’outil avec `promptId` et `part` jusqu’à `partsCount`) avant d’ouvrir le code : elles contiennent la méthode, les contrats JSON et des exemples, et priment sur ce résumé.';
  const specKeyRules =
      '   Points de contrôle (détail dans les consignes) :\n'
      '   - **Granularité** : 2 à 6 initiatives pour tout le dépôt, 2 à 6 features par Bounded Context ; jamais 1 endpoint = 1 feature, regroupe CRUD, lectures simples et opérations symétriques.\n'
      '   - **Preuves** : chaque constat porte `assessment` et des `evidenceIds` vers un fichier, un symbole et des lignes réels.\n'
      '   - **Règles de gestion** : `RG-M-NNN` (macro) et `RG-<CONTEXTE>-NNN` (micro), titre français de 6 à 20 mots, `targetObjectIds` non vide ; reprends les codes existants.\n'
      '   - **Objets métier** : `technicalNames` anglais réels du code ; chaque attribut est un objet avec type réel, description métier et contraintes prouvées, sans nom pointé ; clés `dddType`, `objectType`, `keyAttributes`, `states` et `relationships` interdites.\n'
      '   - **Sous-objets** : crée un objet nommé seulement s’il a une identité, un cycle de vie, une règle ou au moins deux utilisations ; sinon, attribut `type: "object"` avec tous ses champs dans `children`. Une classe ou un nom parlant ne suffit pas.\n'
      '   - **Relations** : `name`, `cardinality` (`0:1`, `1:1`, `1:N`, `N:1`, `N:M`), `required` et `attribute` porteur, d’après le code.\n'
      '   - **Cycle de vie** : états `{name, label, description, isInitial, isTerminal}` et `lifecycleTransitions` `{fromState, toState, trigger, guardSummary}` prouvés par le code ; `isTerminal` seulement si le code interdit d’en sortir, sinon `openQuestion`.\n'
      '   - **Tableaux** : `estimatedMaxRows` uniquement si le code fixe une limite.\n'
      '   - **BDD** : aucune mention d’interface, un seul fait par étape, chaque règle micro couverte par au moins un scénario.\n'
      '   - **TDD** : `tddSuites` reprend les tests du dépôt (`status: "existing"`, preuve `kind: "test"`) et liste ceux qui manquent (`status: "missing"`) pour chaque règle micro et transition d’état. `fixtures` reprend les jeux de données complets des tests et des mocks, sans secret ni donnée personnelle réelle.';
  const backendKeyRules =
      '   Points de contrôle (détail dans les consignes) :\n'
      '   - **Preuves** : chaque élément porte `assessment` et s’appuie sur du code réel ; aucun endpoint, champ ou saga supposé.\n'
      '   - **Nommage** : `technicalName` anglais réel du code, libellé français dans `title` / `name` ; réutilise les `serviceCode`, Value Objects et codes `RG-*` existants.\n'
      '   - **Descriptions** : chaque champ porte une description métier et ses exemples, repris des décorateurs, commentaires ou DTO homologues ; `[Inféré]` si déduite de l’usage.\n'
      '   - **Contraintes** : reporte dans `schemaConstraints` chaque validateur du code (longueurs, bornes, motifs, listes, conditions, index) ; `x-mask` seulement si un motif ou des exemples le prouvent.\n'
      '   - **Cycle de vie** : états `{name, label, description, isInitial, isTerminal}` et `lifecycleTransitions` prouvés par le code ; `isTerminal` seulement si une garde interdit d’en sortir.\n'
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
5. Appelle `import_reverse_spec_bundle` avec la cible de l'étape 1 et `importDesignCatalog: true` ; $approvalRule.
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
   Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$cleanBackendDir` (`strictReferences: true`, `targetDomainIdOrCode` renseigné, max 3 cycles de correction), puis $evidenceRule.$phase2PauseLine
   Puis appelle `import_reverse_design_backend_bundle` avec le même `targetDomainIdOrCode` et `conflictStrategy: "smartMerge"`.
9. Complète les objets Spec avec les types, descriptions et contraintes du Backend, sans nouvelle analyse : appelle `replay_reverse_import` avec `importIdOrPath` = chemin absolu de `$cleanSpecDir`, `kind: "reverseSpec"` et `backendDirectory` = chemin absolu de `$cleanBackendDir`. Signale l'`attributeCoverage` obtenue. Appelle aussi `compare_reverse_spec_backend_objects` et départage dans le code chaque entrée de `inconsistencies`, en corrigeant l'audit fautif avant ce rejeu.
10. $summaryStep et rends un bilan unique consolidé (projet Spec, domaine(s) Design, compteurs des 5 assistants backend, éléments à modérer et règles divergentes à arbitrer).
'''.trim(),
  );

  final incrementalAuditTemplate = ReverseMcpPromptTemplate(
    id: 'incremental_audit',
    title: 'Mettre à jour l’audit (fichiers modifiés seulement)',
    badge: 'Incrémental',
    subtitle:
        'Relit uniquement le code changé depuis le dernier audit, corrige les constats touchés, puis réimporte.',
    icon: Icons.update_rounded,
    promptText: '''
Utilise le serveur MCP `specforge` pour mettre à jour l'audit existant de `$cleanOutDir/` **sans tout réanalyser** :
1. Appelle `list_changes_since_reverse_audit` avec `directory` = chemin absolu de `$cleanOutDir`. Si `upToDate` vaut `true`, dis-le-moi et arrête-toi.
2. Appelle `${mode == ReverseMcpPromptMode.reverseSpec ? 'prepare_reverse_spec_audit' : 'prepare_reverse_design_backend_audit'}` pour obtenir les règles de format, et lis toutes les parties. **N'exécute pas l'audit complet** : seules les étapes suivantes s'appliquent.
3. Lis les `changedFiles` utiles (ignore documentation, tests et configuration sans effet métier) et, au besoin, les fichiers qui les appellent. Si plus d'un tiers du code a changé, propose-moi plutôt un audit complet.
4. Reprends chaque entrée de `impacted` : confirme-la, corrige-la avec ses preuves (lignes comprises), ou retire-la si le code ne la porte plus. Ajoute les constats nouveaux. Ne touche pas au reste.
5. Conserve tous les `id`, `technicalName` et codes `RG-*` existants ; un nouvel élément reçoit un nouvel identifiant. Mets à jour les compteurs du `manifest`, `revision` et la date de l'audit (${mode == ReverseMcpPromptMode.reverseSpec ? '`generatedAt` à la racine de `index.json`' : '`audit.generatedAt`'}) avec l'heure réelle du début de cette analyse.
6. ${mode == ReverseMcpPromptMode.reverseSpec ? 'Appelle `validate_and_preview_reverse_spec_bundle` (avec `targetProjectIdOrName`) et $correctionRule.' : 'Appelle `validate_and_preview_reverse_design_backend_bundle` (avec `targetDomainIdOrCode`), corrige les erreurs (3 cycles maximum), puis $evidenceRule.'}
7. Présente-moi ce qui est ajouté, corrigé et retiré${mode == ReverseMcpPromptMode.reverseSpec ? ', dont `mergePreview.absentFromAudit`' : ''}, puis **attends ma confirmation**.
8. ${mode == ReverseMcpPromptMode.reverseSpec ? 'Appelle `import_reverse_spec_bundle` avec la même cible et `createNewProject: false` ; $approvalRule.' : 'Appelle `import_reverse_design_backend_bundle` avec le même domaine et `conflictStrategy: "smartMerge"`.'}
'''.trim(),
  );

  final enrichObjectsTemplate = ReverseMcpPromptTemplate(
    id: 'enrich_objects',
    title: 'Enrichir les objets Spec depuis le Backend',
    badge: 'Enrichissement',
    subtitle:
        'Complète les sous-objets et relations manquants à partir des deux dossiers existants, sans refaire l’audit.',
    icon: Icons.account_tree_outlined,
    promptText: '''
Utilise le serveur MCP `specforge` pour compléter les objets métier de `$cleanSpecDir/` à partir de `$cleanBackendDir/`, **sans refaire l'audit** :
1. Appelle `list_workspace_projects` et identifie le projet à enrichir ; en cas de doute, demande-moi.
2. Appelle `compare_reverse_spec_backend_objects` avec les chemins absolus de `$cleanSpecDir` (`specDirectory`) et `$cleanBackendDir` (`backendDirectory`), en lisant toutes les pages via `offset` tant que `nextOffset` est retourné.
3. Décide pour chaque élément de `gaps` :
   - **à créer** s'il a une identité ou un cycle de vie (`identity`), porte une règle (`rules`), ou est partagé (`shared`), et si ce critère a un sens métier ;
   - **à écarter** sinon (technique, transport, persistance) : ajoute `{"technicalName", "reason"}` dans `businessObjectExclusions` de `$cleanSpecDir/index.json`.
   Ne vise aucun nombre d'objets. N'en crée aucun pour les modèles listés dans `embedded` : leurs champs restent des sous-objets de l'attribut parent.
4. Ouvre uniquement les fichiers source cités par `evidenceRefs` ou nécessaires pour confirmer un objet ou un lien : le code reste la seule source de vérité.
5. Mets à jour uniquement les `$cleanSpecDir/bounded-contexts/*.json` concernés :
   - nouvel objet : `id` stable `obj-*`, `name` français, `technicalNames` réels, `kind` (`entity` ou `valueObject`), `attributes` détaillés, `invariants`, `assessment` et `evidenceIds` ;
   - parent : une entrée `relations` par lien (`targetObjectId`, `name`, `cardinality` parmi `0:1`, `1:1`, `1:N`, `N:1`, `N:M`, `required`, `description`, `attribute` = attribut du parent qui porte le lien) ; complète aussi les relations existantes ;
   - chaque attribut de `attributes` est un objet `{name, type, description, …}`. Types, contraintes et sous-champs sont complétés automatiquement depuis `$cleanBackendDir/` : rédige surtout les `description` manquantes (décorateur, commentaire, DTO homologue, puis usage avec le préfixe `[Inféré]`) ;
   - remplace tout attribut pointé (`enhancement.enhancementDone`) par le champ sur le sous-objet concerné ;
   - objet doté d'un statut : `lifecycleStates` en objets `{name, label, description, isInitial, isTerminal}` (garde les `name` existants) et `lifecycleTransitions` `{fromState, toState, trigger, guardSummary}`, d'après chaque écriture du statut dans le code ; `isTerminal` seulement si le code interdit d'en sortir, `openQuestion` dans le doute ;
   - tableau : `estimatedMaxRows` uniquement si le code fixe une limite ;
   - ajoute aussi les liens manquants entre objets existants, y compris d'un Bounded Context à l'autre ;
   - objet annoncé « intégré à son parent » par les avertissements de validation : laisse-le tel quel, SpecForge replie ses champs à l'import ; renseigne `standaloneReason` seulement si le métier le manipule seul ;
   - ne renomme et ne supprime aucun `id`, objet, règle ou preuve existant ; mets à jour les compteurs du `manifest`.
6. Appelle `validate_and_preview_reverse_spec_bundle` avec `targetProjectIdOrName` et `backendDirectory` (chemin absolu de `$cleanBackendDir`), vérifie `attributeCoverage` et $correctionRule. Rappelle `compare_reverse_spec_backend_objects` : `gaps` doit être vide, et chaque entrée de `inconsistencies` doit être départagée dans le code.
7. Présente-moi `attributeCoverage` et `mergePreview.objectChanges` (objets ajoutés, attributs détaillés, liés ou retirés, relations, états et transitions), `mergePreview.foldedObjects` (objets intégrés à leur parent), `mergePreview.keptFoldableObjects` (laissés nommés, avec la raison) et les modèles écartés avec leur raison, puis **attends ma confirmation**.
8. Appelle `import_reverse_spec_bundle` avec les mêmes `targetProjectIdOrName` et `backendDirectory`, et `createNewProject: false` ; $approvalRule. Résume ensuite les ajouts.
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
5. Appelle `import_reverse_spec_bundle` avec la cible de l'étape 1 ; $approvalRule.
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
      enrichObjectsTemplate,
      incrementalAuditTemplate,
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

  final bffDir = reverseBffOutputDirectory(cleanOutDir);
  final bffScope = <String>[
    '- `auditProfile`: "bff"',
    '- `outputDirectory`: ${jsonEncode(bffDir)}',
    if (normalizedIncluded.isNotEmpty)
      '- `includedPaths`: ${jsonEncode(normalizedIncluded)} (chemins séparés par `\\n`)',
    '- `excludedPaths`: ${jsonEncode(normalizedExcluded)} (chemins séparés par `\\n`)',
    if (domainCode.trim().isNotEmpty)
      '- `domainIdOrCode`: ${jsonEncode(domainCode.trim())} (${domainName.trim()})'
    else
      '- `domainIdOrCode` : le domaine choisi à l’étape 1',
    // Le service choisi dans la page peut être un microservice : il ne
    // désignerait alors pas le BFF.
    if (serviceIsBff && serviceCode.trim().isNotEmpty)
      '- `serviceIdOrCode`: ${jsonEncode(serviceCode.trim())} (${serviceName.trim()})'
    else
      '- `serviceIdOrCode` : le BFF, seulement s’il existe déjà dans le catalogue',
    if (reverseSpecDirectory.trim().isNotEmpty)
      '- `reverseSpecDirectory`: ${jsonEncode(reverseSpecDirectory.trim())}',
    if (instructions.trim().isNotEmpty)
      '- `instructions`: ${jsonEncode(instructions.trim())}',
  ].join('\n');
  final bffTemplate = ReverseMcpPromptTemplate(
    id: reverseBffAuditTemplateId,
    title: 'Audit BFF (agrégation pour les écrans)',
    badge: 'BFF',
    subtitle:
        'Relève les ViewModels, l’agrégation et les appels aux microservices, sans recopier leurs modèles, puis importe dans $bffDir/.',
    icon: Icons.call_merge_rounded,
    promptText: '''
Utilise le serveur MCP `specforge` pour importer le **BFF** (Backend For Frontend) de ce dépôt dans le Design :
1. Appelle `list_domain_systems_and_capabilities`. $domainTargetInstruction
   Vérifie que les microservices appelés par le BFF y figurent. S'il en manque, donne-moi la liste et propose de les importer d'abord : leurs appels ne pourront pas être reliés avant.
2. Appelle `prepare_reverse_design_backend_audit` avec :
$bffScope
3. $readAllParts
   Exécute-les ensuite en lecture seule sur le code du BFF et écris les 6 fichiers JSON uniquement dans `$bffDir/`.
$_bffKeyRules
4. Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$bffDir` (`strictReferences: true`, même domaine, 3 cycles de correction maximum), puis $evidenceRule.
$_bffConflictRule$phase2PauseLine
5. Appelle `import_reverse_design_backend_bundle` avec le même domaine, `targetServiceIdOrCode` = le BFF s'il existe déjà et `conflictStrategy: "smartMerge"`.
6. Appelle `list_moderation_queue` (`target: "design"`, `status: "pendingReview"`, `summaryOnly: true`) et rends un compte-rendu : endpoints, microservices reliés ou absents, appels sans délai ni réponse de secours, règles métier trouvées dans le BFF.
'''.trim(),
  );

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
   Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$cleanOutDir` (`strictReferences: true`, `targetDomainIdOrCode` renseigné si existant, 3 cycles de correction maximum), puis $evidenceRule.$phase2PauseLine
4. Appelle `import_reverse_design_backend_bundle` sur ce dossier (`conflictStrategy: "smartMerge"` et même `targetDomainIdOrCode` ou `newDomainName`/`newDomainCode`).
5. Appelle `list_moderation_queue` (`target: "design"`, `status: "pendingReview"`, `summaryOnly: true`) et rends un compte-rendu synthétique.
'''.trim(),
    ),
    bffTemplate,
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
   Appelle `validate_and_preview_reverse_design_backend_bundle` sur le chemin absolu de `$cleanOutDir` (3 cycles de correction maximum), puis $evidenceRule.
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
    enrichObjectsTemplate,
    incrementalAuditTemplate,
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

/// Règles BFF dont l'oubli coûte le plus cher, rappelées par les lanceurs.
const String _bffKeyRules =
    '   Points de contrôle (détail dans les consignes) :\n'
    '   - **Service** : `services[]` ne contient que le BFF, avec `kind: "bff"`.\n'
    '   - **ViewModels** : DTO de réponse, jamais des objets métier ; ne recopie pas les modèles des microservices.\n'
    '   - **Appels sortants** : `targetService` = `serviceCode` exact du microservice ; un service absent du catalogue va dans `openQuestions`.\n'
    '   - **Agrégation** : un cas d’usage par endpoint, avec les appels en parallèle ou en séquence et ce qui se passe si l’un échoue.\n'
    '   - **Session** : protection réelle de chaque route et transmission du jeton, sans aucune valeur secrète.';

/// Une route ou un contrat homonyme d'un microservice du même domaine serait
/// fusionné avec lui par l'import.
const String _bffConflictRule =
    '   Examine ensuite les `conflicts` : si une route ou un contrat du BFF porte le même nom qu’un élément d’un microservice, l’import les fusionnerait. Signale-le-moi et attends ma décision avant d’importer.';

List<ReverseMcpPromptTemplate> _buildReverseFrontTemplates({
  required String outputDirectory,
  required String backendOutputDirectory,
  required String framework,
  required String includedPaths,
  required String excludedPaths,
  required String instructions,
  required String domainName,
  required String domainCode,
  required String applicationName,
  required String applicationCode,
  required String lastSavedDirectoryPath,
  required bool pauseAfterPreviews,
}) {
  final bffDirectory = reverseBffOutputDirectory(backendOutputDirectory);
  final scope = <String>[
    framework.isEmpty
        ? '- `framework` : à lire dans `package.json` ou `pubspec.yaml`'
        : '- `framework`: ${jsonEncode(framework)}',
    '- `outputDirectory`: ${jsonEncode(outputDirectory)}',
    if (domainCode.isNotEmpty)
      '- `domainIdOrCode`: ${jsonEncode(domainCode)} ($domainName)',
    if (applicationCode.isNotEmpty)
      '- `applicationIdOrCode`: ${jsonEncode(applicationCode)} ($applicationName)',
    if (includedPaths.isNotEmpty)
      '- `includedPaths`: ${jsonEncode(includedPaths)}',
    if (excludedPaths.isNotEmpty)
      '- `excludedPaths`: ${jsonEncode(excludedPaths)}',
    if (instructions.isNotEmpty) '- `instructions`: ${jsonEncode(instructions)}',
  ].join('\n');
  final target = domainCode.isEmpty
      ? 'Appelle `list_domain_systems_and_capabilities` et choisis le domaine du BFF appelé par ce front ; en cas de doute, demande-moi. Passe-le dans `targetDomainIdOrCode`.'
      : 'Utilise `targetDomainIdOrCode: ${jsonEncode(domainCode)}`'
            '${applicationCode.isEmpty ? '' : ' et `targetApplicationIdOrCode: ${jsonEncode(applicationCode)}`'}.';
  final pause = pauseAfterPreviews
      ? '\n   - **Pause de validation** : présente-moi `importPreview` et attends ma confirmation avant d’importer.'
      : '';
  const read =
      'Lis toutes les parties des consignes retournées (`promptId` + `part` jusqu’à `partsCount`) avant d’ouvrir le code : elles priment sur ce résumé.';
  const keyRules =
      '   Points de contrôle :\n'
      '   - **Appels API** : suis chaque écran jusqu’à l’appel réseau réel ; c’est ce qui le relie au BFF.\n'
      '   - **Preuves** : `evidenceRefs` et `sourceRef` citent un fichier et des lignes réels.\n'
      '   - **Rien d’inventé** : une URL dynamique ou un droit incertain va dans `openQuestions`.\n'
      '   - **Routes serveur** du projet front : dans `serverRoutes`, jamais comme écrans.';
  const validate =
      '`validate_and_preview_reverse_design_front_bundle` sur le chemin absolu du dossier, corrige les `errors` jusqu’à `valid: true` (3 cycles maximum), puis traite chaque entrée de `evidenceCheck.issues` en rouvrant le code. Si `evidenceCheck.checked` vaut `false`, rappelle l’outil avec `repositoryDirectory`';
  const report =
      'Rends un bilan court : ajouts, `keptDifferences` à arbitrer, `pendingApiCalls`, `serverRoutes` et questions ouvertes';

  return <ReverseMcpPromptTemplate>[
    ReverseMcpPromptTemplate(
      id: 'full_e2e',
      title: 'Audit Front complet + Validation + Import',
      badge: 'Bout en bout',
      subtitle:
          'Audite écrans, appels API, routes et guards, corrige les erreurs, puis importe dans la conception Frontend.',
      icon: Icons.rocket_launch_rounded,
      promptText: '''
Utilise le serveur MCP `specforge` pour importer ce front existant :
1. Appelle `prepare_reverse_design_front_audit` avec :
$scope
2. $read
   Audite ensuite le code en lecture seule et écris les 3 fichiers JSON uniquement dans `$outputDirectory/`.
$keyRules
3. $target
   Appelle $validate.$pause
4. Appelle `import_reverse_design_front_bundle` avec la même cible. L’import ne remplace jamais une valeur existante.
5. $report.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'chained_front_and_bff',
      title: 'Chaîner Reverse BFF + Reverse Front',
      badge: 'Liens complets',
      subtitle:
          'Importe d’abord le BFF, puis le front dans le même domaine, pour relier chaque écran à ses endpoints.',
      icon: Icons.link_rounded,
      promptText: '''
Importe via le serveur MCP `specforge` un BFF puis le front qui l’appelle, **dans le même domaine**, pour relier les écrans aux points d’entrée.

### Phase 1 — BFF (`$bffDirectory/`)
1. Repère le code du BFF : dépôt voisin, dossier du monorepo, ou routes serveur du projet front (`server/api/`, `route.ts`, `+server.ts`). S’il est introuvable, demande-moi son emplacement.
2. $target
   Vérifie que le BFF y existe comme applicatif de type `bff` (`list_domain_systems_and_capabilities`) ; sinon, déclare-le dans `services[]` avec `kind: "bff"`.
3. Appelle `prepare_reverse_design_backend_audit` (`auditProfile: "bff"`, `outputDirectory: ${jsonEncode(bffDirectory)}`, même domaine), lis toutes les parties, puis écris les JSON.
$_bffKeyRules
4. Appelle `validate_and_preview_reverse_design_backend_bundle`, corrige les erreurs (3 cycles maximum).
$_bffConflictRule$pause
   Appelle ensuite `import_reverse_design_backend_bundle` avec ce domaine, `targetServiceIdOrCode` = le BFF s’il existe déjà et `conflictStrategy: "smartMerge"`.

### Phase 2 — Front (`$outputDirectory/`)
5. Appelle `prepare_reverse_design_front_audit` avec :
$scope
6. $read
   Écris les 3 fichiers JSON dans `$outputDirectory/`.
$keyRules
7. Appelle $validate.
   Pour chaque `pendingApiCalls`, compare la route au code du BFF : corrige l’audit qui se trompe, ou signale un appel vers un autre service.
8. Appelle `import_reverse_design_front_bundle` avec le même domaine. $report.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'dry_run',
      title: 'Audit + Validation seule (sans importer)',
      badge: 'Dry-run',
      subtitle:
          'Génère les 3 JSON et montre ce que l’import ajouterait, sans modifier le domaine.',
      icon: Icons.fact_check_outlined,
      promptText: '''
Utilise le serveur MCP `specforge` en mode dry-run (sans importer) :
1. Appelle `prepare_reverse_design_front_audit` avec :
$scope
2. $read
   Audite ensuite le code en lecture seule et écris les 3 fichiers JSON dans `$outputDirectory/`.
$keyRules
3. $target
   Appelle $validate.
4. N’appelle PAS l’import : présente-moi `importPreview`, les appels API en attente et les questions ouvertes.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'replay',
      title: 'Rejouer un dossier déjà généré (sans analyse IA)',
      badge: 'Sans IA',
      subtitle:
          'Réimporte un dossier reverse-design-front/ mémorisé, par exemple après une correction manuelle des JSON.',
      icon: Icons.replay_rounded,
      promptText: '''
Utilise le serveur MCP `specforge` pour rejouer un import Reverse Front sans ré-analyser le code :
1. Appelle `list_saved_reverse_imports` (`kind: "reverseDesignFront"`) pour retrouver le dossier mémorisé${lastSavedDirectoryPath.isEmpty ? '' : ' (dernier chemin : `$lastSavedDirectoryPath`)'}.
2. Appelle `replay_reverse_import` avec `dryRun: true` et présente-moi `importPreview` ou les `errors`.
3. Si `valid` vaut `true`, rappelle-le avec `dryRun: false`, puis résume les ajouts et les `keptDifferences`.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'incremental_audit',
      title: 'Mettre à jour l’audit (fichiers modifiés seulement)',
      badge: 'Incrémental',
      subtitle:
          'Relit uniquement les écrans touchés depuis le dernier audit, puis réimporte.',
      icon: Icons.update_rounded,
      promptText: '''
Utilise le serveur MCP `specforge` pour mettre à jour l’audit de `$outputDirectory/` **sans tout réanalyser** :
1. Appelle `list_changes_since_reverse_audit` avec `directory` = chemin absolu de `$outputDirectory`. Si `upToDate` vaut `true`, dis-le-moi et arrête-toi.
2. Appelle `prepare_reverse_design_front_audit` avec les paramètres ci-dessous pour obtenir les règles de format, sans refaire l’audit complet :
$scope
3. Relis les `changedFiles` utiles. Reprends chaque entrée de `impacted` : confirme-la, corrige-la avec ses preuves, ou retire-la. Ajoute les nouveaux écrans et appels. Ne touche pas au reste et garde les `technicalName`.
4. Mets à jour `audit.revision` et `audit.generatedAt` (heure réelle du début de cette analyse).
5. $target
   Appelle $validate.
6. Présente-moi ce qui change, attends ma confirmation, puis appelle `import_reverse_design_front_bundle`.
'''.trim(),
    ),
    ReverseMcpPromptTemplate(
      id: 'pending_calls',
      title: 'Résoudre les appels API en attente',
      badge: 'Liens BFF',
      subtitle:
          'Cherche pourquoi des écrans ne sont reliés à aucun endpoint et propose une correction.',
      icon: Icons.link_off_rounded,
      promptText: '''
Utilise le serveur MCP `specforge` pour relier les écrans à leurs points d’entrée :
1. $target
   Appelle `validate_and_preview_reverse_design_front_bundle` sur le chemin absolu de `$outputDirectory` et relève `importPreview.pendingApiCalls`.
2. Appelle `list_design_endpoints` pour ce domaine.
3. Pour chaque appel en attente, rouvre le code cité par son `sourceRef` et classe-le :
   - route mal relevée dans l’audit : corrige `screens.json` ;
   - endpoint absent du Design : signale qu’il faut importer ou compléter le BFF ;
   - appel vers un autre service ou un tiers : signale-le, sans le forcer.
4. Présente-moi le classement et attends ma confirmation avant de réimporter avec `import_reverse_design_front_bundle`.
'''.trim(),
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
  String frontFramework = '',
  String bffAuditPrompt = '',
  bool serviceIsBff = false,
}) {
  final lastSaved = reverseImportHistory
      ?.entriesForKind(mode.importKind)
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
      frontFramework: frontFramework,
      bffAuditPrompt: bffAuditPrompt,
      serviceIsBff: serviceIsBff,
    ),
  );
}

class _ReverseMcpPromptDialog extends StatelessWidget {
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
    required this.frontFramework,
    required this.bffAuditPrompt,
    required this.serviceIsBff,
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
  final String frontFramework;
  final String bffAuditPrompt;
  final bool serviceIsBff;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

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
                          'Prompts IA MCP · ${mode.label}',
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
            Expanded(
              child: ReverseMcpWorkspacePanel(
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
                lastSavedDirectoryPath: lastSavedDirectoryPath,
                frontFramework: frontFramework,
                bffAuditPrompt: bffAuditPrompt,
                serviceIsBff: serviceIsBff,
                embedded: false,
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
                      'Pensez à démarrer le serveur MCP et à activer « Automatisation Reverse Spec & Backend » dans Outils › Connexion aux agents IA pour les imports, le rejeu et le CRUD.',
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

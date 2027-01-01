/// Barre d'actions rapides contextuelles pour les chats IA des wizards de
/// spécification ([SpecChatQuickAction], [SpecChatQuickActionsBar]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/architecture_decision_record.dart';
import '../models/cost/cost_forge_stage.dart';
import '../models/qa/qa_forge_stage.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_forge_stage.dart';
import '../models/ux/ux_forge_stage.dart';
import 'spec_chat_widgets.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_forge_tooltip.dart';

/// Description immuable d'une action rapide proposée au-dessus de la saisie du chat IA.
@immutable
class SpecChatQuickAction {
  /// Construit une action rapide de chat IA.
  const SpecChatQuickAction({
    required this.id,
    required this.label,
    required this.tooltip,
    required this.icon,
    required this.onPressed,
    this.isPrimary = false,
    this.actionKey,
  });

  /// Identifiant stable de l'action (utilisé comme [ValueKey] par défaut).
  final String id;

  /// Libellé concis affiché dans la puce [ActionChip].
  final String label;

  /// Infobulle détaillant ce que l'action demande à l'agent IA.
  final String tooltip;

  /// Icône affichée dans l'avatar de la puce.
  final IconData icon;

  /// Callback exécuté au clic (désactivé automatiquement pendant un envoi IA).
  final VoidCallback onPressed;

  /// Met en avant l'icône avec la couleur primaire plutôt que secondaire.
  final bool isPrimary;

  /// Clé personnalisée optionnelle pour préserver des clés de test existantes.
  final Key? actionKey;
}

/// Barre compacte d'actions rapides affichée au-dessus de `SpecChatComposer`.
class SpecChatQuickActionsBar extends StatelessWidget {
  /// Crée une barre d'actions rapides pour un chat IA d'étape de wizard.
  const SpecChatQuickActionsBar({
    required this.actions,
    required this.sending,
    this.barKey,
    super.key,
  });

  /// Actions rapides à afficher. Si la liste est vide, rien n'est rendu.
  final List<SpecChatQuickAction> actions;

  /// Vrai lorsqu'un tour IA est en cours : désactive toutes les puces.
  final bool sending;

  /// Clé de test optionnelle appliquée au conteneur racine de la barre.
  final Key? barKey;

  @override
  Widget build(BuildContext context) {
    if (actions.isEmpty || !SpecForgePrismScope.of(context).canEdit) {
      return const SizedBox.shrink();
    }
    final colors = Theme.of(context).colorScheme;
    return Container(
      key: barKey,
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.7),
        border: Border(top: BorderSide(color: colors.outlineVariant)),
      ),
      child: Wrap(
        spacing: 8,
        runSpacing: 6,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          for (final action in actions)
            SpecForgeTooltip(
              title: action.label,
              message: action.tooltip,
              icon: action.icon,
              tone: action.isPrimary
                  ? SpecForgeTooltipTone.accent
                  : SpecForgeTooltipTone.neutral,
              child: ActionChip(
                key: action.actionKey ?? ValueKey(action.id),
                avatar: Icon(
                  action.icon,
                  size: 16,
                  color: action.isPrimary ? colors.primary : colors.secondary,
                ),
                label: Text(
                  action.label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                visualDensity: VisualDensity.compact,
                onPressed: sending ? null : action.onPressed,
              ),
            ),
        ],
      ),
    );
  }
}

/// Construit la puce d'action rapide en mode économique (« Compléter avec le brief »)
/// demandant à l'agent de consulter l'index enrichi et les outils lecture seule
/// (`list_brief_documents`, `search_brief_documents`, `read_brief_document`)
/// pour compléter l'étape courante sans injecter les fichiers bruts
/// (retourne `null` si aucun document de brief n'est importé).
SpecChatQuickAction? buildBriefDirectQuickAction({
  required SpecForgeProject project,
  required String actionId,
  required String stageDescription,
  required VoidCallback onPressed,
}) {
  final docs = project.briefDocuments;
  if (docs.isEmpty) return null;
  final totalBytes = SpecBriefDirectToggleChip.totalBytesOf(docs);
  final sizeLabel = SpecBriefDirectToggleChip.formatBytes(totalBytes);
  return SpecChatQuickAction(
    id: actionId,
    label: 'Compléter avec le brief (${docs.length})',
    tooltip:
        'Mode économique : demande à l’IA de consulter l’index enrichi des '
        '${docs.length} document(s) de brief ($sizeLabel) et de lire uniquement '
        'les extraits pertinents via ses outils pour $stageDescription '
        '(sans envoyer tous les fichiers bruts).',
    icon: Icons.library_books_outlined,
    onPressed: onPressed,
  );
}

/// Construit les actions rapides contextuelles pour une étape du wizard de
/// spécification métier ([SpecForgeStage]).
List<SpecChatQuickAction> buildSpecStageQuickActions({
  required SpecForgeProject project,
  required SpecForgeStage stage,
  required VoidCallback onComplementLexicon,
  required ValueChanged<String> onSendPrompt,
  VoidCallback? onAnalyzeWithBriefDirect,
  AdrCatalog? adrCatalog,
}) {
  final briefDirectAction = onAnalyzeWithBriefDirect == null
      ? null
      : buildBriefDirectQuickAction(
          project: project,
          actionId: 'spec-chat-${stage.name}-brief-direct-action',
          stageDescription: 'enrichir l’étape « ${stage.title} »',
          onPressed: onAnalyzeWithBriefDirect,
        );
  final base = _buildSpecStageBaseQuickActions(
    project: project,
    stage: stage,
    onComplementLexicon: onComplementLexicon,
    onSendPrompt: onSendPrompt,
    adrCatalog: adrCatalog,
  );
  return <SpecChatQuickAction>[
    ...base,
    ?briefDirectAction,
  ];
}

List<SpecChatQuickAction> _buildSpecStageBaseQuickActions({
  required SpecForgeProject project,
  required SpecForgeStage stage,
  required VoidCallback onComplementLexicon,
  required ValueChanged<String> onSendPrompt,
  AdrCatalog? adrCatalog,
}) {
  final featureLabel = project.activeFeature.displayLabel;
  final featureSuffix = project.hasSingleDefaultFeature
      ? ''
      : ' pour la feature « $featureLabel »';
  final featureCode = project.hasSingleDefaultFeature
      ? null
      : (project.activeFeature.code.trim().isNotEmpty
            ? project.activeFeature.code.trim()
            : project.activeFeature.name);
  final acceptedAdrCount = adrCatalog == null
      ? 0
      : adrCatalog.records.where((r) => r.status.isBinding).length;
  final adrScopePhrase = acceptedAdrCount > 0
      ? 'des $acceptedAdrCount ADR accepté(s)'
      : 'des ADR du workspace';

  switch (stage) {
    case SpecForgeStage.vision:
      final hasVisionContent =
          project.vision.personas.isNotEmpty ||
          project.vision.objectives.isNotEmpty ||
          project.vision.problemStatement.trim().isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-vision-personas-action',
          label: 'Compléter personas & irritants',
          tooltip:
              'Proposer ou enrichir les personas, leurs objectifs et leurs irritants métier',
          icon: Icons.groups_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Enrichis le cadrage avec les personas clés manquants, leurs objectifs opérationnels et leurs irritants concrets$featureSuffix.',
          ),
        ),
        SpecChatQuickAction(
          id: 'spec-chat-vision-mvp-action',
          label: 'Délimiter MVP & hors-périmètre',
          tooltip:
              'Clarifier les objectifs mesurables, contraintes majeures et le hors-périmètre V1',
          icon: Icons.filter_center_focus_rounded,
          onPressed: () => onSendPrompt(
            'Aide-moi à clarifier les objectifs mesurables, les contraintes majeures (sécurité, conformité, intégrations) et le hors-périmètre V1 pour sécuriser le MVP$featureSuffix.',
          ),
        ),
        if (hasVisionContent)
          SpecChatQuickAction(
            id: 'spec-chat-vision-audit-action',
            label: 'Auditer les zones d’ombre',
            tooltip:
                'Détecter les manques, contradictions, doublons de personas et hypothèses implicites',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite le cadrage actuel pour détecter les zones d’ombre, contradictions, doublons de personas ou contraintes implicites avant de passer aux étapes suivantes.',
            ),
          ),
        SpecChatQuickAction(
          id: 'spec-chat-vision-adr-validation-action',
          label: 'Validation ADR',
          tooltip:
              'Valider le cadrage au regard $adrScopePhrase et adapter objectifs, contraintes, personas et hors-périmètre pour être en phase',
          icon: Icons.gavel_rounded,
          onPressed: () => onSendPrompt(
            'Effectue une validation ADR complète du cadrage$featureSuffix afin de vérifier et mettre en phase l’étape avec les Architecture Decision Records (ADR) du workspace : '
            '1) consulte impérativement les ADR du workspace (bloc ADR du contexte et outil `inspect_adr`, en distinguant les ADR `accepted` contraignants — transverses et par domaine applicatif — des ADR `proposed` à arbitrer) ; '
            '2) contrôle la conformité du cadrage actuel (vision, problème adressé, proposition de valeur, objectifs, personas, contraintes et hors-périmètre) au regard de chaque ADR applicable et restitue un bilan clair sourcé par code `ADR-xxxx` dans `message` (points conformes, écarts/contradictions et contraintes manquantes) ; '
            '3) si un arbitrage métier ou une dérogation à un ADR est nécessaire, pose les questions ciblées via `askUser`, sinon modifie directement `specPatch.vision` (en conservant les `id` existants des personas) pour aligner objectifs, contraintes (en citant les codes `ADR-xxxx`), hors-périmètre, proposition de valeur et personas sur les ADR — et aligne également `specPatch.cahierDesCharges` si le cahier d’exigence existe déjà et présente un écart manifeste ; '
            '4) si aucun ADR n’est enregistré dans le catalogue, indique-le clairement et signale les choix structurants du cadrage qui mériteraient un ADR.',
          ),
        ),
      ];

    case SpecForgeStage.lexicon:
      final complementLabel = featureCode != null
          ? 'Compléter le lexique ($featureCode)'
          : 'Rechercher un complément de lexique';
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-lexicon-complement-action',
          actionKey: const ValueKey('spec-chat-lexicon-complement-action'),
          label: complementLabel,
          tooltip:
              'Rechercher avec l’IA les termes métier, sigles et ambiguïtés manquants pour $featureLabel',
          icon: Icons.manage_search_rounded,
          isPrimary: true,
          onPressed: onComplementLexicon,
        ),
        if (project.lexicon.terms.isNotEmpty)
          SpecChatQuickAction(
            id: 'spec-chat-lexicon-audit-action',
            actionKey: const ValueKey('spec-chat-lexicon-audit-action'),
            label: 'Vérifier doublons & ambiguïtés',
            tooltip:
                'Détecter les doublons, faux-amis et termes ambigus dans le lexique partagé',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Vérifie les éventuels doublons, synonymes ou ambiguïtés dans le lexique métier partagé'
              '${project.hasSingleDefaultFeature ? '' : ' au regard de la feature « $featureLabel »'}.',
            ),
          ),
        SpecChatQuickAction(
          id: 'spec-chat-lexicon-conventions-action',
          label: 'Conventions & unités métier',
          tooltip:
              'Compléter les conventions de nommage, devises HT/TTC, formats de dates et unités',
          icon: Icons.straighten_outlined,
          onPressed: () => onSendPrompt(
            'Propose et complète les conventions terminologiques et d’unités du lexique partagé (devises HT/TTC, formats de dates/identifiants, fuseaux horaires, statuts canoniques).',
          ),
        ),
      ];

    case SpecForgeStage.specifications:
      final cdc = project.cahierDesCharges;
      final hasSpecItems =
          cdc.functionalRequirements.isNotEmpty || cdc.useCases.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-specifications-complete-action',
          label: 'Compléter EXF & capacités fonctionnelles',
          tooltip:
              'Compléter les modules, exigences MoSCoW vérifiables et capacités fonctionnelles alternatives',
          icon: Icons.playlist_add_check_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Analyse le cadrage et le lexique pour compléter les modules, les exigences fonctionnelles (EXF-xxx avec critères d’acceptation vérifiables) et les capacités fonctionnelles nominales/alternatives manquantes.',
          ),
        ),
        SpecChatQuickAction(
          id: 'spec-chat-specifications-nfr-action',
          label: 'Ajouter les ENF clés',
          tooltip:
              'Compléter les exigences non fonctionnelles chiffrées (performance, sécurité, conformité)',
          icon: Icons.shield_outlined,
          onPressed: () => onSendPrompt(
            'Complète les exigences non fonctionnelles (ENF-xxx) manquantes avec des métriques cibles chiffrées (performance, sécurité/RGPD, disponibilité, ergonomie, interopérabilité).',
          ),
        ),
        if (hasSpecItems)
          SpecChatQuickAction(
            id: 'spec-chat-specifications-audit-action',
            label: 'Vérifier doublons & couverture',
            tooltip:
                'Détecter les exigences redondantes, critères vagues et personas/objectifs non couverts',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite le cahier d’exigence actuel : détecte les exigences ou capacités fonctionnelles en doublon ou contradictoires, les critères d’acceptation trop vagues, et vérifie que chaque persona et objectif du cadrage est bien couvert.',
            ),
          ),
        SpecChatQuickAction(
          id: 'spec-chat-specifications-adr-validation-action',
          label: 'Validation ADR',
          tooltip:
              'Valider le cahier d’exigence au regard $adrScopePhrase et adapter modules, EXF, capacités fonctionnelles et ENF pour être en phase',
          icon: Icons.gavel_rounded,
          onPressed: () => onSendPrompt(
            'Effectue une validation ADR complète du cahier d’exigence$featureSuffix afin de vérifier et mettre en phase l’étape avec les Architecture Decision Records (ADR) du workspace : '
            '1) consulte impérativement les ADR du workspace (bloc ADR du contexte et outil `inspect_adr`, en distinguant les ADR `accepted` contraignants — transverses et par domaine applicatif — des ADR `proposed` à arbitrer) ; '
            '2) vérifie la conformité des modules, exigences fonctionnelles (`EXF-xxx` et critères d’acceptation), capacités fonctionnelles (use cases) et exigences non fonctionnelles (`ENF-xxx`) au regard de chaque ADR applicable (décision retenue, `enforcementRules`, `verificationCriteria`, `systemImpacts` et exigences qualité/sécurité) et restitue un bilan clair sourcé par code `ADR-xxxx` dans `message` ; '
            '3) si un arbitrage métier ou une dérogation à un ADR est nécessaire, pose les questions ciblées via `askUser`, sinon modifie directement `specPatch.cahierDesCharges` (et `specPatch.vision` si une contrainte ou un hors-périmètre du cadrage doit aussi être aligné) en conservant les `id` et codes existants (`EXF-xxx`, `ENF-xxx`) : corrige les exigences ou parcours contraires aux ADR, complète les `ENF-xxx` et critères d’acceptation découlant des ADR et référence les codes `ADR-xxxx` concernés ; '
            '4) si aucun ADR n’est enregistré dans le catalogue, indique-le clairement et signale les exigences structurantes qui mériteraient un ADR.',
          ),
        ),
      ];

    case SpecForgeStage.eventStorming:
      final hasFlows = project.eventStorming.documents.any(
        (doc) => doc.flow.isNotEmpty,
      );
      final openHotspots = project.eventStorming.openHotspotCount;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-eventStorming-branches-action',
          label: 'Compléter erreurs & branches',
          tooltip:
              'Ajouter les branches d’erreur (outcomes), politiques réactives et systèmes externes manquants',
          icon: Icons.alt_route_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Enrichis l’Event Storming avec les branches d’erreur (outcomes), les politiques réactives (« Quand …, alors … »), les read models et les systèmes externes (EXT-*) manquants. '
            'Veille à ce que chaque `outcomes[].domain_event.name` se termine directement par son participe passé (sans adverbe ni complément après : place la cause dans `condition` ou `data`).',
          ),
        ),
        if (openHotspots > 0)
          SpecChatQuickAction(
            id: 'spec-chat-eventStorming-arbitrate-hotspots-action',
            label: 'Arbitrer hotspots ($openHotspots)',
            tooltip:
                'Trancher les hotspots ouverts via askUser puis enregistrer leur résolution et impact sur le flux',
            icon: Icons.gavel_rounded,
            onPressed: () => onSendPrompt(
              'Aide-moi à arbitrer les $openHotspots hotspot(s) Event Storming encore ouvert(s) en commençant par les plus critiques : '
              'propose des options métier claires via askUser puis enregistre chaque décision retenue dans `resolution` en passant le hotspot au statut `resolved` et en ajustant le flux si nécessaire.',
            ),
          ),
        if (hasFlows)
          SpecChatQuickAction(
            id: 'spec-chat-eventStorming-hotspots-action',
            label: 'Recenser les hotspots',
            tooltip:
                'Faire émerger les zones d’ombre, dépendances risquées et questions critiques en hotspots',
            icon: Icons.local_fire_department_outlined,
            onPressed: () => onSendPrompt(
              'Analyse les flux d’Event Storming pour identifier les zones d’ombre métier, dépendances risquées et questions non tranchées, et matérialise-les en hotspots (HS-xx) priorisés.',
            ),
          ),
        if (hasFlows)
          SpecChatQuickAction(
            id: 'spec-chat-eventStorming-audit-action',
            label: 'Vérifier grammaire & doublons',
            tooltip:
                'Contrôler les conventions DSL (infinitif / passé composé), le catalogue et les liens triggered_by',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Vérifie l’intégrité du DSL Event Storming : commandes à l’infinitif, événements au passé composé terminés directement par le participe passé (sans adverbe ni complément après, y compris dans `outcomes[]`, en déplaçant les motifs dans `condition` ou `data`), références catalogue (ACT-*, AGG-*, EXT-*) sans doublon ni orphelin, et cohérence des chaînes triggered_by.',
            ),
          ),
      ];

    case SpecForgeStage.impactAnalysis:
      final hasFindings = project.impactAnalysis.findings.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-impactAnalysis-scan-action',
          label: 'Analyser impacts & similitudes',
          tooltip:
              'Rechercher les domaines, services, capacités et objets métiers existants impactés et proposer des similitudes d’architecture',
          icon: Icons.radar_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Effectue une recherche d’impact complète$featureSuffix parmi les domaines, services/systèmes, capacités et objets métiers existants dans le workspace, puis propose des similitudes concrètes dans le design d’architecture avant l’étape Objets métiers.',
          ),
        ),
        SpecChatQuickAction(
          id: 'spec-chat-impactAnalysis-reuse-action',
          label: 'Proposer réutilisations Design',
          tooltip:
              'Identifier les modèles, Value Objects, capacités et patterns d’intégration existants à réutiliser',
          icon: Icons.architecture_rounded,
          onPressed: () => onSendPrompt(
            'Identifie les similitudes dans le design d’architecture$featureSuffix : quels modèles Design, Value Objects, capacités existantes et patterns d’intégration (endpoints, ACL, sagas) pouvons-nous réutiliser ou reproduire ?',
          ),
        ),
        if (hasFindings)
          SpecChatQuickAction(
            id: 'spec-chat-impactAnalysis-risks-action',
            label: 'Évaluer risques & couplages',
            tooltip:
                'Analyser les impacts forts, risques de couplage, capacités en décommissionnement et features validées',
            icon: Icons.warning_amber_rounded,
            onPressed: () => onSendPrompt(
              'Évalue les risques d’architecture et de couplage liés aux impacts identifiés$featureSuffix (évolutions cassantes sur features validées, capacités à décommissionner, dépendances inter-domaines) et propose des arbitrages.',
            ),
          ),
      ];

    case SpecForgeStage.businessObjects:
      final hasObjects = project.businessObjects.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-businessObjects-constraints-action',
          label: 'Compléter contraintes & exemples',
          tooltip:
              'Enrichir les contraintes JSON Schema, masques x-mask, index et exemples réalistes',
          icon: Icons.tune_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Complète les objets métiers avec les contraintes JSON Schema manquantes (min/max, pattern, x-mask, x-searchable, x-database-index, x-enumNames/x-enumDescriptions) et des exemples réalistes conformes aux préférences du modèle.',
          ),
        ),
        if (hasObjects)
          SpecChatQuickAction(
            id: 'spec-chat-businessObjects-audit-action',
            label: 'Vérifier doublons & limites 200',
            tooltip:
                'Détecter les doublons d’entités/attributs (y compris features sœurs) et vérifier les limites 200',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les objets métiers : détecte les doublons ou synonymes (y compris avec les features sœurs via list_sibling_features_business_objects), les incohérences de relations/cycles de vie, et vérifie les limites strictes (<= 200 attributs par objet et <= 200 lignes par tableau imbriqué).',
            ),
          ),
        if (hasObjects)
          SpecChatQuickAction(
            id: 'spec-chat-businessObjects-lifecycle-action',
            label: 'Affiner cycles de vie',
            tooltip:
                'Compléter les états initiaux/terminaux et les transitions avec déclencheurs et gardes',
            icon: Icons.sync_alt_rounded,
            onPressed: () => onSendPrompt(
              'Passe en revue les cycles de vie des objets métiers : complète les états initiaux/terminaux et les transitions manquantes (déclencheur et condition de garde) alignées sur le cahier d’exigence et l’Event Storming.',
            ),
          ),
        if (hasObjects)
          SpecChatQuickAction(
            id: 'spec-chat-businessObjects-english-dictionary-action',
            label: 'Vérifier anglais & dictionnaire',
            tooltip:
                'Vérifier que les noms techniques sont en anglais et conformes au Dictionnaire technique et domaine (règles de modélisation, Gouvernance Glossaire et Glossaire d’entreprise)',
            icon: Icons.translate_rounded,
            onPressed: () => onSendPrompt(
              'Vérifie l’ensemble des objets métiers$featureSuffix afin de garantir que tous les identifiants techniques sont bien en anglais ASCII strict et validés par le Dictionnaire technique et domaine : '
              '1) contrôle les noms techniques (`technicalName` en PascalCase anglais, `attributes[*].name`, sous-attributs `children[*].name`, `relations[*].name`, valeurs `enumValues` et codes d’états `lifecycleStates[*].name`) tout en conservant les libellés humains (`name`, `description`, `label`) dans la langue de contenu ; '
              '2) valide chaque objet et attribut au regard des règles actives du Dictionnaire technique & Modèle (`*Id`/`*Ref`/`*Code`/`*Number`/`*Key`, `*At`/`*Date`, `is*`/`has*`/`can*`, unités, singulier/pluriel, casse et contre-exemples), de la Gouvernance Glossaire (aucun synonyme toxique / `forbiddenSynonyms`, emploi strict des termes `canonical`), du Glossaire d’entreprise (`technicalNameHint`, `forbiddenTerms`) et de l’alignement avec les domaines/modèles existants (`list_design_domain_models`, `list_sibling_features_business_objects`, `run_coherence_audit`) ; '
              '3) conserve impérativement les `id` exacts existants, propose via `askUser` les arbitrages ambigus ou renommages impactant une feature validée ou un domaine Design, puis applique les corrections validées dans `specPatch.businessObjects`.',
            ),
          ),
      ];

    case SpecForgeStage.exampleMapping:
      final hasMappings = project.exampleMappings.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-exampleMapping-boundaries-action',
          label: 'Générer cas limites & erreurs',
          tooltip:
              'Ajouter des cartes vertes concrètes couvrant les bornes, erreurs, transitions et habilitations',
          icon: Icons.grid_view_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Enrichis les tableaux d’Example Mapping avec des exemples concrets (cartes vertes) couvrant les cas aux bornes (boundary), erreurs métier, transitions d’état et habilitations.',
          ),
        ),
        if (hasMappings)
          SpecChatQuickAction(
            id: 'spec-chat-exampleMapping-questions-action',
            label: 'Lever les questions rouges',
            tooltip:
                'Proposer des arbitrages via askUser pour résoudre les cartes rouges encore ouvertes',
            icon: Icons.help_outline_rounded,
            onPressed: () => onSendPrompt(
              'Passe en revue les cartes rouges (questions ouvertes) de l’Example Mapping et propose des options d’arbitrage concrètes via askUser afin de les résoudre et d’affiner les objets métiers impactés.',
            ),
          ),
        if (hasMappings)
          SpecChatQuickAction(
            id: 'spec-chat-exampleMapping-refine-action',
            label: 'Affiner les objets métiers',
            tooltip:
                'Propager dans businessObjects les attributs, bornes ou états révélés par les exemples',
            icon: Icons.hub_outlined,
            onPressed: () => onSendPrompt(
              'Vérifie si les exemples et règles de l’Example Mapping révèlent des attributs, énumérations, bornes JSON Schema ou états de cycle de vie manquants dans businessObjects, et applique les affinages correspondants.',
            ),
          ),
      ];

    case SpecForgeStage.businessRules:
      final hasRules = project.businessRules.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-businessRules-categories-action',
          label: 'Couvrir les 5 catégories RG',
          tooltip:
              'Compléter les règles validation, calcul, transition d’état, habilitation et déclencheur',
          icon: Icons.gavel_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Identifie et ajoute les règles de gestion (RG-xxx) manquantes pour couvrir les 5 catégories pertinentes : validation, calcul, transition d’état, habilitation (permission) et déclencheur (trigger), avec messages d’erreur explicites.',
          ),
        ),
        if (hasRules)
          SpecChatQuickAction(
            id: 'spec-chat-businessRules-audit-action',
            label: 'Vérifier doublons & conflits',
            tooltip:
                'Détecter les règles RG redondantes, contradictoires ou liées à des attributs inexistants',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les règles de gestion existantes : détecte les doublons, contradictions entre seuils ou transitions, messages d’erreur manquants, et vérifie que chaque targetObjectIds et targetAttributes correspond exactement aux objets métiers.',
            ),
          ),
        if (hasRules)
          SpecChatQuickAction(
            id: 'spec-chat-businessRules-examples-action',
            label: 'Ajouter exemples testables',
            tooltip:
                'Enrichir les règles RG avec des cas concrets accepté / limite / rejeté pour la QA',
            icon: Icons.playlist_add_check_circle_outlined,
            onPressed: () => onSendPrompt(
              'Complète les règles de gestion qui manquent d’exemples concrets (cas nominal accepté, cas limite et cas rejeté avec message d’erreur exact) afin de préparer la phase BDD/TDD.',
            ),
          ),
      ];

    case SpecForgeStage.reviewExport:
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'spec-chat-reviewExport-audit-action',
          label: 'Audit de cohérence 360°',
          tooltip:
              'Exécuter run_coherence_audit pour analyser les écarts inter-étapes sur toute la spec',
          icon: Icons.verified_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Lance l’outil run_coherence_audit et réalise un audit transversal complet (Cadrage, Lexique, Cahier d’exigence, Event Storming, Objets métiers, Example Mapping et Règles de gestion) en listant les anomalies prioritaires à corriger.',
          ),
        ),
        SpecChatQuickAction(
          id: 'spec-chat-reviewExport-fix-action',
          label: 'Corriger les anomalies',
          tooltip:
              'Appliquer les correctifs prioritaires dans specPatch sur les anomalies détectées',
          icon: Icons.auto_fix_high_rounded,
          onPressed: () => onSendPrompt(
            'Après avoir vérifié les anomalies via run_coherence_audit, applique directement dans specPatch les correctifs non destructifs pour résoudre les erreurs et avertissements prioritaires.',
          ),
        ),
        SpecChatQuickAction(
          id: 'spec-chat-reviewExport-readiness-action',
          label: 'Vérifier prêt UX / QA',
          tooltip:
              'Contrôler les prérequis de complétude avant passage vers les wizards UX, QA et Chiffrage',
          icon: Icons.summarize_outlined,
          onPressed: () => onSendPrompt(
            'Évalue la maturité du dossier de spécification et signale les éventuels prérequis manquants (personas, EXF Must, objets/attributs ou RG critiques) avant de passer aux wizards UX, QA BDD/TDD et Chiffrage.',
          ),
        ),
      ];
  }
}

/// Construit les actions rapides contextuelles pour une étape du wizard UX
/// ([UxForgeStage]).
List<SpecChatQuickAction> buildUxStageQuickActions({
  required SpecForgeProject project,
  required UxForgeStage stage,
  required ValueChanged<String> onSendPrompt,
  VoidCallback? onAnalyzeWithBriefDirect,
}) {
  final briefDirectAction = onAnalyzeWithBriefDirect == null
      ? null
      : buildBriefDirectQuickAction(
          project: project,
          actionId: 'ux-chat-${stage.name}-brief-direct-action',
          stageDescription: 'enrichir l’étape UX « ${stage.title} »',
          onPressed: onAnalyzeWithBriefDirect,
        );
  final base = _buildUxStageBaseQuickActions(
    project: project,
    stage: stage,
    onSendPrompt: onSendPrompt,
  );
  return <SpecChatQuickAction>[
    ...base,
    ?briefDirectAction,
  ];
}

List<SpecChatQuickAction> _buildUxStageBaseQuickActions({
  required SpecForgeProject project,
  required UxForgeStage stage,
  required ValueChanged<String> onSendPrompt,
}) {
  final ux = project.uxSpec;
  switch (stage) {
    case UxForgeStage.userJourneys:
      final hasJourneys = ux.journeys.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'ux-chat-userJourneys-generate-action',
          label: 'Compléter les parcours',
          tooltip:
              'Créer ou compléter les parcours JRN-xxx couvrant personas, capacités fonctionnelles et EXF Must',
          icon: Icons.route_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Analyse les personas, capacités fonctionnelles et exigences Must de la spécification métier pour créer ou compléter les parcours utilisateurs (JRN-xxx) manquants avec leurs étapes et critères de succès.',
          ),
        ),
        if (hasJourneys)
          SpecChatQuickAction(
            id: 'ux-chat-userJourneys-branches-action',
            label: 'Ajouter erreurs & variantes',
            tooltip:
                'Enrichir les étapes avec les cas alternatifs, erreurs RG et raccourcis ergonomiques',
            icon: Icons.alt_route_rounded,
            onPressed: () => onSendPrompt(
              'Enrichis les parcours existants avec les embranchements alternatifs, cas d’erreur métier (RG) et raccourcis ergonomiques manquants (branchCondition et painPointResolved).',
            ),
          ),
        if (hasJourneys)
          SpecChatQuickAction(
            id: 'ux-chat-userJourneys-audit-action',
            label: 'Vérifier doublons & couverture',
            tooltip:
                'Détecter les parcours redondants et vérifier que chaque persona / UC est couvert',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Vérifie la couverture des parcours JRN-xxx : signale les doublons, les personas ou capacités fonctionnelles non couverts, et les étapes sans objectif ou critère de succès mesurable.',
            ),
          ),
      ];

    case UxForgeStage.iaNavigation:
      final hasRoutes = ux.navigation.routes.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'ux-chat-iaNavigation-routes-action',
          label: 'Structurer l’arborescence',
          tooltip:
              'Concevoir les routes standard, modales/sideSheets et la route d’accueil',
          icon: Icons.account_tree_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Propose et complète l’arborescence des routes (route d’accueil, routes standard et sideSheet/dialog) couvrant tous les modules et parcours JRN-xxx.',
          ),
        ),
        if (hasRoutes)
          SpecChatQuickAction(
            id: 'ux-chat-iaNavigation-audit-action',
            label: 'Vérifier droits & doublons',
            tooltip:
                'Contrôler l’unicité des chemins /path, la matrice d’accès personas et les RG permission',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite l’arborescence des routes : vérifie l’unicité des chemins /path, les doublons ou routes orphelines, l’alignement avec allowedPersonaIds et le rattachement des règles d’habilitation (permissionRuleIds).',
            ),
          ),
      ];

    case UxForgeStage.appShell:
      final hasShells = ux.navigation.shells.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'ux-chat-appShell-design-action',
          label: 'Concevoir les cadres applicatifs',
          tooltip:
              'Créer les cadres partagés SuperDesigner (régions SuperScaffold) et rattacher les pages non modales',
          icon: Icons.web_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Conçois le ou les cadres applicatifs partagés (shells compatibles SuperDesigner : régions appBar, sidebarStart, headerSpan, repli responsive, rootShellId) et rattache les routes non modales via routeShellAssignments.',
          ),
        ),
        if (hasShells)
          SpecChatQuickAction(
            id: 'ux-chat-appShell-audit-action',
            label: 'Vérifier compatibilité SuperDesigner',
            tooltip:
                'Contrôler rootShellId, rattachement des pages non modales, exclusion des modales et régions Scaffold',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les cadres applicatifs (shells) pour garantir une compatibilité parfaite avec SuperDesigner : vérifie rootShellId, l’absence de collision d’identifiant avec les routes, le rattachement des routes standard et l’exclusion des routes modales.',
            ),
          ),
      ];

    case UxForgeStage.screenBlueprints:
      final hasScreens = ux.screens.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'ux-chat-screenBlueprints-generate-action',
          label: 'Concevoir écrans manquants',
          tooltip:
              'Générer les schémas d’écrans SCR-xxx pour les routes interactives non couvertes avec liaisons atomiques (hors documents A4)',
          icon: Icons.dashboard_customize_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Génère ou complète les schémas directeurs d’écrans interactifs (SCR-xxx) pour les routes qui n’en ont pas encore (en excluant strictement les routes a4Document et tout document A4 / PDF, qui relèvent de l’étape UX 4 Documents), en appliquant les patterns adaptés (masterDetail, dashboard, form, tableExplorer) et des liaisons atomiques aux attributs métiers.',
          ),
        ),
        if (hasScreens)
          SpecChatQuickAction(
            id: 'ux-chat-screenBlueprints-states-action',
            label: 'Compléter états & confirmations',
            tooltip:
                'Enrichir états vides, skeleton, erreurs, lecture seule et confirmations destructives',
            icon: Icons.tune_rounded,
            onPressed: () => onSendPrompt(
              'Complète sur tous les écrans SCR-xxx les états UX (emptyStateTitle, emptyStateCta, loadingPattern, errorHandling, readOnlyRuleIds) et ajoute les messages de confirmation obligatoires sur chaque action destructive.',
            ),
          ),
        if (hasScreens)
          SpecChatQuickAction(
            id: 'ux-chat-screenBlueprints-audit-action',
            label: 'Auditer liaisons & actions',
            tooltip:
                'Vérifier l’action primary unique par écran, les doublons et la validité des attributs/RG liés',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les écrans SCR-xxx : vérifie la règle d’une seule action primary par écran, les doublons d’écrans ou slots, la validité de tous les businessObjectId/attributeNames contre le modèle métier et le rattachement des règles RG critiques.',
            ),
          ),
      ];

    case UxForgeStage.documentBlueprints:
      final hasDocuments = ux.documents.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'ux-chat-documentBlueprints-generate-action',
          label: 'Concevoir les documents A4',
          tooltip:
              'Identifier et structurer les modèles de documents A4 / PDF (DOC-xxx) liés aux objets métiers et règles RG',
          icon: Icons.description_outlined,
          isPrimary: !hasDocuments,
          onPressed: () => onSendPrompt(
            'À partir des parcours utilisateurs, des objets métiers et des règles RG, conçois les modèles de documents A4 / PDF nécessaires (DOC-001… : devis, factures, bons, attestations ou rapports) avec leur orientation, leurs sections header/body/footer et leurs liaisons d’attributs.',
          ),
        ),
        if (hasDocuments)
          SpecChatQuickAction(
            id: 'ux-chat-documentBlueprints-audit-action',
            label: 'Auditer mentions & champs A4',
            tooltip:
                'Vérifier les liaisons d’attributs, les totaux calculés et les mentions légales RG sur chaque document A4',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les documents DOC-xxx : vérifie la validité des businessObjectId et attributeNames dans chaque section (header, body, footer), ainsi que la couverture des règles RG de calcul et mentions obligatoires.',
            ),
          ),
      ];

    case UxForgeStage.uxReviewExport:
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'ux-chat-uxReviewExport-audit-action',
          label: 'Audit Métier ↔ UX',
          tooltip:
              'Lancer run_ux_coherence_audit pour vérifier la traçabilité complète Métier ↔ UX',
          icon: Icons.verified_user_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Lance run_ux_coherence_audit et réalise un audit complet de traçabilité Métier ↔ UX (personas, EXF Must, objets/attributs, RG, routes, écrans et discipline d’actions).',
          ),
        ),
        SpecChatQuickAction(
          id: 'ux-chat-uxReviewExport-fix-action',
          label: 'Corriger les écarts UX',
          tooltip:
              'Corriger directement dans uxPatch les anomalies et liens cassés détectés par l’audit',
          icon: Icons.auto_fix_high_rounded,
          onPressed: () => onSendPrompt(
            'Appuie-toi sur run_ux_coherence_audit pour corriger directement dans uxPatch les écarts, routes sans écran, attributs invalides ou règles RG non rattachées.',
          ),
        ),
        SpecChatQuickAction(
          id: 'ux-chat-uxReviewExport-handoff-action',
          label: 'Préparer export DESIGN.md',
          tooltip:
              'Vérifier la propreté des zones, slots et tokens thème avant handoff SuperDesigner',
          icon: Icons.rocket_launch_outlined,
          onPressed: () => onSendPrompt(
            'Vérifie que les écrans, zones spatiales, slots et tokens du thème visuel sont complets et prêts pour l’export DESIGN.md et la génération des squelettes dans SuperDesigner.',
          ),
        ),
      ];
  }
}

/// Construit les actions rapides contextuelles pour une étape du wizard QA
/// BDD/Gherkin & TDD ([QaForgeStage]).
List<SpecChatQuickAction> buildQaStageQuickActions({
  required SpecForgeProject project,
  required QaForgeStage stage,
  required ValueChanged<String> onSendPrompt,
  VoidCallback? onAnalyzeWithBriefDirect,
}) {
  final briefDirectAction = onAnalyzeWithBriefDirect == null
      ? null
      : buildBriefDirectQuickAction(
          project: project,
          actionId: 'qa-chat-${stage.name}-brief-direct-action',
          stageDescription: 'enrichir l’étape QA « ${stage.title} »',
          onPressed: onAnalyzeWithBriefDirect,
        );
  final base = _buildQaStageBaseQuickActions(
    project: project,
    stage: stage,
    onSendPrompt: onSendPrompt,
  );
  return <SpecChatQuickAction>[
    ...base,
    ?briefDirectAction,
  ];
}

List<SpecChatQuickAction> _buildQaStageBaseQuickActions({
  required SpecForgeProject project,
  required QaForgeStage stage,
  required ValueChanged<String> onSendPrompt,
}) {
  final qa = project.qaSpec;
  switch (stage) {
    case QaForgeStage.testFixtures:
      final hasFixtures = qa.fixtures.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'qa-chat-testFixtures-generate-action',
          label: 'Couvrir bornes & erreurs RG',
          tooltip:
              'Générer des fixtures nominales, aux bornes JSON Schema, invalides, permissions et cycle de vie',
          icon: Icons.dataset_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Inspecte les objets métiers et règles RG pour compléter les fixtures (FIX-xxx) manquantes sur les 5 catégories (nominal, boundary, invalid, permission, lifecycle) avec des payloads strictement typés.',
          ),
        ),
        if (hasFixtures)
          SpecChatQuickAction(
            id: 'qa-chat-testFixtures-audit-action',
            label: 'Vérifier payloads & doublons',
            tooltip:
                'Contrôler l’alignement des clés/types payloads sur les objets métiers et détecter les doublons',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les fixtures existantes : vérifie que chaque clé et type de payload correspond exactement aux attributs du BusinessObjectSpec ciblé, que chaque cas invalid renseigne expectedErrorHint, et détecte les doublons.',
            ),
          ),
        if (hasFixtures)
          SpecChatQuickAction(
            id: 'qa-chat-testFixtures-lifecycle-action',
            label: 'Compléter cycle de vie',
            tooltip:
                'Ajouter des fixtures couvrant les états clés du cycle de vie et les habilitations par rôle',
            icon: Icons.sync_alt_rounded,
            onPressed: () => onSendPrompt(
              'Complète les fixtures de catégorie lifecycle et permission afin de couvrir tous les états du cycle de vie (initial, intermédiaires, terminaux) et les principaux profils d’habilitation.',
            ),
          ),
      ];

    case QaForgeStage.gherkinFeatures:
      final hasFeatures = qa.features.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'qa-chat-gherkinFeatures-coverage-action',
          label: 'Couvrir EXF Must & RG',
          tooltip:
              'Créer ou compléter les features et scénarios Gherkin pour les EXF Must, UC et RG non couverts',
          icon: Icons.fact_check_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Génère ou complète les fonctionnalités Gherkin (BDD-xxx / SCN-xxx) pour couvrir toutes les exigences Must (EXF-xxx), capacités fonctionnelles et règles de gestion (RG-xxx) non encore testés.',
          ),
        ),
        if (hasFeatures)
          SpecChatQuickAction(
            id: 'qa-chat-gherkinFeatures-outlines-action',
            label: 'Ajouter Scenario Outlines',
            tooltip:
                'Factoriser les règles à seuils et bornes en Plans de Scénario avec tables d’Exemples',
            icon: Icons.table_chart_outlined,
            onPressed: () => onSendPrompt(
              'Transforme ou complète les contrôles à seuils, calculs et bornes en Plans de Scénario (isOutline: true) dotés de tables d’Exemples cohérentes et exhaustives.',
            ),
          ),
        if (hasFeatures)
          SpecChatQuickAction(
            id: 'qa-chat-gherkinFeatures-audit-action',
            label: 'Vérifier syntaxe & doublons',
            tooltip:
                'Contrôler les variables <colonne>, les tags @exf/@rg, les doublons et le vocabulaire canonique',
            icon: Icons.rule_rounded,
            onPressed: () => onSendPrompt(
              'Audite les features Gherkin : vérifie la correspondance stricte entre variables <var> et colonnes Examples, l’absence de mot-clé répété dans step.text, la complétude des tags et liens de traçabilité, ainsi que l’absence de scénarios en doublon.',
            ),
          ),
      ];

    case QaForgeStage.tddSuites:
      final hasSuites = qa.tddSuites.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'qa-chat-tddSuites-generate-action',
          label: 'Couvrir calculs & validations',
          tooltip:
              'Générer des suites TDD ordonnées Red → Green → Refactor pour calculs, validations et contrats',
          icon: Icons.science_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Crée ou complète les suites TDD (TDD-xxx / TC-xxx) en progression Red → Green → Refactor pour couvrir les formules de calcul, validations RG, automates d’état, permissions et contrats JSON Schema.',
          ),
        ),
        if (hasSuites)
          SpecChatQuickAction(
            id: 'qa-chat-tddSuites-audit-action',
            label: 'Vérifier erreurs & doublons',
            tooltip:
                'Contrôler expectedErrorMessage sur chaque rejet, l’atomicité AAA et l’absence de doublons',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les suites TDD existantes : vérifie que chaque cas rejectsWithError/deniesAction précise expectedErrorMessage aligné sur RG-xxx, que chaque cas est atomique (Arrange/Act/Assert), et signale les doublons.',
            ),
          ),
        if (hasSuites)
          SpecChatQuickAction(
            id: 'qa-chat-tddSuites-edges-action',
            label: 'Ajouter cas aux limites',
            tooltip:
                'Ajouter des tests unitaires pour valeurs nulles/zéro, bornes exactes et transitions illégales',
            icon: Icons.exposure_zero_rounded,
            onPressed: () => onSendPrompt(
              'Enrichis les suites TDD avec des cas unitaires atomiques sur les cas dégénérés (vide, zéro, nul), les bornes exactes et les transitions d’état illégales bloquées.',
            ),
          ),
      ];

    case QaForgeStage.qaReviewExport:
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'qa-chat-qaReviewExport-audit-action',
          label: 'Audit couverture 360°',
          tooltip:
              'Lancer run_qa_coherence_audit pour identifier tous les trous de couverture Métier+UX ↔ Tests',
          icon: Icons.verified_rounded,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Lance run_qa_coherence_audit et établis le bilan complet de couverture 360° (EXF Must, UC, RG, Objets métiers, parcours/écrans UX, fixtures, Gherkin et TDD).',
          ),
        ),
        SpecChatQuickAction(
          id: 'qa-chat-qaReviewExport-fix-action',
          label: 'Combler les trous',
          tooltip:
              'Compléter directement dans qaPatch les fixtures, scénarios ou cas TDD manquants',
          icon: Icons.auto_fix_high_rounded,
          onPressed: () => onSendPrompt(
            'Après avoir consulté run_qa_coherence_audit, complète directement dans qaPatch les fixtures, scénarios Gherkin ou cas TDD manquants pour corriger les erreurs et trous de couverture prioritaires.',
          ),
        ),
        SpecChatQuickAction(
          id: 'qa-chat-qaReviewExport-export-action',
          label: 'Vérifier prêt export .feature',
          tooltip:
              'Valider la propreté des fichiers .feature, fixtures JSON et suites TDD avant export',
          icon: Icons.download_done_rounded,
          onPressed: () => onSendPrompt(
            'Vérifie que l’ensemble du dossier QA (langue Gherkin, tables Examples, liens FIX-xxx et progression Red → Green → Refactor) est prêt pour l’export .feature et le prompt TDD.',
          ),
        ),
      ];
  }
}

/// Construit les actions rapides contextuelles pour une étape du wizard FinOps
/// & Chiffrage ([CostForgeStage]).
List<SpecChatQuickAction> buildCostStageQuickActions({
  required SpecForgeProject project,
  required CostForgeStage stage,
  required ValueChanged<String> onSendPrompt,
  VoidCallback? onAnalyzeWithBriefDirect,
}) {
  final briefDirectAction = onAnalyzeWithBriefDirect == null
      ? null
      : buildBriefDirectQuickAction(
          project: project,
          actionId: 'cost-chat-${stage.name}-brief-direct-action',
          stageDescription: 'affiner l’étape Coûts « ${stage.title} »',
          onPressed: onAnalyzeWithBriefDirect,
        );
  final base = _buildCostStageBaseQuickActions(
    project: project,
    stage: stage,
    onSendPrompt: onSendPrompt,
  );
  return <SpecChatQuickAction>[
    ...base,
    ?briefDirectAction,
  ];
}

List<SpecChatQuickAction> _buildCostStageBaseQuickActions({
  required SpecForgeProject project,
  required CostForgeStage stage,
  required ValueChanged<String> onSendPrompt,
}) {
  final cost = project.costSpec;
  switch (stage) {
    case CostForgeStage.rateCardAssumptions:
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'cost-chat-rateCardAssumptions-calibrate-action',
          label: 'Calibrer TJM & ratios',
          tooltip:
              'Ajuster les profils TJM, ratios transverses, abaques PERT et gains IA selon le projet',
          icon: Icons.badge_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Analyse le périmètre du projet et la grille tarifaire d’entreprise (via get_enterprise_rate_card) pour calibrer les profils TJM, les ratios transverses (PM, Archi/DevOps, QA, aléas) et les gains de productivité IA.',
          ),
        ),
        SpecChatQuickAction(
          id: 'cost-chat-rateCardAssumptions-simulate-action',
          label: 'Simuler Interne vs ESN',
          tooltip:
              'Comparer les modes de delivery (Interne, Hybride, Régie, Forfait) et l’impact de l’IA',
          icon: Icons.compare_arrows_rounded,
          onPressed: () => onSendPrompt(
            'Utilise simulate_cost_scenario pour comparer les scénarios de delivery (Interne, Hybride, Régie/ESN, Forfait) ainsi que l’impact avec/sans accélération IA et présente un tableau comparatif synthétique.',
          ),
        ),
        SpecChatQuickAction(
          id: 'cost-chat-rateCardAssumptions-assumptions-action',
          label: 'Clarifier exclusions',
          tooltip:
              'Compléter les hypothèses contractuelles, volumétrie cible et exclusions budgétaires',
          icon: Icons.fact_check_outlined,
          onPressed: () => onSendPrompt(
            'Audite et complète les hypothèses de chiffrage (assumptionsNotes) : périmètre inclus/exclu (reprise de données, conduite du changement, licences), volumétrie utilisateurs cible et niveau de contingence.',
          ),
        ),
      ];

    case CostForgeStage.buildWbs:
      final hasWbs = cost.wbsItems.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'cost-chat-buildWbs-uncovered-action',
          label: 'Chiffrer artefacts manquants',
          tooltip:
              'Identifier et chiffrer en PERT 3 points les modules, objets, écrans UX ou suites QA non couverts',
          icon: Icons.account_tree_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Inspecte les artefacts du projet (via get_cost_overview / run_cost_coherence_audit) et complète le WBS Build avec les lots manquants en PERT 3 points (O/M/P) reliés aux modules, EXF, objets métiers, écrans UX et QA.',
          ),
        ),
        if (hasWbs)
          SpecChatQuickAction(
            id: 'cost-chat-buildWbs-audit-action',
            label: 'Vérifier doublons & PERT',
            tooltip:
                'Détecter les doublons, doubles comptages avec les ratios transverses et écarts PERT aberrants',
            icon: Icons.fact_check_outlined,
            onPressed: () => onSendPrompt(
              'Audite les lots WBS existants : détecte les doublons, les doubles comptages avec les ratios transverses (PM/DevOps/QA), les écarts PERT incohérents et les profils ou priorités MoSCoW mal calibrés.',
            ),
          ),
        if (hasWbs)
          SpecChatQuickAction(
            id: 'cost-chat-buildWbs-mvp-action',
            label: 'Optimiser lot MVP (Must)',
            tooltip:
                'Challenger le découpage MoSCoW pour isoler un lot MVP réaliste et maîtrisé',
            icon: Icons.filter_alt_outlined,
            onPressed: () => onSendPrompt(
              'Challenge la priorisation MoSCoW du WBS Build pour distinguer clairement le lot MVP (Must) des lots V1 (Should) et Cible (Could), et propose des pistes de réduction de charge sans sacrifier la valeur métier.',
            ),
          ),
      ];

    case CostForgeStage.runOpex:
      final hasRun = cost.runItems.isNotEmpty;
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'cost-chat-runOpex-complete-action',
          label: 'Compléter Cloud & TMA',
          tooltip:
              'Dimensionner les postes OPEX pertinents (Cloud, BDD, APIs tierces, LLM, SaaS, TMA, Sécurité)',
          icon: Icons.cloud_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Complète le chiffrage Run OPEX pour couvrir les catégories pertinentes du projet (Cloud prod/hors-prod, BDD/stockage, APIs tierces, tokens LLM si applicable, licences SaaS, MCO/TMA et sécurité/sauvegardes) avec unités d’œuvre claires.',
          ),
        ),
        if (hasRun)
          SpecChatQuickAction(
            id: 'cost-chat-runOpex-audit-action',
            label: 'Vérifier coûts cachés & doublons',
            tooltip:
                'Détecter doublons, oublis fréquents (staging, sauvegardes, observabilité) et croissance 3-5 ans',
            icon: Icons.trending_up_rounded,
            onPressed: () => onSendPrompt(
              'Audite les postes Run OPEX : détecte les doublons, les coûts cachés oubliés (environnements dev/staging, sauvegardes/PRA, observabilité, astreinte/TMA, APIs externes) et la vraisemblance des taux de croissance annuels (annualGrowthPct) sur 3 à 5 ans.',
            ),
          ),
        if (hasRun)
          SpecChatQuickAction(
            id: 'cost-chat-runOpex-optimize-action',
            label: 'Optimiser la facture Run',
            tooltip:
                'Proposer des leviers FinOps pour réduire les coûts récurrents mensuels',
            icon: Icons.savings_outlined,
            onPressed: () => onSendPrompt(
              'Analyse les postes Run les plus coûteux et propose des leviers FinOps concrets (serverless, extinction hors-prod, mutualisation, mise en cache, optimisation tokens) pour réduire l’OPEX annuel.',
            ),
          ),
      ];

    case CostForgeStage.tcoReviewExport:
      return <SpecChatQuickAction>[
        SpecChatQuickAction(
          id: 'cost-chat-tcoReviewExport-audit-action',
          label: 'Audit FinOps & TCO 360°',
          tooltip:
              'Lancer run_cost_coherence_audit pour vérifier Build, Run, Risques et trajectoire TCO',
          icon: Icons.analytics_outlined,
          isPrimary: true,
          onPressed: () => onSendPrompt(
            'Lance run_cost_coherence_audit et réalise un audit financier complet : couverture des exigences Must/objets/UX, cohérence des profils et PERT, ratio Run/Build et trajectoire TCO 1/3/5 ans.',
          ),
        ),
        SpecChatQuickAction(
          id: 'cost-chat-tcoReviewExport-risks-action',
          label: 'Quantifier risques & hotspots',
          tooltip:
              'Convertir les hotspots Event Storming et risques techniques en provisions EMV',
          icon: Icons.warning_amber_rounded,
          onPressed: () => onSendPrompt(
            'Identifie les risques budgétaires, techniques et fournisseurs (notamment depuis les hotspots Event Storming ouverts et les ENF critiques), valorise-les en EMV (probabilité × impact) dans riskItems avec un plan d’atténuation concret.',
          ),
        ),
        SpecChatQuickAction(
          id: 'cost-chat-tcoReviewExport-comex-action',
          label: 'Scénarios d’arbitrage COMEX',
          tooltip:
              'Produire des scénarios comparatifs chiffrés (MVP vs Cible, Classique vs IA) prêts pour COMEX',
          icon: Icons.summarize_outlined,
          onPressed: () => onSendPrompt(
            'Utilise simulate_cost_scenario pour produire une synthèse exécutive COMEX comparant les options d’arbitrage clés (MVP vs Cible complète, Classique vs IA, sensibilité croissance Run) avec recommandations.',
          ),
        ),
      ];
  }
}

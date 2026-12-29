/// Vue « Ateliers en détail » de l'onglet « Workflows » de `SpecForge`
/// recensant l'ensemble des wizards (avec toutes leurs étapes) et des ateliers
/// spécialisés, ordonnés selon les bonnes pratiques d'une Digital Factory
/// ([WorkshopCategory], [AugmentedWorkshopStep], [AugmentedWorkshopSpec],
/// [DigitalFactoryPhaseSpec], [SpecForgeAugmentedWorkshopsView]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_solution_nodes.dart';

/// Nature de l'atelier augmenté présenté dans la Digital Factory.
enum WorkshopCategory {
  /// Parcours structuré en plusieurs étapes séquentielles avec stepper et agent dédié par étape.
  multiStepWizard(
    id: 'wizard',
    label: 'Wizard multi-étapes',
    icon: Icons.linear_scale_rounded,
  ),

  /// Atelier ciblé outillé par un agent spécialisé ou un moteur déterministe.
  focusedWorkshop(
    id: 'workshop',
    label: 'Atelier spécialisé',
    icon: Icons.auto_fix_high_outlined,
  );

  const WorkshopCategory({
    required this.id,
    required this.label,
    required this.icon,
  });

  /// Identifiant stable de la catégorie.
  final String id;

  /// Libellé affiché dans les filtres et badges.
  final String label;

  /// Icône associée.
  final IconData icon;
}

/// Étape individuelle au sein d'un wizard multi-étapes.
@immutable
class AugmentedWorkshopStep {
  /// Crée une étape de wizard augmenté.
  const AugmentedWorkshopStep({
    required this.stepNumber,
    required this.title,
    required this.agentRole,
    required this.digitalFactoryUtility,
    this.isOptional = false,
  });

  /// Numéro d'ordre dans le wizard (`1..N`).
  final int stepNumber;

  /// Libellé de l'étape.
  final String title;

  /// Rôle de l'agent IA spécialisé qui co-anime cette étape.
  final String agentRole;

  /// Utilité concrète de l'étape dans une Digital Factory.
  final String digitalFactoryUtility;

  /// Indique si l'étape est activable/désactivable selon la typologie du projet.
  final bool isOptional;
}

/// Description complète d'un wizard ou d'un atelier spécialisé de SpecForge.
@immutable
class AugmentedWorkshopSpec {
  /// Crée un atelier augmenté.
  const AugmentedWorkshopSpec({
    required this.id,
    required this.title,
    required this.category,
    required this.personas,
    required this.digitalFactoryPurpose,
    required this.keyDeliverables,
    required this.icon,
    this.steps = const <AugmentedWorkshopStep>[],
    this.action,
  });

  /// Identifiant unique et stable.
  final String id;

  /// Nom du wizard ou de l'atelier.
  final String title;

  /// Catégorie (`Wizard multi-étapes` ou `Atelier spécialisé`).
  final WorkshopCategory category;

  /// Personas impliqués dans l'animation de l'atelier.
  final List<SolutionPersonaLane> personas;

  /// Utilité principale dans une Digital Factory (pourquoi cet atelier remplace
  /// les réunions ad hoc / Word / Miro / Excel).
  final String digitalFactoryPurpose;

  /// Livrables structurés produits en sortie (persistés sous Git).
  final List<String> keyDeliverables;

  /// Icône représentative.
  final IconData icon;

  /// Liste ordonnée des étapes si [category] est [WorkshopCategory.multiStepWizard].
  final List<AugmentedWorkshopStep> steps;

  /// Raccourci optionnel vers l'écran correspondant dans `SpecForge`.
  final SolutionQuickAction? action;
}

/// Phase ordonnée de bonnes pratiques dans une Digital Factory.
@immutable
class DigitalFactoryPhaseSpec {
  /// Crée une phase de la Digital Factory.
  const DigitalFactoryPhaseSpec({
    required this.id,
    required this.orderLabel,
    required this.title,
    required this.bestPracticeRationale,
    required this.exitGate,
    required this.icon,
    required this.workshops,
  });

  /// Identifiant stable de la phase.
  final String id;

  /// Numéro d'ordre (`01`..`08`).
  final String orderLabel;

  /// Titre de la phase.
  final String title;

  /// Explication de pourquoi cette phase se place à cet endroit selon les bonnes pratiques.
  final String bestPracticeRationale;

  /// Critère de sortie / jalon de maturité avant de passer à la phase suivante.
  final String exitGate;

  /// Icône de la phase.
  final IconData icon;

  /// Ateliers et wizards composant cette phase dans l'ordre d'exécution.
  final List<AugmentedWorkshopSpec> workshops;
}

/// Vue Flutter des ateliers détaillés de l'onglet « Workflows » présentant les 8 phases de
/// bonnes pratiques d'une Digital Factory et l'ensemble des wizards et ateliers
/// de `SpecForge`.
class SpecForgeAugmentedWorkshopsView extends StatefulWidget {
  /// Crée la vue des ateliers détaillés.
  const SpecForgeAugmentedWorkshopsView({
    this.onOpenDestination,
    super.key,
  });

  /// Callback optionnel déclenché lorsqu'un raccourci d'action est cliqué.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  /// Référentiel ordonné des 8 phases (bonnes pratiques Digital Factory),
  /// regroupant tous les wizards, étapes de wizards et ateliers spécialisés.
  static const List<DigitalFactoryPhaseSpec> phases = <DigitalFactoryPhaseSpec>[
    // -------------------------------------------------------------------------
    // PHASE 01 — FONDATIONS & RÉFÉRENTIELS D'ENTREPRISE
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'foundations',
      orderLabel: '01',
      title: 'Fondations & Référentiels d’Entreprise',
      bestPracticeRationale:
          'Dans une Digital Factory mature, on ne lance jamais un projet sur une feuille blanche : on ancre d’abord le vocabulaire commun, les conventions techniques, les abaques financiers et, en cas d’existant, la vérité extraite du code source.',
      exitGate:
          'Vocabulaire canonique partagé, conventions de nommage actives et périmètre legacy sourcé.',
      icon: Icons.foundation_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'enterprise_repositories',
          title: 'Référentiels d’entreprise — Glossaire, conventions et tarifs',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Fournit un socle transverse réutilisé par toutes les équipes produit et squads : les termes métiers officiels, les règles techniques de nommage (Id, Ref, dates, booléens) et la grille TJM / abaques PERT sont injectés automatiquement dans chaque prompt IA.',
          keyDeliverables: <String>[
            'Glossaire terminologique d’entreprise partagé',
            'Dictionnaire technique & préférences de modélisation',
            'Grille tarifaire TJM & abaques T-shirt (j/h)',
          ],
          icon: Icons.language_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specCompanyGlossary,
            icon: Icons.language_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'reverse_spec_audit',
          title: 'Importer le métier existant — Reverse spec',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.product,
          ],
          digitalFactoryPurpose:
              'Évite de réinventer ou de casser l’existant sur les projets Brownfield : prépare un audit métier en lecture seule par sous-agents spécialisés, distinguant strictement les faits sourcés (fichier + symbole + ligne) des hypothèses inférées.',
          keyDeliverables: <String>[
            'Cartographie des Bounded Contexts & capacités réelles',
            'Règles métier macro/micro (Quand / Si / Alors) sourcées',
            'Export JSON structuré réinjectable en Spec & Design',
          ],
          icon: Icons.manage_search_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specReverseSpec,
            icon: Icons.manage_search_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'reverse_backend_api',
          title: 'Importer une API existante — Reverse API Backend',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.engineer,
          ],
          digitalFactoryPurpose:
              'Évite de ressaisir un backend déjà en service : un audit technique du code produit des contrats JSON, contrôlés puis importés dans un domaine applicatif existant ou nouveau.',
          keyDeliverables: <String>[
            'Modèles, Value Objects, mappings sortants, cas d’usage et points d’entrée pré-remplis',
            'Import par fichiers JSON ou par votre agent IA via le serveur MCP',
          ],
          icon: Icons.settings_backup_restore_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.designReverseBackend,
            icon: Icons.settings_backup_restore_rounded,
            primary: true,
          ),
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 02 — DÉCOUVERTE PRODUIT & WIZARD DE SPÉCIFICATION
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'discovery_spec',
      orderLabel: '02',
      title: 'Découverte Produit & Spécification Fonctionnelle',
      bestPracticeRationale:
          'Bonne pratique n° 1 de la spécification exécutable : cadrer le « Pourquoi » et les Non-objectifs, figer le langage omniprésent, explorer les flux par Event Storming, modéliser les objets métiers avant d’écrire les règles détaillées sur des exemples concrets.',
      exitGate:
          'Features (FEAT) cadrées, objets métiers validés par JSON Schema et règles RG-xxx auditées sans zone grise.',
      icon: Icons.auto_awesome_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'portfolio_slicing',
          title: 'Brief et découpage — Initiatives & Features (FEAT)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Transforme une idée ou un cahier des charges volumineux (Word, Excel, PDF) en un portefeuille structuré d’Initiatives et de Features autonomes, permettant de lancer des ateliers parallèles par lot.',
          keyDeliverables: <String>[
            'Arborescence Initiatives → Features (FEAT)',
            'Partages : objets métiers communs à plusieurs features',
            'Documentation consolidée par FEAT et par jalon',
          ],
          icon: Icons.account_tree_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specInitiatives,
            icon: Icons.account_tree_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'spec_forge_wizard',
          title: 'Besoin métier — Wizard de spécification (9 étapes)',
          category: WorkshopCategory.multiStepWizard,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Remplace les ateliers Miro/Word éclatés par un parcours guidé en 9 étapes où chaque phase dispose de son propre facilitateur IA, produisant un référentiel exécutable sans aucune ressaisie.',
          keyDeliverables: <String>[
            'Vision, Personas & Non-objectifs + Exigences MoSCoW',
            'Frise Event Storming & matrice d’impact SI',
            'Objets métiers JSON Schema + Example Mapping + Règles RG-xxx',
          ],
          icon: Icons.auto_awesome_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specWizard,
            icon: Icons.auto_awesome_rounded,
            primary: true,
          ),
          steps: <AugmentedWorkshopStep>[
            AugmentedWorkshopStep(
              stepNumber: 1,
              title: 'Cadrage & Acteurs',
              agentRole: 'Product Strategist',
              digitalFactoryUtility:
                  'Clarifie la proposition de valeur, les personas, les contraintes et surtout les Non-objectifs pour empêcher l’IA de sur-spécifier.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 2,
              title: 'Lexique métier',
              agentRole: 'Ubiquitous Language Expert',
              digitalFactoryUtility:
                  'Aligne Produit, Métier et IT sur les termes, sigles et synonymes interdits dans un référentiel partagé inter-features.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 3,
              title: 'Cahier d’exigence',
              agentRole: 'Business Analyst',
              digitalFactoryUtility:
                  'Structure les modules, capacités fonctionnelles et exigences non fonctionnelles priorisées en MoSCoW (Must / Should / Could / Won’t).',
            ),
            AugmentedWorkshopStep(
              stepNumber: 4,
              title: 'Event Storming',
              agentRole: 'Event Storming Facilitator',
              isOptional: true,
              digitalFactoryUtility:
                  'Modélise la chronologie métier en atelier visuel plein écran (Événements, Commandes, Acteurs, Agrégats, Politiques, Read Models, Hotspots).',
            ),
            AugmentedWorkshopStep(
              stepNumber: 5,
              title: 'Recherche d’impact',
              agentRole: 'Impact Architect',
              isOptional: true,
              digitalFactoryUtility:
                  'Détecte les domaines, applicatifs, capacités et objets déjà existants dans le SI pour favoriser la réutilisation et éviter les doublons.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 6,
              title: 'Objets métiers',
              agentRole: 'Domain Modeler',
              digitalFactoryUtility:
                  'Formalise chaque entité en JSON Schema Draft 2020-12 (attributs typés, bornes, relations, cycle de vie) avec validateur Seed temps réel.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 7,
              title: 'Example Mapping',
              agentRole: 'Example Mapper',
              isOptional: true,
              digitalFactoryUtility:
                  'Confronte les règles aux cas concrets via le format 4 couleurs (Stories, Règles, Exemples, Questions ouvertes) avant d’écrire la moindre ligne de code.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 8,
              title: 'Règles de gestion',
              agentRole: 'Rule Architect',
              digitalFactoryUtility:
                  'Rédige et relie les règles RG-xxx (validations, calculs, transitions d’état, habilitations) aux attributs exacts des objets métiers.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 9,
              title: 'Revue, Cohérence & Export',
              agentRole: 'Consistency Auditor',
              digitalFactoryUtility:
                  'Exécute les contrôles inter-étapes (orphelins, termes manquants, cohérence) et produit le dossier Markdown / HTML5 / JSON.',
            ),
          ],
        ),
        AugmentedWorkshopSpec(
          id: 'collab_party_elicitation',
          title: 'Party Mode & Élicitation avancée (dans presque tous les ateliers)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
            SolutionPersonaLane.engineer,
          ],
          digitalFactoryPurpose:
              'Confronte un livrable à plusieurs points de vue avant sa validation : table ronde de personas IA avec synthèse d’un facilitateur, ou challenge ciblé par lentilles critiques (Red Team, Pre-Mortem, cas limites, sécurité…). Ces modes se lancent depuis le chat de l’atelier.',
          keyDeliverables: <String>[
            'Synthèse des échanges et constats classés par gravité',
            'Actions priorisées à transmettre à l’agent de l’atelier',
          ],
          icon: Icons.groups_outlined,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specWizard,
            icon: Icons.groups_outlined,
            primary: true,
          ),
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 03 — EXPÉRIENCE UTILISATEUR & MAQUETTAGE INTERACTIF
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'ux_mockups',
      orderLabel: '03',
      title: 'Expérience Utilisateur & Maquettage Haute Fidélité',
      bestPracticeRationale:
          'Une Digital Factory valide les parcours et l’ergonomie avec les utilisateurs finaux dès que les objets métiers sont stables, en branchant directement les maquettes sur les vrais schémas de données pour éviter tout « effet tunnel ».',
      exitGate:
          'Parcours, navigation, écrans 4 états, éditions A4 et maquettes interactives validés face aux règles RG-xxx.',
      icon: Icons.design_services_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'ux_forge_wizard',
          title: 'Parcours et écrans — Wizard UX (6 étapes)',
          category: WorkshopCategory.multiStepWizard,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Relie systématiquement chaque écran, bouton et document imprimable aux objets métiers et règles RG-xxx définis en Phase 02, garantissant zéro écran déconnecté du métier.',
          keyDeliverables: <String>[
            'Parcours utilisateurs, arborescence de routes & matrice RBAC',
            'Cadre applicatif, schémas d’écrans (4 états) & modèles A4/PDF',
            'Charte DESIGN.md & audit de traçabilité Métier ↔ UX',
          ],
          icon: Icons.design_services_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specUxWizard,
            icon: Icons.design_services_rounded,
            primary: true,
          ),
          steps: <AugmentedWorkshopStep>[
            AugmentedWorkshopStep(
              stepNumber: 1,
              title: 'Parcours utilisateurs & Flows',
              agentRole: 'User Journey Architect',
              digitalFactoryUtility:
                  'Cartographie les parcours bout-en-bout par persona avec embranchements, points de friction et critères de succès.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 2,
              title: 'Architecture & Navigation',
              agentRole: 'Information Architect',
              digitalFactoryUtility:
                  'Définit l’arborescence des routes typées, la hiérarchie de navigation et la matrice d’accès par rôle.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 3,
              title: 'Cadre applicatif',
              agentRole: 'Architecte Cadre applicatif',
              digitalFactoryUtility:
                  'Standardise la coquille applicative partagée (régions de navigation, barre d’application, panneaux latéraux et rattachement des pages).',
            ),
            AugmentedWorkshopStep(
              stepNumber: 4,
              title: 'Écrans, Zones & Interactions',
              agentRole: 'Interaction & Screen Designer',
              digitalFactoryUtility:
                  'Structure chaque écran (zones spatiales, liaisons aux champs métiers, actions déclenchant des RG-xxx et états loading/empty/error/data).',
            ),
            AugmentedWorkshopStep(
              stepNumber: 5,
              title: 'Documents & Éditions A4',
              agentRole: 'Document & Print Designer',
              digitalFactoryUtility:
                  'Spécifie les documents imprimables ou PDF (devis, factures, attestations, bordereaux) avec tableaux liés et mentions légales RG.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 6,
              title: 'Audit UX & Export',
              agentRole: 'UX Auditor & Handoff Lead',
              digitalFactoryUtility:
                  'Contrôle la couverture complète des exigences par les écrans et génère la charte `DESIGN.md` et les squelettes d’écrans.',
            ),
          ],
        ),
        AugmentedWorkshopSpec(
          id: 'product_interactive_mockups_workshop',
          title: 'Application no code — Maquettes interactives haute fidélité',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[SolutionPersonaLane.product],
          digitalFactoryPurpose:
              'Permet au Persona Product d’assembler et d’ajuster des maquettes interactives très poussées (tableaux, formulaires, fiches, onglets) strictement conformes aux objets métiers découverts, pour recueillir le feedback utilisateur avant tout coût de Build.',
          keyDeliverables: <String>[
            'Maquettes interactives branchées sur les JSON Schemas découverts',
            'Dossier de specs par écran & repositories de données réalistes',
          ],
          icon: Icons.dashboard_customize_outlined,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.buildFrontNoCode,
            icon: Icons.dashboard_customize_outlined,
            primary: true,
          ),
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 04 — QUALITÉ SHIFT-LEFT (BDD / GHERKIN & TDD)
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'quality_shift_left',
      orderLabel: '04',
      title: 'Qualité Shift-Left (BDD / Gherkin & TDD)',
      bestPracticeRationale:
          'En ingénierie logicielle et agentique, les critères d’acceptation et tests aux bornes doivent être formalisés avant la phase de Build — sans quoi l’IA produit des tests complaisants calqués sur ses propres bugs.',
      exitGate:
          'Jeux d’essais aux bornes, fichiers `.feature` et matrices TDD validés avec couverture 360° RG-xxx.',
      icon: Icons.science_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'qa_forge_wizard',
          title: 'Scénarios de test — Wizard BDD / Gherkin & TDD (4 étapes)',
          category: WorkshopCategory.multiStepWizard,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.engineer,
            SolutionPersonaLane.product,
          ],
          digitalFactoryPurpose:
              'Unifie Product, QA et Dev autour d’un langage de test exécutable dès l’amont, transformant chaque règle RG-xxx et chaque contrainte de schéma en preuve automatisable.',
          keyDeliverables: <String>[
            'Fixtures déterministes (nominal, bornes, erreurs)',
            'Fichiers `.feature` Gherkin officiels (FR ou EN)',
            'Suites TDD & matrice de couverture 360° Métier+UX ↔ Tests',
            'Résultats de tests importés (rapport JUnit XML)',
          ],
          icon: Icons.science_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specQaWizard,
            icon: Icons.science_rounded,
            primary: true,
          ),
          steps: <AugmentedWorkshopStep>[
            AugmentedWorkshopStep(
              stepNumber: 1,
              title: 'Jeux de données & Cas aux limites',
              agentRole: 'Test Strategist & Fixture Designer',
              digitalFactoryUtility:
                  'Génère des jeux d’essais réalistes couvrant les valeurs nominales, les bornes min/max JSON Schema et les cas d’erreur RG.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 2,
              title: 'Features Gherkin BDD (.feature)',
              agentRole: 'BDD & Gherkin Architect',
              digitalFactoryUtility:
                  'Rédige les scénarios Given/When/Then (Étant donné/Quand/Alors) et Plans de Scénario paramétrés prêts pour l’automatisation E2E.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 3,
              title: 'Suites TDD Unitaires & Contrats',
              agentRole: 'TDD & Contract Engineer',
              digitalFactoryUtility:
                  'Découpe les cas atomiques Arrange / Act / Assert en progression Red → Green → Refactor pour guider directement les agents de code.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 4,
              title: 'Couverture 360° & Export BDD/TDD',
              agentRole: 'QA Coverage Auditor & Export Lead',
              digitalFactoryUtility:
                  'Audite les règles ou écrans sans test associé et exporte les `.feature`, fixtures et prompts TDD, puis reporte les résultats d’un rapport JUnit XML.',
            ),
          ],
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 05 — REVUE GO / NO-GO, FINOPS & DÉCOUPAGE USER STORIES
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'audit_finops',
      orderLabel: '05',
      title: 'Gouvernance Go / No-Go, Chiffrage FinOps & User Stories',
      bestPracticeRationale:
          'Avant d’engager les architectes et les squads en Build, le comité produit/DSI statue sur un score de maturité objectif (/100), arbitre les lots via un chiffrage PERT/TCO transparent et découpe chaque Feature validée en User Stories verticales SPIDR / INVEST à 100 % de couverture.',
      exitGate:
          'Verdict Go prononcé sur l’Audit 360°, budget CAPEX / OPEX approuvé et lot de User Stories INVEST tracées prêt dans le backlog.',
      icon: Icons.analytics_outlined,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'remaining_work_moderation',
          title: 'Reste à faire & Modération',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Garde l’humain aux commandes : les éléments ajoutés ou modifiés par l’IA ou par un import sont signalés pour relecture, et une page unique réunit ce qui reste à trancher ou à compléter avant l’audit.',
          keyDeliverables: <String>[
            'Éléments signalés selon leur provenance (IA, Reverse Spec, Reverse Design)',
            'Liste des décisions, compléments et remarques du projet',
          ],
          icon: Icons.checklist_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specRemainingWork,
            icon: Icons.checklist_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'si_impact_review',
          title: 'Impact sur le SI',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.product,
          ],
          digitalFactoryPurpose:
              'Consolide les impacts relevés dans chaque Feature pour arbitrer, à l’échelle du projet, les effets sur les applications, les domaines et les objets existants.',
          keyDeliverables: <String>[
            'Impacts regroupés par actif du SI, validés ou écartés',
            'Similitudes d’architecture et risques identifiés',
          ],
          icon: Icons.radar_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specSiImpact,
            icon: Icons.radar_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'project_audit_360',
          title: 'Cohérence et décision — Audit 360° (Go / No-Go)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Exécute un audit déterministe complet (complétude Spec, cohérence UX/QA, doublons d’objets inter-features, dérive avec Design) et calcule un score de maturité /100 avant arbitrage.',
          keyDeliverables: <String>[
            'Score de maturité /100 & liste priorisée d’anomalies',
            'Décision formelle Go / Go sous conditions / No-Go exportable',
          ],
          icon: Icons.fact_check_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specProjectAudit,
            icon: Icons.fact_check_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'cost_forge_wizard',
          title: 'Estimation des coûts — Wizard PERT & TCO (4 étapes)',
          category: WorkshopCategory.multiStepWizard,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Remplace les classeurs Excel fragiles par un chiffrage traçable reliant chaque poste WBS aux features, avec méthode PERT 3 points, simulateur de gain IA réaliste et projection Run/TCO sur 1, 3 et 5 ans.',
          keyDeliverables: <String>[
            'WBS Build (CAPEX) en j/h PERT par lot MoSCoW',
            'Budget Run/Cloud/LLM (OPEX) & TCO consolidé 1/3/5 ans',
            'Exports CSV & Markdown pour comité d’investissement',
          ],
          icon: Icons.calculate_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specCostWizard,
            icon: Icons.calculate_rounded,
            primary: true,
          ),
          steps: <AugmentedWorkshopStep>[
            AugmentedWorkshopStep(
              stepNumber: 1,
              title: 'Équipe, TJM & Hypothèses',
              agentRole: 'FinOps & Delivery Strategist',
              digitalFactoryUtility:
                  'Sélectionne la grille TJM d’entreprise, le mode de delivery, les ratios transverses (chefferie, QA, archi) et le taux d’accélération IA.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 2,
              title: 'Chiffrage Build (CAPEX / WBS)',
              agentRole: 'WBS & PERT Cost Estimator',
              digitalFactoryUtility:
                  'Estime chaque composant et atelier par PERT 3 points (optimiste / probable / pessimiste) avec ventilation par lot MoSCoW.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 3,
              title: 'Coûts Run, Cloud & Licences (OPEX)',
              agentRole: 'Cloud & FinOps Architect',
              digitalFactoryUtility:
                  'Modélise les coûts récurrents d’hébergement, bases de données, tokens LLM/APIs, licences SaaS et TMA/MCO.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 4,
              title: 'Synthèse TCO, Risques & Export',
              agentRole: 'Executive TCO & Risk Auditor',
              digitalFactoryUtility:
                  'Calcule les provisions pour risques, vérifie la cohérence financière et produit le dossier exécutif TCO à 1, 3 et 5 ans.',
            ),
          ],
        ),
        AugmentedWorkshopSpec(
          id: 'user_story_wizard',
          title: 'User stories — Wizard SPIDR / INVEST (5 étapes)',
          category: WorkshopCategory.multiStepWizard,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.engineer,
          ],
          digitalFactoryPurpose:
              'Transforme une Feature validée (Spec, UX et Gherkin BDD) en un lot traçable de User Stories verticales prêtes pour le backlog, avec pré-découpage déterministe, affinage IA, détection d’orphelins à 100 % et réconciliation 1-pour-1 sans doublon.',
          keyDeliverables: <String>[
            'User Stories canoniques (En tant que / Je veux / Afin de) & critères Gherkin vérifiables',
            'Rapport INVEST, détection des cycles et couverture 100 % des EXF, RG, SCR & SCN',
            'Création ou mise à jour tracée dans le backlog (avec atelier Three Amigos intégré)',
          ],
          icon: Icons.playlist_add_check_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specUserStoryWizard,
            icon: Icons.playlist_add_check_rounded,
            primary: true,
          ),
          steps: <AugmentedWorkshopStep>[
            AugmentedWorkshopStep(
              stepNumber: 1,
              title: 'Feature & Maturité',
              agentRole: 'Readiness & Backlog Auditor',
              digitalFactoryUtility:
                  'Contrôle la maturité des 3 piliers (Spec, UX, Gherkin BDD) et identifie les User Stories déjà rattachées à la Feature dans le backlog.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 2,
              title: 'Stratégie de slicing',
              agentRole: 'Agile Slicing Strategist (SPIDR)',
              digitalFactoryUtility:
                  'Configure le mode de découpage (SPIDR Vertical, par Feature BDD ou par Écran UX), la granularité cible (j/h), les priorités MoSCoW et l’extraction d’un Enabler technique.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 3,
              title: 'Atelier User Stories',
              agentRole: 'User Story Slicer & Three Amigos Facilitator',
              digitalFactoryUtility:
                  'Pré-découpe de façon déterministe puis affine en direct avec l’Assistant IA (scinder, fusionner, réordonner, aperçu Markdown / édition structurée et atelier Three Amigos par story).',
            ),
            AugmentedWorkshopStep(
              stepNumber: 4,
              title: 'Couverture & INVEST',
              agentRole: 'INVEST & Coverage Gatekeeper',
              digitalFactoryUtility:
                  'Calcule le score INVEST par story, bloque les cycles de dépendances et permet de rattacher ou transformer chaque artefact orphelin (EXF, RG, SCR, SCN) pour atteindre 100 %.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 5,
              title: 'Création Backlog',
              agentRole: 'Backlog Delivery Reconciler',
              digitalFactoryUtility:
                  'Rapproche 1-pour-1 chaque brouillon avec les tickets existants (création ou mise à jour REQ-xxx explicite, ou backlog dédié) et persiste les liens inter-stories (`isBlockedBy`).',
            ),
          ],
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 06 — URBANISATION SI & ARCHITECTURE D'ENTREPRISE
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'urbanisation_architecture',
      orderLabel: '06',
      title: 'Urbanisation SI & Architecture d’Entreprise',
      bestPracticeRationale:
          'Une Digital Factory protège le SI contre les silos et la dérive : on promeut sans écraser les objets validés vers le catalogue des domaines, puis on aligne Capacités métier, Bounded Contexts DDD, Relations et Modèle C4.',
      exitGate:
          'Objets promus vers les domaines, Context Map & C4 audités, ADR Acceptés et zéro synonyme toxique.',
      icon: Icons.account_tree_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'promote_merge_workshop',
          title: 'Promotion vers Design & Merge 3-voies (Lots N+1)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.product,
          ],
          digitalFactoryPurpose:
              'Assure la continuité entre Spec et Design : affecte les objets métiers aux domaines/services cibles, détecte les conflits et fusionne les évolutions N+1 via un Merge 3-voies (+ / ~ / -) sans perte.',
          keyDeliverables: <String>[
            'Affectation domaines & services propriétaires',
            'Résolution des conflits & baseline de synchronisation',
          ],
          icon: Icons.merge_type_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.specPromoteToDesign,
            icon: Icons.rocket_launch_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'context_map_wizard',
          title: 'Urbanisation — Context Map, Capability Map & C4 (5 étapes)',
          category: WorkshopCategory.multiStepWizard,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.product,
          ],
          digitalFactoryPurpose:
              'Enchaîne dans un continuum unique les 5 vues complémentaires de l’urbanisation SI — synchronisées avec les données réelles du workspace plutôt que figées dans un outil de dessin.',
          keyDeliverables: <String>[
            'Capability Map L1/L2 & Value Streams',
            'Bounded Contexts, Context Map DDD interactive & Modèle C4 (L1/L2)',
            'Audit de cohérence urbanisme & export Markdown / Mermaid',
          ],
          icon: Icons.account_tree_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.designContextMap,
            icon: Icons.account_tree_rounded,
            primary: true,
          ),
          steps: <AugmentedWorkshopStep>[
            AugmentedWorkshopStep(
              stepNumber: 1,
              title: 'Capability Map',
              agentRole: 'Business Architect',
              digitalFactoryUtility:
                  'Structuration des capacités L1/L2, fonctions, produits, chaînes de valeur et classification stratégique Core / Supporting / Generic.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 2,
              title: 'Bounded Contexts',
              agentRole: 'DDD Strategist',
              digitalFactoryUtility:
                  'Définit les frontières sémantiques, les Owner Teams, les APIs exposées et les événements publiés.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 3,
              title: 'Context Map DDD',
              agentRole: 'Context Mapper',
              digitalFactoryUtility:
                  'Cartographie les relations stratégiques (OHS/PL, ACL, Customer/Supplier, Shared Kernel, Conformist) et les dépendances critiques.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 4,
              title: 'Applicatifs',
              agentRole: 'Urbaniste SI',
              digitalFactoryUtility:
                  'Rattache les Fronts, BFF, microservices, outils OSS et systèmes externes aux Bounded Contexts.',
            ),
            AugmentedWorkshopStep(
              stepNumber: 5,
              title: 'Modèle C4 (L1 & L2)',
              agentRole: 'C4 Architect',
              digitalFactoryUtility:
                  'Génère et ajuste les diagrammes C4 System Context (L1) et Container Diagram (L2) en cohérence directe avec le SI.',
            ),
          ],
        ),
        AugmentedWorkshopSpec(
          id: 'adr_governance_plan',
          title: 'Plan interactif, Contrôle du vocabulaire & Décisions d’architecture (ADR)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[SolutionPersonaLane.architect],
          digitalFactoryPurpose:
              'Complète l’urbanisation par trois garde-fous opérationnels : exploration visuelle en poupées russes, blocage déterministe des synonymes toxiques et ADR au format MADR directement injectés dans les prompts Build.',
          keyDeliverables: <String>[
            'Vue Plan zoomable Domaines → BC → Apps → Agrégats',
            'Règles anti-synonymes toxiques & exceptions par Bounded Context',
            'ADR MADR exécutables (Proposé / Accepté / Superseded)',
          ],
          icon: Icons.gavel_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.designAdr,
            icon: Icons.gavel_rounded,
            primary: true,
          ),
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 07 — DESIGN TECHNIQUE DÉTAILLÉ, CONTRATS & OPENSPEC
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'detailed_design',
      orderLabel: '07',
      title: 'Design Technique Détaillé, Contrats & OpenSpec',
      bestPracticeRationale:
          'Avant d’écrire du code, on fige les contrats d’architecture hexagonale (Domain pur, Value Objects, Use Cases, Sagas, APIs et UI) pour qu’un agent IA ou un développeur produise un code découplé dès le premier jet.',
      exitGate:
          'Couche Domain simulée, Sagas & Patterns GoF choisis, OpenAPI/AsyncAPI & OpenSpec (`specs/`) figés par jalon.',
      icon: Icons.data_object_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'backend_domain_workshops',
          title: 'Modèles et contrats, Value Objects & Couche Domain (8 volets)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.engineer,
          ],
          digitalFactoryPurpose:
              'Affinent le cœur métier en Architecture Hexagonale : entités, DTO/messages, Value Objects immuables (Shared Kernel), invariants, transitions d’état, événements domaine et simulateur QuickJS pur sans dépendance infra.',
          keyDeliverables: <String>[
            'Contrats DSL & JSON Schemas stricts + Catalogue Value Objects',
            'Spécification Domain 8 volets & preview exécutable QuickJS',
          ],
          icon: Icons.data_object_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.designModelsContracts,
            icon: Icons.data_object_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'usecase_api_acl_workshops',
          title: 'Cas d’usage, Entrées & Sorties — Sagas, 22 Patterns GoF, OpenAPI & ACL',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.engineer,
          ],
          digitalFactoryPurpose:
              'Verrouillent l’orchestration applicative, les matrices de compensation des Sagas, le choix argumenté parmi 22 Design Patterns GoF, les contrats entrants REST/Event et le mapping sortant double-arbre (ACL).',
          keyDeliverables: <String>[
            'Fiches Use Cases, Sagas compensables & rationale Patterns GoF',
            'Exports OpenAPI 3 / AsyncAPI & adaptateurs sortants ACL',
          ],
          icon: Icons.alt_route_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.designUsecaseOrchestration,
            icon: Icons.alt_route_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'frontend_openspec_workshops',
          title: 'Écrans, Navigation, Design system & Dossier technique (OpenSpec)',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.architect,
            SolutionPersonaLane.engineer,
            SolutionPersonaLane.product,
          ],
          digitalFactoryPurpose:
              'Aligne l’architecture UI (`DESIGN.md`, `TOKENS.json` WCAG AA/AAA, Figma, formulaires 4 états, guards RBAC) et fige les jalons SemVer avec Dossier Technique (résumé IA par Prisme) et arborescence OpenSpec `specs/` polyrepo.',
          keyDeliverables: <String>[
            'Design System WCAG, Routes/Guards RBAC & Écrans Frontend',
            'Dossier Technique par jalon & export OpenSpec `specs/`',
          ],
          icon: Icons.integration_instructions_outlined,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.designOpenSpec,
            icon: Icons.integration_instructions_outlined,
            primary: true,
          ),
        ),
      ],
    ),

    // -------------------------------------------------------------------------
    // PHASE 08 — QUALIFICATION AGILE, BUILD AGENTIQUE & RUN SRE
    // -------------------------------------------------------------------------
    DigitalFactoryPhaseSpec(
      id: 'agile_build_run',
      orderLabel: '08',
      title: 'Qualification Agile, Build Agentique & Run SRE',
      bestPracticeRationale:
          'En exécution continue, chaque ticket est challengé collectivement avant codage, compilé en prompts hexagonaux propres à la stack (ou Delta vN→vN+1) et bouclé avec les opérations SRE pour éliminer les régressions du Day 2.',
      exitGate:
          'Issues qualifiées, couches hexagonales livrées et relues, tâches SRE & analyses Ishikawa capitalisées sous Git.',
      icon: Icons.construction_rounded,
      workshops: <AugmentedWorkshopSpec>[
        AugmentedWorkshopSpec(
          id: 'three_amigos_workshop',
          title: 'Backlog & Demandes — Atelier « Three Amigos » multi-agents',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.product,
            SolutionPersonaLane.architect,
            SolutionPersonaLane.engineer,
          ],
          digitalFactoryPurpose:
              'Réunit à la demande 2 à N agents IA spécialisés (Produit, Archi, Dev, QA, Sécurité…) autour d’un ticket pour en challenger les angles morts, enrichir le brief Markdown ou proposer son découpage en sous-tickets autonomes.',
          keyDeliverables: <String>[
            'Tickets qualifiés (7 types) avec matrice Risque/Impact & Kanban',
            'Briefs enrichis ou découpés issus de la discussion Three Amigos',
          ],
          icon: Icons.groups_outlined,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.buildBacklog,
            icon: Icons.inbox_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'build_prompts_stacks',
          title: 'Technologies & Prompts pour l’IA — Stacks par couche, Initial / Delta',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[SolutionPersonaLane.engineer],
          digitalFactoryPurpose:
              'Remplace le « Vibe Coding » par des prompts déterministes ciblant une couche précise de votre stack (NestJS, Flutter Clean/Riverpod, Nuxt ou custom), avec suivi item par item et mode Delta pour les évolutions sans régression.',
          keyDeliverables: <String>[
            'Profils de stacks techniques (arborescence & règles Markdown)',
            'Prompts d’implémentation & tests unitaires (Initial et Delta vN→vN+1)',
          ],
          icon: Icons.terminal_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.buildAgenticPrompts,
            icon: Icons.terminal_rounded,
            primary: true,
          ),
        ),
        AugmentedWorkshopSpec(
          id: 'run_sre_ishikawa',
          title: 'Tâches récurrentes — SRE & Ishikawa IT',
          category: WorkshopCategory.focusedWorkshop,
          personas: <SolutionPersonaLane>[
            SolutionPersonaLane.engineer,
            SolutionPersonaLane.architect,
          ],
          digitalFactoryPurpose:
              'Structure l’amélioration continue en production : pilotage des tâches récurrentes d’exploitation, analyse causes-effets en diagramme d’Ishikawa IT et escalade des correctifs structurels vers Spec ou ADR.',
          keyDeliverables: <String>[
            'Catalogue des tâches SRE (cadence, usage, scope)',
            'Diagrammes d’Ishikawa IT & gestion chiffrée AES-256-GCM des env.',
          ],
          icon: Icons.autorenew_rounded,
          action: SolutionQuickAction(
            destination: SpecForgeSolutionDestination.runRecurringTasks,
            icon: Icons.autorenew_rounded,
            primary: true,
          ),
        ),
      ],
    ),
  ];

  @override
  State<SpecForgeAugmentedWorkshopsView> createState() =>
      _SpecForgeAugmentedWorkshopsViewState();
}

class _SpecForgeAugmentedWorkshopsViewState
    extends State<SpecForgeAugmentedWorkshopsView> {
  String? _selectedPhaseId;
  WorkshopCategory? _selectedCategory;

  Color _personaColor(
    SolutionPersonaLane lane,
    ColorScheme colors,
    bool isDark,
  ) => switch (lane) {
    SolutionPersonaLane.product =>
      isDark ? const Color(0xFFFFB74D) : const Color(0xFFD97706),
    SolutionPersonaLane.architect => colors.primary,
    SolutionPersonaLane.engineer =>
      isDark ? const Color(0xFF4DD0E1) : const Color(0xFF0E7490),
    SolutionPersonaLane.transverse => colors.tertiary,
  };

  int get _totalWorkshopsCount {
    var count = 0;
    for (final phase in SpecForgeAugmentedWorkshopsView.phases) {
      count += phase.workshops.length;
    }
    return count;
  }

  int get _totalWizardStepsCount {
    var count = 0;
    for (final phase in SpecForgeAugmentedWorkshopsView.phases) {
      for (final workshop in phase.workshops) {
        count += workshop.steps.length;
      }
    }
    return count;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isDark = theme.brightness == Brightness.dark;

    final visiblePhases = <DigitalFactoryPhaseSpec>[
      for (final phase in SpecForgeAugmentedWorkshopsView.phases)
        if (_selectedPhaseId == null || phase.id == _selectedPhaseId)
          if (_selectedCategory == null ||
              phase.workshops.any((w) => w.category == _selectedCategory))
            phase,
    ];

    return SingleChildScrollView(
      key: const ValueKey('workshops-scroll-view'),
      padding: const EdgeInsets.symmetric(horizontal: 28, vertical: 28),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 1180),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              _buildHeroHeader(theme, colors, isDark),
              const SizedBox(height: 22),
              _buildFilterBar(theme, colors),
              const SizedBox(height: 24),
              Column(
                key: const ValueKey('workshops-phases-list'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (var i = 0; i < visiblePhases.length; i++) ...[
                    if (i > 0) const SizedBox(height: 26),
                    _buildPhaseSection(
                      phase: visiblePhases[i],
                      theme: theme,
                      colors: colors,
                      isDark: isDark,
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 28),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildHeroHeader(
    ThemeData theme,
    ColorScheme colors,
    bool isDark,
  ) {
    return Container(
      key: const ValueKey('workshops-hero-banner'),
      padding: const EdgeInsets.all(26),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(20),
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Color.lerp(
              colors.surfaceContainerHigh,
              colors.primary,
              isDark ? 0.14 : 0.08,
            )!,
            colors.surfaceContainerLow,
          ],
        ),
        border: Border.all(
          color: colors.primary.withValues(alpha: isDark ? 0.34 : 0.22),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'ATELIER AUGMENTÉ · DIGITAL FACTORY PAR LES BONNES PRATIQUES',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onPrimaryContainer,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.8,
                  ),
                ),
              ),
              _MetricChip(
                icon: Icons.layers_outlined,
                label:
                    '${SpecForgeAugmentedWorkshopsView.phases.length} phases ordonnées',
              ),
              _MetricChip(
                icon: Icons.workspaces_outline,
                label: '$_totalWorkshopsCount ateliers & wizards',
              ),
              _MetricChip(
                icon: Icons.linear_scale_rounded,
                label: '$_totalWizardStepsCount étapes de wizards guidées',
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Tous vos ateliers de Digital Factory augmentés par des agents IA spécialisés — dans l’ordre des bonnes pratiques.',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w800,
              height: 1.2,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            'Au lieu de disperser vos réunions entre post-its Miro, documents Word, tickets Jira et classeurs Excel, chaque atelier SpecForge associe vos experts humains, un agent IA dédié au métier de l’étape et des outils déterministes — produisant des artefacts structurés, vérifiés et directement réutilisés par les ateliers suivants.',
            style: theme.textTheme.bodyMedium?.copyWith(
              height: 1.5,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterBar(ThemeData theme, ColorScheme colors) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Type :',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              _FilterPill(
                pillKey: const ValueKey('workshops-category-all'),
                label: 'Tout afficher',
                selected: _selectedCategory == null,
                onTap: () => setState(() => _selectedCategory = null),
              ),
              for (final cat in WorkshopCategory.values)
                _FilterPill(
                  pillKey: ValueKey('workshops-category-${cat.id}'),
                  label: cat.label,
                  icon: cat.icon,
                  selected: _selectedCategory == cat,
                  onTap: () => setState(() {
                    _selectedCategory = _selectedCategory == cat ? null : cat;
                  }),
                ),
            ],
          ),
          const SizedBox(height: 10),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Phase :',
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurfaceVariant,
                ),
              ),
              _FilterPill(
                pillKey: const ValueKey('workshops-phase-all'),
                label: 'Toutes les phases',
                selected: _selectedPhaseId == null,
                onTap: () => setState(() => _selectedPhaseId = null),
              ),
              for (final phase in SpecForgeAugmentedWorkshopsView.phases)
                _FilterPill(
                  pillKey: ValueKey('workshops-phase-${phase.id}'),
                  label: '${phase.orderLabel} · ${phase.title}',
                  selected: _selectedPhaseId == phase.id,
                  onTap: () => setState(() {
                    _selectedPhaseId =
                        _selectedPhaseId == phase.id ? null : phase.id;
                  }),
                ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildPhaseSection({
    required DigitalFactoryPhaseSpec phase,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final workshops = _selectedCategory == null
        ? phase.workshops
        : phase.workshops
              .where((w) => w.category == _selectedCategory)
              .toList(growable: false);

    return Container(
      key: ValueKey('workshops-phase-section-${phase.id}'),
      padding: const EdgeInsets.all(22),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.8),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 11,
                  vertical: 7,
                ),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      phase.icon,
                      size: 18,
                      color: colors.onPrimaryContainer,
                    ),
                    const SizedBox(width: 6),
                    Text(
                      'Phase ${phase.orderLabel}',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onPrimaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      phase.title,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      phase.bestPracticeRationale,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.48,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
            decoration: BoxDecoration(
              color: colors.primaryContainer.withValues(
                alpha: isDark ? 0.18 : 0.30,
              ),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: colors.primary.withValues(alpha: 0.25),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.flag_outlined,
                  size: 16,
                  color: colors.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: RichText(
                    text: TextSpan(
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontSize: 12.5,
                        height: 1.4,
                        color: colors.onSurfaceVariant,
                      ),
                      children: [
                        TextSpan(
                          text: 'Critère de sortie (Exit Gate) : ',
                          style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: colors.onSurface,
                          ),
                        ),
                        TextSpan(text: phase.exitGate),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          for (var i = 0; i < workshops.length; i++) ...[
            if (i > 0) const SizedBox(height: 14),
            _buildWorkshopCard(
              workshop: workshops[i],
              theme: theme,
              colors: colors,
              isDark: isDark,
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildWorkshopCard({
    required AugmentedWorkshopSpec workshop,
    required ThemeData theme,
    required ColorScheme colors,
    required bool isDark,
  }) {
    final isWizard = workshop.category == WorkshopCategory.multiStepWizard;

    return Container(
      key: ValueKey('workshop-card-${workshop.id}'),
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: isWizard
              ? colors.primary.withValues(alpha: isDark ? 0.45 : 0.35)
              : colors.outlineVariant.withValues(alpha: 0.75),
          width: isWizard ? 1.3 : 1,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(
                  color: isWizard
                      ? colors.primaryContainer
                      : colors.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      workshop.category.icon,
                      size: 13,
                      color: isWizard
                          ? colors.onPrimaryContainer
                          : colors.onSecondaryContainer,
                    ),
                    const SizedBox(width: 5),
                    Text(
                      workshop.category.label,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: isWizard
                            ? colors.onPrimaryContainer
                            : colors.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              for (final persona in workshop.personas)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _personaColor(persona, colors, isDark)
                        .withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(
                      color: _personaColor(persona, colors, isDark)
                          .withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        persona.icon,
                        size: 12.5,
                        color: _personaColor(persona, colors, isDark),
                      ),
                      const SizedBox(width: 4),
                      Text(
                        persona.label,
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: colors.onSurface,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(workshop.icon, size: 20, color: colors.primary),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      workshop.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w800,
                        color: colors.onSurface,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      workshop.digitalFactoryPurpose,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        height: 1.46,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              if (workshop.action != null &&
                  widget.onOpenDestination != null) ...[
                const SizedBox(width: 12),
                FilledButton.tonalIcon(
                  key: ValueKey('workshop-action-${workshop.id}'),
                  onPressed: () =>
                      widget.onOpenDestination!(workshop.action!.destination),
                  icon: Icon(workshop.action!.icon, size: 15),
                  label: Text(workshop.action!.label),
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                  ),
                ),
              ],
            ],
          ),
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Sorties structurées :',
                style: theme.textTheme.labelSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.onSurface,
                ),
              ),
              for (final deliverable in workshop.keyDeliverables)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(8),
                    border: Border.all(
                      color: colors.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.check_rounded,
                        size: 13,
                        color: colors.primary,
                      ),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          deliverable,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
          if (workshop.steps.isNotEmpty) ...[
            const SizedBox(height: 16),
            Divider(
              height: 1,
              color: colors.outlineVariant.withValues(alpha: 0.65),
            ),
            const SizedBox(height: 14),
            Text(
              'Étapes ordonnées du wizard (${workshop.steps.length} étapes) :',
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.onSurface,
              ),
            ),
            const SizedBox(height: 10),
            LayoutBuilder(
              builder: (context, constraints) {
                final columns = constraints.maxWidth >= 900
                    ? 3
                    : (constraints.maxWidth >= 560 ? 2 : 1);
                final tileWidth =
                    (constraints.maxWidth - (columns - 1) * 10) / columns;
                return Wrap(
                  spacing: 10,
                  runSpacing: 10,
                  children: [
                    for (final step in workshop.steps)
                      SizedBox(
                        width: tileWidth,
                        child: _WizardStepTile(
                          workshopId: workshop.id,
                          step: step,
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ],
      ),
    );
  }
}

class _MetricChip extends StatelessWidget {
  const _MetricChip({
    required this.icon,
    required this.label,
  });

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLowest.withValues(alpha: 0.78),
        borderRadius: BorderRadius.circular(999),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.75),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13.5, color: colors.primary),
          const SizedBox(width: 5),
          Text(
            label,
            style: theme.textTheme.labelSmall?.copyWith(
              fontWeight: FontWeight.w600,
              color: colors.onSurface,
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterPill extends StatelessWidget {
  const _FilterPill({
    required this.pillKey,
    required this.label,
    required this.selected,
    required this.onTap,
    this.icon,
  });

  final Key pillKey;
  final String label;
  final bool selected;
  final VoidCallback onTap;
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Material(
      key: pillKey,
      color: selected
          ? colors.primary.withValues(alpha: 0.16)
          : colors.surfaceContainerLowest,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(999),
        side: BorderSide(
          color: selected
              ? colors.primary
              : colors.outlineVariant.withValues(alpha: 0.8),
          width: selected ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        borderRadius: BorderRadius.circular(999),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              if (icon != null) ...[
                Icon(
                  icon,
                  size: 14,
                  color: selected ? colors.primary : colors.onSurfaceVariant,
                ),
                const SizedBox(width: 5),
              ],
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontSize: 12,
                  fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                  color: selected ? colors.onSurface : colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _WizardStepTile extends StatelessWidget {
  const _WizardStepTile({
    required this.workshopId,
    required this.step,
  });

  final String workshopId;
  final AugmentedWorkshopStep step;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return Container(
      key: ValueKey('workshop-step-$workshopId-${step.stepNumber}'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: colors.outlineVariant.withValues(alpha: 0.7),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: colors.primaryContainer,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: Text(
                  'Étape ${step.stepNumber}',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w800,
                    color: colors.onPrimaryContainer,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              if (step.isOptional)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    'Optionnel',
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontSize: 10,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
          ),
          const SizedBox(height: 7),
          Text(
            step.title,
            style: theme.textTheme.titleSmall?.copyWith(
              fontSize: 13.5,
              fontWeight: FontWeight.w700,
              color: colors.onSurface,
            ),
          ),
          const SizedBox(height: 3),
          Row(
            children: [
              Icon(
                Icons.smart_toy_outlined,
                size: 13,
                color: colors.primary,
              ),
              const SizedBox(width: 4),
              Expanded(
                child: Text(
                  step.agentRole,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            step.digitalFactoryUtility,
            style: theme.textTheme.bodySmall?.copyWith(
              fontSize: 12,
              height: 1.4,
              color: colors.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

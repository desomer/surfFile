/// Catalogue du menu de `super_spec_forge` : rubriques suivant la vie
/// du projet ([SpecForgeNavSection]) et pages existantes qu'elles contiennent
/// ([SpecForgeNavPage]).
///
/// Les identifiants de pages sont ceux des cartes ([DesignLinkItem]) qui
/// fournissent compteurs, alertes et contrôles d'ouverture.
library;

import 'package:material_ui/material_ui.dart';

/// Espace de l'application qui affiche une [SpecForgeNavPage].
enum SpecForgeNavArea {
  /// Cartes Spec.
  spec,

  /// Cartes Design.
  design,

  /// Cartes de Construire.
  build,

  /// Cartes Run.
  run,

  /// Reste à faire sur les spécifications.
  remainingWork,

  /// Serveur MCP.
  mcp,

  /// Atelier Git.
  git,

  /// Chat de questions transverses.
  question,

  /// Présentation produit.
  landing,

  /// Aide affichée dans une boîte de dialogue.
  help,

  /// Liste des fonctionnalités à venir.
  roadmap,
}

/// Portée d'une rubrique du menu.
enum SpecForgeNavScope {
  /// Rubrique propre au projet ouvert.
  project('Mon projet'),

  /// Rubrique partagée par toute l'entreprise.
  enterprise('Entreprise'),

  /// Outils et aide de l'application.
  application('Application');

  const SpecForgeNavScope(this.label);

  /// Libellé de l'intertitre du menu.
  final String label;
}

/// Page existante rangée dans une [SpecForgeNavSection].
@immutable
class SpecForgeNavPage {
  /// Crée une page du catalogue.
  const SpecForgeNavPage(
    this.area,
    this.id,
    this.label, {
    this.expertTerm,
    this.group,
    this.description,
    this.icon = Icons.article_outlined,
  });

  /// Espace qui affiche la page.
  final SpecForgeNavArea area;

  /// Identifiant de la carte, unique dans tout le catalogue.
  final String id;

  /// Libellé simplifié affiché dans le menu.
  final String label;

  /// Terme expert affiché au niveau d'information Expert.
  final String? expertTerm;

  /// Intertitre de regroupement dans la rubrique.
  final String? group;

  /// Description affichée lorsque la page n'a pas de carte.
  final String? description;

  /// Icône utilisée lorsque la page n'a pas de carte.
  final IconData icon;
}

/// Rubriques du menu, dans leur ordre d'affichage.
enum SpecForgeNavSection {
  /// Choix du projet.
  home(
    label: 'Accueil',
    question: 'Quel projet ouvrir ?',
    icon: Icons.home_outlined,
    scope: SpecForgeNavScope.project,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(SpecForgeNavArea.spec, 'projects', 'Mes projets'),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'project_search',
        'Trouver un projet',
      ),
    ],
  ),

  /// Expression du besoin.
  frame(
    label: 'Cadrer',
    question: 'Quel est le besoin ?',
    icon: Icons.center_focus_strong_outlined,
    scope: SpecForgeNavScope.project,
    lightAccent: Color(0xFF7C3AED),
    darkAccent: Color(0xFFC4B5FD),
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'initiatives',
        'Brief et découpage',
        expertTerm: 'Initiatives & Features',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'project_lexicon',
        'Vocabulaire du projet',
        expertTerm: 'Lexique',
      ),
    ],
  ),

  /// Spécification fonctionnelle.
  specify(
    label: 'Spécifier',
    question: 'Que doit faire le produit ?',
    icon: Icons.description_outlined,
    scope: SpecForgeNavScope.project,
    lightAccent: Color(0xFF2563EB),
    darkAccent: Color(0xFF93C5FD),
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'wizard',
        'Besoin métier',
        expertTerm: 'Wizard de spécification',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'ux_wizard',
        'Parcours et écrans',
        expertTerm: 'Wizard UX',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'qa_wizard',
        'Scénarios de test',
        expertTerm: 'BDD, Gherkin & TDD',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.remainingWork,
        'remaining_work',
        'Reste à faire',
        expertTerm: 'Questions, impacts & constats d’audit',
        description: 'Décisions, compléments et remarques du projet',
        icon: Icons.checklist_rounded,
      ),
    ],
  ),

  /// Contrôle et chiffrage.
  evaluate(
    label: 'Évaluer',
    question: 'Est-ce prêt, et à quel coût ?',
    icon: Icons.fact_check_outlined,
    scope: SpecForgeNavScope.project,
    lightAccent: Color(0xFFBE185D),
    darkAccent: Color(0xFFF9A8D4),
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'project_changes',
        'Ce que ce projet change',
        expertTerm: 'Avant / après, delta avec l’existant',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'project_audit',
        'Cohérence et décision',
        expertTerm: 'Audit 360°',
      ),
      SpecForgeNavPage(SpecForgeNavArea.spec, 'si_impact', 'Impact sur le SI'),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'security_by_design',
        'Sécurité by design',
        expertTerm: 'STRIDE, OWASP & RGPD',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'cost_wizard',
        'Estimation des coûts',
        expertTerm: 'PERT, CAPEX, OPEX & TCO',
      ),
    ],
  ),

  /// Conception technique.
  design(
    label: 'Concevoir',
    question: 'Comment le réaliser ?',
    icon: Icons.design_services_outlined,
    scope: SpecForgeNavScope.project,
    lightAccent: Color(0xFF0E7490),
    darkAccent: Color(0xFF67E8F9),
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'promote_to_design',
        promoteToDesignLabel,
        expertTerm: 'Promotion vers Design',
        group: designApiGroup,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'models_contracts',
        'Modèles et contrats',
        expertTerm: 'DTO, messages & DSL',
        group: designApiGroup,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'value_objects',
        'Value Objects',
        expertTerm: 'Shared Kernel',
        group: designApiGroup,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'usecase_orchestration',
        'Cas d’usage',
        expertTerm: 'Orchestration & sagas',
        group: designApiGroup,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'inbound_entry_points',
        'Entrées',
        expertTerm: 'API REST & événements',
        group: designApiGroup,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'outbound_mapping',
        'Sorties',
        expertTerm: 'Mapping sortant',
        group: designApiGroup,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'front_presentation',
        'Écrans et formulaires',
        expertTerm: 'Vues & états',
        group: 'Front',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'front_navigation',
        'Navigation et accès',
        expertTerm: 'Shell & guards',
        group: 'Front',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'bff_screens',
        'Écrans et services',
        expertTerm: 'Agrégation BFF',
        group: 'Front',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'front_design_system',
        'Design system',
        expertTerm: 'Tokens & composants',
        group: 'Front',
      ),
    ],
  ),

  /// Préparation de la réalisation.
  build(
    label: 'Construire',
    question: 'Que donner aux développeurs ?',
    icon: Icons.construction_outlined,
    scope: SpecForgeNavScope.project,
    lightAccent: Color(0xFF92400E),
    darkAccent: Color(0xFFD6A583),
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'user_story_wizard',
        'User stories',
      ),
      SpecForgeNavPage(SpecForgeNavArea.build, 'build_backlog', 'Backlog'),
      SpecForgeNavPage(
        SpecForgeNavArea.build,
        'tech_stacks',
        'Technologies',
        expertTerm: 'Stacks techniques',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.build,
        'agentic_prompts',
        'Prompts pour l’IA',
        expertTerm: 'Prompts agentiques',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.build,
        'front_nocode',
        'Application no code',
        expertTerm: 'Front NoCode',
      ),
    ],
  ),

  /// Documents et aperçus à partager.
  deliver(
    label: 'Livrables',
    question: 'Que puis-je partager ?',
    icon: Icons.inventory_2_outlined,
    scope: SpecForgeNavScope.project,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'project_documentation',
        'Documentation du projet',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'openspec',
        'Dossier technique',
        expertTerm: 'OpenSpec',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'browser_preview',
        'Aperçu dans le navigateur',
        expertTerm: 'Serveur local SuperDesigner',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'feature_closure',
        'Clôturer',
        expertTerm: 'Constat de clôture',
      ),
    ],
  ),

  /// Cartographie du système d'information.
  architecture(
    label: 'Architecture du SI',
    question: 'Dans quel paysage s’inscrit le projet ?',
    icon: Icons.account_tree_outlined,
    scope: SpecForgeNavScope.enterprise,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'architecture_plan',
        'Plan interactif',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'domain_management',
        'Domaines',
        expertTerm: 'Domaines applicatifs',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'systems_services',
        'Applications',
        expertTerm: 'Applicatifs',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'context_map',
        'Urbanisation',
        expertTerm: 'Context Map, Capability Map & C4',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'architecture_decisions',
        'Décisions d’architecture',
        expertTerm: 'ADR',
      ),
    ],
  ),

  /// Vocabulaire, conventions et tarifs communs.
  language(
    label: 'Langage et normes',
    question: 'Quelles règles partageons-nous ?',
    icon: Icons.menu_book_outlined,
    scope: SpecForgeNavScope.enterprise,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'company_glossary',
        'Glossaire d’entreprise',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'glossary_governance',
        'Contrôle du vocabulaire',
        expertTerm: 'Gouvernance Glossaire',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'modeling_dictionary',
        'Conventions techniques',
        expertTerm: 'Dictionnaire technique',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'enterprise_rates',
        'Tarifs de référence',
        expertTerm: 'Grille TJM & abaques',
      ),
    ],
  ),

  /// Suivi de la production.
  operations(
    label: 'Demandes et exploitation',
    question: 'Que se passe-t-il en production ?',
    icon: Icons.support_agent_outlined,
    scope: SpecForgeNavScope.enterprise,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.run,
        'run_requests',
        'Demandes',
        expertTerm: 'Triage Run',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.run,
        'run_recurring_tasks',
        'Tâches récurrentes',
        expertTerm: 'Ishikawa IT',
      ),
    ],
  ),

  /// Import, versions, connexions et questions.
  tools(
    label: 'Outils',
    question: 'Importer, versionner, connecter',
    icon: Icons.handyman_outlined,
    scope: SpecForgeNavScope.application,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.question,
        'global_question',
        'Poser une question',
        description: 'Interroger l’IA sur tout le projet',
        icon: Icons.question_answer_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.spec,
        'reverse_spec',
        'Importer le métier existant',
        expertTerm: 'Reverse spec',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'reverse_design_backend_api',
        'Importer une API existante',
        expertTerm: 'Reverse API Backend',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.design,
        'reverse_design_front',
        'Importer un front existant',
        expertTerm: 'Reverse Front',
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.git,
        'git_workspace',
        'Versions',
        expertTerm: 'Git',
        description: 'Suivre et enregistrer les changements',
        icon: Icons.commit_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.mcp,
        'mcp_server',
        'Connexion aux agents IA',
        expertTerm: 'Serveur MCP',
        description: 'Démarrer et surveiller le serveur local',
        icon: Icons.hub_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.roadmap,
        'roadmap',
        'Feuille de route',
        description: 'Fonctionnalités à venir',
        icon: Icons.signpost_outlined,
      ),
    ],
  ),

  /// Présentation et aide.
  help(
    label: 'Aide et découverte',
    question: 'Découvrir SpecForge et comprendre ses notions',
    icon: Icons.help_outline_rounded,
    scope: SpecForgeNavScope.application,
    pages: <SpecForgeNavPage>[
      SpecForgeNavPage(
        SpecForgeNavArea.landing,
        'landing',
        'Découvrir SpecForge',
        expertTerm: 'Présentation produit',
        description: 'Atouts, parcours 360° & architecture',
        icon: Icons.auto_awesome_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'help_notions',
        'Notions de SpecForge',
        expertTerm: 'Notions & impacts',
        description: 'Chaque étape et ce qu’elle alimente',
        icon: Icons.school_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'archimate_help',
        'Urbanisme et ArchiMate',
        expertTerm: 'Urbanisme, DDD & ArchiMate 3.2',
        description: 'Correspondance entre les notions',
        icon: Icons.schema_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'help_context_map',
        'Notions d’urbanisation',
        expertTerm: 'Context Map, Capability Map & C4',
        description: 'Chaque couche d’architecture',
        icon: Icons.account_tree_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'help_bdd_tdd',
        'Scénarios et tests',
        expertTerm: 'BDD & TDD',
        description: 'Différences et complémentarité',
        icon: Icons.science_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'help_costs',
        'Calcul des coûts',
        expertTerm: 'PERT, P80 & TCO',
        description: 'Formules et préchiffrage',
        icon: Icons.calculate_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'one_pager',
        'Plaquette',
        expertTerm: 'One-Pager',
        description: 'SpecForge en une page',
        icon: Icons.description_outlined,
      ),
      SpecForgeNavPage(
        SpecForgeNavArea.help,
        'marketing_playbook',
        'Dossier marketing',
        expertTerm: 'Sales Playbook',
        description: 'Argumentaire détaillé',
        icon: Icons.campaign_outlined,
      ),
    ],
  );

  const SpecForgeNavSection({
    required this.label,
    required this.question,
    required this.icon,
    required this.scope,
    required this.pages,
    this.lightAccent,
    this.darkAccent,
  });

  /// Libellé de la rubrique.
  final String label;

  /// Question de l'utilisateur à laquelle répond la rubrique.
  final String question;

  /// Icône de la rubrique.
  final IconData icon;

  /// Portée de la rubrique.
  final SpecForgeNavScope scope;

  /// Pages de la rubrique, dans leur ordre d'affichage.
  final List<SpecForgeNavPage> pages;

  /// Teinte de l'étape en thème clair ; `null` hors étape du projet.
  ///
  /// L'ambre, le rouge et le vert sont exclus : ils signalent déjà les
  /// décisions attendues, les erreurs et les services actifs.
  final Color? lightAccent;

  /// Teinte de l'étape en thème sombre ; `null` hors étape du projet.
  final Color? darkAccent;

  /// Teinte de l'étape pour [brightness], ou `null` si la rubrique n'est pas
  /// une étape du projet. Elle indique où l'on est, jamais l'avancement.
  Color? accentFor(Brightness brightness) =>
      brightness == Brightness.dark ? darkAccent : lightAccent;

  /// Groupe de conception qui porte le sélecteur de domaine.
  static const String designApiGroup = 'API';

  /// Libellé de l'affectation des objets métier dans le menu.
  static const String promoteToDesignLabel = 'Dispatcher les objets métier';

  /// Pages disposant de leur propre chat IA, piloté par le prisme.
  static const Set<String> pagesWithChat = <String>{
    'initiatives',
    'project_lexicon',
    'wizard',
    'ux_wizard',
    'qa_wizard',
    'project_audit',
    'cost_wizard',
    'user_story_wizard',
    'project_search',
    'company_glossary',
    'models_contracts',
    'value_objects',
    'usecase_orchestration',
    'inbound_entry_points',
    'outbound_mapping',
    'front_presentation',
    'front_navigation',
    'front_design_system',
    'domain_management',
    'systems_services',
    'context_map',
    'architecture_decisions',
    'glossary_governance',
    'build_backlog',
    'run_requests',
    'run_recurring_tasks',
  };

  /// Retourne la page [id] et sa rubrique, ou `null` si elle est inconnue.
  static ({SpecForgeNavSection section, SpecForgeNavPage page})? locate(
    String? id,
  ) {
    if (id == null) return null;
    for (final section in SpecForgeNavSection.values) {
      for (final page in section.pages) {
        if (page.id == id) return (section: section, page: page);
      }
    }
    return null;
  }
}

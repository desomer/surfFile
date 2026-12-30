/// Outils IA et MCP d'automatisation de bout en bout pour les workflows
/// **Reverse Spec**, **Reverse Design — API Backend**, **Rejeu sans IA**,
/// **Synchronisation disque** et **Modération** ([ReverseAutomationToolExecutor]).
library;

import 'dart:convert';
import 'dart:io';

import 'package:super_container_layout/super_container_layout.dart';

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/company_glossary.dart';
import '../models/domain_catalog.dart';
import '../models/reverse_design_backend_bundle.dart';
import '../models/reverse_spec_bundle.dart';
import '../models/reverse_spec_moderation.dart';
import '../models/spec_forge_project.dart';
import '../models/value_object_spec.dart';
import '../services/reverse_design_backend_bundle_loader.dart';
import '../services/reverse_design_backend_exporter.dart';
import '../services/reverse_design_backend_importer.dart';
import '../services/reverse_design_front_bundle_loader.dart';
import '../services/reverse_change_detector.dart';
import '../services/reverse_consistency_analyzer.dart';
import '../services/reverse_evidence_verifier.dart';
import '../services/reverse_import_approval_controller.dart';
import '../services/reverse_import_history_store.dart';
import '../services/reverse_object_gap_analyzer.dart';
import '../services/reverse_spec_attribute_catalog.dart';
import '../services/reverse_spec_bundle_loader.dart';
import '../services/reverse_spec_bundle_validator.dart';
import '../services/reverse_spec_design_importer.dart';
import '../services/reverse_spec_disk_sync_service.dart';
import '../services/reverse_spec_import_preview.dart';
import '../services/reverse_spec_project_importer.dart';
import '../services/spec_project_store.dart' show SpecProjectSummary;
import '../widgets/design/reverse_design_backend_view.dart'
    show collectReverseDesignBackendPromptContext;
import '../widgets/design/reverse_engineering_dialog.dart'
    show collectReverseEngineeringPromptContext;
import 'reverse_bff_audit_guide.dart';
import 'reverse_design_backend_prompt.dart';
import 'reverse_design_front_tools.dart';
import 'reverse_engineering_prompt.dart';
import 'reverse_prompt_parts.dart';

/// Enregistre les outils MCP / IA dédiés à l'automatisation Reverse Spec,
/// Reverse Design Backend, rejeu disque sans IA, synchronisation et modération.
abstract final class ReverseAutomationToolExecutor {
  /// Outils en lecture seule (préparation de prompts, validation/dry-run, file
  /// de modération, liste des chemins d'imports mémorisés).
  static const Set<String> readOnlyToolNames = <String>{
    'prepare_reverse_spec_audit',
    'prepare_reverse_design_backend_audit',
    'validate_and_preview_reverse_spec_bundle',
    'validate_and_preview_reverse_design_backend_bundle',
    ReverseDesignFrontTools.prepareToolName,
    ReverseDesignFrontTools.validateToolName,
    'compare_reverse_spec_backend_objects',
    'list_changes_since_reverse_audit',
    'list_saved_reverse_imports',
    'list_moderation_queue',
  };

  /// Outils modifiant le projet, le catalogue Design, la modération ou les
  /// fichiers d'import sur disque (protégés par l'interrupteur dédié
  /// `allowReverseAutomationTools`).
  static const Set<String> mutatingToolNames = <String>{
    'import_reverse_spec_bundle',
    'import_reverse_design_backend_bundle',
    ReverseDesignFrontTools.importToolName,
    'replay_reverse_import',
    'sync_reverse_design_backend_directory',
    'sync_reverse_spec_directory',
    'moderate_reverse_spec_artifacts',
  };

  /// Ensemble complet des outils Reverse Spec & Backend.
  static const Set<String> allToolNames = <String>{
    ...readOnlyToolNames,
    ...mutatingToolNames,
  };

  /// Lignes de documentation injectées dans le guide d'outils.
  static const List<(String, String)> guideEntries = <(String, String)>[
    (
      'prepare_reverse_spec_audit',
      'collecte le référentiel SI, le projet et le glossaire existants et génère le prompt + contrats JSON attendus pour un audit Reverse Spec (`reverse-spec/`).',
    ),
    (
      'prepare_reverse_design_backend_audit',
      'collecte le contexte Design + Spec existant et génère le prompt + contrats JSON des 6 fichiers pour un audit Reverse Design Backend (`reverse-design-backend/`).',
    ),
    (
      'validate_and_preview_reverse_spec_bundle',
      'charge un bundle `reverse-spec/` (chemin disque ou fichiers JSON en mémoire), vérifie sa validité et prévisualise le plan Projet/Initiatives/Features sans rien écrire.',
    ),
    (
      'validate_and_preview_reverse_design_backend_bundle',
      'charge un bundle `reverse-design-backend/` (chemin disque ou fichiers JSON en mémoire), exécute `validateForImport` et `previewMerge` et retourne les erreurs localisées et conflits sans rien écrire.',
    ),
    (
      'import_reverse_spec_bundle',
      'importe un bundle `reverse-spec/` dans un projet SpecForge (nouveau ou fusionné) et optionnellement dans l’urbanisme Design (`DomainCatalog`), en mémorisant le chemin disque.',
    ),
    (
      'import_reverse_design_backend_bundle',
      'valide et importe un bundle `reverse-design-backend/` dans les 5 assistants Design d’un domaine (avec stratégie de conflit et liens Spec), en mémorisant le chemin disque.',
    ),
    (
      ReverseDesignFrontTools.prepareToolName,
      'génère le prompt + contrats JSON des 3 fichiers pour un audit Reverse Design Front Web ou mobile (`reverse-design-front/`, technologie dans `framework`) : écrans, appels API, routes et guards.',
    ),
    (
      ReverseDesignFrontTools.validateToolName,
      'contrôle un audit `reverse-design-front/` et prévisualise son import (écarts conservés, appels API reliés aux points d’entrée) sans rien écrire.',
    ),
    (
      ReverseDesignFrontTools.importToolName,
      'importe un audit `reverse-design-front/` dans la conception Frontend d’un domaine, sans remplacer l’existant.',
    ),
    (
      'compare_reverse_spec_backend_objects',
      'compare les objets métier d’un dossier `reverse-spec/` aux modèles métier d’un dossier `reverse-design-backend/` et liste ceux à créer en Spec ou à écarter avec une raison (DTO et messages exclus).',
    ),
    (
      'list_changes_since_reverse_audit',
      'liste les fichiers de code modifiés ou supprimés depuis un audit `reverse-spec/` ou `reverse-design-backend/` et les constats à revoir, pour ne pas tout réanalyser.',
    ),
    (
      'list_saved_reverse_imports',
      'liste les chemins sur disque des dossiers `reverse-spec/` et `reverse-design-backend/` mémorisés dans le workspace avec leur état (`existsOnDisk`) et dernières options.',
    ),
    (
      'replay_reverse_import',
      'rejoue un import mémorisé depuis son chemin sur disque sans aucune analyse IA (avec surcharge possible des options et support `dryRun`).',
    ),
    (
      'sync_reverse_design_backend_directory',
      'exporte et synchronise les 6 fichiers JSON d’un dossier `reverse-design-backend/` depuis le domaine Design courant (en préservant les preuves/questions existantes).',
    ),
    (
      'sync_reverse_spec_directory',
      'synchronise incrémentalement un dossier `reverse-spec/` sur disque depuis le projet Spec actif (règles `RG-xxx`, objets métier et lexique) en préservant les preuves existantes.',
    ),
    (
      'list_moderation_queue',
      'consulte les artefacts en attente de validation (`pendingReview`), validés ou rejetés dans le registre de modération du projet actif et/ou du catalogue Design.',
    ),
    (
      'moderate_reverse_spec_artifacts',
      'approuve, rejette, retire ou valide en lot des artefacts Reverse Spec / Reverse Design / IA du projet actif ou du catalogue Design.',
    ),
  ];

  /// Déclarations JSON Schema MCP / IA des outils d'automatisation Reverse.
  static const List<VibeToolDeclaration> declarations = <VibeToolDeclaration>[
    ...ReverseDesignFrontTools.declarations,
    VibeToolDeclaration(
      name: 'prepare_reverse_spec_audit',
      description:
          'Prépare un audit Reverse Spec complet en lecture seule : collecte les domaines, Business Capabilities, Bounded Contexts, systèmes, initiatives, features, règles RG-xxx et le glossaire existants, puis retourne le prompt d’audit multi-fichiers et l’arborescence attendue sous outputDirectory (défaut "reverse-spec"). Les consignes complètes sont renvoyées en plusieurs parties Markdown : lis-les toutes (`promptId` + `part`) avant de commencer l’audit.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'repository': <String, Object?>{
            'type': 'string',
            'description': 'Nom ou URL du dépôt cible (optionnel).',
          },
          'revision': <String, Object?>{
            'type': 'string',
            'description': 'Branche ou commit de référence (optionnel).',
          },
          'outputDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Dossier relatif de sortie des JSON (défaut "reverse-spec").',
          },
          'includedPaths': <String, Object?>{
            'type': 'string',
            'description': 'Chemins inclus séparés par saut de ligne (optionnel).',
          },
          'excludedPaths': <String, Object?>{
            'type': 'string',
            'description': 'Chemins exclus séparés par saut de ligne (optionnel).',
          },
          'instructions': <String, Object?>{
            'type': 'string',
            'description': 'Consignes complémentaires d’audit (optionnel).',
          },
          'includeExistingContext': <String, Object?>{
            'type': 'boolean',
            'description': 'Injecte le référentiel SI, le projet cible et le glossaire (true par défaut).',
          },
          'targetProjectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Projet Spec existant qui recevra l’import : ses initiatives, features et codes RG sont fournis à l’audit (projet actif par défaut).',
          },
          'createNewProject': <String, Object?>{
            'type': 'boolean',
            'description': 'true si l’import créera un nouveau projet : le projet actif est alors exclu du contexte (false par défaut).',
          },
          'promptId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant des consignes déjà préparées, pour lire une partie suivante (les autres paramètres sont alors ignorés).',
          },
          'part': <String, Object?>{
            'type': 'integer',
            'description': 'Numéro de la partie à lire avec `promptId` (à partir de 2, jusqu’à `partsCount`).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'prepare_reverse_design_backend_audit',
      description:
          'Prépare un audit Reverse Design — API Backend en lecture seule : collecte les Value Objects, systèmes, Bounded Contexts, fonctions applicatives, contrats et artefacts Spec existants, puis retourne le prompt complet et les 6 contrats JSON attendus sous outputDirectory (défaut "reverse-design-backend"). Les consignes complètes sont renvoyées en plusieurs parties Markdown : lis-les toutes (`promptId` + `part`) avant de commencer l’audit.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine Design cible (optionnel).',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, serviceCode ou nom du microservice backend cible (optionnel).',
          },
          'auditProfile': <String, Object?>{
            'type': 'string',
            'enum': <String>['backend', 'bff'],
            'description': 'Nature du service audité : "bff" ajoute les règles propres à un BFF (ViewModels, agrégation, appels aux microservices, session). Par défaut, "bff" si serviceIdOrCode désigne un BFF, sinon "backend".',
          },
          'repository': <String, Object?>{
            'type': 'string',
            'description': 'Nom ou chemin du dépôt cible (optionnel).',
          },
          'revision': <String, Object?>{
            'type': 'string',
            'description': 'Branche ou commit cible (optionnel).',
          },
          'outputDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Dossier relatif de sortie (défaut "reverse-design-backend", ou "reverse-design-bff" pour un BFF).',
          },
          'includedPaths': <String, Object?>{
            'type': 'string',
            'description': 'Sous-dossiers backend à cibler (optionnel).',
          },
          'excludedPaths': <String, Object?>{
            'type': 'string',
            'description': 'Chemins à exclure (optionnel).',
          },
          'reverseSpecDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin relatif vers un dossier reverse-spec/ de référence (optionnel).',
          },
          'instructions': <String, Object?>{
            'type': 'string',
            'description': 'Consignes complémentaires d’audit backend (optionnel).',
          },
          'includeSpecContext': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut les objets métier, RG et lexique du projet Spec actif (true par défaut).',
          },
          'promptId': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant des consignes déjà préparées, pour lire une partie suivante (les autres paramètres sont alors ignorés).',
          },
          'part': <String, Object?>{
            'type': 'integer',
            'description': 'Numéro de la partie à lire avec `promptId` (à partir de 2, jusqu’à `partsCount`).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'validate_and_preview_reverse_spec_bundle',
      description:
          'Charge un bundle Reverse Spec depuis un dossier/fichier disque (directoryOrIndexPath) ou une map de fichiers JSON en mémoire (files), contrôle fichiers et références croisées, puis retourne sans rien écrire `valid`, les erreurs localisées à corriger, les avertissements, les Bounded Contexts détectés et le plan d’import par défaut.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'directoryOrIndexPath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu vers le dossier reverse-spec/ ou index.json.',
          },
          'files': <String, Object?>{
            'type': 'object',
            'description': 'Map {cheminRelatif: contenuJson} pour validation en mémoire sans disque (contenu : objet JSON ou texte JSON).',
          },
          'selectedBoundedContextIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Sous-ensemble d’IDs ou slugs de Bounded Contexts à prévisualiser (tous par défaut ; erreur si inconnu).',
          },
          'backendDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Dossier reverse-design-backend/ utilisé pour compléter types, descriptions, contraintes et sous-champs des attributs Spec (par défaut : le dossier voisin de reverse-spec/ s’il existe).',
          },
          'repositoryDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du code source audité, pour vérifier que les preuves citées existent (par défaut : recherché dans les dossiers parents de l’audit).',
          },
          'targetProjectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Projet existant visé par l’import : ajoute `mergePreview` (features fusionnées ou ajoutées, règles divergentes et `objectChanges` : objets, attributs et relations ajoutés).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'validate_and_preview_reverse_design_backend_bundle',
      description:
          'Charge un bundle Reverse Design Backend depuis un dossier/fichier disque (directoryOrFilePath) ou une map de fichiers JSON en mémoire (files), exécute la validation complète (validateForImport) et la prévisualisation des ajouts/conflits (previewMerge) sans rien persister.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'directoryOrFilePath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu vers reverse-design-backend/ ou index.json.',
          },
          'files': <String, Object?>{
            'type': 'object',
            'description': 'Map {cheminRelatif: contenuJson} pour validation en mémoire (contenu : objet JSON ou texte JSON).',
          },
          'repositoryDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du code source audité, pour vérifier que les preuves citées existent (par défaut : recherché dans les dossiers parents de l’audit).',
          },
          'targetDomainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom d’un domaine Design existant pour détecter les conflits (optionnel).',
          },
          'strictReferences': <String, Object?>{
            'type': 'boolean',
            'description': 'Traite les références non résolues comme des erreurs bloquantes (true par défaut).',
          },
          'importValueObjects': <String, Object?>{'type': 'boolean'},
          'importModelsContracts': <String, Object?>{'type': 'boolean'},
          'importOutboundMappings': <String, Object?>{'type': 'boolean'},
          'importUseCaseOrchestration': <String, Object?>{'type': 'boolean'},
          'importInboundEndpoints': <String, Object?>{'type': 'boolean'},
          'importDetectedServices': <String, Object?>{'type': 'boolean'},
          'linkSpecOriginBaselines': <String, Object?>{'type': 'boolean'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'import_reverse_spec_bundle',
      description:
          'Importe un bundle Reverse Spec validé (depuis directoryOrIndexPath ou files) dans un projet SuperSpecForge (nouveau, ou fusionné sans doublon dans un projet existant dont le contenu est conservé) et optionnellement dans l’urbanisme Design (DomainCatalog). Mémorise automatiquement le chemin disque pour rejeu sans IA.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'approvalId': <String, Object?>{
            'type': 'string',
            'description': 'Reprend une demande en attente (`approvalStatus: "awaitingUserApproval"`) au lieu d’en créer une : à passer seul.',
          },
          'directoryOrIndexPath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu vers le dossier reverse-spec/ ou index.json.',
          },
          'files': <String, Object?>{
            'type': 'object',
            'description': 'Map {cheminRelatif: contenuJson} si le bundle est fourni en mémoire (contenu : objet JSON ou texte JSON).',
          },
          'selectedBoundedContextIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'IDs ou slugs des Bounded Contexts à importer (tous si omis ; erreur si inconnu).',
          },
          'createNewProject': <String, Object?>{
            'type': 'boolean',
            'description': 'Crée un nouveau projet (true) ou fusionne sans doublon dans un projet existant (false). Par défaut : false si targetProjectIdOrName est fourni, sinon true.',
          },
          'targetProjectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou nom du projet existant dans lequel fusionner lorsque createNewProject vaut false (projet actif par défaut).',
          },
          'projectName': <String, Object?>{
            'type': 'string',
            'description': 'Nom personnalisé du projet importé (optionnel).',
          },
          'backendDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Dossier reverse-design-backend/ utilisé pour compléter types, descriptions, contraintes et sous-champs des attributs Spec (par défaut : le dossier voisin de reverse-spec/ s’il existe).',
          },
          'strictValidation': <String, Object?>{
            'type': 'boolean',
            'description': 'Refuse l’import si la validation relève des erreurs bloquantes (true par défaut).',
          },
          'importDesignCatalog': <String, Object?>{
            'type': 'boolean',
            'description': 'Fusionne aussi l’urbanisme (Capabilities, BC, Context Map, C4, systèmes) dans DomainCatalog (true par défaut).',
          },
          'importInboundEndpoints': <String, Object?>{
            'type': 'boolean',
            'description': 'Pré-remplit les routes REST depuis exposedApis dans DomainInboundEndpoints (false par défaut).',
          },
          'importVision': <String, Object?>{'type': 'boolean'},
          'importLexicon': <String, Object?>{'type': 'boolean'},
          'importSpecifications': <String, Object?>{'type': 'boolean'},
          'importEventStorming': <String, Object?>{'type': 'boolean'},
          'importImpactAnalysis': <String, Object?>{'type': 'boolean'},
          'importBusinessObjects': <String, Object?>{'type': 'boolean'},
          'importOpenQuestions': <String, Object?>{'type': 'boolean'},
          'importBusinessRules': <String, Object?>{'type': 'boolean'},
          'importQaFixtures': <String, Object?>{'type': 'boolean'},
          'importBddGherkin': <String, Object?>{'type': 'boolean'},
          'importTddSuites': <String, Object?>{
            'type': 'boolean',
            'description': 'Importe les suites TDD (tests existants et à écrire) dans l’étape QA 3 (true par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'import_reverse_design_backend_bundle',
      description:
          'Valide puis importe un bundle Reverse Design Backend (depuis directoryOrFilePath ou files) dans les 5 assistants Design d’un domaine (existant ou créé). Bloque si la validation détecte des erreurs critiques lorsque strictValidation vaut true. Mémorise automatiquement le chemin disque.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'directoryOrFilePath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu vers reverse-design-backend/ ou index.json.',
          },
          'files': <String, Object?>{
            'type': 'object',
            'description': 'Map {cheminRelatif: contenuJson} si le bundle est fourni en mémoire (contenu : objet JSON ou texte JSON).',
          },
          'targetDomainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom d’un domaine existant à enrichir (omettre pour créer un nouveau domaine).',
          },
          'newDomainName': <String, Object?>{
            'type': 'string',
            'description': 'Nom du nouveau domaine à créer si targetDomainIdOrCode est omis.',
          },
          'newDomainCode': <String, Object?>{
            'type': 'string',
            'description': 'Code kebab-case optionnel du nouveau domaine.',
          },
          'targetServiceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant ou serviceCode d’un service backend auquel rattacher les artefacts (optionnel).',
          },
          'conflictStrategy': <String, Object?>{
            'type': 'string',
            'description': 'Résolution de conflits : "smartMerge" (défaut), "skipExisting", ou "overwriteExisting".',
          },
          'strictValidation': <String, Object?>{
            'type': 'boolean',
            'description': 'Refuse l’import si validateForImport relève des erreurs bloquantes (true par défaut).',
          },
          'strictReferences': <String, Object?>{
            'type': 'boolean',
            'description': 'Exige que toutes les références inter-contrats/VO soient résolues (true par défaut).',
          },
          'importValueObjects': <String, Object?>{'type': 'boolean'},
          'importModelsContracts': <String, Object?>{'type': 'boolean'},
          'importOutboundMappings': <String, Object?>{'type': 'boolean'},
          'importUseCaseOrchestration': <String, Object?>{'type': 'boolean'},
          'importInboundEndpoints': <String, Object?>{'type': 'boolean'},
          'importDetectedServices': <String, Object?>{'type': 'boolean'},
          'syncOutboundDependencies': <String, Object?>{'type': 'boolean'},
          'linkSpecOriginBaselines': <String, Object?>{'type': 'boolean'},
        },
      },
    ),
    VibeToolDeclaration(
      name: 'compare_reverse_spec_backend_objects',
      description:
          'Compare sans rien écrire les objets métier Spec aux modèles métier Backend (contrats `model` / `part` et Value Objects composites ; DTO et messages ignorés). Pour chaque modèle sans équivalent, retourne les critères d’objet métier remplis (identity, rules, shared), ses utilisateurs et ses champs. `embedded` liste ceux qui n’en remplissent aucun : ils restent des sous-objets, rien à créer. `inconsistencies` relève les contradictions entre les deux audits (règles, états, énumérations), à départager dans le code. Un modèle écarté se déclare avec sa raison dans `index.json -> businessObjectExclusions`.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'specDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du dossier reverse-spec/.',
          },
          'backendDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du dossier reverse-design-backend/.',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal d’écarts détaillés (100 par défaut, 500 maximum).',
          },
          'offset': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre d’écarts à ignorer pour lire la page suivante (0 par défaut).',
          },
        },
        'required': <String>['specDirectory', 'backendDirectory'],
      },
    ),
    VibeToolDeclaration(
      name: 'list_changes_since_reverse_audit',
      description:
          'Compare sans rien écrire le code source à un audit existant (`reverse-spec/` ou `reverse-design-backend/`) : fichiers ajoutés ou modifiés (`changedFiles`), supprimés (`deletedFiles`) et constats dont la preuve est touchée (`impacted`). Compare à la révision Git auditée si elle est connue, sinon aux dates des fichiers.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'directory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du dossier reverse-spec/ ou reverse-design-backend/.',
          },
          'repositoryDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Chemin absolu du code source (par défaut : recherché dans les dossiers parents de l’audit).',
          },
        },
        'required': <String>['directory'],
      },
    ),
    VibeToolDeclaration(
      name: 'list_saved_reverse_imports',
      description:
          'Liste les chemins sur disque des dossiers reverse-spec/ et reverse-design-backend/ mémorisés dans le workspace (.local/reverse_import_paths.json), avec vérification existsOnDisk, cible projet/domaine et dernières options d’import.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel : "all" (défaut), "reverseSpec", "reverseDesignBackend" ou "reverseDesignFront".',
          },
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur un domaine Design.',
          },
          'projectId': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur un projet SpecForge.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'replay_reverse_import',
      description:
          'Rejoue un import Reverse Spec ou Reverse Design Backend mémorisé depuis son dossier sur disque sans aucune analyse IA, en réutilisant ses dernières options (ou en les surchargeant). Supporte dryRun: true pour prévisualiser sans écrire.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'importIdOrPath': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant d’entrée mémorisée (list_saved_reverse_imports) ou chemin disque du dossier.',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Optionnel pour lever une ambiguïté : "reverseSpec", "reverseDesignBackend" ou "reverseDesignFront".',
          },
          'dryRun': <String, Object?>{
            'type': 'boolean',
            'description': 'Si true, valide et prévisualise uniquement sans modifier le projet ni le catalogue (false par défaut).',
          },
          'conflictStrategy': <String, Object?>{
            'type': 'string',
            'description': 'Surcharge optionnelle pour Reverse Design Backend ("smartMerge", "skipExisting", "overwriteExisting").',
          },
          'targetDomainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Surcharge optionnelle du domaine cible.',
          },
          'selectedBoundedContextIds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Surcharge optionnelle des Bounded Contexts à rejouer (Reverse Spec).',
          },
          'createNewProject': <String, Object?>{
            'type': 'boolean',
            'description': 'Reverse Spec : true pour créer un nouveau projet. Par défaut, le rejeu met à jour le projet issu du dernier import.',
          },
          'targetProjectIdOrName': <String, Object?>{
            'type': 'string',
            'description': 'Reverse Spec : surcharge optionnelle du projet existant à mettre à jour.',
          },
          'backendDirectory': <String, Object?>{
            'type': 'string',
            'description': 'Dossier reverse-design-backend/ utilisé pour compléter types, descriptions, contraintes et sous-champs des attributs Spec (par défaut : le dossier voisin de reverse-spec/ s’il existe).',
          },
          'newDomainName': <String, Object?>{
            'type': 'string',
            'description': 'Reverse Design Backend : rejoue dans un nouveau domaine portant ce nom.',
          },
          'newDomainCode': <String, Object?>{
            'type': 'string',
            'description': 'Code kebab-case optionnel du nouveau domaine.',
          },
          'strictValidation': <String, Object?>{
            'type': 'boolean',
            'description': 'Refuse le rejeu si la validation relève des erreurs bloquantes (dernière valeur utilisée, sinon true).',
          },
        },
        'required': <String>['importIdOrPath'],
      },
    ),
    VibeToolDeclaration(
      name: 'sync_reverse_design_backend_directory',
      description:
          'Exporte et synchronise les 6 fichiers JSON d’un dossier reverse-design-backend/ sur disque depuis un domaine du DomainCatalog courant, en préservant les métadonnées audit/evidence/openQuestions déjà présentes.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'domainIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Identifiant, code ou nom du domaine Design à exporter (domaine actif ou unique si omis).',
          },
          'directoryPath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin cible sur disque (si omis, utilise le dernier dossier mémorisé pour ce domaine).',
          },
          'serviceIdOrCode': <String, Object?>{
            'type': 'string',
            'description': 'Filtre optionnel sur un microservice backend du domaine.',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'sync_reverse_spec_directory',
      description:
          'Synchronise incrémentalement un dossier reverse-spec/ sur disque depuis le projet Spec actif et DomainCatalog (règles RG-xxx, objets métier, lexique) tout en préservant les evidence, coverage et openQuestions d’origine.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'directoryPath': <String, Object?>{
            'type': 'string',
            'description': 'Chemin du dossier reverse-spec/ (si omis, utilise le dossier mémorisé du projet actif).',
          },
          'targetRuleCodes': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Limite la sync à certains codes RG-xxx (toutes si omis).',
          },
          'syncObjects': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise aussi les objets métier (true par défaut).',
          },
          'syncGlossary': <String, Object?>{
            'type': 'boolean',
            'description': 'Synchronise aussi bdd/glossary.json depuis le lexique projet (true par défaut).',
          },
          'createIfMissing': <String, Object?>{
            'type': 'boolean',
            'description': 'Initialise une structure reverse-spec/ minimale si le dossier n’existe pas encore (false par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'list_moderation_queue',
      description:
          'Consulte la file de modération Reverse Spec / Reverse Design / IA du projet actif (niveau projet + feature active ou toutes features) et/ou du catalogue Design.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'target': <String, Object?>{
            'type': 'string',
            'description': 'Périmètre : "all" (défaut), "project" ou "design".',
          },
          'status': <String, Object?>{
            'type': 'string',
            'description': 'Filtre statut : "pendingReview", "approved", "rejected", ou "all".',
          },
          'origin': <String, Object?>{
            'type': 'string',
            'description': 'Filtre origine : "reverseSpec", "reverseDesign", "ai", ou "all".',
          },
          'kind': <String, Object?>{
            'type': 'string',
            'description': 'Filtre catégorie ReverseSpecArtifactKind (ex. "businessRule", "contractEntry", "inboundEndpoint").',
          },
          'allFeatures': <String, Object?>{
            'type': 'boolean',
            'description': 'Inclut toutes les features du projet au lieu de la seule feature active (false par défaut).',
          },
          'summaryOnly': <String, Object?>{
            'type': 'boolean',
            'description': 'Retourne uniquement les compteurs, sans le détail des artefacts (false par défaut). À préférer pour un compte-rendu.',
          },
          'includeEvidence': <String, Object?>{
            'type': 'boolean',
            'description': 'Joint les références de preuves (`evidenceRefs`) à chaque artefact (false par défaut).',
          },
          'limit': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre maximal d’artefacts retournés (100 par défaut, 500 maximum).',
          },
          'offset': <String, Object?>{
            'type': 'integer',
            'description': 'Nombre d’artefacts à ignorer pour lire la page suivante (0 par défaut).',
          },
        },
      },
    ),
    VibeToolDeclaration(
      name: 'moderate_reverse_spec_artifacts',
      description:
          'Modère un ou plusieurs artefacts importés (ou générés par IA) dans le projet actif ou le catalogue Design : approve, reject, dismiss, approveAllForKinds ou clearApprovedForKinds.',
      parametersSchema: <String, Object?>{
        'type': 'object',
        'properties': <String, Object?>{
          'target': <String, Object?>{
            'type': 'string',
            'description': 'Registre ciblé : "project" ou "design".',
          },
          'action': <String, Object?>{
            'type': 'string',
            'description': 'Action : "approve", "reject", "dismiss", "approveAllForKinds", "clearApprovedForKinds".',
          },
          'items': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{
              'type': 'object',
              'properties': <String, Object?>{
                'kind': <String, Object?>{'type': 'string'},
                'artifactId': <String, Object?>{'type': 'string'},
                'featureId': <String, Object?>{
                  'type': 'string',
                  'description': 'Feature concernée (`featureId` de list_moderation_queue), requise si l’artefact figure dans plusieurs features.',
                },
              },
              'required': <String>['kind', 'artifactId'],
            },
            'description': 'Artefacts ciblés pour approve/reject/dismiss.',
          },
          'kinds': <String, Object?>{
            'type': 'array',
            'items': <String, Object?>{'type': 'string'},
            'description': 'Catégories ReverseSpecArtifactKind ciblées pour approveAllForKinds / clearApprovedForKinds.',
          },
          'allFeatures': <String, Object?>{
            'type': 'boolean',
            'description': 'Applique approveAllForKinds / clearApprovedForKinds à toutes les features (false par défaut : feature active).',
          },
          'reviewerNote': <String, Object?>{
            'type': 'string',
            'description': 'Note de revue optionnelle attachée lors d’une validation ou d’un rejet.',
          },
        },
        'required': <String>['target', 'action'],
      },
    ),
  ];

  /// Enregistre les exécuteurs des outils Reverse dans [handlers].
  static void register(
    Map<String, VibeToolHandler> handlers, {
    required SpecForgeProject? Function() readProject,
    List<SpecProjectSummary> Function()? readWorkspaceProjects,
    Future<SpecForgeProject?> Function(String projectId)?
    onLoadWorkspaceProject,
    required DomainCatalog Function() readDomainCatalog,
    CompanyGlossary Function()? readCompanyGlossary,
    ReverseImportHistory Function()? readReverseImportHistory,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
    Future<SpecForgeProject> Function(SpecForgeProject imported)?
    onImportReverseSpecProject,
    Future<DomainCatalog> Function(DomainCatalog updated)?
    onImportReverseSpecDesignCatalog,
    ReverseImportApprovalController? reverseImportApprovals,
    Future<void> Function(DomainCatalog updated)? onUpdateDomainCatalog,
    String? Function()? readActiveDesignDomainId,
    void Function(String domainId)? onSelectActiveDesignDomain,
    void Function(String domainId, String? serviceId)?
    onSelectActiveDesignBackendService,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
      required ReverseSpecModerationStatus status,
      String? reviewerNote,
      String? featureId,
    })?
    onModerateProjectArtifact,
    Future<void> Function(
      Set<ReverseSpecArtifactKind> kinds, {
      bool allFeatures,
    })?
    onApproveAllProjectArtifacts,
    Future<void> Function(
      Set<ReverseSpecArtifactKind> kinds, {
      bool allFeatures,
    })?
    onClearApprovedProjectArtifacts,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
      String? featureId,
    })?
    onDismissProjectArtifact,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
      required ReverseSpecModerationStatus status,
      String? reviewerNote,
    })?
    onModerateDesignArtifact,
    Future<void> Function(Set<ReverseSpecArtifactKind> kinds)?
    onApproveAllDesignArtifacts,
    Future<void> Function(Set<ReverseSpecArtifactKind> kinds)?
    onClearApprovedDesignArtifacts,
    Future<void> Function({
      required ReverseSpecArtifactKind kind,
      required String artifactId,
    })?
    onDismissDesignArtifact,
  }) {
    ReverseDesignFrontTools.register(
      handlers,
      readDomainCatalog: readDomainCatalog,
      onUpdateDomainCatalog: onUpdateDomainCatalog,
      readActiveDesignDomainId: readActiveDesignDomainId,
      onSelectActiveDesignDomain: onSelectActiveDesignDomain,
      onRecordReverseImport: onRecordReverseImport,
    );

    handlers['prepare_reverse_spec_audit'] = (call) async {
      if (_str(call.arguments['promptId']).isNotEmpty) {
        return _readPromptPart(call);
      }
      final catalog = readDomainCatalog();
      final glossary = readCompanyGlossary?.call() ?? CompanyGlossary.empty;
      final includeExisting = call.arguments['includeExistingContext'] != false;
      final SpecForgeProject? project;
      try {
        project = includeExisting && call.arguments['createNewProject'] != true
            ? await _resolveProject(
                _str(call.arguments['targetProjectIdOrName']),
                readProject: readProject,
                readWorkspaceProjects: readWorkspaceProjects,
                onLoadWorkspaceProject: onLoadWorkspaceProject,
              )
            : null;
      } on FormatException catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: error.message,
        );
      }
      final ctx = includeExisting
          ? collectReverseEngineeringPromptContext(
              catalog: catalog,
              companyGlossary: glossary,
              specProject: project,
            )
          : null;

      final outDir = normalizeReverseEngineeringOutputDirectory(
        _str(call.arguments['outputDirectory']),
      );
      final prompt = buildReverseEngineeringPrompt(
        repository: _str(call.arguments['repository']),
        revision: _str(call.arguments['revision']),
        outputDirectory: outDir,
        includedPaths: _str(call.arguments['includedPaths']),
        excludedPaths: _str(call.arguments['excludedPaths']),
        instructions: _str(call.arguments['instructions']),
        existingDomains: ctx?.existingDomains ?? const <String>[],
        existingCapabilities: ctx?.existingCapabilities ?? const <String>[],
        existingBoundedContexts:
            ctx?.existingBoundedContexts ?? const <String>[],
        existingSystems: ctx?.existingSystems ?? const <String>[],
        existingInitiatives: ctx?.existingInitiatives ?? const <String>[],
        existingFeatures: ctx?.existingFeatures ?? const <String>[],
        existingBusinessRules: ctx?.existingBusinessRules ?? const <String>[],
        companyGlossaryTerms: ctx?.companyGlossaryTerms ?? const <String>[],
      );

      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: ReversePromptPartStore.open(
          toolName: call.name,
          prompt: prompt,
          metadata: <String, Object?>{
            'outputDirectory': outDir,
            'expectedFiles': <String>[
              '$outDir/index.json',
              '$outDir/bounded-contexts/<slug-bc>.json',
              '$outDir/bdd/glossary.json',
              '$outDir/bdd/step-catalog.json',
              '$outDir/bdd/<slug-bc>.bdd.json',
            ],
            if (project != null)
              'contextProject': <String, Object?>{
                'id': project.id,
                'name': project.name,
              },
            'existingContextCounts': ctx == null
                ? const <String, int>{}
                : <String, int>{
                    'domains': ctx.existingDomains.length,
                    'capabilities': ctx.existingCapabilities.length,
                    'boundedContexts': ctx.existingBoundedContexts.length,
                    'systems': ctx.existingSystems.length,
                    'initiatives': ctx.existingInitiatives.length,
                    'features': ctx.existingFeatures.length,
                    'businessRules': ctx.existingBusinessRules.length,
                    'glossaryTerms': ctx.companyGlossaryTerms.length,
                  },
          },
        ),
      );
    };

    handlers['prepare_reverse_design_backend_audit'] = (call) async {
      if (_str(call.arguments['promptId']).isNotEmpty) {
        return _readPromptPart(call);
      }
      final catalog = readDomainCatalog();
      final domainRef = _str(call.arguments['domainIdOrCode']);
      final domain = domainRef.isNotEmpty
          ? _resolveDomain(catalog, domainRef)
          : _resolveDomain(catalog, readActiveDesignDomainId?.call() ?? '');
      if (domainRef.isNotEmpty && domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: _unknownDomain(catalog, domainRef),
        );
      }
      final serviceRef = _str(call.arguments['serviceIdOrCode']);
      final service = (domain != null && serviceRef.isNotEmpty)
          ? _resolveBackendService(catalog, domain.id, serviceRef)
          : null;
      if (serviceRef.isNotEmpty && service == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Service backend introuvable : "$serviceRef".',
        );
      }
      final profile = _str(call.arguments['auditProfile']).toLowerCase();
      if (!const {'', 'backend', 'bff'}.contains(profile)) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'auditProfile inconnu : "$profile". Valeurs possibles : backend, bff.',
        );
      }
      if (profile == 'bff' &&
          service != null &&
          service.kind != DomainSystemKind.bff) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              '« ${service.name} » est déclaré « ${service.kind.label} », pas BFF. '
              'Désignez le BFF, ou retirez serviceIdOrCode s’il n’existe pas encore.',
        );
      }
      final isBff = profile.isEmpty
          ? service?.kind == DomainSystemKind.bff
          : profile == 'bff';

      final includeSpec = call.arguments['includeSpecContext'] != false;
      final project = includeSpec ? readProject() : null;
      final ctx = collectReverseDesignBackendPromptContext(
        catalog: catalog,
        contextDomain: domain,
        contextService: service,
        specProject: project,
      );
      final requestedOutDir = _str(call.arguments['outputDirectory']);
      final outDir = normalizeReverseDesignBackendOutputDirectory(
        requestedOutDir.isEmpty && isBff
            ? defaultReverseDesignBffOutputDirectory
            : requestedOutDir,
      );
      final prompt = buildReverseDesignBackendPrompt(
        isBff: isBff,
        repository: _str(call.arguments['repository']),
        revision: _str(call.arguments['revision']),
        outputDirectory: outDir,
        includedPaths: _str(call.arguments['includedPaths']),
        excludedPaths: _str(call.arguments['excludedPaths']),
        instructions: _str(call.arguments['instructions']),
        targetDomainName: domain?.name ?? '',
        targetDomainCode: domain?.domainCode ?? '',
        targetServiceName: service?.name ?? '',
        targetServiceCode: service?.serviceCode ?? '',
        reverseSpecDirectory: _str(call.arguments['reverseSpecDirectory']),
        existingValueObjects: ctx.existingValueObjects,
        existingSystems: ctx.existingSystems,
        existingBoundedContexts: ctx.existingBoundedContexts,
        existingApplicationFunctions: ctx.existingApplicationFunctions,
        existingContracts: ctx.existingContracts,
        specBusinessObjects: ctx.specBusinessObjects,
        specBusinessRules: ctx.specBusinessRules,
        specLexiconTerms: ctx.specLexiconTerms,
      );

      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: ReversePromptPartStore.open(
          toolName: call.name,
          prompt: prompt,
          metadata: <String, Object?>{
            'outputDirectory': outDir,
            'auditProfile': isBff ? 'bff' : 'backend',
            if (domain != null)
              'targetDomain': <String, Object?>{
                'id': domain.id,
                'domainCode': domain.domainCode,
                'name': domain.name,
              },
            if (service != null)
              'targetService': <String, Object?>{
                'id': service.id,
                'serviceCode': service.serviceCode,
                'name': service.name,
              },
            'expectedFiles': <String>[
              '$outDir/index.json',
              '$outDir/value-objects.json',
              '$outDir/models-contracts.json',
              '$outDir/outbound-mapping.json',
              '$outDir/usecases-orchestration.json',
              '$outDir/inbound-endpoints.json',
            ],
          },
        ),
      );
    };

    handlers['validate_and_preview_reverse_spec_bundle'] = (call) async {
      try {
        final bundle = await _loadReverseSpecBundleFromArgs(call.arguments);
        final selectedIds = _resolveSelectedBcIds(
          bundle,
          call.arguments['selectedBoundedContextIds'],
        );
        final plan = ReverseSpecProjectImporter.buildDefaultPlan(
          bundle,
          selectedBoundedContextIds: selectedIds,
        );
        final validation = ReverseSpecBundleValidator.validate(
          bundle,
          selectedBoundedContextIds: selectedIds,
        );
        final targetRef = _str(call.arguments['targetProjectIdOrName']);
        final mergePreview = targetRef.isEmpty
            ? null
            : _specMergePreview(
                bundle: bundle,
                plan: plan,
                options: _parseReverseSpecImportOptions(
                  call.arguments,
                ).copyWith(createNewProject: false),
                target: await _resolveProject(
                  targetRef,
                  readProject: readProject,
                  readWorkspaceProjects: readWorkspaceProjects,
                  onLoadWorkspaceProject: onLoadWorkspaceProject,
                ),
              );
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            ..._specValidationJson(validation),
            'evidenceCheck': (await ReverseEvidenceVerifier.verifySpec(
              bundle,
              repositoryDirectory: _str(call.arguments['repositoryDirectory']),
            )).toJson(maxIssues: _maxIssues),
            'attributeCoverage': _attributeCoverageJson(bundle),
            'mergePreview': ?mergePreview,
            'sourceLocation': bundle.sourceLocation,
            'audit': <String, Object?>{
              'repository': bundle.audit.repository,
              'revision': bundle.audit.revision,
              'status': bundle.audit.status,
              'summary': bundle.audit.summary,
            },
            'openQuestionsCount': bundle.totalOpenQuestionsCount,
            'boundedContexts': [
              for (final bc in bundle.boundedContexts)
                <String, Object?>{
                  'id': bc.id,
                  'slug': bc.slug,
                  'name': bc.name,
                  'selected': selectedIds.contains(bc.id),
                  'status': bc.status,
                  'featuresCount':
                      bundle.contextFilesByBcId[bc.id]?.features.length ?? 0,
                  'businessObjectsCount':
                      bundle.contextFilesByBcId[bc.id]?.businessObjects.length ??
                      0,
                  'businessRulesCount':
                      bundle.contextFilesByBcId[bc.id]?.businessRules.length ??
                      0,
                  'bddScenariosCount':
                      bundle.bddFilesByBcId[bc.id]?.scenariosCount ?? 0,
                  'tddCasesCount':
                      bundle.bddFilesByBcId[bc.id]?.tddCasesCount ?? 0,
                },
            ],
            'defaultPlan': <String, Object?>{
              'projectName': plan.projectName,
              'initiativesCount': plan.initiatives.length,
              'featuresCount': plan.totalFeaturesCount,
              'initiatives': [
                for (final init in plan.initiatives)
                  <String, Object?>{
                    'code': init.code,
                    'name': init.name,
                    'features': [
                      for (final feat in init.features)
                        <String, Object?>{
                          'code': feat.code,
                          'name': feat.name,
                          'boundedContextIds': feat.boundedContextIds,
                        },
                    ],
                  },
              ],
            },
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Validation Reverse Spec échouée : ${_message(error)}',
        );
      }
    };

    handlers['validate_and_preview_reverse_design_backend_bundle'] = (
      call,
    ) async {
      try {
        final bundle = await _loadReverseDesignBundleFromArgs(call.arguments);
        final catalog = readDomainCatalog();
        final domainRef = _str(call.arguments['targetDomainIdOrCode']);
        final targetDomain = domainRef.isNotEmpty
            ? _resolveDomain(catalog, domainRef)
            : null;
        if (domainRef.isNotEmpty && targetDomain == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: _unknownDomain(catalog, domainRef),
          );
        }
        final options = _parseBackendImportOptions(
          call.arguments,
          resolvedDomainId: targetDomain?.id,
          resolvedServiceId: null,
        );
        final strictRefs = call.arguments['strictReferences'] != false;
        final validation = ReverseDesignBackendImporter.validateForImport(
          existing: catalog,
          bundle: bundle,
          options: options,
          strictReferences: strictRefs,
        );
        final preview = ReverseDesignBackendImporter.previewMerge(
          existing: catalog,
          bundle: bundle,
          options: options,
          referenceSpecProject: options.linkSpecOriginBaselines
              ? readProject()
              : null,
        );
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'sourceLocation': bundle.sourceLocation,
            'loaderWarnings': bundle.warnings,
            'evidenceCheck': (await ReverseEvidenceVerifier.verifyBackend(
              bundle,
              repositoryDirectory: _str(call.arguments['repositoryDirectory']),
            )).toJson(maxIssues: _maxIssues),
            ..._backendPreviewJson(bundle, validation, preview),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Validation Reverse Design Backend échouée : ${_message(error)}',
        );
      }
    };

    handlers['import_reverse_spec_bundle'] = (call) async {
      if (onImportReverseSpecProject == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Import Reverse Spec bloqué : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }
      try {
        final approvalId = _str(call.arguments['approvalId']);
        if (approvalId.isNotEmpty) {
          final ticket = reverseImportApprovals?.find(approvalId);
          if (ticket == null) {
            throw FormatException(
              'demande « $approvalId » inconnue ou trop ancienne. Vérifie le projet avant de redemander un import.',
            );
          }
          return await _awaitApproval(
            reverseImportApprovals!,
            ticket,
            callId: call.id,
            toolName: call.name,
          );
        }
        final bundle = await _loadReverseSpecBundleFromArgs(call.arguments);
        final selectedIds = _resolveSelectedBcIds(
          bundle,
          call.arguments['selectedBoundedContextIds'],
        );
        final targetRef = _str(call.arguments['targetProjectIdOrName']);
        if (targetRef.isNotEmpty && call.arguments['createNewProject'] == true) {
          throw const FormatException(
            '`createNewProject: true` et `targetProjectIdOrName` sont incompatibles : choisissez l’un des deux.',
          );
        }
        final options = _parseReverseSpecImportOptions(<String, Object?>{
          ...call.arguments,
          if (targetRef.isNotEmpty) 'createNewProject': false,
        });
        return await _executeReverseSpecImport(
          callId: call.id,
          toolName: call.name,
          bundle: bundle,
          selectedBcIds: selectedIds,
          options: options,
          strictValidation: call.arguments['strictValidation'] != false,
          customProjectName: _str(call.arguments['projectName']),
          targetProjectIdOrName: targetRef,
          readProject: readProject,
          readWorkspaceProjects: readWorkspaceProjects,
          onLoadWorkspaceProject: onLoadWorkspaceProject,
          readDomainCatalog: readDomainCatalog,
          onImportReverseSpecProject: onImportReverseSpecProject,
          onImportReverseSpecDesignCatalog: onImportReverseSpecDesignCatalog,
          onRecordReverseImport: onRecordReverseImport,
          approvals: reverseImportApprovals,
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Import Reverse Spec échoué : ${_message(error)}',
        );
      }
    };

    handlers['import_reverse_design_backend_bundle'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Import Reverse Design Backend bloqué : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }
      try {
        final bundle = await _loadReverseDesignBundleFromArgs(call.arguments);
        final catalog = readDomainCatalog();
        final domainRef = _str(call.arguments['targetDomainIdOrCode']);
        final targetDomain = domainRef.isNotEmpty
            ? _resolveDomain(catalog, domainRef)
            : null;
        if (domainRef.isNotEmpty && targetDomain == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: _unknownDomain(catalog, domainRef),
          );
        }
        final serviceRef = _str(call.arguments['targetServiceIdOrCode']);
        final targetService = (targetDomain != null && serviceRef.isNotEmpty)
            ? _resolveBackendService(catalog, targetDomain.id, serviceRef)
            : null;
        if (serviceRef.isNotEmpty && targetService == null) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Service backend cible introuvable : "$serviceRef".',
          );
        }

        final options = _parseBackendImportOptions(
          call.arguments,
          resolvedDomainId: targetDomain?.id,
          resolvedServiceId: targetService?.id,
        );
        _ensureNewDomainIsNew(catalog, bundle, options);
        return await _executeReverseDesignBackendImport(
          callId: call.id,
          toolName: call.name,
          bundle: bundle,
          options: options,
          strictValidation: call.arguments['strictValidation'] != false,
          strictReferences: call.arguments['strictReferences'] != false,
          readProject: readProject,
          readDomainCatalog: readDomainCatalog,
          onUpdateDomainCatalog: onUpdateDomainCatalog,
          onSelectActiveDesignDomain: onSelectActiveDesignDomain,
          onSelectActiveDesignBackendService:
              onSelectActiveDesignBackendService,
          onRecordReverseImport: onRecordReverseImport,
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Import Reverse Design Backend échoué : ${_message(error)}',
        );
      }
    };

    handlers['list_changes_since_reverse_audit'] = (call) async {
      try {
        final directory = _str(call.arguments['directory']);
        final repository = _str(call.arguments['repositoryDirectory']);
        final sep = Platform.pathSeparator;
        final isBackend =
            File('$directory${sep}models-contracts.json').existsSync() ||
            File('$directory${sep}value-objects.json').existsSync();
        final isFront =
            !isBackend &&
            File(
              '$directory$sep${ReverseDesignFrontBundleLoader.screensFileName}',
            ).existsSync();
        final ReverseChangeReport report;
        if (isFront) {
          final bundle = await ReverseDesignFrontBundleLoader.loadFromPath(
            directory,
          );
          report = await ReverseChangeDetector.detect(
            citations: ReverseEvidenceVerifier.frontCitations(bundle),
            sourceLocation: bundle.sourceLocation,
            repositoryDirectory: repository,
            revision: bundle.revision,
            generatedAt: bundle.generatedAt,
          );
        } else if (isBackend) {
          final bundle = await ReverseDesignBackendBundleLoader.loadFromPath(
            directory,
          );
          report = await ReverseChangeDetector.detect(
            citations: ReverseEvidenceVerifier.backendCitations(bundle),
            sourceLocation: bundle.sourceLocation,
            repositoryDirectory: repository,
            revision: bundle.audit.revision,
            generatedAt: bundle.audit.generatedAt,
          );
        } else {
          final bundle = await ReverseSpecBundleLoader.loadFromPath(
            directory,
            useBackend: false,
          );
          report = await ReverseChangeDetector.detect(
            citations: ReverseEvidenceVerifier.specCitations(bundle),
            sourceLocation: bundle.sourceLocation,
            repositoryDirectory: repository,
            revision: bundle.audit.revision,
            generatedAt: bundle.audit.generatedAt,
          );
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'kind': isFront
                ? 'reverseDesignFront'
                : (isBackend ? 'reverseDesignBackend' : 'reverseSpec'),
            ...report.toJson(),
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Recherche des changements impossible : ${_message(error)}',
        );
      }
    };

    handlers['compare_reverse_spec_backend_objects'] = (call) async {
      try {
        final spec = await ReverseSpecBundleLoader.loadFromPath(
          _str(call.arguments['specDirectory']),
          useBackend: false,
        );
        final backend = await ReverseDesignBackendBundleLoader.loadFromPath(
          _str(call.arguments['backendDirectory']),
        );
        final report = ReverseObjectGapAnalyzer.compare(spec, backend);
        final inconsistencies = ReverseConsistencyAnalyzer.compare(
          spec,
          backend,
        );
        final limit = _int(
          call.arguments['limit'],
          fallback: 100,
        ).clamp(1, 500);
        final offset = _int(call.arguments['offset'], fallback: 0);
        final page = report.gaps.skip(offset).take(limit).toList();
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'comparedCount': report.comparedCount,
            'matchedCount': report.matchedCount,
            'gapsCount': report.gaps.length,
            'ignoredContractsCount': report.ignoredContractsCount,
            'gaps': [for (final gap in page) gap.toJson()],
            if (offset + page.length < report.gaps.length)
              'nextOffset': offset + page.length,
            'excluded': [
              for (final e in report.excluded)
                <String, Object?>{
                  'technicalName': e.technicalName,
                  'reason': e.reason,
                },
            ],
            'specOnly': report.specOnly,
            'embedded': report.embedded,
            if (offset == 0) ...{
              'inconsistenciesCount': inconsistencies.length,
              'inconsistencies': [
                for (final i in inconsistencies.take(_maxIssues)) i.toJson(),
              ],
            },
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Comparaison Spec ↔ Backend échouée : ${_message(error)}',
        );
      }
    };

    handlers['list_saved_reverse_imports'] = (call) async {
      final history = readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
      final kindRaw = _str(call.arguments['kind']).toLowerCase();
      final domainRef = _str(call.arguments['domainIdOrCode']);
      final projectFilter = _str(call.arguments['projectId']);
      final catalog = readDomainCatalog();
      final resolvedDomain = domainRef.isNotEmpty
          ? _resolveDomain(catalog, domainRef)
          : null;

      final filtered = history.entries.where((e) {
        if (kindRaw == 'reversespec' || kindRaw == 'reverse_spec') {
          if (e.kind != ReverseImportKind.reverseSpec) return false;
        } else if (kindRaw == 'reversedesignbackend' ||
            kindRaw == 'reverse_design_backend' ||
            kindRaw == 'backend') {
          if (e.kind != ReverseImportKind.reverseDesignBackend) return false;
        } else if (kindRaw == 'reversedesignfront' ||
            kindRaw == 'reverse_design_front' ||
            kindRaw == 'front') {
          if (e.kind != ReverseImportKind.reverseDesignFront) return false;
        }
        if (domainRef.isNotEmpty) {
          final targetId = resolvedDomain?.id ?? domainRef;
          if (e.domainId != targetId) return false;
        }
        if (projectFilter.isNotEmpty && e.projectId != projectFilter) {
          return false;
        }
        return true;
      }).toList(growable: false);

      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'count': filtered.length,
          'entries': [
            for (final e in filtered)
              <String, Object?>{
                ...e.toJson(),
                'existsOnDisk': e.existsOnDisk,
              },
          ],
        },
      );
    };

    handlers['replay_reverse_import'] = (call) async {
      final idOrPath = _str(call.arguments['importIdOrPath']);
      if (idOrPath.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "importIdOrPath" obligatoire.',
        );
      }
      final kindFilter = _str(call.arguments['kind']).isEmpty
          ? null
          : ReverseImportKind.fromJson(_str(call.arguments['kind']));
      final history = readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
      final saved = history.findByIdOrPath(idOrPath, kind: kindFilter);
      final targetPath = saved?.directoryPath ?? idOrPath;
      final effectiveKind =
          saved?.kind ??
          kindFilter ??
          (File('$targetPath${Platform.pathSeparator}${ReverseDesignFrontBundleLoader.screensFileName}')
                  .existsSync()
              ? ReverseImportKind.reverseDesignFront
              : null) ??
          (File('$targetPath${Platform.pathSeparator}value-objects.json')
                      .existsSync() ||
                  File('$targetPath${Platform.pathSeparator}models-contracts.json')
                      .existsSync()
              ? ReverseImportKind.reverseDesignBackend
              : ReverseImportKind.reverseSpec);
      final dryRun = call.arguments['dryRun'] == true;
      if (!dryRun &&
          ((effectiveKind == ReverseImportKind.reverseSpec &&
                  onImportReverseSpecProject == null) ||
              (effectiveKind != ReverseImportKind.reverseSpec &&
                  onUpdateDomainCatalog == null))) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Rejeu bloqué : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }

      final mergedArgs = <String, Object?>{
        ...?saved?.lastOptions,
        ...call.arguments,
      };
      if (effectiveKind == ReverseImportKind.reverseDesignFront) {
        Future<VibeToolResult> execute() => ReverseDesignFrontTools.replay(
          call,
          path: targetPath,
          args: mergedArgs,
          readDomainCatalog: readDomainCatalog,
          onUpdateDomainCatalog: onUpdateDomainCatalog,
          onSelectActiveDesignDomain: onSelectActiveDesignDomain,
          onRecordReverseImport: onRecordReverseImport,
        );
        return await (reverseImportApprovals?.runExclusive(execute) ??
            execute());
      }
      final strictValidation = mergedArgs['strictValidation'] != false;

      try {
        if (effectiveKind == ReverseImportKind.reverseSpec) {
          // Un dossier mémorisé puis supprimé ne doit pas bloquer le rejeu.
          final savedBackend = _str(saved?.lastOptions['backendDirectory']);
          final requestedBackend = _str(call.arguments['backendDirectory']);
          final replayBackendDirectory = requestedBackend.isNotEmpty
              ? requestedBackend
              : (Directory(savedBackend).existsSync() ? savedBackend : '');
          final bundle = await ReverseSpecBundleLoader.loadFromPath(
            targetPath,
            backendDirectory: replayBackendDirectory,
          );
          final selectedIds = _resolveSelectedBcIds(
            bundle,
            mergedArgs['selectedBoundedContextIds'],
          );
          // Sans surcharge, le rejeu met à jour le projet issu du dernier import
          // au lieu d'en créer un second.
          final explicitTarget = _str(call.arguments['targetProjectIdOrName']);
          final wantsNewProject = call.arguments['createNewProject'] == true;
          if (wantsNewProject && explicitTarget.isNotEmpty) {
            throw const FormatException(
              '`createNewProject: true` et `targetProjectIdOrName` sont incompatibles : choisissez l’un des deux.',
            );
          }
          final targetRef = wantsNewProject
              ? ''
              : (explicitTarget.isNotEmpty
                    ? explicitTarget
                    : (saved?.projectId ?? ''));
          final options = _parseReverseSpecImportOptions(<String, Object?>{
            ...mergedArgs,
            'createNewProject':
                wantsNewProject ||
                (targetRef.isEmpty &&
                    call.arguments['createNewProject'] != false),
          });
          if (dryRun) {
            final plan = ReverseSpecProjectImporter.buildDefaultPlan(
              bundle,
              selectedBoundedContextIds: selectedIds,
            );
            final validation = ReverseSpecBundleValidator.validate(
              bundle,
              selectedBoundedContextIds: selectedIds,
            );
            return VibeToolResult(
              callId: call.id,
              name: call.name,
              data: <String, Object?>{
                'dryRun': true,
                'kind': effectiveKind.name,
                'sourceLocation': bundle.sourceLocation,
                'createNewProject': options.createNewProject,
                'initiativesCount': plan.initiatives.length,
                'featuresCount': plan.totalFeaturesCount,
                ..._specValidationJson(validation),
                'attributeCoverage': _attributeCoverageJson(bundle),
                if (!options.createNewProject)
                  'mergePreview': _specMergePreview(
                    bundle: bundle,
                    plan: plan,
                    options: options,
                    target: await _resolveProject(
                      targetRef,
                      readProject: readProject,
                      readWorkspaceProjects: readWorkspaceProjects,
                      onLoadWorkspaceProject: onLoadWorkspaceProject,
                    ),
                  ),
              },
            );
          }
          return await _executeReverseSpecImport(
            callId: call.id,
            toolName: call.name,
            bundle: bundle,
            selectedBcIds: selectedIds,
            options: options,
            strictValidation: strictValidation,
            customProjectName: _str(call.arguments['projectName']),
            targetProjectIdOrName: targetRef,
            readProject: readProject,
            readWorkspaceProjects: readWorkspaceProjects,
            onLoadWorkspaceProject: onLoadWorkspaceProject,
            readDomainCatalog: readDomainCatalog,
            onImportReverseSpecProject: onImportReverseSpecProject!,
            onImportReverseSpecDesignCatalog: onImportReverseSpecDesignCatalog,
            onRecordReverseImport: onRecordReverseImport,
            approvals: reverseImportApprovals,
          );
        } else {
          final bundle = await ReverseDesignBackendBundleLoader.loadFromPath(
            targetPath,
          );
          final catalog = readDomainCatalog();
          final explicitDomainRef = _str(call.arguments['targetDomainIdOrCode']);
          final wantsNewDomain =
              _str(call.arguments['newDomainName']).isNotEmpty ||
              _str(call.arguments['newDomainCode']).isNotEmpty;
          final domainRef = explicitDomainRef.isNotEmpty
              ? explicitDomainRef
              : (wantsNewDomain ? '' : _str(mergedArgs['targetDomainId']));
          final targetDomain = domainRef.isNotEmpty
              ? _resolveDomain(catalog, domainRef)
              : null;
          if (domainRef.isNotEmpty && targetDomain == null) {
            throw FormatException(
              '${_unknownDomain(catalog, domainRef)} Passez `newDomainName` pour rejouer dans un nouveau domaine.',
            );
          }
          final serviceRef = _str(
            mergedArgs['targetServiceIdOrCode'] ??
                mergedArgs['targetServiceId'],
          );
          final targetService =
              (targetDomain != null && serviceRef.isNotEmpty)
                  ? _resolveBackendService(catalog, targetDomain.id, serviceRef)
                  : null;
          final options = _parseBackendImportOptions(
            mergedArgs,
            resolvedDomainId: targetDomain?.id,
            resolvedServiceId: targetService?.id,
          );
          _ensureNewDomainIsNew(catalog, bundle, options);
          final strictReferences = mergedArgs['strictReferences'] != false;
          if (dryRun) {
            final validation = ReverseDesignBackendImporter.validateForImport(
              existing: catalog,
              bundle: bundle,
              options: options,
              strictReferences: strictReferences,
            );
            final preview = ReverseDesignBackendImporter.previewMerge(
              existing: catalog,
              bundle: bundle,
              options: options,
              referenceSpecProject: options.linkSpecOriginBaselines
                  ? readProject()
                  : null,
            );
            return VibeToolResult(
              callId: call.id,
              name: call.name,
              data: <String, Object?>{
                'dryRun': true,
                'kind': effectiveKind.name,
                'sourceLocation': bundle.sourceLocation,
                'targetDomainCode': ?targetDomain?.domainCode,
                'conflictStrategy': options.effectiveConflictStrategy.name,
                ..._backendPreviewJson(bundle, validation, preview),
              },
            );
          }
          Future<VibeToolResult> execute() => _executeReverseDesignBackendImport(
            callId: call.id,
            toolName: call.name,
            bundle: bundle,
            options: options,
            strictValidation: strictValidation,
            strictReferences: strictReferences,
            readProject: readProject,
            readDomainCatalog: readDomainCatalog,
            onUpdateDomainCatalog: onUpdateDomainCatalog!,
            onSelectActiveDesignDomain: onSelectActiveDesignDomain,
            onSelectActiveDesignBackendService:
                onSelectActiveDesignBackendService,
            onRecordReverseImport: onRecordReverseImport,
          );
          return await (reverseImportApprovals?.runExclusive(execute) ??
              execute());
        }
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Rejeu d’import échoué : ${_message(error)}',
        );
      }
    };

    handlers['sync_reverse_design_backend_directory'] = (call) async {
      if (onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Synchronisation disque bloquée : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }
      final catalog = readDomainCatalog();
      final domainRef = _str(call.arguments['domainIdOrCode']);
      final domain = domainRef.isNotEmpty
          ? _resolveDomain(catalog, domainRef)
          : (_resolveDomain(catalog, readActiveDesignDomainId?.call() ?? '') ??
                (catalog.domains.length == 1 ? catalog.domains.first : null));
      if (domain == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: domainRef.isEmpty
              ? 'Aucun domaine Design actif ou sélectionné.'
              : 'Domaine introuvable : "$domainRef".',
        );
      }

      final serviceRef = _str(call.arguments['serviceIdOrCode']);
      final service = serviceRef.isNotEmpty
          ? _resolveBackendService(catalog, domain.id, serviceRef)
          : null;
      if (serviceRef.isNotEmpty && service == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Service backend introuvable : "$serviceRef".',
        );
      }

      final history = readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
      var dirPath = _str(call.arguments['directoryPath']);
      if (dirPath.isEmpty) {
        dirPath = history
            .entriesForDomain(domain.id)
            .where((e) => e.kind == ReverseImportKind.reverseDesignBackend)
            .firstOrNull
            ?.effectiveDirectoryPath ??
            '';
      }
      if (dirPath.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Aucun directoryPath fourni et aucun dossier reverse-design-backend/ mémorisé pour le domaine « ${domain.name} ».',
        );
      }

      try {
        final res = await ReverseDesignBackendExporter.writeToDirectory(
          directoryPath: dirPath,
          catalog: catalog,
          domain: domain,
          serviceIdFilter: service?.id,
          referenceSpecProject: readProject(),
        );
        final previous = history.findByIdOrPath(
          res.directoryPath,
          kind: ReverseImportKind.reverseDesignBackend,
        );
        final savedEntry = SavedReverseImportEntry.tryBuildFromDisk(
          kind: ReverseImportKind.reverseDesignBackend,
          sourceLocation: res.directoryPath,
          label: domain.name,
          projectId: readProject()?.id ?? previous?.projectId,
          projectName: readProject()?.name ?? previous?.projectName,
          domainId: domain.id,
          domainName: domain.name,
          serviceId: service?.id,
          lastOptions: <String, Object?>{
            for (final option
                in (previous?.lastOptions ?? const <String, Object?>{}).entries)
              if (option.key != 'targetServiceId') option.key: option.value,
            'targetDomainId': domain.id,
            if (service != null) 'targetServiceId': service.id,
          },
        );
        if (savedEntry != null && onRecordReverseImport != null) {
          await onRecordReverseImport(savedEntry);
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'directoryPath': res.directoryPath,
            'domainId': res.domainId,
            'domainCode': res.domainCode,
            'writtenFiles': res.writtenFiles,
            'counts': <String, int>{
              'valueObjects': res.valueObjectsCount,
              'contracts': res.contractsCount,
              'outboundCalls': res.outboundCallsCount,
              'useCases': res.useCasesCount,
              'sagas': res.sagasCount,
              'inboundEndpoints': res.inboundEndpointsCount,
            },
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Export/sync reverse-design-backend échoué : $error',
        );
      }
    };

    handlers['sync_reverse_spec_directory'] = (call) async {
      if (onImportReverseSpecProject == null && onUpdateDomainCatalog == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Synchronisation disque bloquée : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }
      final project = readProject();
      if (project == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Aucun projet Spec actif.',
        );
      }
      final history = readReverseImportHistory?.call() ?? ReverseImportHistory.empty;
      var dirPath = _str(call.arguments['directoryPath']);
      if (dirPath.isEmpty) {
        dirPath = history
            .entriesForProject(project.id)
            .where((e) => e.kind == ReverseImportKind.reverseSpec)
            .firstOrNull
            ?.effectiveDirectoryPath ??
            '';
      }
      if (dirPath.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Aucun directoryPath fourni et aucun dossier reverse-spec/ mémorisé pour le projet « ${project.name} ».',
        );
      }

      try {
        final rawRules = call.arguments['targetRuleCodes'];
        final ruleCodes = <String>{
          if (rawRules is List)
            for (final item in rawRules)
              if (item is String && item.trim().isNotEmpty) item.trim(),
        };
        final res = await ReverseSpecDiskSyncService.syncDirectory(
          directoryPath: dirPath,
          project: project,
          catalog: readDomainCatalog(),
          targetRuleCodes: ruleCodes,
          syncObjects: call.arguments['syncObjects'] != false,
          syncGlossary: call.arguments['syncGlossary'] != false,
          createIfMissing: call.arguments['createIfMissing'] == true,
        );
        final previous = history.findByIdOrPath(
          res.directoryPath,
          kind: ReverseImportKind.reverseSpec,
        );
        final savedEntry = SavedReverseImportEntry.tryBuildFromDisk(
          kind: ReverseImportKind.reverseSpec,
          sourceLocation: res.directoryPath,
          label: project.name,
          projectId: project.id,
          projectName: project.name,
          domainId: previous?.domainId,
          domainName: previous?.domainName,
          lastOptions: previous?.lastOptions ?? const <String, Object?>{},
        );
        if (savedEntry != null && onRecordReverseImport != null) {
          await onRecordReverseImport(savedEntry);
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'directoryPath': res.directoryPath,
            'updatedFiles': res.updatedFiles,
            'rulesAdded': res.rulesAdded,
            'rulesUpdated': res.rulesUpdated,
            'rulesRemoved': res.rulesRemoved,
            'objectsUpdated': res.objectsUpdated,
            'glossaryTermsAdded': res.glossaryTermsAdded,
            'glossaryTermsUpdated': res.glossaryTermsUpdated,
            'warnings': res.warnings,
          },
        );
      } on Object catch (error) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Synchronisation reverse-spec échouée : $error',
        );
      }
    };

    handlers['list_moderation_queue'] = (call) async {
      final target = _str(call.arguments['target']).toLowerCase();
      final statusFilter = _str(call.arguments['status']);
      final originFilter = _str(call.arguments['origin']);
      final kindFilter = _str(call.arguments['kind']);
      final allFeatures = call.arguments['allFeatures'] == true;

      bool matchesEntry(ReverseSpecModerationEntry e) {
        if (statusFilter.isNotEmpty &&
            statusFilter.toLowerCase() != 'all' &&
            e.status.name.toLowerCase() != statusFilter.toLowerCase()) {
          return false;
        }
        if (originFilter.isNotEmpty &&
            originFilter.toLowerCase() != 'all' &&
            e.origin.name.toLowerCase() != originFilter.toLowerCase()) {
          return false;
        }
        if (kindFilter.isNotEmpty &&
            e.artifactKind.name.toLowerCase() != kindFilter.toLowerCase()) {
          return false;
        }
        return true;
      }

      final entries = <Map<String, Object?>>[];
      final summaryOnly = call.arguments['summaryOnly'] == true;
      final includeEvidence = call.arguments['includeEvidence'] == true;
      final limit = _int(call.arguments['limit'], fallback: 100).clamp(1, 500);
      final offset = _int(call.arguments['offset'], fallback: 0);
      final matchedByKind = <String, int>{};
      var matchedCount = 0;
      var pendingCount = 0;
      var approvedCount = 0;
      var rejectedCount = 0;

      void collectRegistry(
        ReverseSpecModerationRegistry reg, {
        required String scope,
        String? featureId,
        String? featureCode,
      }) {
        for (final entry in reg.entries.values) {
          if (entry.status == ReverseSpecModerationStatus.pendingReview) {
            pendingCount++;
          } else if (entry.status == ReverseSpecModerationStatus.approved) {
            approvedCount++;
          } else if (entry.status == ReverseSpecModerationStatus.rejected) {
            rejectedCount++;
          }
          if (!matchesEntry(entry)) continue;
          final kindName = entry.artifactKind.name;
          matchedByKind[kindName] = (matchedByKind[kindName] ?? 0) + 1;
          final position = matchedCount++;
          if (summaryOnly || position < offset || entries.length >= limit) {
            continue;
          }
          final json = entry.toJson();
          if (!includeEvidence) json.remove('evidenceRefs');
          entries.add(<String, Object?>{
            'scope': scope,
            'featureId': ?featureId,
            'featureCode': ?featureCode,
            ...json,
          });
        }
      }

      final project = readProject();
      if (target != 'design' && project != null) {
        collectRegistry(project.reverseSpecModeration, scope: 'project');
        if (allFeatures) {
          for (final feat in project.allFeatures) {
            collectRegistry(
              feat.reverseSpecModeration,
              scope: 'feature',
              featureId: feat.id,
              featureCode: feat.code,
            );
          }
        } else {
          collectRegistry(
            project.activeFeature.reverseSpecModeration,
            scope: 'feature',
            featureId: project.activeFeature.id,
            featureCode: project.activeFeature.code,
          );
        }
      }
      if (target != 'project') {
        collectRegistry(readDomainCatalog().reverseSpecModeration, scope: 'design');
      }

      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'totalPending': pendingCount,
          'totalApproved': approvedCount,
          'totalRejected': rejectedCount,
          'matchedCount': matchedCount,
          'matchedByKind': matchedByKind,
          if (!summaryOnly) ...<String, Object?>{
            'entries': entries,
            if (offset + entries.length < matchedCount)
              'nextOffset': offset + entries.length,
          },
        },
      );
    };

    handlers['moderate_reverse_spec_artifacts'] = (call) async {
      final target = _str(call.arguments['target']).toLowerCase();
      final action = _str(call.arguments['action']).toLowerCase();
      final note = _str(call.arguments['reviewerNote']);
      final isDesign = target == 'design';

      if (target != 'project' && target != 'design') {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "target" invalide ("project" ou "design" attendu).',
        );
      }

      final hasProjectHandlers =
          onModerateProjectArtifact != null &&
          onApproveAllProjectArtifacts != null &&
          onClearApprovedProjectArtifacts != null &&
          onDismissProjectArtifact != null;
      final hasDesignHandlers =
          onModerateDesignArtifact != null &&
          onApproveAllDesignArtifacts != null &&
          onClearApprovedDesignArtifacts != null &&
          onDismissDesignArtifact != null;
      if ((!isDesign && !hasProjectHandlers) ||
          (isDesign && !hasDesignHandlers)) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message:
              'Modération bloquée : activez l’interrupteur « Automatisation Reverse Spec & Backend » dans MCP.',
        );
      }

      if (!isDesign && readProject() == null) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Aucun projet Spec actif pour modérer.',
        );
      }

      if (action == 'approveallforkinds' || action == 'clearapprovedforkinds') {
        final kinds = _parseArtifactKinds(call.arguments['kinds']);
        if (kinds.isEmpty) {
          return VibeToolResult.error(
            callId: call.id,
            name: call.name,
            message: 'Paramètre "kinds" requis pour $action.',
          );
        }
        final allFeatures = call.arguments['allFeatures'] == true;
        final countedStatus = action == 'approveallforkinds'
            ? ReverseSpecModerationStatus.pendingReview
            : ReverseSpecModerationStatus.approved;
        int countTargets() {
          final project = readProject();
          return [
            if (isDesign)
              readDomainCatalog().reverseSpecModeration
            else if (project != null) ...[
              project.reverseSpecModeration,
              for (final feature in project.allFeatures)
                feature.reverseSpecModeration,
            ],
          ].fold<int>(
            0,
            (sum, registry) =>
                sum +
                registry
                    .entriesForKinds(kinds)
                    .where((e) => e.status == countedStatus)
                    .length,
          );
        }

        final before = countTargets();
        if (action == 'approveallforkinds') {
          if (isDesign) {
            await onApproveAllDesignArtifacts!(kinds);
          } else {
            await onApproveAllProjectArtifacts!(kinds, allFeatures: allFeatures);
          }
        } else {
          if (isDesign) {
            await onClearApprovedDesignArtifacts!(kinds);
          } else {
            await onClearApprovedProjectArtifacts!(
              kinds,
              allFeatures: allFeatures,
            );
          }
        }
        return VibeToolResult(
          callId: call.id,
          name: call.name,
          data: <String, Object?>{
            'target': target,
            'action': action,
            'kinds': [for (final k in kinds) k.name],
            'processedCount': before - countTargets(),
            'ok': true,
          },
        );
      }

      final rawItems = call.arguments['items'];
      if (rawItems is! List || rawItems.isEmpty) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Paramètre "items" [{kind, artifactId}] requis pour $action.',
        );
      }

      if (!const <String>{'approve', 'reject', 'dismiss'}.contains(action)) {
        return VibeToolResult.error(
          callId: call.id,
          name: call.name,
          message: 'Action de modération inconnue : "$action".',
        );
      }

      var processed = 0;
      final skipped = <Map<String, Object?>>[];
      for (final raw in rawItems) {
        void skip(String reason) => skipped.add(<String, Object?>{
          if (raw is Map) 'kind': raw['kind'] ?? raw['artifactKind'],
          if (raw is Map) 'artifactId': raw['artifactId'],
          'reason': reason,
        });
        if (raw is! Map) {
          skip('Élément invalide : objet {kind, artifactId} attendu.');
          continue;
        }
        // `artifactKind` est le nom du champ renvoyé par list_moderation_queue.
        final kind = _parseSingleKind(
          _str(raw['kind'] ?? raw['artifactKind']),
        );
        final artifactId = _str(raw['artifactId']);
        if (kind == null || artifactId.isEmpty) {
          skip('`kind` inconnu ou `artifactId` manquant.');
          continue;
        }

        String? featureId;
        if (isDesign) {
          if (readDomainCatalog().reverseSpecModeration.entryFor(
                kind,
                artifactId,
              ) ==
              null) {
            skip('Artefact absent de la file de modération Design.');
            continue;
          }
        } else {
          final project = readProject()!;
          final featureRef = _str(raw['featureId']);
          final features = [
            for (final feature in project.allFeatures)
              if ((featureRef.isEmpty ||
                      feature.id == featureRef ||
                      feature.code == featureRef) &&
                  feature.reverseSpecModeration.entryFor(kind, artifactId) !=
                      null)
                feature,
          ];
          final inProject =
              featureRef.isEmpty &&
              project.reverseSpecModeration.entryFor(kind, artifactId) != null;
          if (features.length > 1) {
            skip(
              'Présent dans plusieurs features : précisez `featureId` parmi '
              '${features.map((f) => f.id).join(', ')}.',
            );
            continue;
          }
          if (features.isEmpty && !inProject) {
            skip('Artefact absent de la file de modération du projet.');
            continue;
          }
          featureId = inProject ? null : features.single.id;
        }

        if (action == 'dismiss') {
          if (isDesign) {
            await onDismissDesignArtifact!(kind: kind, artifactId: artifactId);
          } else {
            await onDismissProjectArtifact!(
              kind: kind,
              artifactId: artifactId,
              featureId: featureId,
            );
          }
        } else {
          final status = action == 'approve'
              ? ReverseSpecModerationStatus.approved
              : ReverseSpecModerationStatus.rejected;
          if (isDesign) {
            await onModerateDesignArtifact!(
              kind: kind,
              artifactId: artifactId,
              status: status,
              reviewerNote: note.isEmpty ? null : note,
            );
          } else {
            await onModerateProjectArtifact!(
              kind: kind,
              artifactId: artifactId,
              status: status,
              reviewerNote: note.isEmpty ? null : note,
              featureId: featureId,
            );
          }
        }
        processed++;
      }

      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: <String, Object?>{
          'target': target,
          'action': action,
          'processedCount': processed,
          if (skipped.isNotEmpty) 'skipped': skipped,
        },
      );
    };
  }

  /// Retourne une partie suivante de consignes d'audit déjà préparées.
  static VibeToolResult _readPromptPart(VibeToolCall call) {
    try {
      return VibeToolResult(
        callId: call.id,
        name: call.name,
        data: ReversePromptPartStore.read(
          toolName: call.name,
          promptId: _str(call.arguments['promptId']),
          part: _int(call.arguments['part'], fallback: 1),
        ),
      );
    } on FormatException catch (error) {
      return VibeToolResult.error(
        callId: call.id,
        name: call.name,
        message: error.message,
      );
    }
  }

  static Future<VibeToolResult> _executeReverseSpecImport({
    required String callId,
    required String toolName,
    required ReverseSpecBundle bundle,
    required Set<String> selectedBcIds,
    required ReverseSpecImportOptions options,
    required bool strictValidation,
    required String customProjectName,
    String targetProjectIdOrName = '',
    required SpecForgeProject? Function() readProject,
    List<SpecProjectSummary> Function()? readWorkspaceProjects,
    Future<SpecForgeProject?> Function(String projectId)?
    onLoadWorkspaceProject,
    required DomainCatalog Function() readDomainCatalog,
    required Future<SpecForgeProject> Function(SpecForgeProject imported)
    onImportReverseSpecProject,
    Future<DomainCatalog> Function(DomainCatalog updated)?
    onImportReverseSpecDesignCatalog,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
    ReverseImportApprovalController? approvals,
  }) async {
    final validation = ReverseSpecBundleValidator.validate(
      bundle,
      selectedBoundedContextIds: selectedBcIds,
    );
    if (strictValidation && validation.hasErrors) {
      return VibeToolResult(
        callId: callId,
        name: toolName,
        isError: true,
        data: <String, Object?>{
          'error':
              'Validation échouée : ${validation.errors.length} erreur(s) bloquante(s). Corrigez les fichiers, ou passez `strictValidation: false` pour importer malgré tout.',
          ..._specValidationJson(validation),
        },
      );
    }
    var plan = ReverseSpecProjectImporter.buildDefaultPlan(
      bundle,
      selectedBoundedContextIds: selectedBcIds,
    );
    if (customProjectName.isNotEmpty) {
      plan = plan.copyWith(projectName: customProjectName);
    }
    Future<SpecForgeProject?> resolveTarget() async => options.createNewProject
        ? null
        : await _resolveProject(
            targetProjectIdOrName,
            readProject: readProject,
            readWorkspaceProjects: readWorkspaceProjects,
            onLoadWorkspaceProject: onLoadWorkspaceProject,
          );

    Future<Map<String, Object?>> persist(
      ReverseSpecImportOptions options,
    ) async {
      // Relire la cible : elle a pu changer pendant l'attente de la décision.
      final existingProject = await resolveTarget();
      final result = ReverseSpecProjectImporter.buildProject(
        bundle: bundle,
        plan: plan,
        options: options,
        existingProject: existingProject,
      );
      final persisted = await onImportReverseSpecProject(result.project);

      ReverseSpecDesignImportStats? designStats;
      var effectiveCatalog = readDomainCatalog();
      if (options.importDesignCatalog && onImportReverseSpecDesignCatalog != null) {
        final designResult = ReverseSpecDesignImporter.mergeIntoCatalog(
          existing: effectiveCatalog,
          bundle: bundle,
          selectedBoundedContextIds: selectedBcIds,
          importInboundEndpoints: options.importInboundEndpoints,
        );
        designStats = designResult.stats;
        if (designResult.hasChanges) {
          effectiveCatalog = await onImportReverseSpecDesignCatalog(
            designResult.catalog,
          );
        }
      }

      // Résoudre les domaines Design correspondant aux Bounded Contexts importés
      final touchedDomainIds = <String>{};
      for (final bc in bundle.boundedContexts) {
        if (!selectedBcIds.contains(bc.id)) continue;
        final matchedBc = effectiveCatalog.boundedContexts
            .where(
              (existing) =>
                  existing.id == bc.id ||
                  existing.code.toLowerCase() == bc.slug.toLowerCase() ||
                  existing.name.trim().toLowerCase() ==
                      bc.name.trim().toLowerCase(),
            )
            .firstOrNull;
        if (matchedBc != null) touchedDomainIds.add(matchedBc.domainId);
      }
      final designDomains = <FunctionalDomain>[
        for (final d in effectiveCatalog.domains)
          if (touchedDomainIds.contains(d.id)) d,
      ];
      final primaryDomainId = designDomains.firstOrNull?.id;
      final primaryDomainCode = designDomains.firstOrNull?.domainCode;

      final savedEntry = SavedReverseImportEntry.tryBuildFromDisk(
        kind: ReverseImportKind.reverseSpec,
        sourceLocation: bundle.sourceLocation,
        label: persisted.name,
        projectId: persisted.id,
        projectName: persisted.name,
        domainId: primaryDomainId,
        lastOptions: <String, Object?>{
          'selectedBoundedContextIds': selectedBcIds.toList()..sort(),
          ...options.toReplayOptions(),
          'strictValidation': strictValidation,
          'backendDirectory': ?bundle.backend?.sourceLocation,
        },
      );
      if (savedEntry != null && onRecordReverseImport != null) {
        await onRecordReverseImport(savedEntry);
      }

      return <String, Object?>{
        'projectId': persisted.id,
        'projectName': persisted.name,
        'savedDiskPath': savedEntry?.directoryPath,
        'primaryDesignDomainCode': ?primaryDomainCode,
        'designDomains': [
          for (final d in designDomains)
            <String, Object?>{
              'id': d.id,
              'domainCode': d.domainCode,
              'name': d.name,
            },
        ],
        'stats': <String, Object?>{
          'initiativesCount': result.stats.initiativesCount,
          'featuresCount': result.stats.featuresCount,
          'mergedInitiativesCount': result.stats.mergedInitiativesCount,
          'mergedFeaturesCount': result.stats.mergedFeaturesCount,
          'businessObjectsCount': result.stats.businessObjectsCount,
          'businessRulesCount': result.stats.businessRulesCount,
          'requirementsCount': result.stats.requirementsCount,
          'gherkinScenariosCount': result.stats.gherkinScenariosCount,
          'qaFixturesCount': result.stats.qaFixturesCount,
          'qaFixturesSkippedCount': result.stats.qaFixturesSkippedCount,
          'tddExistingCasesCount': result.stats.tddExistingCasesCount,
          'tddMissingCasesCount': result.stats.tddMissingCasesCount,
          'moderationPendingCount': result.stats.moderationPendingCount,
        },
        if (result.stats.divergentRuleCodes.isNotEmpty)
          'divergentRuleCodes': result.stats.divergentRuleCodes,
        ..._objectNotesJson(result.stats),
        'attributeCoverage': _attributeCoverageJson(bundle),
        if (validation.errors.isNotEmpty || validation.warnings.isNotEmpty)
          'validation': _specValidationJson(validation),
        if (designStats != null)
          'designStats': <String, Object?>{
            'totalAdded': designStats.totalAdded,
            'domainsAdded': designStats.domainsAdded,
            'capabilitiesAdded': designStats.capabilitiesAdded,
            'boundedContextsAdded': designStats.boundedContextsAdded,
            'systemsAdded': designStats.systemsAdded,
            'c4ContainersAdded': designStats.c4ContainersAdded,
          },
      };
    }

    if (approvals == null) {
      return VibeToolResult(
        callId: callId,
        name: toolName,
        data: await persist(options),
      );
    }
    final existingProject = await resolveTarget();
    if (!approvals.hasHost) {
      throw const FormatException(
        'aucune fenêtre SpecForge ne peut afficher la demande de confirmation. Ouvrez SpecForge, ou désactivez « Confirmer les imports Reverse Spec » dans la vue MCP.',
      );
    }
    return _awaitApproval(
      approvals,
      approvals.submit(
        bundle: bundle,
        plan: plan,
        options: options,
        existingProject: existingProject,
        onAccepted: persist,
      ),
      callId: callId,
      toolName: toolName,
    );
  }

  /// Attend la décision de l'utilisateur sur [ticket] et la traduit pour l'IA.
  static Future<VibeToolResult> _awaitApproval(
    ReverseImportApprovalController approvals,
    ReverseImportApprovalTicket ticket, {
    required String callId,
    required String toolName,
  }) async {
    final outcome = await approvals.waitFor(ticket);
    VibeToolResult refused(String status, String message) => VibeToolResult(
      callId: callId,
      name: toolName,
      isError: true,
      data: <String, Object?>{
        'error': message,
        'imported': false,
        'approvalStatus': status,
      },
    );
    if (outcome == null) {
      final accepted = ticket.status == ReverseImportApprovalStatus.accepted;
      return VibeToolResult(
        callId: callId,
        name: toolName,
        data: <String, Object?>{
          'imported': false,
          'approvalStatus': accepted ? 'importing' : 'awaitingUserApproval',
          'approvalId': ticket.id,
          'expiresAt': ticket.expiresAt.toIso8601String(),
          'instruction': accepted
              ? 'Import accepté et en cours. Rappelle `import_reverse_spec_bundle` avec seulement `approvalId` pour obtenir le résultat.'
              : 'L’utilisateur doit accepter ou refuser l’import dans la fenêtre SpecForge. Préviens-le, puis rappelle `import_reverse_spec_bundle` avec seulement `approvalId`. Ne relance pas un nouvel import.',
        },
      );
    }
    switch (outcome.status) {
      case ReverseImportApprovalStatus.accepted:
        if (outcome.error case final error?) {
          return refused('failed', 'Import accepté, mais échoué : ${_message(error)}');
        }
        return VibeToolResult(
          callId: callId,
          name: toolName,
          data: <String, Object?>{
            'imported': true,
            'approvalStatus': 'accepted',
            ...outcome.data,
          },
        );
      case ReverseImportApprovalStatus.rejected:
        ReverseEvidenceReport? evidence;
        try {
          evidence = await ReverseEvidenceVerifier.verifySpec(ticket.bundle);
        } on Object {
          // Le refus prime : le rapport se limite alors à la validation.
        }
        return VibeToolResult(
          callId: callId,
          name: toolName,
          isError: true,
          data: <String, Object?>{
            'error':
                'Import refusé par l’utilisateur : rien n’a été enregistré. Corrige l’audit selon `userComment` et `correctionReport`, puis redemande l’import. Sans indication, demande-lui ce qu’il attend.',
            'imported': false,
            'approvalStatus': 'rejected',
            if (outcome.comment.isNotEmpty) 'userComment': outcome.comment,
            'correctionReport': buildReverseSpecCorrectionReport(
              ticket.bundle,
              validation: ReverseSpecBundleValidator.validate(
                ticket.bundle,
                selectedBoundedContextIds: ticket.plan.selectedBoundedContextIds
                    .toSet(),
              ),
              evidence: evidence,
            ),
          },
        );
      case ReverseImportApprovalStatus.superseded:
        return refused(
          'superseded',
          'Demande remplacée par un import plus récent du même audit : suis cette nouvelle demande.',
        );
      case ReverseImportApprovalStatus.expired:
      case ReverseImportApprovalStatus.pending:
        return refused(
          'expired',
          'Import annulé : l’utilisateur n’a pas répondu à temps. Rien n’a été enregistré ; demande-lui avant de relancer.',
        );
    }
  }

  static Future<VibeToolResult> _executeReverseDesignBackendImport({
    required String callId,
    required String toolName,
    required ReverseDesignBackendBundle bundle,
    required ReverseDesignBackendImportOptions options,
    required bool strictValidation,
    required bool strictReferences,
    required SpecForgeProject? Function() readProject,
    required DomainCatalog Function() readDomainCatalog,
    required Future<void> Function(DomainCatalog updated) onUpdateDomainCatalog,
    void Function(String domainId)? onSelectActiveDesignDomain,
    void Function(String domainId, String? serviceId)?
    onSelectActiveDesignBackendService,
    Future<void> Function(SavedReverseImportEntry entry)? onRecordReverseImport,
  }) async {
    final catalog = readDomainCatalog();
    final validation = ReverseDesignBackendImporter.validateForImport(
      existing: catalog,
      bundle: bundle,
      options: options,
      strictReferences: strictReferences,
    );
    if (strictValidation && validation.hasErrors) {
      return VibeToolResult(
        callId: callId,
        name: toolName,
        isError: true,
        data: <String, Object?>{
          'error':
              'Validation échouée : ${validation.errors.length} erreur(s) bloquante(s).',
          'errors': [
            for (final err in validation.errors)
              <String, Object?>{
                'category': err.category.name,
                'path': err.path,
                'message': err.message,
                'formatted': err.format(),
              },
          ],
        },
      );
    }

    final result = ReverseDesignBackendImporter.mergeIntoCatalog(
      existing: catalog,
      bundle: bundle,
      options: options,
      referenceSpecProject: options.linkSpecOriginBaselines
          ? readProject()
          : null,
      strictReferences: strictReferences,
    );
    await onUpdateDomainCatalog(result.catalog);
    onSelectActiveDesignDomain?.call(result.domainId);
    final effectiveServiceId = result.resolvedServiceId ?? options.targetServiceId;
    if (effectiveServiceId != null) {
      onSelectActiveDesignBackendService?.call(
        result.domainId,
        effectiveServiceId,
      );
    }

    final savedEntry = SavedReverseImportEntry.tryBuildFromDisk(
      kind: ReverseImportKind.reverseDesignBackend,
      sourceLocation: bundle.sourceLocation,
      label: result.domainName,
      projectId: readProject()?.id,
      projectName: readProject()?.name,
      domainId: result.domainId,
      domainName: result.domainName,
      serviceId: effectiveServiceId,
      lastOptions: <String, Object?>{
        'targetDomainId': result.domainId,
        'targetServiceId': ?effectiveServiceId,
        'conflictStrategy': options.effectiveConflictStrategy.name,
        'importValueObjects': options.importValueObjects,
        'importModelsContracts': options.importModelsContracts,
        'importOutboundMappings': options.importOutboundMappings,
        'importUseCaseOrchestration': options.importUseCaseOrchestration,
        'importInboundEndpoints': options.importInboundEndpoints,
        'importDetectedServices': options.importDetectedServices,
        'syncOutboundDependencies': options.syncOutboundDependencies,
        'linkSpecOriginBaselines': options.linkSpecOriginBaselines,
        'strictValidation': strictValidation,
        'strictReferences': strictReferences,
      },
    );
    if (savedEntry != null && onRecordReverseImport != null) {
      await onRecordReverseImport(savedEntry);
    }

    return VibeToolResult(
      callId: callId,
      name: toolName,
      data: <String, Object?>{
        'domainId': result.domainId,
        'domainName': result.domainName,
        'resolvedServiceId': effectiveServiceId,
        'savedDiskPath': savedEntry?.directoryPath,
        'summary': result.stats.formatCompactSummary(),
        'stats': <String, Object?>{
          'domainCreated': result.stats.domainCreated,
          'servicesCreated': result.stats.servicesCreated,
          'sharedValueObjectsImported': result.stats.sharedValueObjectsImported,
          'domainValueObjectsImported': result.stats.domainValueObjectsImported,
          'contractsImported': result.stats.contractsImported,
          'domainLayersImported': result.stats.domainLayersImported,
          'businessRulesImported': result.stats.businessRulesImported,
          'outboundCallsImported': result.stats.outboundCallsImported,
          'useCasesImported': result.stats.useCasesImported,
          'sagasImported': result.stats.sagasImported,
          'inboundEndpointsImported': result.stats.inboundEndpointsImported,
          'moderationEntriesRecorded': result.stats.moderationEntriesRecorded,
        },
        'warnings': result.warnings,
        if (result.keptDifferences.isNotEmpty) ...<String, Object?>{
          'keptDifferencesCount': result.keptDifferences.length,
          'keptDifferences': [
            for (final d in result.keptDifferences.take(_maxIssues)) d.toJson(),
          ],
          'keptDifferencesHint':
              'smartMerge a complété les champs vides mais conservé ces valeurs '
              'du Design. Présente-les à l’utilisateur et ne remplace que '
              'celles qu’il valide ; "overwriteExisting" remplace en entier '
              'tous les éléments importés.',
        },
      },
    );
  }

  static Future<ReverseSpecBundle> _loadReverseSpecBundleFromArgs(
    Map<String, Object?> args,
  ) async {
    final files = _parseFilesMap(args['files']);
    if (files != null && files.isNotEmpty) {
      final backend = await ReverseSpecBundleLoader.loadBackend(
        _str(args['backendDirectory']),
      );
      return ReverseSpecBundleLoader.loadFromInMemoryFiles(
        files,
        backend: backend.bundle,
      );
    }
    final path = _str(args['directoryOrIndexPath']);
    if (path.isEmpty) {
      throw const FormatException(
        'Fournissez "directoryOrIndexPath" ou "files".',
      );
    }
    return ReverseSpecBundleLoader.loadFromPath(
      path,
      backendDirectory: _str(args['backendDirectory']),
    );
  }

  static Future<ReverseDesignBackendBundle> _loadReverseDesignBundleFromArgs(
    Map<String, Object?> args,
  ) async {
    final files = _parseFilesMap(args['files']);
    if (files != null && files.isNotEmpty) {
      return ReverseDesignBackendBundleLoader.loadFromInMemoryFiles(files);
    }
    final path = _str(args['directoryOrFilePath']);
    if (path.isEmpty) {
      throw const FormatException(
        'Fournissez "directoryOrFilePath" ou "files".',
      );
    }
    return ReverseDesignBackendBundleLoader.loadFromPath(path);
  }

  static Map<String, String>? _parseFilesMap(Object? raw) {
    if (raw is! Map) return null;
    final out = <String, String>{};
    for (final entry in raw.entries) {
      final k = '${entry.key}'.trim();
      final v = entry.value;
      if (k.isEmpty || v == null) continue;
      out[k] = v is String ? v : jsonEncode(v);
    }
    return out;
  }

  static Set<String> _resolveSelectedBcIds(
    ReverseSpecBundle bundle,
    Object? rawSelection,
  ) {
    final allIds = {for (final bc in bundle.boundedContexts) bc.id};
    if (rawSelection is! List || rawSelection.isEmpty) return allIds;
    final requested = <String>{
      for (final item in rawSelection)
        if (item != null && '$item'.trim().isNotEmpty) '$item'.trim(),
    };
    final matched = <String>{};
    final unknown = Set<String>.of(requested);
    for (final bc in bundle.boundedContexts) {
      if (requested.contains(bc.id) || requested.contains(bc.slug)) {
        matched.add(bc.id);
        unknown
          ..remove(bc.id)
          ..remove(bc.slug);
      }
    }
    if (unknown.isNotEmpty) {
      throw FormatException(
        'Bounded Context(s) inconnu(s) : ${unknown.join(', ')}. Disponibles : ${allIds.join(', ')}.',
      );
    }
    return matched;
  }

  /// Résout le projet [ref] (identifiant, dossier ou nom), ou le projet actif
  /// si [ref] est vide. Lève une [FormatException] si [ref] est introuvable.
  static Future<SpecForgeProject?> _resolveProject(
    String ref, {
    required SpecForgeProject? Function() readProject,
    List<SpecProjectSummary> Function()? readWorkspaceProjects,
    Future<SpecForgeProject?> Function(String projectId)?
    onLoadWorkspaceProject,
  }) async {
    final active = readProject();
    if (ref.isEmpty || active?.id == ref) return active;
    final lower = ref.toLowerCase();
    final summaries =
        readWorkspaceProjects?.call() ?? const <SpecProjectSummary>[];
    final byId = summaries
        .where((s) => s.id == ref || s.folderName == ref)
        .toList(growable: false);
    final matches = byId.isNotEmpty
        ? byId
        : summaries
              .where((s) => s.name.trim().toLowerCase() == lower)
              .toList(growable: false);
    if (matches.length > 1) {
      throw FormatException(
        'Plusieurs projets se nomment "$ref" : précisez l’identifiant parmi ${matches.map((s) => s.id).join(', ')}.',
      );
    }
    if (matches.isEmpty) {
      if (active != null && active.name.trim().toLowerCase() == lower) {
        return active;
      }
      throw FormatException(
        'Projet cible introuvable : "$ref". Consultez `list_workspace_projects`, ou passez `createNewProject: true`.',
      );
    }
    final id = matches.single.id;
    final project = active?.id == id
        ? active
        : await onLoadWorkspaceProject?.call(id);
    if (project == null) {
      throw FormatException('Projet cible illisible sur le disque : "$ref".');
    }
    return project;
  }

  /// Simule la fusion de [bundle] dans [target] sans rien persister.
  static Map<String, Object?> _specMergePreview({
    required ReverseSpecBundle bundle,
    required ReverseSpecImportPlan plan,
    required ReverseSpecImportOptions options,
    required SpecForgeProject? target,
  }) {
    final preview = ReverseSpecImportPreview.simulate(
      bundle: bundle,
      plan: plan,
      options: options,
      existingProject: target,
    );
    final stats = preview.stats;
    return <String, Object?>{
      'projectId': preview.projectId,
      'projectName': preview.projectName,
      'featuresMerged': stats.mergedFeaturesCount,
      'featuresAdded': stats.featuresCount - stats.mergedFeaturesCount,
      'initiativesAdded': stats.initiativesCount - stats.mergedInitiativesCount,
      'divergentRuleCodes': stats.divergentRuleCodes,
      ..._objectNotesJson(stats),
      'objectChanges': [for (final c in preview.objectChanges) c.toJson()],
    };
  }

  /// Part des attributs Spec disposant d'un type vérifié et d'une description.
  static Map<String, Object?> _attributeCoverageJson(ReverseSpecBundle bundle) {
    final coverage = ReverseSpecAttributeCatalog(bundle).coverage;
    return <String, Object?>{
      'attributes': coverage.total,
      'typed': coverage.typed,
      'described': coverage.described,
      'constrained': coverage.constrained,
      'withExamples': coverage.withExamples,
      'masked': coverage.masked,
      'backendSource': ?bundle.backend?.sourceLocation,
      if (bundle.backendNote.isNotEmpty) 'backendNote': bundle.backendNote,
    };
  }

  static Map<String, Object?> _ruleVersionJson(BusinessRuleSpec rule) =>
      <String, Object?>{
        'title': rule.title,
        'trigger': rule.trigger,
        'condition': rule.condition,
        'effect': rule.effect,
      };

  static Map<String, Object?> _objectNotesJson(ReverseSpecImportStats stats) =>
      <String, Object?>{
        if (stats.externalObjectLinksCount > 0)
          'externalObjectLinksCount': stats.externalObjectLinksCount,
        if (stats.attachedObjectNames.isNotEmpty)
          'attachedObjectNames': stats.attachedObjectNames,
        if (stats.foldedObjects.isNotEmpty)
          'foldedObjects': stats.foldedObjects,
        if (stats.keptFoldableObjects.isNotEmpty)
          'keptFoldableObjects': stats.keptFoldableObjects,
        if (stats.ruleDivergences.isNotEmpty)
          'ruleDivergences': [
            for (final d in stats.ruleDivergences.take(_maxIssues))
              <String, Object?>{
                'code': d.current.code,
                'feature': d.featureName,
                'kept': d.accepted ? 'audit' : 'project',
                'project': _ruleVersionJson(d.current),
                'audit': _ruleVersionJson(d.audited),
              },
          ],
        if (stats.keptDifferences.isNotEmpty) ...<String, Object?>{
          'keptDifferencesCount': stats.keptDifferences.length,
          'keptDifferences': [
            for (final d in stats.keptDifferences.take(_maxIssues)) d.toJson(),
          ],
        },
        if (stats.absentFromAudit.isNotEmpty)
          'absentFromAudit': stats.absentFromAudit,
      };

  static Map<String, Object?> _specValidationJson(
    ReverseSpecValidationReport report,
  ) => <String, Object?>{
    'valid': !report.hasErrors,
    'errorsCount': report.errors.length,
    'errors': [for (final e in report.errors.take(_maxIssues)) e.toJson()],
    'warningsCount': report.warnings.length,
    'warnings': [for (final w in report.warnings.take(_maxIssues)) w.toJson()],
  };

  /// Nombre maximal d'anomalies détaillées par réponse (le total est toujours
  /// fourni) afin de borner les tokens consommés par le client IA.
  static const int _maxIssues = 100;

  /// Compte les attributs de contrats et le détail qu'ils portent, y compris
  /// les contraintes héritées du Value Object référencé.
  static Map<String, Object?> _documentationOf(
    ReverseDesignBackendBundle bundle,
  ) {
    var total = 0;
    var described = 0;
    var constrained = 0;
    var withExamples = 0;
    var masked = 0;
    final valueObjects = <String, ValueObjectSpec>{
      for (final entry in bundle.valueObjects) ...{
        entry.spec.id.toLowerCase(): entry.spec,
        entry.spec.technicalName.toLowerCase(): entry.spec,
      },
    };
    void visit(List<BusinessAttribute> attributes) {
      for (final attribute in attributes) {
        total++;
        if (attribute.description.isNotEmpty) described++;
        final own = attribute.schemaConstraints;
        final shared = valueObjects[attribute.valueObjectId.toLowerCase()];
        final inherited = shared?.schemaConstraints;
        if (hasValidationConstraint(own) ||
            (inherited != null && hasValidationConstraint(inherited))) {
          constrained++;
        }
        if (own.examples.isNotEmpty ||
            (inherited?.examples.isNotEmpty ?? false) ||
            (shared?.examples.any((e) => e.isValid) ?? false)) {
          withExamples++;
        }
        if (own.xMask != null || inherited?.xMask != null) masked++;
        visit(attribute.children);
      }
    }

    for (final contract in bundle.contracts) {
      visit(contract.object.attributes);
    }
    return <String, Object?>{
      'attributes': total,
      'described': described,
      'constrained': constrained,
      'withExamples': withExamples,
      'masked': masked,
    };
  }

  static Map<String, Object?> _backendPreviewJson(
    ReverseDesignBackendBundle bundle,
    ReverseDesignValidationReport validation,
    ReverseDesignBackendMergePreview preview,
  ) => <String, Object?>{
    'valid': !validation.hasErrors,
    'hasErrors': validation.hasErrors,
    'errorsCount': validation.errors.length,
    'errors': [
      for (final err in validation.errors)
        <String, Object?>{
          'category': err.category.name,
          'path': err.path,
          'message': err.message,
          'formatted': err.format(),
        },
    ],
    'documentation': _documentationOf(bundle),
    'validationWarnings': [
      for (final w in validation.warnings)
        <String, Object?>{
          'category': w.category.name,
          'path': w.path,
          'message': w.message,
        },
    ],
    'preview': <String, Object?>{
      'totalToAdd': preview.totalToAdd,
      'totalConflicts': preview.totalConflicts,
      'valueObjectsToAdd': preview.valueObjectsToAdd,
      'valueObjectsConflicting': preview.valueObjectsConflicting,
      'contractsToAdd': preview.contractsToAdd,
      'contractsConflicting': preview.contractsConflicting,
      'useCasesToAdd': preview.useCasesToAdd,
      'useCasesConflicting': preview.useCasesConflicting,
      'sagasToAdd': preview.sagasToAdd,
      'sagasConflicting': preview.sagasConflicting,
      'outboundCallsToAdd': preview.outboundCallsToAdd,
      'outboundCallsConflicting': preview.outboundCallsConflicting,
      'inboundEndpointsToAdd': preview.inboundEndpointsToAdd,
      'inboundEndpointsConflicting': preview.inboundEndpointsConflicting,
      'servicesToAdd': preview.servicesToAdd,
      'specBaselinesMatchable': preview.specBaselinesMatchable,
      'conflicts': [
        for (final c in preview.conflicts)
          <String, Object?>{
            'wizard': c.wizardLabel,
            'artifactName': c.artifactName,
            if (c.detail.isNotEmpty) 'detail': c.detail,
          },
      ],
    },
  };

  static String _unknownDomain(DomainCatalog catalog, String ref) =>
      catalog.domains.isEmpty
      ? 'Domaine introuvable : "$ref" (aucun domaine Design existant).'
      : 'Domaine introuvable : "$ref". Disponibles : ${catalog.domains.map((d) => d.domainCode).join(', ')}.';

  /// Refuse de créer un domaine homonyme d'un domaine existant (qui serait
  /// sinon suffixé en silence : `orders-2`).
  static void _ensureNewDomainIsNew(
    DomainCatalog catalog,
    ReverseDesignBackendBundle bundle,
    ReverseDesignBackendImportOptions options,
  ) {
    if ((options.targetDomainId ?? '').trim().isNotEmpty) return;
    final explicit = [options.newDomainName, options.newDomainCode];
    final candidates = explicit.any((c) => c.trim().isNotEmpty)
        ? explicit
        : [bundle.audit.suggestedDomainName, bundle.audit.suggestedDomainCode];
    for (final candidate in candidates) {
      final existing = _resolveDomain(catalog, candidate);
      if (existing == null) continue;
      throw FormatException(
        'Le domaine « ${existing.name} » (${existing.domainCode}) existe déjà : passez `targetDomainIdOrCode: "${existing.domainCode}"` pour l’enrichir, ou un autre `newDomainName` / `newDomainCode`.',
      );
    }
  }

  static String _message(Object error) =>
      error is FormatException ? error.message : '$error';

  static int _int(Object? raw, {required int fallback}) =>
      raw is num && raw >= 0 ? raw.toInt() : fallback;

  static ReverseSpecImportOptions _parseReverseSpecImportOptions(
    Map<String, Object?> args,
  ) => ReverseSpecImportOptions(
    createNewProject: args['createNewProject'] != false,
    importVision: args['importVision'] != false,
    importLexicon: args['importLexicon'] != false,
    importSpecifications: args['importSpecifications'] != false,
    importEventStorming: args['importEventStorming'] != false,
    importImpactAnalysis: args['importImpactAnalysis'] != false,
    importBusinessObjects: args['importBusinessObjects'] != false,
    importOpenQuestions: args['importOpenQuestions'] != false,
    importBusinessRules: args['importBusinessRules'] != false,
    importQaFixtures: args['importQaFixtures'] != false,
    importBddGherkin: args['importBddGherkin'] != false,
    importTddSuites: args['importTddSuites'] != false,
    importDesignCatalog: args['importDesignCatalog'] != false,
    importInboundEndpoints: args['importInboundEndpoints'] == true,
  );

  static ReverseDesignBackendImportOptions _parseBackendImportOptions(
    Map<String, Object?> args, {
    required String? resolvedDomainId,
    required String? resolvedServiceId,
  }) {
    final rawStrategy = _str(args['conflictStrategy']).toLowerCase();
    final strategy = switch (rawStrategy) {
      'skipexisting' || 'skip_existing' =>
        ReverseDesignConflictStrategy.skipExisting,
      'overwriteexisting' || 'overwrite_existing' =>
        ReverseDesignConflictStrategy.overwriteExisting,
      _ => ReverseDesignConflictStrategy.smartMerge,
    };
    return ReverseDesignBackendImportOptions(
      targetDomainId: resolvedDomainId,
      newDomainName: _str(args['newDomainName']),
      newDomainCode: _str(args['newDomainCode']),
      targetServiceId: resolvedServiceId,
      importValueObjects: args['importValueObjects'] != false,
      importModelsContracts: args['importModelsContracts'] != false,
      importOutboundMappings: args['importOutboundMappings'] != false,
      importUseCaseOrchestration: args['importUseCaseOrchestration'] != false,
      importInboundEndpoints: args['importInboundEndpoints'] != false,
      conflictStrategy: strategy,
      importDetectedServices: args['importDetectedServices'] != false,
      syncOutboundDependencies: args['syncOutboundDependencies'] == true,
      linkSpecOriginBaselines: args['linkSpecOriginBaselines'] != false,
    );
  }

  static FunctionalDomain? _resolveDomain(DomainCatalog catalog, String ref) {
    final clean = ref.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    return catalog.domains
        .where(
          (d) =>
              d.id == clean ||
              d.domainCode.toLowerCase() == lower ||
              d.name.trim().toLowerCase() == lower,
        )
        .firstOrNull;
  }

  static Microservice? _resolveBackendService(
    DomainCatalog catalog,
    String domainId,
    String ref,
  ) {
    final clean = ref.trim();
    if (clean.isEmpty) return null;
    final lower = clean.toLowerCase();
    return catalog.backendServicesForDomain(domainId).where((s) {
      return s.id == clean ||
          s.serviceCode.toLowerCase() == lower ||
          s.name.trim().toLowerCase() == lower;
    }).firstOrNull;
  }

  static ReverseSpecArtifactKind? _parseSingleKind(String raw) {
    final norm = raw.trim().toLowerCase();
    if (norm.isEmpty) return null;
    for (final k in ReverseSpecArtifactKind.values) {
      if (k.name.toLowerCase() == norm) return k;
    }
    return null;
  }

  static Set<ReverseSpecArtifactKind> _parseArtifactKinds(Object? raw) {
    if (raw is! List) return const <ReverseSpecArtifactKind>{};
    final out = <ReverseSpecArtifactKind>{};
    for (final item in raw) {
      if (item is! String) continue;
      final parsed = _parseSingleKind(item);
      if (parsed != null) out.add(parsed);
    }
    return out;
  }

  static String _str(Object? v) => v is String ? v.trim() : '';
}

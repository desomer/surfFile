/// Relevé « Sécurité by design » d'un [SpecForgeProject]
/// ([SecurityByDesignAnalyzer], [SecurityByDesignReport]) : contrôles de
/// sécurité mentionnés ou absents des spécifications, données sensibles des
/// objets métier et points d'entrée dont la protection est à vérifier.
///
/// Le relevé cherche des mentions dans les textes et écarte les négations
/// courantes ; il ne prouve pas qu'un contrôle est suffisant ni réalisé.
library;

import 'package:flutter/foundation.dart';
import 'package:super_schema_dsl/super_schema_dsl.dart' show JsonNode;

import '../models/business_object_spec.dart';
import '../models/business_rule_spec.dart';
import '../models/domain_catalog.dart';
import '../models/domain_inbound_endpoints.dart';
import '../models/domain_outbound_mappings.dart';
import '../models/project_audit_spec.dart';
import '../models/security_design_finding.dart';
import '../models/spec_cahier_des_charges.dart';
import '../models/spec_coherence_issue.dart';
import '../models/spec_forge_project.dart';
import '../models/spec_initiative.dart';
import '../models/usecase_orchestration_spec.dart';
import 'project_documentation_builder.dart';

/// Famille de données sensibles reconnue d'après le nom des attributs.
enum SensitiveDataKind {
  /// Mots de passe, jetons et clés.
  credentials('Secrets d’accès', 'Ne jamais stocker ni journaliser en clair'),

  /// Cartes et comptes bancaires.
  payment('Données de paiement', 'Masquer et déléguer à un prestataire agréé'),

  /// Santé, biométrie, opinions et infractions (RGPD, articles 9 et 10).
  special(
    'Données particulières',
    'Traitement interdit par défaut : justifier l’exception RGPD',
  ),

  /// Numéros officiels identifiant une personne.
  officialId('Identifiants officiels', 'Limiter l’usage et chiffrer'),

  /// Identité, coordonnées et localisation.
  personal('Données personnelles', 'Fixer la finalité et la durée');

  const SensitiveDataKind(this.label, this.advice);

  /// Libellé affiché.
  final String label;

  /// Précaution principale à spécifier.
  final String advice;

  /// Vrai si la donnée concerne une personne au sens du RGPD.
  bool get isPersonal => this != credentials;
}

/// Thème regroupant les contrôles à l'écran.
enum SecurityTheme {
  /// Identité, droits et clés.
  access('Accès et identités', 'Qui entre, et pour faire quoi ?'),

  /// Données personnelles, bancaires et chiffrement.
  data('Données', 'Que protège-t-on, et comment ?'),

  /// Entrées malveillantes et surcharge.
  exposure('Exposition aux attaques', 'Que peut tenter un attaquant ?'),

  /// Appels dont l'issue dépend d'un tiers.
  partners('Partenaires externes', 'Que fait-on quand un tiers ne répond pas ?'),

  /// Preuve, composants et reprise.
  operations('Exploitation', 'Comment détecter, prouver et repartir ?');

  const SecurityTheme(this.label, this.question);

  /// Libellé affiché.
  final String label;

  /// Question commune aux contrôles du thème.
  final String question;
}

/// Contrôle de sécurité à trancher dès la spécification.
enum SecurityControl {
  /// Vérification de l'identité.
  authentication(
    label: 'Authentification',
    question: 'Comment vérifie-t-on l’identité de chaque utilisateur ?',
    threat: 'Usurpation d’identité',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Authentification des utilisateurs',
    requirement:
        'Toute fonction non publique exige une authentification. Les comptes '
        'à privilèges utilisent un second facteur (MFA) et les sessions '
        'expirent après une période d’inactivité définie.',
    metric: '100 % des fonctions non publiques authentifiées',
  ),

  /// Droits et cloisonnement des données.
  authorization(
    label: 'Habilitations',
    question: 'Qui peut voir ou modifier quoi, y compris en changeant un identifiant dans l’adresse ?',
    threat: 'Élévation de privilèges, accès aux données d’autrui',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Habilitations et cloisonnement des données',
    requirement:
        'Chaque accès est refusé par défaut. Le serveur vérifie, à chaque '
        'requête, le rôle de l’utilisateur et son droit sur la ressource '
        'demandée.',
    metric: 'Un test de refus par rôle et par ressource',
  ),

  /// Finalité, durée et droits des personnes.
  privacy(
    label: 'Protection des données personnelles',
    question: 'Pourquoi collecte-t-on ces données, et combien de temps ?',
    threat: 'Divulgation d’informations, non-conformité RGPD',
    category: NonFunctionalCategory.compliance,
    requirementTitle: 'Protection des données personnelles (RGPD)',
    requirement:
        'Chaque donnée personnelle a une finalité, une base légale et une '
        'durée de conservation. Les demandes d’accès, de rectification et '
        'd’effacement sont traitées dans les délais légaux.',
    metric: 'Demandes traitées en moins d’un mois',
  ),

  /// Cartes et comptes bancaires.
  payment(
    label: 'Données de paiement',
    question: 'Peut-on éviter de stocker les données bancaires ?',
    threat: 'Fraude, divulgation d’informations',
    category: NonFunctionalCategory.compliance,
    requirementTitle: 'Protection des données de paiement',
    requirement:
        'Les numéros de carte ne transitent pas par l’application : ils sont '
        'confiés à un prestataire certifié PCI DSS. Les IBAN sont masqués à '
        'l’affichage et illisibles au stockage.',
    metric: 'Aucun numéro de carte stocké',
  ),

  /// Chiffrement des échanges et du stockage.
  encryption(
    label: 'Chiffrement',
    question: 'Les données sont-elles protégées en transit et au repos ?',
    threat: 'Divulgation d’informations',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Chiffrement des données en transit et au repos',
    requirement:
        'Tous les échanges utilisent TLS 1.2 ou supérieur. Les bases, '
        'fichiers et copies contenant des données sensibles sont '
        'chiffrés au repos.',
    metric: 'TLS 1.2 minimum sur tous les flux',
  ),

  /// Clés, mots de passe techniques et jetons.
  secrets(
    label: 'Gestion des secrets',
    question: 'Où vivent les clés et mots de passe techniques ?',
    threat: 'Usurpation d’identité, divulgation d’informations',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Gestion des secrets techniques',
    requirement:
        'Les secrets sont conservés dans un coffre-fort dédié, jamais dans le '
        'code ni dans les journaux. Leur renouvellement est possible sans '
        'nouvelle livraison.',
    metric: 'Aucun secret détecté dans le dépôt',
  ),

  /// Contrôle des données reçues.
  inputValidation(
    label: 'Données reçues',
    question: 'Que se passe-t-il si une entrée est malformée ou malveillante ?',
    threat: 'Altération des données, injection',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Protection contre les injections et entrées invalides',
    requirement:
        'Le serveur valide le type, la taille et le format de chaque entrée, '
        'fichiers compris, et rejette le reste. Les requêtes vers les bases '
        'sont paramétrées et les contenus affichés sont échappés.',
    metric: 'Aucune faille d’injection ouverte à la livraison',
  ),

  /// Limites d'usage et résistance aux abus.
  abuse(
    label: 'Résistance aux abus',
    question: 'Que se passe-t-il si quelqu’un appelle le service en boucle ?',
    threat: 'Déni de service, attaque par force brute',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Limitation de débit et résistance aux abus',
    requirement:
        'Les points d’entrée exposés ont une limitation de débit par client '
        'et une taille maximale de requête. Les échecs de connexion répétés '
        'ralentissent puis bloquent les tentatives.',
    metric: 'Seuil de débit défini pour chaque point d’entrée exposé',
  ),

  /// Conduite à tenir quand un partenaire ne répond pas à temps.
  partnerTimeout(
    label: 'Appel partenaire sans réponse',
    question: 'Après un timeout, faut-il relancer un appel qui a peut-être été exécuté ?',
    threat: 'Double exécution, écart avec le partenaire',
    category: NonFunctionalCategory.reliability,
    requirementTitle: 'Appels partenaires interrompus par un timeout',
    requirement:
        'Après un timeout, un appel partenaire qui produit un effet n’est '
        'relancé automatiquement que si le partenaire garantit '
        'l’idempotence, avec la même clé à chaque essai. Sinon, l’opération '
        'passe à l’état « à confirmer » : son statut est vérifié auprès du '
        'partenaire avant toute nouvelle tentative, ou traité à la main.',
    metric:
        'Aucune double exécution ; aucune opération « à confirmer » au-delà '
        'd’un délai à définir',
  ),

  /// Preuve des actions sensibles.
  auditTrail(
    label: 'Traçabilité',
    question: 'Peut-on prouver qui a fait quoi, et quand ?',
    threat: 'Répudiation',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Traçabilité des actions sensibles',
    requirement:
        'Les connexions, changements de droits et actions sensibles sont '
        'inscrits dans un journal d’audit protégé contre la modification, '
        'sans secret ni information personnelle superflue.',
    metric: 'Journal conservé selon une durée définie',
  ),

  /// Composants tiers.
  dependencies(
    label: 'Composants tiers',
    question: 'Comment apprend-on qu’une dépendance est vulnérable ?',
    threat: 'Compromission de la chaîne logicielle',
    category: NonFunctionalCategory.security,
    requirementTitle: 'Suivi des vulnérabilités des dépendances',
    requirement:
        'Les dépendances sont inventoriées (SBOM) et analysées à chaque '
        'construction. Une vulnérabilité critique bloque la mise en '
        'production.',
    metric: 'Aucune vulnérabilité critique connue en production',
  ),

  /// Détection, sauvegarde et reprise.
  recovery(
    label: 'Incident et reprise',
    question: 'Comment détecte-t-on une attaque, et comment repart-on ?',
    threat: 'Indisponibilité, perte de données',
    category: NonFunctionalCategory.reliability,
    requirementTitle: 'Sauvegarde, détection et reprise après incident',
    requirement:
        'Les comportements anormaux déclenchent une alerte. Les sauvegardes '
        'sont isolées et leur restauration est testée. La procédure '
        'd’incident désigne un responsable.',
    metric: 'RPO et RTO définis, restauration testée chaque année',
  );

  const SecurityControl({
    required this.label,
    required this.question,
    required this.threat,
    required this.category,
    required this.requirementTitle,
    required this.requirement,
    required this.metric,
  });

  /// Thème du contrôle.
  SecurityTheme get theme => switch (this) {
    authentication || authorization || secrets => SecurityTheme.access,
    privacy || payment || encryption => SecurityTheme.data,
    inputValidation || abuse => SecurityTheme.exposure,
    partnerTimeout => SecurityTheme.partners,
    auditTrail || dependencies || recovery => SecurityTheme.operations,
  };

  /// Libellé court.
  final String label;

  /// Question à trancher avec l'équipe.
  final String question;

  /// Menace réduite par le contrôle.
  final String threat;

  /// Catégorie de l'exigence proposée.
  final NonFunctionalCategory category;

  /// Titre de l'exigence proposée.
  final String requirementTitle;

  /// Texte de l'exigence proposée.
  final String requirement;

  /// Indicateur de l'exigence proposée.
  final String metric;
}

/// État d'un contrôle dans les spécifications.
enum SecurityControlStatus {
  /// Aucune mention trouvée.
  missing('À préciser'),

  /// Au moins une exigence ou règle en parle.
  mentioned('Mentionné'),

  /// L'équipe a écarté le contrôle en le justifiant.
  waived('Écarté'),

  /// Aucune donnée du projet ne déclenche ce contrôle.
  notApplicable('Sans objet');

  const SecurityControlStatus(this.label);

  /// Libellé affiché.
  final String label;
}

/// Exigence ou règle du projet qui mentionne un contrôle.
@immutable
class SecurityMention {
  /// Crée une mention issue de [feature].
  const SecurityMention({
    required this.feature,
    required this.code,
    required this.title,
    this.isBusinessRule = false,
  });

  /// Feature qui porte le texte.
  final SpecFeatureSpec feature;

  /// Code de l'exigence ou de la règle.
  final String code;

  /// Titre de l'exigence ou de la règle.
  final String title;

  /// Vrai pour une règle de gestion, faux pour une exigence.
  final bool isBusinessRule;
}

/// Résultat du relevé pour un [SecurityControl].
@immutable
class SecurityControlFinding {
  /// Crée le résultat d'un contrôle.
  SecurityControlFinding({
    required this.control,
    required this.status,
    this.waiver,
    List<SecurityMention> mentions = const <SecurityMention>[],
    List<SecurityMention> negatedMentions = const <SecurityMention>[],
    List<SpecFeatureSpec> concernedFeatures = const <SpecFeatureSpec>[],
  }) : mentions = List<SecurityMention>.unmodifiable(mentions),
       negatedMentions = List<SecurityMention>.unmodifiable(negatedMentions),
       concernedFeatures = List<SpecFeatureSpec>.unmodifiable(
         concernedFeatures,
       );

  /// Contrôle évalué.
  final SecurityControl control;

  /// État constaté.
  final SecurityControlStatus status;

  /// Dérogation en vigueur, ou `null`.
  final SecurityWaiver? waiver;

  /// Textes qui mentionnent le contrôle.
  final List<SecurityMention> mentions;

  /// Textes qui n'en parlent que pour l'exclure (« pas de MFA prévu »).
  final List<SecurityMention> negatedMentions;

  /// Features que le contrôle concerne.
  final List<SpecFeatureSpec> concernedFeatures;

  /// Features concernées dont aucun texte ne mentionne le contrôle.
  late final List<SpecFeatureSpec> uncoveredFeatures = () {
    final covered = {for (final mention in mentions) mention.feature.id};
    return List<SpecFeatureSpec>.unmodifiable(
      concernedFeatures.where((feature) => !covered.contains(feature.id)),
    );
  }();

  /// Nombre de features concernées qui mentionnent le contrôle.
  int get coveredCount => concernedFeatures.length - uncoveredFeatures.length;
}

/// Attribut métier reconnu comme sensible d'après son nom ou son type.
@immutable
class SensitiveAttribute {
  /// Crée un attribut sensible.
  const SensitiveAttribute({
    required this.feature,
    required this.object,
    required this.path,
    required this.kind,
  });

  /// Feature qui porte l'objet.
  final SpecFeatureSpec feature;

  /// Objet métier parent.
  final BusinessObjectSpec object;

  /// Chemin de l'attribut dans l'objet (ex. `contact.email`).
  final String path;

  /// Famille de données.
  final SensitiveDataKind kind;
}

/// Raison de vérifier un point d'entrée.
enum EndpointExposureIssue {
  /// Écriture ouverte à tous.
  publicWrite('Écriture sans authentification'),

  /// Aucun schéma de sécurité renseigné.
  undeclared('Protection non renseignée'),

  /// Identifiants transmis à chaque appel.
  basicAuth('Basic Auth : préférer un jeton');

  const EndpointExposureIssue(this.label);

  /// Libellé affiché.
  final String label;
}

/// Point d'entrée dont la protection est à vérifier.
@immutable
class EndpointExposure {
  /// Crée un point d'entrée à vérifier.
  const EndpointExposure({
    required this.domain,
    required this.method,
    required this.path,
    required this.issue,
  });

  /// Domaine qui expose le point d'entrée.
  final FunctionalDomain domain;

  /// Méthode HTTP ou opération GraphQL.
  final String method;

  /// Chemin ou nom d'opération.
  final String path;

  /// Raison de la vérification.
  final EndpointExposureIssue issue;
}

/// Ce que la spécification dit de l'idempotence d'un point d'entrée.
enum EndpointIdempotency {
  /// Une protection contre le rejeu est mentionnée.
  described('Idempotence décrite'),

  /// La spécification n'en parle pas.
  undescribed('Idempotence non décrite'),

  /// La spécification dit que l'appel n'est pas idempotent.
  denied('Déclaré non idempotent');

  const EndpointIdempotency(this.label);

  /// Libellé affiché.
  final String label;
}

/// Écriture qu'un second appel identique pourrait exécuter à nouveau.
@immutable
class ReplayableEndpoint {
  /// Crée un point d'entrée rejouable.
  const ReplayableEndpoint({
    required this.domain,
    required this.method,
    required this.path,
    required this.idempotency,
  });

  /// Domaine qui expose le point d'entrée.
  final FunctionalDomain domain;

  /// Méthode HTTP ou opération GraphQL.
  final String method;

  /// Chemin ou nom d'opération.
  final String path;

  /// [EndpointIdempotency.undescribed] ou [EndpointIdempotency.denied].
  final EndpointIdempotency idempotency;
}

/// Raison de vérifier ce qui suit le timeout d'un appel sortant.
enum OutboundTimeoutIssue {
  /// Relance sans moyen, pour le partenaire, de reconnaître un doublon.
  blindRetry(
    'Relance automatique sans clé d’idempotence',
    'Le partenaire a peut-être déjà exécuté l’appel : chaque relance peut '
        'répéter l’effet. Les anciennes fiches prévoyaient 2 relances par '
        'défaut ; ce choix n’a peut-être jamais été discuté.',
  ),

  /// Attente sans limite.
  noTimeout(
    'Aucun délai maximal',
    'Un partenaire lent peut bloquer l’application, et rien ne dit quand '
        'l’appel est considéré comme perdu.',
  ),

  /// Pas de relance, mais rien sur l'opération restée en suspens.
  undecided(
    'Suite d’un timeout non décrite',
    'L’appel a peut-être abouti : le stock peut être consommé chez le '
        'partenaire sans que l’application le sache.',
  );

  const OutboundTimeoutIssue(this.label, this.risk);

  /// Libellé affiché.
  final String label;

  /// Conséquence possible.
  final String risk;
}

/// Écriture vers un partenaire dont l'issue est à décider en cas de timeout.
@immutable
class UncertainOutboundCall {
  /// Crée un appel à vérifier.
  const UncertainOutboundCall({
    required this.domain,
    required this.callId,
    required this.method,
    required this.path,
    required this.issue,
    required this.maxRetries,
    required this.timeoutMs,
    this.partnerName = '',
  });

  /// Domaine qui émet l'appel.
  final FunctionalDomain domain;

  /// Identifiant stable de l'appel dans le domaine.
  final String callId;

  /// Méthode HTTP ou opération GraphQL.
  final String method;

  /// Chemin ou nom d'opération.
  final String path;

  /// Raison de la vérification.
  final OutboundTimeoutIssue issue;

  /// Nombre de relances prévues.
  final int maxRetries;

  /// Délai maximal par essai, `0` s'il n'est pas fixé.
  final int timeoutMs;

  /// Application externe appelée, ou vide si la cible n'est pas précisée.
  final String partnerName;
}

/// Faille relevée par l'IA, avec ce que l'équipe en a fait.
@immutable
class SecurityDesignFindingState {
  /// Crée l'état d'une faille.
  const SecurityDesignFindingState({
    required this.finding,
    this.feature,
    this.requirementCode = '',
  });

  /// Faille relevée.
  final SecurityDesignFinding finding;

  /// Feature concernée, ou `null` si la faille est transverse.
  final SpecFeatureSpec? feature;

  /// Code de l'exigence qui la corrige, ou vide.
  final String requirementCode;

  /// Vrai si une décision est attendue.
  bool get isOpen => !finding.isDismissed && requirementCode.isEmpty;
}

/// Relevé complet d'un projet.
@immutable
class SecurityByDesignReport {
  /// Crée un relevé immuable.
  SecurityByDesignReport({
    required this.projectName,
    required List<SecurityControlFinding> controls,
    required List<SensitiveAttribute> sensitiveAttributes,
    required List<EndpointExposure> exposures,
    required this.endpointCount,
    List<ReplayableEndpoint> replayableEndpoints = const <ReplayableEndpoint>[],
    List<UncertainOutboundCall> uncertainCalls =
        const <UncertainOutboundCall>[],
    this.partnerCallCount = 0,
    List<SecurityDesignFindingState> designFindings =
        const <SecurityDesignFindingState>[],
  }) : controls = List<SecurityControlFinding>.unmodifiable(controls),
       sensitiveAttributes = List<SensitiveAttribute>.unmodifiable(
         sensitiveAttributes,
       ),
       exposures = List<EndpointExposure>.unmodifiable(exposures),
       replayableEndpoints = List<ReplayableEndpoint>.unmodifiable(
         replayableEndpoints,
       ),
       uncertainCalls = List<UncertainOutboundCall>.unmodifiable(
         uncertainCalls,
       ),
       designFindings = List<SecurityDesignFindingState>.unmodifiable(
         designFindings,
       );

  /// Nom du projet analysé.
  final String projectName;

  /// Un résultat par [SecurityControl], dans l'ordre de l'énumération.
  final List<SecurityControlFinding> controls;

  /// Attributs sensibles des features étudiées.
  final List<SensitiveAttribute> sensitiveAttributes;

  /// Points d'entrée à vérifier dans les domaines impactés.
  final List<EndpointExposure> exposures;

  /// Écritures dont l'idempotence n'est pas décrite, critiques ou non.
  final List<ReplayableEndpoint> replayableEndpoints;

  /// Écritures vers un partenaire dont le timeout n'est pas traité.
  final List<UncertainOutboundCall> uncertainCalls;

  /// Nombre d'écritures vers un partenaire examinées.
  final int partnerCallCount;

  /// Nombre de points d'entrée à vérifier, chacun compté une seule fois.
  int get endpointsToCheckCount => {
    for (final e in exposures) (e.domain.id, e.method, e.path),
    for (final e in replayableEndpoints) (e.domain.id, e.method, e.path),
  }.length;

  /// Failles de conception relevées par l'IA, de la plus à la moins grave.
  final List<SecurityDesignFindingState> designFindings;

  /// Nombre de failles qui attendent une décision.
  int get openDesignFindingsCount =>
      designFindings.where((item) => item.isOpen).length;

  /// Nombre de points d'entrée REST et GraphQL examinés.
  final int endpointCount;

  /// Nombre de contrôles à l'état [status].
  int countOf(SecurityControlStatus status) =>
      controls.where((c) => c.status == status).length;

  /// Nombre de contrôles qui concernent le projet.
  int get applicableCount =>
      controls.length - countOf(SecurityControlStatus.notApplicable);
}

/// Construit le relevé et les exigences proposées.
abstract final class SecurityByDesignAnalyzer {
  /// Un timeout seul ne suffit pas : il peut s'agir d'une session.
  static const String _timeoutWords =
      r'time-?outs?|delais? (?:d.attente )?(?:maximal )?(?:depasses?|expires?)'
      r'|depassement d[eu] delai'
      r'|(?:partenaire|fournisseur|tiers|api) ne repond(?:ent)? pas';

  static const String _outcomeWords =
      r'relanc\w*|retry|retries|rejou\w*|reessa\w*|nouvelles? tentatives?'
      r'|rapproche\w*|reconcili\w*|compens\w*|idempoten\w*|a confirmer';

  /// Mots cherchés pour chaque contrôle, dans un texte sans accents en minuscules.
  static final Map<SecurityControl, RegExp>
  _mentionPatterns = <SecurityControl, RegExp>{
    SecurityControl.authentication: RegExp(
      r'\b(authentifi\w*|authentication|mfa|2fa|sso|oidc|oauth2?|openid|saml|second facteur|double facteur)\b',
    ),
    SecurityControl.authorization: RegExp(
      r'\b(habilitation\w*|autorisation\w*|authorization|rbac|abac|droits? d.acces|controle d.acces|moindre privilege|cloisonne\w*|roles? utilisateurs?)\b',
    ),
    SecurityControl.privacy: RegExp(
      r'\b(rgpd|gdpr|cnil|donnees? personnelles?|donnees? a caractere personnel|anonymis\w*|pseudonymis\w*|droit a l.oubli|consentement\w*)\b',
    ),
    SecurityControl.payment: RegExp(
      r'\b(pci|dsp2|psd2|3-?d ?secure|donnees? de paiement|donnees? bancaires?|tokenis\w*)\b',
    ),
    SecurityControl.encryption: RegExp(
      r'\b(chiffre(?:e|s|es|ment|r)|encrypt\w*|tls|https|aes|cryptograph\w*)\b',
    ),
    SecurityControl.secrets: RegExp(
      r'\b(gestion des secrets|secrets? techniques?|coffre-?fort|key ?vault|vault|kms|hsm|rotation des (?:cles|secrets))\b',
    ),
    SecurityControl.inputValidation: RegExp(
      r'\b(injections?|xss|csrf|sanitiz\w*|assaini\w*|validation des (?:entrees|donnees recues)|entrees invalides|antivirus)\b',
    ),
    SecurityControl.abuse: RegExp(
      r'\b(rate ?-?limit\w*|throttl\w*|limitation de debit|anti-?ddos|ddos|waf|captcha|force brute|brute ?-?force|deni de service)\b',
    ),
    SecurityControl.partnerTimeout: RegExp(
      '\\b(?:$_timeoutWords)\\b[^.;!?\\n]{0,200}?\\b(?:$_outcomeWords)\\b'
      '|\\b(?:$_outcomeWords)\\b[^.;!?\\n]{0,200}?\\b(?:$_timeoutWords)\\b'
      r'|\b(?:issue|reponse) (?:incertaine|inconnue)\b',
    ),
    SecurityControl.auditTrail: RegExp(
      r'\b(tracabilite|journalis\w*|journal d.audit|journaux d.audit|piste d.audit|audit trail|audit log\w*|logs? d.audit)\b',
    ),
    SecurityControl.dependencies: RegExp(
      r'\b(sbom|dependabot|snyk|trivy|cve|vulnerabilites? des dependances|scans? de vulnerabilites?|analyse des dependances)\b',
    ),
    SecurityControl.recovery: RegExp(
      r'\b(sauvegarde\w*|backups?|pra|pca|rpo|rto|reprise (?:d.activite|apres (?:incident|sinistre))|siem)\b',
    ),
  };

  /// Mots cherchés dans les noms d'attributs, du plus au moins critique.
  static final Map<SensitiveDataKind, RegExp>
  _attributePatterns = <SensitiveDataKind, RegExp>{
    SensitiveDataKind.credentials: RegExp(
      r'\b(password|passwd|pwd|mot ?de ?passe|mdp|secret|api ?key|cle api|private ?key|cle privee|access ?token|refresh ?token|pin ?code|code ?pin)\b',
    ),
    SensitiveDataKind.payment: RegExp(
      r'\b(iban|bic|rib|cvv|cvc|card ?number|numero ?(?:de )?carte ?(?:bancaire)?|carte ?bancaire|credit ?card|bank ?account|compte ?bancaire)\b',
    ),
    SensitiveDataKind.special: RegExp(
      r'\b(health|sante|medical|medicale|diagnostic ?medical|handicap|disability|religion|biometri\w*|ethni\w*|political|politique ?opinion|opinion ?politique|syndicat|groupe ?sanguin|blood ?type|casier ?judiciaire|criminal ?record)\b',
    ),
    SensitiveDataKind.officialId: RegExp(
      r'\b(nir|ssn|numero ?(?:de )?securite ?sociale|social ?security ?number|passport|passeport|numero ?fiscal|tax ?id|permis ?(?:de )?conduire|driving ?licen[sc]e|carte ?(?:d )?identite)\b',
    ),
    SensitiveDataKind.personal: RegExp(
      r'\b(e ?mail|courriel|first ?name|last ?name|full ?name|prenom|nom ?(?:de )?famille|nom ?complet|telephone|tel|phone|mobile|adresse|address|birth ?(?:date|day)|date ?of ?birth|date ?(?:de )?naissance|ip ?address|latitude|longitude|geolocation|geolocalisation)\b',
    ),
  };

  static const Set<String> _readMethods = <String>{
    'GET',
    'HEAD',
    'OPTIONS',
    'QUERY',
    'SUBSCRIPTION',
  };

  /// Écritures que HTTP définit comme idempotentes.
  static const Set<String> _idempotentMethods = <String>{'PUT', 'DELETE'};

  static final RegExp _idempotencyPattern = RegExp(r'(?:cle d.)?idempoten\w*');

  /// Ce que disent de l'idempotence la fiche de [endpoint] et les cas d'usage
  /// de [domain] qui lui sont liés, ou `null` pour une lecture.
  static EndpointIdempotency? idempotencyOf(
    FunctionalDomain domain,
    JsonNode endpoint,
  ) {
    if (_readMethods.contains(DomainInboundEndpoints.methodOf(endpoint))) {
      return null;
    }
    final details = domain.inboundEndpoints?.detailsFor(endpoint.id);
    if (details == null) return EndpointIdempotency.undescribed;
    final text = _fold(
      <String>[
        details.title,
        details.description,
        details.requestSource,
        details.responsesSource,
        for (final useCase
            in domain.useCaseOrchestration?.useCases ??
                const <ApplicationUseCaseSpec>[])
          if (details.linkedUseCaseIds.contains(useCase.id))
            useCase.concurrencyAndIdempotency,
      ].join('\n'),
    );
    final matches = _idempotencyPattern.allMatches(text);
    if (matches.isEmpty) return EndpointIdempotency.undescribed;
    return matches.every((match) => _isNegated(text, match))
        ? EndpointIdempotency.denied
        : EndpointIdempotency.described;
  }

  static final RegExp _timeoutCode = RegExp(
    r'time[ _-]?out|timed[ _-]?out|delai|^\s*(?:408|504)\b',
  );

  /// Écriture REST ou GraphQL vers une application externe ou une cible non
  /// précisée. PUT et DELETE, idempotents selon HTTP, peuvent être relancés.
  static bool _isPartnerWrite(
    DomainCatalog catalog,
    FunctionalDomain domain,
    JsonNode call,
  ) {
    final method = DomainOutboundMappings.methodOf(call);
    if (DomainOutboundMappings.isAsyncCall(call) ||
        _readMethods.contains(method) ||
        _idempotentMethods.contains(method)) {
      return false;
    }
    final target = catalog.serviceById(
      domain.outboundMappings?.detailsFor(call.id).targetServiceId,
    );
    return target == null || target.kind.isExternal;
  }

  /// Ce qui reste à décider pour un timeout de [call], ou `null` si la fiche,
  /// un cas d'usage ou une saga liés le disent.
  static OutboundTimeoutIssue? timeoutIssueOf(
    FunctionalDomain domain,
    JsonNode call,
  ) {
    final details = domain.outboundMappings?.detailsFor(call.id);
    if (details == null) return null;
    final orchestration = domain.useCaseOrchestration;
    final text = _fold(
      <String>[
        details.title,
        details.description,
        for (final useCase
            in orchestration?.useCases ?? const <ApplicationUseCaseSpec>[])
          if (details.linkedUseCaseIds.contains(useCase.id)) ...[
            useCase.concurrencyAndIdempotency,
            ...useCase.detailedProcess,
            ...useCase.possibleErrors,
          ],
        for (final saga
            in orchestration?.sagas ?? const <OrchestrationSagaSpec>[])
          if (details.linkedSagaIds.contains(saga.id))
            saga.failureRecoveryStrategy,
      ].join('\n'),
    );
    final rules = details.errorMappings.where(
      (rule) => _timeoutCode.hasMatch(_fold(rule.externalStatusOrCode)),
    );
    final resilience = details.resilience;
    // La règle propre au timeout prime sur le nombre général de relances.
    final retries =
        resilience.maxRetries > 0 &&
        (rules.isEmpty || rules.any((rule) => rule.retryable));
    final hasKey =
        resilience.idempotencyKeySource.trim().isNotEmpty ||
        _isStated(
          _idempotencyPattern,
          '$text\n${_fold(details.requestSource)}',
        );
    if (retries && !hasKey) return OutboundTimeoutIssue.blindRetry;
    if (resilience.timeoutMs == 0) return OutboundTimeoutIssue.noTimeout;
    final decided =
        retries ||
        rules.any(
          (rule) =>
              rule.fallbackStrategy.trim().isNotEmpty ||
              rule.description.trim().isNotEmpty,
        ) ||
        _isStated(
          _mentionPatterns[SecurityControl.partnerTimeout]!,
          text,
          isDecision: true,
        );
    return decided ? null : OutboundTimeoutIssue.undecided;
  }

  /// Vrai si [pattern] est cité dans [text] autrement que pour être exclu.
  static bool _isStated(
    RegExp pattern,
    String text, {
    bool isDecision = false,
  }) => pattern
      .allMatches(text)
      .any((match) => !_isNegated(text, match, isDecision: isDecision));

  /// Features étudiées : ni archivées, ni abandonnées, initiative comprise.
  static List<SpecFeatureSpec> featuresInScope(SpecForgeProject project) =>
      <SpecFeatureSpec>[
        for (final initiative in project.initiatives)
          if (!initiative.status.isExcluded)
            for (final feature in initiative.features)
              if (!feature.status.isExcluded) feature,
      ];

  /// Features qui peuvent recevoir une exigence.
  static List<SpecFeatureSpec> editableFeatures(SpecForgeProject project) =>
      <SpecFeatureSpec>[
        for (final feature in featuresInScope(project))
          if (feature.status.isOpen) feature,
      ];

  /// Analyse [project], et les domaines de [catalog] qu'il impacte.
  static SecurityByDesignReport build(
    SpecForgeProject project, {
    DomainCatalog? catalog,
  }) {
    final features = featuresInScope(project);
    final sensitive = <SensitiveAttribute>[
      for (final feature in features)
        for (final object in feature.businessObjects)
          ..._sensitiveAttributesOf(feature, object, object.attributes, ''),
    ];
    final mentions = _collectMentions(features);
    final waivers = project.projectAudit.securityWaivers;

    var endpointCount = 0;
    final exposures = <EndpointExposure>[];
    final replayable = <ReplayableEndpoint>[];
    final uncertainCalls = <UncertainOutboundCall>[];
    var partnerCallCount = 0;
    if (catalog != null) {
      final impactedIds = ProjectDocumentationBuilder.impactedDomainIds(
        project: project,
        catalog: catalog,
      );
      for (final domain in catalog.domains) {
        if (!impactedIds.contains(domain.id)) continue;
        for (final call in domain.outboundMappings?.calls ?? const []) {
          if (!_isPartnerWrite(catalog, domain, call)) continue;
          partnerCallCount++;
          final issue = timeoutIssueOf(domain, call);
          if (issue == null) continue;
          final details = domain.outboundMappings!.detailsFor(call.id);
          uncertainCalls.add(
            UncertainOutboundCall(
              domain: domain,
              callId: call.id,
              method: DomainOutboundMappings.methodOf(call),
              path: DomainOutboundMappings.isGraphQlCall(call)
                  ? DomainOutboundMappings.operationNameOf(call)
                  : DomainOutboundMappings.openApiPathOf(call),
              issue: issue,
              maxRetries: details.resilience.maxRetries,
              timeoutMs: details.resilience.timeoutMs,
              partnerName:
                  catalog.serviceById(details.targetServiceId)?.name ?? '',
            ),
          );
        }
        final inbound = domain.inboundEndpoints;
        if (inbound == null) continue;
        for (final endpoint in inbound.endpoints) {
          // La protection d'un canal d'événements dépend du broker.
          if (DomainInboundEndpoints.isAsyncEndpoint(endpoint)) continue;
          endpointCount++;
          final method = DomainInboundEndpoints.methodOf(endpoint);
          final path = DomainInboundEndpoints.isGraphQlEndpoint(endpoint)
              ? DomainInboundEndpoints.operationNameOf(endpoint)
              : DomainInboundEndpoints.openApiPathOf(endpoint);
          final idempotency = idempotencyOf(domain, endpoint);
          if (idempotency == EndpointIdempotency.denied ||
              (idempotency == EndpointIdempotency.undescribed &&
                  !_idempotentMethods.contains(method))) {
            replayable.add(
              ReplayableEndpoint(
                domain: domain,
                method: method,
                path: path,
                idempotency: idempotency!,
              ),
            );
          }
          final issue = _issueOf(
            method,
            inbound.detailsFor(endpoint.id).security.trim(),
          );
          if (issue == null) continue;
          exposures.add(
            EndpointExposure(
              domain: domain,
              method: method,
              path: path,
              issue: issue,
            ),
          );
        }
      }
      exposures.sort((a, b) => a.issue.index.compareTo(b.issue.index));
    }

    return SecurityByDesignReport(
      projectName: project.name,
      controls: <SecurityControlFinding>[
        for (final control in SecurityControl.values)
          SecurityControlFinding(
            control: control,
            mentions: mentions[control]!.stated,
            negatedMentions: mentions[control]!.negated,
            concernedFeatures: _concernedFeatures(control, features, sensitive),
            waiver: waivers[control.name],
            // La décision de l'équipe prime sur la recherche de mots.
            status: waivers.containsKey(control.name)
                ? SecurityControlStatus.waived
                : mentions[control]!.stated.isNotEmpty
                ? SecurityControlStatus.mentioned
                : _isApplicable(control, sensitive)
                ? SecurityControlStatus.missing
                : SecurityControlStatus.notApplicable,
          ),
      ],
      sensitiveAttributes: sensitive,
      exposures: exposures,
      endpointCount: endpointCount,
      replayableEndpoints: replayable,
      uncertainCalls: uncertainCalls,
      partnerCallCount: partnerCallCount,
      designFindings: <SecurityDesignFindingState>[
        for (final severity in CoherenceSeverity.values)
          for (final finding in project.projectAudit.securityFindings)
            if (finding.severity == severity)
              SecurityDesignFindingState(
                finding: finding,
                feature: project.featureById(finding.featureId),
                requirementCode: requirementFor(project, finding)?.code ?? '',
              ),
      ],
    );
  }

  /// Exigence créée pour corriger [finding], ou `null` si elle n'existe pas
  /// ou plus.
  static NonFunctionalRequirement? requirementFor(
    SpecForgeProject project,
    SecurityDesignFinding finding,
  ) {
    final id = _findingRequirementId(finding);
    for (final feature in project.allFeatures) {
      for (final item in feature.cahierDesCharges.nonFunctionalRequirements) {
        if (item.id == id) return item;
      }
    }
    return null;
  }

  static String _findingRequirementId(SecurityDesignFinding finding) =>
      'enf_${finding.id}';

  /// Ajoute à [featureId] l'exigence qui corrige [finding].
  static ({SpecForgeProject project, String code})? addFindingRequirement(
    SpecForgeProject project, {
    required String featureId,
    required SecurityDesignFinding finding,
  }) {
    if (finding.recommendation.isEmpty ||
        requirementFor(project, finding) != null) {
      return null;
    }
    return _appendRequirement(
      project,
      featureId: featureId,
      id: _findingRequirementId(finding),
      category: switch (finding.kind) {
        SecurityFlawKind.overconsumption ||
        SecurityFlawKind.uncertainOutcome ||
        SecurityFlawKind.availability ||
        SecurityFlawKind.dependency => NonFunctionalCategory.reliability,
        _ => NonFunctionalCategory.security,
      },
      title: 'Prévenir : ${finding.title}',
      description: finding.recommendation,
      metric: finding.metric,
    );
  }

  /// Écarte la faille [findingId] avec [reason], ou la rouvre si [reason] est
  /// vide.
  static SpecForgeProject dismissFinding(
    SpecForgeProject project, {
    required String findingId,
    required String reason,
  }) => project.copyWith(
    projectAudit: project.projectAudit.copyWith(
      securityFindings: <SecurityDesignFinding>[
        for (final finding in project.projectAudit.securityFindings)
          finding.id == findingId
              ? finding.copyWith(dismissReason: reason.trim())
              : finding,
      ],
    ),
  );

  /// Ajoute à [featureId] l'exigence proposée pour [control].
  ///
  /// Retourne le projet modifié et le code attribué, ou `null` si la feature
  /// est introuvable, close ou exclue.
  static ({SpecForgeProject project, String code})? addRequirement(
    SpecForgeProject project, {
    required String featureId,
    required SecurityControl control,
  }) => _appendRequirement(
    project,
    featureId: featureId,
    id: 'enf_security_${control.name}',
    category: control.category,
    title: control.requirementTitle,
    description: control.requirement,
    metric: control.metric,
  );

  static ({SpecForgeProject project, String code})? _appendRequirement(
    SpecForgeProject project, {
    required String featureId,
    required String id,
    required NonFunctionalCategory category,
    required String title,
    required String description,
    required String metric,
  }) {
    final feature = project.featureById(featureId);
    if (feature == null || !feature.status.isOpen) return null;
    final cahier = feature.cahierDesCharges;
    final existing = cahier.nonFunctionalRequirements;
    var number = existing.length;
    for (final item in existing) {
      final found = int.tryParse(
        RegExp(r'^ENF-(\d+)$').firstMatch(item.code.trim())?.group(1) ?? '',
      );
      if (found != null && found > number) number = found;
    }
    final code = 'ENF-${(number + 1).toString().padLeft(3, '0')}';
    final ids = <String>{for (final item in existing) item.id};
    var uniqueId = id;
    for (var i = 2; ids.contains(uniqueId); i++) {
      uniqueId = '${id}_$i';
    }
    return (
      code: code,
      project: project.updateFeature(
        feature.copyWith(
          cahierDesCharges: cahier.copyWith(
            nonFunctionalRequirements: <NonFunctionalRequirement>[
              ...existing,
              NonFunctionalRequirement(
                id: uniqueId,
                code: code,
                category: category,
                title: title,
                description: description,
                targetMetric: metric,
              ),
            ],
          ),
        ),
      ),
    );
  }

  /// Écarte [control] pour tout le projet avec la justification [reason].
  static SpecForgeProject waive(
    SpecForgeProject project, {
    required SecurityControl control,
    required String reason,
    DateTime? decidedAt,
  }) {
    final waiver = SecurityWaiver(
      reason: reason.trim(),
      decidedAt: (decidedAt ?? DateTime.now()).toUtc(),
    )..validate();
    return project.copyWith(
      projectAudit: project.projectAudit.copyWith(
        securityWaivers: <String, SecurityWaiver>{
          ...project.projectAudit.securityWaivers,
          control.name: waiver,
        },
      ),
    );
  }

  /// Annule la dérogation de [control].
  static SpecForgeProject removeWaiver(
    SpecForgeProject project,
    SecurityControl control,
  ) => project.copyWith(
    projectAudit: project.projectAudit.copyWith(
      securityWaivers: <String, SecurityWaiver>{
        ...project.projectAudit.securityWaivers,
      }..remove(control.name),
    ),
  );

  /// Exporte [report] en Markdown.
  static String toMarkdown(SecurityByDesignReport report) {
    final out = StringBuffer()
      ..writeln('# Sécurité by design — ${report.projectName}')
      ..writeln()
      ..writeln(
        '> Relevé automatique des mentions dans les spécifications. '
        'Il ne remplace pas une revue de sécurité.',
      )
      ..writeln()
      ..writeln('## Contrôles')
      ..writeln()
      ..writeln('| Contrôle | État | Menace | Où | Features sans mention |')
      ..writeln('|---|---|---|---|---|');
    for (final item in report.controls) {
      final where = item.mentions
          .map((m) => '${m.feature.displayLabel} (${m.code})')
          .toSet()
          .join(', ');
      out.writeln(
        '| ${item.control.label} | ${item.status.label} '
        '| ${item.control.threat} | ${_cell(where)} '
        '| ${_cell(item.uncoveredFeatures.map((f) => f.displayLabel).join(', '))} |',
      );
    }
    final waived = [
      for (final item in report.controls)
        if (item.waiver != null) item,
    ];
    if (waived.isNotEmpty) {
      out
        ..writeln()
        ..writeln('## Dérogations')
        ..writeln()
        ..writeln('| Contrôle | Date | Justification |')
        ..writeln('|---|---|---|');
      for (final item in waived) {
        final date = item.waiver!.decidedAt.toIso8601String().substring(0, 10);
        out.writeln(
          '| ${item.control.label} | $date | ${_cell(item.waiver!.reason)} |',
        );
      }
    }
    out
      ..writeln()
      ..writeln('## Données sensibles')
      ..writeln();
    if (report.sensitiveAttributes.isEmpty) {
      out.writeln('Aucune donnée sensible reconnue.');
    } else {
      out
        ..writeln('| Famille | Objet | Attribut | Feature |')
        ..writeln('|---|---|---|---|');
      for (final item in report.sensitiveAttributes) {
        out.writeln(
          '| ${item.kind.label} | ${_cell(item.object.name)} '
          '| `${item.path}` | ${_cell(item.feature.displayLabel)} |',
        );
      }
    }
    out
      ..writeln()
      ..writeln('## Points d’entrée à vérifier')
      ..writeln();
    if (report.exposures.isEmpty) {
      out.writeln(
        report.endpointCount == 0
            ? 'Aucun point d’entrée REST ou GraphQL dans les domaines impactés.'
            : 'Aucun sur ${report.endpointCount} examiné(s).',
      );
    } else {
      for (final item in report.exposures) {
        out.writeln(
          '- `${item.method} ${item.path}` (${item.domain.name}) : '
          '${item.issue.label}',
        );
      }
    }
    if (report.endpointCount > 0) {
      out
        ..writeln()
        ..writeln('## Écritures à l’idempotence non décrite')
        ..writeln();
      if (report.replayableEndpoints.isEmpty) {
        out.writeln('Aucune.');
      } else {
        out
          ..writeln(
            'Un second appel identique pourrait répéter l’opération. '
            'PUT et DELETE, idempotents selon HTTP, n’apparaissent que si la '
            'spécification dit le contraire.',
          )
          ..writeln();
        for (final item in report.replayableEndpoints) {
          out.writeln(
            '- `${item.method} ${item.path}` (${item.domain.name}) : '
            '${item.idempotency.label}',
          );
        }
      }
    }
    if (report.partnerCallCount > 0) {
      out
        ..writeln()
        ..writeln('## Appels partenaires : que faire après un timeout ?')
        ..writeln();
      if (report.uncertainCalls.isEmpty) {
        out.writeln(
          'Rien à vérifier sur ${report.partnerCallCount} écriture(s) '
          'examinée(s).',
        );
      }
      for (final item in report.uncertainCalls) {
        out.writeln(
          '- `${item.method} ${item.path}` (${item.domain.name} → '
          '${item.partnerName.isEmpty ? 'cible non précisée' : item.partnerName}) : '
          '${item.issue.label}',
        );
      }
    }
    if (report.designFindings.isNotEmpty) {
      out
        ..writeln()
        ..writeln('## Failles de conception relevées par l’IA')
        ..writeln()
        ..writeln('| Gravité | Famille | Faille | Scénario | Correction | Décision |')
        ..writeln('|---|---|---|---|---|---|');
      for (final item in report.designFindings) {
        final finding = item.finding;
        final decision = finding.isDismissed
            ? 'Écartée : ${finding.dismissReason}'
            : item.requirementCode.isNotEmpty
            ? 'Exigence ${item.requirementCode}'
            : 'À examiner';
        out.writeln(
          '| ${finding.severity.label} | ${finding.kind.label} '
          '| ${_cell(finding.title)} | ${_cell(finding.scenario)} '
          '| ${_cell(finding.recommendation)} | ${_cell(decision)} |',
        );
      }
    }
    return out.toString();
  }

  static String _cell(String value) =>
      value.isEmpty ? '—' : value.replaceAll('|', r'\|').replaceAll('\n', ' ');

  static bool _isApplicable(
    SecurityControl control,
    List<SensitiveAttribute> sensitive,
  ) => switch (control) {
    SecurityControl.privacy => sensitive.any((a) => a.kind.isPersonal),
    SecurityControl.payment => sensitive.any(
      (a) => a.kind == SensitiveDataKind.payment,
    ),
    _ => true,
  };

  /// Features auxquelles s'applique [control] : toutes, sauf pour les contrôles
  /// liés à une famille de données.
  static List<SpecFeatureSpec> _concernedFeatures(
    SecurityControl control,
    List<SpecFeatureSpec> features,
    List<SensitiveAttribute> sensitive,
  ) {
    bool Function(SensitiveDataKind kind)? matches;
    if (control == SecurityControl.privacy) matches = (k) => k.isPersonal;
    if (control == SecurityControl.payment) {
      matches = (k) => k == SensitiveDataKind.payment;
    }
    if (matches == null) return features;
    final ids = {
      for (final item in sensitive)
        if (matches(item.kind)) item.feature.id,
    };
    return [
      for (final feature in features)
        if (ids.contains(feature.id)) feature,
    ];
  }

  static EndpointExposureIssue? _issueOf(String method, String security) =>
      switch (security) {
        '' => EndpointExposureIssue.undeclared,
        'public' when !_readMethods.contains(method) =>
          EndpointExposureIssue.publicWrite,
        'basicAuth' => EndpointExposureIssue.basicAuth,
        _ => null,
      };

  /// Négation qui porte directement sur le terme qui la suit.
  static final RegExp _negationBefore = RegExp(
    r"\b(pas|sans|aucune?|ni|non|jamais|no|without|not)[ '’\-]+"
    r"(?:(?:de|d|du|des|la|le|les|l|un|une|etre|besoin|mecanisme|systeme|gestion|dispositif|utiliser)[ '’]+){0,4}$",
  );

  /// « Hors périmètre : MFA ».
  static final RegExp _scopeBefore = RegExp(
    r'\bhors (?:perimetre|scope|lot)\b[ :\-–—]*(?:\w+[, ]+){0,4}$',
  );

  /// « MFA non prévu », « l'authentification n'est pas requise ».
  static final RegExp _negationAfter = RegExp(
    r"^(?:[ '’\-]+\w+){0,4}?[ :,(\-–—]*"
    r"(?:(?:n['’ ]?est|ne (?:sera|seront|sont)|ne sont|is|are) (?:pas|plus|not) |non[ \-])"
    r'(?:encore )?(?:prevue?s?|requise?s?|necessaires?|geree?s?|applicables?|supportee?s?|couverte?s?|obligatoires?|demandee?s?|mise?s? en place|incluse?s?|required|supported|planned)\b'
    r"|^(?:[ '’\-]+\w+){0,4}?[ :,(\-–—]*hors (?:perimetre|scope|lot)\b",
  );

  /// Interdiction qui retourne une négation : « aucun accès sans MFA ».
  static final RegExp _prohibition = RegExp(
    r'\b(pas|aucune?|jamais|nul|interdi\w*|refus\w*|rejet\w*|bloqu\w*|empech\w*|impossible|no|not|never|401|403)\b',
  );

  /// Menaces et données : les nier protège (« aucune donnée bancaire
  /// conservée », « pas d'injection possible »).
  static final RegExp _protectiveWhenNegated = RegExp(
    r'^(?:donnees?|injection|xss|csrf|entrees invalides|ddos|deni|force brute|brute|cve|vulnerabilite)',
  );

  /// Vrai si le terme [match] de [text] n'est cité que pour être exclu.
  ///
  /// Avec [isDecision], une négation placée avant reste une réponse : « pas de
  /// relance après un timeout ».
  static bool _isNegated(String text, Match match, {bool isDecision = false}) {
    if (_protectiveWhenNegated.hasMatch(match[0]!)) return false;
    final start = text.lastIndexOf(RegExp(r'[.;!?\n]'), match.start) + 1;
    final end = text.indexOf(RegExp(r'[.;!?\n]'), match.end);
    final before = text.substring(start, match.start);
    final after = text.substring(match.end, end < 0 ? text.length : end);
    if (_scopeBefore.hasMatch(before) || _negationAfter.hasMatch(after)) {
      return true;
    }
    if (isDecision) return false;
    final negation = _negationBefore.firstMatch(before);
    if (negation == null) return false;
    // Seul « sans » ou « non » peut dépendre d'une interdiction placée après.
    final isCondition = const {'sans', 'non', 'without'}.contains(negation[1]);
    return !_prohibition.hasMatch(before.substring(0, negation.start)) &&
        !(isCondition && _prohibition.hasMatch(after));
  }

  static Map<
    SecurityControl,
    ({List<SecurityMention> stated, List<SecurityMention> negated})
  >
  _collectMentions(List<SpecFeatureSpec> features) {
    final result = {
      for (final control in SecurityControl.values)
        control: (stated: <SecurityMention>[], negated: <SecurityMention>[]),
    };
    void scan(SecurityMention mention, List<String> texts) {
      final text = _fold(texts.join('\n'));
      for (final MapEntry(key: control, value: pattern)
          in _mentionPatterns.entries) {
        if (!pattern.hasMatch(text)) continue;
        // Une seule affirmation suffit, même à côté d'une négation.
        final isStated = _isStated(
          pattern,
          text,
          isDecision: control == SecurityControl.partnerTimeout,
        );
        final target = isStated
            ? result[control]!.stated
            : result[control]!.negated;
        target.add(mention);
      }
    }

    for (final feature in features) {
      final cahier = feature.cahierDesCharges;
      for (final item in cahier.nonFunctionalRequirements) {
        scan(
          SecurityMention(
            feature: feature,
            code: item.code,
            title: item.title,
          ),
          <String>[item.title, item.description, item.targetMetric],
        );
      }
      for (final item in cahier.functionalRequirements) {
        scan(
          SecurityMention(
            feature: feature,
            code: item.code,
            title: item.title,
          ),
          <String>[item.title, item.description, ...item.acceptanceCriteria],
        );
      }
      for (final rule in feature.businessRules) {
        if (!rule.active) continue;
        scan(
          SecurityMention(
            feature: feature,
            code: rule.code,
            title: rule.title,
            isBusinessRule: true,
          ),
          <String>[
            rule.category == BusinessRuleCategory.permission
                ? 'habilitation'
                : '',
            rule.title,
            rule.description,
            rule.condition,
            rule.effect,
          ],
        );
      }
    }
    return result;
  }

  static Iterable<SensitiveAttribute> _sensitiveAttributesOf(
    SpecFeatureSpec feature,
    BusinessObjectSpec object,
    List<BusinessAttribute> attributes,
    String parentPath,
  ) sync* {
    for (final attribute in attributes) {
      final path = parentPath.isEmpty
          ? attribute.name
          : '$parentPath.${attribute.name}';
      final kind = kindOfAttribute(attribute);
      if (kind != null) {
        yield SensitiveAttribute(
          feature: feature,
          object: object,
          path: path,
          kind: kind,
        );
      }
      yield* _sensitiveAttributesOf(feature, object, attribute.children, path);
    }
  }

  /// Famille sensible de [attribute], ou `null` si rien ne l'indique.
  ///
  /// `nom` et `name` seuls sont ignorés : ils désignent souvent un produit.
  static SensitiveDataKind? kindOfAttribute(BusinessAttribute attribute) {
    final words = _fold(
      attribute.name
          .replaceAllMapped(
            RegExp(r'([a-z0-9])([A-Z])'),
            (m) => '${m[1]} ${m[2]}',
          )
          .replaceAll(RegExp(r'[_\-]+'), ' '),
    );
    for (final MapEntry(key: kind, value: pattern)
        in _attributePatterns.entries) {
      if (pattern.hasMatch(words)) return kind;
    }
    return attribute.type == BusinessAttributeType.email
        ? SensitiveDataKind.personal
        : null;
  }

  static String _fold(String value) =>
      BusinessAttribute.foldLatinAccents(value).toLowerCase();
}

/// Modèle immuable du prisme de visualisation et d'utilisation des IHM de
/// `super_spec_forge` ([SpecForgeRole], [SpecForgeRoleLevel],
/// [SpecForgeInfoLevel], [SpecForgeInteractionMode], [SpecForgePrism]).
library;

import 'package:material_ui/material_ui.dart';

/// Rôle métier / technique choisi par l'utilisateur pour adapter les vues IHM.
enum SpecForgeRole {
  /// Profil Produit / Métier : cadrage, exigences, UX, priorités et chiffrage.
  product(
    id: 'product',
    label: 'Product',
    shortLabel: 'Product',
    description: 'Cadrage métier, exigences, UX, priorités & chiffrage',
    icon: Icons.lightbulb_outline_rounded,
  ),

  /// Profil Architecte : vision transversale, domaines, contrats, ADR et qualité.
  architect(
    id: 'architect',
    label: 'Architect',
    shortLabel: 'Architect',
    description: 'Urbanisation, domaines, contrats, ADR, qualité & coût global',
    icon: Icons.architecture_rounded,
  ),

  /// Profil Développeur : modèles techniques, DSL, orchestration, Build, Test et Run.
  dev(
    id: 'dev',
    label: 'Dev',
    shortLabel: 'Dev',
    description: 'Modèles techniques, DSL/JSON, orchestration, Build, Test & Run',
    icon: Icons.code_rounded,
  );

  const SpecForgeRole({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.icon,
  });

  /// Identifiant stable persisté en préférences locales.
  final String id;

  /// Libellé complet du rôle.
  final String label;

  /// Libellé compact affiché dans l'AppBar.
  final String shortLabel;

  /// Description synthétique du périmètre mis en avant pour ce rôle.
  final String description;

  /// Icône représentative du rôle.
  final IconData icon;

  /// Résout un [SpecForgeRole] depuis son [id], avec repli sur [architect].
  static SpecForgeRole fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SpecForgeRole.architect;
    final normalized = raw.trim().toLowerCase();
    for (final value in SpecForgeRole.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return SpecForgeRole.architect;
  }
}

/// Niveau de richesse d'information affiché dans les IHM de `super_spec_forge`.
enum SpecForgeInfoLevel {
  /// Vue épurée centrée sur l'essentiel, sans surcharge technique.
  light(
    id: 'light',
    label: 'Light',
    shortLabel: 'Light',
    description: 'Vue synthétique : l’essentiel sans surcharge technique',
    icon: Icons.short_text_rounded,
  ),

  /// Équilibre standard entre synthèse métier et détails opérationnels.
  normal(
    id: 'normal',
    label: 'Normal',
    shortLabel: 'Normal',
    description: 'Équilibre par défaut entre synthèse et détails opérationnels',
    icon: Icons.subject_rounded,
  ),

  /// Vue complète incluant identifiants techniques, DSL, métadonnées et diagnostics.
  expert(
    id: 'expert',
    label: 'Expert',
    shortLabel: 'Expert',
    description:
        'Vue complète : identifiants techniques, DSL, contraintes et métadonnées',
    icon: Icons.data_object_rounded,
  );

  const SpecForgeInfoLevel({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.icon,
  });

  /// Identifiant stable persisté en préférences locales.
  final String id;

  /// Libellé complet du niveau d'information.
  final String label;

  /// Libellé compact affiché dans l'AppBar.
  final String shortLabel;

  /// Description concise de ce qui est exposé à ce niveau.
  final String description;

  /// Icône représentative du niveau.
  final IconData icon;

  /// Indique si le niveau actif est [light].
  bool get isLight => this == SpecForgeInfoLevel.light;

  /// Indique si le niveau actif est [normal].
  bool get isNormal => this == SpecForgeInfoLevel.normal;

  /// Indique si le niveau actif est [expert].
  bool get isExpert => this == SpecForgeInfoLevel.expert;

  /// Indique si le niveau courant est au moins [normal] (`Normal` ou `Expert`).
  bool get isAtLeastNormal => index >= SpecForgeInfoLevel.normal.index;

  /// Indique si le niveau courant est au moins [expert].
  bool get isAtLeastExpert => index >= SpecForgeInfoLevel.expert.index;

  /// Résout un [SpecForgeInfoLevel] depuis son [id], avec repli sur [normal].
  static SpecForgeInfoLevel fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) return SpecForgeInfoLevel.normal;
    final normalized = raw.trim().toLowerCase();
    for (final value in SpecForgeInfoLevel.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return SpecForgeInfoLevel.normal;
  }
}

/// Niveau de maîtrise du métier choisi ([SpecForgeRole]).
enum SpecForgeRoleLevel {
  /// Pratique guidée et équilibrée pour le rôle choisi.
  intermediate(
    id: 'intermediate',
    label: 'Intermédiaire',
    shortLabel: 'Interm.',
    description: 'Repères guidés et vocabulaire accessible pour ce métier',
    icon: Icons.school_outlined,
  ),

  /// Maîtrise avancée du rôle choisi avec options et détails métier approfondis.
  expert(
    id: 'expert',
    label: 'Expert',
    shortLabel: 'Exp.',
    description: 'Vue avancée et terminologie approfondie du métier choisi',
    icon: Icons.workspace_premium_outlined,
  );

  const SpecForgeRoleLevel({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.icon,
  });

  /// Identifiant stable persisté en préférences locales.
  final String id;

  /// Libellé complet du niveau métier.
  final String label;

  /// Libellé compact affiché dans l'AppBar.
  final String shortLabel;

  /// Description concise du niveau métier.
  final String description;

  /// Icône représentative du niveau métier.
  final IconData icon;

  /// Indique si le niveau métier actif est [intermediate].
  bool get isIntermediate => this == SpecForgeRoleLevel.intermediate;

  /// Indique si le niveau métier actif est [expert].
  bool get isExpert => this == SpecForgeRoleLevel.expert;

  /// Résout un [SpecForgeRoleLevel] depuis son [id], avec repli sur [intermediate].
  static SpecForgeRoleLevel fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return SpecForgeRoleLevel.intermediate;
    }
    final normalized = raw.trim().toLowerCase();
    for (final value in SpecForgeRoleLevel.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return SpecForgeRoleLevel.intermediate;
  }
}

/// Mode d'interaction dans les IHM (`Lecteur` lecture seule ou `Éditeur`).
enum SpecForgeInteractionMode {
  /// Consultation seule : masque les boutons/icônes de création, modification et suppression.
  reader(
    id: 'reader',
    label: 'Lecteur',
    shortLabel: 'Lecteur',
    description:
        'Lecture seule : masque les actions de création, modification et suppression',
    icon: Icons.visibility_outlined,
  ),

  /// Édition complète : création, modification et suppression activées.
  editor(
    id: 'editor',
    label: 'Éditeur',
    shortLabel: 'Éditeur',
    description:
        'Édition complète : actions de création, modification et suppression actives',
    icon: Icons.edit_outlined,
  );

  const SpecForgeInteractionMode({
    required this.id,
    required this.label,
    required this.shortLabel,
    required this.description,
    required this.icon,
  });

  /// Identifiant stable persisté en préférences locales.
  final String id;

  /// Libellé complet du mode d'utilisation.
  final String label;

  /// Libellé compact affiché dans l'AppBar.
  final String shortLabel;

  /// Description concise du mode d'utilisation.
  final String description;

  /// Icône représentative du mode d'utilisation.
  final IconData icon;

  /// Indique si le mode lecture seule est actif.
  bool get isReader => this == SpecForgeInteractionMode.reader;

  /// Indique si le mode édition est actif.
  bool get isEditor => this == SpecForgeInteractionMode.editor;

  /// Résout un [SpecForgeInteractionMode] depuis son [id], avec repli sur [editor].
  static SpecForgeInteractionMode fromId(String? raw) {
    if (raw == null || raw.trim().isEmpty) {
      return SpecForgeInteractionMode.editor;
    }
    final normalized = raw.trim().toLowerCase();
    for (final value in SpecForgeInteractionMode.values) {
      if (value.id == normalized || value.name.toLowerCase() == normalized) {
        return value;
      }
    }
    return SpecForgeInteractionMode.editor;
  }
}

/// Combinaison immuable d'un [SpecForgeRole], d'un [SpecForgeRoleLevel],
/// d'un [SpecForgeInfoLevel] et d'un [SpecForgeInteractionMode] formant
/// le prisme de visualisation/utilisation actif dans les IHM.
@immutable
class SpecForgePrism {
  /// Crée un prisme de visualisation/utilisation.
  const SpecForgePrism({
    this.role = SpecForgeRole.architect,
    this.roleLevel = SpecForgeRoleLevel.intermediate,
    this.infoLevel = SpecForgeInfoLevel.normal,
    this.interactionMode = SpecForgeInteractionMode.editor,
    this.showAiChat = true,
  });

  /// Prisme par défaut (`Architect`, `Intermédiaire`, `Normal`, `Éditeur`).
  static const SpecForgePrism defaultPrism = SpecForgePrism();

  /// Rôle actif de l'utilisateur.
  final SpecForgeRole role;

  /// Niveau d'expertise dans le [role] choisi (`Intermédiaire` ou `Expert`).
  final SpecForgeRoleLevel roleLevel;

  /// Niveau de détail affiché dans les écrans (`Light`, `Normal`, `Expert`).
  final SpecForgeInfoLevel infoLevel;

  /// Mode d'utilisation actif (`Lecteur` lecture seule ou `Éditeur`).
  final SpecForgeInteractionMode interactionMode;

  /// Affiche les panneaux de chat IA à gauche des espaces de travail.
  final bool showAiChat;

  /// Indique si l'interface est en mode lecture seule (`Lecteur`).
  bool get isReadOnly => interactionMode.isReader;

  /// Indique si l'utilisateur peut créer, modifier ou supprimer (`Éditeur`).
  bool get canEdit => interactionMode.isEditor;

  /// Indique si le prisme actif est déjà en mode `Architect` + `Expert métier` + `Info Expert`.
  bool get isArchitectExpert =>
      role == SpecForgeRole.architect &&
      roleLevel.isExpert &&
      infoLevel.isExpert;

  /// Retourne une copie forcée en affichage `Architect · Expert` (niveau métier
  /// et niveau d'information `Expert`), tout en préservant [interactionMode].
  SpecForgePrism toArchitectExpert() => SpecForgePrism(
    role: SpecForgeRole.architect,
    roleLevel: SpecForgeRoleLevel.expert,
    infoLevel: SpecForgeInfoLevel.expert,
    interactionMode: interactionMode,
    showAiChat: showAiChat,
  );

  /// Indique si ce prisme correspond à la configuration par défaut.
  bool get isDefault =>
      role == defaultPrism.role &&
      roleLevel == defaultPrism.roleLevel &&
      infoLevel == defaultPrism.infoLevel &&
      interactionMode == defaultPrism.interactionMode &&
      showAiChat == defaultPrism.showAiChat;

  /// Libellé compact destiné à la pilule de l'AppBar (ex. `Architect · Normal`,
  /// `Product (Exp.) · Light · Lecteur`).
  String get compactLabel {
    final rolePart = roleLevel.isExpert
        ? '${role.shortLabel} (${roleLevel.shortLabel})'
        : role.shortLabel;
    final modeSuffix = interactionMode.isReader
        ? ' · ${interactionMode.shortLabel}'
        : '';
    return '$rolePart · ${infoLevel.shortLabel}$modeSuffix';
  }

  /// Info-bulle descriptive du prisme actif.
  String get tooltip =>
      'Prisme d’affichage : ${role.label} (${roleLevel.label}) · '
      'Info ${infoLevel.label} · Mode ${interactionMode.label}\n'
      '${role.description}\n'
      '${infoLevel.description}\n'
      '${interactionMode.description}';

  /// Retourne `true` si [infoLevel] est supérieur ou égal à [minLevel].
  bool matchesLevel(SpecForgeInfoLevel minLevel) =>
      infoLevel.index >= minLevel.index;

  /// Retourne `true` si [roleLevel] est supérieur ou égal à [minRoleLevel].
  bool matchesRoleLevel(SpecForgeRoleLevel minRoleLevel) =>
      roleLevel.index >= minRoleLevel.index;

  /// Retourne `true` si [roles] est vide ou contient le [role] courant.
  bool matchesRole(Set<SpecForgeRole> roles) =>
      roles.isEmpty || roles.contains(role);

  /// Retourne `true` si cet élément correspond aux critères demandés.
  bool matches({
    Set<SpecForgeRole> roles = const <SpecForgeRole>{},
    SpecForgeRoleLevel minRoleLevel = SpecForgeRoleLevel.intermediate,
    SpecForgeInfoLevel minLevel = SpecForgeInfoLevel.light,
    bool requireEdit = false,
  }) =>
      matchesRole(roles) &&
      matchesRoleLevel(minRoleLevel) &&
      matchesLevel(minLevel) &&
      (!requireEdit || canEdit);

  /// Retourne une copie modifiée du prisme.
  SpecForgePrism copyWith({
    SpecForgeRole? role,
    SpecForgeRoleLevel? roleLevel,
    SpecForgeInfoLevel? infoLevel,
    SpecForgeInteractionMode? interactionMode,
    bool? showAiChat,
  }) => SpecForgePrism(
    role: role ?? this.role,
    roleLevel: roleLevel ?? this.roleLevel,
    infoLevel: infoLevel ?? this.infoLevel,
    interactionMode: interactionMode ?? this.interactionMode,
    showAiChat: showAiChat ?? this.showAiChat,
  );

  /// Sérialise le prisme en JSON.
  Map<String, Object?> toJson() => <String, Object?>{
    'role': role.id,
    'roleLevel': roleLevel.id,
    'infoLevel': infoLevel.id,
    'interactionMode': interactionMode.id,
    'showAiChat': showAiChat,
  };

  /// Désérialise un [SpecForgePrism] depuis un objet JSON.
  factory SpecForgePrism.fromJson(Map<String, Object?>? json) {
    if (json == null) return defaultPrism;
    return SpecForgePrism(
      role: SpecForgeRole.fromId(json['role'] as String?),
      roleLevel: SpecForgeRoleLevel.fromId(json['roleLevel'] as String?),
      infoLevel: SpecForgeInfoLevel.fromId(json['infoLevel'] as String?),
      interactionMode: SpecForgeInteractionMode.fromId(
        json['interactionMode'] as String?,
      ),
      showAiChat: json['showAiChat'] as bool? ?? true,
    );
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is SpecForgePrism &&
          other.role == role &&
          other.roleLevel == roleLevel &&
          other.infoLevel == infoLevel &&
          other.interactionMode == interactionMode &&
          other.showAiChat == showAiChat;

  @override
  int get hashCode =>
      Object.hash(role, roleLevel, infoLevel, interactionMode, showAiChat);

  @override
  String toString() =>
      'SpecForgePrism(role: ${role.id}, roleLevel: ${roleLevel.id}, '
      'level: ${infoLevel.id}, mode: ${interactionMode.id}, '
      'showAiChat: $showAiChat)';
}

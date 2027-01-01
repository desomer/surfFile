/// Portée réactive globale du prisme de visualisation/utilisation
/// ([SpecForgePrismScope]), du service IA ([SpecAiServiceScope]) et utilitaire
/// déclaratif [PrismVisibility].
library;

import 'package:material_ui/material_ui.dart';

import '../ai/spec_ai_service.dart';
import '../models/spec_forge_page_visibility.dart';
import '../models/spec_forge_prism.dart';
import '../services/spec_forge_page_visibility_controller.dart';
import '../services/spec_forge_prism_controller.dart';

/// Expose le [SpecAiService] actif à l'ensemble de l'arbre de widgets afin que
/// les boîtes de dialogue transverses (comme le visualiseur Markdown) puissent
/// invoquer le fournisseur IA configuré sans le passer explicitement partout.
class SpecAiServiceScope extends InheritedWidget {
  /// Crée une portée exposant [aiService].
  const SpecAiServiceScope({
    required this.aiService,
    required super.child,
    super.key,
  });

  /// Service IA actif de l'application.
  final SpecAiService aiService;

  /// Retourne le [SpecAiService] exposé par un ancêtre, ou `null` si absent.
  static SpecAiService? maybeOf(BuildContext context) {
    final scope = context
        .getInheritedWidgetOfExactType<SpecAiServiceScope>();
    return scope?.aiService;
  }

  @override
  bool updateShouldNotify(SpecAiServiceScope oldWidget) =>
      aiService != oldWidget.aiService;
}

/// Expose le [SpecForgePrismController] à l'ensemble de l'arbre de widgets de
/// `super_spec_forge` afin que toute IHM puisse s'adapter réactivement au
/// rôle ([SpecForgeRole]) et au niveau d'information ([SpecForgeInfoLevel]).
class SpecForgePrismScope extends InheritedNotifier<SpecForgePrismController> {
  /// Crée une portée reliée à [controller].
  const SpecForgePrismScope({
    required SpecForgePrismController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// Applique le prisme d'une page sans changer les préférences globales.
  static Widget override({
    required SpecForgePrism prism,
    required Widget child,
  }) => _SpecForgePrismOverride(prism: prism, child: child);

  /// Retourne le [SpecForgePrism] actif en abonnant [context] aux changements.
  ///
  /// Prend en compte une éventuelle surcharge locale (par exemple une carte
  /// passée individuellement en affichage `Architect · Expert` via
  /// [PrismCardExpertScope]), sinon le [SpecForgePrismScope] parent, ou
  /// [SpecForgePrism.defaultPrism] en dernier recours.
  static SpecForgePrism of(BuildContext context) {
    final override = context
        .dependOnInheritedWidgetOfExactType<_SpecForgePrismOverride>();
    if (override != null) return override.prism;
    final scope = context
        .dependOnInheritedWidgetOfExactType<SpecForgePrismScope>();
    return scope?.notifier?.value ?? SpecForgePrism.defaultPrism;
  }

  /// Retourne le [SpecForgePrism] actif, ou `null` si aucun scope parent n'existe.
  static SpecForgePrism? maybeOf(BuildContext context) {
    final override = context
        .dependOnInheritedWidgetOfExactType<_SpecForgePrismOverride>();
    if (override != null) return override.prism;
    final scope = context
        .dependOnInheritedWidgetOfExactType<SpecForgePrismScope>();
    return scope?.notifier?.value;
  }

  /// Retourne le [SpecForgePrismController] parent, en écoutant les changements
  /// uniquement si [listen] vaut `true`.
  static SpecForgePrismController? controllerOf(
    BuildContext context, {
    bool listen = false,
  }) {
    final scope = listen
        ? context.dependOnInheritedWidgetOfExactType<SpecForgePrismScope>()
        : context.getInheritedWidgetOfExactType<SpecForgePrismScope>();
    return scope?.notifier;
  }
}

/// Widget déclaratif affichant [child] uniquement lorsque le prisme actif
/// satisfait [minLevel], [minRoleLevel], [roles] et [requireEdit], sinon [fallback].
class PrismVisibility extends StatelessWidget {
  /// Crée un garde de visibilité piloté par [SpecForgePrismScope].
  const PrismVisibility({
    required this.child,
    this.minLevel = SpecForgeInfoLevel.light,
    this.minRoleLevel = SpecForgeRoleLevel.intermediate,
    this.roles = const <SpecForgeRole>{},
    this.requireEdit = false,
    this.fallback = const SizedBox.shrink(),
    super.key,
  });

  /// Niveau d'information minimal requis pour afficher [child].
  final SpecForgeInfoLevel minLevel;

  /// Niveau métier minimal requis pour afficher [child].
  final SpecForgeRoleLevel minRoleLevel;

  /// Ensemble des rôles autorisés (vide = tous les rôles).
  final Set<SpecForgeRole> roles;

  /// Lorsque `true`, masque [child] en mode [SpecForgeInteractionMode.reader].
  final bool requireEdit;

  /// Widget affiché lorsque le prisme satisfait les critères.
  final Widget child;

  /// Widget de remplacement lorsque les critères ne sont pas satisfaits.
  final Widget fallback;

  @override
  Widget build(BuildContext context) {
    final prism = SpecForgePrismScope.of(context);
    if (prism.matches(
      roles: roles,
      minRoleLevel: minRoleLevel,
      minLevel: minLevel,
      requireEdit: requireEdit,
    )) {
      return child;
    }
    return fallback;
  }
}

/// Expose le [SpecForgePageVisibilityController] à l'ensemble de l'arbre de
/// widgets afin que chaque page configurable s'adapte en temps réel aux
/// réglages de l'onglet « Configuration Page en cours ».
class SpecForgePageVisibilityScope
    extends InheritedNotifier<SpecForgePageVisibilityController> {
  /// Crée une portée reliée à [controller].
  const SpecForgePageVisibilityScope({
    required SpecForgePageVisibilityController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// Retourne les surcharges courantes (ou [SpecForgePageVisibilityOverrides.empty]
  /// si aucune portée parente n'est présente).
  static SpecForgePageVisibilityOverrides of(BuildContext context) {
    final scope = context
        .dependOnInheritedWidgetOfExactType<SpecForgePageVisibilityScope>();
    return scope?.notifier?.value ?? SpecForgePageVisibilityOverrides.empty;
  }

  /// Retourne le contrôleur parent, en écoutant uniquement si [listen] vaut `true`.
  static SpecForgePageVisibilityController? controllerOf(
    BuildContext context, {
    bool listen = false,
  }) {
    final scope = listen
        ? context
              .dependOnInheritedWidgetOfExactType<SpecForgePageVisibilityScope>()
        : context
              .getInheritedWidgetOfExactType<SpecForgePageVisibilityScope>();
    return scope?.notifier;
  }

  /// Indique de façon réactive si [notionId] sur [descriptor] est visible pour
  /// le profil métier actif (`SpecForgePrismScope.of(context)` + surcharges).
  static bool isNotionVisible(
    BuildContext context, {
    required SpecForgePageVisibilityDescriptor descriptor,
    required String notionId,
  }) {
    final prism = SpecForgePrismScope.of(context);
    final overrides = of(context);
    return overrides.isVisible(
      descriptor,
      notionId,
      SpecForgeProfileKey.fromPrism(prism),
    );
  }
}

class _SpecForgePrismOverride extends InheritedWidget {
  const _SpecForgePrismOverride({required this.prism, required super.child});

  final SpecForgePrism prism;

  @override
  bool updateShouldNotify(_SpecForgePrismOverride oldWidget) =>
      prism != oldWidget.prism;
}

/// Force le mode Lecteur sur [child], sans modifier le prisme choisi par
/// l'utilisateur (ex. pages d'une feature close).
class ReadOnlyPrismScope extends StatelessWidget {
  /// Crée une portée en lecture seule.
  const ReadOnlyPrismScope({required this.child, super.key});

  /// Contenu en lecture seule.
  final Widget child;

  @override
  Widget build(BuildContext context) => _SpecForgePrismOverride(
    prism: SpecForgePrismScope.of(
      context,
    ).copyWith(interactionMode: SpecForgeInteractionMode.reader),
    child: child,
  );
}

/// Constructeur d'une carte disposant d'une bascule locale vers l'affichage
/// `Architect · Expert`.
typedef PrismCardExpertBuilder = Widget Function(
  BuildContext context,
  Widget expertToggleButton,
  bool isLocalExpertActive,
);

/// Enveloppe une carte du wizard pour lui offrir une icône « Expert »
/// permettant de la basculer localement en affichage `Architect · Expert`
/// (rôle `Architect`, niveau métier `Expert`, niveau d'information `Expert`)
/// sans modifier le prisme global ni le mode `Lecteur / Éditeur`.
class PrismCardExpertScope extends StatefulWidget {
  /// Crée une portée locale de bascule `Architect · Expert` pour une carte.
  const PrismCardExpertScope({
    required this.builder,
    this.toggleKey,
    this.iconSize = 17,
    super.key,
  });

  /// Construit la carte en recevant le contexte éventuellement surchargé,
  /// le bouton icône prêt à placer dans l'en-tête et l'état actif local.
  final PrismCardExpertBuilder builder;

  /// Clé optionnelle appliquée au bouton icône Expert (pour les tests).
  final Key? toggleKey;

  /// Taille de l'icône Expert.
  final double iconSize;

  @override
  State<PrismCardExpertScope> createState() => _PrismCardExpertScopeState();
}

class _PrismCardExpertScopeState extends State<PrismCardExpertScope> {
  bool _localExpert = false;

  @override
  Widget build(BuildContext context) {
    final globalPrism = SpecForgePrismScope.of(context);
    final colors = Theme.of(context).colorScheme;
    final hideToggle = globalPrism.isArchitectExpert && !_localExpert;

    final toggleButton = hideToggle
        ? const SizedBox.shrink()
        : Tooltip(
            message: _localExpert
                ? 'Affichage Architect Expert actif sur cette carte — cliquer pour revenir au prisme global'
                : 'Passer cette carte en affichage Architect Expert',
            child: InkWell(
              key: widget.toggleKey,
              borderRadius: BorderRadius.circular(8),
              onTap: () => setState(() => _localExpert = !_localExpert),
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                padding: const EdgeInsets.all(4),
                decoration: BoxDecoration(
                  color: _localExpert
                      ? colors.primaryContainer
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(8),
                  border: _localExpert
                      ? Border.all(
                          color: colors.primary.withValues(alpha: 0.5),
                        )
                      : null,
                ),
                child: Icon(
                  _localExpert
                      ? Icons.workspace_premium_rounded
                      : Icons.workspace_premium_outlined,
                  size: widget.iconSize,
                  color: _localExpert
                      ? colors.onPrimaryContainer
                      : colors.onSurfaceVariant,
                ),
              ),
            ),
          );

    if (!_localExpert) {
      return widget.builder(context, toggleButton, false);
    }

    return _SpecForgePrismOverride(
      prism: globalPrism.toArchitectExpert(),
      child: Builder(
        builder: (innerContext) =>
            widget.builder(innerContext, toggleButton, true),
      ),
    );
  }
}

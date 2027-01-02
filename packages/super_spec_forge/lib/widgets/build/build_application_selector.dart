/// Sélecteur compact d'applicatif cible ([DomainApplicationSelector]) permettant
/// de choisir, dans **Build › Prompts agentiques**, l'applicatif interne du
/// domaine (Front Web, App Mobile, BFF, Microservice, Monolithe) ou le périmètre
/// « Domaine global ».
library;

import 'package:material_ui/material_ui.dart';

import '../../models/build_tech_stack_profile.dart';
import '../../models/domain_catalog.dart';
import '../spec_forge_glass.dart';

/// Retourne l'icône représentative d'une catégorie d'urbanisme [DomainSystemKind].
IconData iconForDomainSystemKind(DomainSystemKind kind) => switch (kind) {
  DomainSystemKind.externalApp => Icons.public_rounded,
  DomainSystemKind.openSourceTool => Icons.handyman_rounded,
  DomainSystemKind.webFront => Icons.web_rounded,
  DomainSystemKind.mobileApp => Icons.smartphone_rounded,
  DomainSystemKind.bff => Icons.mediation_rounded,
  DomainSystemKind.microservice => Icons.dns_outlined,
  DomainSystemKind.monolith => Icons.apartment_rounded,
  DomainSystemKind.worker => Icons.terminal_rounded,
  DomainSystemKind.dataStore => Icons.storage_rounded,
  DomainSystemKind.messaging => Icons.hub_rounded,
};

/// Retourne le [BuildTechStackType] recommandé pour la catégorie d'applicatif [kind],
/// ou `null` pour les outils/briques infra/applications externes hors périmètre Build.
BuildTechStackType? recommendedTechStackTypeForSystemKind(
  DomainSystemKind kind,
) => switch (kind) {
  DomainSystemKind.microservice ||
  DomainSystemKind.worker => BuildTechStackType.backendService,
  DomainSystemKind.monolith => BuildTechStackType.monolith,
  DomainSystemKind.bff => BuildTechStackType.bff,
  DomainSystemKind.webFront => BuildTechStackType.frontWeb,
  DomainSystemKind.mobileApp => BuildTechStackType.frontMobile,
  DomainSystemKind.externalApp ||
  DomainSystemKind.openSourceTool ||
  DomainSystemKind.dataStore ||
  DomainSystemKind.messaging => null,
};

/// Sélectionne le profil de stack technique recommandé pour [application] parmi
/// [techStacks] (premier profil correspondant au [BuildTechStackType] de
/// l'applicatif, avec repli sur le premier profil du catalogue).
BuildTechStackProfile? recommendedTechStackForApplication(
  Microservice? application,
  List<BuildTechStackProfile> techStacks,
) {
  if (techStacks.isEmpty) return null;
  if (application != null) {
    final targetType = recommendedTechStackTypeForSystemKind(application.kind);
    if (targetType != null) {
      final exact = techStacks
          .where((stack) => stack.stackType == targetType)
          .firstOrNull;
      if (exact != null) return exact;
      if (targetType == BuildTechStackType.monolith) {
        final backend = techStacks
            .where((stack) => stack.stackType.isBackendHexagonal)
            .firstOrNull;
        if (backend != null) return backend;
      }
      if (targetType.isFrontend) {
        final frontend = techStacks
            .where((stack) => stack.stackType.isFrontend)
            .firstOrNull;
        if (frontend != null) return frontend;
      }
    }
  }
  return techStacks.first;
}

/// Sélecteur compact permettant de cibler un applicatif interne du domaine
/// (ou le périmètre **Domaine global**) dans les barres d'outils Build.
class DomainApplicationSelector extends StatelessWidget {
  /// Crée le sélecteur d'applicatif cible.
  const DomainApplicationSelector({
    required this.applications,
    required this.selectedApplicationId,
    required this.onChanged,
    this.dropdownKey,
    super.key,
  });

  /// Applicatifs internes constructibles disponibles pour le domaine actif.
  final List<Microservice> applications;

  /// Identifiant de l'applicatif actuellement sélectionné, ou `null` pour « Domaine global ».
  final String? selectedApplicationId;

  /// Déclenché lorsque l'utilisateur change d'applicatif cible.
  final ValueChanged<String?> onChanged;

  /// Clé optionnelle appliquée au `DropdownButton`.
  final Key? dropdownKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effectiveValue = applications.any((a) => a.id == selectedApplicationId)
        ? selectedApplicationId
        : null;

    return Tooltip(
      message: 'Applicatif cible du domaine applicatif pour les prompts agentiques',
      child: Container(
        height: 32,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: effectiveValue != null
                ? colors.secondary
                : colors.outlineVariant,
          ),
          color: effectiveValue != null
              ? colors.secondaryContainer.withValues(alpha: 0.45)
              : SpecForgeGlass.fill(colors),
        ),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String?>(
            key: dropdownKey,
            value: effectiveValue,
            isDense: true,
            style: theme.textTheme.labelMedium?.copyWith(
              color: colors.onSurface,
            ),
            selectedItemBuilder: (context) => [
              const Row(
                mainAxisSize: MainAxisSize.min,
                spacing: 6,
                children: [
                  Icon(Icons.domain_rounded, size: 14),
                  Text('Domaine applicatif global'),
                ],
              ),
              for (final app in applications)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 210),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(iconForDomainSystemKind(app.kind), size: 14),
                      Flexible(
                        child: Text(
                          app.name,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 5,
                          vertical: 1,
                        ),
                        decoration: BoxDecoration(
                          color: colors.surfaceContainerHighest,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          app.kind.shortLabel,
                          style: theme.textTheme.labelSmall?.copyWith(
                            fontSize: 10,
                            fontWeight: FontWeight.w600,
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            items: [
              const DropdownMenuItem<String?>(
                value: null,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  spacing: 6,
                  children: [
                    Icon(Icons.domain_rounded, size: 14),
                    Text('Domaine applicatif global'),
                  ],
                ),
              ),
              for (final app in applications)
                DropdownMenuItem<String?>(
                  value: app.id,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    spacing: 6,
                    children: [
                      Icon(iconForDomainSystemKind(app.kind), size: 14),
                      Flexible(
                        child: Text(
                          '${app.name} (${app.kind.shortLabel})',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
            onChanged: onChanged,
          ),
        ),
      ),
    );
  }
}

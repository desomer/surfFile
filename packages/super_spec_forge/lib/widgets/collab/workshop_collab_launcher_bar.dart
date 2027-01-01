/// Barre compacte de lancement du **Party Mode** et de l'**Advanced Elicitation**
/// intégrée dans `SpecChatComposer` pour tous les ateliers SpecForge
/// ([WorkshopCollabLauncherConfig], [WorkshopCollabLauncherBar]).
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../models/collab/elicitation_lens.dart';
import '../../models/collab/workshop_collab_session.dart';
import '../../models/collab/workshop_collab_target.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_chat_focus.dart';
import '../spec_forge_tooltip.dart';
import 'workshop_collab_dialog.dart';

/// Configuration immuable passée à `SpecChatComposer` pour activer les boutons
/// **Party Mode** et **Élicitation avancée** sur un panneau de chat IA.
@immutable
class WorkshopCollabLauncherConfig {
  /// Crée une configuration de lancement collaboratif pour [target].
  const WorkshopCollabLauncherConfig({
    required this.controller,
    required this.target,
    this.useViewFocus = true,
    this.readOnlyOverride,
  });

  /// Contrôleur principal SpecForge.
  final SpecForgeController controller;

  /// Descripteur de l'atelier cible (contexte, presets, callback de handoff).
  final WorkshopCollabTarget target;

  /// Désactivé si l'atelier transmet déjà la sélection dans son contexte typé.
  final bool useViewFocus;

  /// Surcharge optionnelle du mode lecture seule.
  final bool? readOnlyOverride;
}

/// Puce compacte **Party Mode** (avec compteur d'historique `.local/`) et menu
/// rapide **Élicitation** (3 lentilles recommandées + dialogue complet).
class WorkshopCollabLauncherBar extends StatelessWidget {
  /// Crée les déclencheurs collaboratifs pour [config].
  const WorkshopCollabLauncherBar({
    required this.config,
    required this.sending,
    this.keyPrefix = 'spec-chat',
    super.key,
  });

  /// Configuration de ciblage de l'atelier.
  final WorkshopCollabLauncherConfig config;

  /// Désactive le lancement lorsqu'un tour IA est en cours.
  final bool sending;

  /// Préfixe des clés de widgets.
  final String keyPrefix;

  Future<void> _open(
    BuildContext context,
    WorkshopCollabMode mode, {
    required WorkshopCollabTarget target,
    ElicitationLens? quickLaunchLens,
  }) async {
    if (!context.mounted || config.controller.isSending) {
      return;
    }
    await showWorkshopCollabDialog(
      context,
      controller: config.controller,
      target: target,
      initialMode: mode,
      quickLaunchLens: quickLaunchLens,
      readOnlyOverride: config.readOnlyOverride,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final controller = config.controller;
    final focus = SpecChatFocus.watch(context);
    final base = config.target;
    final target = !config.useViewFocus || focus.items.isEmpty
        ? base
        : WorkshopCollabTarget(
            scopeKey: focus.scopeKey(base.scopeKey),
            workshopKind: base.workshopKind,
            title: base.title,
            subtitle: [
              if (base.subtitle.isNotEmpty) base.subtitle,
              focus.items.values.join(', '),
            ].join(' · '),
            supportsNativeApply: base.supportsNativeApply,
            contextInspectionBuilder: () =>
                focus.inspection(base.contextInspectionBuilder()),
            onApplyToNativeAgent: base.onApplyToNativeAgent,
            codebaseRootsResolver: base.codebaseRootsResolver,
            recommendedParticipantIds: base.recommendedParticipantIds,
            recommendedLensIds: base.recommendedLensIds,
          );

    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        final historyCount = controller.workshopCollabSessionCountForScope(
          target.scopeKey,
        );
        final recommendedLenses = ElicitationCatalog.recommendedFor(
          target.workshopKind,
          overrideIds: target.recommendedLensIds,
          customLenses: controller.workshopCollabCustomPresets.customLenses,
        );
        final disabled = sending || controller.isSending;

        return Wrap(
          spacing: 6,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            SpecForgeTooltip(
              title: 'Party Mode · Table ronde multi-agents',
              message:
                  'Réunit plusieurs personas IA (PO, Architecte, QA, Sécurité…) '
                  'autour de cet atelier en lecture seule, puis propose des '
                  'actions cochables à appliquer via l’agent natif.',
              icon: Icons.groups_rounded,
              child: ActionChip(
                key: ValueKey('$keyPrefix-party-mode-btn'),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                avatar: Icon(
                  Icons.groups_rounded,
                  size: 15,
                  color: colors.primary,
                ),
                label: Text(
                  historyCount > 0 ? 'Party Mode ($historyCount)' : 'Party Mode',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                onPressed: disabled
                    ? null
                    : () => unawaited(
                        _open(context, WorkshopCollabMode.partyMode, target: target),
                      ),
              ),
            ),
            PopupMenuButton<String>(
              key: ValueKey('$keyPrefix-elicitation-menu-btn'),
              enabled: !disabled,
              constraints: const BoxConstraints(minWidth: 280, maxWidth: 360),
              tooltip:
                  'Advanced Elicitation : challenger cet atelier avec une lentille experte',
              onSelected: (value) {
                unawaited(
                  _open(
                    context,
                    WorkshopCollabMode.elicitation,
                    target: target,
                    quickLaunchLens: value == '__open_all__'
                        ? null
                        : ElicitationCatalog.byId(
                            value,
                            customLenses: controller
                                .workshopCollabCustomPresets.customLenses,
                          ),
                  ),
                );
              },
              itemBuilder: (context) => <PopupMenuEntry<String>>[
                PopupMenuItem<String>(
                  enabled: false,
                  height: 28,
                  child: Text(
                    'Lentilles recommandées (${target.workshopKind.label})',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                for (final lens in recommendedLenses)
                  PopupMenuItem<String>(
                    value: lens.id,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(
                          lens.name,
                          style: theme.textTheme.bodySmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          lens.description,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                const PopupMenuDivider(),
                const PopupMenuItem<String>(
                  value: '__open_all__',
                  child: Row(
                    children: [
                      Icon(Icons.tune_rounded, size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Toutes les lentilles (10+) & multi-sélection…',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              child: IgnorePointer(
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  avatar: Icon(
                    Icons.psychology_alt_rounded,
                    size: 15,
                    color: colors.secondary,
                  ),
                  label: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        'Élicitation',
                        style: theme.textTheme.labelSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(width: 2),
                      Icon(
                        Icons.arrow_drop_down_rounded,
                        size: 16,
                        color: colors.onSurfaceVariant,
                      ),
                    ],
                  ),
                  onPressed: disabled ? null : () {},
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

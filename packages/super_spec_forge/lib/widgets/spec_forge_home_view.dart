/// Accueil du menu : première visite, prochaine action, avancement,
/// raccourcis par rôle et reprise ([SpecForgeHomeView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_feature_handoff.dart';
import '../models/spec_forge_journey.dart';
import '../models/spec_forge_navigation_catalog.dart';
import '../models/spec_forge_prism.dart';
import '../services/spec_project_store.dart';
import 'spec_forge_glass.dart';
import 'spec_forge_prism_scope.dart';
import 'spec_forge_progress_mark.dart';

/// Page « Accueil » du menu.
class SpecForgeHomeView extends StatelessWidget {
  /// Crée l'accueil ; [journey] est `null` lorsqu'aucun projet n'est ouvert.
  const SpecForgeHomeView({
    required this.journey,
    required this.recentProjects,
    required this.recentPages,
    required this.onOpenPage,
    required this.onOpenSection,
    required this.onOpenNextAction,
    required this.onOpenProject,
    required this.onHandoff,
    required this.onSelectRole,
    this.featureSelector,
    super.key,
  });

  /// Avancement du projet ouvert.
  final SpecForgeJourney? journey;

  /// Sélecteur de la feature en cours, affiché en tête lorsqu'un projet est
  /// ouvert.
  final Widget? featureSelector;

  /// Projets récents du workspace.
  final List<SpecProjectSummary> recentProjects;

  /// Dernières pages ouvertes, la plus récente en tête.
  final List<SpecForgeNavPage> recentPages;

  /// Ouvre une page.
  final ValueChanged<SpecForgeNavPage> onOpenPage;

  /// Ouvre la page d'une rubrique.
  final ValueChanged<SpecForgeNavSection> onOpenSection;

  /// Ouvre la prochaine action.
  final ValueChanged<SpecForgeNextAction> onOpenNextAction;

  /// Ouvre un projet récent.
  final ValueChanged<SpecProjectSummary> onOpenProject;

  /// Déplace le relais de la feature active ; `null` pendant une réponse de l'IA.
  final ValueChanged<SpecFeatureHandoffStep>? onHandoff;

  /// Change le rôle affiché.
  final ValueChanged<SpecForgeRole> onSelectRole;

  static const int _maxRecentProjects = 5;

  static const Map<SpecForgeRole, List<(String, String)>> _wantsByRole =
      <SpecForgeRole, List<(String, String)>>{
        SpecForgeRole.product: <(String, String)>[
          ('Découper le projet en features', 'initiatives'),
          ('Décrire les écrans', 'ux_wizard'),
          ('Chiffrer le projet', 'cost_wizard'),
          ('Partager la documentation', 'project_documentation'),
          ('Importer le métier existant', 'reverse_spec'),
        ],
        SpecForgeRole.architect: <(String, String)>[
          ('Mesurer l’impact sur le SI', 'si_impact'),
          ('Explorer le plan du SI', 'architecture_plan'),
          ('Prendre une décision d’architecture', 'architecture_decisions'),
          ('Vérifier la cohérence du projet', 'project_audit'),
          ('Importer une API existante', 'reverse_design_backend_api'),
        ],
        SpecForgeRole.dev: <(String, String)>[
          ('Voir le backlog', 'build_backlog'),
          ('Consulter les contrats', 'models_contracts'),
          ('Préparer un prompt pour l’IA', 'agentic_prompts'),
          ('Écrire des scénarios de test', 'qa_wizard'),
          ('Exporter le dossier technique', 'openspec'),
        ],
      };

  void _openId(String id) => onOpenPage(SpecForgeNavSection.locate(id)!.page);

  @override
  Widget build(BuildContext context) {
    final current = journey;
    // Occupe toute la hauteur : sans cela, un contenu court est centré.
    return SizedBox.expand(
      child: SingleChildScrollView(
        key: const ValueKey('spec-forge-home-view'),
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: current == null
              ? _buildWithoutProject()
              : _buildWithProject(context, current),
        ),
      ),
    );
  }

  List<Widget> _buildWithoutProject() {
    final isFirstVisit = recentProjects.isEmpty;
    // Un projet clos n'est proposé que s'il n'y a rien d'autre à reprendre.
    final open = [
      for (final project in recentProjects)
        if (!project.isClosed) project,
    ];
    final proposed = open.isEmpty ? recentProjects : open;
    return <Widget>[
      if (isFirstVisit)
        _Hero(
          caption: 'Première visite',
          title: 'Découvrir SpecForge',
          detail:
              'Atouts, parcours 360° et architecture, avant de créer votre '
              'premier projet.',
          action: 'Voir la présentation',
          onPressed: () => _openId('landing'),
        )
      else
        _Hero(
          caption: 'Aucun projet ouvert',
          title: open.isEmpty
              ? 'Consulter ${proposed.first.name}'
              : 'Reprendre ${proposed.first.name}',
          detail: 'Dernier projet modifié',
          action: 'Ouvrir',
          onPressed: () => onOpenProject(proposed.first),
        ),
      if (proposed.length > 1)
        _LinkGroup(
          title: 'Autres projets récents',
          links: [
            for (final project
                in proposed.skip(1).take(_maxRecentProjects))
              _HomeLink(
                keyValue: 'home-project-${project.id}',
                label: project.name,
                onTap: () => onOpenProject(project),
              ),
          ],
        ),
      _LinkGroup(
        title: isFirstVisit ? 'Ou commencer directement' : 'Je veux…',
        links: [
          _pageLink('projects', 'Créer un projet'),
          if (!isFirstVisit) _pageLink('project_search', 'Trouver un projet'),
          _pageLink('reverse_spec', 'Importer l’existant'),
          _pageLink('help_notions', 'Comprendre les notions'),
          if (!isFirstVisit) _pageLink('landing', 'Découvrir SpecForge'),
        ],
      ),
    ];
  }

  List<Widget> _buildWithProject(
    BuildContext context,
    SpecForgeJourney current,
  ) {
    final prism = SpecForgePrismScope.of(context);
    final hero = _heroFor(current, prism);
    return <Widget>[
      if (featureSelector case final selector?) ...[
        const _Title('Feature en cours'),
        Align(alignment: Alignment.centerLeft, child: selector),
        const SizedBox(height: 20),
      ],
      _Hero(
        caption: current.project.isClosed
            ? 'Parcours terminé'
            : 'À faire maintenant',
        title: hero.title,
        detail: hero.detail,
        action: hero.action,
        onPressed: hero.onPressed,
        section: current.currentSection,
      ),
      // Une feature close n'a plus à être transmise.
      if (current.project.activeFeature.status.isOpen) ...[
        const SizedBox(height: 28),
        _buildRelay(context, current, prism),
      ],
      const SizedBox(height: 28),
      Wrap(
        spacing: 12,
        children: [
          const _Title('Où en est le projet'),
          if (current.currentSection case final section?)
            _CurrentStageLabel(section: section),
        ],
      ),
      Wrap(
        spacing: 10,
        runSpacing: 10,
        children: [
          for (final section in SpecForgeJourney.trackedSections)
            _ProgressTile(
              section: section,
              progress: current.progressOf(section),
              isCurrent: section == current.currentSection,
              onTap: () => onOpenSection(section),
            ),
        ],
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final wants = _LinkGroup(
            title: 'Je veux…',
            links: [
              for (final (label, id) in _wantsByRole[prism.role]!)
                _pageLink(id, label),
            ],
          );
          final resume = _LinkGroup(
            title: recentPages.isEmpty ? 'Projets' : 'Reprendre',
            links: [
              for (final page in recentPages)
                _HomeLink(
                  keyValue: 'home-recent-${page.id}',
                  label: page.label,
                  detail: SpecForgeNavSection.locate(page.id)?.section.label,
                  onTap: () => onOpenPage(page),
                ),
              _pageLink('projects', 'Changer de projet'),
              _pageLink('project_search', 'Trouver un projet'),
            ],
          );
          if (constraints.maxWidth < 640) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [wants, resume],
            );
          }
          return Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(child: wants),
              const SizedBox(width: 28),
              Expanded(child: resume),
            ],
          );
        },
      ),
      const SizedBox(height: 16),
      Align(
        alignment: Alignment.centerLeft,
        child: TextButton(
          key: const ValueKey('home-page-landing'),
          onPressed: () => _openId('landing'),
          child: const Text('Découvrir SpecForge'),
        ),
      ),
    ];
  }

  /// Action mise en avant, selon le métier qui a la main. Tant que le relais
  /// n'a jamais servi, l'avancement seul décide : il ne gêne pas une personne
  /// qui travaille seule.
  _HeroContent _heroFor(SpecForgeJourney current, SpecForgePrism prism) {
    final feature = current.project.activeFeature;
    final handoff = feature.handoff;
    final next = current.nextAction;
    final open = prism.canEdit ? 'Continuer' : 'Consulter';
    if (next.isClosing ||
        handoff.isInitial ||
        (handoff.step == SpecFeatureHandoffStep.product &&
            prism.role == SpecForgeRole.product)) {
      return (
        title: next.title,
        detail: current.project.isClosed
            ? next.detail
            : '${feature.displayLabel} · ${next.detail}',
        action: next.actionLabel ?? open,
        onPressed: () => onOpenNextAction(next),
      );
    }
    final section = switch (handoff.step) {
      SpecFeatureHandoffStep.product => SpecForgeNavSection.specify,
      SpecFeatureHandoffStep.architect => SpecForgeNavSection.design,
      SpecFeatureHandoffStep.dev ||
      SpecFeatureHandoffStep.taken => SpecForgeNavSection.build,
    };
    if (handoff.step == SpecFeatureHandoffStep.taken) {
      return (
        title: '${feature.name} est prise en charge',
        detail: 'Construire › Backlog',
        action: 'Voir le backlog',
        onPressed: () => _openId('build_backlog'),
      );
    }
    if (handoff.step.role != prism.role) {
      return (
        title: 'La main est ${handoff.step.recipient}',
        detail: 'Rien à faire en rôle ${prism.role.label} sur ${feature.name}',
        action: 'Consulter',
        onPressed: () => onOpenSection(section),
      );
    }
    final incomplete = SpecForgeJourney.incompleteRulesCount(feature);
    return (
      title: '${section.label} ${feature.name}',
      detail:
          'Transmise par ${handoff.step.previous!.label}'
          '${incomplete == 0 ? '' : ', avec ${_incompleteRules(incomplete)}'}',
      action: open,
      onPressed: () => onOpenSection(section),
    );
  }

  static String _incompleteRules(int count) =>
      count == 1 ? '1 règle incomplète' : '$count règles incomplètes';

  Future<void> _transmit(
    BuildContext context,
    SpecForgeJourney current,
    SpecFeatureHandoffStep target,
  ) async {
    final feature = current.project.activeFeature;
    final incomplete = SpecForgeJourney.incompleteRulesCount(feature);
    if (feature.handoff.step == SpecFeatureHandoffStep.product &&
        incomplete > 0) {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          key: const ValueKey('handoff-warning'),
          title: Text('Transmettre ${target.recipient} ?'),
          content: Text(
            'Il reste ${_incompleteRules(incomplete)}. '
            'Le destinataire en sera informé.',
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Compléter d’abord'),
            ),
            FilledButton(
              key: const ValueKey('handoff-confirm-btn'),
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Transmettre quand même'),
            ),
          ],
        ),
      );
      if (confirmed != true) return;
    }
    onHandoff?.call(target);
  }

  Widget _buildRelay(
    BuildContext context,
    SpecForgeJourney current,
    SpecForgePrism prism,
  ) {
    final feature = current.project.activeFeature;
    final step = feature.handoff.step;
    final next = step.next;
    final previous = step.previous;
    final holder = step.role;
    final canMove = prism.canEdit;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _Title('Qui a la main sur ${feature.name}'),
        Wrap(
          spacing: 10,
          runSpacing: 10,
          children: [
            for (final item in SpecFeatureHandoffStep.values)
              if (item.role != null)
                _RelayTile(
                  label: item.label,
                  isCurrent: item == step,
                  state: item == step
                      ? 'A la main'
                      : item.index > step.index
                      ? 'En attente'
                      : item == SpecFeatureHandoffStep.dev
                      ? 'Pris en charge'
                      : 'Transmis',
                ),
          ],
        ),
        const SizedBox(height: 10),
        Wrap(
          spacing: 8,
          runSpacing: 8,
          children: [
            if (canMove && next != null)
              FilledButton.tonal(
                key: const ValueKey('handoff-next-btn'),
                onPressed: onHandoff == null
                    ? null
                    : () => _transmit(context, current, next),
                child: Text(
                  next == SpecFeatureHandoffStep.taken
                      ? 'Prendre en charge'
                      : 'Transmettre ${next.recipient}',
                ),
              ),
            if (canMove && previous != null)
              OutlinedButton(
                key: const ValueKey('handoff-previous-btn'),
                onPressed: onHandoff == null
                    ? null
                    : () => onHandoff!(previous),
                child: Text(
                  step == SpecFeatureHandoffStep.taken
                      ? 'Annuler la prise en charge'
                      : 'Renvoyer ${previous.recipient}',
                ),
              ),
            if (holder != null &&
                holder != prism.role &&
                !feature.handoff.isInitial)
              TextButton(
                key: const ValueKey('handoff-role-btn'),
                onPressed: () => onSelectRole(holder),
                child: Text('Passer en rôle ${holder.label}'),
              ),
          ],
        ),
      ],
    );
  }

  _HomeLink _pageLink(String id, String label) => _HomeLink(
    keyValue: 'home-page-$id',
    label: label,
    onTap: () => _openId(id),
  );
}

typedef _HeroContent = ({
  String title,
  String detail,
  String action,
  VoidCallback onPressed,
});

class _RelayTile extends StatelessWidget {
  const _RelayTile({
    required this.label,
    required this.state,
    required this.isCurrent,
  });

  final String label;
  final String state;
  final bool isCurrent;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final foreground = isCurrent ? colors.onPrimary : colors.onSurface;
    return Container(
      width: 176,
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: isCurrent ? colors.primary : SpecForgeGlass.fill(colors),
        borderRadius: SpecForgeGlass.borderRadius,
        border: Border.all(
          color: isCurrent ? colors.primary : SpecForgeGlass.border(colors),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: theme.textTheme.titleSmall?.copyWith(
              color: foreground,
              fontWeight: FontWeight.w700,
            ),
          ),
          Text(
            state,
            style: theme.textTheme.bodySmall?.copyWith(color: foreground),
          ),
        ],
      ),
    );
  }
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(bottom: 10),
    child: Text(
      text,
      style: Theme.of(context).textTheme.titleMedium
          ?.copyWith(fontWeight: FontWeight.w700),
    ),
  );
}

class _Hero extends StatelessWidget {
  const _Hero({
    required this.caption,
    required this.title,
    required this.detail,
    required this.action,
    required this.onPressed,
    this.section,
  });

  final String caption;
  final String title;
  final String detail;
  final String action;
  final VoidCallback? onPressed;

  /// Étape du projet dont la teinte habille le bandeau.
  final SpecForgeNavSection? section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = section?.accentFor(theme.brightness);
    final foreground = accent == null
        ? colors.onPrimaryContainer
        : colors.onSurface;
    final hero = DecoratedBox(
      decoration: BoxDecoration(
        color: accent == null
            ? colors.primaryContainer
            : Color.alphaBlend(accent.withValues(alpha: 0.12), colors.surface),
        border: accent == null
            ? null
            : Border(left: BorderSide(color: accent, width: 6)),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: DefaultTextStyle.merge(
          style: TextStyle(color: foreground),
          child: Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 24,
            runSpacing: 16,
            children: [
              ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 620),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(caption),
                    const SizedBox(height: 4),
                    Text(
                      title,
                      key: const ValueKey('home-hero-title'),
                      style: theme.textTheme.headlineSmall?.copyWith(
                        color: foreground,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(detail),
                  ],
                ),
              ),
              FilledButton(
                key: const ValueKey('home-hero-btn'),
                onPressed: onPressed,
                child: Text(action),
              ),
            ],
          ),
        ),
      ),
    );
    return ClipRRect(borderRadius: BorderRadius.circular(14), child: hero);
  }
}

/// Rappel de l'étape actuelle, à côté du titre de l'avancement.
class _CurrentStageLabel extends StatelessWidget {
  const _CurrentStageLabel({required this.section});

  final SpecForgeNavSection section;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(top: 2, bottom: 10),
      child: Text(
        '$specForgeCurrentStageLabel : ${section.label}',
        key: const ValueKey('home-current-stage'),
        style: theme.textTheme.bodyMedium?.copyWith(
          color: section.accentFor(theme.brightness),
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _ProgressTile extends StatelessWidget {
  const _ProgressTile({
    required this.section,
    required this.progress,
    required this.isCurrent,
    required this.onTap,
  });

  final SpecForgeNavSection section;
  final SpecForgeSectionProgress progress;

  /// Vrai pour l'étape où se trouve la feature active.
  final bool isCurrent;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final accent = section.accentFor(theme.brightness) ?? colors.primary;
    return Material(
      color: isCurrent
          ? Color.alphaBlend(accent.withValues(alpha: 0.12), colors.surface)
          : SpecForgeGlass.fill(colors),
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: SpecForgeGlass.borderRadius,
        side: isCurrent
            ? BorderSide(color: accent, width: 2)
            : BorderSide(color: SpecForgeGlass.border(colors)),
      ),
      child: InkWell(
        key: ValueKey('home-progress-${section.name}'),
        borderRadius: SpecForgeGlass.borderRadius,
        onTap: onTap,
        child: SizedBox(
          width: 184,
          child: Container(
            decoration: BoxDecoration(
              border: Border(left: BorderSide(color: accent, width: 5)),
            ),
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Icon(section.icon, size: 20, color: accent),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        section.label,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(progress.label, style: theme.textTheme.bodySmall),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                SpecForgeProgressMark(progress: progress, size: 18),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _LinkGroup extends StatelessWidget {
  const _LinkGroup({required this.title, required this.links});

  final String title;
  final List<_HomeLink> links;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.only(top: 28),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [_Title(title), ...links],
    ),
  );
}

class _HomeLink extends StatelessWidget {
  const _HomeLink({
    required this.keyValue,
    required this.label,
    required this.onTap,
    this.detail,
  });

  final String keyValue;
  final String label;
  final String? detail;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => ListTile(
    key: ValueKey(keyValue),
    dense: true,
    contentPadding: const EdgeInsets.symmetric(horizontal: 8),
    title: Text(label, style: Theme.of(context).textTheme.bodyMedium),
    subtitle: detail == null ? null : Text(detail!),
    trailing: const Icon(Icons.chevron_right_rounded, size: 18),
    onTap: onTap,
  );
}

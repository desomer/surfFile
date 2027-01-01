/// Page « Mes projets » : lancer un projet depuis une idée ou depuis les domaines,
/// ou en reprendre un ([IdeaLauncherView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_stage.dart';
import '../services/domain_project_builder.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_project_store.dart';
import 'feature_closure_view.dart' show formatClosureDate;
import 'project_from_domains_dialog.dart';
import 'rename_project_dialog.dart';
import 'wizard_dialog_widgets.dart';

/// Vue d'amorçage d'un nouveau cahier d'exigence à partir d'une idée brute.
class IdeaLauncherView extends StatefulWidget {
  /// Crée l'écran d'accueil connecté au [controller].
  const IdeaLauncherView({
    required this.controller,
    this.onProjectActivated,
    this.onOpenInitiatives,
    this.onSelectWorkspace,
    super.key,
  });

  /// Contrôleur principal de forge.
  final SpecForgeController controller;

  /// Callback optionnel appelé pour démarrer directement le Wizard (Étape 1).
  final VoidCallback? onProjectActivated;

  /// Callback optionnel appelé pour ouvrir la page intermédiaire Initiatives & Features.
  final VoidCallback? onOpenInitiatives;

  /// Callback optionnel pour changer le dossier Workspace Git actif.
  final VoidCallback? onSelectWorkspace;

  @override
  State<IdeaLauncherView> createState() => _IdeaLauncherViewState();
}

class _IdeaLauncherViewState extends State<IdeaLauncherView> {
  final _nameController = TextEditingController();
  final _ideaController = TextEditingController();
  final _search = TextEditingController();
  bool _submitting = false;

  /// Choix de l'utilisateur ; `null` tant qu'il n'a ni ouvert ni fermé la saisie.
  bool? _isFormOpen;

  static const List<({String title, String idea})> _sampleIdeas = [
    (
      title: 'Gestion de flotte automobile',
      idea: 'Application de suivi d’une flotte de véhicules d’entreprise : réservations par les collaborateurs, suivi kilométrique, alertes d’entretien périodique, gestion des sinistres et refacturation par service.',
    ),
    (
      title: 'Location & maintenance matériels',
      idea: 'Plateforme B2B de location de matériel de chantier : catalogue, devis, contrats de location, check-in/check-out avec état des lieux, facturation au prorata et maintenance préventive.',
    ),
    (
      title: 'Portail SAV & tickets clients',
      idea: 'Outil de support client multi-équipes avec portail client, SLA par niveau de contrat, escalade automatique, base de connaissances et suivi des interventions terrain.',
    ),
    (
      title: 'CRM B2B',
      idea: 'Plateforme CRM B2B pour équipes commerciales : gestion des comptes clients et contacts multi-sites, suivi des pistes et opportunités dans un pipeline par étapes, devis et relances automatisées, prévisions de chiffre d’affaires et historique des interactions.',
    ),
    (
      title: 'Comptabilité',
      idea: 'Application de comptabilité générale et analytique pour PME : gestion du plan comptable, saisie et validation des écritures par journaux, rapprochement bancaire, suivi des factures clients/fournisseurs, déclarations de TVA et clôture périodique avec piste d’audit.',
    ),
    (
      title: 'Gestion RH & Paie',
      idea: 'SIRH de gestion des ressources humaines et de préparation de la paie : dossiers collaborateurs, contrats et avenants, demandes de congés et absences avec circuit d’approbation, suivi des temps, variables de paie, notes de frais et entretiens annuels.',
    ),
    (
      title: 'E-commerce & Stocks',
      idea: 'Plateforme e-commerce omnicanale et gestion des stocks : catalogue produits avec variantes et tarifs B2C/B2B, panier et commandes en ligne, réservation multi-entrepôts, réapprovisionnement sur seuils, préparation des expéditions et gestion des retours.',
    ),
    (
      title: 'Gestion de projets & Facturation temps',
      idea: 'Outil de pilotage de projets pour sociétés de services : découpage en jalons et tâches, affectation des consultants et plan de charge, saisie des feuilles de temps et frais, suivi de rentabilité forfait/régie et génération automatique de la facturation client.',
    ),
    (
      title: 'Gestion de budget IT',
      idea: 'Application de pilotage du budget IT d’une entreprise : construction budgétaire annuelle par direction et enveloppes CAPEX/OPEX, demandes d’engagement et workflows d’approbation, suivi des licences SaaS et contrats fournisseurs, rapprochement prévisionnel/engagé/réalisé et refacturation analytique interne.',
    ),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _ideaController.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _submit({bool openInitiatives = false}) async {
    final idea = _ideaController.text.trim();
    if (idea.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    try {
      await widget.controller.createProjectFromIdea(
        idea: idea,
        name: _nameController.text.trim().isEmpty
            ? null
            : _nameController.text.trim(),
      );
      if (openInitiatives && widget.onOpenInitiatives != null) {
        widget.onOpenInitiatives!.call();
      } else {
        widget.onProjectActivated?.call();
      }
    } finally {
      if (mounted) {
        setState(() => _submitting = false);
      }
    }
  }

  Future<void> _startFromDomains() async {
    final created = await showProjectFromDomainsDialog(
      context,
      controller: widget.controller,
      initialName: _nameController.text,
      initialIdea: _ideaController.text,
    );
    if (created && mounted) widget.onProjectActivated?.call();
  }

  Future<void> _openProject(String projectId) async {
    await widget.controller.openProject(projectId);
    if (mounted && widget.controller.project != null) {
      (widget.onOpenInitiatives ?? widget.onProjectActivated)?.call();
    }
  }

  Future<void> _confirmRenameProject(SpecProjectSummary summary) async {
    final nextName = await showRenameProjectDialog(
      context,
      currentName: summary.name,
      keyPrefix: 'idea-launcher-rename',
    );
    if (nextName == null || !mounted) return;
    await widget.controller.renameProject(
      projectId: summary.id,
      name: nextName,
    );
  }

  Future<void> _confirmDeleteProject(SpecProjectSummary summary) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('idea-launcher-confirm-delete-dialog'),
        title: const Text('Supprimer le projet / évolution'),
        content: Text(
          'Supprimer définitivement le projet / évolution « ${summary.name} » du workspace ?',
        ),
        actions: [
          TextButton(
            key: const ValueKey('idea-launcher-cancel-delete-btn'),
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('idea-launcher-confirm-delete-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Supprimer'),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    await widget.controller.deleteProject(summary.id);
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    key: const ValueKey('spec-projects-view'),
    listenable: widget.controller,
    builder: (context, _) {
      final all = widget.controller.recentProjects;
      final query = _search.text.trim().toLowerCase();
      final shown = [
        for (final summary in all)
          if (query.isEmpty ||
              summary.name.toLowerCase().contains(query) ||
              summary.initialIdea.toLowerCase().contains(query))
            summary,
      ];
      final recents = [
        for (final summary in shown)
          if (!summary.isClosed) summary,
      ];
      final closed = [
        for (final summary in shown)
          if (summary.isClosed) summary,
      ];
      final sources = DomainProjectBuilder.sourcesOf(
        widget.controller.domainCatalog,
      );
      // Sans projet, décrire une idée est la première chose à faire.
      final isFormOpen = _isFormOpen ?? all.isEmpty;
      return SingleChildScrollView(
        padding: const EdgeInsets.all(28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            _buildHeader(context),
            const SizedBox(height: 20),
            WizardCardGrid(
              minCardWidth: 400,
              children: [
                _StartCard(
                  key: const ValueKey('idea-launcher-idea-card'),
                  icon: Icons.lightbulb_rounded,
                  title: 'Partir d’une idée',
                  message:
                      'Décrivez votre besoin : l’IA vous guide en '
                      '${SpecForgeStage.values.length} étapes.',
                  isSelected: isFormOpen,
                  onTap: () => setState(() => _isFormOpen = !isFormOpen),
                  action: AnimatedRotation(
                    turns: isFormOpen ? 0.5 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: const Icon(Icons.expand_more_rounded),
                  ),
                ),
                _buildDomainsCard(sources),
              ],
            ),
            AnimatedSize(
              duration: const Duration(milliseconds: 180),
              alignment: Alignment.topCenter,
              child: isFormOpen
                  ? _buildIdeaForm(context)
                  : const SizedBox(width: double.infinity),
            ),
            if (all.isNotEmpty) ...[
              const SizedBox(height: 28),
              _buildProjectsTitle(context, recents.length, all.length),
              const SizedBox(height: 12),
              if (shown.isEmpty)
                const WizardEmptyState(
                  icon: Icons.search_off_rounded,
                  title: 'Aucun projet trouvé',
                  message: 'Essayez un autre mot.',
                )
              else
                _buildProjects(recents),
              if (closed.isNotEmpty)
                ExpansionTile(
                  key: const ValueKey('idea-launcher-closed-projects'),
                  tilePadding: EdgeInsets.zero,
                  shape: const Border(),
                  title: Text(
                    'Projets clos (${closed.length})',
                    style: Theme.of(context).textTheme.titleMedium
                        ?.copyWith(fontWeight: FontWeight.w700),
                  ),
                  children: [_buildProjects(closed)],
                ),
            ],
          ],
        ),
      );
    },
  );

  Widget _buildHeader(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(24),
        gradient: LinearGradient(
          colors: [colors.primaryContainer, colors.tertiaryContainer],
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 24,
          runSpacing: 12,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              spacing: 16,
              children: [
                WizardIconBadge(
                  icon: Icons.auto_awesome_rounded,
                  background: colors.primary,
                  foreground: colors.onPrimary,
                  size: 52,
                ),
                Flexible(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Que voulez-vous construire ?',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          color: colors.onPrimaryContainer,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Lancez un projet ou reprenez là où vous en étiez.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colors.onPrimaryContainer,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (widget.onSelectWorkspace != null)
              Tooltip(
                message:
                    '${widget.controller.workspaceDirectory.path}\n'
                    'Changer de workspace',
                child: TextButton.icon(
                  key: const ValueKey('idea-launcher-workspace-btn'),
                  style: TextButton.styleFrom(
                    foregroundColor: colors.onPrimaryContainer,
                  ),
                  onPressed: widget.onSelectWorkspace,
                  icon: const Icon(Icons.folder_copy_outlined, size: 18),
                  label: Text(
                    widget.controller.workspaceMetadata?.name ??
                        'Workspace actif',
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildDomainsCard(List<DomainProjectSource> sources) {
    final domains = {for (final s in sources) s.key.domainId}.length;
    final existing = sources.where((s) => s.isExisting).length;
    final onStart = sources.isEmpty || _submitting ? null : _startFromDomains;
    return _StartCard(
      icon: Icons.hub_rounded,
      title: 'Faire évoluer l’existant',
      message: sources.isEmpty
          ? 'Disponible dès qu’un domaine contient un objet métier.'
          : '${_count(domains, 'domaine', 'domaines')}, '
                '${_count(sources.length, 'objet métier', 'objets métier')} '
                'dont $existing en place.',
      onTap: onStart,
      action: FilledButton.tonalIcon(
        key: const ValueKey('idea-launcher-from-domains-btn'),
        onPressed: onStart,
        iconAlignment: IconAlignment.end,
        icon: const Icon(Icons.arrow_forward_rounded, size: 18),
        label: const Text('Choisir'),
      ),
    );
  }

  Widget _buildIdeaForm(BuildContext context) {
    final theme = Theme.of(context);
    final canSubmit = _ideaController.text.trim().isNotEmpty && !_submitting;
    final border = OutlineInputBorder(borderRadius: BorderRadius.circular(14));
    return Padding(
      padding: const EdgeInsets.only(top: 12),
      child: WizardCard(
        onTap: null,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: 14,
          children: [
            TextField(
              controller: _nameController,
              decoration: InputDecoration(
                labelText: 'Nom du projet (facultatif)',
                hintText: 'Ex. Portail de gestion des commandes B2B',
                border: border,
              ),
            ),
            TextField(
              controller: _ideaController,
              minLines: 4,
              maxLines: 8,
              onChanged: (_) => setState(() {}),
              decoration: InputDecoration(
                labelText: 'Votre idée',
                hintText:
                    'Qui l’utilisera, quel problème résoudre, quelles '
                    'opérations principales…',
                border: border,
                alignLabelWithHint: true,
              ),
            ),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  'Exemples :',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
                for (final sample in _sampleIdeas)
                  ActionChip(
                    visualDensity: VisualDensity.compact,
                    avatar: const Icon(Icons.bolt_rounded, size: 16),
                    label: Text(sample.title),
                    onPressed: () => setState(() {
                      _nameController.text = sample.title;
                      _ideaController.text = sample.idea;
                    }),
                  ),
              ],
            ),
            Wrap(
              spacing: 10,
              runSpacing: 10,
              alignment: WrapAlignment.end,
              children: [
                OutlinedButton(
                  key: const ValueKey('idea-launcher-start-wizard-btn'),
                  onPressed: canSubmit ? () => _submit() : null,
                  child: const Text('Commencer par le cadrage'),
                ),
                FilledButton.icon(
                  key: const ValueKey('idea-launcher-open-initiatives-btn'),
                  onPressed: canSubmit
                      ? () => _submit(openInitiatives: true)
                      : null,
                  icon: _submitting
                      ? const SizedBox(
                          width: 16,
                          height: 16,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.account_tree_rounded, size: 18),
                  label: const Text('Découper en initiatives et features'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildProjectsTitle(BuildContext context, int openCount, int total) =>
      Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 24,
        runSpacing: 12,
        children: [
          Text(
            'Vos projets ($openCount)',
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
          // Chercher n'a d'intérêt que dans une longue liste.
          if (total > 6)
            SizedBox(
              width: 320,
              child: TextField(
                key: const ValueKey('idea-launcher-search'),
                controller: _search,
                onChanged: (_) => setState(() {}),
                decoration: InputDecoration(
                  isDense: true,
                  filled: true,
                  hintText: 'Rechercher un projet',
                  prefixIcon: const Icon(Icons.search_rounded, size: 20),
                  suffixIcon: _search.text.isEmpty
                      ? null
                      : IconButton(
                          tooltip: 'Effacer la recherche',
                          icon: const Icon(Icons.close_rounded, size: 18),
                          onPressed: () => setState(_search.clear),
                        ),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide.none,
                  ),
                ),
              ),
            ),
        ],
      );

  Widget _buildProjects(List<SpecProjectSummary> summaries) => WizardCardGrid(
    minCardWidth: 400,
    maxColumns: 4,
    children: [
      for (final summary in summaries)
        _ProjectCard(
          summary: summary,
          isOpen: summary.id == widget.controller.project?.id,
          onOpen: () => _openProject(summary.id),
          onRename: () => _confirmRenameProject(summary),
          onDelete: () => _confirmDeleteProject(summary),
        ),
    ],
  );
}

String _count(int count, String one, String many) =>
    '$count ${count <= 1 ? one : many}';

/// Façon de démarrer un projet.
class _StartCard extends StatelessWidget {
  const _StartCard({
    required this.icon,
    required this.title,
    required this.message,
    required this.onTap,
    required this.action,
    this.isSelected = false,
    super.key,
  });

  final IconData icon;
  final String title;
  final String message;
  final VoidCallback? onTap;
  final Widget action;
  final bool isSelected;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final isEnabled = onTap != null;
    return WizardCard(
      isSelected: isSelected,
      onTap: onTap,
      child: Row(
        spacing: 14,
        children: [
          WizardIconBadge(
            icon: icon,
            background: isEnabled
                ? colors.primary
                : colors.surfaceContainerHighest,
            foreground: isEnabled ? colors.onPrimary : colors.outline,
            size: 48,
          ),
          Expanded(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                Text(
                  message,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          action,
        ],
      ),
    );
  }
}

/// Projet du workspace, avec son avancement.
class _ProjectCard extends StatelessWidget {
  const _ProjectCard({
    required this.summary,
    required this.isOpen,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
  });

  final SpecProjectSummary summary;

  /// Vrai pour le projet actuellement ouvert.
  final bool isOpen;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final muted = theme.textTheme.bodySmall?.copyWith(
      color: colors.onSurfaceVariant,
    );
    final stage = summary.currentStage;
    final stageCount = SpecForgeStage.values.length;
    final idea = summary.initialIdea.trim();
    return WizardCard(
      key: ValueKey('idea-launcher-project-${summary.id}'),
      isSelected: isOpen,
      onTap: onOpen,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            spacing: 12,
            children: [
              WizardIconBadge(
                icon: summary.isClosed ? Icons.flag_rounded : stage.icon,
                background: colors.secondaryContainer,
                foreground: colors.onSecondaryContainer,
              ),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Tooltip(
                      message: summary.folderName == null
                          ? summary.name
                          : '${summary.name}\nprojects/${summary.folderName}',
                      child: Text(
                        summary.name,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Text(
                      '${isOpen ? 'Ouvert · modifié' : 'Modifié'} le '
                      '${formatClosureDate(summary.updatedAt)}',
                      style: muted,
                    ),
                  ],
                ),
              ),
              IconButton(
                key: ValueKey('idea-launcher-rename-${summary.id}'),
                tooltip: 'Renommer ce projet',
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                icon: const Icon(Icons.drive_file_rename_outline_rounded),
                onPressed: onRename,
              ),
              IconButton(
                key: ValueKey('idea-launcher-delete-${summary.id}'),
                tooltip: 'Supprimer ce projet',
                visualDensity: VisualDensity.compact,
                iconSize: 20,
                icon: const Icon(Icons.delete_outline_rounded),
                onPressed: onDelete,
              ),
            ],
          ),
          if (idea.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: Text(
                idea,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: muted,
              ),
            ),
          const SizedBox(height: 12),
          if (!summary.isClosed) ...[
            LinearProgressIndicator(
              value: stage.stepNumber / stageCount,
              minHeight: 4,
              borderRadius: BorderRadius.circular(2),
              backgroundColor: colors.surfaceContainerHighest,
            ),
            const SizedBox(height: 6),
          ],
          Row(
            spacing: 12,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    if (!summary.isClosed)
                      Text(
                        'Étape ${stage.stepNumber} sur $stageCount · '
                        '${stage.shortLabel}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.labelMedium,
                      ),
                    Text(
                      [
                        _count(summary.specFeatureCount, 'feature', 'features'),
                        _count(summary.objectCount, 'objet', 'objets'),
                        _count(summary.ruleCount, 'règle', 'règles'),
                      ].join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ],
                ),
              ),
              FilledButton.tonal(
                onPressed: onOpen,
                child: Text(summary.isClosed ? 'Consulter' : 'Reprendre'),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

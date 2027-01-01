/// Écran d'accueil permettant de démarrer un projet depuis une idée ou de reprendre un projet existant ([IdeaLauncherView]).
library;

import 'package:material_ui/material_ui.dart';

import '../models/spec_forge_stage.dart';
import '../services/domain_project_builder.dart';
import '../services/spec_forge_controller.dart';
import '../services/spec_project_store.dart';
import 'project_from_domains_dialog.dart';
import 'rename_project_dialog.dart';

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
  bool _submitting = false;

  static const List<({String title, String idea})> _sampleIdeas = [
    (
      title: 'Gestion de flotte automobile',
      idea:
          'Application de suivi d’une flotte de véhicules d’entreprise : réservations par les collaborateurs, suivi kilométrique, alertes d’entretien périodique, gestion des sinistres et refacturation par service.',
    ),
    (
      title: 'Location & maintenance matériels',
      idea:
          'Plateforme B2B de location de matériel de chantier : catalogue, devis, contrats de location, check-in/check-out avec état des lieux, facturation au prorata et maintenance préventive.',
    ),
    (
      title: 'Portail SAV & tickets clients',
      idea:
          'Outil de support client multi-équipes avec portail client, SLA par niveau de contrat, escalade automatique, base de connaissances et suivi des interventions terrain.',
    ),
    (
      title: 'CRM B2B',
      idea:
          'Plateforme CRM B2B pour équipes commerciales : gestion des comptes clients et contacts multi-sites, suivi des pistes et opportunités dans un pipeline par étapes, devis et relances automatisées, prévisions de chiffre d’affaires et historique des interactions.',
    ),
    (
      title: 'Comptabilité',
      idea:
          'Application de comptabilité générale et analytique pour PME : gestion du plan comptable, saisie et validation des écritures par journaux, rapprochement bancaire, suivi des factures clients/fournisseurs, déclarations de TVA et clôture périodique avec piste d’audit.',
    ),
    (
      title: 'Gestion RH & Paie',
      idea:
          'SIRH de gestion des ressources humaines et de préparation de la paie : dossiers collaborateurs, contrats et avenants, demandes de congés et absences avec circuit d’approbation, suivi des temps, variables de paie, notes de frais et entretiens annuels.',
    ),
    (
      title: 'E-commerce & Stocks',
      idea:
          'Plateforme e-commerce omnicanale et gestion des stocks : catalogue produits avec variantes et tarifs B2C/B2B, panier et commandes en ligne, réservation multi-entrepôts, réapprovisionnement sur seuils, préparation des expéditions et gestion des retours.',
    ),
    (
      title: 'Gestion de projets & Facturation temps',
      idea:
          'Outil de pilotage de projets pour sociétés de services : découpage en jalons et tâches, affectation des consultants et plan de charge, saisie des feuilles de temps et frais, suivi de rentabilité forfait/régie et génération automatique de la facturation client.',
    ),
    (
      title: 'Gestion de budget IT',
      idea:
          'Application de pilotage du budget IT d’une entreprise : construction budgétaire annuelle par direction et enveloppes CAPEX/OPEX, demandes d’engagement et workflows d’approbation, suivi des licences SaaS et contrats fournisseurs, rapprochement prévisionnel/engagé/réalisé et refacturation analytique interne.',
    ),
  ];

  @override
  void dispose() {
    _nameController.dispose();
    _ideaController.dispose();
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
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListenableBuilder(
      key: const ValueKey('spec-projects-view'),
      listenable: widget.controller,
      builder: (context, _) {
        final all = widget.controller.recentProjects;
        final recents = [
          for (final summary in all)
            if (!summary.isClosed) summary,
        ];
        final closed = [
          for (final summary in all)
            if (summary.isClosed) summary,
        ];
        final domainSources = DomainProjectBuilder.sourcesOf(
          widget.controller.domainCatalog,
        );
        Widget tileFor(SpecProjectSummary summary) => _RecentProjectTile(
          summary: summary,
          onOpen: () => _openProject(summary.id),
          onRename: () => _confirmRenameProject(summary),
          onDelete: () => _confirmDeleteProject(summary),
        );
        return Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 32, vertical: 28),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 960),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: colors.primaryContainer,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Icon(
                          Icons.auto_awesome_rounded,
                          color: colors.onPrimaryContainer,
                          size: 26,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'SuperSpecForge',
                              style: theme.textTheme.headlineMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              'Transformez une idée brute en lexique métier, cahier d’exigence, objets métiers et règles de gestion via un wizard de ${SpecForgeStage.values.length} agents IA spécialisés.',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                color: colors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 24),
                  Card(
                    elevation: 0,
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(16),
                      side: BorderSide(color: colors.outlineVariant),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Text(
                            'Nouvelle forge à partir d’une idée',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 16),
                          TextField(
                            controller: _nameController,
                            decoration: const InputDecoration(
                              labelText: 'Nom du projet / évolution (optionnel)',
                              hintText: 'Ex. Portail de gestion des commandes B2B',
                              border: OutlineInputBorder(),
                            ),
                          ),
                          const SizedBox(height: 14),
                          TextField(
                            controller: _ideaController,
                            minLines: 4,
                            maxLines: 8,
                            onChanged: (_) => setState(() {}),
                            decoration: const InputDecoration(
                              labelText:
                                  'Décrivez votre idée d’application ou de produit *',
                              hintText:
                                  'Décrivez les utilisateurs, le problème à résoudre, les opérations principales… L’assistant IA va ensuite vous poser des questions étape par étape.',
                              border: OutlineInputBorder(),
                              alignLabelWithHint: true,
                            ),
                          ),
                          const SizedBox(height: 14),
                          Wrap(
                            spacing: 8,
                            runSpacing: 8,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                'Exemples :',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colors.onSurfaceVariant,
                                ),
                              ),
                              for (final sample in _sampleIdeas)
                                ActionChip(
                                  avatar: const Icon(
                                    Icons.bolt_rounded,
                                    size: 16,
                                  ),
                                  label: Text(sample.title),
                                  onPressed: () {
                                    _nameController.text = sample.title;
                                    _ideaController.text = sample.idea;
                                    setState(() {});
                                  },
                                ),
                            ],
                          ),
                          const SizedBox(height: 20),
                          Wrap(
                            spacing: 10,
                            runSpacing: 10,
                            alignment: WrapAlignment.end,
                            children: [
                              OutlinedButton.icon(
                                onPressed:
                                    _ideaController.text.trim().isEmpty ||
                                        _submitting
                                    ? null
                                    : () => _submit(openInitiatives: false),
                                icon: const Icon(
                                  Icons.arrow_forward_rounded,
                                  size: 18,
                                ),
                                label: const Text(
                                  'Démarrer le wizard (Étape 1 : Cadrage & Acteurs)',
                                ),
                              ),
                              FilledButton.icon(
                                key: const ValueKey(
                                  'idea-launcher-open-initiatives-btn',
                                ),
                                onPressed:
                                    _ideaController.text.trim().isEmpty ||
                                        _submitting
                                    ? null
                                    : () => _submit(openInitiatives: true),
                                icon: _submitting
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                        ),
                                      )
                                    : const Icon(
                                        Icons.account_tree_rounded,
                                        size: 18,
                                      ),
                                label: const Text(
                                  'Créer & découper en Initiatives / Features',
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  _FromDomainsCard(
                    sources: domainSources,
                    onStart: domainSources.isEmpty || _submitting
                        ? null
                        : _startFromDomains,
                  ),
                  if (all.isNotEmpty) ...[
                    const SizedBox(height: 28),
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Projets / Évolutions récents (${recents.length})',
                            style: theme.textTheme.titleMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (widget.onSelectWorkspace != null)
                          TextButton.icon(
                            onPressed: widget.onSelectWorkspace,
                            icon: const Icon(
                              Icons.folder_copy_outlined,
                              size: 16,
                            ),
                            label: Text(
                              widget.controller.workspaceDirectory.path,
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    for (final summary in recents) tileFor(summary),
                    if (closed.isNotEmpty)
                      ExpansionTile(
                        key: const ValueKey('idea-launcher-closed-projects'),
                        tilePadding: EdgeInsets.zero,
                        shape: const Border(),
                        title: Text(
                          'Projets clos (${closed.length})',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        children: [
                          for (final summary in closed) tileFor(summary),
                        ],
                      ),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

/// Invite à démarrer un projet depuis ce qui existe déjà dans les domaines.
class _FromDomainsCard extends StatelessWidget {
  const _FromDomainsCard({required this.sources, required this.onStart});

  final List<DomainProjectSource> sources;
  final VoidCallback? onStart;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final domains = {for (final s in sources) s.key.domainId}.length;
    final existing = sources.where((s) => s.isExisting).length;
    String count(int value, String word) =>
        '$value $word${value > 1 ? 's' : ''}';
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 4),
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        color: sources.isEmpty ? colors.surfaceContainerLow : null,
        gradient: sources.isEmpty
            ? null
            : LinearGradient(
                colors: [colors.primaryContainer, colors.tertiaryContainer],
              ),
      ),
      child: Row(
        children: [
          Icon(
            Icons.hub_rounded,
            size: 32,
            color: sources.isEmpty ? colors.outline : colors.primary,
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Faire évoluer l’existant',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  sources.isEmpty
                      ? 'Disponible dès qu’un domaine contient un objet métier.'
                      : '${count(domains, 'domaine')}, '
                            '${count(sources.length, 'objet')} métier dont '
                            '$existing en place : repartez de ce que vous avez '
                            'déjà.',
                  style: theme.textTheme.bodyMedium,
                ),
              ],
            ),
          ),
          const SizedBox(width: 16),
          FilledButton.icon(
            key: const ValueKey('idea-launcher-from-domains-btn'),
            onPressed: onStart,
            iconAlignment: IconAlignment.end,
            icon: const Icon(Icons.arrow_forward_rounded, size: 18),
            label: const Text('Partir des domaines'),
          ),
        ],
      ),
    );
  }
}

class _RecentProjectTile extends StatelessWidget {
  const _RecentProjectTile({
    required this.summary,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
  });

  final SpecProjectSummary summary;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      elevation: 0,
      margin: const EdgeInsets.only(bottom: 10),
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(12),
        side: BorderSide(color: colors.outlineVariant),
      ),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        leading: CircleAvatar(
          backgroundColor: colors.secondaryContainer,
          child: Icon(
            summary.currentStage.icon,
            color: colors.onSecondaryContainer,
          ),
        ),
        title: Text(
          summary.name,
          style: theme.textTheme.titleSmall?.copyWith(
            fontWeight: FontWeight.w600,
          ),
        ),
        subtitle: Text(
          '${summary.specFeatureCount > 1 || summary.initiativeCount > 1 ? '${summary.initiativeCount} init. · ${summary.specFeatureCount} feat. · ' : ''}'
          'Étape ${summary.currentStage.stepNumber}/${SpecForgeStage.values.length} (${summary.currentStage.shortLabel}) · '
          '${summary.objectCount} objet(s) · ${summary.ruleCount} règle(s)'
          '${summary.folderName != null ? ' · projects/${summary.folderName}' : ''}\n${summary.initialIdea}',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              key: ValueKey('idea-launcher-rename-${summary.id}'),
              tooltip: 'Renommer ce projet / évolution',
              icon: const Icon(Icons.drive_file_rename_outline_rounded),
              onPressed: onRename,
            ),
            IconButton(
              key: ValueKey('idea-launcher-delete-${summary.id}'),
              tooltip: 'Supprimer ce projet / évolution',
              icon: const Icon(Icons.delete_outline_rounded),
              onPressed: onDelete,
            ),
            const SizedBox(width: 4),
            FilledButton.tonal(
              onPressed: onOpen,
              child: Text(summary.isClosed ? 'Consulter' : 'Reprendre'),
            ),
          ],
        ),
        onTap: onOpen,
      ),
    );
  }
}

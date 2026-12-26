/// Modale d'aide présentant la correspondance entre les notions d'urbanisme SI,
/// DDD (SpecForge) et le standard **ArchiMate 3.2** ([DesignArchiMateHelpDialog],
/// [showDesignArchiMateHelpDialog]).
library;

import 'package:material_ui/material_ui.dart';

/// Ouvre la modale d'aide « Correspondance Urbanisme / DDD / ArchiMate 3.2 »
/// depuis la barre supérieure de l'espace Design.
Future<void> showDesignArchiMateHelpDialog(BuildContext context) {
  return showDialog<void>(
    context: context,
    builder: (_) => const DesignArchiMateHelpDialog(),
  );
}

@immutable
class _ArchiMateMappingRow {
  const _ArchiMateMappingRow({
    required this.layerLabel,
    required this.layerHint,
    required this.specForgeLabel,
    required this.archimateTerm,
    required this.explanation,
    required this.icon,
    required this.layerTone,
  });

  final String layerLabel;
  final String layerHint;
  final String specForgeLabel;
  final String archimateTerm;
  final String explanation;
  final IconData icon;
  final _LayerTone layerTone;
}

enum _LayerTone { strategy, business, domain, application }

const List<_ArchiMateMappingRow> _archimateMappingRows = <_ArchiMateMappingRow>[
  _ArchiMateMappingRow(
    layerLabel: 'Stratégie',
    layerHint: 'Quoi ? · stable',
    specForgeLabel: 'Business Capability (L1 / L2)',
    archimateTerm: 'Capability',
    explanation:
        'Savoir-faire métier que l’entreprise possède, indépendant des applications, de l’organigramme et de la techno (formulé en groupe nominal).',
    icon: Icons.grid_view_rounded,
    layerTone: _LayerTone.strategy,
  ),
  _ArchiMateMappingRow(
    layerLabel: 'Métier',
    layerHint: 'Activités & flux',
    specForgeLabel: 'Fonction métier / Processus métier / Value Stream',
    archimateTerm: 'Business Function · Business Process · Value Stream',
    explanation:
        'Regroupement d’activités métier par compétence, enchaînement opérationnel ou chaîne de valeur bout en bout pour un bénéficiaire.',
    icon: Icons.route_outlined,
    layerTone: _LayerTone.business,
  ),
  _ArchiMateMappingRow(
    layerLabel: 'Urbanisme SI / DDD',
    layerHint: 'Quartier POS · Subdomain',
    specForgeLabel: 'Domaine applicatif',
    archimateTerm: 'Grouping («Application Domain») ou Application Component macro',
    explanation:
        'Périmètre d’urbanisme et de gouvernance regroupant des Bounded Contexts, des applicatifs, leurs contrats/APIs et leurs environnements.',
    icon: Icons.domain_rounded,
    layerTone: _LayerTone.domain,
  ),
  _ArchiMateMappingRow(
    layerLabel: 'DDD',
    layerHint: 'Frontière sémantique',
    specForgeLabel: 'Bounded Context',
    archimateTerm: 'Grouping («Bounded Context»)',
    explanation:
        'Sous-périmètre d’un domaine portant un langage ubiquitaire cohérent, une Owner Team, des APIs exposées et des événements métier publiés.',
    icon: Icons.workspaces_outline,
    layerTone: _LayerTone.domain,
  ),
  _ArchiMateMappingRow(
    layerLabel: 'Applicatif',
    layerHint: 'Logiciel déployable',
    specForgeLabel: 'Applicatif (Microservice, BFF, Front, Monolithe, App externe)',
    archimateTerm: 'Application Component',
    explanation:
        'Unité logicielle déployable, progiciel ou outil open-source qui implémente un ou plusieurs Bounded Contexts.',
    icon: Icons.apps_rounded,
    layerTone: _LayerTone.application,
  ),
  _ArchiMateMappingRow(
    layerLabel: 'Applicatif',
    layerHint: 'Porté par un applicatif',
    specForgeLabel: 'Fonction applicative / Sous-fonction (L1 / L2)',
    archimateTerm: 'Application Function',
    explanation:
        'Fonctionnalité ou traitement interne porté par un Application Component. Elle réalise (Realization) une Business Capability sans jamais la remplacer.',
    icon: Icons.account_tree_rounded,
    layerTone: _LayerTone.application,
  ),
  _ArchiMateMappingRow(
    layerLabel: 'Applicatif',
    layerHint: 'Exposition externe',
    specForgeLabel: 'API / Écran / Topic exposé',
    archimateTerm: 'Application Interface (exposant un Application Service)',
    explanation:
        'Point d’accès technique (REST, GraphQL, Pub/Sub, portail Web/Mobile) par lequel l’applicatif rend ses services aux utilisateurs ou aux autres systèmes.',
    icon: Icons.api_rounded,
    layerTone: _LayerTone.application,
  ),
];

/// Dialogue pédagogique présentant le tableau de correspondance entre
/// Urbanisme SI / DDD (SpecForge) et le standard ArchiMate 3.2.
class DesignArchiMateHelpDialog extends StatelessWidget {
  /// Crée le dialogue d'aide ArchiMate 3.2 pour l'onglet Design.
  const DesignArchiMateHelpDialog({super.key});

  Color _toneColor(_LayerTone tone, ColorScheme colors) => switch (tone) {
    _LayerTone.strategy => colors.primary,
    _LayerTone.business => Colors.amber.shade800,
    _LayerTone.domain => colors.tertiary,
    _LayerTone.application => colors.secondary,
  };

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final mediaSize = MediaQuery.sizeOf(context);
    final dialogWidth = (mediaSize.width * 0.84).clamp(560.0, 1080.0);
    final dialogHeight = (mediaSize.height * 0.82).clamp(420.0, 740.0);

    return AlertDialog(
      key: const ValueKey('design-archimate-help-dialog'),
      titlePadding: const EdgeInsets.fromLTRB(20, 16, 16, 12),
      contentPadding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
      actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 14),
      title: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(8),
            decoration: BoxDecoration(
              color: colors.primaryContainer,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(
              Icons.menu_book_rounded,
              size: 20,
              color: colors.onPrimaryContainer,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                const Text('Aide — Correspondance Urbanisme, DDD & ArchiMate 3.2'),
                Text(
                  'Repères entre les notions de l’espace Design (Domaines, Capabilities, Bounded Contexts, Applicatifs) et le jargon officiel ArchiMate 3.2.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: dialogWidth,
        height: dialogHeight,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            spacing: 14,
            children: [
              // Tableau de correspondance par couche
              Container(
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: colors.outlineVariant),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Container(
                      color: colors.surfaceContainerHighest.withValues(alpha: 0.65),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            flex: 2,
                            child: Text(
                              'Couche / Niveau',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Jargon Urbanisme / DDD (SpecForge)',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 3,
                            child: Text(
                              'Équivalent ArchiMate 3.2',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          Expanded(
                            flex: 4,
                            child: Text(
                              'Rôle dans l’architecture',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    for (var i = 0; i < _archimateMappingRows.length; i++) ...[
                      if (i > 0) const Divider(height: 1),
                      _buildRow(context, _archimateMappingRows[i], colors),
                    ],
                  ],
                ),
              ),
              // Encadré pédagogique : chaîne d'articulation Capability → Use Cases / Sagas
              _buildExecutionChainCard(context, colors),
              // Encadré pédagogique : pourquoi combiner Urbanisme / DDD et ArchiMate 3.2
              _buildDualApproachCard(context, colors),
              // Encadré pédagogique : Domaine applicatif & Règle d'or Capability vs Application Function
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: _buildCalloutCard(
                      context,
                      colors: colors,
                      icon: Icons.domain_rounded,
                      accent: colors.tertiary,
                      title: 'Pourquoi « Domaine applicatif » = Grouping en ArchiMate ?',
                      body:
                          'ArchiMate 3.2 n’a pas d’élément natif « Domaine applicatif » (notion issue du POS / CIGREF et du DDD). '
                          'On le modélise par un Grouping («Application Domain») regroupant les Bounded Contexts, '
                          'Application Components, contrats et environnements — ou par un Application Component macro '
                          's’il forme une unité logicielle déployable unique.',
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _buildCalloutCard(
                      context,
                      colors: colors,
                      icon: Icons.tips_and_updates_outlined,
                      accent: colors.primary,
                      title: 'Règle d’or : Capability vs Application Function',
                      body:
                          'Si vous remplacez un logiciel ou changez de technologie, la Business Capability (Strategy, ex. « Authentification des bénéficiaires ») '
                          'reste stable, alors que les Application Functions portées par l’applicatif (ex. « Vérifier hash bcrypt/legacy MD5 ») '
                          'changent ou disparaissent. Les Application Functions réalisent (Realization) les Capabilities.',
                    ),
                  ),
                ],
              ),
              // Chaîne de traçabilité
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: colors.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: colors.outlineVariant),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  spacing: 6,
                  children: [
                    Row(
                      children: [
                        Icon(
                          Icons.schema_outlined,
                          size: 16,
                          color: colors.primary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          'Chaîne de traçabilité ArchiMate 3.2',
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                    Text(
                      'Strategy : Business Capability (L1 → L2)\n'
                      '   ▲ Realization (réalise)\n'
                      'Business : Business Function / Business Process / Value Stream\n'
                      '   ▲ Serving (supporte)\n'
                      'Application : Application Service  ◄── exposée par ──  Application Interface (API, UI, Topic)\n'
                      '   ▲ Realization\n'
                      'Application Function (L1 → L2)  ◄── portée par ──  Application Component (dans un Grouping «Application Domain» / «Bounded Context»)',
                      style: theme.textTheme.bodySmall?.copyWith(
                        fontFamily: 'monospace',
                        height: 1.45,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
      actions: [
        FilledButton(
          key: const ValueKey('design-archimate-help-close-btn'),
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Fermer'),
        ),
      ],
    );
  }

  Widget _buildRow(
    BuildContext context,
    _ArchiMateMappingRow row,
    ColorScheme colors,
  ) {
    final theme = Theme.of(context);
    final accent = _toneColor(row.layerTone, colors);
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            flex: 2,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 3,
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(999),
                    border: Border.all(color: accent.withValues(alpha: 0.35)),
                  ),
                  child: Text(
                    row.layerLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: accent,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Text(
                  row.layerHint,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colors.onSurfaceVariant,
                    fontSize: 11,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(row.icon, size: 15, color: accent),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    row.specForgeLabel,
                    style: theme.textTheme.bodySmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 3,
            child: Text(
              row.archimateTerm,
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: colors.primary,
              ),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            flex: 4,
            child: Text(
              row.explanation,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colors.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildExecutionChainCard(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final accent = colors.primary;
    return Container(
      key: const ValueKey('design-archimate-execution-chain-card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 10,
        children: [
          Row(
            children: [
              Icon(Icons.route_rounded, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Comment s’enchaînent ces notions — de la Capability aux Use Cases / Sagas ?',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          // Schéma visuel de la chaîne de réalisation / orchestration
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: colors.surfaceContainerLow.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(8),
              border: Border.all(
                color: colors.outlineVariant.withValues(alpha: 0.8),
              ),
            ),
            child: Wrap(
              spacing: 6,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _buildChainNode(
                  context,
                  label: 'Capability (L1/L2)',
                  color: _toneColor(_LayerTone.strategy, colors),
                ),
                _buildChainArrow(context, colors, 'réalisée par'),
                _buildChainNode(
                  context,
                  label: 'Bounded Context',
                  color: _toneColor(_LayerTone.domain, colors),
                ),
                _buildChainArrow(context, colors, 'implémenté par'),
                _buildChainNode(
                  context,
                  label: 'Applicatif',
                  color: _toneColor(_LayerTone.application, colors),
                ),
                _buildChainArrow(context, colors, 'porte'),
                _buildChainNode(
                  context,
                  label: 'Fonction applicative',
                  color: _toneColor(_LayerTone.application, colors),
                ),
                _buildChainArrow(context, colors, 'orchestrée par'),
                _buildChainNode(
                  context,
                  label: 'Use Cases / Sagas',
                  color: _toneColor(_LayerTone.application, colors),
                ),
              ],
            ),
          ),
          // Explication de chaque transition (du Quoi stratégique au Comment exécutable)
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildChainStepTile(
                    context,
                    colors: colors,
                    step: '1',
                    title: 'Capability (L1/L2) → réalisée par → Bounded Context',
                    description:
                        'La Business Capability définit ce que l’entreprise sait faire (stable dans le temps). Elle est réalisée sur le plan DDD par un ou plusieurs Bounded Contexts qui fixent le langage ubiquitaire, les règles métier et l’Owner Team.',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildChainStepTile(
                    context,
                    colors: colors,
                    step: '2',
                    title: 'Bounded Context → implémenté par → Applicatif',
                    description:
                        'Un Bounded Context reste une frontière sémantique : il est implémenté concrètement par un ou plusieurs Applicatifs (Application Component : microservice, BFF, front, monolithe ou progiciel déployable).',
                  ),
                ),
              ],
            ),
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildChainStepTile(
                    context,
                    colors: colors,
                    step: '3',
                    title: 'Applicatif → porte → Fonction applicative',
                    description:
                        'Chaque Applicatif porte des Fonctions applicatives (Application Function L1/L2) correspondant à ses grands traitements internes. Elles concrétisent la Capability dans le SI et évoluent si la solution technique change.',
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _buildChainStepTile(
                    context,
                    colors: colors,
                    step: '4',
                    title: 'Fonction applicative → orchestrée par → Use Cases / Sagas',
                    description:
                        'En architecture hexagonale / CQRS, une Fonction applicative est orchestrée à l’exécution par des Use Cases (commandes/requêtes unitaires) et, sur plusieurs agrégats ou applicatifs, par des Sagas avec compensations.',
                  ),
                ),
              ],
            ),
          ),
          Text(
            'Exemple : « Facturation client » (Capability) → Billing (Bounded Context) → billing-service (Applicatif) → « Émission & relance de facture » (Fonction applicative) → IssueInvoiceUseCase / InvoicePaymentSaga (Use Cases / Sagas).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildChainNode(
    BuildContext context, {
    required String label,
    required Color color,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: color.withValues(alpha: 0.4)),
      ),
      child: Text(
        label,
        style: theme.textTheme.labelMedium?.copyWith(
          fontWeight: FontWeight.w700,
          color: color,
        ),
      ),
    );
  }

  Widget _buildChainArrow(
    BuildContext context,
    ColorScheme colors,
    String relationLabel,
  ) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          relationLabel,
          style: theme.textTheme.labelSmall?.copyWith(
            fontSize: 10.5,
            color: colors.onSurfaceVariant,
            fontStyle: FontStyle.italic,
          ),
        ),
        Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 26,
              height: 1.5,
              color: colors.outline.withValues(alpha: 0.8),
            ),
            Icon(
              Icons.arrow_forward_rounded,
              size: 13,
              color: colors.outline,
            ),
          ],
        ),
      ],
    );
  }

  Widget _buildChainStepTile(
    BuildContext context, {
    required ColorScheme colors,
    required String step,
    required String title,
    required String description,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                width: 18,
                height: 18,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: colors.primary.withValues(alpha: 0.16),
                  shape: BoxShape.circle,
                ),
                child: Text(
                  step,
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: colors.primary,
                  ),
                ),
              ),
            ],
          ),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              height: 1.38,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDualApproachCard(BuildContext context, ColorScheme colors) {
    final theme = Theme.of(context);
    final accent = colors.secondary;
    return Container(
      key: const ValueKey('design-archimate-dual-approach-card'),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 8,
        children: [
          Row(
            children: [
              Icon(Icons.compare_arrows_rounded, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Pourquoi la double approche Urbanisme / DDD et ArchiMate 3.2 ?',
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: _buildDualApproachPillar(
                    context,
                    colors: colors,
                    badge: 'Urbanisme SI / DDD',
                    subtitle: 'Action, conception & delivery',
                    description:
                        'Parle le langage quotidien des équipes produit et tech (quartiers POS, Domaines, Bounded Contexts, Owner Teams, contrats d’API et d’événements) pour structurer les frontières sémantiques au plus près du code.',
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _buildDualApproachPillar(
                    context,
                    colors: colors,
                    badge: 'ArchiMate 3.2',
                    subtitle: 'Standard, gouvernance & traçabilité',
                    description:
                        'Fournit le métamodèle formel (The Open Group) qui relie de bout en bout stratégie (Capabilities), métier (Processus / Value Streams) et applicatif (Components / Interfaces) pour la cartographie DSI, l’audit et l’interopérabilité.',
                  ),
                ),
              ],
            ),
          ),
          Text(
            'En combinant les deux : l’Urbanisme/DDD guide le découpage agile et l’alignement des équipes, tandis qu’ArchiMate 3.2 garantit un référentiel pérenne, normalisé et traçable à l’échelle de l’entreprise.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              fontWeight: FontWeight.w500,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildDualApproachPillar(
    BuildContext context, {
    required ColorScheme colors,
    required String badge,
    required String subtitle,
    required String description,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: colors.surfaceContainerLow.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: colors.outlineVariant.withValues(alpha: 0.7)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 4,
        children: [
          Wrap(
            spacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                badge,
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                  color: colors.secondary,
                ),
              ),
              Text(
                '· $subtitle',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colors.onSurfaceVariant,
                ),
              ),
            ],
          ),
          Text(
            description,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              height: 1.38,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCalloutCard(
    BuildContext context, {
    required ColorScheme colors,
    required IconData icon,
    required Color accent,
    required String title,
    required String body,
  }) {
    final theme = Theme.of(context);
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.08),
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: accent.withValues(alpha: 0.3)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        spacing: 6,
        children: [
          Row(
            children: [
              Icon(icon, size: 16, color: accent),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.labelLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          Text(
            body,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurface,
              height: 1.4,
            ),
          ),
        ],
      ),
    );
  }
}

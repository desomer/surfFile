/// Onglet « Workflows » de la page de présentation `SpecForge` : bascule entre
/// le schéma interactif par persona et le catalogue détaillé des ateliers
/// ([SpecForgeWorkflowsView]).
library;

import 'package:material_ui/material_ui.dart';

import 'spec_forge_augmented_workshops_view.dart';
import 'spec_forge_solution_diagram_view.dart';
import 'spec_forge_solution_nodes.dart';

/// Vue réunissant le schéma des workflows et le détail des ateliers.
class SpecForgeWorkflowsView extends StatefulWidget {
  /// Crée la vue « Workflows ».
  const SpecForgeWorkflowsView({this.onOpenDestination, super.key});

  /// Callback optionnel déclenché lorsqu'un raccourci d'action est cliqué.
  final ValueChanged<SpecForgeSolutionDestination>? onOpenDestination;

  @override
  State<SpecForgeWorkflowsView> createState() => _SpecForgeWorkflowsViewState();
}

class _SpecForgeWorkflowsViewState extends State<SpecForgeWorkflowsView> {
  bool _showWorkshops = false;

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerLow,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 6),
          alignment: Alignment.center,
          child: SegmentedButton<bool>(
            key: const ValueKey('workflows-mode-selector'),
            showSelectedIcon: false,
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(
                value: false,
                icon: Icon(Icons.account_tree_outlined, size: 17),
                label: Text('Schéma'),
              ),
              ButtonSegment<bool>(
                value: true,
                icon: Icon(Icons.workspaces_outline, size: 17),
                label: Text('Ateliers en détail'),
              ),
            ],
            selected: <bool>{_showWorkshops},
            onSelectionChanged: (selection) =>
                setState(() => _showWorkshops = selection.first),
          ),
        ),
        Expanded(
          child: _showWorkshops
              ? SpecForgeAugmentedWorkshopsView(
                  key: const ValueKey('landing-workshops-view'),
                  onOpenDestination: widget.onOpenDestination,
                )
              : SpecForgeSolutionDiagramView(
                  key: const ValueKey('landing-solution-diagram-view'),
                  onOpenDestination: widget.onOpenDestination,
                ),
        ),
      ],
    );
  }
}

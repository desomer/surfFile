/// Éditeur modal des profils de stacks techniques ([showBuildTechStacksDialog])
/// et sélecteur compact réutilisable ([DomainTechStackSelector]) pour associer
/// une stack technique et sa structure de dossiers à un domaine fonctionnel.
library;

import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:shortid/shortid.dart';
import 'package:super_container_layout/super_container_layout.dart'
    show DirectoryPickerCallback;

import '../../models/build_tech_stack_profile.dart';
import '../../models/domain_catalog.dart';
import '../../services/exporters/build_tech_stack_claude_skill_exporter.dart';
import '../../services/spec_forge_controller.dart';
import '../spec_forge_glass.dart';
import '../spec_forge_prism_scope.dart';
import '../workspace/markdown_viewer_dialog.dart';
import 'build_tech_stack_skill_export_dialog.dart';
import 'markdown_rules_preview.dart';

final RegExp _stackCodePattern = RegExp(r'^[a-z0-9]+(?:-[a-z0-9]+)*$');

/// Callback déclenchée après sauvegarde d'un profil dans l'éditeur de stacks.
typedef BuildTechStackSavedCallback =
    void Function(BuildTechStackProfile profile, {required bool created});

/// Ouvre l'éditeur de profils de stacks techniques dans une fenêtre modale.
Future<void> showBuildTechStacksDialog(
  BuildContext context, {
  required SpecForgeController controller,
  String? initialStackId,
  BuildTechStackSavedCallback? onStackSaved,
  DirectoryPickerCallback? pickDirectory,
  ValueChanged<BuildTechStackClaudeSkillExportResult>? onSkillsExported,
}) => showDialog<void>(
  context: context,
  builder: (_) => Dialog(
    key: const ValueKey('build-tech-stacks-dialog'),
    insetPadding: const EdgeInsets.all(16),
    child: SizedBox(
      width: double.maxFinite,
      height: double.maxFinite,
      child: BuildTechStacksView(
        controller: controller,
        initialStackId: initialStackId,
        onStackSaved: onStackSaved,
        pickDirectory: pickDirectory,
        onSkillsExported: onSkillsExported,
        showCloseButton: true,
      ),
    ),
  ),
);

/// Sélecteur compact de la stack technique affectée à un domaine, accompagné
/// d'un bouton d'accès rapide à l'éditeur des profils de stacks.
class DomainTechStackSelector extends StatelessWidget {
  /// Crée le sélecteur de stack technique pour un domaine.
  const DomainTechStackSelector({
    required this.techStacks,
    required this.selectedStackId,
    required this.onChanged,
    this.onManageStacks,
    this.dropdownKey,
    this.manageButtonKey,
    super.key,
  });

  /// Profils de stacks disponibles dans le catalogue.
  final List<BuildTechStackProfile> techStacks;

  /// Identifiant de la stack actuellement affectée au domaine, ou `null`.
  final String? selectedStackId;

  /// Déclenché lorsque l'utilisateur change la stack affectée au domaine.
  final ValueChanged<String?> onChanged;

  /// Action optionnelle ouvrant l'éditeur de profils de stacks.
  final VoidCallback? onManageStacks;

  /// Clé optionnelle appliquée au `DropdownButton`.
  final Key? dropdownKey;

  /// Clé optionnelle appliquée au bouton d'ouverture de l'éditeur de stacks.
  final Key? manageButtonKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final effectiveValue = techStacks.any((s) => s.id == selectedStackId)
        ? selectedStackId
        : null;

    return Row(
      mainAxisSize: MainAxisSize.min,
      spacing: 4,
      children: [
        Container(
          height: 32,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(8),
            border: Border.all(
              color: effectiveValue != null
                  ? colors.primary
                  : colors.outlineVariant,
            ),
            color: effectiveValue != null
                ? colors.primaryContainer.withValues(alpha: 0.35)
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
                    Icon(Icons.layers_clear_outlined, size: 14),
                    Text('Aucune stack'),
                  ],
                ),
                for (final stack in techStacks)
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 185),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(iconForTechStackType(stack.stackType), size: 14),
                        Flexible(
                          child: Text(
                            stack.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                      Icon(Icons.layers_clear_outlined, size: 14),
                      Text('Aucune stack'),
                    ],
                  ),
                ),
                for (final stack in techStacks)
                  DropdownMenuItem<String?>(
                    value: stack.id,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      spacing: 6,
                      children: [
                        Icon(
                          iconForTechStackType(stack.stackType),
                          size: 14,
                        ),
                        Flexible(
                          child: Text(
                            stack.name,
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
        if (onManageStacks != null)
          Tooltip(
            message: 'Configurer les stacks techniques et structures de dossiers',
            child: OutlinedButton.icon(
              key: manageButtonKey,
              style: OutlinedButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 10),
              ),
              onPressed: onManageStacks,
              icon: const Icon(Icons.tune_rounded, size: 15),
              label: const Text('Stacks'),
            ),
          ),
      ],
    );
  }
}

/// Retourne l'icône représentative d'un [BuildTechStackType].
IconData iconForTechStackType(BuildTechStackType type) => switch (type) {
  BuildTechStackType.backendService => Icons.dns_outlined,
  BuildTechStackType.monolith => Icons.apartment_rounded,
  BuildTechStackType.bff => Icons.mediation_rounded,
  BuildTechStackType.frontWeb => Icons.web_rounded,
  BuildTechStackType.frontMobile => Icons.smartphone_rounded,
};

/// Éditeur complet des profils de stacks techniques ([BuildTechStacksView]),
/// utilisable directement comme page dédiée dans Build ou dans la modale
/// [showBuildTechStacksDialog].
class BuildTechStacksView extends StatefulWidget {
  /// Crée l'éditeur des profils de stacks techniques.
  const BuildTechStacksView({
    required this.controller,
    this.initialStackId,
    this.onStackSaved,
    this.pickDirectory,
    this.onSkillsExported,
    this.showCloseButton = false,
    super.key,
  });

  /// Contrôleur principal exposant le catalogue et la persistance.
  final SpecForgeController controller;

  /// Identifiant optionnel de la stack présélectionnée à l'ouverture.
  final String? initialStackId;

  /// Callback déclenchée après sauvegarde d'un profil.
  final BuildTechStackSavedCallback? onStackSaved;

  /// Sélecteur natif de dossier injectable (utilisé par l'export de skills Claude).
  final DirectoryPickerCallback? pickDirectory;

  /// Callback optionnelle notifiée après export réussi des skills Claude.
  final ValueChanged<BuildTechStackClaudeSkillExportResult>? onSkillsExported;

  /// Affiche un bouton de fermeture lorsque le widget est monté en modale.
  final bool showCloseButton;

  @override
  State<BuildTechStacksView> createState() => _BuildTechStacksViewState();
}

class _BuildTechStacksViewState extends State<BuildTechStacksView>
    with TickerProviderStateMixin {
  final GlobalKey<FormState> _formKey = GlobalKey<FormState>();
  final TextEditingController _codeCtrl = TextEditingController();
  final TextEditingController _nameCtrl = TextEditingController();
  final TextEditingController _descCtrl = TextEditingController();
  final TextEditingController _techStackCtrl = TextEditingController();
  final TextEditingController _foldersCtrl = TextEditingController();
  final TextEditingController _aiDocCtrl = TextEditingController();
  late final Map<
    (BuildTechStackSection, BuildTechStackSubRole),
    ({TextEditingController folders, TextEditingController ext})
  >
  _sectionControllers = {
    for (final section in BuildTechStackSection.values)
      for (final subRole in BuildTechStackSubRole.values)
        (section, subRole): (
          folders: TextEditingController(),
          ext: TextEditingController(),
        ),
  };

  late TabController _tabController;
  BuildTechStackType _stackType = BuildTechStackType.backendService;
  String? _selectedId;
  bool _creatingNew = false;
  bool _isPreviewMode = true;
  bool _saving = false;
  String? _feedback;
  String? _lastSkillExportDirectory;

  List<BuildTechStackSection> get _visibleSections => _stackType.sections;

  @override
  void initState() {
    super.initState();
    final stacks = widget.controller.domainCatalog.techStacks;
    final initial =
        stacks.where((s) => s.id == widget.initialStackId).firstOrNull ??
        stacks.firstOrNull;
    _stackType = initial?.stackType ?? BuildTechStackType.backendService;
    _tabController = TabController(
      length: 1 + _visibleSections.length,
      vsync: this,
    );
    if (initial != null) {
      _loadIntoForm(initial);
    } else {
      _startNewStack();
    }
  }

  void _rebuildTabControllerForType(BuildTechStackType nextType) {
    final prevSections = _stackType.sections;
    final nextSections = nextType.sections;
    final prevIndex = _tabController.index;
    var nextIndex = 0;
    if (prevIndex > 0 && prevIndex - 1 < prevSections.length) {
      final currentSection = prevSections[prevIndex - 1];
      final foundIdx = nextSections.indexOf(currentSection);
      if (foundIdx >= 0) {
        nextIndex = 1 + foundIdx;
      }
    }
    _stackType = nextType;
    final oldController = _tabController;
    _tabController = TabController(
      length: 1 + nextSections.length,
      initialIndex: nextIndex,
      vsync: this,
    );
    oldController.dispose();
  }

  void _changeStackType(BuildTechStackType nextType) {
    if (nextType == _stackType) return;
    _rebuildTabControllerForType(nextType);
    if (_creatingNew) {
      for (final section in nextType.sections) {
        for (final subRole in BuildTechStackSubRole.values) {
          final foldersCtrl = _sectionControllers[(section, subRole)]!.folders;
          if (foldersCtrl.text.trim().isEmpty) {
            foldersCtrl.text = _defaultPlaceholderFolderFor(
              section,
              subRole,
              nextType,
            );
          }
        }
      }
    }
  }

  @override
  void dispose() {
    _tabController.dispose();
    _codeCtrl.dispose();
    _nameCtrl.dispose();
    _descCtrl.dispose();
    _techStackCtrl.dispose();
    _foldersCtrl.dispose();
    _aiDocCtrl.dispose();
    for (final pair in _sectionControllers.values) {
      pair.folders.dispose();
      pair.ext.dispose();
    }
    super.dispose();
  }

  void _loadIntoForm(BuildTechStackProfile profile) {
    if (profile.stackType != _stackType) {
      _rebuildTabControllerForType(profile.stackType);
    }
    _selectedId = profile.id;
    _creatingNew = false;
    _feedback = null;
    _codeCtrl.text = profile.code;
    _nameCtrl.text = profile.name;
    _descCtrl.text = profile.description;
    _techStackCtrl.text = profile.technicalStack;
    _foldersCtrl.text = profile.folderStructure;
    _aiDocCtrl.text = profile.aiDocumentation;
    for (final entry in _sectionControllers.entries) {
      final (section, subRole) = entry.key;
      final (folders: foldersCtrl, ext: extCtrl) = entry.value;
      foldersCtrl.text = profile.ownFolderStructureFor(section, subRole);
      extCtrl.text = profile.extensionFor(section, subRole);
    }
  }

  void _startNewStack({
    BuildTechStackProfile? basedOn,
    BuildTechStackType initialType = BuildTechStackType.backendService,
  }) {
    if (basedOn != null) {
      _loadIntoForm(basedOn);
      _selectedId = null;
      _creatingNew = true;
      _isPreviewMode = false;
      _codeCtrl.text = '${basedOn.code}-copy';
      _nameCtrl.text = '${basedOn.name} (copie)';
      return;
    }
    if (initialType != _stackType) {
      _rebuildTabControllerForType(initialType);
    }
    _selectedId = null;
    _creatingNew = true;
    _isPreviewMode = false;
    _feedback = null;
    _codeCtrl.text = '';
    _nameCtrl.text = '';
    _descCtrl.text = '';
    _techStackCtrl.text = '';
    _foldersCtrl.text = '';
    _aiDocCtrl.text = '';
    for (final entry in _sectionControllers.entries) {
      final (section, subRole) = entry.key;
      final (folders: foldersCtrl, ext: extCtrl) = entry.value;
      foldersCtrl.text = _defaultPlaceholderFolderFor(
        section,
        subRole,
        _stackType,
      );
      extCtrl.text = '';
    }
  }

  static String _defaultPlaceholderFolderFor(
    BuildTechStackSection section,
    BuildTechStackSubRole subRole,
    BuildTechStackType stackType,
  ) {
    if (stackType == BuildTechStackType.frontMobile) {
      return switch ((section, subRole)) {
        (BuildTechStackSection.domain, BuildTechStackSubRole.implementation) =>
          'lib/features/{{domain}}/domain/',
        (BuildTechStackSection.domain, BuildTechStackSubRole.unitTest) =>
          'test/features/{{domain}}/domain/',
        (
          BuildTechStackSection.frontData,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/features/{{domain}}/data/',
        (BuildTechStackSection.frontData, BuildTechStackSubRole.unitTest) =>
          'test/features/{{domain}}/data/',
        (
          BuildTechStackSection.frontState,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/features/{{domain}}/presentation/providers/',
        (BuildTechStackSection.frontState, BuildTechStackSubRole.unitTest) =>
          'test/features/{{domain}}/presentation/providers/',
        (
          BuildTechStackSection.frontPresentation,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/features/{{domain}}/presentation/pages/',
        (
          BuildTechStackSection.frontPresentation,
          BuildTechStackSubRole.unitTest,
        ) =>
          'test/features/{{domain}}/presentation/pages/',
        (
          BuildTechStackSection.frontNavigation,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/core/router/',
        (
          BuildTechStackSection.frontNavigation,
          BuildTechStackSubRole.unitTest,
        ) =>
          'test/core/router/',
        (
          BuildTechStackSection.frontPlatform,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/core/platform/',
        (
          BuildTechStackSection.frontPlatform,
          BuildTechStackSubRole.unitTest,
        ) =>
          'test/core/platform/',
        (
          BuildTechStackSection.boilerplate,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/core/',
        (BuildTechStackSection.boilerplate, BuildTechStackSubRole.unitTest) =>
          'test/core/',
        (
          BuildTechStackSection.devTools,
          BuildTechStackSubRole.implementation,
        ) =>
          '.github/workflows/',
        (BuildTechStackSection.devTools, BuildTechStackSubRole.unitTest) =>
          'test/architecture/',
        (
          BuildTechStackSection.checkIntegration,
          BuildTechStackSubRole.implementation,
        ) =>
          'integration_test/',
        (
          BuildTechStackSection.checkIntegration,
          BuildTechStackSubRole.unitTest,
        ) =>
          'test/features/{{domain}}/integration/',
        (
          BuildTechStackSection.playground,
          BuildTechStackSubRole.implementation,
        ) =>
          'lib/playground/',
        (BuildTechStackSection.playground, BuildTechStackSubRole.unitTest) =>
          'test/playground/',
        _ => '',
      };
    }
    return switch ((section, subRole)) {
      (BuildTechStackSection.domain, BuildTechStackSubRole.implementation) =>
        stackType == BuildTechStackType.frontWeb
            ? 'src/features/{{domain}}/domain/'
            : 'src/core/{{domain}}/domain/',
      (BuildTechStackSection.domain, BuildTechStackSubRole.unitTest) =>
        stackType == BuildTechStackType.frontWeb
            ? 'test/features/{{domain}}/domain/'
            : 'test/{{domain}}/domain/',
      (
        BuildTechStackSection.useCaseSaga,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/application/{{domain}}/',
      (BuildTechStackSection.useCaseSaga, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/application/',
      (BuildTechStackSection.outbound, BuildTechStackSubRole.implementation) =>
        'src/infrastructure/{{domain}}/outbound/',
      (BuildTechStackSection.outbound, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/infrastructure/outbound/',
      (BuildTechStackSection.inbound, BuildTechStackSubRole.implementation) =>
        'src/infrastructure/{{domain}}/inbound/',
      (BuildTechStackSection.inbound, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/infrastructure/inbound/',
      (
        BuildTechStackSection.persistence,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/infrastructure/{{domain}}/outbound/persistence/',
      (BuildTechStackSection.persistence, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/infrastructure/persistence/',
      (
        BuildTechStackSection.bffContracts,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/modules/{{domain}}/inbound/rest/v1/',
      (BuildTechStackSection.bffContracts, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/inbound/rest/v1/',
      (
        BuildTechStackSection.bffOrchestration,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/modules/{{domain}}/orchestration/',
      (
        BuildTechStackSection.bffOrchestration,
        BuildTechStackSubRole.unitTest,
      ) =>
        'test/{{domain}}/orchestration/',
      (
        BuildTechStackSection.bffDownstream,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/modules/{{domain}}/downstream/',
      (BuildTechStackSection.bffDownstream, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/downstream/',
      (
        BuildTechStackSection.bffAuthSession,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/shared/auth/',
      (BuildTechStackSection.bffAuthSession, BuildTechStackSubRole.unitTest) =>
        'test/shared/auth/',
      (BuildTechStackSection.frontData, BuildTechStackSubRole.implementation) =>
        'src/features/{{domain}}/data/',
      (BuildTechStackSection.frontData, BuildTechStackSubRole.unitTest) =>
        'test/features/{{domain}}/data/',
      (
        BuildTechStackSection.frontState,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/features/{{domain}}/state/',
      (BuildTechStackSection.frontState, BuildTechStackSubRole.unitTest) =>
        'test/features/{{domain}}/state/',
      (
        BuildTechStackSection.frontPresentation,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/features/{{domain}}/presentation/',
      (
        BuildTechStackSection.frontPresentation,
        BuildTechStackSubRole.unitTest,
      ) =>
        'test/features/{{domain}}/presentation/',
      (
        BuildTechStackSection.frontNavigation,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/router/',
      (
        BuildTechStackSection.frontNavigation,
        BuildTechStackSubRole.unitTest,
      ) =>
        'test/router/',
      (
        BuildTechStackSection.frontPlatform,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/platform/',
      (BuildTechStackSection.frontPlatform, BuildTechStackSubRole.unitTest) =>
        'test/platform/',
      (
        BuildTechStackSection.boilerplate,
        BuildTechStackSubRole.implementation,
      ) =>
        'src/shared/',
      (BuildTechStackSection.boilerplate, BuildTechStackSubRole.unitTest) =>
        'test/shared/',
      (BuildTechStackSection.devTools, BuildTechStackSubRole.implementation) =>
        '.github/workflows/',
      (BuildTechStackSection.devTools, BuildTechStackSubRole.unitTest) =>
        'test/architecture/',
      (
        BuildTechStackSection.checkIntegration,
        BuildTechStackSubRole.implementation,
      ) =>
        'test/{{domain}}/integration/',
      (
        BuildTechStackSection.checkIntegration,
        BuildTechStackSubRole.unitTest,
      ) =>
        'test/{{domain}}/e2e/',
      (
        BuildTechStackSection.playground,
        BuildTechStackSubRole.implementation,
      ) =>
        stackType == BuildTechStackType.bff
            ? 'src/modules/{{domain}}/playground/'
            : (stackType == BuildTechStackType.frontWeb
                  ? 'src/playground/{{domain}}/'
                  : 'src/\n'
                        '└── infrastructure/\n'
                        '    └── {{domain}}/\n'
                        '        └── playground/'),
      (BuildTechStackSection.playground, BuildTechStackSubRole.unitTest) =>
        'test/{{domain}}/playground/',
    };
  }

  String _foldersText(
    BuildTechStackSection section,
    BuildTechStackSubRole subRole,
  ) => _sectionControllers[(section, subRole)]!.folders.text.trim();

  String _extText(
    BuildTechStackSection section,
    BuildTechStackSubRole subRole,
  ) => _sectionControllers[(section, subRole)]!.ext.text.trim();

  BuildTechStackProfile _buildDraftProfile({
    required String id,
    required String code,
  }) {
    final extraFolders = <String, String>{};
    final extraExtensions = <String, String>{};
    for (final section in BuildTechStackSection.values) {
      for (final subRole in BuildTechStackSubRole.values) {
        final key = BuildTechStackProfile.sectionStorageKey(section, subRole);
        final folders = _foldersText(section, subRole);
        if (folders.isNotEmpty) {
          extraFolders[key] = folders;
        }
        final ext = _extText(section, subRole);
        if (ext.isNotEmpty) {
          extraExtensions[key] = ext;
        }
      }
    }

    return BuildTechStackProfile(
      id: id,
      code: code,
      name: _nameCtrl.text.trim(),
      stackType: _stackType,
      description: _descCtrl.text.trim(),
      technicalStack: _techStackCtrl.text.trim(),
      folderStructure: _foldersCtrl.text.trim(),
      aiDocumentation: _aiDocCtrl.text.trim(),
      domainImplementationFolderStructure: _foldersText(
        BuildTechStackSection.domain,
        BuildTechStackSubRole.implementation,
      ),
      domainUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.domain,
        BuildTechStackSubRole.unitTest,
      ),
      useCaseSagaImplementationFolderStructure: _foldersText(
        BuildTechStackSection.useCaseSaga,
        BuildTechStackSubRole.implementation,
      ),
      useCaseSagaUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.useCaseSaga,
        BuildTechStackSubRole.unitTest,
      ),
      outboundImplementationFolderStructure: _foldersText(
        BuildTechStackSection.outbound,
        BuildTechStackSubRole.implementation,
      ),
      outboundUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.outbound,
        BuildTechStackSubRole.unitTest,
      ),
      inboundImplementationFolderStructure: _foldersText(
        BuildTechStackSection.inbound,
        BuildTechStackSubRole.implementation,
      ),
      inboundUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.inbound,
        BuildTechStackSubRole.unitTest,
      ),
      persistenceImplementationFolderStructure: _foldersText(
        BuildTechStackSection.persistence,
        BuildTechStackSubRole.implementation,
      ),
      persistenceUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.persistence,
        BuildTechStackSubRole.unitTest,
      ),
      boilerplateImplementationFolderStructure: _foldersText(
        BuildTechStackSection.boilerplate,
        BuildTechStackSubRole.implementation,
      ),
      boilerplateUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.boilerplate,
        BuildTechStackSubRole.unitTest,
      ),
      devToolsImplementationFolderStructure: _foldersText(
        BuildTechStackSection.devTools,
        BuildTechStackSubRole.implementation,
      ),
      devToolsUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.devTools,
        BuildTechStackSubRole.unitTest,
      ),
      checkIntegrationImplementationFolderStructure: _foldersText(
        BuildTechStackSection.checkIntegration,
        BuildTechStackSubRole.implementation,
      ),
      checkIntegrationUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.checkIntegration,
        BuildTechStackSubRole.unitTest,
      ),
      playgroundImplementationFolderStructure: _foldersText(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.implementation,
      ),
      playgroundUnitTestFolderStructure: _foldersText(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.unitTest,
      ),
      domainImplementationExtension: _extText(
        BuildTechStackSection.domain,
        BuildTechStackSubRole.implementation,
      ),
      domainUnitTestExtension: _extText(
        BuildTechStackSection.domain,
        BuildTechStackSubRole.unitTest,
      ),
      useCaseSagaImplementationExtension: _extText(
        BuildTechStackSection.useCaseSaga,
        BuildTechStackSubRole.implementation,
      ),
      useCaseSagaUnitTestExtension: _extText(
        BuildTechStackSection.useCaseSaga,
        BuildTechStackSubRole.unitTest,
      ),
      outboundImplementationExtension: _extText(
        BuildTechStackSection.outbound,
        BuildTechStackSubRole.implementation,
      ),
      outboundUnitTestExtension: _extText(
        BuildTechStackSection.outbound,
        BuildTechStackSubRole.unitTest,
      ),
      inboundImplementationExtension: _extText(
        BuildTechStackSection.inbound,
        BuildTechStackSubRole.implementation,
      ),
      inboundUnitTestExtension: _extText(
        BuildTechStackSection.inbound,
        BuildTechStackSubRole.unitTest,
      ),
      persistenceImplementationExtension: _extText(
        BuildTechStackSection.persistence,
        BuildTechStackSubRole.implementation,
      ),
      persistenceUnitTestExtension: _extText(
        BuildTechStackSection.persistence,
        BuildTechStackSubRole.unitTest,
      ),
      boilerplateImplementationExtension: _extText(
        BuildTechStackSection.boilerplate,
        BuildTechStackSubRole.implementation,
      ),
      boilerplateUnitTestExtension: _extText(
        BuildTechStackSection.boilerplate,
        BuildTechStackSubRole.unitTest,
      ),
      devToolsImplementationExtension: _extText(
        BuildTechStackSection.devTools,
        BuildTechStackSubRole.implementation,
      ),
      devToolsUnitTestExtension: _extText(
        BuildTechStackSection.devTools,
        BuildTechStackSubRole.unitTest,
      ),
      checkIntegrationImplementationExtension: _extText(
        BuildTechStackSection.checkIntegration,
        BuildTechStackSubRole.implementation,
      ),
      checkIntegrationUnitTestExtension: _extText(
        BuildTechStackSection.checkIntegration,
        BuildTechStackSubRole.unitTest,
      ),
      playgroundImplementationExtension: _extText(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.implementation,
      ),
      playgroundUnitTestExtension: _extText(
        BuildTechStackSection.playground,
        BuildTechStackSubRole.unitTest,
      ),
      sectionFolderStructures: Map<String, String>.unmodifiable(extraFolders),
      sectionExtensions: Map<String, String>.unmodifiable(extraExtensions),
    );
  }

  Future<void> _exportClaudeSkills() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final draft = _buildDraftProfile(
      id: _selectedId ?? 'stack_export_draft',
      code: _codeCtrl.text.trim(),
    );
    final result = await showBuildTechStackSkillExportDialog(
      context,
      profile: draft,
      initialDirectory: _lastSkillExportDirectory,
      pickDirectory: widget.pickDirectory,
    );
    if (!mounted || result == null) return;
    widget.onSkillsExported?.call(result);
    setState(() {
      _lastSkillExportDirectory = result.outputDirectory.path;
      _feedback =
          '${result.plan.skills.length} skill(s) Claude '
          '(${result.writtenFiles.length} fichier(s)) exporté(s) dans '
          '${result.outputDirectory.path}.';
    });
  }

  Future<void> _saveCurrent() async {
    if (_saving) return;
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final catalog = widget.controller.domainCatalog;
    final trimmedCode = _codeCtrl.text.trim();
    final duplicateCode = catalog.techStacks.any(
      (s) => s.code == trimmedCode && s.id != _selectedId,
    );
    if (duplicateCode) {
      setState(() {
        _feedback = 'Une stack avec le code « $trimmedCode » existe déjà.';
      });
      return;
    }

    final profile = _buildDraftProfile(
      id: _selectedId ?? 'stack_${shortid.generate()}',
      code: trimmedCode,
    );

    setState(() {
      _saving = true;
      _feedback = null;
    });
    final wasCreated = _creatingNew || _selectedId == null;
    try {
      profile.validate();
      final nextStacks = wasCreated
          ? <BuildTechStackProfile>[...catalog.techStacks, profile]
          : <BuildTechStackProfile>[
              for (final existing in catalog.techStacks)
                if (existing.id == profile.id) profile else existing,
            ];
      await widget.controller.updateDomainCatalog(
        catalog.copyWith(
          techStacks: nextStacks,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      widget.onStackSaved?.call(profile, created: wasCreated);
      if (!mounted) return;
      setState(() {
        _loadIntoForm(profile);
        _feedback = 'Stack « ${profile.name} » enregistrée.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _feedback = error is FormatException ? error.message : '$error';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _importMissingPresets(
    List<BuildTechStackProfile> presetsToImport,
  ) async {
    if (_saving || presetsToImport.isEmpty) return;
    final catalog = widget.controller.domainCatalog;
    final existingIds = catalog.techStacks.map((s) => s.id).toSet();
    final existingCodes = catalog.techStacks.map((s) => s.code).toSet();
    final added = <BuildTechStackProfile>[
      for (final preset in presetsToImport)
        if (!existingIds.contains(preset.id) &&
            !existingCodes.contains(preset.code))
          preset,
    ];
    if (added.isEmpty) return;

    setState(() {
      _saving = true;
      _feedback = null;
    });
    try {
      await widget.controller.updateDomainCatalog(
        catalog.copyWith(
          techStacks: <BuildTechStackProfile>[...catalog.techStacks, ...added],
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      if (!mounted) return;
      setState(() {
        _loadIntoForm(added.first);
        _feedback = added.length == 1
            ? 'Preset « ${added.first.name} » ajouté au catalogue.'
            : '${added.length} presets intégrés ajoutés au catalogue.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _feedback = error is FormatException ? error.message : '$error';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  Future<void> _deleteCurrent() async {
    final targetId = _selectedId;
    if (_saving || targetId == null) return;
    final catalog = widget.controller.domainCatalog;
    final nextStacks = catalog.techStacks
        .where((s) => s.id != targetId)
        .toList(growable: false);
    final nextDomains = <FunctionalDomain>[
      for (final domain in catalog.domains)
        if (domain.techStackId == targetId)
          domain.copyWith(clearTechStackId: true)
        else
          domain,
    ];
    final nextServices = <Microservice>[
      for (final service in catalog.microservices)
        if (service.techStackId == targetId)
          service.copyWith(clearTechStackId: true)
        else
          service,
    ];

    setState(() {
      _saving = true;
      _feedback = null;
    });
    try {
      await widget.controller.updateDomainCatalog(
        catalog.copyWith(
          domains: nextDomains,
          microservices: nextServices,
          techStacks: nextStacks,
          updatedAt: DateTime.now().toUtc(),
        ),
      );
      if (!mounted) return;
      setState(() {
        if (nextStacks.isNotEmpty) {
          _loadIntoForm(nextStacks.first);
        } else {
          _startNewStack();
        }
        _feedback = 'Stack supprimée.';
      });
    } on Object catch (error) {
      if (!mounted) return;
      setState(() {
        _feedback = error is FormatException ? error.message : '$error';
      });
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;

    return ListenableBuilder(
      listenable: widget.controller,
      builder: (context, _) {
        final catalog = widget.controller.domainCatalog;
        final stacks = catalog.techStacks;
        final currentProfile = stacks
            .where((s) => s.id == _selectedId)
            .firstOrNull;
        final existingIds = stacks.map((s) => s.id).toSet();
        final existingCodes = stacks.map((s) => s.code).toSet();
        final missingPresets = BuildTechStackProfile.defaults
            .where(
              (p) => !existingIds.contains(p.id) && !existingCodes.contains(p.code),
            )
            .toList(growable: false);

        return Column(
          key: const ValueKey('build-tech-stacks-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 14, 14, 12),
              child: Row(
                children: [
                  Icon(Icons.layers_rounded, color: colors.primary),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Stacks techniques & structures de dossiers',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          'Extensions ajoutées en fin de chaque prompt IA selon la stack du domaine applicatif.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (widget.showCloseButton)
                    IconButton(
                      key: const ValueKey('tech-stack-close-btn'),
                      tooltip: 'Fermer',
                      onPressed: () => Navigator.pop(context),
                      icon: const Icon(Icons.close_rounded),
                    ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SizedBox(
                    width: 260,
                    child: Container(
                      color: colors.surfaceContainerLow.withValues(alpha: 0.6),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    'Stacks (${stacks.length})',
                                    style: theme.textTheme.titleSmall,
                                  ),
                                ),
                                PopupMenuButton<BuildTechStackProfile>(
                                  key: const ValueKey(
                                    'tech-stack-presets-menu-btn',
                                  ),
                                  tooltip: 'Presets intégrés',
                                  enabled: !_saving && SpecForgePrismScope.of(context).canEdit,
                                  icon: const Icon(
                                    Icons.auto_awesome_outlined,
                                    size: 19,
                                  ),
                                  onSelected: (preset) {
                                    final alreadyPresent = stacks
                                        .where(
                                          (s) =>
                                              s.id == preset.id ||
                                              s.code == preset.code,
                                        )
                                        .firstOrNull;
                                    if (alreadyPresent != null) {
                                      setState(
                                        () => _loadIntoForm(alreadyPresent),
                                      );
                                    } else {
                                      unawaited(
                                        _importMissingPresets([preset]),
                                      );
                                    }
                                  },
                                  itemBuilder: (_) => [
                                    for (final preset
                                        in BuildTechStackProfile.defaults)
                                      PopupMenuItem<BuildTechStackProfile>(
                                        key: ValueKey(
                                          'tech-stack-preset-item-${preset.id}',
                                        ),
                                        value: preset,
                                        child: Row(
                                          spacing: 8,
                                          children: [
                                            Icon(
                                              iconForTechStackType(
                                                preset.stackType,
                                              ),
                                              size: 16,
                                            ),
                                            Expanded(
                                              child: Column(
                                                crossAxisAlignment:
                                                    CrossAxisAlignment.start,
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    preset.name,
                                                    maxLines: 1,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                  ),
                                                  Text(
                                                    preset.stackType.label,
                                                    style: theme
                                                        .textTheme
                                                        .bodySmall
                                                        ?.copyWith(
                                                          color: colors
                                                              .onSurfaceVariant,
                                                        ),
                                                  ),
                                                ],
                                              ),
                                            ),
                                            if (existingIds.contains(preset.id))
                                              Icon(
                                                Icons.check_rounded,
                                                size: 15,
                                                color: colors.primary,
                                              ),
                                          ],
                                        ),
                                      ),
                                  ],
                                ),
                                IconButton(
                                  key: const ValueKey('tech-stack-add-btn'),
                                  tooltip: 'Nouvelle stack',
                                  onPressed: _saving
                                      ? null
                                      : () => setState(_startNewStack),
                                  icon: const Icon(Icons.add_rounded),
                                ),
                              ],
                            ),
                          ),
                          const Divider(height: 1),
                          Expanded(
                            child: ListView(
                              padding: const EdgeInsets.all(8),
                              children: [
                                for (final stack in stacks)
                                  _buildStackTile(
                                    context,
                                    catalog: catalog,
                                    stack: stack,
                                    selected:
                                        !_creatingNew && stack.id == _selectedId,
                                  ),
                              ],
                            ),
                          ),
                          if (missingPresets.isNotEmpty)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 8),
                              child: FilledButton.tonalIcon(
                                key: const ValueKey(
                                  'tech-stack-import-missing-presets-btn',
                                ),
                                onPressed: _saving || !SpecForgePrismScope.of(context).canEdit
                                    ? null
                                    : () => unawaited(
                                        _importMissingPresets(missingPresets),
                                      ),
                                icon: const Icon(
                                  Icons.auto_awesome_outlined,
                                  size: 16,
                                ),
                                label: Text(
                                  'Importer ${missingPresets.length} preset(s)',
                                ),
                              ),
                            ),
                          if (currentProfile != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(10, 0, 10, 10),
                              child: OutlinedButton.icon(
                                key: const ValueKey(
                                  'tech-stack-duplicate-btn',
                                ),
                                onPressed: _saving
                                    ? null
                                    : () => setState(
                                        () => _startNewStack(
                                          basedOn: currentProfile,
                                        ),
                                      ),
                                icon: const Icon(
                                  Icons.copy_outlined,
                                  size: 16,
                                ),
                                label: const Text('Dupliquer cette stack'),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  const VerticalDivider(width: 1),
                  Expanded(
                    child: _buildEditorForm(
                      theme,
                      colors,
                      currentProfile: currentProfile,
                    ),
                  ),
                ],
              ),
            ),
          ],
        );
      },
    );
  }

  Widget _buildStackTile(
    BuildContext context, {
    required DomainCatalog catalog,
    required BuildTechStackProfile stack,
    required bool selected,
  }) {
    final usedByCount = catalog.domains
        .where((d) => d.techStackId == stack.id)
        .length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Material(
        type: MaterialType.transparency,
        child: ListTile(
          key: ValueKey('tech-stack-item-${stack.id}'),
          dense: true,
          selected: selected,
          selectedTileColor: Theme.of(context).colorScheme.secondaryContainer,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(10),
          ),
          onTap: () => setState(() => _loadIntoForm(stack)),
          leading: Icon(iconForTechStackType(stack.stackType), size: 18),
          title: Text(stack.name, maxLines: 1, overflow: TextOverflow.ellipsis),
          subtitle: Text(
            '${stack.stackType.shortLabel} · ${stack.code}${usedByCount > 0 ? ' · $usedByCount dom.' : ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
      ),
    );
  }

  Widget _buildEditorForm(
    ThemeData theme,
    ColorScheme colors, {
    required BuildTechStackProfile? currentProfile,
  }) {
    final visibleSections = _visibleSections;
    final matchingPreset = BuildTechStackProfile.defaultPresetById(
      currentProfile?.id,
    );

    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(18, 14, 18, 10),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              spacing: 12,
              children: [
                SizedBox(
                  width: 225,
                  child: DropdownButtonFormField<BuildTechStackType>(
                    key: const ValueKey('tech-stack-type-field'),
                    initialValue: _stackType,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Type de stack *',
                      helperText: 'Adapte les onglets de prompts',
                      isDense: true,
                    ),
                    items: [
                      for (final type in BuildTechStackType.values)
                        DropdownMenuItem<BuildTechStackType>(
                          value: type,
                          child: Row(
                            spacing: 6,
                            children: [
                              Icon(iconForTechStackType(type), size: 15),
                              Expanded(
                                child: Text(
                                  type.label,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                    onChanged: _saving
                        ? null
                        : (nextType) {
                            if (nextType == null) return;
                            setState(() => _changeStackType(nextType));
                          },
                  ),
                ),
                SizedBox(
                  width: 190,
                  child: TextFormField(
                    key: const ValueKey('tech-stack-code-field'),
                    controller: _codeCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Code canonique *',
                      hintText: 'java-spring-boot',
                      helperText: 'kebab-case (YAML)',
                      isDense: true,
                    ),
                    validator: (value) {
                      final trimmed = value?.trim() ?? '';
                      if (trimmed.length < 2 ||
                          trimmed.length > 64 ||
                          !_stackCodePattern.hasMatch(trimmed)) {
                        return 'kebab-case (2 à 64 car.)';
                      }
                      return null;
                    },
                  ),
                ),
                SizedBox(
                  width: 240,
                  child: TextFormField(
                    key: const ValueKey('tech-stack-name-field'),
                    controller: _nameCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Nom de la stack *',
                      hintText: 'Java 21 / Spring Boot 3',
                      isDense: true,
                    ),
                    validator: (value) => (value?.trim().length ?? 0) < 2
                        ? 'Nom requis (2 caractères min.)'
                        : null,
                  ),
                ),
                Expanded(
                  child: TextFormField(
                    key: const ValueKey('tech-stack-description-field'),
                    controller: _descCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Description courte',
                      isDense: true,
                    ),
                  ),
                ),
              ],
            ),
          ),
          Row(
            children: [
              Expanded(
                child: _ScrollableTechStackTabBar(
                  key: ValueKey('tech-stack-tabbar-${_stackType.name}'),
                  controller: _tabController,
                  tabs: [
                    const Tab(
                      key: ValueKey('tech-stack-tab-general'),
                      icon: Icon(Icons.layers_rounded, size: 17),
                      text: 'Stack technique',
                    ),
                    for (final section in visibleSections)
                      Tab(
                        key: ValueKey('tech-stack-tab-${section.name}'),
                        icon: Icon(_iconForSection(section), size: 17),
                        text: section.labelFor(_stackType),
                      ),
                  ],
                  tabItems: [
                    (icon: Icons.layers_rounded, label: 'Stack technique'),
                    for (final section in visibleSections)
                      (
                        icon: _iconForSection(section),
                        label: section.labelFor(_stackType),
                      ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14),
                child: SegmentedButton<bool>(
                  key: const ValueKey('tech-stack-mode-toggle'),
                  style: SegmentedButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                  ),
                  segments: const <ButtonSegment<bool>>[
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.visibility_outlined, size: 16),
                      label: Text('Aperçu'),
                    ),
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.edit_outlined, size: 16),
                      label: Text('Édition'),
                    ),
                  ],
                  selected: <bool>{_isPreviewMode},
                  onSelectionChanged: (selection) {
                    if (selection.isEmpty) return;
                    setState(() => _isPreviewMode = selection.first);
                  },
                ),
              ),
            ],
          ),
          Expanded(
            child: TabBarView(
              key: ValueKey('tech-stack-tabview-${_stackType.name}'),
              controller: _tabController,
              children: [
                _buildGeneralTab(theme, colors),
                for (final section in visibleSections)
                  _buildSectionTab(theme, colors, section),
              ],
            ),
          ),
          const Divider(height: 1),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                if (_feedback != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Text(
                      _feedback!,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colors.primary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                Wrap(
                  alignment: WrapAlignment.end,
                  spacing: 12,
                  runSpacing: 6,
                  children: [
                    if (currentProfile != null)
                      TextButton.icon(
                        key: const ValueKey('tech-stack-delete-btn'),
                        style: TextButton.styleFrom(
                          foregroundColor: colors.error,
                        ),
                        onPressed: _saving || !SpecForgePrismScope.of(context).canEdit
                            ? null
                            : _deleteCurrent,
                        icon: const Icon(
                          Icons.delete_outline_rounded,
                          size: 18,
                        ),
                        label: const Text('Supprimer'),
                      ),
                    if (matchingPreset != null)
                      TextButton.icon(
                        key: const ValueKey('tech-stack-reset-preset-btn'),
                        onPressed: _saving
                            ? null
                            : () => setState(() {
                                _loadIntoForm(matchingPreset);
                                _feedback = 'Valeurs par défaut chargées (cliquez sur Enregistrer pour appliquer).';
                              }),
                        icon: const Icon(Icons.restart_alt_rounded, size: 18),
                        label: const Text('Rétablir le preset'),
                      ),
                    TextButton.icon(
                      key: const ValueKey('tech-stack-export-skill-btn'),
                      onPressed: _saving
                          ? null
                          : () => unawaited(_exportClaudeSkills()),
                      icon: const Icon(Icons.auto_awesome_outlined, size: 18),
                      label: const Text('Export skill'),
                    ),
                    FilledButton.icon(
                      key: const ValueKey('tech-stack-save-btn'),
                      onPressed: _saving || !SpecForgePrismScope.of(context).canEdit
                          ? null
                          : _saveCurrent,
                      icon: const Icon(Icons.save_outlined, size: 18),
                      label: Text(
                        _creatingNew
                            ? 'Créer la stack'
                            : 'Enregistrer les modifications',
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  static IconData _iconForSection(BuildTechStackSection section) =>
      switch (section) {
        BuildTechStackSection.domain => Icons.data_object_rounded,
        BuildTechStackSection.useCaseSaga => Icons.account_tree_outlined,
        BuildTechStackSection.outbound => Icons.call_made_rounded,
        BuildTechStackSection.inbound => Icons.call_received_rounded,
        BuildTechStackSection.persistence => Icons.storage_rounded,
        BuildTechStackSection.bffContracts => Icons.api_rounded,
        BuildTechStackSection.bffOrchestration => Icons.hub_outlined,
        BuildTechStackSection.bffDownstream => Icons.cloud_sync_outlined,
        BuildTechStackSection.bffAuthSession => Icons.shield_outlined,
        BuildTechStackSection.frontData => Icons.sync_alt_rounded,
        BuildTechStackSection.frontState => Icons.memory_rounded,
        BuildTechStackSection.frontPresentation => Icons.widgets_outlined,
        BuildTechStackSection.frontNavigation => Icons.alt_route_rounded,
        BuildTechStackSection.frontPlatform => Icons.phonelink_setup_rounded,
        BuildTechStackSection.boilerplate => Icons.foundation_rounded,
        BuildTechStackSection.devTools => Icons.build_circle_outlined,
        BuildTechStackSection.checkIntegration => Icons.fact_check_outlined,
        BuildTechStackSection.playground => Icons.play_circle_outline_rounded,
      };

  static String _subtitleFor(
    BuildTechStackSection section,
    BuildTechStackSubRole subRole,
    BuildTechStackType stackType,
  ) => switch ((section, subRole)) {
    (BuildTechStackSection.domain, BuildTechStackSubRole.implementation) =>
      stackType.isFrontend
          ? 'Arborescence et consignes ajoutées en fin des prompts Domain — Implémentation (Entités, Value Objects, Failures, ports Repository & UseCases purs).'
          : 'Arborescence et consignes ajoutées en fin des prompts Domain — Implémentation (Agrégats, Entités, Value Objects, Services, Ports).',
    (BuildTechStackSection.domain, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Domain — Test unitaire.',
    (
      BuildTechStackSection.useCaseSaga,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes ajoutées en fin des prompts UseCase / Saga — Implémentation.',
    (BuildTechStackSection.useCaseSaga, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts UseCase / Saga — Test unitaire.',
    (BuildTechStackSection.outbound, BuildTechStackSubRole.implementation) =>
      'Arborescence et consignes ajoutées en fin des prompts Outbound — Implémentation (adaptateurs sortants hors persistance).',
    (BuildTechStackSection.outbound, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Outbound — Test unitaire.',
    (BuildTechStackSection.inbound, BuildTechStackSubRole.implementation) =>
      'Arborescence et consignes ajoutées en fin des prompts Inbound — Implémentation (contrôleurs, DTOs, consumers).',
    (BuildTechStackSection.inbound, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Inbound — Test unitaire.',
    (
      BuildTechStackSection.persistence,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes ajoutées en fin des prompts Persistance — Implémentation (schémas, mappers, repositories).',
    (BuildTechStackSection.persistence, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Persistance — Test unitaire.',
    (
      BuildTechStackSection.bffContracts,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes pour les endpoints BFF, schémas Zod d’entrée, ViewModels écran et traduction RFC 7807.',
    (BuildTechStackSection.bffContracts, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes pour les tests unitaires des contrôleurs BFF, schémas Zod et mappers ViewModel.',
    (
      BuildTechStackSection.bffOrchestration,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes pour les Use Cases BFF, l’agrégation fan-out/fan-in et la dégradation gracieuse.',
    (
      BuildTechStackSection.bffOrchestration,
      BuildTechStackSubRole.unitTest,
    ) =>
      'Arborescence et consignes pour les tests unitaires d’orchestration BFF (fakes downstream, pannes partielles, cache).',
    (
      BuildTechStackSection.bffDownstream,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes pour les clients HTTP/gRPC downstream, Anti-Corruption Layer Zod et résilience (timeout/retry/circuit breaker).',
    (BuildTechStackSection.bffDownstream, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes pour les tests unitaires des clients downstream (MockAgent/MSW, ACL, timeout & retry).',
    (
      BuildTechStackSection.bffAuthSession,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes pour l’authentification BFF (cookies/JWT, CSRF, RBAC), le cache Redis et le rate-limiting.',
    (BuildTechStackSection.bffAuthSession, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes pour les tests unitaires des guards Auth/RBAC, CSRF, sessions et cache Redis.',
    (BuildTechStackSection.frontData, BuildTechStackSubRole.implementation) =>
      'Arborescence et consignes pour les DataSources remote/local, DTOs, mappers et implémentations de repositories front.',
    (BuildTechStackSection.frontData, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes pour les tests unitaires DTOs, mappers, DataSources et traduction d’erreurs réseau/cache.',
    (BuildTechStackSection.frontState, BuildTechStackSubRole.implementation) =>
      stackType == BuildTechStackType.frontMobile
          ? 'Arborescence et consignes pour les Providers / Notifiers Riverpod, états immuables et gestion de l’annulation/invalidation.'
          : 'Arborescence et consignes pour la gestion d’état front (Store, actions async, sélecteurs, invalidation).',
    (BuildTechStackSection.frontState, BuildTechStackSubRole.unitTest) =>
      stackType == BuildTechStackType.frontMobile
          ? 'Arborescence et consignes pour les tests isolés des Providers/Notifiers (`ProviderContainer` + overrides).'
          : 'Arborescence et consignes pour les tests unitaires du Store / state management front.',
    (
      BuildTechStackSection.frontPresentation,
      BuildTechStackSubRole.implementation,
    ) =>
      stackType == BuildTechStackType.frontMobile
          ? 'Arborescence et consignes pour les écrans, widgets Material 3, formulaires, états (loading/error/empty/data) et accessibilité.'
          : 'Arborescence et consignes pour les pages, composants Design System, formulaires, accessibilité WCAG et responsive.',
    (
      BuildTechStackSection.frontPresentation,
      BuildTechStackSubRole.unitTest,
    ) =>
      stackType == BuildTechStackType.frontMobile
          ? 'Arborescence et consignes pour les Widget tests et Golden tests des écrans et composants.'
          : 'Arborescence et consignes pour les tests de composants UI et d’accessibilité.',
    (
      BuildTechStackSection.frontNavigation,
      BuildTechStackSubRole.implementation,
    ) =>
      stackType == BuildTechStackType.frontMobile
          ? 'Arborescence et consignes pour GoRouter, routes typées, ShellRoute, guards auth et deep links.'
          : 'Arborescence et consignes pour le routage web, layouts imbriqués, guards auth/RBAC et SEO/query params.',
    (BuildTechStackSection.frontNavigation, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes pour les tests unitaires des guards de navigation, redirections et routes.',
    (
      BuildTechStackSection.frontPlatform,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes pour les services natifs mobile (stockage sécurisé, connectivité offline, permissions, push, lifecycle).',
    (BuildTechStackSection.frontPlatform, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes pour les tests unitaires des adaptateurs natifs et de la synchronisation offline.',
    (
      BuildTechStackSection.boilerplate,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes ajoutées en fin des prompts Boilerplate — Implémentation (bootstrap, config, logger, socle partagé).',
    (BuildTechStackSection.boilerplate, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Boilerplate — Test unitaire.',
    (BuildTechStackSection.devTools, BuildTechStackSubRole.implementation) =>
      'Arborescence et consignes ajoutées en fin des prompts Dev Tools — Implémentation (analyse statique, linter, runner de tests, scripts CI).',
    (BuildTechStackSection.devTools, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Dev Tools — Test unitaire (tests d’architecture & conformité tooling).',
    (
      BuildTechStackSection.checkIntegration,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes ajoutées en fin des prompts Check Integration — Implémentation (câblage DI, harnesses d’intégration).',
    (BuildTechStackSection.checkIntegration, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Check Integration — Test unitaire (vérification bout-en-bout & suite complète).',
    (
      BuildTechStackSection.playground,
      BuildTechStackSubRole.implementation,
    ) =>
      'Arborescence et consignes ajoutées en fin des prompts Playground — Implémentation (bac à sable local, scripts/galerie de démonstration).',
    (BuildTechStackSection.playground, BuildTechStackSubRole.unitTest) =>
      'Arborescence et consignes ajoutées en fin des prompts Playground — Test unitaire (tests de fumée et non-régression du playground).',
  };

  Widget _buildMarkdownFieldOrPreview({
    required Key fieldKey,
    required Key previewKey,
    required TextEditingController controller,
    required String label,
    String? helperText,
  }) {
    if (_isPreviewMode) {
      return ValueListenableBuilder<TextEditingValue>(
        key: previewKey,
        valueListenable: controller,
        builder: (context, value, _) => MarkdownRulesPreview(
          markdown: value.text,
          label: label,
          helperText: helperText,
          onOpenFullViewer: value.text.trim().isEmpty
              ? null
              : () => unawaited(
                  showSpecMarkdownViewerDialog(
                    context,
                    markdown: value.text,
                    title: '${_nameCtrl.text.trim().isEmpty ? 'Stack' : _nameCtrl.text.trim()} — $label',
                    filenameStem: 'stack_${_codeCtrl.text.trim()}_$label',
                  ),
                ),
        ),
      );
    }

    return TextFormField(
      key: fieldKey,
      controller: controller,
      expands: true,
      maxLines: null,
      minLines: null,
      textAlignVertical: TextAlignVertical.top,
      decoration: InputDecoration(
        labelText: label,
        helperText: helperText,
        alignLabelWithHint: true,
        border: const OutlineInputBorder(),
      ),
    );
  }

  Widget _buildGeneralTab(ThemeData theme, ColorScheme colors) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            'Décrivez la stack technique globale (injectée dans tous les prompts), une structure de dossiers de repli et les consignes de Documentation IA (ajoutées à la toute fin de chaque prompt).',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Expanded(
            flex: 5,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    spacing: 12,
                    children: [
                      Expanded(
                        flex: 3,
                        child: _buildMarkdownFieldOrPreview(
                          fieldKey: const ValueKey('tech-stack-technical-field'),
                          previewKey: const ValueKey(
                            'tech-stack-technical-preview',
                          ),
                          controller: _techStackCtrl,
                          label:
                              'Stack technique (langage, frameworks, outils)',
                        ),
                      ),
                      Expanded(
                        flex: 2,
                        child: TextFormField(
                          key: const ValueKey('tech-stack-folders-field'),
                          controller: _foldersCtrl,
                          readOnly: _isPreviewMode,
                          expands: true,
                          maxLines: null,
                          minLines: null,
                          textAlignVertical: TextAlignVertical.top,
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12.5,
                          ),
                          decoration: const InputDecoration(
                            labelText:
                                'Structure des dossiers commune (repli optionnel)',
                            helperText:
                                'Utilisée uniquement lorsqu’un sous-onglet n’a pas sa propre structure. Supporte {{domain}}.',
                            alignLabelWithHint: true,
                            border: OutlineInputBorder(),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Expanded(
                  child: _buildMarkdownFieldOrPreview(
                    fieldKey: const ValueKey(
                      'tech-stack-ai-documentation-field',
                    ),
                    previewKey: const ValueKey(
                      'tech-stack-ai-documentation-preview',
                    ),
                    controller: _aiDocCtrl,
                    label: 'Documentation IA',
                    helperText:
                        'Ajoutée à la toute fin de chaque prompt généré. Supporte {{domain}} et {{module}}.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionTab(
    ThemeData theme,
    ColorScheme colors,
    BuildTechStackSection section,
  ) {
    return DefaultTabController(
      key: ValueKey('tech-stack-section-tabs-${section.name}'),
      length: BuildTechStackSubRole.values.length,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            color: colors.surfaceContainerLow.withValues(alpha: 0.45),
            child: TabBar(
              isScrollable: true,
              tabAlignment: TabAlignment.start,
              tabs: [
                for (final subRole in BuildTechStackSubRole.values)
                  Tab(
                    key: ValueKey(
                      'tech-stack-subtab-${section.name}-${subRole.name}',
                    ),
                    icon: Icon(
                      subRole == BuildTechStackSubRole.implementation
                          ? Icons.code_rounded
                          : Icons.science_outlined,
                      size: 16,
                    ),
                    text: subRole.label,
                  ),
              ],
            ),
          ),
          Expanded(
            child: TabBarView(
              children: [
                for (final subRole in BuildTechStackSubRole.values)
                  _buildRoleTab(
                    theme: theme,
                    colors: colors,
                    roleTitle:
                        '${section.labelFor(_stackType)} — ${subRole.label}',
                    roleSubtitle: _subtitleFor(section, subRole, _stackType),
                    foldersKey: ValueKey(
                      'tech-stack-folders-${section.name}-${subRole.name}-field',
                    ),
                    foldersController:
                        _sectionControllers[(section, subRole)]!.folders,
                    extensionKey: ValueKey(
                      'tech-stack-ext-${section.name}-${subRole.name}-field',
                    ),
                    extensionPreviewKey: ValueKey(
                      'tech-stack-ext-${section.name}-${subRole.name}-preview',
                    ),
                    extensionController:
                        _sectionControllers[(section, subRole)]!.ext,
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildRoleTab({
    required ThemeData theme,
    required ColorScheme colors,
    required String roleTitle,
    required String roleSubtitle,
    required Key foldersKey,
    required TextEditingController foldersController,
    required Key extensionKey,
    required Key extensionPreviewKey,
    required TextEditingController extensionController,
  }) {
    return Padding(
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        spacing: 12,
        children: [
          Text(
            roleSubtitle,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
          Expanded(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              spacing: 16,
              children: [
                Expanded(
                  child: TextFormField(
                    key: foldersKey,
                    controller: foldersController,
                    readOnly: _isPreviewMode,
                    expands: true,
                    maxLines: null,
                    minLines: null,
                    textAlignVertical: TextAlignVertical.top,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12.5,
                    ),
                    decoration: InputDecoration(
                      labelText: 'Structure des dossiers — $roleTitle',
                      helperText:
                          'Utilisez {{domain}} pour injecter automatiquement le code du domaine applicatif.',
                      alignLabelWithHint: true,
                      border: const OutlineInputBorder(),
                    ),
                  ),
                ),
                Expanded(
                  child: _buildMarkdownFieldOrPreview(
                    fieldKey: extensionKey,
                    previewKey: extensionPreviewKey,
                    controller: extensionController,
                    label: 'Consignes spécifiques — $roleTitle',
                    helperText:
                        'Ajoutées en fin de prompt après la structure des dossiers.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Barre d'onglets horizontale défilable affichant des boutons de navigation
/// gauche/droite et un menu complet des onglets lorsque la largeur disponible
/// ne permet pas d'afficher tous les onglets simultanément.
class _ScrollableTechStackTabBar extends StatefulWidget {
  const _ScrollableTechStackTabBar({
    required this.controller,
    required this.tabs,
    required this.tabItems,
    super.key,
  });

  final TabController controller;
  final List<Tab> tabs;
  final List<({IconData icon, String label})> tabItems;

  @override
  State<_ScrollableTechStackTabBar> createState() =>
      _ScrollableTechStackTabBarState();
}

class _ScrollableTechStackTabBarState
    extends State<_ScrollableTechStackTabBar> {
  final GlobalKey _tabBarKey = GlobalKey();
  bool _hasOverflow = false;
  bool _canScrollLeft = false;
  bool _canScrollRight = false;
  bool _pendingHasOverflow = false;
  bool _pendingCanScrollLeft = false;
  bool _pendingCanScrollRight = false;
  bool _scheduledUpdate = false;
  double? _lastWidth;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onTabChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromPosition());
  }

  @override
  void didUpdateWidget(_ScrollableTechStackTabBar oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onTabChanged);
      widget.controller.addListener(_onTabChanged);
    }
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromPosition());
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onTabChanged);
    super.dispose();
  }

  void _onTabChanged() {
    if (!mounted) return;
    setState(() {});
    WidgetsBinding.instance.addPostFrameCallback((_) => _syncFromPosition());
  }

  ScrollPosition? _findTabBarScrollPosition() {
    ScrollPosition? found;
    void visit(Element element) {
      if (found != null) return;
      if (element is StatefulElement && element.state is ScrollableState) {
        final position = (element.state as ScrollableState).position;
        if (position.axis == Axis.horizontal) {
          found = position;
          return;
        }
      }
      element.visitChildren(visit);
    }

    _tabBarKey.currentContext?.visitChildElements(visit);
    return found;
  }

  void _syncFromPosition() {
    if (!mounted) return;
    final position = _findTabBarScrollPosition();
    if (position == null || !position.hasContentDimensions) return;
    _applyMetrics(position, immediate: true);
  }

  void _applyMetrics(ScrollMetrics metrics, {required bool immediate}) {
    if (metrics.axis != Axis.horizontal) return;
    final hasOverflow = metrics.maxScrollExtent > 1.0;
    final canLeft = metrics.extentBefore > 1.0;
    final canRight = metrics.extentAfter > 1.0;
    _pendingHasOverflow = hasOverflow;
    _pendingCanScrollLeft = canLeft;
    _pendingCanScrollRight = canRight;
    if (hasOverflow == _hasOverflow &&
        canLeft == _canScrollLeft &&
        canRight == _canScrollRight) {
      return;
    }
    if (immediate) {
      setState(() {
        _hasOverflow = hasOverflow;
        _canScrollLeft = canLeft;
        _canScrollRight = canRight;
      });
      return;
    }
    if (_scheduledUpdate) return;
    _scheduledUpdate = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduledUpdate = false;
      if (!mounted) return;
      if (_hasOverflow == _pendingHasOverflow &&
          _canScrollLeft == _pendingCanScrollLeft &&
          _canScrollRight == _pendingCanScrollRight) {
        return;
      }
      setState(() {
        _hasOverflow = _pendingHasOverflow;
        _canScrollLeft = _pendingCanScrollLeft;
        _canScrollRight = _pendingCanScrollRight;
      });
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  void _scrollBy(int direction) {
    final position = _findTabBarScrollPosition();
    if (position == null || !position.hasPixels) return;
    final step = math.max(180.0, position.viewportDimension * 0.65);
    final target = (position.pixels + direction * step).clamp(
      position.minScrollExtent,
      position.maxScrollExtent,
    );
    unawaited(
      position.animateTo(
        target,
        duration: const Duration(milliseconds: 220),
        curve: Curves.easeOutCubic,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;

    return LayoutBuilder(
      builder: (context, constraints) {
        if (_lastWidth != constraints.maxWidth) {
          _lastWidth = constraints.maxWidth;
          WidgetsBinding.instance.addPostFrameCallback(
            (_) => _syncFromPosition(),
          );
        }
        return Row(
          children: [
            if (_hasOverflow)
              IconButton(
                key: const ValueKey('tech-stack-tabs-scroll-left-btn'),
                tooltip: 'Onglets précédents',
                visualDensity: VisualDensity.compact,
                onPressed: _canScrollLeft ? () => _scrollBy(-1) : null,
                icon: const Icon(Icons.chevron_left_rounded, size: 20),
              ),
            Expanded(
              child: NotificationListener<ScrollMetricsNotification>(
                onNotification: (notification) {
                  _applyMetrics(notification.metrics, immediate: false);
                  return false;
                },
                child: NotificationListener<ScrollNotification>(
                  onNotification: (notification) {
                    _applyMetrics(notification.metrics, immediate: false);
                    return false;
                  },
                  child: TabBar(
                    key: _tabBarKey,
                    controller: widget.controller,
                    isScrollable: true,
                    tabAlignment: TabAlignment.start,
                    tabs: widget.tabs,
                  ),
                ),
              ),
            ),
            if (_hasOverflow) ...[
              IconButton(
                key: const ValueKey('tech-stack-tabs-scroll-right-btn'),
                tooltip: 'Onglets suivants',
                visualDensity: VisualDensity.compact,
                onPressed: _canScrollRight ? () => _scrollBy(1) : null,
                icon: const Icon(Icons.chevron_right_rounded, size: 20),
              ),
              PopupMenuButton<int>(
                key: const ValueKey('tech-stack-tabs-menu-btn'),
                tooltip: 'Tous les onglets',
                padding: EdgeInsets.zero,
                icon: const Icon(Icons.more_horiz_rounded, size: 20),
                onSelected: (index) => widget.controller.animateTo(index),
                itemBuilder: (context) => <PopupMenuEntry<int>>[
                  for (var i = 0; i < widget.tabItems.length; i++)
                    PopupMenuItem<int>(
                      key: ValueKey('tech-stack-tabs-menu-item-$i'),
                      value: i,
                      child: Row(
                        spacing: 8,
                        children: [
                          Icon(
                            widget.tabItems[i].icon,
                            size: 17,
                            color: i == widget.controller.index
                                ? colors.primary
                                : colors.onSurfaceVariant,
                          ),
                          Expanded(
                            child: Text(
                              widget.tabItems[i].label,
                              style: i == widget.controller.index
                                  ? TextStyle(
                                      fontWeight: FontWeight.w700,
                                      color: colors.primary,
                                    )
                                  : null,
                            ),
                          ),
                          if (i == widget.controller.index)
                            Icon(
                              Icons.check_rounded,
                              size: 16,
                              color: colors.primary,
                            ),
                        ],
                      ),
                    ),
                ],
              ),
            ],
          ],
        );
      },
    );
  }
}

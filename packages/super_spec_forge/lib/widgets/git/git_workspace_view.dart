/// Vue complète de gestion et de déploiement Git du workspace ([GitWorkspaceView]).
///
/// Permet d'initialiser un dépôt Git (`git init` + `.gitignore` + remote
/// optionnel), d'inspecter les modifications et diffs, de gérer l'index
/// (stage/unstage/discard), de suggérer un message de commit via l'IA,
/// de commiter, pousser, tirer (`pull` avec rechargement automatique du
/// workspace), synchroniser (`fetch`) et gérer les branches locales.
library;

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:material_ui/material_ui.dart';

import '../../services/spec_forge_controller.dart';
import '../../services/spec_git_service.dart';
import '../spec_forge_glass.dart';
import 'git_dialogs.dart';

/// Onglet actif dans le panneau de détail droit de [GitWorkspaceView].
enum _GitDetailTab { diff, history, branches }

/// Atelier Git de `super_spec_forge` (Outils › Versions).
class GitWorkspaceView extends StatefulWidget {
  /// Crée la vue Git connectée au [controller] et au [gitService].
  const GitWorkspaceView({
    required this.controller,
    this.gitService,
    this.onStatusChanged,
    super.key,
  });

  /// Contrôleur principal de `super_spec_forge`.
  final SpecForgeController controller;

  /// Service Git injectable (par défaut [SpecGitService]).
  final SpecGitService? gitService;

  /// Notifie le shell parent après une actualisation ; `null` en cas d'échec.
  final ValueChanged<GitWorkspaceStatus?>? onStatusChanged;

  @override
  State<GitWorkspaceView> createState() => _GitWorkspaceViewState();
}

class _GitWorkspaceViewState extends State<GitWorkspaceView> {
  late final _defaultGitService = SpecGitService();
  SpecGitService get _gitService => widget.gitService ?? _defaultGitService;
  final TextEditingController _initBranchController = TextEditingController(
    text: 'main',
  );
  final TextEditingController _initRemoteController = TextEditingController();
  final TextEditingController _initCommitMessageController =
      TextEditingController(
        text: 'chore: initialisation du workspace SuperSpecForge',
      );
  final TextEditingController _commitMessageController =
      TextEditingController();

  static const double _changeItemExtent = 56;

  final ScrollController _changesScrollController = ScrollController();

  bool _initEnsureGitignore = true;
  bool _initCreateFirstCommit = true;

  GitWorkspaceStatus? _status;
  bool _loading = true;
  bool _refreshing = false;
  bool _busy = false;
  bool _suggestingCommit = false;
  String? _busyLabel;
  String? _errorTitle;
  String? _errorDetails;
  String? _infoMessage;

  _GitDetailTab _detailTab = _GitDetailTab.diff;
  String? _selectedFilePath;
  List<String> _selectedDiffLines = const <String>[];
  bool _loadingDiff = false;
  String _trackedWorkspacePath = '';
  int _refreshToken = 0;

  @override
  void initState() {
    super.initState();
    _trackedWorkspacePath = widget.controller.workspaceDirectory.path;
    widget.controller.addListener(_onControllerChanged);
    widget.controller.isSavingListenable.addListener(_onSavingChanged);
    unawaited(_refreshStatus());
  }

  @override
  void didUpdateWidget(covariant GitWorkspaceView oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChanged);
      oldWidget.controller.isSavingListenable.removeListener(_onSavingChanged);
      widget.controller.addListener(_onControllerChanged);
      widget.controller.isSavingListenable.addListener(_onSavingChanged);
      _trackedWorkspacePath = widget.controller.workspaceDirectory.path;
    }
    if (oldWidget.controller != widget.controller ||
        oldWidget.gitService != widget.gitService) {
      unawaited(_refreshStatus());
    }
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    widget.controller.isSavingListenable.removeListener(_onSavingChanged);
    _changesScrollController.dispose();
    _initBranchController.dispose();
    _initRemoteController.dispose();
    _initCommitMessageController.dispose();
    _commitMessageController.dispose();
    super.dispose();
  }

  void _onSavingChanged() {
    if (mounted) setState(() {});
  }

  Directory get _workspaceDir => widget.controller.workspaceDirectory;

  bool get _workspaceLocked =>
      widget.controller.isSending || widget.controller.isSaving;

  void _onControllerChanged() {
    final currentPath = widget.controller.workspaceDirectory.path;
    if (currentPath != _trackedWorkspacePath) {
      _trackedWorkspacePath = currentPath;
      _selectedFilePath = null;
      _selectedDiffLines = const <String>[];
      _errorTitle = null;
      _errorDetails = null;
      _infoMessage = null;
      if (_changesScrollController.hasClients) {
        _changesScrollController.jumpTo(0);
      }
      unawaited(_refreshStatus());
    }
  }

  Future<void> _refreshStatus({bool keepFeedback = false}) async {
    final token = ++_refreshToken;
    final workspace = _workspaceDir;
    bool isCurrent() =>
        mounted &&
        token == _refreshToken &&
        workspace.path == _workspaceDir.path;
    if (mounted) {
      setState(() {
        _loading = _status == null;
        _refreshing = true;
        if (!keepFeedback) {
          _errorTitle = null;
          _errorDetails = null;
        }
      });
    }
    try {
      final status = await _gitService.inspect(workspace);
      if (!isCurrent()) return;
      GitFileStatus? selectedFile;
      if (status.changes.isNotEmpty) {
        if (_selectedFilePath != null) {
          for (final change in status.changes) {
            if (change.path == _selectedFilePath) {
              selectedFile = change;
              break;
            }
          }
        }
        selectedFile ??= status.changes.first;
      }
      final nextSelectedPath = selectedFile?.path;
      setState(() {
        _status = status;
        _loading = false;
        _refreshing = false;
        _selectedFilePath = nextSelectedPath;
        if (nextSelectedPath == null) {
          _selectedDiffLines = const <String>[];
        }
      });
      widget.onStatusChanged?.call(status);
      if (selectedFile != null) {
        unawaited(_loadDiffFor(selectedFile));
      }
    } catch (e) {
      if (!isCurrent()) return;
      setState(() {
        _loading = false;
        _refreshing = false;
        _errorTitle = 'Impossible d’inspecter le dépôt Git.';
        _errorDetails = e.toString();
      });
      widget.onStatusChanged?.call(null);
    }
  }

  Future<void> _loadDiffFor(GitFileStatus file) async {
    setState(() {
      _selectedFilePath = file.path;
      _loadingDiff = true;
    });
    final diff = await _gitService.getFileDiff(_workspaceDir, file);
    if (!mounted || _selectedFilePath != file.path) return;
    final lines = LineSplitter.split(diff).toList(growable: false);
    setState(() {
      _selectedDiffLines = lines;
      _loadingDiff = false;
    });
  }

  Future<bool> _runAction({
    required String label,
    required Future<String?> Function() action,
    bool reloadControllerWorkspace = false,
  }) async {
    if (_busy) return false;
    if (reloadControllerWorkspace && _workspaceLocked) {
      setState(() {
        _errorTitle =
            'Action impossible pendant une génération IA ou une sauvegarde en cours.';
        _errorDetails = null;
      });
      return false;
    }
    setState(() {
      _busy = true;
      _busyLabel = label;
      _errorTitle = null;
      _errorDetails = null;
      _infoMessage = null;
    });
    var succeeded = false;
    try {
      final successMsg = await action();
      if (reloadControllerWorkspace) {
        await widget.controller.reloadWorkspace();
      }
      succeeded = true;
      if (mounted) {
        setState(() {
          _infoMessage = successMsg;
        });
      }
    } on SpecGitException catch (e) {
      if (mounted) {
        setState(() {
          _errorTitle = e.message;
          _errorDetails = e.details.isEmpty ? null : e.details;
        });
      }
    } catch (e) {
      if (mounted) {
        setState(() {
          _errorTitle = 'Erreur Git inattendue.';
          _errorDetails = e.toString();
        });
      }
    } finally {
      await _refreshStatus(keepFeedback: true);
      if (mounted) {
        setState(() {
          _busy = false;
          _busyLabel = null;
        });
      }
    }
    return succeeded;
  }

  Future<void> _handleInitRepository() async {
    final branch = _initBranchController.text.trim().isEmpty
        ? 'main'
        : _initBranchController.text.trim();
    final remote = _initRemoteController.text.trim();
    final commitMsg = _initCommitMessageController.text.trim();
    await _runAction(
      label: 'Initialisation du dépôt Git…',
      action: () async {
        await _gitService.initRepository(
          _workspaceDir,
          initialBranch: branch,
          remoteUrl: remote.isEmpty ? null : remote,
          ensureGitignore: _initEnsureGitignore,
          createInitialCommit: _initCreateFirstCommit,
          initialCommitMessage: commitMsg,
        );
        return 'Dépôt Git initialisé sur la branche « $branch ».';
      },
    );
  }

  Future<void> _handleConfigureRemote() async {
    final result = await showGitRemoteDialog(
      context,
      currentRemote: _status?.originRemote,
    );
    if (result == null || !mounted) return;
    await _runAction(
      label: result.remove
          ? 'Suppression du remote…'
          : 'Configuration du remote…',
      action: () async {
        if (result.remove) {
          await _gitService.removeRemote(_workspaceDir, name: result.name);
          return 'Remote « ${result.name} » déconnecté.';
        }
        await _gitService.setRemote(
          _workspaceDir,
          name: result.name,
          url: result.url,
        );
        return 'Remote « ${result.name} » configuré (${result.url}).';
      },
    );
  }

  Future<void> _handleConfigureIdentity() async {
    final result = await showGitIdentityDialog(
      context,
      currentIdentity: _status?.identity ?? const GitUserIdentity(),
    );
    if (result == null || !mounted) return;
    await _runAction(
      label: 'Enregistrement de l’identité Git…',
      action: () async {
        await _gitService.setUserIdentity(
          _workspaceDir,
          name: result.name,
          email: result.email,
        );
        return 'Identité Git enregistrée : ${result.name} <${result.email}>.';
      },
    );
  }

  Future<void> _handleEnsureGitignore() async {
    await _runAction(
      label: 'Création du fichier .gitignore…',
      action: () async {
        await _gitService.ensureGitignore(_workspaceDir);
        return 'Fichier .gitignore généré pour le workspace.';
      },
    );
  }

  Future<void> _handleCommit({bool pushAfter = false}) async {
    final status = _status;
    if (status == null || !status.isGitRepo) return;
    final message = _commitMessageController.text.trim();
    if (message.isEmpty) {
      setState(() {
        _errorTitle = 'Saisissez un message de commit avant de valider.';
        _errorDetails = null;
      });
      return;
    }
    if (!status.hasChanges) {
      setState(() {
        _errorTitle = 'Aucune modification à commiter.';
        _errorDetails = null;
      });
      return;
    }
    final stageAll = status.stagedCount == 0;
    final remote = status.originRemote;
    final count = stageAll ? status.changes.length : status.stagedCount;
    final ok = await _runAction(
      label: pushAfter
          ? 'Commit et Push ($count fichier${count > 1 ? 's' : ''})…'
          : stageAll
          ? 'Indexation et commit de $count fichier${count > 1 ? 's' : ''}…'
          : 'Création du commit ($count fichier${count > 1 ? 's' : ''})…',
      action: () async {
        await _gitService.commit(
          _workspaceDir,
          message: message,
          stageAllChanges: stageAll,
        );
        if (pushAfter && remote != null) {
          await _gitService.push(
            _workspaceDir,
            remote: remote.name,
            branch: status.isDetachedHead ? null : status.currentBranch,
            setUpstream: status.upstreamBranch == null,
          );
          return 'Commit enregistré et poussé vers ${remote.name}/${status.currentBranch}.';
        }
        return 'Commit enregistré.';
      },
    );
    if (ok && mounted) {
      _commitMessageController.clear();
    }
  }

  Future<void> _handleSuggestCommitMessage() async {
    if (_busy || _suggestingCommit) return;
    final status = _status;
    if (status == null || !status.hasChanges) return;
    setState(() {
      _suggestingCommit = true;
      _errorTitle = null;
      _errorDetails = null;
    });
    try {
      final ctx = await _gitService.getCommitContextForAi(_workspaceDir);
      final suggestion = await widget.controller.suggestGitCommitMessage(
        statusSummary: ctx.statusSummary,
        diffExcerpt: ctx.diffExcerpt,
      );
      if (!mounted) return;
      if (suggestion.isNotEmpty) {
        _commitMessageController.text = suggestion;
        setState(() {
          _infoMessage = 'Message de commit suggéré par l’IA.';
        });
      }
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _errorTitle = 'Impossible de générer une suggestion de commit IA.';
        _errorDetails = e.toString();
      });
    } finally {
      if (mounted) {
        setState(() => _suggestingCommit = false);
      }
    }
  }

  Future<void> _handlePush() async {
    final status = _status;
    final remote = status?.originRemote;
    if (status == null || remote == null) {
      await _handleConfigureRemote();
      return;
    }
    await _runAction(
      label: 'Push vers ${remote.name}…',
      action: () async {
        await _gitService.push(
          _workspaceDir,
          remote: remote.name,
          branch: status.isDetachedHead ? null : status.currentBranch,
          setUpstream: status.upstreamBranch == null,
        );
        return 'Branche « ${status.currentBranch} » poussée vers ${remote.name}.';
      },
    );
  }

  Future<void> _handlePull() async {
    final status = _status;
    final remote = status?.originRemote;
    if (status == null || remote == null) {
      await _handleConfigureRemote();
      return;
    }
    await _runAction(
      label: 'Pull depuis ${remote.name}…',
      reloadControllerWorkspace: true,
      action: () async {
        final res = await _gitService.pull(
          _workspaceDir,
          remote: remote.name,
          branch: status.isDetachedHead ? null : status.currentBranch,
        );
        final out = res.stdout.trim();
        return out.isEmpty
            ? 'Workspace synchronisé depuis ${remote.name} et rechargé.'
            : 'Pull terminé et workspace rechargé ($out).';
      },
    );
  }

  Future<void> _handleFetch() async {
    final remote = _status?.originRemote;
    if (remote == null) {
      await _handleConfigureRemote();
      return;
    }
    await _runAction(
      label: 'Synchronisation distante (fetch)…',
      action: () async {
        await _gitService.fetch(_workspaceDir, remote: remote.name);
        return 'Références distantes actualisées depuis ${remote.name}.';
      },
    );
  }

  Future<void> _handleCreateBranch() async {
    final status = _status;
    if (status == null) return;
    final res = await showGitCreateBranchDialog(
      context,
      currentBranch: status.currentBranch,
    );
    if (res == null || !mounted) return;
    await _runAction(
      label: 'Création de la branche « ${res.name} »…',
      reloadControllerWorkspace: res.checkout,
      action: () async {
        await _gitService.createBranch(
          _workspaceDir,
          name: res.name,
          checkout: res.checkout,
        );
        return res.checkout
            ? 'Branche « ${res.name} » créée et activée.'
            : 'Branche « ${res.name} » créée.';
      },
    );
  }

  Future<void> _handleCheckoutBranch(String branchName) async {
    await _runAction(
      label: 'Bascule vers « $branchName »…',
      reloadControllerWorkspace: true,
      action: () async {
        await _gitService.checkoutBranch(_workspaceDir, branchName);
        return 'Branche active : « $branchName » (workspace rechargé).';
      },
    );
  }

  Future<void> _handleDeleteBranch(String branchName) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Supprimer la branche locale ?'),
        content: Text(
          'Voulez-vous supprimer la branche locale « $branchName » ? '
          'Cette action échoue si elle contient des commits non fusionnés.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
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
    if (confirm != true || !mounted) return;
    await _runAction(
      label: 'Suppression de « $branchName »…',
      action: () async {
        await _gitService.deleteBranch(_workspaceDir, branchName);
        return 'Branche locale « $branchName » supprimée.';
      },
    );
  }

  Future<void> _handleDiscardFile(GitFileStatus file) async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        key: const ValueKey('git-discard-confirm-dialog'),
        title: Text(
          file.isUntracked
              ? 'Supprimer le fichier non suivi ?'
              : 'Annuler les modifications locales ?',
        ),
        content: Text(
          file.isUntracked
              ? 'Le fichier « ${file.path} » sera définitivement supprimé du workspace.'
              : 'Toutes les modifications locales non commitées sur « ${file.path} » seront perdues.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Annuler'),
          ),
          FilledButton(
            key: const ValueKey('git-discard-confirm-btn'),
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(file.isUntracked ? 'Supprimer' : 'Rétablir'),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    await _runAction(
      label: 'Annulation sur ${file.path}…',
      reloadControllerWorkspace: true,
      action: () async {
        await _gitService.discardFileChanges(_workspaceDir, file);
        return 'Modifications annulées pour « ${file.path} ».';
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final colors = Theme.of(context).colorScheme;
    if (_loading) {
      return const Center(
        key: ValueKey('git-workspace-loading'),
        child: CircularProgressIndicator(),
      );
    }

    final status = _status;
    if (status == null) {
      return Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('Impossible de charger l’état Git du workspace.'),
            const SizedBox(height: 12),
            FilledButton.icon(
              onPressed: _refreshStatus,
              icon: const Icon(Icons.refresh_rounded),
              label: const Text('Réessayer'),
            ),
          ],
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxErrorHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight * 0.28).clamp(0.0, 220.0)
            : 220.0;
        final maxInfoHeight = constraints.hasBoundedHeight
            ? (constraints.maxHeight * 0.18).clamp(0.0, 140.0)
            : 140.0;
        return Column(
          key: const ValueKey('git-workspace-view'),
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (_busy || _refreshing)
              LinearProgressIndicator(
                minHeight: 3,
                color: colors.primary,
              ),
            if (_busy && _busyLabel != null)
              Material(
                key: const ValueKey('git-busy-banner'),
                color: colors.primaryContainer.withValues(alpha: 0.45),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 6,
                  ),
                  child: Row(
                    children: [
                      SizedBox(
                        width: 14,
                        height: 14,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: colors.primary,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          _busyLabel!,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.labelMedium
                              ?.copyWith(
                                color: colors.onSurface,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (_errorTitle != null)
              _buildErrorBanner(context, maxContentHeight: maxErrorHeight),
            if (_infoMessage != null)
              _buildInfoBanner(context, maxContentHeight: maxInfoHeight),
            Expanded(
              child: switch (status.stateKind) {
                GitRepoStateKind.gitNotInstalled => _buildGitNotInstalled(
                  context,
                  status,
                ),
                GitRepoStateKind.notInitialized => _buildInitOnboarding(
                  context,
                  status,
                ),
                GitRepoStateKind.nestedInParentRepo => _buildNestedWarning(
                  context,
                  status,
                ),
                GitRepoStateKind.ready => _buildReadyWorkspace(context, status),
              },
            ),
          ],
        );
      },
    );
  }

  Widget _buildErrorBanner(
    BuildContext context, {
    required double maxContentHeight,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('git-error-banner'),
      color: colors.errorContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.error_outline_rounded,
              color: colors.onErrorContainer,
              size: 20,
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxContentHeight),
                child: SingleChildScrollView(
                  key: const ValueKey('git-error-banner-scroll'),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _errorTitle!,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          color: colors.onErrorContainer,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      if (_errorDetails != null &&
                          _errorDetails!.isNotEmpty) ...[
                        const SizedBox(height: 4),
                        SelectableText(
                          _errorDetails!,
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            color: colors.onErrorContainer,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Fermer',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.close_rounded,
                size: 18,
                color: colors.onErrorContainer,
              ),
              onPressed: () => setState(() {
                _errorTitle = null;
                _errorDetails = null;
              }),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildInfoBanner(
    BuildContext context, {
    required double maxContentHeight,
  }) {
    final colors = Theme.of(context).colorScheme;
    return Material(
      key: const ValueKey('git-info-banner'),
      color: colors.secondaryContainer,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Icon(
                Icons.check_circle_outline_rounded,
                color: colors.onSecondaryContainer,
                size: 18,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: ConstrainedBox(
                constraints: BoxConstraints(maxHeight: maxContentHeight),
                child: SingleChildScrollView(
                  key: const ValueKey('git-info-banner-scroll'),
                  child: Text(
                    _infoMessage!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: colors.onSecondaryContainer,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                ),
              ),
            ),
            IconButton(
              tooltip: 'Fermer',
              visualDensity: VisualDensity.compact,
              icon: Icon(
                Icons.close_rounded,
                size: 16,
                color: colors.onSecondaryContainer,
              ),
              onPressed: () => setState(() => _infoMessage = null),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildGitNotInstalled(
    BuildContext context,
    GitWorkspaceStatus status,
  ) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      key: const ValueKey('git-not-installed-view'),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 520),
          child: Card(
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.warning_amber_rounded,
                        color: colors.error,
                        size: 28,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(
                          'Git CLI introuvable sur ce poste',
                          style: Theme.of(context).textTheme.titleMedium
                              ?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Installez Git (https://git-scm.com) et vérifiez que la commande `git` est disponible dans le PATH système, puis actualisez.',
                    style: Theme.of(context).textTheme.bodyMedium,
                  ),
                  if (status.errorMessage != null &&
                      status.errorMessage!.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    SelectableText(
                      status.errorMessage!,
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 12,
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  FilledButton.icon(
                    onPressed: _busy ? null : _refreshStatus,
                    icon: const Icon(Icons.refresh_rounded),
                    label: const Text('Vérifier à nouveau'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildNestedWarning(BuildContext context, GitWorkspaceStatus status) {
    final colors = Theme.of(context).colorScheme;
    return SingleChildScrollView(
      key: const ValueKey('git-nested-warning-view'),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Card(
                color: colors.tertiaryContainer,
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(
                        Icons.account_tree_outlined,
                        color: colors.onTertiaryContainer,
                        size: 28,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              'Workspace imbriqué dans un dépôt Git parent',
                              style: Theme.of(context).textTheme.titleMedium
                                  ?.copyWith(
                                    color: colors.onTertiaryContainer,
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Le dossier actif (${status.workspacePath}) se trouve dans un sous-dossier du dépôt Git parent :',
                              style: Theme.of(context).textTheme.bodyMedium
                                  ?.copyWith(color: colors.onTertiaryContainer),
                            ),
                            const SizedBox(height: 6),
                            SelectableText(
                              status.repoTopLevelPath ?? '',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12,
                                color: colors.onTertiaryContainer,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Text(
                              'Par sécurité, SuperSpecForge ne commite ni ne pousse jamais dans un dépôt parent par erreur. '
                              'Vous pouvez soit changer de dossier workspace, soit initialiser un dépôt Git dédié directement dans ce dossier.',
                              style: Theme.of(context).textTheme.bodySmall
                                  ?.copyWith(color: colors.onTertiaryContainer),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 16),
              _buildInitCard(
                context,
                status,
                title: 'Initialiser un dépôt Git dédié dans ce workspace',
                buttonKey: const ValueKey('git-init-nested-btn'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildInitOnboarding(BuildContext context, GitWorkspaceStatus status) {
    return SingleChildScrollView(
      key: const ValueKey('git-init-onboarding-view'),
      padding: const EdgeInsets.all(24),
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 640),
          child: _buildInitCard(
            context,
            status,
            title: 'Versionner et déployer ce workspace avec Git',
            buttonKey: const ValueKey('git-init-btn'),
          ),
        ),
      ),
    );
  }

  Widget _buildInitCard(
    BuildContext context,
    GitWorkspaceStatus status, {
    required String title,
    required Key buttonKey,
  }) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colors.primaryContainer,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Icon(
                    Icons.commit_rounded,
                    color: colors.onPrimaryContainer,
                    size: 24,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        status.workspacePath,
                        style: theme.textTheme.bodySmall?.copyWith(
                          fontFamily: 'monospace',
                          color: colors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Text(
              'SuperSpecForge stocke vos projets, domaines applicatifs, glossaire et ADR sous forme de fichiers JSON/Markdown déterministes prêts pour Git.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colors.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            TextField(
              key: const ValueKey('git-init-branch-field'),
              controller: _initBranchController,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'Branche initiale',
                hintText: 'main',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 14),
            TextField(
              key: const ValueKey('git-init-remote-field'),
              controller: _initRemoteController,
              enabled: !_busy,
              decoration: const InputDecoration(
                labelText: 'URL du dépôt distant origin (optionnel)',
                hintText: 'https://github.com/org/mon-workspace.git',
                helperText: 'Vous pourrez aussi la configurer plus tard.',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            CheckboxListTile(
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: Text(
                status.hasGitignore
                    ? 'Fichier .gitignore déjà présent (conservé)'
                    : 'Générer le .gitignore recommandé (.local/, exports/, *.tmp.*)',
              ),
              value: _initEnsureGitignore,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _initEnsureGitignore = v ?? true),
            ),
            CheckboxListTile(
              key: const ValueKey('git-init-commit-checkbox'),
              contentPadding: EdgeInsets.zero,
              controlAffinity: ListTileControlAffinity.leading,
              title: const Text('Créer immédiatement le commit initial'),
              value: _initCreateFirstCommit,
              onChanged: _busy
                  ? null
                  : (v) => setState(() => _initCreateFirstCommit = v ?? true),
            ),
            if (_initCreateFirstCommit) ...[
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('git-init-commit-message-field'),
                controller: _initCommitMessageController,
                enabled: !_busy,
                decoration: const InputDecoration(
                  labelText: 'Message du commit initial',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: [
                if (status.gitVersion != null)
                  Expanded(
                    child: Text(
                      status.gitVersion!,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ),
                FilledButton.icon(
                  key: buttonKey,
                  onPressed: _busy ? null : _handleInitRepository,
                  icon: const Icon(Icons.play_arrow_rounded),
                  label: const Text('Initialiser le dépôt Git'),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildReadyWorkspace(
    BuildContext context,
    GitWorkspaceStatus status,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      key: const ValueKey('git-ready-workspace'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _buildToolbar(context, status),
        const Divider(height: 1),
        if (status.hasConflicts)
          Material(
            key: const ValueKey('git-conflict-banner'),
            color: colors.errorContainer,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Icon(
                    Icons.merge_type_rounded,
                    color: colors.onErrorContainer,
                    size: 18,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Des conflits de fusion sont présents. Résolvez les fichiers marqués « U » puis indexez-les avant de commiter.',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: colors.onErrorContainer,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        if (!status.hasGitignore)
          Material(
            color: colors.surfaceContainerHighest,
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
              child: Row(
                children: [
                  const Icon(Icons.info_outline_rounded, size: 16),
                  const SizedBox(width: 8),
                  const Expanded(
                    child: Text(
                      'Aucun fichier .gitignore détecté à la racine du workspace.',
                      style: TextStyle(fontSize: 12),
                    ),
                  ),
                  TextButton(
                    key: const ValueKey('git-create-gitignore-btn'),
                    onPressed: _busy ? null : _handleEnsureGitignore,
                    child: const Text('Créer .gitignore'),
                  ),
                ],
              ),
            ),
          ),
        Expanded(
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 860;
              if (isWide) {
                return Row(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    SizedBox(
                      width: 410,
                      child: _buildChangesAndCommitPane(context, status),
                    ),
                    const VerticalDivider(width: 1, thickness: 1),
                    Expanded(child: _buildRightDetailPane(context, status)),
                  ],
                );
              }
              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Expanded(
                    flex: 5,
                    child: _buildChangesAndCommitPane(context, status),
                  ),
                  const Divider(height: 1),
                  Expanded(
                    flex: 6,
                    child: _buildRightDetailPane(context, status),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildToolbar(BuildContext context, GitWorkspaceStatus status) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final remote = status.originRemote;
    final canSync = !_busy && remote != null && !status.isDetachedHead;

    return Container(
      color: SpecForgeGlass.fill(colors),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Wrap(
        spacing: 8,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          // Sélecteur de branche
          PopupMenuButton<String>(
            key: const ValueKey('git-branch-menu-btn'),
            enabled: !_busy,
            tooltip: 'Changer ou créer une branche locale',
            onSelected: (value) {
              if (value == '__new_branch__') {
                unawaited(_handleCreateBranch());
              } else if (value != status.currentBranch) {
                unawaited(_handleCheckoutBranch(value));
              }
            },
            itemBuilder: (ctx) => <PopupMenuEntry<String>>[
              for (final b in status.branches)
                PopupMenuItem<String>(
                  value: b.name,
                  child: Row(
                    children: [
                      Icon(
                        b.isCurrent
                            ? Icons.check_rounded
                            : Icons.fork_right_rounded,
                        size: 16,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          b.name,
                          style: TextStyle(
                            fontWeight: b.isCurrent
                                ? FontWeight.w600
                                : FontWeight.normal,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              if (status.branches.isNotEmpty) const PopupMenuDivider(),
              const PopupMenuItem<String>(
                value: '__new_branch__',
                child: Row(
                  children: [
                    Icon(Icons.add_rounded, size: 16),
                    SizedBox(width: 8),
                    Text('Nouvelle branche…'),
                  ],
                ),
              ),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: colors.secondaryContainer,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    Icons.fork_right_rounded,
                    size: 16,
                    color: colors.onSecondaryContainer,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    status.currentBranch.isEmpty
                        ? '(sans branche)'
                        : status.currentBranch,
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colors.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 4),
                  Icon(
                    Icons.arrow_drop_down_rounded,
                    size: 18,
                    color: colors.onSecondaryContainer,
                  ),
                ],
              ),
            ),
          ),

          // Badges ahead / behind
          if (status.aheadCount > 0 || status.behindCount > 0)
            Container(
              key: const ValueKey('git-ahead-behind-badge'),
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
              decoration: BoxDecoration(
                color: colors.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '${status.aheadCount > 0 ? '↑${status.aheadCount} ' : ''}'
                '${status.behindCount > 0 ? '↓${status.behindCount}' : ''}'
                    .trim(),
                style: theme.textTheme.labelMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),

          // Remote
          ActionChip(
            key: const ValueKey('git-remote-chip'),
            avatar: Icon(
              remote != null ? Icons.cloud_done_outlined : Icons.cloud_off_outlined,
              size: 16,
            ),
            label: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 260),
              child: Text(
                remote != null
                    ? '${remote.name}: ${remote.pushUrl}'
                    : 'Connecter un dépôt distant',
                overflow: TextOverflow.ellipsis,
              ),
            ),
            onPressed: _busy ? null : _handleConfigureRemote,
          ),

          // Identité Git
          ActionChip(
            key: const ValueKey('git-identity-chip'),
            avatar: Icon(
              status.identity.isComplete
                  ? Icons.person_outline_rounded
                  : Icons.warning_amber_rounded,
              size: 16,
              color: status.identity.isComplete ? null : colors.error,
            ),
            label: Text(
              status.identity.isComplete
                  ? status.identity.name
                  : 'Configurer identité Git',
            ),
            onPressed: _busy ? null : _handleConfigureIdentity,
          ),

          // Actions réseau
          OutlinedButton.icon(
            key: const ValueKey('git-fetch-btn'),
            onPressed: canSync ? _handleFetch : null,
            icon: const Icon(Icons.sync_rounded, size: 16),
            label: const Text('Fetch'),
          ),
          OutlinedButton.icon(
            key: const ValueKey('git-pull-btn'),
            onPressed: (canSync && !_workspaceLocked) ? _handlePull : null,
            icon: const Icon(Icons.download_rounded, size: 16),
            label: Text(
              status.behindCount > 0 ? 'Pull (${status.behindCount})' : 'Pull',
            ),
          ),
          FilledButton.tonalIcon(
            key: const ValueKey('git-push-btn'),
            onPressed: (canSync && status.hasCommits) ? _handlePush : null,
            icon: const Icon(Icons.upload_rounded, size: 16),
            label: Text(
              status.aheadCount > 0 ? 'Push (${status.aheadCount})' : 'Push',
            ),
          ),
          IconButton(
            key: const ValueKey('git-refresh-btn'),
            tooltip: 'Actualiser l’état Git',
            onPressed: (_busy || _refreshing) ? null : _refreshStatus,
            icon: const Icon(Icons.refresh_rounded, size: 20),
          ),
        ],
      ),
    );
  }

  Widget _buildChangesAndCommitPane(
    BuildContext context,
    GitWorkspaceStatus status,
  ) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final remote = status.originRemote;
    final hasChanges = status.hasChanges;
    final commitBtnLabel = status.stagedCount > 0
        ? 'Commiter (${status.stagedCount})'
        : 'Tout commiter (${status.changes.length})';

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Carte de rédaction du commit
        Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Text(
                    'Commit',
                    style: theme.textTheme.titleSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const Spacer(),
                  TextButton.icon(
                    key: const ValueKey('git-suggest-commit-btn'),
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: (_busy || _suggestingCommit || !hasChanges)
                        ? null
                        : _handleSuggestCommitMessage,
                    icon: _suggestingCommit
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.auto_awesome_rounded, size: 16),
                    label: const Text('Suggérer IA'),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              TextField(
                key: const ValueKey('git-commit-message-field'),
                controller: _commitMessageController,
                enabled: !_busy,
                minLines: 2,
                maxLines: 5,
                decoration: const InputDecoration(
                  hintText: 'feat(specs): décrire les changements…',
                  border: OutlineInputBorder(),
                  isDense: true,
                ),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  FilledButton.icon(
                    key: const ValueKey('git-commit-btn'),
                    onPressed: (_busy || !hasChanges || status.hasConflicts)
                        ? null
                        : () => _handleCommit(),
                    icon: _busy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.check_rounded, size: 16),
                    label: Text(commitBtnLabel),
                  ),
                  if (remote != null)
                    FilledButton.tonalIcon(
                      key: const ValueKey('git-commit-push-btn'),
                      onPressed:
                          (_busy ||
                              !hasChanges ||
                              status.hasConflicts ||
                              status.isDetachedHead)
                          ? null
                          : () => _handleCommit(pushAfter: true),
                      icon: const Icon(Icons.publish_rounded, size: 16),
                      label: const Text('Commit & Push'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // En-tête des fichiers modifiés
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 4,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                'Modifications (${status.changes.length})',
                style: theme.textTheme.labelLarge?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (status.unstagedCount > 0)
                    TextButton(
                      key: const ValueKey('git-stage-all-btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _runAction(
                              label: 'Indexation…',
                              action: () async {
                                await _gitService.stageAll(_workspaceDir);
                                return 'Toutes les modifications ont été indexées.';
                              },
                            ),
                      child: const Text('Tout indexer'),
                    ),
                  if (status.stagedCount > 0)
                    TextButton(
                      key: const ValueKey('git-unstage-all-btn'),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                      ),
                      onPressed: _busy
                          ? null
                          : () => _runAction(
                              label: 'Désindexation…',
                              action: () async {
                                await _gitService.unstageAll(_workspaceDir);
                                return 'Tous les fichiers ont été retirés de l’index.';
                              },
                            ),
                      child: const Text('Désindexer'),
                    ),
                ],
              ),
            ],
          ),
        ),
        const Divider(height: 1),
        // Liste des fichiers modifiés
        Expanded(
          child: status.changes.isEmpty
              ? Center(
                  key: const ValueKey('git-clean-working-tree'),
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.verified_outlined,
                          size: 36,
                          color: colors.primary,
                        ),
                        const SizedBox(height: 10),
                        Text(
                          'Arbre de travail propre',
                          style: theme.textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Aucune modification en attente de commit.',
                          textAlign: TextAlign.center,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                )
              : ListView.builder(
                  key: const ValueKey('git-changes-list'),
                  controller: _changesScrollController,
                  itemExtent: _changeItemExtent,
                  itemCount: status.changes.length,
                  itemBuilder: (context, index) {
                    final file = status.changes[index];
                    final selected = file.path == _selectedFilePath;
                    final badgeColor = _badgeColorFor(file, colors);
                    final subtitleText = file.isStaged && file.hasUnstagedChanges
                        ? '${file.label} · indexé + modifié'
                        : file.isStaged
                        ? '${file.label} · indexé'
                        : file.label;
                    return Material(
                      key: ValueKey('git-change-item-${file.path}'),
                      color: selected
                          ? colors.secondaryContainer.withValues(alpha: 0.45)
                          : Colors.transparent,
                      child: InkWell(
                        onTap: () {
                          setState(() => _detailTab = _GitDetailTab.diff);
                          unawaited(_loadDiffFor(file));
                        },
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            border: Border(
                              bottom: BorderSide(
                                color: SpecForgeGlass.border(colors),
                              ),
                            ),
                          ),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 6,
                            ),
                            child: Row(
                              children: [
                                Container(
                                  width: 26,
                                  height: 24,
                                  alignment: Alignment.center,
                                  decoration: BoxDecoration(
                                    color: badgeColor.withValues(alpha: 0.16),
                                    borderRadius: BorderRadius.circular(6),
                                    border: Border.all(
                                      color: badgeColor.withValues(alpha: 0.5),
                                    ),
                                  ),
                                  child: Text(
                                    file.shortCode,
                                    style: TextStyle(
                                      fontFamily: 'monospace',
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: badgeColor,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        file.path,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              fontFamily: 'monospace',
                                              fontWeight: file.isStaged
                                                  ? FontWeight.w600
                                                  : FontWeight.normal,
                                            ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        subtitleText,
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: theme.textTheme.labelSmall
                                            ?.copyWith(
                                              color: colors.onSurfaceVariant,
                                            ),
                                      ),
                                    ],
                                  ),
                                ),
                                const SizedBox(width: 4),
                                if (file.isStaged && !file.hasUnstagedChanges)
                                  IconButton(
                                    key: ValueKey('git-unstage-${file.path}'),
                                    tooltip: 'Retirer de l’index',
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 18,
                                    icon: const Icon(
                                      Icons.remove_circle_outline,
                                    ),
                                    onPressed: _busy
                                        ? null
                                        : () => _runAction(
                                            label: 'Désindexation…',
                                            action: () async {
                                              await _gitService.unstageFile(
                                                _workspaceDir,
                                                file.path,
                                              );
                                              return null;
                                            },
                                          ),
                                  )
                                else
                                  IconButton(
                                    key: ValueKey('git-stage-${file.path}'),
                                    tooltip: 'Indexer (stage)',
                                    visualDensity: VisualDensity.compact,
                                    iconSize: 18,
                                    icon: const Icon(Icons.add_circle_outline),
                                    onPressed: _busy
                                        ? null
                                        : () => _runAction(
                                            label: 'Indexation…',
                                            action: () async {
                                              await _gitService.stageFile(
                                                _workspaceDir,
                                                file.path,
                                              );
                                              return null;
                                            },
                                          ),
                                  ),
                                IconButton(
                                  key: ValueKey('git-discard-${file.path}'),
                                  tooltip: file.isUntracked
                                      ? 'Supprimer le fichier non suivi'
                                      : 'Annuler les modifications',
                                  visualDensity: VisualDensity.compact,
                                  iconSize: 18,
                                  icon: Icon(
                                    Icons.undo_rounded,
                                    color: colors.error,
                                  ),
                                  onPressed: (_busy || _workspaceLocked)
                                      ? null
                                      : () => _handleDiscardFile(file),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _buildRightDetailPane(
    BuildContext context,
    GitWorkspaceStatus status,
  ) {
    final colors = Theme.of(context).colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: SpecForgeGlass.fill(colors),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Wrap(
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              SegmentedButton<_GitDetailTab>(
                key: const ValueKey('git-detail-tab-selector'),
                style: const ButtonStyle(
                  visualDensity: VisualDensity.compact,
                ),
                segments: <ButtonSegment<_GitDetailTab>>[
                  const ButtonSegment<_GitDetailTab>(
                    value: _GitDetailTab.diff,
                    icon: Icon(Icons.difference_outlined, size: 16),
                    label: Text('Diff'),
                  ),
                  ButtonSegment<_GitDetailTab>(
                    value: _GitDetailTab.history,
                    icon: const Icon(Icons.history_rounded, size: 16),
                    label: Text('Historique (${status.recentCommits.length})'),
                  ),
                  ButtonSegment<_GitDetailTab>(
                    value: _GitDetailTab.branches,
                    icon: const Icon(Icons.fork_right_rounded, size: 16),
                    label: Text('Branches (${status.branches.length})'),
                  ),
                ],
                selected: <_GitDetailTab>{_detailTab},
                onSelectionChanged: (selection) =>
                    setState(() => _detailTab = selection.first),
              ),
              if (_detailTab == _GitDetailTab.branches)
                FilledButton.tonalIcon(
                  key: const ValueKey('git-new-branch-btn'),
                  onPressed: _busy ? null : _handleCreateBranch,
                  icon: const Icon(Icons.add_rounded, size: 16),
                  label: const Text('Nouvelle branche'),
                ),
            ],
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: switch (_detailTab) {
            _GitDetailTab.diff => _buildDiffTab(context),
            _GitDetailTab.history => _buildHistoryTab(context, status),
            _GitDetailTab.branches => _buildBranchesTab(context, status),
          },
        ),
      ],
    );
  }

  Widget _buildDiffTab(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (_selectedFilePath == null) {
      return Center(
        key: const ValueKey('git-diff-empty'),
        child: Text(
          'Sélectionnez un fichier modifié pour visualiser son diff.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    if (_loadingDiff) {
      return const Center(child: CircularProgressIndicator());
    }
    final lines = _selectedDiffLines;
    return Column(
      key: const ValueKey('git-diff-viewer'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          color: colors.surfaceContainerHighest.withValues(alpha: 0.5),
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
          child: Text(
            _selectedFilePath!,
            style: theme.textTheme.labelMedium?.copyWith(
              fontFamily: 'monospace',
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const Divider(height: 1),
        Expanded(
          child: SelectionArea(
            child: ListView.builder(
              padding: const EdgeInsets.all(12),
              itemCount: lines.length,
              itemBuilder: (context, index) {
                final line = lines[index];
                Color? bg;
                Color fg = colors.onSurface;
                if (line.startsWith('+') && !line.startsWith('+++')) {
                  bg = Colors.green.withValues(alpha: 0.14);
                  fg = theme.brightness == Brightness.dark
                      ? Colors.green.shade200
                      : Colors.green.shade900;
                } else if (line.startsWith('-') && !line.startsWith('---')) {
                  bg = colors.error.withValues(alpha: 0.14);
                  fg = colors.error;
                } else if (line.startsWith('@@')) {
                  bg = colors.primaryContainer.withValues(alpha: 0.45);
                  fg = colors.primary;
                }
                return Container(
                  color: bg,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 1,
                  ),
                  child: Text(
                    line,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      color: fg,
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildHistoryTab(BuildContext context, GitWorkspaceStatus status) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (status.recentCommits.isEmpty) {
      return Center(
        key: const ValueKey('git-history-empty'),
        child: Text(
          'Aucun commit dans ce dépôt pour l’instant.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.separated(
      key: const ValueKey('git-history-list'),
      padding: const EdgeInsets.all(12),
      itemCount: status.recentCommits.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final commit = status.recentCommits[index];
        final dateStr = commit.committedAt != null
            ? _formatCommitDate(commit.committedAt!)
            : '';
        return ListTile(
          dense: true,
          leading: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            decoration: BoxDecoration(
              color: colors.secondaryContainer,
              borderRadius: BorderRadius.circular(6),
            ),
            child: Text(
              commit.shortHash,
              style: TextStyle(
                fontFamily: 'monospace',
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: colors.onSecondaryContainer,
              ),
            ),
          ),
          title: Text(
            commit.subject,
            style: theme.textTheme.bodyMedium?.copyWith(
              fontWeight: FontWeight.w500,
            ),
          ),
          subtitle: Text(
            dateStr.isEmpty
                ? commit.authorName
                : '${commit.authorName} · $dateStr',
            style: theme.textTheme.labelSmall?.copyWith(
              color: colors.onSurfaceVariant,
            ),
          ),
        );
      },
    );
  }

  Widget _buildBranchesTab(BuildContext context, GitWorkspaceStatus status) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    if (status.branches.isEmpty) {
      return Center(
        key: const ValueKey('git-branches-empty'),
        child: Text(
          'Aucune branche locale créée (créez un premier commit pour initialiser la branche).',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: colors.onSurfaceVariant,
          ),
        ),
      );
    }
    return ListView.separated(
      key: const ValueKey('git-branches-list'),
      padding: const EdgeInsets.all(12),
      itemCount: status.branches.length,
      separatorBuilder: (_, _) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final branch = status.branches[index];
        return ListTile(
          key: ValueKey('git-branch-item-${branch.name}'),
          leading: Icon(
            branch.isCurrent ? Icons.check_circle_rounded : Icons.fork_right_rounded,
            color: branch.isCurrent ? colors.primary : colors.onSurfaceVariant,
          ),
          title: Row(
            children: [
              Flexible(
                child: Text(
                  branch.name,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    fontWeight: branch.isCurrent
                        ? FontWeight.w700
                        : FontWeight.w500,
                  ),
                ),
              ),
              if (branch.upstream != null) ...[
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: colors.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    branch.upstream!,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontFamily: 'monospace',
                    ),
                  ),
                ),
              ],
            ],
          ),
          subtitle: branch.lastCommitSubject.isNotEmpty
              ? Text(
                  branch.lastCommitSubject,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                )
              : null,
          trailing: branch.isCurrent
              ? Chip(
                  label: const Text('Active'),
                  visualDensity: VisualDensity.compact,
                )
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton(
                      key: ValueKey('git-checkout-${branch.name}'),
                      onPressed: (_busy || _workspaceLocked)
                          ? null
                          : () => _handleCheckoutBranch(branch.name),
                      child: const Text('Activer'),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      key: ValueKey('git-delete-branch-${branch.name}'),
                      tooltip: 'Supprimer la branche',
                      icon: Icon(Icons.delete_outline, color: colors.error),
                      onPressed: _busy
                          ? null
                          : () => _handleDeleteBranch(branch.name),
                    ),
                  ],
                ),
        );
      },
    );
  }

  static Color _badgeColorFor(GitFileStatus file, ColorScheme colors) {
    return switch (file.kind) {
      GitFileChangeKind.untracked => SpecForgeGlass.tone(Colors.teal, colors),
      GitFileChangeKind.added => SpecForgeGlass.tone(Colors.green, colors),
      GitFileChangeKind.modified => colors.primary,
      GitFileChangeKind.deleted => colors.error,
      GitFileChangeKind.renamed => SpecForgeGlass.tone(Colors.deepPurple, colors),
      GitFileChangeKind.copied => SpecForgeGlass.tone(Colors.indigo, colors),
      GitFileChangeKind.conflicted => colors.error,
      GitFileChangeKind.other => colors.secondary,
    };
  }

  static String _formatCommitDate(DateTime utc) {
    final local = utc.toLocal();
    String two(int n) => n.toString().padLeft(2, '0');
    return '${local.year}-${two(local.month)}-${two(local.day)} '
        '${two(local.hour)}:${two(local.minute)}';
  }
}

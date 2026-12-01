/// Boîte de dialogue légère, contenu réutilisable et contrôleur persistant
/// des paramètres de thème d'application ([AppThemeSettings],
/// [AppThemeSettingsController], [ThemeSettingsContent], [ThemeSettingsDialog]).
///
/// Permet de choisir le mode d'affichage (`Clair`, `Sombre`, `Système` par
/// défaut) et la couleur principale (`seedColor`) via l'éditeur de couleur
/// partagé [EditorColorTile], avec persistance optionnelle dans
/// `SharedPreferences`.
library;

import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../models/json_syntax.dart';
import '../editing/styles/editor_color_tile.dart';

/// Paramètres immuables du thème d'une application (mode et couleur seed).
@immutable
class AppThemeSettings {
  /// Crée une configuration de thème immuable.
  const AppThemeSettings({
    this.themeMode = ThemeMode.system,
    required this.seedColor,
  });

  /// Mode d'affichage actif (`ThemeMode.system` par défaut).
  final ThemeMode themeMode;

  /// Couleur principale servant de graine à `ColorScheme.fromSeed`.
  final Color seedColor;

  /// Vérifie les invariants du modèle.
  void validate() {
    if (seedColor.a < 1.0) {
      throw const FormatException(
        'La couleur seed du thème doit être opaque (alpha = 1.0).',
      );
    }
  }

  /// Retourne une copie modifiée en garantissant une couleur seed opaque.
  AppThemeSettings copyWith({
    ThemeMode? themeMode,
    Color? seedColor,
  }) => AppThemeSettings(
    themeMode: themeMode ?? this.themeMode,
    seedColor: seedColor == null ? this.seedColor : _opaqueColor(seedColor),
  );

  /// Sérialise les paramètres au format JSON complet.
  Map<String, Object?> toJson() => <String, Object?>{
    'themeMode': themeMode.name,
    'seedColor': JsonColor.toHex(_opaqueColor(seedColor)),
  };

  /// Sérialise les paramètres au format JSON compact.
  Map<String, Object?> toCompactJson() => toJson();

  /// Désérialise depuis JSON en utilisant [defaultSeedColor] et
  /// [defaultThemeMode] en repli si un champ est absent.
  factory AppThemeSettings.fromJson(
    Object? raw, {
    required Color defaultSeedColor,
    ThemeMode defaultThemeMode = ThemeMode.system,
  }) {
    if (raw is! Map) {
      throw const FormatException(
        'AppThemeSettings doit être représenté par un objet JSON.',
      );
    }
    final rawMode = raw['themeMode'];
    final mode = rawMode == null
        ? defaultThemeMode
        : _parseThemeMode(rawMode.toString()) ??
              (throw FormatException('ThemeMode inconnu : $rawMode'));
    final rawColor = raw['seedColor'];
    final color = rawColor == null
        ? _opaqueColor(defaultSeedColor)
        : _opaqueColor(JsonColor.parse(rawColor));
    return AppThemeSettings(themeMode: mode, seedColor: color);
  }

  static Color _opaqueColor(Color color) => color.withValues(alpha: 1.0);

  static ThemeMode? _parseThemeMode(String? raw) {
    if (raw == null) return null;
    for (final mode in ThemeMode.values) {
      if (mode.name == raw) return mode;
    }
    return null;
  }

  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      other is AppThemeSettings &&
          other.themeMode == themeMode &&
          other.seedColor.toARGB32() == seedColor.toARGB32();

  @override
  int get hashCode => Object.hash(themeMode, seedColor.toARGB32());
}

/// Contrôleur réactif des paramètres de thème avec persistance optionnelle via
/// `SharedPreferences`.
class AppThemeSettingsController extends ValueNotifier<AppThemeSettings> {
  /// Crée le contrôleur avec ses valeurs par défaut et son préfixe de stockage.
  AppThemeSettingsController({
    required Color defaultSeedColor,
    this.defaultThemeMode = ThemeMode.system,
    ThemeMode? initialThemeMode,
    Color? initialSeedColor,
    this.storageKeyPrefix,
    this.persist = true,
  }) : defaultSeedColor = AppThemeSettings._opaqueColor(defaultSeedColor),
       _hasExplicitThemeMode = initialThemeMode != null,
       _hasExplicitSeedColor = initialSeedColor != null,
       super(
         AppThemeSettings(
           themeMode: initialThemeMode ?? defaultThemeMode,
           seedColor: AppThemeSettings._opaqueColor(
             initialSeedColor ?? defaultSeedColor,
           ),
         ),
       );

  /// Mode de thème par défaut (`ThemeMode.system`).
  final ThemeMode defaultThemeMode;

  /// Couleur seed par défaut de l'application.
  final Color defaultSeedColor;

  /// Préfixe des clés `SharedPreferences` (ex. `super_spec_forge.theme`).
  final String? storageKeyPrefix;

  /// Active la lecture et l'écriture dans `SharedPreferences`.
  final bool persist;

  final bool _hasExplicitThemeMode;
  final bool _hasExplicitSeedColor;
  bool _dirty = false;
  bool _disposed = false;
  bool _isSaving = false;
  AppThemeSettings? _pendingSave;

  /// Paramètres par défaut (mode système + couleur seed par défaut).
  AppThemeSettings get defaults => AppThemeSettings(
    themeMode: defaultThemeMode,
    seedColor: defaultSeedColor,
  );

  /// Indique si les réglages courants diffèrent des valeurs par défaut.
  bool get isDefault => value == defaults;

  String get _themeModeKey => '${storageKeyPrefix!}.themeMode';
  String get _seedColorKey => '${storageKeyPrefix!}.seedColor';

  /// Charge de façon sûre les préférences persistées si aucune modification
  /// utilisateur n'a déjà eu lieu.
  Future<void> load() async {
    if (!persist || storageKeyPrefix == null || storageKeyPrefix!.isEmpty) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      if (_disposed || _dirty) return;
      final storedMode = _hasExplicitThemeMode
          ? null
          : AppThemeSettings._parseThemeMode(prefs.getString(_themeModeKey));
      final storedColorValue = _hasExplicitSeedColor
          ? null
          : prefs.getInt(_seedColorKey);
      if (storedMode == null && storedColorValue == null) return;
      value = value.copyWith(
        themeMode: storedMode,
        seedColor: storedColorValue == null ? null : Color(storedColorValue),
      );
    } catch (_) {
      // Environnements de test ou stockage indisponible : on conserve les défauts.
    }
  }

  /// Met à jour les paramètres et déclenche la sauvegarde asynchrone.
  void update(AppThemeSettings next) {
    final normalized = AppThemeSettings(
      themeMode: next.themeMode,
      seedColor: AppThemeSettings._opaqueColor(next.seedColor),
    );
    _dirty = true;
    if (value == normalized) return;
    value = normalized;
    _scheduleSave(normalized);
  }

  /// Met à jour uniquement le [ThemeMode].
  void setThemeMode(ThemeMode mode) => update(value.copyWith(themeMode: mode));

  /// Met à jour uniquement la couleur seed.
  void setSeedColor(Color color) => update(value.copyWith(seedColor: color));

  /// Restaure le mode par défaut (`ThemeMode.system`) et la couleur seed par défaut.
  void reset() => update(defaults);

  void _scheduleSave(AppThemeSettings settings) {
    if (!persist || storageKeyPrefix == null || storageKeyPrefix!.isEmpty) {
      return;
    }
    _pendingSave = settings;
    if (_isSaving) return;
    _isSaving = true;
    unawaited(_drainSaveQueue());
  }

  Future<void> _drainSaveQueue() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      while (_pendingSave != null) {
        final next = _pendingSave!;
        _pendingSave = null;
        await prefs.setString(_themeModeKey, next.themeMode.name);
        await prefs.setInt(_seedColorKey, next.seedColor.toARGB32());
      }
    } catch (_) {
      _pendingSave = null;
    } finally {
      _isSaving = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}

/// Contenu réutilisable des paramètres de style : sélecteur de thème
/// (`Clair`, `Sombre`, `Système`), éditeur de couleur seed via [EditorColorTile]
/// et bande d'aperçu de la palette.
class ThemeSettingsContent extends StatelessWidget {
  /// Crée le panneau réutilisable des paramètres de thème.
  const ThemeSettingsContent({
    required this.settingsListenable,
    required this.defaultSeedColor,
    required this.onChanged,
    super.key,
  });

  /// Source réactive des paramètres courants.
  final ValueListenable<AppThemeSettings> settingsListenable;

  /// Couleur seed par défaut pour la détection et la remise à zéro locale.
  final Color defaultSeedColor;

  /// Callback appelé immédiatement à chaque modification.
  final ValueChanged<AppThemeSettings> onChanged;

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeSettings>(
      valueListenable: settingsListenable,
      builder: (context, settings, _) {
        final theme = Theme.of(context);
        final scheme = theme.colorScheme;
        final opaqueDefaultSeed = AppThemeSettings._opaqueColor(
          defaultSeedColor,
        );
        final isSeedCustom =
            settings.seedColor.toARGB32() != opaqueDefaultSeed.toARGB32();

        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text('Thème', style: theme.textTheme.labelLarge),
            const SizedBox(height: 8),
            SegmentedButton<ThemeMode>(
              key: const ValueKey('theme-settings-mode-selector'),
              showSelectedIcon: false,
              segments: const [
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.light,
                  icon: Icon(Icons.light_mode_outlined, size: 18),
                  label: Text('Clair'),
                  tooltip: 'Mode clair',
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.dark,
                  icon: Icon(Icons.dark_mode_outlined, size: 18),
                  label: Text('Sombre'),
                  tooltip: 'Mode sombre',
                ),
                ButtonSegment<ThemeMode>(
                  value: ThemeMode.system,
                  icon: Icon(Icons.brightness_auto_outlined, size: 18),
                  label: Text('Système'),
                  tooltip: 'Suivre le thème du système',
                ),
              ],
              selected: <ThemeMode>{settings.themeMode},
              onSelectionChanged: (selection) {
                if (selection.isEmpty) return;
                onChanged(settings.copyWith(themeMode: selection.single));
              },
            ),
            const SizedBox(height: 16),
            EditorColorTile(
              tileKey: const ValueKey('theme-settings-seed-color-tile'),
              label: 'Couleur principale (seed)',
              color: settings.seedColor,
              allowThemeRoles: false,
              enableOpacity: false,
              initiallyExpanded: true,
              onClear: isSeedCustom
                  ? () => onChanged(
                      settings.copyWith(seedColor: opaqueDefaultSeed),
                    )
                  : null,
              onChanged: (color) =>
                  onChanged(settings.copyWith(seedColor: color)),
            ),
            const SizedBox(height: 12),
            _ColorSchemePreviewStrip(scheme: scheme),
          ],
        );
      },
    );
  }
}

/// Boîte de dialogue de paramètres permettant de choisir le mode de thème
/// (`Clair`, `Sombre`, `Système`) et la couleur seed via [EditorColorTile].
class ThemeSettingsDialog extends StatelessWidget {
  /// Crée la boîte de dialogue de paramètres de thème.
  const ThemeSettingsDialog({
    required this.settingsListenable,
    required this.defaultSeedColor,
    required this.onChanged,
    this.defaultThemeMode = ThemeMode.system,
    this.title = 'Paramètres',
    super.key,
  });

  /// Source réactive des paramètres courants.
  final ValueListenable<AppThemeSettings> settingsListenable;

  /// Couleur seed par défaut pour la réinitialisation.
  final Color defaultSeedColor;

  /// Mode par défaut pour la réinitialisation (`ThemeMode.system`).
  final ThemeMode defaultThemeMode;

  /// Callback appelé immédiatement à chaque modification.
  final ValueChanged<AppThemeSettings> onChanged;

  /// Titre de la boîte de dialogue.
  final String title;

  /// Ouvre la boîte de dialogue de paramètres de thème.
  static Future<void> show(
    BuildContext context, {
    required ValueListenable<AppThemeSettings> settingsListenable,
    required Color defaultSeedColor,
    required ValueChanged<AppThemeSettings> onChanged,
    ThemeMode defaultThemeMode = ThemeMode.system,
    String title = 'Paramètres',
  }) => showDialog<void>(
    context: context,
    builder: (_) => ThemeSettingsDialog(
      settingsListenable: settingsListenable,
      defaultSeedColor: defaultSeedColor,
      defaultThemeMode: defaultThemeMode,
      onChanged: onChanged,
      title: title,
    ),
  );

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<AppThemeSettings>(
      valueListenable: settingsListenable,
      builder: (context, settings, _) {
        final scheme = Theme.of(context).colorScheme;
        final opaqueDefaultSeed = AppThemeSettings._opaqueColor(
          defaultSeedColor,
        );
        final defaults = AppThemeSettings(
          themeMode: defaultThemeMode,
          seedColor: opaqueDefaultSeed,
        );
        final isDefault = settings == defaults;

        return AlertDialog(
          key: const ValueKey('theme-settings-dialog'),
          title: Row(
            children: [
              Icon(Icons.settings_outlined, color: scheme.primary, size: 22),
              const SizedBox(width: 10),
              Text(title),
            ],
          ),
          content: SizedBox(
            width: 480,
            child: SingleChildScrollView(
              child: ThemeSettingsContent(
                settingsListenable: settingsListenable,
                defaultSeedColor: defaultSeedColor,
                onChanged: onChanged,
              ),
            ),
          ),
          actions: [
            TextButton(
              key: const ValueKey('theme-settings-reset-btn'),
              onPressed: isDefault ? null : () => onChanged(defaults),
              child: const Text('Réinitialiser'),
            ),
            FilledButton(
              key: const ValueKey('theme-settings-close-btn'),
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Fermer'),
            ),
          ],
        );
      },
    );
  }
}

class _ColorSchemePreviewStrip extends StatelessWidget {
  const _ColorSchemePreviewStrip({required this.scheme});

  final ColorScheme scheme;

  @override
  Widget build(BuildContext context) {
    final items = <(String, Color, Color)>[
      ('Primaire', scheme.primary, scheme.onPrimary),
      ('Conteneur', scheme.primaryContainer, scheme.onPrimaryContainer),
      ('Secondaire', scheme.secondary, scheme.onSecondary),
      ('Tertiaire', scheme.tertiary, scheme.onTertiary),
    ];
    return Row(
      children: [
        for (var i = 0; i < items.length; i++) ...[
          if (i > 0) const SizedBox(width: 8),
          Expanded(
            child: Container(
              height: 32,
              decoration: BoxDecoration(
                color: items[i].$2,
                borderRadius: BorderRadius.circular(8),
                border: Border.all(color: scheme.outlineVariant),
              ),
              alignment: Alignment.center,
              padding: const EdgeInsets.symmetric(horizontal: 6),
              child: Text(
                items[i].$1,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context).textTheme.labelSmall?.copyWith(
                  color: items[i].$3,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Implémentation Web/WASM neutre : aucune bannière d'édition ni raccourci Fx.
library;

import 'package:material_ui/material_ui.dart';

import '../../../services/appearance/custom_design_system_store.dart';
import '../../../services/spec_bridge/spec_bridge_session_controller.dart';
import '../../../theme/appearance.dart';
import '../../appearance/application_selector_dialog.dart'
    show DirectoryPickerCallback;
import '../ai/vibe_auto_improve.dart';

/// Retourne un widget vide sur Web/WASM (mode lecture seule).
Widget buildPlatformStyleEditBanner({
  required GlobalKey<NavigatorState> navigatorKey,
  Alignment? initialAlignment,
  String? customDesignGuide,
  bool replaceDefaultDesignGuide = false,
  CustomDesignSystemStore? customDesignSystemStore,
  SpecBridgeSessionController? specBridgeController,
  VibeChatAutomationController? vibeAutomationController,
  Future<String> Function(String prompt)? aiResponseGenerator,
  DirectoryPickerCallback? pickDirectory,
  void Function(Appearance appearance)? validateAppearance,
  Future<void> Function()? onManagePages,
}) => const SizedBox.shrink();

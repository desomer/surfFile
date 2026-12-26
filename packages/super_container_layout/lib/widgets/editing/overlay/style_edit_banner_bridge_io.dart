/// Implémentation VM/Desktop du constructeur de [StyleEditBanner].
library;

import 'package:material_ui/material_ui.dart';

import '../../../services/appearance/custom_design_system_store.dart';
import '../../../services/spec_bridge/spec_bridge_session_controller.dart';
import '../../../theme/appearance.dart';
import '../../appearance/application_selector_dialog.dart'
    show DirectoryPickerCallback;
import '../ai/vibe_auto_improve.dart';
import 'style_edit_banner.dart';

/// Construit le widget [StyleEditBanner] sur VM/Desktop.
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
}) => StyleEditBanner(
  navigatorKey: navigatorKey,
  initialAlignment: initialAlignment,
  customDesignGuide: customDesignGuide,
  replaceDefaultDesignGuide: replaceDefaultDesignGuide,
  customDesignSystemStore: customDesignSystemStore,
  specBridgeController: specBridgeController,
  vibeAutomationController: vibeAutomationController,
  aiResponseGenerator: aiResponseGenerator,
  pickDirectory: pickDirectory,
  validateAppearance: validateAppearance,
  onManagePages: onManagePages,
);

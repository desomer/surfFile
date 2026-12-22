/// Point d'entrée public du sous-système `super_layout`.
library;

import 'dart:async' show Timer, unawaited;
import 'package:super_container_layout/services/platform/platform_io.dart' show FileSystemException;
import 'dart:ui' show lerpDouble;

import 'package:flutter/foundation.dart'
    show ValueListenable, debugPrint, listEquals, setEquals;
import 'package:flutter/rendering.dart';

import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior, kPrimaryButton;
import 'package:material_ui/material_ui.dart';

import '../../editing/history/editor_history.dart';
import '../../editing/components/shared/editor_number_field.dart';
import '../../editing/slots/editor_slot.dart';
import '../../editing/slots/editor_selection_region.dart';
import '../../editing/slots/slot_removal.dart';
import '../../editing/slots/slot_wrapping.dart';
import '../../editing/slots/provided_slot_scope.dart';
import '../../editing/addition/component_add_wizard.dart';
import '../../editing/addition/insertion_plan.dart';
import '../../editing/dialogs/editor_dialog.dart';
import '../../editing/dialogs/editor_dialog_header.dart';
import '../../editing/dialogs/editor_tabbed_wizard.dart';
import '../../editing/overlay/editor_overlay.dart';
import '../../editing/overlay/editor_resize_handle.dart';
import '../../editing/overlay/editor_zone_badge.dart';
import '../../editing/overlay/editor_zoom.dart';
import '../../editing/slots/slot_size_editor.dart';
import '../../editing/styles/independent_spacing_editor.dart';
import '../../editing/styles/scrollbar_style_editor.dart';

import 'package:super_container_layout/models/registry.dart';
import 'package:shortid/shortid.dart';

import '../../../models/component_behavior.dart';
import '../../../models/json_text_binding.dart';
import '../../../models/super_layout_config.dart';
import '../../../models/component_tag_filter.dart';
import '../../../services/diagnostics/debug_entry.dart'
    show DebugErrorCategory, DebugSeverity;
import '../../../services/inspection/vibe_debug_capture.dart';
import '../../../services/inspection/vibe_ghost_component_detector.dart';
import '../../../services/repositories/json_list_scope.dart';
import '../../../services/repositories/json_repository_binding.dart';
import '../../../services/repositories/json_repository_scope.dart';
import '../../../services/repositories/json_repository_store.dart';
import '../../../super_app.dart';
import '../../appearance/appearance_scope.dart';
import 'layout_selection.dart';
import 'slot_implementation.dart';
import 'zone_axis_button.dart';
import '../super_component.dart';

part 'layout.dart';
part 'layout_dialogs.dart';
part 'slot_size_editor.dart';
part 'layout_slots.dart';
part 'layout_view.dart';
part 'label_scope.dart';
part 'zone_layout.dart';
part 'zone_interactions.dart';
part 'layout_editor.dart';
part 'zone_resize_handle.dart';
part 'grid_view.dart';
part 'grid_slot_editor.dart';
part 'zone_size_binding.dart';

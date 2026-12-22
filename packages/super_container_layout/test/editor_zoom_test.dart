import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_container_layout/widgets/editing/overlay/editor_zoom.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(() {
    SharedPreferences.setMockInitialValues({});
    for (final channel in [
      const MethodChannel('com.alexmercerind/flutter_acrylic'),
      WindowTransparency.channel,
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (_) async => null);
    }
  });

  tearDown(() {
    for (final channel in [
      const MethodChannel('com.alexmercerind/flutter_acrylic'),
      WindowTransparency.channel,
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    }
  });

  Rect screenRect(WidgetTester tester, Finder finder) {
    final box = tester.renderObject<RenderBox>(finder);
    return MatrixUtils.transformRect(
      box.getTransformTo(null),
      Offset.zero & box.size,
    );
  }

  Future<ValueNotifier<bool>> pumpPage(
    WidgetTester tester, {
    Size size = const Size(320, 240),
    bool twoSlots = false,
  }) async {
    final router = GoRouter(
      routes: [
        GoRoute(
          path: '/',
          builder: (context, state) => SuperPage(
            maxAutoZoomExtent: 1000,
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                width: size.width,
                height: size.height,
                child: SuperLayout(
                  label: 'Zoom target',
                  config: SuperLayoutConfig(
                    north: false,
                    south: false,
                    west: false,
                    east: false,
                    placements: {
                      SuperLayoutZone.center: [
                        'target',
                        if (twoSlots) 'second',
                      ],
                    },
                    slotPreferredSizes: {
                      if (twoSlots) 'target': const Size(120, 80),
                    },
                  ),
                  slots: [
                    const BuilderSlot(
                      id: 'target',
                      label: 'Target',
                      builder: _target,
                    ),
                    if (twoSlots)
                      const BuilderSlot(
                        id: 'second',
                        label: 'Second',
                        builder: _second,
                      ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(SuperApp(router: router));
    await tester.pumpAndSettle();
    final mode = StyleEditScope.controllerOf(
      tester.element(find.byType(SuperPage)),
    )!;
    mode.value = true;
    await tester.pumpAndSettle();
    await tester.drag(
      find.byKey(const ValueKey('style-edit-banner-drag')),
      const Offset(0, 300),
    );
    await tester.pumpAndSettle();
    return mode;
  }

  Future<void> selectTargetZone(WidgetTester tester) async {
    LayoutSelection.select(const ['Page', 'Corps', 'Zoom target', 'Centre']);
    await tester.pump();
  }

  testWidgets(
    'wheel zoom requires Ctrl, centers on the mouse pointer and restores full page at one',
    (tester) async {
      final mode = await pumpPage(tester);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      final original = screenRect(tester, target);
      const pointer = Offset(220, 140);
      Future<void> wheel(
        double delta, {
        Offset position = pointer,
        bool ctrl = true,
      }) async {
        if (ctrl) {
          await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        }
        await tester.sendEventToBinding(
          PointerScrollEvent(position: position, scrollDelta: Offset(0, delta)),
        );
        if (ctrl) {
          await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        }
      }

      // Without Ctrl, wheel events do not zoom even in edit mode.
      await wheel(-60, ctrl: false);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), original);

      await selectTargetZone(tester);
      await tester.pumpAndSettle();
      final automatic = screenRect(tester, target);
      final banner = find.byKey(const ValueKey('style-edit-banner-drag'));
      final bannerSize = screenRect(tester, banner).size;
      final label = find.byKey(const ValueKey('slot-label-select-target'));
      final labelSize = screenRect(tester, label).size;

      // Without Ctrl, wheel still does not zoom an active selection.
      await wheel(-60, ctrl: false);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), automatic);

      // With Ctrl held, wheel zooms centered on the mouse pointer.
      final relativeBefore = (pointer - automatic.topLeft).dx / automatic.width;
      final relativeBeforeY =
          (pointer - automatic.topLeft).dy / automatic.height;
      await wheel(-60);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(screenRect(tester, target).width, greaterThan(automatic.width));
      await tester.pumpAndSettle();
      final afterZoomIn = screenRect(tester, target);
      expect(afterZoomIn.width, closeTo(automatic.width * math.exp(.15), .01));
      // The point under the mouse pointer remains anchored at `pointer`.
      expect(
        afterZoomIn.left + relativeBefore * afterZoomIn.width,
        closeTo(pointer.dx, .05),
      );
      expect(
        afterZoomIn.top + relativeBeforeY * afterZoomIn.height,
        closeTo(pointer.dy, .05),
      );
      expect(screenRect(tester, banner).size, bannerSize);
      expect(screenRect(tester, label).size, labelSize);

      await wheel(60);
      await tester.pumpAndSettle();
      expect(
        screenRect(tester, target),
        within(distance: .05, from: automatic),
      );

      await wheel(-2000);
      await tester.pumpAndSettle();
      final maxed = screenRect(tester, target);
      expect(maxed.width, closeTo(320 * 4, .01));
      expect(
        maxed.left + relativeBefore * maxed.width,
        closeTo(pointer.dx, .05),
      );
      expect(
        maxed.top + relativeBeforeY * maxed.height,
        closeTo(pointer.dy, .05),
      );

      await wheel(2000);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), original);
      final transform = tester.widget<Transform>(
        find.byKey(const ValueKey('editor-zoom-transform')),
      );
      expect(transform.transform, Matrix4.identity());
      await wheel(2000);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), original);
      LayoutSelection.focus.value = LayoutFocus(tester.element(target));
      await tester.pumpAndSettle();
      expect(screenRect(tester, target).width, closeTo(automatic.width, .01));
      mode.value = false;
      await tester.pumpAndSettle();
      await wheel(-60);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), const Rect.fromLTWH(0, 0, 320, 240));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'wheel over an editor overlay zooms without scaling the overlay',
    (tester) async {
      await pumpPage(tester, twoSlots: true);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      await selectTargetZone(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('slot-label-select-target')));
      await tester.pumpAndSettle();
      final handle = find.byKey(const ValueKey('slot-resize-target-se'));
      final handleSize = screenRect(tester, handle).size;
      final before = screenRect(tester, target);
      final east = find.byKey(const ValueKey('slot-resize-target-e'));
      expect(screenRect(tester, east).size, const Size(32, 32));
      expect(
        screenRect(tester, east).center.dy,
        closeTo(before.center.dy, .01),
      );
      expect(screenRect(tester, east).right, closeTo(before.right, .01));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: screenRect(tester, handle).center,
          scrollDelta: const Offset(0, 60),
        ),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        screenRect(tester, target).width,
        closeTo(before.width * math.exp(-.15), .01),
      );
      expect(screenRect(tester, handle).size, handleSize);
      final label = find.byKey(const ValueKey('slot-label-select-target'));
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: screenRect(tester, label).center,
          scrollDelta: const Offset(0, 30),
        ),
      );
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: screenRect(tester, label).center,
          scrollDelta: const Offset(0, 30),
        ),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(
        screenRect(tester, target).width,
        closeTo(before.width * math.exp(-.3), .01),
      );
      expect(
        screenRect(tester, label).width,
        closeTo(tester.getSize(label).width, .01),
      );
      expect(
        screenRect(tester, label).height,
        closeTo(tester.getSize(label).height, .01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('scrollable content keeps priority over wheel zoom', (
    tester,
  ) async {
    final mode = ValueNotifier(true);
    final scroll = ScrollController();
    final targetKey = GlobalKey();
    addTearDown(mode.dispose);
    addTearDown(scroll.dispose);
    addTearDown(() => LayoutSelection.focus.value = null);
    await tester.pumpWidget(
      MaterialApp(
        home: StyleEditScope(
          controller: mode,
          child: EditorZoom(
            child: Align(
              alignment: Alignment.topLeft,
              child: SizedBox(
                key: targetKey,
                width: 320,
                height: 240,
                child: ListView(
                  controller: scroll,
                  children: const [SizedBox(height: 1600)],
                ),
              ),
            ),
          ),
        ),
      ),
    );
    LayoutSelection.focus.value = LayoutFocus(targetKey.currentContext!);
    await tester.pumpAndSettle();
    final before = screenRect(tester, find.byKey(targetKey));
    await tester.sendEventToBinding(
      PointerScrollEvent(
        position: before.center,
        scrollDelta: const Offset(0, 60),
      ),
    );
    await tester.pumpAndSettle();
    expect(scroll.offset, greaterThan(0));
    expect(screenRect(tester, find.byKey(targetKey)), before);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'selection centers and fits content while editor overlays keep their scale',
    (tester) async {
      final mode = await pumpPage(tester);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      final original = screenRect(tester, target);
      final banner = find.byKey(const ValueKey('style-edit-banner-drag'));
      final bannerSize = screenRect(tester, banner).size;
      await selectTargetZone(tester);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      final label = find.byKey(const ValueKey('slot-label-select-target'));
      final labelSize = screenRect(tester, label).size;
      await tester.pump(const Duration(milliseconds: 150));
      final expectedScale = math.sqrt((800 * 600 / 3) / (320 * 240));
      final expectedWidth = 320 * expectedScale;
      final expectedHeight = 240 * expectedScale;
      final during = screenRect(tester, target);
      expect(during.width, greaterThan(original.width));
      expect(during.width, lessThan(expectedWidth));
      await tester.pumpAndSettle();
      final zoomed = screenRect(tester, target);
      expect(zoomed.width, closeTo(expectedWidth, .01));
      expect(zoomed.height, closeTo(expectedHeight, .01));
      expect(zoomed.width * zoomed.height, closeTo(800 * 600 / 3, .5));
      expect(zoomed.center, const Offset(400, 300));
      expect(screenRect(tester, label).size, labelSize);
      expect(screenRect(tester, banner).size, bannerSize);

      // The label remains tappable at its screen position after the animation.
      await tester.tap(label);
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value.last, 'Target');
      final layoutPath = LayoutSelection.path.value.sublist(
        0,
        LayoutSelection.path.value.length - 2,
      );
      LayoutSelection.select(layoutPath);
      await tester.pumpAndSettle();
      LayoutSelection.toggle(layoutPath);
      await tester.pump();
      await tester.pump();
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(screenRect(tester, target).width, lessThan(zoomed.width));
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), original);

      await selectTargetZone(tester);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target).width, closeTo(expectedWidth, .01));
      mode.value = false;
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), const Rect.fromLTWH(0, 0, 320, 240));
      expect(
        tester
            .widget<Transform>(
              find.byKey(const ValueKey('editor-zoom-transform')),
            )
            .transform,
        Matrix4.identity(),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('small targets are capped at four and menus stay unscaled', (
    tester,
  ) async {
    await pumpPage(tester, size: const Size(100, 80));
    final target = find.byKey(const ValueKey('zoom-target-content'));
    await selectTargetZone(tester);
    await tester.pumpAndSettle();
    final rect = screenRect(tester, target);
    expect(rect.size, const Size(400, 320));
    expect(rect.center, const Offset(400, 300));
    await tester.tapAt(
      rect.bottomRight - const Offset(20, 20),
      buttons: kSecondaryMouseButton,
    );
    await tester.pumpAndSettle();
    final button = find.byKey(
      const ValueKey('style-menu-size-Taille et marge préférées : Target'),
    );
    expect(
      button,
      findsOneWidget,
      reason: find
          .byType(IconButton)
          .evaluate()
          .map((element) => element.widget.key)
          .toList()
          .toString(),
    );
    expect(screenRect(tester, button).size, tester.getSize(button));
    final banner = find.byKey(const ValueKey('style-edit-banner'));
    final bannerBefore = screenRect(tester, banner);
    await tester.tap(button);
    await tester.pumpAndSettle();
    expect(find.text('Taille et marge préférées : Target'), findsOneWidget);
    expect(
      screenRect(tester, target).overlaps(
        screenRect(tester, find.byKey(const ValueKey('editor-dialog-panel'))),
      ),
      isFalse,
    );
    expect(
      screenRect(tester, banner).overlaps(
        screenRect(tester, find.byKey(const ValueKey('editor-dialog-panel'))),
      ),
      isFalse,
    );
    await tester.tap(find.text('Annuler'));
    await tester.pumpAndSettle();
    expect(screenRect(tester, target), rect);
    expect(screenRect(tester, banner), bannerBefore);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'slot selection retargets zoom and viewport resize does not compound scale',
    (tester) async {
      await pumpPage(tester, twoSlots: true);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      await selectTargetZone(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('slot-label-select-target')));
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value.last, 'Target');
      expect(screenRect(tester, target).size, const Size(480, 320));
      expect(screenRect(tester, target).center, const Offset(400, 300));
      final handle = find.byKey(const ValueKey('slot-resize-target-se'));
      expect(screenRect(tester, handle).size, tester.getSize(handle));
      expect(
        (screenRect(tester, handle).bottomRight -
                screenRect(tester, target).bottomRight)
            .distance,
        lessThan(1),
      );
      await tester.tap(
        find.byKey(const ValueKey('slot-label-select-target')),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(
        find.byKey(
          const ValueKey('style-menu-size-Taille et marge préférées : Target'),
        ),
        findsOneWidget,
      );
      await tester.tapAt(const Offset(790, 590));
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value.last, 'Target');

      await tester.binding.setSurfaceSize(const Size(1000, 700));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await tester.pumpAndSettle();
      expect(screenRect(tester, target).size, const Size(480, 320));
      expect(screenRect(tester, target).center, const Offset(500, 350));
      expect(
        (screenRect(tester, handle).bottomRight -
                screenRect(tester, target).bottomRight)
            .distance,
        lessThan(1),
      );

      final second = find.byKey(const ValueKey('zoom-second-content'));
      final secondBaseSize = tester.getSize(second);
      LayoutSelection.select(const [
        'Page',
        'Corps',
        'Zoom target',
        'Centre',
        'Second',
      ]);
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value.last, 'Second');
      expect(
        screenRect(tester, second).center,
        within(distance: .01, from: const Offset(500, 350)),
      );
      final secondExpectedScale = math.sqrt(
        (1000 * 700 / 3) / (secondBaseSize.width * secondBaseSize.height),
      );
      expect(
        screenRect(tester, second).width,
        closeTo(secondBaseSize.width * secondExpectedScale, .01),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'resizing a zoomed slot uses content coordinates, not screen pixels',
    (tester) async {
      await pumpPage(tester, twoSlots: true);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      await selectTargetZone(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('slot-label-select-target')));
      await tester.pumpAndSettle();
      await tester.drag(
        find.byKey(const ValueKey('slot-resize-target-se')),
        const Offset(80, 40),
      );
      await tester.pumpAndSettle();
      expect(tester.getSize(target), const Size(140, 90));
      final resizedScale = math.sqrt((800 * 600 / 3) / (140 * 90));
      expect(
        screenRect(tester, target).width,
        closeTo(140 * resizedScale, .01),
      );
      expect(
        screenRect(tester, target).height,
        closeTo(90 * resizedScale, .01),
      );
      expect(screenRect(tester, target).center, const Offset(400, 300));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('reduced-motion preferences frame selections without animation', (
    tester,
  ) async {
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(tester.platformDispatcher.clearAccessibilityFeaturesTestValue);
    await pumpPage(tester, size: const Size(100, 80));
    final target = find.byKey(const ValueKey('zoom-target-content'));
    await selectTargetZone(tester);
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(screenRect(tester, target).size, const Size(400, 320));
    expect(screenRect(tester, target).center, const Offset(400, 300));
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'floating zoom toolbar appears only in edit mode, drags in bottom-right and controls zoom slider',
    (tester) async {
      final mode = await pumpPage(tester);
      const toolbarKey = ValueKey('editor-zoom-toolbar');
      const dragKey = ValueKey('editor-zoom-toolbar-drag');
      const sliderKey = ValueKey('editor-zoom-slider');
      const percentageKey = ValueKey('editor-zoom-percentage');
      final target = find.byKey(const ValueKey('zoom-target-content'));

      expect(find.byKey(toolbarKey), findsOneWidget);
      expect(find.byKey(dragKey), findsOneWidget);
      expect(find.byKey(sliderKey), findsOneWidget);
      final percentageBadge = find.byKey(percentageKey);
      expect(find.text('100 %'), findsOneWidget);

      final initialToolbar = tester.getRect(find.byKey(toolbarKey));
      expect(initialToolbar.right, 800 - 16);
      expect(initialToolbar.bottom, 600 - 12);

      // Drag the floating zoom toolbar and verify it stays bounded in viewport.
      Future<void> moveToolbar(Offset delta) async {
        final gesture = await tester.startGesture(
          tester.getCenter(find.byKey(dragKey)),
        );
        await gesture.moveBy(const Offset(-24, 0));
        await tester.pump();
        await gesture.moveBy(delta);
        await tester.pump();
        await gesture.up();
        await tester.pumpAndSettle();
      }

      await moveToolbar(const Offset(-100, -80));
      expect(
        tester.getRect(find.byKey(toolbarKey)).left,
        initialToolbar.left - 100,
      );
      expect(
        tester.getRect(find.byKey(toolbarKey)).top,
        initialToolbar.top - 80,
      );

      // Clamp at viewport edges and reverse immediately.
      await moveToolbar(const Offset(2000, 2000));
      expect(
        tester.getRect(find.byKey(toolbarKey)).bottomRight,
        const Offset(800, 600),
      );

      // Adjust zoom using the slider.
      final slider = tester.widget<Slider>(find.byKey(sliderKey));
      slider.onChanged!(2.0);
      await tester.pumpAndSettle();
      expect(find.text('200 %'), findsOneWidget);
      expect(screenRect(tester, target).width, closeTo(320 * 2, .01));
      // The floating toolbar itself stays unscaled.
      expect(tester.getRect(find.byKey(toolbarKey)).size, initialToolbar.size);

      // Reset to 100% via slider.
      tester.widget<Slider>(find.byKey(sliderKey)).onChanged!(1.0);
      await tester.pumpAndSettle();
      expect(find.text('100 %'), findsOneWidget);
      expect(screenRect(tester, target), const Rect.fromLTWH(0, 0, 320, 240));

      await tester.tap(percentageBadge);
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '175');
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target).width, closeTo(320 * 1.75, .01));

      // Exiting edit mode hides the floating zoom toolbar.
      mode.value = false;
      await tester.pumpAndSettle();
      expect(find.byKey(toolbarKey), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'right click drag pans the zoom and right click + wheel zooms centered on pointer',
    (tester) async {
      await pumpPage(tester);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      final original = screenRect(tester, target);

      // 1. Right click drag pans the view.
      final panGesture = await tester.startGesture(
        const Offset(160, 120),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await panGesture.moveBy(const Offset(50, 40));
      await tester.pumpAndSettle();
      await panGesture.up();
      await tester.pumpAndSettle();

      final panned = screenRect(tester, target);
      expect(panned.left, original.left + 50);
      expect(panned.top, original.top + 40);

      // Context menu should NOT be opened after right click drag.
      expect(find.text('Renommer le composant'), findsNothing);
      expect(find.byKey(const ValueKey('editor-dialog-panel')), findsNothing);

      // 2. Right click + wheel zooms centered on mouse pointer without Ctrl.
      const mousePos = Offset(300, 200);
      final relativeX = (mousePos.dx - panned.left) / panned.width;
      final relativeY = (mousePos.dy - panned.top) / panned.height;

      // Hold right click down.
      final holdRightClick = await tester.startGesture(
        mousePos,
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();

      // Scroll wheel while holding right click.
      await tester.sendEventToBinding(
        PointerScrollEvent(
          position: mousePos,
          scrollDelta: const Offset(0, -60),
        ),
      );
      // Slight mouse twitch during wheel does not trigger accidental panning.
      await holdRightClick.moveBy(const Offset(2, 2));
      await tester.pumpAndSettle();

      final zoomed = screenRect(tester, target);
      expect(zoomed.width, closeTo(panned.width * math.exp(.15), .01));
      expect(zoomed.left + relativeX * zoomed.width, closeTo(mousePos.dx, .05));
      expect(zoomed.top + relativeY * zoomed.height, closeTo(mousePos.dy, .05));

      // Release right click: context menu should NOT open.
      await holdRightClick.up();
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-dialog-panel')), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('zoom and pan work while property editor dialog is open', (
    tester,
  ) async {
    await pumpPage(tester);
    final target = find.byKey(const ValueKey('zoom-target-content'));
    await selectTargetZone(tester);
    await tester.pumpAndSettle();

    // Open a property dialog beside the target.
    showEditorDialog<void>(
      context: tester.element(target),
      builder: (dialogContext) =>
          const SizedBox(width: 300, child: Text('Propriétés du composant')),
    );
    await tester.pumpAndSettle();
    expect(find.byKey(const ValueKey('editor-dialog-panel')), findsOneWidget);
    expect(find.text('Propriétés du composant'), findsOneWidget);

    screenRect(tester, target);

    // 1. Zoom toolbar and slider are available and working in dialog.
    expect(find.byKey(const ValueKey('editor-zoom-toolbar')), findsOneWidget);
    final slider = tester.widget<Slider>(
      find.byKey(const ValueKey('editor-zoom-slider')),
    );
    slider.onChanged!(2.5);
    await tester.pumpAndSettle();
    expect(screenRect(tester, target).width, closeTo(320 * 2.5, .1));

    // 2. Right click drag pans the canvas while dialog is open.
    final beforePan = screenRect(tester, target);
    final panGesture = await tester.startGesture(
      const Offset(100, 100),
      buttons: kSecondaryMouseButton,
    );
    await panGesture.moveBy(const Offset(40, 30));
    await tester.pumpAndSettle();
    await panGesture.up();
    await tester.pumpAndSettle();
    final afterPan = screenRect(tester, target);
    expect(afterPan.left, beforePan.left + 40);
    expect(afterPan.top, beforePan.top + 30);
    expect(find.byKey(const ValueKey('editor-dialog-panel')), findsOneWidget);

    // 3. Ctrl + wheel zooms centered on mouse pointer on the canvas beside dialog.
    const wheelPos = Offset(150, 150);
    final relX = (wheelPos.dx - afterPan.left) / afterPan.width;
    final relY = (wheelPos.dy - afterPan.top) / afterPan.height;

    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.sendEventToBinding(
      const PointerScrollEvent(position: wheelPos, scrollDelta: Offset(0, -60)),
    );
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await tester.pumpAndSettle();

    final zoomedWithCtrl = screenRect(tester, target);
    expect(zoomedWithCtrl.width, greaterThan(afterPan.width));
    expect(
      zoomedWithCtrl.left + relX * zoomedWithCtrl.width,
      closeTo(wheelPos.dx, .05),
    );
    expect(
      zoomedWithCtrl.top + relY * zoomedWithCtrl.height,
      closeTo(wheelPos.dy, .05),
    );
    expect(find.byKey(const ValueKey('editor-dialog-panel')), findsOneWidget);

    // 4. Right click + wheel zooms centered on mouse pointer beside dialog.
    final relX2 = (wheelPos.dx - zoomedWithCtrl.left) / zoomedWithCtrl.width;
    final relY2 = (wheelPos.dy - zoomedWithCtrl.top) / zoomedWithCtrl.height;
    final holdSecondary = await tester.startGesture(
      wheelPos,
      buttons: kSecondaryMouseButton,
    );
    await tester.pump();
    await tester.sendEventToBinding(
      const PointerScrollEvent(position: wheelPos, scrollDelta: Offset(0, -60)),
    );
    await tester.pumpAndSettle();
    final zoomedWithSecondary = screenRect(tester, target);
    expect(zoomedWithSecondary.width, greaterThan(zoomedWithCtrl.width));
    expect(
      zoomedWithSecondary.left + relX2 * zoomedWithSecondary.width,
      closeTo(wheelPos.dx, .05),
    );
    expect(
      zoomedWithSecondary.top + relY2 * zoomedWithSecondary.height,
      closeTo(wheelPos.dy, .05),
    );
    await holdSecondary.up();
    await tester.pumpAndSettle();

    // Dialog is still open.
    expect(find.byKey(const ValueKey('editor-dialog-panel')), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'context menu dialog is draggable and does not block zoom or pan',
    (tester) async {
      await pumpPage(tester);
      final target = find.byKey(const ValueKey('zoom-target-content'));

      // Right-click target to open the context menu dialog.
      await tester.tap(target, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      final dialog = find.byKey(const ValueKey('editor-context-menu-dialog'));
      expect(dialog, findsOneWidget);

      // 0. Context menu dialog avoids overlapping the selected target zone.
      final initialDialogRect = screenRect(tester, dialog);
      final initialTargetRect = screenRect(tester, target);
      expect(initialDialogRect.overlaps(initialTargetRect), isFalse);

      // 1. Context menu dialog is draggable via its header handle.
      await tester.drag(
        find.byKey(const ValueKey('editor-context-menu-drag')),
        const Offset(60, 80),
      );
      await tester.pumpAndSettle();
      final draggedDialogRect = screenRect(tester, dialog);
      expect(draggedDialogRect.left, closeTo(initialDialogRect.left + 60, 1));
      expect(draggedDialogRect.top, closeTo(initialDialogRect.top + 80, 1));

      // 2. Zoom toolbar and slider remain interactive while context menu is open.
      expect(find.byKey(const ValueKey('editor-zoom-toolbar')), findsOneWidget);
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('editor-zoom-slider')),
      );
      slider.onChanged!(2.0);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target).width, closeTo(320 * 2.0, .1));
      expect(dialog, findsOneWidget);

      // 3. Right-click drag pans the canvas without closing the context menu dialog.
      final beforePan = screenRect(tester, target);
      final panGesture = await tester.startGesture(
        const Offset(40, 40),
        buttons: kSecondaryMouseButton,
      );
      await panGesture.moveBy(const Offset(35, 25));
      await tester.pumpAndSettle();
      await panGesture.up();
      await tester.pumpAndSettle();
      final afterPan = screenRect(tester, target);
      expect(afterPan.left, closeTo(beforePan.left + 35, .1));
      expect(afterPan.top, closeTo(beforePan.top + 25, .1));
      expect(dialog, findsOneWidget);

      // 4. Ctrl + wheel zooms even while the context menu dialog is open.
      const wheelPos = Offset(120, 120);
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: wheelPos,
          scrollDelta: Offset(0, -60),
        ),
      );
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      final zoomedWithCtrl = screenRect(tester, target);
      expect(zoomedWithCtrl.width, greaterThan(afterPan.width));
      expect(dialog, findsOneWidget);

      // 5. Right-click + wheel zooms while the context menu dialog is open.
      final holdSecondary = await tester.startGesture(
        wheelPos,
        buttons: kSecondaryMouseButton,
      );
      await tester.pump();
      await tester.sendEventToBinding(
        const PointerScrollEvent(
          position: wheelPos,
          scrollDelta: Offset(0, -60),
        ),
      );
      await tester.pumpAndSettle();
      final zoomedWithSecondary = screenRect(tester, target);
      expect(zoomedWithSecondary.width, greaterThan(zoomedWithCtrl.width));
      await holdSecondary.up();
      await tester.pumpAndSettle();
      expect(dialog, findsOneWidget);

      // 6. Close button dismisses the context menu dialog.
      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();
      expect(dialog, findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'selecting a wide but narrow zone keeps its full width visible in the viewport',
    (tester) async {
      // 1. Wide zone (600x50) inside an 800x600 viewport: zooms to fit width
      // without clipping left/right edges.
      await pumpPage(tester, size: const Size(600, 50));
      final target = find.byKey(const ValueKey('zoom-target-content'));
      await selectTargetZone(tester);
      await tester.pumpAndSettle();

      final zoomedWide = screenRect(tester, target);
      expect(zoomedWide.width, greaterThan(600));
      expect(zoomedWide.width, closeTo(800 * .9, .05));
      expect(zoomedWide.left, greaterThanOrEqualTo(0));
      expect(zoomedWide.right, lessThanOrEqualTo(800));
      expect(zoomedWide.center, const Offset(400, 300));

      // 2. Full-width narrow zone (800x50) inside an 800x600 viewport: stays at
      // 100% (minScale) so the full 800px width remains visible.
      await pumpPage(tester, size: const Size(800, 50));
      await selectTargetZone(tester);
      await tester.pumpAndSettle();

      final zoomedFullWidth = screenRect(tester, target);
      expect(zoomedFullWidth.width, closeTo(800, .05));
      expect(zoomedFullWidth.left, greaterThanOrEqualTo(0));
      expect(zoomedFullWidth.right, lessThanOrEqualTo(800));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'double-click selection zooms while staying anchored on the mouse pointer',
    (tester) async {
      await pumpPage(tester, twoSlots: true);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      await selectTargetZone(tester);
      await tester.pumpAndSettle();

      final beforeRect = screenRect(tester, target);
      // Pick a point inside `target` off-center from the screen center.
      final clickPoint = beforeRect.topLeft + const Offset(60, 40);
      final relX = (clickPoint.dx - beforeRect.left) / beforeRect.width;
      final relY = (clickPoint.dy - beforeRect.top) / beforeRect.height;

      await tester.tapAt(clickPoint);
      await tester.pump(const Duration(milliseconds: 80));
      await tester.tapAt(clickPoint);
      await tester.pumpAndSettle();

      expect(LayoutSelection.path.value.last, 'Target');
      final afterRect = screenRect(tester, target);
      expect(afterRect.width, greaterThan(beforeRect.width));
      // The point that was under the mouse pointer at double-click stays at clickPoint.
      expect(
        afterRect.left + relX * afterRect.width,
        closeTo(clickPoint.dx, 0.5),
      );
      expect(
        afterRect.top + relY * afterRect.height,
        closeTo(clickPoint.dy, 0.5),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'right-clicking a full-screen or large element keeps current view without zooming or shifting',
    (tester) async {
      // Full-screen element (800x600 in an 800x600 viewport).
      await pumpPage(tester, size: const Size(800, 600));
      final target = find.byKey(const ValueKey('zoom-target-content'));
      final initialRect = screenRect(tester, target);
      expect(initialRect, const Rect.fromLTWH(0, 0, 800, 600));

      // Right-click on the full-screen element: context menu opens, view stays at (0, 0, 800, 600).
      await tester.tapAt(
        const Offset(100, 300),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();

      final menu = find.byKey(const ValueKey('editor-context-menu-dialog'));
      expect(menu, findsOneWidget);
      expect(screenRect(tester, target), initialRect);

      // Close context menu: view still stays unchanged.
      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();
      expect(menu, findsNothing);
      expect(screenRect(tester, target), initialRect);

      // If user manually pans/zooms first, right-clicking the large element preserves that custom view.
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('editor-zoom-slider')),
      );
      slider.onChanged!(1.5);
      await tester.pumpAndSettle();
      final customZoomedRect = screenRect(tester, target);
      expect(customZoomedRect.width, closeTo(800 * 1.5, 0.5));

      await tester.tapAt(
        const Offset(600, 300),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(menu, findsOneWidget);
      expect(screenRect(tester, target), customZoomedRect);

      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), customZoomedRect);

      // Reset to 100% and open property editor dialog on the full-screen element:
      // skipLargeElementsOnDialog is true by default, so it does not dezoom the full-page element.
      slider.onChanged!(1.0);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), initialRect);

      showEditorDialog<void>(
        context: tester.element(target),
        target: tester.element(target),
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Propriétés page entière'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-dialog-panel')), findsOneWidget);
      expect(screenRect(tester, target), initialRect);

      // If skipLargeElementsOnDialog is disabled, dezoom uses the progressive algorithm
      // bounded by minDialogScale (50% by default, instead of ~22%).
      final controller = EditorZoomScope.controllerOf(tester.element(target))!;
      controller.options.value = controller.options.value.copyWith(
        skipLargeElementsOnDialog: false,
      );
      await tester.pumpAndSettle();
      expect(
        screenRect(tester, target).width,
        greaterThanOrEqualTo(800 * EditorZoomOptions.defaultMinDialogScale - 1),
      );

      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), initialRect);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'zoom options dialog opens from toolbar and configures zoom behaviors',
    (tester) async {
      await pumpPage(tester);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      final initialRect = screenRect(tester, target);

      // Open zoom options dialog from the floating toolbar button.
      final optionsButton = find.byKey(
        const ValueKey('editor-zoom-options-button'),
      );
      expect(optionsButton, findsOneWidget);
      await tester.tap(optionsButton);
      await tester.pumpAndSettle();

      final optionsDialog = find.byKey(
        const ValueKey('editor-zoom-options-dialog'),
      );
      expect(optionsDialog, findsOneWidget);
      expect(find.text('Options du zoom en mode édition'), findsOneWidget);
      expect(
        find.byKey(const ValueKey('zoom-option-skip-large-right-click')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-skip-large-dialog')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-large-threshold-slider')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-right-click')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('zoom-option-hover')), findsOneWidget);
      expect(
        find.byKey(const ValueKey('zoom-option-selection')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-editor-dialog')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-reset-on-dialog-exit')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-max-scale-slider')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-min-dialog-scale-slider')),
        findsOneWidget,
      );
      expect(
        find.byKey(const ValueKey('zoom-option-target-area-slider')),
        findsOneWidget,
      );
      expect(find.byKey(const ValueKey('zoom-option-animate')), findsOneWidget);

      // Disable automatic zoom on right-click.
      final rightClickOption = find.byKey(
        const ValueKey('zoom-option-right-click'),
      );
      await tester.ensureVisible(rightClickOption);
      await tester.pumpAndSettle();
      await tester.tap(rightClickOption);
      await tester.pumpAndSettle();

      // Close options dialog.
      await tester.tap(find.byKey(const ValueKey('zoom-option-close')));
      await tester.pumpAndSettle();
      expect(optionsDialog, findsNothing);

      // Right-clicking the 320x240 target now keeps the initial 100% view.
      await tester.tap(target, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('editor-context-menu-dialog')),
        findsOneWidget,
      );
      expect(screenRect(tester, target), initialRect);

      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();

      // Re-open options dialog, restore defaults, and verify reset 100% button.
      await tester.tap(optionsButton);
      await tester.pumpAndSettle();
      await tester.tap(
        find.byKey(const ValueKey('zoom-option-restore-defaults')),
      );
      await tester.pumpAndSettle();

      final controller = EditorZoomScope.controllerOf(tester.element(target))!;
      expect(controller.options.value, const EditorZoomOptions());
      expect(controller.options.value.resetZoomOnDialogExit, isTrue);

      await tester.tap(find.byKey(const ValueKey('zoom-option-close')));
      await tester.pumpAndSettle();

      // Set a specific zoom/position before opening property editor dialog (e.g. 1.6x via slider),
      // open property editor dialog (which reframes beside the dialog), then close it:
      // because resetZoomOnDialogExit is true by default, it restores the zoom & position from before opening the dialog.
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('editor-zoom-slider')),
      );
      slider.onChanged!(1.6);
      await tester.pumpAndSettle();
      final rectBeforeDialog = screenRect(tester, target);
      expect(rectBeforeDialog.width, closeTo(320 * 1.6, 0.5));

      showEditorDialog<void>(
        context: tester.element(target),
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Propriétés'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Fermer propriétés'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-dialog-panel')), findsOneWidget);
      expect(screenRect(tester, target), isNot(rectBeforeDialog));

      await tester.tap(find.text('Fermer propriétés'));
      await tester.pumpAndSettle();
      expect(find.byKey(const ValueKey('editor-dialog-panel')), findsNothing);
      expect(screenRect(tester, target), rectBeforeDialog);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'hovering large component rows in context menu dezooms completely instead of keeping previous zoom',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      final registry = Registry()..bootstrap();
      registry.registerComponent(
        'panModel',
        RegisteredComponent(
          label: 'panModel',
          instanceBuilder: (_, id) => SuperLayout(
            id: id,
            label: 'panModel',
            config: const SuperLayoutConfig(
              west: true,
              westSize: 220,
              zoneFlows: {
                SuperLayoutZone.west: ZoneFlowConfig(
                  expandSlots: false,
                  crossAxisAlignment: CrossAxisAlignment.start,
                ),
              },
              placements: {
                SuperLayoutZone.west: ['small-action'],
                SuperLayoutZone.center: ['center-card'],
              },
              slotPreferredSizes: {'small-action': Size(80, 36)},
            ),
            slots: [
              BuilderSlot(
                id: 'small-action',
                label: 'small-action',
                builder: (_) => const SuperAction(
                  id: 'small-action',
                  config: SuperActionConfig(label: 'Go'),
                ),
              ),
              BuilderSlot(
                id: 'center-card',
                label: 'center-card',
                builder: (_) => const EditableSurface(
                  id: 'center-card',
                  label: 'center-card',
                ),
              ),
            ],
          ),
        ),
      );
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => EditableSurface(
              label: 'Fond',
              decorate: false,
              child: SuperPage(
                child: SuperLayout(
                  id: 'mainLayout',
                  label: 'Main Layout',
                  config: const SuperLayoutConfig(
                    placements: {
                      SuperLayoutZone.center: ['pan-model-instance'],
                    },
                  ),
                  slots: [
                    BuilderSlot(
                      id: 'pan-model-instance',
                      label: 'panModel',
                      builder: (ctx) =>
                          SuperApp.of(ctx).registry!
                              .component('panModel')
                              .builder(ctx),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(SuperApp(router: router, registry: registry));
      await tester.pumpAndSettle();

      final mode = StyleEditScope.controllerOf(
        tester.element(find.byType(SuperPage)),
      )!;
      mode.value = true;
      await tester.pumpAndSettle();

      final panModelFinder = find.byWidgetPredicate(
        (w) => w is SuperLayout && w.label == 'panModel',
      );
      final actionFinder = find.byType(SuperAction);
      expect(
        screenRect(tester, panModelFinder),
        const Rect.fromLTWH(0, 0, 1280, 800),
      );

      // Right-click on the small action button inside panModel -> zooms in heavily.
      await tester.tap(actionFinder, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      final menuDialog = find.byKey(
        const ValueKey('editor-context-menu-dialog'),
      );
      expect(menuDialog, findsOneWidget);
      final zoomedInPanModel = screenRect(tester, panModelFinder);
      expect(zoomedInPanModel.width, greaterThan(1280 * 2.0));

      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(1, 1));
      addTearDown(mouse.removePointer);

      // Hover the full-screen component row `panModel` in the context menu:
      // must dezoom so the ENTIRE 1280x800 component fits inside the viewport
      // beside the context menu without staying stuck on the previous zoom.
      final panModelMenuRow = find.byKey(const ValueKey('style-menu-panModel'));
      await tester.ensureVisible(panModelMenuRow);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(panModelMenuRow));
      await tester.pumpAndSettle();

      final menuRect = screenRect(tester, menuDialog);
      final framedPanModel = screenRect(tester, panModelFinder);
      expect(framedPanModel.width, lessThan(1280));
      expect(framedPanModel.left, greaterThanOrEqualTo(0));
      expect(framedPanModel.top, greaterThanOrEqualTo(0));
      expect(framedPanModel.right, lessThanOrEqualTo(1280));
      expect(framedPanModel.bottom, lessThanOrEqualTo(800));
      expect(framedPanModel.overlaps(menuRect), isFalse);

      // Hover the outer `Fond` row wrapping SuperPage: also frames full page beside menu.
      final fondMenuRow = find.byKey(const ValueKey('style-menu-Fond'));
      await tester.ensureVisible(fondMenuRow);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(fondMenuRow));
      await tester.pumpAndSettle();

      final framedFondPage = screenRect(tester, panModelFinder);
      expect(framedFondPage.left, greaterThanOrEqualTo(0));
      expect(framedFondPage.right, lessThanOrEqualTo(1280));
      expect(framedFondPage.overlaps(screenRect(tester, menuDialog)), isFalse);

      // Hover back on the small action row -> zooms back in on the small action.
      final actionMenuRow = find.byKey(const ValueKey('style-menu-Action'));
      await tester.ensureVisible(actionMenuRow);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(actionMenuRow));
      await tester.pumpAndSettle();
      expect(screenRect(tester, panModelFinder).width, greaterThan(1280 * 2.0));

      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();

      // Also verify right-clicking directly on a large area while zoomed in:
      // menu open keeps the custom 1.5x zoom, hovering `panModel` dezooms to fit
      // the full component beside the menu, and closing restores the 1.5x zoom.
      EditorZoomScope.controllerOf(tester.element(find.byType(SuperPage)))!
          .resetZoom();
      await tester.pumpAndSettle();
      final slider = tester.widget<Slider>(
        find.byKey(const ValueKey('editor-zoom-slider')),
      );
      slider.onChanged!(1.5);
      await tester.pumpAndSettle();
      final customZoomedRect = screenRect(tester, panModelFinder);
      expect(customZoomedRect.width, closeTo(1280 * 1.5, 1.0));

      await tester.tapAt(
        const Offset(900, 400),
        buttons: kSecondaryMouseButton,
      );
      await tester.pumpAndSettle();
      expect(menuDialog, findsOneWidget);
      expect(screenRect(tester, panModelFinder), customZoomedRect);

      await tester.ensureVisible(panModelMenuRow);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(panModelMenuRow));
      await tester.pumpAndSettle();
      final hoveredLargeRect = screenRect(tester, panModelFinder);
      expect(hoveredLargeRect.width, lessThan(1280));
      expect(hoveredLargeRect.left, greaterThanOrEqualTo(0));
      expect(hoveredLargeRect.right, lessThanOrEqualTo(1280));
      expect(
        hoveredLargeRect.overlaps(screenRect(tester, menuDialog)),
        isFalse,
      );

      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();
      expect(
        screenRect(tester, panModelFinder),
        within(distance: 0.5, from: customZoomedRect),
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'pressing Escape in edit mode cancels automatic and manual zoom/pan back to normal while preserving selection and modal priority',
    (tester) async {
      await pumpPage(tester, twoSlots: true);
      final target = find.byKey(const ValueKey('zoom-target-content'));
      final second = find.byKey(const ValueKey('zoom-second-content'));
      final initialTargetRect = screenRect(tester, target);

      // 1. Auto-zoom on slot selection, then Escape restores 100% view and keeps selection.
      await selectTargetZone(tester);
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const ValueKey('slot-label-select-target')));
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value.last, 'Target');
      final zoomedTargetRect = screenRect(tester, target);
      expect(zoomedTargetRect.width, greaterThan(initialTargetRect.width));

      // Ctrl + Escape does not cancel zoom.
      await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), zoomedTargetRect);

      // Plain Escape animates back to normal (scale 1.0, Offset.zero) while keeping 'Target' selected.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 150));
      expect(
        screenRect(tester, target).width,
        lessThan(zoomedTargetRect.width),
      );
      expect(
        screenRect(tester, target).width,
        greaterThan(initialTargetRect.width),
      );
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), initialTargetRect);
      expect(find.text('100 %'), findsOneWidget);
      expect(LayoutSelection.path.value.last, 'Target');
      expect(
        tester
            .widget<Transform>(
              find.byKey(const ValueKey('editor-zoom-transform')),
            )
            .transform,
        Matrix4.identity(),
      );

      // Selecting another slot afterwards re-triggers automatic zoom normally.
      LayoutSelection.select(const [
        'Page',
        'Corps',
        'Zoom target',
        'Centre',
        'Second',
      ]);
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value.last, 'Second');
      expect(screenRect(tester, second).width, greaterThan(120));

      // Escape returns to normal again.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), initialTargetRect);

      // 2. Right-click pan at 100% scale: Escape also cancels pan offset back to zero.
      final panGesture = await tester.startGesture(
        const Offset(160, 120),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await panGesture.moveBy(const Offset(70, 45));
      await tester.pumpAndSettle();
      await panGesture.up();
      await tester.pumpAndSettle();
      expect(
        screenRect(tester, target).topLeft,
        initialTargetRect.topLeft + const Offset(70, 45),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), initialTargetRect);

      // 3. Manual zoom + open number popup / context menu / editor dialog:
      // Escape closes the active popup or dialog first, then resets zoom on the next Escape.
      tester
          .widget<Slider>(find.byKey(const ValueKey('editor-zoom-slider')))
          .onChanged!(2.0);
      await tester.pumpAndSettle();
      final manualZoomRect = screenRect(tester, target);
      expect(manualZoomRect.width, greaterThan(initialTargetRect.width));

      // Number field popup cancels without resetting the 200% zoom.
      await tester.tap(find.byKey(const ValueKey('editor-zoom-percentage')));
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsOneWidget);
      await tester.enterText(find.byType(TextField), '300');
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(find.byType(TextField), findsNothing);
      expect(screenRect(tester, target), manualZoomRect);

      // Right-click context menu closes on first Escape, second Escape resets zoom.
      await tester.tap(second, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('editor-context-menu-dialog')),
        findsOneWidget,
      );
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        find.byKey(const ValueKey('editor-context-menu-dialog')),
        findsNothing,
      );
      expect(
        screenRect(tester, second).width,
        greaterThan(120),
      );

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(screenRect(tester, target), initialTargetRect);
      expect(
        LayoutSelection.path.value,
        ['Page', 'Corps', 'Zoom target', 'Centre', 'Second'],
      );

      // 4. When no zoom/pan reset is needed, Escape steps up the selection
      // hierarchy (component -> zone -> layout -> empty) without re-zooming.
      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        LayoutSelection.path.value,
        ['Page', 'Corps', 'Zoom target', 'Centre'],
      );
      expect(screenRect(tester, target), initialTargetRect);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(
        LayoutSelection.path.value,
        ['Page', 'Corps', 'Zoom target'],
      );
      expect(screenRect(tester, target), initialTargetRect);

      await tester.sendKeyEvent(LogicalKeyboardKey.escape);
      await tester.pumpAndSettle();
      expect(LayoutSelection.path.value, isEmpty);
      expect(screenRect(tester, target), initialTargetRect);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'zooming and panning isolate content with RepaintBoundary without rebuilding non-outlined children',
    (tester) async {
      var childBuilds = 0;
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => SuperPage(
              maxAutoZoomExtent: 1000,
              child: EditorSlot(
                id: 'counted-slot',
                label: 'Counted',
                child: Builder(
                  builder: (_) {
                    childBuilds++;
                    return const SizedBox(
                      key: ValueKey('zoom-counted-content'),
                      width: 200,
                      height: 120,
                      child: ColoredBox(color: Colors.amber),
                    );
                  },
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(SuperApp(router: router));
      await tester.pumpAndSettle();

      final mode = StyleEditScope.controllerOf(
        tester.element(find.byType(SuperPage)),
      )!;
      mode.value = true;
      await tester.pumpAndSettle();

      expect(
        find.descendant(
          of: find.byKey(const ValueKey('editor-zoom-transform')),
          matching: find.byType(RepaintBoundary),
        ),
        findsWidgets,
      );

      final buildsAfterEditEnter = childBuilds;

      tester
          .widget<Slider>(find.byKey(const ValueKey('editor-zoom-slider')))
          .onChanged!(2.0);
      await tester.pumpAndSettle();

      final panGesture = await tester.startGesture(
        const Offset(160, 120),
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await panGesture.moveBy(const Offset(50, 30));
      await tester.pumpAndSettle();
      await panGesture.up();
      await tester.pumpAndSettle();

      expect(childBuilds, buildsAfterEditEnter);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'EditorSlot wrapping SuperPage and controllerOf during build never call visitChildElements during build',
    (tester) async {
      final ready = ValueNotifier<bool>(false);
      addTearDown(ready.dispose);

      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => _BuildTimeControllerProbe(
              child: EditableSurface(
                label: 'Outer background',
                decorate: false,
                child: SuperPage(
                  child: const SizedBox.expand(),
                ),
              ),
            ),
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        ValueListenableBuilder<bool>(
          valueListenable: ready,
          builder: (context, isReady, _) {
            if (!isReady) {
              return const MaterialApp(
                home: Scaffold(body: Center(child: CircularProgressIndicator())),
              );
            }
            return SuperApp(router: router);
          },
        ),
      );
      await tester.pump();

      // Transitioning from loading to SuperApp mounts EditableSurface (above SuperPage)
      // inside buildScope; neither EditorSlot nor controllerOf may throw.
      ready.value = true;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // Toggling edit mode on and off swaps _EditorSlotPaintHost and
      // _StandaloneAiHighlightHost on the outer EditableSurface during build.
      final mode = StyleEditScope.controllerOf(
        tester.element(find.byType(SuperPage)),
      )!;
      mode.value = true;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      mode.value = false;
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'context menu, pinned menu, and editor dialog inside ShellRoute SuperScaffold stay unscaled and avoid divider yoyo',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(1280, 800));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      addTearDown(EditorSlotState.closePinnedMenu);

      final router = GoRouter(
        initialLocation: '/child',
        routes: [
          ShellRoute(
            builder: (context, state, child) => SuperShellScope(
              shellId: 'shell-main',
              child: SuperScaffold(
                id: 'shell-main',
                label: 'Shell',
                outlet: child,
                pageConfig: ScaffoldPageConfig(
                  placements: const {
                    ScaffoldPageRegion.body: ['scaffold:outlet'],
                  },
                ),
              ),
            ),
            routes: [
              GoRoute(
                path: '/child',
                builder: (context, state) => SuperLayout(
                  id: 'child-layout',
                  label: 'Child Layout',
                  config: const SuperLayoutConfig(
                    north: false,
                    south: false,
                    west: false,
                    east: false,
                    zoneFlows: {
                      SuperLayoutZone.center: ZoneFlowConfig(
                        expandSlots: false,
                        crossAxisAlignment: CrossAxisAlignment.start,
                      ),
                    },
                    placements: {
                      SuperLayoutZone.center: ['leaf-action'],
                    },
                    slotPreferredSizes: {'leaf-action': Size(90, 36)},
                  ),
                  slots: [
                    BuilderSlot(
                      id: 'leaf-action',
                      label: 'LeafAction',
                      builder: (_) => const SuperAction(
                        id: 'leaf-action',
                        config: SuperActionConfig(label: 'Go'),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ],
      );
      addTearDown(router.dispose);

      await tester.pumpWidget(
        SuperApp(
          router: router,
          fontManager: DynamicFontManager(
            useDefaultCacheDirectory: false,
            autoDownloadEnabled: false,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final mode = StyleEditScope.controllerOf(
        tester.element(find.byType(SuperScaffold)),
      )!;
      mode.value = true;
      await tester.pumpAndSettle();

      final actionFinder = find.byType(SuperAction);
      final layoutFinder = find.byWidgetPredicate(
        (w) => w is SuperLayout && w.id == 'child-layout',
      );
      expect(screenRect(tester, layoutFinder).size, const Size(1280, 800));

      // Right-click the small action inside ShellRoute's nested Navigator:
      // page zooms in, while the context menu mounts outside EditorZoom at 1:1.
      await tester.tap(actionFinder, buttons: kSecondaryMouseButton);
      await tester.pumpAndSettle();

      final menuFinder = find.byKey(
        const ValueKey('editor-context-menu-dialog'),
      );
      expect(menuFinder, findsOneWidget);
      expect(
        find.ancestor(of: menuFinder, matching: find.byType(EditorZoom)),
        findsNothing,
      );
      final initialMenuRect = screenRect(tester, menuFinder);
      expect(initialMenuRect.size, tester.getSize(menuFinder));
      expect(screenRect(tester, layoutFinder).width, greaterThan(1280 * 2.0));

      // Hovering rows in the context menu zooms/dezooms the page without
      // scaling or shifting the context menu itself.
      final mouse = await tester.createGesture(kind: PointerDeviceKind.mouse);
      await mouse.addPointer(location: const Offset(1, 1));
      addTearDown(mouse.removePointer);

      final layoutRow = find.byKey(const ValueKey('style-menu-Child Layout'));
      await tester.ensureVisible(layoutRow);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(layoutRow));
      await tester.pumpAndSettle();

      expect(screenRect(tester, layoutFinder).width, lessThan(1280));
      expect(screenRect(tester, menuFinder), initialMenuRect);
      expect(screenRect(tester, menuFinder).size, tester.getSize(menuFinder));

      final actionRow = find.byKey(const ValueKey('style-menu-Action'));
      await tester.ensureVisible(actionRow);
      await tester.pumpAndSettle();
      await mouse.moveTo(tester.getCenter(actionRow));
      await tester.pumpAndSettle();

      expect(screenRect(tester, layoutFinder).width, greaterThan(1280 * 2.0));
      expect(screenRect(tester, menuFinder), initialMenuRect);

      // Pin the menu: stays outside EditorZoom at 1:1, and crossing a
      // PopupMenuDivider between two rows does not clear highlightedTarget.
      await tester.tap(find.byKey(const ValueKey('editor-context-menu-pin')));
      await tester.pumpAndSettle();
      expect(EditorSlotState.isMenuPinned, isTrue);
      expect(
        find.ancestor(of: menuFinder, matching: find.byType(EditorZoom)),
        findsNothing,
      );
      final pinnedRect = screenRect(tester, menuFinder);
      expect(pinnedRect.size, tester.getSize(menuFinder));

      final actionRowRect = screenRect(tester, actionRow);
      final layoutRowRect = screenRect(tester, layoutRow);
      await mouse.moveTo(actionRowRect.center);
      await tester.pump();
      final highlightedOnAction = EditorSlotState.highlightedTarget.value;
      expect(highlightedOnAction, isNotNull);

      // Move onto the PopupMenuDivider gap between Action and Child Layout.
      final dividerMidY = (actionRowRect.bottom + layoutRowRect.top) / 2;
      await mouse.moveTo(Offset(actionRowRect.center.dx, dividerMidY));
      await tester.pump();
      expect(EditorSlotState.highlightedTarget.value, isNotNull);

      await tester.tap(find.byKey(const ValueKey('editor-context-menu-close')));
      await tester.pumpAndSettle();
      expect(EditorSlotState.isMenuPinned, isFalse);

      // Opening an editor dialog from inside ShellRoute also stays unscaled.
      showEditorDialog<void>(
        context: tester.element(actionFinder),
        target: tester.element(actionFinder),
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Shell dialog'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Fermer'),
            ),
          ],
        ),
      );
      await tester.pumpAndSettle();

      final dialogPanel = find.byKey(const ValueKey('editor-dialog-panel'));
      expect(dialogPanel, findsOneWidget);
      expect(
        find.ancestor(of: dialogPanel, matching: find.byType(EditorZoom)),
        findsNothing,
      );
      expect(screenRect(tester, dialogPanel).size, tester.getSize(dialogPanel));

      await tester.tap(find.text('Fermer'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );
}

class _BuildTimeControllerProbe extends StatefulWidget {
  const _BuildTimeControllerProbe({required this.child});

  final Widget child;

  @override
  State<_BuildTimeControllerProbe> createState() =>
      _BuildTimeControllerProbeState();
}

class _BuildTimeControllerProbeState extends State<_BuildTimeControllerProbe> {
  @override
  void initState() {
    super.initState();
    EditorZoomScope.controllerOf(context);
  }

  @override
  Widget build(BuildContext context) {
    EditorZoomScope.controllerOf(context);
    return widget.child;
  }
}

Widget _target(BuildContext context) =>
    const ColoredBox(key: ValueKey('zoom-target-content'), color: Colors.blue);

Widget _second(BuildContext context) =>
    const ColoredBox(key: ValueKey('zoom-second-content'), color: Colors.green);

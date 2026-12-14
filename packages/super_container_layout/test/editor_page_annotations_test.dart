import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:super_container_layout/super_container_layout.dart';
import 'package:super_container_layout/widgets/editing/overlay/editor_overlay.dart';

Widget _host(
  EditorPageAnnotationsController controller, {
  Size size = const Size(300, 180),
  VoidCallback? onTap,
}) => MaterialApp(
  home: Scaffold(
    body: EditorPageAnnotationsScope(
      controller: controller,
      child: Center(
        child: SizedBox.fromSize(
          size: size,
          child: EditorPageAnnotationSurface(
            controller: controller,
            child: Stack(
              fit: StackFit.expand,
              children: [
                GestureDetector(
                  onTap: onTap,
                  child: const ColoredBox(color: Colors.white),
                ),
                const Positioned(
                  left: 100,
                  top: 60,
                  width: 40,
                  height: 40,
                  child: EditorOverlayVisibility(
                    child: EditorAnnotationCaptureExclusion(
                      child: ColoredBox(color: Colors.green),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    ),
  ),
);

Future<void> _draw(
  WidgetTester tester, {
  LogicalKeyboardKey alt = LogicalKeyboardKey.altLeft,
  Offset start = const Offset(20, 30),
  Offset end = const Offset(180, 30),
}) async {
  final origin = tester.getTopLeft(find.byType(EditorPageAnnotationSurface));
  await tester.sendKeyDownEvent(alt);
  await tester.pump();
  final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
  await pointer.down(origin + start);
  await pointer.moveTo(origin + end);
  await pointer.up();
  await tester.sendKeyUpEvent(alt);
  await tester.pump();
}

Future<ui.Image> _capture(
  WidgetTester tester,
  EditorPageAnnotationsController controller,
) async {
  ui.Image? image;
  await tester.runAsync(() async {
    final future = controller.capture();
    await tester.pump();
    final attachment = await future;
    expect(attachment.mimeType, 'image/png');
    final codec = await ui.instantiateImageCodec(attachment.bytes);
    try {
      image = (await codec.getNextFrame()).image;
    } finally {
      codec.dispose();
    }
  });
  return image!;
}

Future<List<int>> _pixel(ui.Image image, int x, int y) async {
  final data = await image.toByteData(format: ui.ImageByteFormat.rawRgba);
  final offset = (y * image.width + x) * 4;
  return data!.buffer.asUint8List(data.offsetInBytes + offset, 4).toList();
}

void main() {
  testWidgets('capture clips an overflowing responsive page to its visible viewport',
      (tester) async {
    final controller = EditorPageAnnotationsController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 100,
              height: 100,
              child: ClipRect(
                child: OverflowBox(
                  alignment: Alignment.topLeft,
                  minWidth: 300,
                  maxWidth: 300,
                  minHeight: 180,
                  maxHeight: 180,
                  child: EditorPageAnnotationSurface(
                    controller: controller,
                    child: const ColoredBox(color: Colors.white),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    final image = await _capture(tester, controller);
    addTearDown(image.dispose);
    expect((image.width, image.height), (100, 100));
  });

  testWidgets('PNG resolution is capped at 1600 and remount clears annotations',
      (tester) async {
    tester.view.physicalSize = const Size(2400, 1400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final controller = EditorPageAnnotationsController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(controller, size: const Size(2400, 1200)));
    await _draw(tester);
    final image = await _capture(tester, controller);
    addTearDown(image.dispose);
    expect((image.width, image.height), (1600, 800));
    expect(controller.hasAnnotations, isTrue);
    await tester.pumpWidget(const SizedBox());
    await tester.pumpWidget(_host(controller));
    expect(controller.hasAnnotations, isFalse);
  });

  testWidgets('Alt draws red pixels, captures only page and excludes tools', (
    tester,
  ) async {
    final controller = EditorPageAnnotationsController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(controller));
    await _draw(tester);
    expect(controller.hasAnnotations, isTrue);
    final image = await _capture(tester, controller);
    addTearDown(image.dispose);
    expect((image.width, image.height), (300, 180));
    await tester.runAsync(() async {
      expect(await _pixel(image, 80, 30), [255, 0, 0, 255]);
      expect(await _pixel(image, 110, 70), [255, 255, 255, 255]);
    });
    await tester.pump();
    expect(controller.isCapturing, isFalse);
    final toolOpacity = tester.widget<Opacity>(
      find.descendant(
        of: find.byType(EditorAnnotationCaptureExclusion).last,
        matching: find.byType(Opacity),
      ),
    );
    expect(toolOpacity.opacity, 1);
  });

  testWidgets('Alt right, undo and clear are independent of normal clicks', (
    tester,
  ) async {
    final controller = EditorPageAnnotationsController();
    addTearDown(controller.dispose);
    var taps = 0;
    await tester.pumpWidget(_host(controller, onTap: () => taps++));
    final origin = tester.getTopLeft(find.byType(EditorPageAnnotationSurface));
    await tester.tapAt(origin + const Offset(30, 40));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await tester.tapAt(origin + const Offset(30, 40));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    expect(taps, 2);
    expect(controller.hasAnnotations, isFalse);
    await _draw(tester);
    await _draw(
      tester,
      alt: LogicalKeyboardKey.altRight,
      start: const Offset(20, 90),
      end: const Offset(180, 90),
    );
    expect(taps, 2);
    controller.undo();
    final image = await _capture(tester, controller);
    addTearDown(image.dispose);
    await tester.runAsync(() async {
      expect(await _pixel(image, 80, 30), [255, 0, 0, 255]);
      expect(await _pixel(image, 80, 90), [255, 255, 255, 255]);
    });
    controller.clear();
    expect(controller.hasAnnotations, isFalse);
  });

  testWidgets('releasing Alt stops a stroke until a new left press', (
    tester,
  ) async {
    final controller = EditorPageAnnotationsController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(controller));
    final origin = tester.getTopLeft(find.byType(EditorPageAnnotationSurface));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.down(origin + const Offset(20, 30));
    await pointer.moveTo(origin + const Offset(80, 30));
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await pointer.moveTo(origin + const Offset(180, 30));
    await pointer.up();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    final image = await _capture(tester, controller);
    addTearDown(image.dispose);
    await tester.runAsync(() async {
      expect(await _pixel(image, 50, 30), [255, 0, 0, 255]);
      expect(await _pixel(image, 150, 30), [255, 255, 255, 255]);
    });
  });

  testWidgets('cancel, resize and reset do not retain an active stroke', (
    tester,
  ) async {
    final controller = EditorPageAnnotationsController();
    addTearDown(controller.dispose);
    await tester.pumpWidget(_host(controller));
    final origin = tester.getTopLeft(find.byType(EditorPageAnnotationSurface));
    await tester.sendKeyDownEvent(LogicalKeyboardKey.altLeft);
    await tester.pump();
    final pointer = await tester.createGesture(kind: PointerDeviceKind.mouse);
    await pointer.down(origin + const Offset(20, 30));
    await pointer.moveTo(origin + const Offset(80, 30));
    await pointer.cancel();
    await tester.sendKeyUpEvent(LogicalKeyboardKey.altLeft);
    expect(controller.hasAnnotations, isTrue);
    await tester.pumpWidget(_host(controller, size: const Size(320, 180)));
    await tester.pump();
    expect(controller.hasAnnotations, isFalse);
    await _draw(tester);
    controller.reset();
    expect(controller.hasAnnotations, isFalse);
    await _draw(tester);
    expect(controller.hasAnnotations, isTrue);
  });

  testWidgets(
    'right mouse does not draw; capture rejects stale and concurrent work',
    (tester) async {
      final controller = EditorPageAnnotationsController();
      addTearDown(controller.dispose);
      await tester.pumpWidget(_host(controller));
      final origin = tester.getTopLeft(
        find.byType(EditorPageAnnotationSurface),
      );
      final pointer = await tester.createGesture(
        kind: PointerDeviceKind.mouse,
        buttons: kSecondaryMouseButton,
      );
      await pointer.down(origin + const Offset(30, 30));
      await pointer.up();
      expect(controller.hasAnnotations, isFalse);
      await tester.runAsync(() async {
        final first = controller.capture();
        final stale = expectLater(first, throwsStateError);
        await expectLater(controller.capture(), throwsStateError);
        controller.reset();
        await tester.pump();
        await stale;
      });
      expect(controller.isCapturing, isFalse);
      await tester.pumpWidget(const SizedBox());
      await expectLater(controller.capture(), throwsStateError);
    },
  );
}

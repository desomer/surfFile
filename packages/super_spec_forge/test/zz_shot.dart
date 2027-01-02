import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
bool _fonts = false;
Future<void> shot(WidgetTester tester, String name) async {
  await tester.runAsync(() async {
    if (!_fonts) {
      for (final (f, p) in [
        ('Roboto', r'C:\Windows\Fonts\segoeui.ttf'),
        ('monospace', r'C:\Windows\Fonts\consola.ttf'),
        ('MaterialIcons', r'C:\dev\src\flutter\bin\cache\artifacts\material_fonts\materialicons-regular.otf'),
      ]) {
        final b = await File(p).readAsBytes();
        await (FontLoader(f)..addFont(Future.value(ByteData.sublistView(b)))).load();
      }
      _fonts = true;
    }
  });
  await tester.pumpAndSettle();
  await tester.runAsync(() async {
    final v = tester.binding.renderViews.first;
    final r = v.flutterView.devicePixelRatio; final img = await (v.debugLayer! as OffsetLayer).toImage(Offset.zero & (v.size * r), pixelRatio: 1 / r);
    final d = await img.toByteData(format: ui.ImageByteFormat.png);
    File('C:/Users/gauth/AppData/Local/Temp/claude/s/505090732742/scratchpad/zz_$name.png').writeAsBytesSync(d!.buffer.asUint8List());
  });
}

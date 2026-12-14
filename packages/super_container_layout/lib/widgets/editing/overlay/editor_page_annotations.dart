/// Dessin temporaire sur le viewport et capture PNG locale pour le chat Vibe.
/// Les annotations restent indépendantes de l'apparence et de son historique.
library;

import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../../ai/vibe_chat_attachment.dart';

/// État local des traits et de la capture d'une instance de SuperApp.
class EditorPageAnnotationsController extends ChangeNotifier {
  final _strokes = <List<Offset>>[];
  List<Offset>? _current;
  Future<VibeChatAttachment> Function()? _capture;
  bool _capturing = false;
  int _revision = 0;
  bool _disposed = false;

  /// Indique si au moins un trait peut être annulé ou effacé.
  bool get hasAnnotations => _strokes.isNotEmpty;

  /// Indique si les outils doivent être exclus du rendu de capture.
  bool get isCapturing => _capturing;

  /// Indique si une surface de page est actuellement montée.
  bool get hasSurface => _capture != null;

  void _start(Offset point) {
    _current = <Offset>[point];
    _strokes.add(_current!);
    notifyListeners();
  }

  void _move(Offset point) {
    final current = _current;
    if (current == null || (current.last - point).distance < 1) return;
    current.add(point);
    notifyListeners();
  }

  void _finish() => _current = null;

  /// Annule le dernier trait sans toucher à l'historique de mise en page.
  void undo() {
    if (_capturing || _strokes.isEmpty) return;
    _finish();
    _strokes.removeLast();
    notifyListeners();
  }

  /// Efface les traits temporaires.
  void clear() {
    if (_capturing) return;
    reset();
  }

  /// Invalide la capture et les traits lors d'un changement de page ou de taille.
  void reset() {
    _invalidate();
    notifyListeners();
  }

  void _invalidate() {
    _revision++;
    _finish();
    _strokes.clear();
  }

  void _resetAfterLayout() {
    _invalidate();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  /// Capture la page annotée sans envoyer de message à l'IA.
  Future<VibeChatAttachment> capture() async {
    if (_capturing) throw StateError('Une capture est déjà en cours.');
    final capture = _capture;
    if (capture == null) throw StateError('Aucune page visible à capturer.');
    final revision = _revision;
    _finish();
    _capturing = true;
    notifyListeners();
    try {
      final attachment = await capture();
      if (_disposed || revision != _revision || !identical(capture, _capture)) {
        throw StateError('La page a changé pendant la capture. Réessayez.');
      }
      if (attachment.bytes.length > VibeChatAttachment.maxFileSizeBytes) {
        throw const FormatException('La capture dépasse la limite de 20 Mo.');
      }
      return attachment;
    } finally {
      _capturing = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _capture = null;
    super.dispose();
  }
}

/// Partage les annotations entre la page, ses outils et le chat flottant.
class EditorPageAnnotationsScope
    extends InheritedNotifier<EditorPageAnnotationsController> {
  /// Fournit le contrôleur local à l'ensemble de la coquille applicative.
  const EditorPageAnnotationsScope({
    required EditorPageAnnotationsController controller,
    required super.child,
    super.key,
  }) : super(notifier: controller);

  /// Retourne les annotations de l'application la plus proche.
  static EditorPageAnnotationsController? maybeOf(BuildContext context) =>
      context
          .dependOnInheritedWidgetOfExactType<EditorPageAnnotationsScope>()
          ?.notifier;
}

/// Masque uniquement la peinture des outils pendant une capture de page.
class EditorAnnotationCaptureExclusion extends StatelessWidget {
  /// Conserve le montage et la géométrie de l'outil exclu.
  const EditorAnnotationCaptureExclusion({required this.child, super.key});

  /// Outil d'édition qui ne doit pas apparaître dans le PNG.
  final Widget child;

  @override
  Widget build(BuildContext context) => Opacity(
    opacity: EditorPageAnnotationsScope.maybeOf(context)?.isCapturing == true
        ? 0
        : 1,
    child: child,
  );
}

/// Surface de dessin Alt + bouton gauche dans les coordonnées du viewport.
class EditorPageAnnotationSurface extends StatefulWidget {
  /// Enveloppe le rendu de page, à l'intérieur du cadre responsive.
  const EditorPageAnnotationSurface({
    required this.controller,
    required this.child,
    super.key,
  });

  /// Contrôleur possédé par l'application hôte.
  final EditorPageAnnotationsController controller;

  /// Page affichée, avec son fond.
  final Widget child;

  @override
  State<EditorPageAnnotationSurface> createState() =>
      _EditorPageAnnotationSurfaceState();
}

class _EditorPageAnnotationSurfaceState
    extends State<EditorPageAnnotationSurface>
    with WidgetsBindingObserver {
  final _boundaryKey = GlobalKey();
  late final Future<VibeChatAttachment> Function() _captureCallback = _capture;
  Size? _size;
  int? _pointer;
  bool _alt = false;

  bool get _drawingModifier =>
      HardwareKeyboard.instance.isAltPressed &&
      !HardwareKeyboard.instance.isControlPressed &&
      !HardwareKeyboard.instance.isShiftPressed &&
      !HardwareKeyboard.instance.isMetaPressed;

  @override
  void initState() {
    super.initState();
    widget.controller._capture = _captureCallback;
    widget.controller._resetAfterLayout();
    _alt = _drawingModifier;
    HardwareKeyboard.instance.addHandler(_onKey);
    WidgetsBinding.instance.addObserver(this);
  }

  @override
  void didUpdateWidget(EditorPageAnnotationSurface oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller._capture = null;
      widget.controller._capture = _captureCallback;
      _pointer = null;
    }
  }

  bool _onKey(KeyEvent event) {
    final alt = _drawingModifier;
    if (!alt) _finish();
    if (mounted && _alt != alt) setState(() => _alt = alt);
    return false;
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state != AppLifecycleState.resumed) {
      _finish();
      if (mounted) setState(() => _alt = false);
    }
  }

  @override
  void didChangeViewFocus(ui.ViewFocusEvent event) {
    if (event.viewId == View.of(context).viewId &&
        event.state == ui.ViewFocusState.unfocused) {
      _finish();
      if (mounted) setState(() => _alt = false);
    }
  }

  void _finish() {
    _pointer = null;
    widget.controller._finish();
  }

  void _down(PointerDownEvent event) {
    if (!_drawingModifier ||
        event.kind != PointerDeviceKind.mouse ||
        event.buttons != kPrimaryMouseButton ||
        widget.controller.isCapturing ||
        _pointer != null) {
      return;
    }
    _pointer = event.pointer;
    widget.controller._start(event.localPosition);
  }

  void _move(PointerMoveEvent event) {
    if (_pointer != event.pointer) return;
    if (!_drawingModifier ||
        event.buttons != kPrimaryMouseButton ||
        !(Offset.zero & (_size ?? Size.zero)).contains(event.localPosition) ||
        widget.controller._current == null) {
      _finish();
      return;
    }
    widget.controller._move(event.localPosition);
  }

  void _up(PointerEvent event) {
    if (_pointer == event.pointer) _finish();
  }

  Future<VibeChatAttachment> _capture() async {
    WidgetsBinding.instance.ensureVisualUpdate();
    await WidgetsBinding.instance.endOfFrame.timeout(
      const Duration(seconds: 2),
    );
    if (!mounted) throw StateError('La page à capturer a été fermée.');
    final boundary = _boundaryKey.currentContext?.findRenderObject();
    if (boundary is! RenderRepaintBoundary ||
        !boundary.attached ||
        !boundary.hasSize ||
        boundary.size.isEmpty ||
        boundary.debugNeedsPaint) {
      throw StateError('La page n’est pas encore prête à être capturée.');
    }
    var visible = Offset.zero & boundary.size;
    RenderObject? ancestor = boundary.parent;
    while (ancestor != null) {
      if (ancestor is RenderClipRect && ancestor.hasSize) {
        final topLeft = boundary.globalToLocal(
          ancestor.localToGlobal(Offset.zero),
        );
        visible = visible.intersect(topLeft & ancestor.size);
      }
      ancestor = ancestor.parent;
    }
    if (visible.isEmpty) {
      throw StateError('La page est hors du viewport visible.');
    }
    final ratio = math.min(
      1.0,
      1600 / math.max(boundary.size.width, boundary.size.height),
    );
    final fullImage = await boundary.toImage(pixelRatio: ratio);
    ui.Image image = fullImage;
    try {
      if (visible != (Offset.zero & boundary.size)) {
        final recorder = ui.PictureRecorder();
        Canvas(recorder)
            .drawImage(fullImage, -visible.topLeft * ratio, Paint());
        final picture = recorder.endRecording();
        try {
          image = await picture.toImage(
            math.max(1, (visible.width * ratio).ceil()),
            math.max(1, (visible.height * ratio).ceil()),
          );
        } finally {
          picture.dispose();
        }
      }
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      if (data == null || data.lengthInBytes == 0) {
        throw StateError('Impossible d’encoder la capture PNG.');
      }
      return VibeChatAttachment.image(
        name: 'page_annotee.png',
        mimeType: 'image/png',
        bytes: data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes),
      );
    } finally {
      if (!identical(image, fullImage)) image.dispose();
      fullImage.dispose();
    }
  }

  @override
  void dispose() {
    HardwareKeyboard.instance.removeHandler(_onKey);
    WidgetsBinding.instance.removeObserver(this);
    _finish();
    if (identical(widget.controller._capture, _captureCallback)) {
      widget.controller._capture = null;
      if (!widget.controller._disposed) widget.controller._resetAfterLayout();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, constraints) {
      final size = constraints.biggest;
      if (_size != size) {
        final hadSize = _size != null;
        _size = size;
        _finish();
        if (hadSize) {
          widget.controller._resetAfterLayout();
        }
      }
      return RepaintBoundary(
        key: _boundaryKey,
        child: ClipRect(
          child: Stack(
            fit: StackFit.expand,
            children: [
              widget.child,
              ListenableBuilder(
                listenable: widget.controller,
                builder: (context, _) => IgnorePointer(
                  ignoring: !_alt || widget.controller.isCapturing,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.precise,
                    child: Listener(
                      key: const ValueKey('editor-page-annotation-layer'),
                      behavior: HitTestBehavior.opaque,
                      onPointerDown: _down,
                      onPointerMove: _move,
                      onPointerUp: _up,
                      onPointerCancel: _up,
                      child: CustomPaint(
                        painter: _AnnotationPainter(widget.controller),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}

class _AnnotationPainter extends CustomPainter {
  _AnnotationPainter(this.controller) : super(repaint: controller);

  final EditorPageAnnotationsController controller;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = const Color(0xFFFF0000)
      ..strokeWidth = 3
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in controller._strokes) {
      if (stroke.length == 1) {
        canvas.drawPoints(ui.PointMode.points, stroke, paint);
      } else {
        final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
        for (final point in stroke.skip(1)) {
          path.lineTo(point.dx, point.dy);
        }
        canvas.drawPath(path, paint);
      }
    }
  }

  @override
  bool shouldRepaint(_AnnotationPainter oldDelegate) =>
      oldDelegate.controller != controller;
}

import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../core/geometry.dart';
import '../core/theme.dart';
import 'cad_painter.dart';
import 'editor_controller.dart';

enum _GestureMode { none, draw, move, navigate }

/// Área de desenho com os gestos do app:
/// - um dedo, caneta ou mouse: desenha, seleciona e arrasta objetos;
/// - dois dedos: zoom e deslocamento da vista;
/// - roda do mouse: zoom no ponto do cursor;
/// - ferramenta Mover: arrasta a vista com um dedo ou mouse.
class CadCanvas extends StatefulWidget {
  const CadCanvas({super.key, required this.controller});

  final EditorController controller;

  @override
  State<CadCanvas> createState() => _CadCanvasState();
}

class _CadCanvasState extends State<CadCanvas> {
  EditorController get _c => widget.controller;

  bool _fitted = false;
  _GestureMode _mode = _GestureMode.none;
  int _lastPointerCount = 0;
  double _lastScale = 1;

  void _onTapUp(TapUpDetails details) {
    if (_c.tool != Tool.select) return;
    final hit = _c.hitAt(_c.toWorld(details.localPosition));
    _c.select(hit?.id);
  }

  void _onScaleStart(ScaleStartDetails details) {
    _lastPointerCount = details.pointerCount;
    _lastScale = 1;
    final world = _c.toWorld(details.localFocalPoint);

    if (details.pointerCount > 1) {
      _mode = _GestureMode.navigate;
      return;
    }

    switch (_c.tool) {
      case Tool.select:
        final hit = _c.hitAt(world);
        if (hit != null) {
          _c.select(hit.id);
          _c.beginMove();
          _mode = _GestureMode.move;
        } else {
          _mode = _GestureMode.navigate; // arrastar o fundo move a vista
        }
      case Tool.line || Tool.rect || Tool.circle:
        _c.startDraw(world);
        _mode = _GestureMode.draw;
      case Tool.pan:
        _mode = _GestureMode.navigate;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    // Um segundo dedo encosta: cancela o desenho e passa a navegar.
    if (details.pointerCount != _lastPointerCount) {
      if (details.pointerCount > 1) {
        if (_mode == _GestureMode.draw) _c.cancelDraw();
        if (_mode == _GestureMode.move) _c.endMove();
        _mode = _GestureMode.navigate;
      }
      _lastPointerCount = details.pointerCount;
      _lastScale = details.scale;
    }

    switch (_mode) {
      case _GestureMode.draw:
        _c.updateDraw(_c.toWorld(details.localFocalPoint));
      case _GestureMode.move:
        final d = details.focalPointDelta;
        _c.moveSelected(Vec2(d.dx / _c.scale, d.dy / _c.scale));
      case _GestureMode.navigate:
        _c.panBy(details.focalPointDelta);
        if (details.pointerCount > 1 && _lastScale != 0) {
          final factor = details.scale / _lastScale;
          _lastScale = details.scale;
          if (factor != 1) _c.zoomAt(details.localFocalPoint, factor);
        }
      case _GestureMode.none:
        break;
    }
  }

  void _onScaleEnd(ScaleEndDetails details) {
    switch (_mode) {
      case _GestureMode.draw:
        _c.endDraw();
      case _GestureMode.move:
        _c.endMove();
      case _GestureMode.navigate || _GestureMode.none:
        break;
    }
    _mode = _GestureMode.none;
  }

  void _onPointerSignal(PointerSignalEvent event) {
    if (event is! PointerScrollEvent) return;
    GestureBinding.instance.pointerSignalResolver.register(event, (resolved) {
      final scroll = resolved as PointerScrollEvent;
      _c.zoomAt(scroll.localPosition, math.exp(-scroll.scrollDelta.dy / 300));
    });
  }

  MouseCursor get _cursor => switch (_c.tool) {
        Tool.select => SystemMouseCursors.basic,
        Tool.pan => SystemMouseCursors.grab,
        _ => SystemMouseCursors.precise,
      };

  @override
  Widget build(BuildContext context) {
    final colors = CadColors.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        _c.viewSize = box.biggest;
        if (!_fitted && box.maxWidth > 0 && box.maxHeight > 0) {
          _fitted = true;
          final size = box.biggest;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _c.fit(size);
          });
        }
        return ListenableBuilder(
          listenable: _c,
          builder: (context, _) => Listener(
            onPointerSignal: _onPointerSignal,
            child: MouseRegion(
              cursor: _cursor,
              onHover: (e) => _c.setCursor(_c.toWorld(e.localPosition)),
              onExit: (_) => _c.setCursor(null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _onTapUp,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                onScaleEnd: _onScaleEnd,
                child: ClipRect(
                  child: CustomPaint(
                    painter: CadPainter(controller: _c, colors: colors),
                    child: const SizedBox.expand(),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}

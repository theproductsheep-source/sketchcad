import 'dart:math' as math;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../core/geometry.dart';
import '../core/theme.dart';
import '../ui/adaptive.dart';
import 'cad_painter.dart';
import 'editor_controller.dart';

enum _GestureMode { none, draw, move, handle, marquee, navigate, place, perspective }

/// Área de desenho com os gestos do app:
/// - um dedo, caneta ou mouse: desenha (por cliques ou arrastando), seleciona,
///   arrasta objetos e alças;
/// - arrastar numa área vazia (ferramenta Seleção): caixa de seleção;
/// - dois dedos: zoom e deslocamento da vista;
/// - roda do mouse: zoom no ponto do cursor;
/// - botão do meio do mouse ou ferramenta Mover: arrasta a vista.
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

  // Posição onde o primeiro dedo/mouse encostou, antes do limite de arrasto.
  Offset? _downPos;
  int _pointers = 0;
  int _downButtons = 0;
  bool _middlePan = false;
  bool _overHandle = false;
  bool _brushing = false;
  Offset _lastFocal = Offset.zero;

  /// Arrasto menor que isto (px) ao desenhar é um clique com a mão tremida.
  static const _clickSlop = 6.0;

  bool get _additive {
    final k = HardwareKeyboard.instance;
    return k.isShiftPressed || k.isControlPressed || k.isMetaPressed;
  }

  void _onPointerDown(PointerDownEvent e) {
    _pointers++;
    if (_pointers == 1) {
      _downPos = e.localPosition;
      _downButtons = e.buttons;
      _middlePan = e.kind == PointerDeviceKind.mouse && e.buttons == kMiddleMouseButton;
      // O pincel lê o traço direto dos ponteiros: o gesto de escala só começa
      // depois de alguns pixels e perderia o início do traço.
      if (_c.tool == Tool.brush && !_middlePan && _primaryOnly) {
        _brushing = true;
        _c.brushStart(_c.toWorld(e.localPosition), pressure: _pressureOf(e));
      }
    } else if (_brushing) {
      // Segundo dedo: era um gesto de zoom, não um traço.
      _brushing = false;
      _c.brushCancel();
    }
  }

  /// Pressão normalizada (0 a 1) de uma caneta; nulo para mouse e dedo.
  double? _pressureOf(PointerEvent e) {
    if (e.kind != PointerDeviceKind.stylus && e.kind != PointerDeviceKind.invertedStylus) {
      return null;
    }
    final range = e.pressureMax - e.pressureMin;
    if (range <= 0) return null;
    return ((e.pressure - e.pressureMin) / range).clamp(0.0, 1.0).toDouble();
  }

  void _onPointerMove(PointerMoveEvent e) {
    if (_middlePan) _c.panBy(e.delta);
    if (_brushing && _pointers == 1) {
      _c.brushMove(_c.toWorld(e.localPosition), pressure: _pressureOf(e));
    }
  }

  void _onPointerEnd(PointerEvent e) {
    _pointers = math.max(0, _pointers - 1);
    if (_brushing) {
      _brushing = false;
      if (e is PointerCancelEvent) {
        _c.brushCancel();
      } else {
        _c.brushEnd();
      }
    }
    if (_pointers == 0) _middlePan = false;
  }

  bool get _primaryOnly => _downButtons == kPrimaryButton || _downButtons == 0;

  void _onTapUp(TapUpDetails details) {
    if (!_primaryOnly) return;
    final world = _c.toWorld(details.localPosition);
    if (_c.tool.isClickTool) {
      _c.clickAt(world);
      return;
    }
    if (_c.tool != Tool.select) return;
    final handle = _c.handleAt(world);
    if (handle != null) {
      _c.tapHandle(handle);
      return;
    }
    final hit = _c.hitAt(world);
    if (hit == null) {
      if (!_additive) _c.clearSelection();
    } else if (_additive) {
      _c.toggleSelect(hit.id);
    } else {
      _c.select(hit.id);
    }
  }

  void _onScaleStart(ScaleStartDetails details) {
    _lastPointerCount = details.pointerCount;
    _lastScale = 1;
    if (_middlePan || !_primaryOnly) {
      _mode = _GestureMode.none;
      return;
    }

    final focal = details.localFocalPoint;
    final down = _downPos ?? focal;
    final world = _c.toWorld(down);

    if (details.pointerCount > 1) {
      _mode = _GestureMode.navigate;
      return;
    }

    switch (_c.tool) {
      case Tool.select:
        final handle = _c.handleAt(world);
        if (handle != null) {
          _c.beginHandleDrag(handle);
          _mode = _GestureMode.handle;
          _c.dragHandle(_c.toWorld(focal));
          return;
        }
        final hit = _c.hitAt(world);
        if (hit != null) {
          if (!_c.isSelected(hit.id)) {
            if (_additive) {
              _c.toggleSelect(hit.id);
            } else {
              _c.select(hit.id);
            }
          }
          _c.beginMove();
          _mode = _GestureMode.move;
          final lead = focal - down;
          if (lead != Offset.zero) {
            _c.moveSelected(Vec2(lead.dx / _c.scale, lead.dy / _c.scale));
          }
        } else {
          _c.startMarquee(world, additive: _additive);
          _c.updateMarquee(_c.toWorld(focal));
          _mode = _GestureMode.marquee;
        }
      case Tool.line || Tool.rect || Tool.circle when !_c.hasPending:
        _lastFocal = focal;
        _c.startDraw(world);
        _c.updateDraw(_c.toWorld(focal));
        _mode = _GestureMode.draw;
      case Tool.move || Tool.copy || Tool.rotate || Tool.mirror || Tool.scale
          when _c.transformPicking:
        // Escolhendo os objetos da modificação: arrastar abre uma janela que
        // soma à seleção.
        _c.startMarquee(world, additive: true);
        _c.updateMarquee(_c.toWorld(focal));
        _mode = _GestureMode.marquee;
      case Tool.line ||
            Tool.rect ||
            Tool.circle ||
            Tool.arc ||
            Tool.polyline ||
            Tool.offset ||
            Tool.dim ||
            Tool.move ||
            Tool.copy ||
            Tool.rotate ||
            Tool.mirror ||
            Tool.scale ||
            Tool.paste:
        _mode = _GestureMode.place;
        _lastFocal = focal;
        _c.setCursor(_c.toWorld(focal));
      case Tool.brush:
        _mode = _GestureMode.none;
      case Tool.perspective:
        final handle = _c.perspectiveHandleAt(world);
        if (handle == null) {
          _mode = _GestureMode.navigate;
        } else {
          _c.beginPerspectiveDrag(handle);
          _mode = _GestureMode.perspective;
          _c.dragPerspective(_c.toWorld(focal));
        }
      case Tool.pan:
        _mode = _GestureMode.navigate;
    }
  }

  void _cancelCurrent() {
    switch (_mode) {
      case _GestureMode.draw:
        _c.cancelDraw();
      case _GestureMode.move || _GestureMode.handle:
        _c.endMove();
      case _GestureMode.marquee:
        _c.endMarquee();
      case _GestureMode.perspective:
        _c.endPerspectiveDrag();
      case _GestureMode.navigate || _GestureMode.none || _GestureMode.place:
        break;
    }
  }

  void _onScaleUpdate(ScaleUpdateDetails details) {
    // Um segundo dedo encosta: cancela o que estava em andamento e navega.
    if (details.pointerCount != _lastPointerCount) {
      if (details.pointerCount > 1) {
        _cancelCurrent();
        _mode = _GestureMode.navigate;
      }
      _lastPointerCount = details.pointerCount;
      _lastScale = details.scale;
    }

    switch (_mode) {
      case _GestureMode.draw:
        _lastFocal = details.localFocalPoint;
        _c.updateDraw(_c.toWorld(_lastFocal));
      case _GestureMode.move:
        final d = details.focalPointDelta;
        _c.moveSelected(Vec2(d.dx / _c.scale, d.dy / _c.scale));
      case _GestureMode.handle:
        _c.dragHandle(_c.toWorld(details.localFocalPoint));
      case _GestureMode.marquee:
        _c.updateMarquee(_c.toWorld(details.localFocalPoint));
      case _GestureMode.perspective:
        _c.dragPerspective(_c.toWorld(details.localFocalPoint));
      case _GestureMode.place:
        _lastFocal = details.localFocalPoint;
        _c.setCursor(_c.toWorld(_lastFocal));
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
        final down = _downPos ?? _lastFocal;
        if ((_lastFocal - down).distance < _clickSlop) {
          _c.cancelDraw();
          _c.clickAt(_c.toWorld(down));
        } else {
          _c.endDraw();
        }
      case _GestureMode.move || _GestureMode.handle:
        _c.endMove();
      case _GestureMode.marquee:
        _c.endMarquee();
      case _GestureMode.place:
        // Soltar depois de arrastar equivale a um clique no ponto final.
        _c.clickAt(_c.toWorld(_lastFocal));
      case _GestureMode.perspective:
        _c.endPerspectiveDrag();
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

  void _onHover(PointerHoverEvent e) {
    final world = _c.toWorld(e.localPosition);
    _c.setCursor(world);
    final over = (_c.tool == Tool.select && _c.handleAt(world) != null) ||
        (_c.tool == Tool.perspective && _c.perspectiveHandleAt(world) != null);
    if (over != _overHandle) setState(() => _overHandle = over);
  }

  MouseCursor get _cursor => switch (_c.tool) {
        Tool.select || Tool.perspective =>
          _overHandle ? SystemMouseCursors.precise : SystemMouseCursors.basic,
        Tool.pan => SystemMouseCursors.grab,
        _ => SystemMouseCursors.precise,
      };

  @override
  Widget build(BuildContext context) {
    final colors = CadColors.of(context);
    final locale = Localizations.localeOf(context).toLanguageTag();
    final touch = formFactor(context).touch;
    _c.handleRadiusPx = touch ? 20 : 10;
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
            onPointerDown: _onPointerDown,
            onPointerMove: _onPointerMove,
            onPointerUp: _onPointerEnd,
            onPointerCancel: _onPointerEnd,
            onPointerSignal: _onPointerSignal,
            child: MouseRegion(
              cursor: _cursor,
              onHover: _onHover,
              onExit: (_) => _c.setCursor(null),
              child: GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapUp: _onTapUp,
                onScaleStart: _onScaleStart,
                onScaleUpdate: _onScaleUpdate,
                onScaleEnd: _onScaleEnd,
                child: ClipRect(
                  child: CustomPaint(
                    painter: CadPainter(
                      controller: _c,
                      colors: colors,
                      locale: locale,
                      touch: touch,
                    ),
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

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../app.dart';
import '../core/library.dart';
import '../core/theme.dart';
import '../ui/adaptive.dart';
import 'cad_canvas.dart';
import 'editor_controller.dart';
import 'editor_widgets.dart';
import 'side_panel.dart';

/// Editor de desenho. Layouts:
/// - desktop: ferramentas à esquerda, painel fixo à direita, barra de status;
/// - celular horizontal: ferramentas à esquerda, painel em gaveta à direita;
/// - celular vertical: ferramentas embaixo, painel em gaveta à direita.
class EditorPage extends StatefulWidget {
  const EditorPage({super.key, required this.documentId});

  final String documentId;

  @override
  State<EditorPage> createState() => _EditorPageState();
}

class _EditorPageState extends State<EditorPage> {
  static const _saveDelay = Duration(milliseconds: 600);

  final _scaffoldKey = GlobalKey<ScaffoldState>();
  EditorController? _controller;
  LibraryController? _library;
  Timer? _saveTimer;
  bool _dirty = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_controller != null) return;
    _library = AppScope.of(context).library;
    final doc = _library!.loadDocument(widget.documentId);
    if (doc != null) {
      _controller = EditorController(doc, onChanged: _scheduleSave);
    }
  }

  void _scheduleSave() {
    _dirty = true;
    _saveTimer?.cancel();
    _saveTimer = Timer(_saveDelay, _saveNow);
  }

  void _saveNow({bool notify = true}) {
    _saveTimer?.cancel();
    final controller = _controller;
    if (!_dirty || controller == null) return;
    _dirty = false;
    _library?.saveDocument(controller.document, notify: notify);
  }

  @override
  void dispose() {
    // Não notifica ouvintes durante o descarte da árvore de widgets.
    _saveNow(notify: false);
    _controller?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    if (controller == null) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(child: Icon(Icons.error_outline, size: 40)),
      );
    }

    return PopScope(
      canPop: true,
      onPopInvokedWithResult: (didPop, _) {
        if (didPop) _saveNow();
      },
      child: LayoutBuilder(
        builder: (context, box) {
          final formFactor = formFactorOf(box.biggest);
          final isDesktop = formFactor == FormFactor.desktop;

          return CallbackShortcuts(
            bindings: _shortcuts(controller),
            child: Focus(
              autofocus: true,
              child: Scaffold(
                key: _scaffoldKey,
                endDrawer: isDesktop
                    ? null
                    : Drawer(
                        width: 300,
                        child: SafeArea(child: SidePanel(controller: controller)),
                      ),
                body: SafeArea(
                  child: Column(
                    children: [
                      EditorTopBar(
                        controller: controller,
                        showPanelButton: !isDesktop,
                        onPanel: () => _scaffoldKey.currentState?.openEndDrawer(),
                      ),
                      Expanded(child: _body(context, controller, formFactor)),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _body(BuildContext context, EditorController controller, FormFactor formFactor) {
    switch (formFactor) {
      case FormFactor.desktop:
        return Column(
          children: [
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  ToolPalette(controller: controller, horizontal: false),
                  const VerticalDivider(width: 1),
                  Expanded(child: CadCanvas(controller: controller)),
                  const VerticalDivider(width: 1),
                  SizedBox(width: 260, child: SidePanel(controller: controller)),
                ],
              ),
            ),
            EditorStatusBar(controller: controller),
          ],
        );
      case FormFactor.phoneLandscape:
        return Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ToolPalette(controller: controller, horizontal: false),
            const VerticalDivider(width: 1),
            Expanded(child: _phoneCanvas(context, controller)),
          ],
        );
      case FormFactor.phonePortrait:
        return Column(
          children: [
            Expanded(child: _phoneCanvas(context, controller)),
            const Divider(height: 1),
            ToolPalette(controller: controller, horizontal: true),
          ],
        );
    }
  }

  /// Canvas com os controles flutuantes usados no celular.
  Widget _phoneCanvas(BuildContext context, EditorController controller) {
    final c = CadColors.of(context);
    return Stack(
      children: [
        Positioned.fill(child: CadCanvas(controller: controller)),
        Positioned(
          top: 8,
          left: 8,
          right: 8,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: SingleChildScrollView(
                  scrollDirection: Axis.horizontal,
                  child: SnapChips(controller: controller),
                ),
              ),
              const SizedBox(width: 8),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: c.panel,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: c.line, width: 0.5),
                ),
                child: UnitMenu(controller: controller),
              ),
            ],
          ),
        ),
        Positioned(
          left: 8,
          bottom: 8,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: c.panel,
              borderRadius: BorderRadius.circular(6),
              border: Border.all(color: c.line, width: 0.5),
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              child: CoordinatesLabel(controller: controller),
            ),
          ),
        ),
        Positioned(
          right: 8,
          bottom: 8,
          child: ZoomControls(controller: controller, vertical: true),
        ),
      ],
    );
  }

  Map<ShortcutActivator, VoidCallback> _shortcuts(EditorController c) => {
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true): c.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true): c.undo,
        const SingleActivator(LogicalKeyboardKey.keyZ, control: true, shift: true): c.redo,
        const SingleActivator(LogicalKeyboardKey.keyZ, meta: true, shift: true): c.redo,
        const SingleActivator(LogicalKeyboardKey.keyY, control: true): c.redo,
        const SingleActivator(LogicalKeyboardKey.delete): c.deleteSelected,
        const SingleActivator(LogicalKeyboardKey.backspace): c.deleteSelected,
        const SingleActivator(LogicalKeyboardKey.keyV): () => c.setTool(Tool.select),
        const SingleActivator(LogicalKeyboardKey.keyL): () => c.setTool(Tool.line),
        const SingleActivator(LogicalKeyboardKey.keyR): () => c.setTool(Tool.rect),
        const SingleActivator(LogicalKeyboardKey.keyC): () => c.setTool(Tool.circle),
        const SingleActivator(LogicalKeyboardKey.keyH): () => c.setTool(Tool.pan),
        const SingleActivator(LogicalKeyboardKey.escape): () => c.select(null),
      };
}
